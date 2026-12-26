import SwiftUI

struct ToolbarView: View {
    @EnvironmentObject private var store: AppStore
    @Binding var isInspectorPresented: Bool
    @Binding var search: String
    @State private var link = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                Text("Downloads")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .tracking(-0.6)
                    .fixedSize()
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                    TextField("", text: $search)
                        .textFieldStyle(.plain)
                        .tint(AppTheme.subtleAccent)
                        .foregroundStyle(AppTheme.primaryText)
                        .fieldHint("Search", isEmpty: search.isEmpty)
                    if !search.isEmpty {
                        Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel("Clear search")
                    }
                }
                .foregroundStyle(AppTheme.secondaryText)
                .padding(.horizontal, 9)
                .frame(minWidth: 70, maxWidth: 176, minHeight: 30)
                .background(AppTheme.controlFill, in: RoundedRectangle(cornerRadius: 9))
                HStack(spacing: 2) {
                    ForEach(QueueViewMode.allCases) { mode in
                        Button { store.queueViewMode = mode } label: {
                            Image(systemName: mode.systemImage)
                                .frame(width: 30, height: 26)
                                .foregroundStyle(mode == store.queueViewMode ? AppTheme.subtleAccent : AppTheme.secondaryText)
                                .background(mode == store.queueViewMode ? AppTheme.controlFill : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(mode.title)
                        .accessibilityAddTraits(mode == store.queueViewMode ? .isSelected : [])
                        .help(mode.title)
                    }
                }
                .padding(2)
                .background(AppTheme.controlFill, in: RoundedRectangle(cornerRadius: 9))
                Button { isInspectorPresented.toggle() } label: {
                    Image(systemName: "sidebar.trailing")
                        .foregroundStyle(isInspectorPresented ? AppTheme.subtleAccent : AppTheme.secondaryText)
                        .frame(width: 26, height: 30)
                }
                .buttonStyle(.plain)
                .disabled(store.items.isEmpty)
                .help(isInspectorPresented ? "Hide inspector" : "Show inspector")
                .accessibilityLabel(isInspectorPresented ? "Hide inspector" : "Show inspector")
            }
            HStack(spacing: 10) {
                Image(systemName: "link").foregroundStyle(AppTheme.subtleAccent)
                TextField("", text: $link)
                    .textFieldStyle(.plain)
                    .tint(AppTheme.subtleAccent)
                    .focused($focused)
                    .onSubmit(addLinks)
                    .frame(minWidth: 78)
                    .fieldHint("Video or playlist link", isEmpty: link.isEmpty)
                if !link.isEmpty {
                    Button { link = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(AppTheme.secondaryText).accessibilityLabel("Clear link")
                }
                Divider().frame(height: 16)
                Menu {
                    Picker("Default format", selection: Binding(
                        get: { store.defaultPresetID },
                        set: { store.settings.preferredPresetID = $0; store.saveSettings() }
                    )) {
                        ForEach(store.visiblePresets) { preset in Text(preset.name).tag(preset.id) }
                    }
                } label: {
                    Text(formatLabel).font(.callout.weight(.medium)).lineLimit(1)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityLabel("Default format")
                .help("Format for new downloads")
                Button(action: addLinks) {
                    Label(link.isEmpty ? "Paste" : "Add", systemImage: link.isEmpty ? "doc.on.clipboard" : "plus")
                }
                .buttonStyle(LibraryAction(primary: true))
                .fixedSize()
            }
            .padding(.leading, 14)
            .padding(.trailing, 7)
            .frame(height: 50)
            .background(AppTheme.glassTint, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(focused ? AppTheme.subtleAccent : AppTheme.panelStroke))
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    private var formatLabel: String {
        switch store.defaultPresetID {
        case ExportPreset.Defaults.mp41080: "1080p MP4"
        case ExportPreset.Defaults.mp4720: "720p MP4"
        case ExportPreset.Defaults.bestMP4: "Best HEVC"
        default: String((store.preset(id: store.defaultPresetID)?.name ?? "Format").prefix(15))
        }
    }

    private func addLinks() {
        let value = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty {
            store.addFromClipboard()
        } else if !store.addURLs(from: value, source: "link field").isEmpty {
            link = ""
        }
    }
}

private extension View {
    // AppKit dims TextField prompts a second time in a dark window.
    func fieldHint(_ label: String, isEmpty: Bool) -> some View {
        accessibilityLabel(label)
            .overlay(alignment: .leading) {
                if isEmpty {
                    Text(label)
                        .lineLimit(1)
                        .foregroundStyle(AppTheme.secondaryText)
                        .padding(.leading, 2)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

struct PasteURLsSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Paste multiple links")
                .font(.title3.weight(.semibold))
                .foregroundStyle(AppTheme.primaryText)

            Text("Add one link per line. Pullr will inspect each source before downloading.")
                .font(.callout)
                .foregroundStyle(AppTheme.secondaryText)

            TextEditor(text: $text)
                .font(.system(.body, design: .monospaced))
                .frame(width: 520, height: 180)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(AppTheme.thumbnailFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(AppTheme.panelStroke, lineWidth: 1)
                }
                .accessibilityLabel("Links to add")

            HStack {
                Text("Supports HTTP, HTTPS, M3U8, and sites handled by yt-dlp.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)

                Spacer()

                Button("Cancel") {
                    dismiss()
                }

                Button("Add links") {
                    store.selectedSection = .downloads
                    store.addURLs(from: text)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(AppTheme.accent)
                .keyboardShortcut(.return, modifiers: [.command])
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(minWidth: 560)
        .background(AppTheme.panelFill)
        .preferredColorScheme(.dark)
    }
}
