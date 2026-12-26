<p align="center">
  <img src="docs/pullr-icon.png" width="144" alt="Pullr app icon">
</p>

<h1 align="center">Pullr</h1>

<p align="center">
  <a href="https://italian-seasoning.github.io/Pullr/">Website</a> ·
  <a href="https://github.com/Italian-seasoning/Pullr/releases/latest">Latest preview</a> ·
  <a href="PRIVACY.md">Privacy</a>
</p>

Save videos for offline playback on your Mac. Paste a link, confirm a copied video Pin in Droppy, or select a batch of YouTube tabs in Chrome. Pullr also supports playlists, direct HLS streams, and audio import into Apple Music. Only download media you own, have permission to save, or can legally access offline.

## Download Pullr 1.2.0

[macOS DMG](https://github.com/Italian-seasoning/Pullr/releases/download/v1.2.0/Pullr-1.2.0-macOS.dmg) · [Chrome extension and native helper](https://github.com/Italian-seasoning/Pullr/releases/download/v1.2.0/Pullr-1.2.0-Browser-Extension.zip) · [Droppy droplet](https://github.com/Italian-seasoning/Pullr/releases/download/v1.2.0/Pullr-1.2.0-Droppy-Droplet.zip)

The Mac app runs on Apple silicon and Intel. The Chrome and Droppy integrations are optional and update separately from the app.

## Requirements

- macOS 14 or newer
- [`yt-dlp`](https://github.com/yt-dlp/yt-dlp)
- [`ffmpeg`](https://ffmpeg.org/)
- [`Deno`](https://deno.com/) for YouTube challenge handling

Install the command-line dependencies with Homebrew:

```sh
brew install yt-dlp ffmpeg deno
```

## Install

Open the DMG and drag Pullr into Applications, or double-click the included `Install Pullr.command` helper. Launch Pullr once before connecting Chrome or Droppy.

This preview is ad-hoc signed and has no Apple notarization. If macOS blocks first launch, review the app in **System Settings → Privacy & Security**. Sparkle verifies subsequent in-app updates. A [Homebrew cask](https://github.com/Italian-seasoning/homebrew-tap) is also available and may lag the latest preview.

## Quick downloads

- In the extension, choose **This tab** to save a YouTube video or video Pin without playing it first. For embedded streams, start playback and select a detected stream to review in Pullr.
- Open **YouTube** to select videos across Chrome windows. Choose **Download** to send them in one request, or **Review in Droppy** to confirm at the notch. The picker deduplicates videos and ignores playlists.
- With the Pullr droplet enabled, copy a video address or Pin link and choose **Download** or **Skip** in the notch. A Pin link may lead to a photo. Only downloadable video Pins work.
- Pullr can stay in the background. Its queue runs YouTube videos one at a time. The app must keep running while files transfer.
- In the app, use **⌘1** for covers or **⌘2** for the list. Filter by status, search by title, site or creator, and select a cover to inspect it. The default filename includes the YouTube video ID and quality to keep same-title downloads separate.

## Droppy

Extract the [droplet archive](https://github.com/Italian-seasoning/Pullr/releases/download/v1.2.0/Pullr-1.2.0-Droppy-Droplet.zip). In Droppy 15.3 or later, add `PullrDroplet.droplet` under **Settings → Store → Local droplets**. Approve the local build when prompted. Enable clipboard reading for copied-link suggestions. You can turn suggestions off in the droplet settings.

### Build the droplet from source

With [DroppyKit](https://gitlab.com/droppyformac1/droppykit) 1.30 or later beside this checkout, run the following from the repository root.

```sh
cd Droplet
../../droppykit/Scripts/build-droplet.sh --arch universal
../../droppykit/Scripts/validate-droplet.sh --no-submission --bundle .build/PullrDroplet.droplet
```

The resulting bundle is `.build/PullrDroplet.droplet`.

## Chrome extension

To update the extension and native messaging helper, download the [Browser Extension archive](https://github.com/Italian-seasoning/Pullr/releases/download/v1.2.0/Pullr-1.2.0-Browser-Extension.zip) and follow its README. Pullr’s in-app updater only updates the macOS app.

1. Open `chrome://extensions` and enable Developer mode.
2. Choose **Load unpacked** and select the extracted `chrome-extension` folder.
3. In Terminal, run `./native-host/install.sh` from the extracted folder. Keep that folder in a permanent location.
4. Reload the extension after updating its files.

The extension can send supported pages to Pullr and match YouTube tracks in Apple Music. Website and YouTube hours tracking is optional and off by default; enable it from the extension popup.

The popup separates **This tab**, **YouTube**, and **Time tracking**. Add an allowed website before enabling recording. The browser and native messaging helper record active time even when Pullr is quit; reopening Pullr reads the saved records. If the helper is unavailable, segments wait in local browser storage and retry automatically. Recording pauses at 2,000 pending segments until syncing recovers. Retries retain their original timestamps and avoid duplicate recent acknowledgements. Private/incognito tabs are excluded; non-YouTube records retain only the domain. Reload the unpacked extension after updating its files.

The native app uses flat charcoal panels and a time dashboard with recorded totals, website counts, and per-site detail. Its daily chart includes duration axes, weekday labels, and day selection for inspecting totals. Empty days display zero rather than a fabricated minute of activity.

## Build and test

```sh
./script/run_unit_tests.sh
./script/run_app_store_smoke.sh
python3 native-host/test_native_host.py
node chrome-extension/test_music_tracker.js
node chrome-extension/test_page_capture.js
node chrome-extension/test_content_bridge.js
node chrome-extension/test_stream_capture.js
node chrome-extension/test_popup.js
node chrome-extension/test_website_tracker.js
node chrome-extension/test_activity_outbox.js
node chrome-extension/test_background_activity.js
node chrome-extension/test_background_tracking.js
./script/build_and_run.sh --verify
```

For a compact local release, run `PULLR_CONFIGURATION=release ./script/build_and_run.sh --package`, then `python3 script/verify_local_build.py dist/Pullr.app`. Release builds optimize for size and include only this Mac's CPU architecture, including Sparkle's helpers. Set `PULLR_ARCHITECTURE=universal` to build for both Apple Silicon and Intel; the publication script does this automatically.

**Offline** targets 1080p and **Compact** targets 720p. Both favor H.264, skip known AV1 streams, and keep compatible H.264 or HEVC MP4 video with AAC without re-encoding. Other video formats are converted to HEVC with VideoToolbox. **Best** targets full resolution and HEVC. **Original** preserves source codecs and may include AV1. Failed or cancelled conversion keeps the source file.

If YouTube rejects a request, check **Settings → Dependencies** for Deno and update yt-dlp. An installation without the [EJS component](https://github.com/yt-dlp/yt-dlp/wiki/EJS) may have fewer formats. Wait before retrying a rate limit. Private, restricted, and unavailable media can still fail.

`./script/run_hevc_smoke.sh` checks actual encoding and failure preservation with generated fixtures. Set `PULLR_TEST_YOUTUBE_URL` to a short YouTube video to check the complete download and conversion path.

Sparkle is pinned through Swift Package Manager. Release archives and appcasts are signed with a private key stored in the maintainer's macOS Keychain; the private key is never stored in this repository.

## Privacy and diagnostics

Pullr has no analytics or accounts. The developer does not receive activity data. Settings, queue state, optional local activity history, and diagnostics remain in `~/Library/Application Support/Pullr`. Diagnostic logs remove URL query strings and replace the home-directory prefix before writing. The Chrome native host records only timestamps, action names, outcomes, and safe error types.

Network access is limited to the links you request, Apple catalog matching, dependency updates you initiate, and GitHub Releases for Sparkle update checks.

Pullr does not decrypt DRM, bypass access controls, or automatically copy browser cookies. You are responsible for complying with site terms and applicable law.

See [Privacy](PRIVACY.md) and [Terms of Use](TERMS.md).

## License and attribution

[MIT](LICENSE) — Copyright © 2026 [Italian-seasoning](https://github.com/Italian-seasoning). Forks and redistribution are allowed; retain the copyright and license notice. Please identify independently maintained forks and link back to this project. Third-party components retain their own licenses.
