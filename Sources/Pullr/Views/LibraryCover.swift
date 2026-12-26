import SwiftUI

struct LibraryCover: View {
    @EnvironmentObject private var store: AppStore
    let item: DownloadItem
    let selected: Bool
    let select: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Button(action: select) {
                ThumbnailPlaceholder(item: item)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay(alignment: .bottomLeading) {
                        HStack(spacing: 5) {
                            Image(systemName: item.status.systemImage).foregroundStyle(statusColor)
                            Text(item.status.title)
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 8).frame(height: 21)
                        .background(.black.opacity(0.74), in: Capsule())
                        .padding(8)
                        .accessibilityHidden(true)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(selected ? AppTheme.subtleAccent : .white.opacity(hovering ? 0.48 : 0.09),
                                          lineWidth: selected ? 2 : 1)
                    }
                    .overlay(alignment: .bottom) {
                        if !item.status.isTerminal && item.status != .waiting {
                            PullrProgressBar(progress: item.progress, status: item.status).padding(.horizontal, 12)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Inspect \(item.displayTitle), \(item.status.title)")
            .accessibilityAddTraits(selected ? .isSelected : [])
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.displayTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text(item.speed ?? item.uploader ?? item.domain)
                        .font(.caption).lineLimit(1)
                        .foregroundStyle(AppTheme.secondaryText)
                }
                Spacer(minLength: 0)
                if let path = item.outputPath, item.status == .completed {
                    action("folder", "Show in Finder") { store.openInFinder(path: path) }
                } else if item.status == .failed || item.status == .cancelled {
                    action("arrow.clockwise", "Retry download") { store.retry(item) }
                } else if store.activeItemIDs.contains(item.id) {
                    action(item.status == .paused ? "play.fill" : "pause.fill", item.status == .paused ? "Resume" : "Pause") {
                        item.status == .paused ? store.resume(item) : store.pause(item)
                    }
                }
            }
        }
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Show details", action: select)
            if store.activeItemIDs.contains(item.id) {
                Button("Cancel download", role: .destructive) { store.cancel(item) }
            } else {
                Button("Remove from queue", role: .destructive) { store.remove(item) }
            }
        }
    }

    private func action(_ symbol: String, _ label: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) { Image(systemName: symbol).frame(width: 24, height: 24) }
            .buttonStyle(.plain).foregroundStyle(hovering ? AppTheme.subtleAccent : AppTheme.secondaryText)
            .help(label).accessibilityLabel(label)
    }

    private var statusColor: Color {
        switch item.status {
        case .failed: AppTheme.danger
        case .cancelled, .paused: AppTheme.warning
        default: AppTheme.subtleAccent
        }
    }
}
