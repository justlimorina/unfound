import SwiftUI
import UnfoundCore

struct TabBarView: View {
    @ObservedObject var viewModel: BrowserViewModel

    var body: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(viewModel.tabs) { tab in
                        let isActive = tab.id == viewModel.activeTabID
                        HStack(spacing: 6) {
                            Image(systemName: "folder.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                            Text(viewModel.tabTitle(for: tab))
                                .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                                .foregroundStyle(isActive ? .primary : .secondary)
                                .lineLimit(1)
                                .frame(maxWidth: 150)

                            Button {
                                viewModel.closeTab(id: tab.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 16, height: 16)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isActive ? Color(nsColor: .controlBackgroundColor) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(isActive ? Color.primary.opacity(0.12) : Color.clear, lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            viewModel.selectTab(id: tab.id)
                        }
                    }
                }
                .padding(.horizontal, 8)
            }

            Button {
                viewModel.newTab()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("New Tab (⌘T)")
            .padding(.trailing, 8)
        }
        .frame(height: 30)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.92))
    }
}

struct StatusBarView: View {
    @ObservedObject var tab: TabState
    @ObservedObject var settings: AppSettings
    @ObservedObject var clipboard: ClipboardStore

    private static let byteFormatter: ByteCountFormatter = {
        let bf = ByteCountFormatter()
        bf.countStyle = .file
        return bf
    }()

    var body: some View {
        HStack(spacing: 12) {
            let total = tab.displayedItems.count
            let selected = tab.selectedItems
            if selected.isEmpty {
                Text("\(total) \(total == 1 ? "item" : "items")")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            } else {
                let totalSize = selected.compactMap(\.size).reduce(0, +)
                let sizeNote = totalSize > 0 ? " (\(Self.byteFormatter.string(fromByteCount: totalSize)))" : ""
                Text("\(selected.count) of \(total) selected\(sizeNote)")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.primary.opacity(0.85))
            }

            if settings.showHiddenFiles {
                badge("Hidden: ON", icon: "eye")
            }

            if clipboard.operation == .cut && !clipboard.cutURLs.isEmpty {
                badge("Cut: \(clipboard.cutURLs.count)", icon: "scissors")
            }

            Spacer()

            if let free = tab.volumeFreeSpace {
                Text("\(Self.byteFormatter.string(fromByteCount: free)) available")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 26)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func badge(_ text: String, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10))
            Text(text)
                .font(.system(size: 10.5, weight: .medium))
        }
        .foregroundStyle(Color.accentColor)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            Capsule()
                .fill(Color.accentColor.opacity(0.14))
        )
    }
}

struct InspectorSheet: View {
    let item: FileItem
    let onCopyPath: (URL) -> Void
    @Environment(\.dismiss) private var dismiss

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .long
        df.timeStyle = .medium
        return df
    }()

    private static let byteFormatter: ByteCountFormatter = {
        let bf = ByteCountFormatter()
        bf.countStyle = .file
        return bf
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(nsImage: IconCache.shared.icon(for: item.url, size: 48))
                    .resizable()
                    .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(2)
                    Text(item.kindDescription)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 8) {
                infoRow("Path", item.url.path, monospaced: true)
                if let size = item.size {
                    infoRow("Size", "\(Self.byteFormatter.string(fromByteCount: size)) (\(size) bytes)")
                }
                infoRow("Permissions", item.posixPermissions, monospaced: true)
                if let created = item.createdDate {
                    infoRow("Created", Self.dateFormatter.string(from: created))
                }
                if let modified = item.modifiedDate {
                    infoRow("Modified", Self.dateFormatter.string(from: modified))
                }
            }

            Divider()

            HStack {
                Button("Copy Full Path") {
                    onCopyPath(item.url)
                }
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 440)
    }

    private func infoRow(_ label: String, _ value: String, monospaced: Bool = false) -> some View {
        GridRow {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 82, alignment: .trailing)
            Text(value)
                .font(monospaced ? .system(size: 11.5, design: .monospaced) : .system(size: 12))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
