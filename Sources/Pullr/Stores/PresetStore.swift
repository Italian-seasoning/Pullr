import Foundation

final class PresetStore {
    private let fileURL: URL
    private let decoder = JSONDecoder()
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let directory = (try? StorageLocation.applicationSupportDirectory())
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.fileURL = directory.appendingPathComponent("presets.json")
        }
    }

    func load() -> [ExportPreset] {
        guard
            let data = try? Data(contentsOf: fileURL),
            let presets = try? decoder.decode([ExportPreset].self, from: data),
            !presets.isEmpty
        else {
            return ExportPreset.defaultPresets
        }

        return reconcileDefaults(in: presets)
    }

    func save(_ presets: [ExportPreset]) {
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? encoder.encode(presets) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }

    func resetDefaults() -> [ExportPreset] {
        let presets = ExportPreset.defaultPresets
        save(presets)
        return presets
    }

    private func reconcileDefaults(in presets: [ExportPreset]) -> [ExportPreset] {
        let defaults = Dictionary(uniqueKeysWithValues: ExportPreset.defaultPresets.map { ($0.id, $0) })
        let updated = presets.map { saved -> ExportPreset in
            guard let current = defaults[saved.id], saved.isDefault else { return saved }
            var result = saved
            if saved.kind == .video, current.kind == .video {
                let oldSelector = current.maxHeight.map { "bv*[height<=\($0)]+ba/b[height<=?\($0)]" } ?? "bv*+ba/b"
                let oldSort = saved.id == ExportPreset.Defaults.storageSaver ? ["-S", "res:720,+size,+br"] : []
                let legacy = [oldSelector, oldSelector.replacingOccurrences(of: "<=?", with: "<=")]
                guard legacy.contains(where: { saved.customArguments == ["-f", $0] + oldSort + ["--merge-output-format", "mp4"] })
                else { return saved }
                result.formatSelector = current.formatSelector
                result.customArguments = current.customArguments
                if ["Best MP4", "1080p MP4", "720p MP4"].contains(saved.name) { result.name = current.name }
                if !current.isVisibleInDropdown { result.isVisibleInDropdown = false }
            } else if saved.id == ExportPreset.Defaults.bestYouTubeAudio {
                result.formatSelector = current.formatSelector
                result.forceSingleItem = current.forceSingleItem
                result.customArguments = current.customArguments
            }
            return result
        }
        let savedIDs = Set(updated.map(\.id))
        return updated + ExportPreset.defaultPresets.filter { !savedIDs.contains($0.id) }
    }
}
