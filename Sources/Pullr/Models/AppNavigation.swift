import Foundation

enum AppSection: String, CaseIterable, Identifiable {
    case downloads
    case playlists
    case listening
    case history
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .downloads: "Downloads"
        case .playlists: "Playlists"
        case .listening: "Time tracking"
        case .history: "History"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .downloads: "arrow.down.to.line.compact"
        case .playlists: "list.bullet.rectangle"
        case .listening: "clock.badge.checkmark"
        case .history: "clock.arrow.circlepath"
        case .settings: "gearshape"
        }
    }
}

enum QueueViewMode: String, CaseIterable, Identifiable {
    case grid
    case list

    var id: String { rawValue }

    var title: String {
        switch self {
        case .grid: "Grid"
        case .list: "List"
        }
    }

    var systemImage: String {
        switch self {
        case .grid: "square.grid.2x2"
        case .list: "list.bullet"
        }
    }
}

struct ToastMessage: Identifiable, Equatable {
    enum Kind {
        case success
        case warning
        case error
        case info
    }

    var id = UUID()
    var message: String
    var kind: Kind
}

struct ClipboardSuggestion: Identifiable, Equatable {
    var id: String { url }
    var url: String

    var source: String {
        URL(string: url)?.host?.replacingOccurrences(of: "www.", with: "") ?? "copied link"
    }
}

struct BrowserPresetRequest: Equatable {
    var urls: [String]
    var url: String { urls[0] }
    var presetID: UUID
    var startImmediately: Bool

    init?(deepLink: URL) {
        guard deepLink.scheme == "pullr", ["add", "batch"].contains(deepLink.host ?? "") else { return nil }
        let queryItems = URLComponents(url: deepLink, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if deepLink.host == "batch" {
            guard let ids = queryItems.first(where: { $0.name == "ids" })?.value,
                  let urls = URLExtractor.batchURLs(ids),
                  let value = queryItems.first(where: { $0.name == "presetID" })?.value,
                  let id = UUID(uuidString: value),
                  [ExportPreset.Defaults.mp41080, ExportPreset.Defaults.mp4720, ExportPreset.Defaults.bestMP4].contains(id)
            else { return nil }
            self.urls = urls
            self.presetID = id
            self.startImmediately = true
            return
        }
        guard queryItems.first(where: { $0.name == "captureKind" }) == nil,
              let url = queryItems.first(where: { $0.name == "url" || $0.name == "text" })?.value,
              URLExtractor.webURL(url) != nil
        else { return nil }
        let presetID: UUID
        if let presetValue = queryItems.first(where: { $0.name == "presetID" })?.value {
            guard let explicitID = UUID(uuidString: presetValue) else { return nil }
            presetID = explicitID
        } else {
            // Older extension versions sent YouTube pages without a preset.
            guard URLExtractor.isYouTubeURL(url) else { return nil }
            presetID = ExportPreset.Defaults.bestMP4
        }
        self.urls = [URLExtractor.singleYouTubeVideoURL(url)]
        self.presetID = presetID
        self.startImmediately = ["1", "true"].contains(
            queryItems.first(where: { $0.name == "start" })?.value?.lowercased() ?? ""
        )
    }
}

struct BrowserCaptureSuggestion: Identifiable, Equatable {
    var id: String { url }
    var url: String
    var referrerURL: String?
    var userAgent: String?
    var kind: String
    var originURL: String?
    var contentType: String?
    var contentLength: Int64?
    var thumbnailURL: String?

    init?(deepLink: URL) {
        guard deepLink.scheme == "pullr" else { return nil }
        let components = URLComponents(url: deepLink, resolvingAgainstBaseURL: false)
        guard
            let url = components?.queryItems?.first(where: { $0.name == "url" || $0.name == "text" })?.value,
            URLExtractor.isSupportedURL(url),
            let kind = components?.queryItems?.first(where: { $0.name == "captureKind" })?.value,
            ["hls", "dash", "direct"].contains(kind)
        else { return nil }

        self.url = url
        self.referrerURL = components?.queryItems?.first { $0.name == "referrer" }?.value
        self.userAgent = components?.queryItems?.first { $0.name == "userAgent" }?.value
        self.kind = kind
        self.originURL = components?.queryItems?.first { $0.name == "origin" }?.value
        self.contentType = components?.queryItems?.first { $0.name == "contentType" }?.value
        self.contentLength = components?.queryItems?.first { $0.name == "contentLength" }?.value.flatMap(Int64.init)
        self.thumbnailURL = components?.queryItems?.first { $0.name == "thumbnailURL" }?.value.flatMap {
            Self.validatedThumbnailURL($0)
        }
    }

    var mediaHost: String {
        URL(string: url)?.host?.replacingOccurrences(of: "www.", with: "") ?? "media stream"
    }

    var pageHost: String? {
        URL(string: referrerURL ?? "")?.host?.replacingOccurrences(of: "www.", with: "")
    }

    var formatName: String {
        switch kind {
        case "hls": "HLS"
        case "dash": "MPEG-DASH"
        case "direct": "Direct video"
        default: "Media stream"
        }
    }

    static func validatedThumbnailURL(_ value: String, applicationSupportDirectory: URL? = nil) -> String? {
        if URLExtractor.isSupportedURL(value) { return value }
        guard let url = URL(string: value), url.isFileURL else { return nil }
        let appSupport = applicationSupportDirectory ?? (try? StorageLocation.applicationSupportDirectory())
        guard let root = appSupport?.appendingPathComponent("Thumbnails", isDirectory: true).standardizedFileURL else { return nil }
        let file = url.standardizedFileURL
        guard file.path.hasPrefix(root.path + "/"), FileManager.default.fileExists(atPath: file.path) else { return nil }
        return file.absoluteString
    }
}

enum BrowserCaptureProbeState: Equatable {
    case idle
    case loading
    case loaded(DownloadMetadata)
    case failed(String)
}
