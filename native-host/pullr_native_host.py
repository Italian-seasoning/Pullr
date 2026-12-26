#!/usr/bin/env python3
import base64
import binascii
import fcntl
import json
import os
from pathlib import Path
import re
import struct
import sys
import time
import uuid
from datetime import datetime, timezone
from urllib.parse import parse_qsl, urlencode, urlparse, urlunparse


def read_message():
    raw_length = sys.stdin.buffer.read(4)
    if len(raw_length) != 4:
        return None

    length = struct.unpack("<I", raw_length)[0]
    if length > 1_000_000:
        return None
    return json.loads(sys.stdin.buffer.read(length).decode("utf-8"))


def write_message(message):
    encoded = json.dumps(message).encode("utf-8")
    sys.stdout.buffer.write(struct.pack("<I", len(encoded)))
    sys.stdout.buffer.write(encoded)
    sys.stdout.buffer.flush()


def write_diagnostic(action, outcome, error=None, directory=None, now=None):
    """Write only allow-listed operational fields; stdout is reserved for Chrome."""
    try:
        root = Path(directory) if directory else Path.home() / "Library/Application Support/Pullr/Diagnostics"
        root.mkdir(parents=True, exist_ok=True)
        path = root / "native-host.jsonl"
        backup = root / "native-host.jsonl.1"
        if path.exists() and path.stat().st_size >= 2_000_000:
            os.replace(path, backup)

        timestamp = datetime.fromtimestamp(now if now is not None else time.time(), timezone.utc)
        event = {
            "timestamp": timestamp.isoformat(timespec="milliseconds").replace("+00:00", "Z"),
            "action": re.sub(r"[^a-zA-Z0-9_.-]", "_", str(action))[:64],
            "outcome": re.sub(r"[^a-zA-Z0-9_.-]", "_", str(outcome))[:64],
        }
        if error is not None:
            event["error"] = type(error).__name__ if isinstance(error, BaseException) else re.sub(
                r"[^a-zA-Z0-9_.-]", "_", str(error)
            )[:80]

        payload = (json.dumps(event, separators=(",", ":")) + "\n").encode("utf-8")
        descriptor = os.open(path, os.O_APPEND | os.O_CREAT | os.O_WRONLY, 0o600)
        try:
            os.write(descriptor, payload)
        finally:
            os.close(descriptor)
        return True
    except (OSError, TypeError, ValueError):
        return False


def save_thumbnail(data_url, directory=None):
    prefix = "data:image/jpeg;base64,"
    if not isinstance(data_url, str) or not data_url.startswith(prefix):
        return None
    try:
        image = base64.b64decode(data_url[len(prefix):], validate=True)
    except (binascii.Error, ValueError):
        return None
    if not 4 <= len(image) <= 2_000_000 or not image.startswith(b"\xff\xd8\xff"):
        return None
    root = Path(directory) if directory else Path.home() / "Library/Application Support/Pullr/Thumbnails"
    root.mkdir(parents=True, exist_ok=True)
    path = root / f"{uuid.uuid4().hex}.jpg"
    path.write_bytes(image)
    return path.resolve().as_uri()


VIDEO_PRESETS = {
    "B2C3D4E5-F6A7-48B9-8C20-222222222222",
    "C3D4E5F6-A7B8-49C0-8D30-333333333333",
    "A1B2C3D4-E5F6-47A8-9B10-111111111111",
}


def build_deep_link(message, thumbnail_directory=None):
    if not isinstance(message, dict):
        return None

    if message.get("action") in ("batch", "reviewBatch"):
        ids = message.get("ids")
        preset = message.get("presetID")
        if not isinstance(ids, list) or not 1 <= len(ids) <= 200 or not isinstance(preset, str) or preset not in VIDEO_PRESETS:
            return None
        if not all(isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9_-]{1,64}", value) for value in ids):
            return None
        params = {"ids": ",".join(dict.fromkeys(ids)), "presetID": preset}
        route = "droppy://droplet/pullr/review" if message["action"] == "reviewBatch" else "pullr://batch"
        return f"{route}?{urlencode(params)}"

    url = message.get("url", "")
    if not isinstance(url, str) or len(url) > 8192 or urlparse(url).scheme not in {"http", "https"}:
        return None

    params = {"url": url}
    preset_id = message.get("presetID", "")
    try:
        params["presetID"] = str(uuid.UUID(preset_id))
    except (ValueError, TypeError, AttributeError):
        pass
    if message.get("start") is True:
        params["start"] = "1"
    referrer = message.get("referrer", "")
    if urlparse(referrer).scheme in {"http", "https"}:
        params["referrer"] = referrer
    user_agent = message.get("userAgent", "")
    if isinstance(user_agent, str):
        user_agent = user_agent.replace("\r", "").replace("\n", "")[:500]
        if user_agent:
            params["userAgent"] = user_agent
    capture_kind = message.get("captureKind", "")
    if capture_kind in {"hls", "dash", "direct"}:
        params["captureKind"] = capture_kind
    origin = message.get("origin", "")
    parsed_origin = urlparse(origin)
    if parsed_origin.scheme in {"http", "https"} and parsed_origin.netloc:
        params["origin"] = f"{parsed_origin.scheme}://{parsed_origin.netloc}"
    content_type = message.get("contentType", "")
    if isinstance(content_type, str) and len(content_type) <= 200:
        params["contentType"] = content_type.replace("\r", "").replace("\n", "")
    content_length = message.get("contentLength", 0)
    if isinstance(content_length, (int, float)) and 0 < content_length < 10**13:
        params["contentLength"] = str(int(content_length))
    thumbnail_url = message.get("thumbnailURL", "")
    if urlparse(thumbnail_url).scheme in {"http", "https"}:
        params["thumbnailURL"] = thumbnail_url
    else:
        saved_thumbnail = save_thumbnail(message.get("thumbnailDataURL", ""), thumbnail_directory)
        if saved_thumbnail:
            params["thumbnailURL"] = saved_thumbnail
    return f"pullr://add?{urlencode(params)}"


def _safe_text(value, limit):
    if not isinstance(value, str):
        return ""
    return value.replace("\r", " ").replace("\n", " ").strip()[:limit]


_VOLATILE_ACTIVITY_QUERY_KEYS = {
    "_", "auth", "bytestart", "byteend", "end", "exp", "expires", "key-pair-id",
    "policy", "range", "rbuf", "rn", "session", "sig", "signature", "start", "token",
}


def _canonical_activity_url(value):
    parsed = urlparse(value)
    host = (parsed.hostname or "").lower().removeprefix("www.")
    if parsed.scheme not in {"http", "https"} or not host:
        return ""

    is_youtube = host == "youtu.be" or host == "youtube.com" or host.endswith(".youtube.com")
    query = [(key, val) for key, val in parse_qsl(parsed.query, keep_blank_values=True)
             if key.lower() not in _VOLATILE_ACTIVITY_QUERY_KEYS]
    if is_youtube:
        video_id = parsed.path.strip("/").split("/")[0] if host == "youtu.be" else dict(query).get("v", "")
        if video_id:
            return f"https://www.youtube.com/watch?{urlencode({'v': video_id})}"
    return urlunparse((parsed.scheme, host, parsed.path or "/", "", urlencode(query), ""))


def save_listening_event(message, directory=None, now=None):
    url = _safe_text(message.get("url"), 2_000)
    parsed = urlparse(url)
    host = (parsed.hostname or "").lower()
    if parsed.scheme not in {"http", "https"} or not (host == "youtu.be" or host.endswith("youtube.com")):
        return None

    try:
        seconds = float(message.get("seconds", 0))
    except (TypeError, ValueError):
        return None
    if not 0 < seconds <= 60:
        return None

    title = _safe_text(message.get("title"), 240)
    if not title:
        return None

    event = {
        "id": str(uuid.uuid4()),
        "title": title,
        "artist": _safe_text(message.get("artist"), 160),
        "url": url,
        "videoID": _safe_text(message.get("videoID"), 32),
        "seconds": round(seconds, 3),
        "listenedAt": float(now if now is not None else time.time()),
    }
    root = Path(directory) if directory else Path.home() / "Library/Application Support/Pullr"
    root.mkdir(parents=True, exist_ok=True)
    payload = (json.dumps(event, ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8")
    descriptor = os.open(root / "listening-history.jsonl", os.O_APPEND | os.O_CREAT | os.O_WRONLY, 0o600)
    try:
        os.write(descriptor, payload)
    finally:
        os.close(descriptor)
    return event


def save_website_event(message, directory=None, now=None):
    url = _safe_text(message.get("url"), 2_000)
    canonical_url = _canonical_activity_url(url)
    parsed = urlparse(canonical_url)
    host = (parsed.hostname or "").lower()
    if parsed.scheme not in {"http", "https"} or not host:
        return None

    try:
        seconds = float(message.get("seconds", 0))
    except (TypeError, ValueError):
        return None
    if not 0 < seconds <= 90:
        return None

    is_youtube = host == "youtu.be" or host == "youtube.com" or host.endswith(".youtube.com")
    try:
        event_id = str(uuid.UUID(message["id"])) if "id" in message else str(uuid.uuid4())
        recorded_at = float(message.get("recordedAt", now if now is not None else time.time()))
    except (ValueError, TypeError, AttributeError):
        return None
    if not 0 <= recorded_at <= (now if now is not None else time.time()) + 60:
        return None
    event = {
        "id": event_id,
        "site": "youtube.com" if is_youtube else host.removeprefix("www."),
        "title": _safe_text(message.get("title"), 240) if is_youtube else host.removeprefix("www."),
        "url": canonical_url if is_youtube else f"{parsed.scheme}://{host}/",
        "seconds": round(seconds, 3),
        "recordedAt": recorded_at,
        "isYouTube": is_youtube,
    }
    root = Path(directory) if directory else Path.home() / "Library/Application Support/Pullr"
    root.mkdir(parents=True, exist_ok=True)
    payload = (json.dumps(event, ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8")
    descriptor = os.open(root / "website-activity.jsonl", os.O_APPEND | os.O_CREAT | os.O_RDWR, 0o600)
    try:
        fcntl.flock(descriptor, fcntl.LOCK_EX)
        if "id" in message:
            # ponytail: recent acknowledgements fit in 2 MB; use SQLite if multi-client replay grows.
            size = os.lseek(descriptor, 0, os.SEEK_END)
            os.lseek(descriptor, max(0, size - 2_000_000), os.SEEK_SET)
            if f'"id":"{event_id}"'.encode() in os.read(descriptor, 2_000_000):
                return event
        os.write(descriptor, payload)
    finally:
        os.close(descriptor)
    return event


def _normalized_music_text(value):
    value = _safe_text(value, 240).casefold()
    value = re.sub(r"[\[(](official (music )?video|official audio|lyrics?|lyric video|hd|4k)[^\])]*[\])]", " ", value)
    return " ".join(re.findall(r"[^\W_]+", value))


def split_music_title(title, artist=""):
    clean_title = _safe_text(title, 240).removesuffix(" - YouTube").strip()
    clean_artist = _safe_text(artist, 160).removesuffix(" - Topic").strip()
    if " - " in clean_title:
        possible_artist, possible_title = clean_title.split(" - ", 1)
        variant = re.match(r"^(?:super |ultra |hyper )?(?:slowed|sped up)\b", possible_title, flags=re.I)
        if possible_artist and possible_title and (
            clean_artist.casefold() == possible_artist.strip().casefold() if clean_artist else not variant
        ):
            clean_title = possible_title
            if not clean_artist:
                clean_artist = possible_artist
    return clean_title, clean_artist


def valid_apple_music_url(url):
    if not isinstance(url, str) or not url or len(url) > 2048 or any(ord(char) < 32 for char in url):
        return False
    try:
        parsed = urlparse(url)
        return parsed.scheme == "https" and parsed.hostname == "music.apple.com" and not parsed.username and not parsed.password and parsed.port in (None, 443)
    except ValueError:
        return False


def best_music_match(title, artist, results):
    from difflib import SequenceMatcher
    import unicodedata

    title, artist = split_music_title(title, artist)
    def comparable_title(value):
        value = _safe_text(value, 240)
        value = re.sub(r"[\[(](official (music )?video|official audio|lyrics?|lyric video|hd|4k)[^\])]*[\])]", " ", value, flags=re.I)
        value = unicodedata.normalize("NFKC", value).casefold()
        value = value.translate(str.maketrans({"’": "'", "‘": "'", "–": "-", "—": "-"}))
        return " ".join(value.split())

    wanted_title = comparable_title(title)
    wanted_artist = _normalized_music_text(artist)
    if not wanted_title:
        return None

    def credits(candidate):
        name = candidate.get("artistName", "")
        return [name, *re.split(r"\s*(?:,|&|\bfeat\.?\b|\bft\.?\b)\s*", name, flags=re.I)]

    def score(candidate):
        if not wanted_artist:
            return 1.0
        return max((SequenceMatcher(None, wanted_artist, _normalized_music_text(credit)).ratio() for credit in credits(candidate)), default=0)

    candidates = [item for item in results if isinstance(item, dict) and valid_apple_music_url(item.get("trackViewUrl"))
                  and comparable_title(item.get("trackName", "")) == wanted_title]
    match = max(candidates, key=score, default=None)
    if not match or score(match) < 0.8:
        return None
    if any(_normalized_music_text(item.get("artistName", "")) != _normalized_music_text(match.get("artistName", ""))
           and score(item) >= score(match) - 0.05 for item in candidates):
        return None
    if wanted_artist and wanted_artist not in {_normalized_music_text(credit) for credit in credits(match)}:
        return {**match, "requiresConfirmation": True}
    return match


def find_apple_music(message, fetcher=None):
    supplied_artist = _safe_text(message.get("artist", ""), 160).removesuffix(" - Topic").strip()
    title, artist = split_music_title(message.get("title", ""), message.get("artist", ""))
    if not title:
        return None

    def search(song, performer):
        terms = [" ".join(part for part in [performer, song] if part)]
        if performer:
            terms.append(song)
        results = []
        for term in terms:
            endpoint = "https://itunes.apple.com/search?" + urlencode({
                "term": term,
                "country": "CA",
                "media": "music",
                "entity": "song",
                "limit": 20,
            })
            if fetcher is None:
                from urllib.request import urlopen

                with urlopen(endpoint, timeout=8) as response:
                    payload = json.load(response)
            else:
                payload = fetcher(endpoint)
            results.extend(payload.get("results", []))
        return best_music_match(song, performer, results)

    match = search(title, artist)
    if match:
        if not supplied_artist:
            return {**match, "requiresConfirmation": True}
        return match
    alternate_title, alternate_artist = split_music_title(title)
    channel = re.sub(r"vevo$", "", _normalized_music_text(artist).replace(" ", ""))
    if alternate_title != title and alternate_artist:
        match = search(alternate_title, alternate_artist)
        if match:
            if not channel or channel != _normalized_music_text(alternate_artist).replace(" ", ""):
                return {**match, "requiresConfirmation": True}
            return match
    return None


def main():
    message = read_message()
    if not isinstance(message, dict):
        write_diagnostic("message", "invalid")
        write_message({"ok": False, "error": "invalid_message"})
        return

    action = message.get("action", "add")
    if action == "trackListening":
        event = save_listening_event(message)
        write_diagnostic("trackListening", "success" if event else "invalid")
        write_message({"ok": bool(event)})
        return

    if action == "trackWebsite":
        event = save_website_event(message)
        write_diagnostic("trackWebsite", "success" if event else "invalid")
        write_message({"ok": bool(event)})
        return

    import subprocess

    if action in {"findAppleMusic", "openAppleMusicMatch"}:
        if action == "findAppleMusic":
            try:
                match = find_apple_music(message)
            except Exception as error:
                write_diagnostic("findAppleMusic", "lookup_failed", error)
                write_message({"ok": False, "error": "lookup_failed"})
                return
        else:
            url = message.get("url", "")
            match = {"trackViewUrl": url} if valid_apple_music_url(url) else None
        if not match or not valid_apple_music_url(match.get("trackViewUrl")):
            write_diagnostic("findAppleMusic", "no_match")
            write_message({"ok": False, "error": "no_match"})
            return
        if match.get("requiresConfirmation"):
            write_message({"ok": False, "error": "confirm_match", "title": match.get("trackName", ""),
                           "artist": match.get("artistName", ""), "url": match["trackViewUrl"]})
            return
        try:
            opened = subprocess.run(
                ["open", "-a", "Music", match["trackViewUrl"]],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )
        except OSError as error:
            write_diagnostic("findAppleMusic", "open_failed", error)
            write_message({"ok": False, "error": "open_failed"})
            return
        if opened.returncode != 0:
            write_diagnostic("findAppleMusic", "open_failed", f"exit_{opened.returncode}")
            write_message({"ok": False, "error": "open_failed"})
            return
        write_diagnostic("findAppleMusic", "success")
        write_message({
            "ok": True,
            "title": match.get("trackName", ""),
            "artist": match.get("artistName", ""),
            "url": match["trackViewUrl"],
        })
        return

    deep_link = build_deep_link(message)

    if not deep_link:
        write_diagnostic("add", "invalid")
        write_message({"ok": False, "error": "missing_url"})
        return

    if action == "reviewBatch":
        droplet = Path.home() / "Library/Application Support/Droppy/Droplets/pullr"
        if not any(droplet.glob("*.droplet")):
            write_message({"ok": False, "error": "droplet_missing"})
            return
        command = ["open", "-g", "-b", "iordv.Droppy", deep_link]
    elif action == "batch" or message.get("start") is True:
        command = ["open", "-g", "-j", "-b", "app.pullr.Pullr", deep_link]
    else:
        command = ["open", deep_link]
    try:
        opened = subprocess.run(
            command,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    except OSError as error:
        write_diagnostic("add", "open_failed", error)
        write_message({"ok": False, "error": "open_failed"})
        return
    if opened.returncode != 0:
        write_diagnostic("add", "open_failed", f"exit_{opened.returncode}")
        write_message({"ok": False, "error": "open_failed"})
        return
    write_diagnostic("add", "success")
    write_message({"ok": True})


if __name__ == "__main__":
    main()
