import AppKit
import SwiftUI
import UniformTypeIdentifiers
import UnfoundCore

struct FileListView: View {
    @ObservedObject var viewModel: BrowserViewModel
    @ObservedObject var tab: TabState
    @ObservedObject var clipboard: ClipboardStore

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short
        return df
    }()

    private static let byteFormatter: ByteCountFormatter = {
        let bf = ByteCountFormatter()
        bf.countStyle = .file
        return bf
    }()

    var body: some View {
        VStack(spacing: 0) {
            columnHeader
            Divider()

            let items = tab.displayedItems
            if let error = tab.errorMessage {
                emptyState(icon: "exclamationmark.triangle.fill", title: "Cannot Open Folder", subtitle: error)
            } else if items.isEmpty {
                emptyState(
                    icon: tab.searchQuery.isEmpty ? "folder" : "magnifyingglass",
                    title: tab.searchQuery.isEmpty ? "Empty Folder" : "No Matching Items",
                    subtitle: tab.searchQuery.isEmpty ? "Right-click or press ⇧⌘N to create a folder." : "Try clearing the filter box."
                )
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 1) {
                            ForEach(items) { item in
                                FileListRow(
                                    item: item,
                                    isSelected: tab.selectedIDs.contains(item.id),
                                    isCut: clipboard.isCut(item.url),
                                    isRenaming: tab.renamingURL == item.url,
                                    formattedDate: item.modifiedDate.map { Self.dateFormatter.string(from: $0) } ?? "—",
                                    formattedSize: item.size.map { Self.byteFormatter.string(fromByteCount: $0) } ?? "—",
                                    viewModel: viewModel
                                )
                                .id(item.id)
                            }
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 6)
                    }
                    .onChange(of: tab.lastSelectedID) { _, newID in
                        if let newID {
                            withAnimation(.easeInOut(duration: 0.12)) {
                                proxy.scrollTo(newID)
                            }
                        }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    viewModel.clearSelection()
                }
                .contextMenu {
                    BackgroundContextMenu(viewModel: viewModel)
                }
                .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                    loadDroppedFileURLs(from: providers) { urls in
                        viewModel.handleDrop(urls: urls, onto: tab.currentDirectory)
                    }
                    return true
                }
            }
        }
        .background(Color(nsColor: .textBackgroundColor).opacity(0.6))
    }

    private var columnHeader: some View {
        HStack(spacing: 0) {
            headerColumn(.name, title: "Name", alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            headerColumn(.dateModified, title: "Date Modified", alignment: .leading)
                .frame(width: 170, alignment: .leading)
            headerColumn(.size, title: "Size", alignment: .trailing)
                .frame(width: 90, alignment: .trailing)
            headerColumn(.kind, title: "Kind", alignment: .leading)
                .frame(width: 145, alignment: .leading)
                .padding(.leading, 14)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
    }

    private func headerColumn(_ field: SortField, title: String, alignment: Alignment) -> some View {
        Button {
            viewModel.toggleSort(field: field)
        } label: {
            HStack(spacing: 4) {
                if alignment == .trailing { Spacer(minLength: 0) }
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(tab.sortOption.field == field ? .primary : .secondary)
                if tab.sortOption.field == field {
                    Image(systemName: tab.sortOption.ascending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                if alignment == .leading { Spacer(minLength: 0) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func emptyState(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 34))
                .foregroundStyle(.secondary.opacity(0.6))
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.85))
            Text(subtitle)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .contextMenu {
            BackgroundContextMenu(viewModel: viewModel)
        }
    }
}

private struct FileListRow: View {
    let item: FileItem
    let isSelected: Bool
    let isCut: Bool
    let isRenaming: Bool
    let formattedDate: String
    let formattedSize: String
    @ObservedObject var viewModel: BrowserViewModel

    @State private var isDropTargeted = false

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(nsImage: IconCache.shared.icon(for: item.url, size: 18))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 18, height: 18)

                if isRenaming {
                    InlineRenameField(
                        initialName: item.name,
                        stemLength: item.editableStemLength,
                        onCommit: { newName in
                            viewModel.commitRename(url: item.url, newName: newName)
                        },
                        onCancel: {
                            viewModel.cancelRename()
                        }
                    )
                    .frame(height: 22)
                } else {
                    HStack(spacing: 5) {
                        Text(item.name)
                            .font(.system(size: 13))
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if item.isSymlink {
                            Image(systemName: "arrowshape.turn.up.right.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(isSelected ? Color.white.opacity(0.8) : Color.secondary)
                        }
                        if item.cloudStatus == .cloudOnly {
                            Image(systemName: "icloud.and.arrow.down")
                                .font(.system(size: 11))
                                .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.cyan.opacity(0.85))
                                .help("Online-only cloud file (not downloaded locally)")
                        } else if item.cloudStatus == .downloading {
                            Image(systemName: "arrow.down.circle")
                                .font(.system(size: 11))
                                .foregroundStyle(isSelected ? Color.white : Color.accentColor)
                                .help("Downloading from cloud…")
                        } else if item.cloudStatus == .uploading {
                            Image(systemName: "arrow.up.circle")
                                .font(.system(size: 11))
                                .foregroundStyle(isSelected ? Color.white : Color.accentColor)
                                .help("Uploading to cloud…")
                        }
                    }
                }
                Spacer(minLength: 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(formattedDate)
                .font(.system(size: 12))
                .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
                .lineLimit(1)
                .frame(width: 170, alignment: .leading)

            Text(formattedSize)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
                .lineLimit(1)
                .frame(width: 90, alignment: .trailing)

            Text(item.kindDescription)
                .font(.system(size: 12))
                .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: 145, alignment: .leading)
                .padding(.leading, 14)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .opacity(isCut ? 0.42 : (item.isHidden ? 0.68 : 1.0))
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    isDropTargeted
                        ? Color.accentColor.opacity(0.35)
                        : (isSelected ? Color.accentColor.opacity(0.82) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(isDropTargeted ? Color.accentColor : Color.clear, lineWidth: 1.5)
        )
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            viewModel.openItem(item)
        }
        .onTapGesture(count: 1) {
            let flags = NSApp.currentEvent?.modifierFlags ?? []
            viewModel.selectItem(
                item,
                extending: flags.contains(.shift),
                toggling: flags.contains(.command)
            )
            // Ensure focus leaves any text field so F2/Enter/Space/Delete work right away
            if let window = NSApp.keyWindow, KeyEventMonitor.isEditingText(in: window), !isRenaming {
                window.makeFirstResponder(nil)
            }
        }
        .onDrag {
            NSItemProvider(object: item.url as NSURL)
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            guard item.isBrowsableFolder else { return false }
            loadDroppedFileURLs(from: providers) { urls in
                viewModel.handleDrop(urls: urls, onto: item.url)
            }
            return true
        }
        .contextMenu {
            FileItemContextMenu(item: item, viewModel: viewModel)
        }
    }
}
