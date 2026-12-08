import AppKit
import SwiftUI
import UniformTypeIdentifiers
import UnfoundCore

struct FileGridView: View {
    @ObservedObject var viewModel: BrowserViewModel
    @ObservedObject var tab: TabState
    @ObservedObject var clipboard: ClipboardStore

    private let columns = [
        GridItem(.adaptive(minimum: 112, maximum: 136), spacing: 10, alignment: .top)
    ]

    var body: some View {
        let items = tab.displayedItems
        Group {
            if let error = tab.errorMessage {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.secondary)
                    Text(error).foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if items.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "folder")
                        .font(.system(size: 34))
                        .foregroundStyle(.secondary.opacity(0.6))
                    Text(tab.searchQuery.isEmpty ? "Empty Folder" : "No Matching Items")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .contextMenu { BackgroundContextMenu(viewModel: viewModel) }
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(items) { item in
                            FileGridTile(
                                item: item,
                                isSelected: tab.selectedIDs.contains(item.id),
                                isCut: clipboard.isCut(item.url),
                                isRenaming: tab.renamingURL == item.url,
                                viewModel: viewModel
                            )
                        }
                    }
                    .padding(14)
                }
                .contentShape(Rectangle())
                .onTapGesture { viewModel.clearSelection() }
                .contextMenu { BackgroundContextMenu(viewModel: viewModel) }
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
}

private struct FileGridTile: View {
    let item: FileItem
    let isSelected: Bool
    let isCut: Bool
    let isRenaming: Bool
    @ObservedObject var viewModel: BrowserViewModel

    @State private var previewImage: NSImage?
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                Image(nsImage: previewImage ?? IconCache.shared.icon(for: item.url, size: 64))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                if item.cloudStatus == .cloudOnly {
                    Image(systemName: "icloud.and.arrow.down.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.cyan)
                        .padding(3)
                        .background(Circle().fill(Color.black.opacity(0.72)))
                        .offset(x: 4, y: 2)
                } else if item.cloudStatus == .downloading {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.accentColor)
                        .padding(2)
                        .background(Circle().fill(Color.black.opacity(0.72)))
                        .offset(x: 4, y: 2)
                }
            }
            .frame(width: 68, height: 64)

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
                .frame(width: 108, height: 22)
            } else {
                Text(item.name)
                    .font(.system(size: 12))
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(isSelected ? Color.accentColor : Color.clear)
                    )
            }
        }
        .frame(width: 112)
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .opacity(isCut ? 0.42 : (item.isHidden ? 0.68 : 1.0))
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    isDropTargeted
                        ? Color.accentColor.opacity(0.35)
                        : (isSelected ? Color.accentColor.opacity(0.22) : Color.clear)
                )
        )
        .contentShape(Rectangle())
        .onAppear {
            if !item.isBrowsableFolder && item.cloudStatus != .cloudOnly {
                IconCache.shared.thumbnail(for: item.url, size: 64) { img in
                    previewImage = img
                }
            }
        }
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
