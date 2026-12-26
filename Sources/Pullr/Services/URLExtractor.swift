import Foundation

struct ExtractedURL: Identifiable, Hashable {
    var id: String { normalizedURL }
    var normalizedURL: String
    var isPlaylist: Bool
}

struct URLExtractionResult: Equatable {
    var urls: [ExtractedURL]
    var duplicates: [String]
}

enum URLExtractor {
    private static let pattern = #"(?i)\b(https?://[^\s<>"']+|(?:(?:(?:www|m|music)\.)?youtube\.com|youtu\.be)/[^\s<>"']+)"#
    private static let trailingPunctuation = CharacterSet(charactersIn: ".,;:!?)]}\"'")

    static func extract(from text: String, existingURLs: Set<String> = []) -> URLExtractionResult {
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            return URLExtractionResult(urls: [], duplicates: [])
        }

        let nsText = text as NSString
        let matches = expression.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        var seen = Set<String>()
        var extracted: [ExtractedURL] = []
        var duplicates: [String] = []

        for match in matches {
            let raw = nsText.substring(with: match.range)
            guard let normalized = normalize(raw) else { continue }
            let isDuplicate = existingURLs.contains(normalized) || seen.contains(normalized)

            if isDuplicate {
                duplicates.append(normalized)
                continue
            }

            seen.insert(normalized)
            extracted.append(ExtractedURL(normalizedURL: normalized, isPlaylist: isPlaylistURL(normalized)))
        }

        return URLExtractionResult(urls: extracted, duplicates: duplicates)
    }

    static func isSupportedURL(_ string: String) -> Bool {
        normalize(string) != nil
    }

    static func isYouTubeURL(_ string: String) -> Bool {
        guard let url = URL(string: string),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              let host = url.host?.lowercased()
        else { return false }
        return host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com")
    }

    static func webURL(_ value: String) -> URL? {
        guard !value.isEmpty, value.utf8.count <= 8192,
              value.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil,
              let url = URL(string: value), ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host?.isEmpty == false, url.user == nil, url.password == nil else { return nil }
        return url
    }

    static func youtubeID(_ value: String) -> String? {
        guard let url = webURL(value), isYouTubeURL(value) else { return nil }
        let parts = url.path.split(separator: "/")
        let id: String?
        if url.host?.lowercased() == "youtu.be" {
            id = parts.first.map(String.init)
        } else if url.path == "/watch" {
            id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value
        } else if parts.count == 2, ["shorts", "live", "embed"].contains(parts[0]) {
            id = String(parts[1])
        } else { return nil }
        guard let id, isVideoID(id) else { return nil }
        return id
    }

    static func isVideoID(_ id: String) -> Bool {
        (1...64).contains(id.utf8.count) && id.utf8.allSatisfy {
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
        }
    }

    static func singleYouTubeVideoURL(_ string: String) -> String {
        guard let id = youtubeID(string), let url = URL(string: string), let host = url.host?.lowercased() else { return string }
        return "https://\(host == "youtu.be" ? "www.youtube.com" : host)/watch?v=\(id)"
    }

    static func quickLink(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = webURL(value), let host = url.host?.lowercased() else { return nil }
        if let id = youtubeID(value) { return "https://www.youtube.com/watch?v=\(id)" }
        if isYouTubeURL(value) { return nil }
        let parts = url.path.split(separator: "/")
        if host == "pin.it", !parts.isEmpty { return value }
        let domains = ["pinterest.com", "pinterest.ca", "pinterest.co.uk", "pinterest.de", "pinterest.fr",
                       "pinterest.com.au", "pinterest.es", "pinterest.it", "pinterest.jp", "pinterest.co.kr"]
        if domains.contains(where: { host == $0 || host.hasSuffix("." + $0) }) {
            return parts.count >= 2 && parts[0] == "pin" ? value : nil
        }
        if host == "pinimg.com" || host.hasSuffix(".pinimg.com") {
            return url.pathExtension.lowercased() == "mp4" || isHLSURL(value) ? value : nil
        }
        guard !parts.isEmpty, !["mp3", "m4a", "aac", "jpg", "png", "jpeg"].contains(url.pathExtension.lowercased())
        else { return nil }
        return isLikelyMediaURL(value) ? value : nil
    }

    static func batchURLs(_ ids: String) -> [String]? {
        let parts = ids.components(separatedBy: ",")
        guard parts.count <= 200, parts.allSatisfy(isVideoID) else { return nil }
        var seen = Set<String>()
        return parts.filter { seen.insert($0).inserted }.map { "https://www.youtube.com/watch?v=\($0)" }
    }

    static func isHLSURL(_ string: String) -> Bool {
        guard let components = URLComponents(string: string) else { return false }
        return components.path.lowercased().hasSuffix(".m3u8")
    }

    static func isDASHURL(_ string: String) -> Bool {
        guard let components = URLComponents(string: string) else { return false }
        return components.path.lowercased().hasSuffix(".mpd")
    }

    static func isLikelyMediaURL(_ string: String) -> Bool {
        guard
            let normalized = normalize(string),
            let url = URL(string: normalized),
            let host = url.host?.lowercased()
        else {
            return false
        }

        if isHLSURL(normalized) || isDASHURL(normalized) {
            return true
        }

        let mediaExtensions = ["mp4", "m4v", "mov", "webm", "mkv", "mp3", "m4a", "aac"]
        if mediaExtensions.contains(url.pathExtension.lowercased()) {
            return true
        }

        let mediaHosts = [
            "youtube.com", "youtu.be", "vimeo.com", "tiktok.com", "twitch.tv",
            "instagram.com", "facebook.com", "fb.watch", "x.com", "twitter.com",
            "soundcloud.com", "dailymotion.com"
        ]
        return mediaHosts.contains { host == $0 || host.hasSuffix(".\($0)") }
    }

    private static func normalize(_ rawValue: String) -> String? {
        var candidate = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        candidate = candidate.trimmingCharacters(in: trailingPunctuation)

        if let explicitScheme = URLComponents(string: candidate)?.scheme?.lowercased(),
           explicitScheme != "http", explicitScheme != "https" {
            return nil
        }

        if !candidate.lowercased().hasPrefix("http://") && !candidate.lowercased().hasPrefix("https://") {
            candidate = "https://\(candidate)"
        }

        guard
            let components = URLComponents(string: candidate),
            let scheme = components.scheme?.lowercased(),
            scheme == "http" || scheme == "https",
            components.host?.isEmpty == false,
            let url = components.url
        else {
            return nil
        }

        return url.absoluteString
    }

    private static func isPlaylistURL(_ string: String) -> Bool {
        guard let components = URLComponents(string: string) else { return false }
        return components.queryItems?.contains { item in
            item.name == "list" && item.value?.isEmpty == false
        } ?? false
    }
}
