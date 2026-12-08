import AppKit
import SwiftUI
import UnfoundCore

struct FileItemContextMenu: View {
    let item: FileItem
    @ObservedObject var viewModel: BrowserViewModel

    var body: some View {
        let selectedCount = viewModel.activeTab.selectedIDs.contains(item.id)
            ? max(1, viewModel.activeTab.selectedIDs.count)
            : 1

        Button("Open") {
            ensureSelected()
            viewModel.openSelected()
        }

        if item.isBrowsableFolder {
            Button("Open in New Tab") {
                viewModel.newTab(at: item.url)
            }
        } else {
            let apps = TerminalLauncher.applicationsForOpening(item.url)
            if !apps.isEmpty {
                Menu("Open With") {
                    ForEach(apps) { app in
                        Button(app.name) {
                            viewModel.openItem(item, withApp: app.appURL)
                        }
                    }
                }
            }
        }

        Button("Quick Look") {
            ensureSelected()
            viewModel.toggleQuickLook()
        }

        if item.cloudStatus == .cloudOnly {
            Button("Download Now") {
                ensureSelected()
                viewModel.downloadCloudItems(viewModel.activeTab.selectedItems)
            }
        } else if item.cloudStatus == .synced {
            Button("Remove Local Download") {
                ensureSelected()
                viewModel.evictCloudItems(viewModel.activeTab.selectedItems)
            }
        }

        Divider()

        Button(selectedCount > 1 ? "Cut \(selectedCount) Items" : "Cut") {
            ensureSelected()
            viewModel.cutSelected()
        }

        Button(selectedCount > 1 ? "Copy \(selectedCount) Items" : "Copy") {
            ensureSelected()
            viewModel.copySelected()
        }

        if item.isBrowsableFolder && viewModel.clipboard.hasPasteableFiles() {
            Button("Paste Into Folder") {
                let payload = viewModel.clipboard.currentPastePayload()
                viewModel.handleDrop(urls: payload.urls, onto: item.url, copy: !payload.isCut)
                if payload.isCut { viewModel.clipboard.clearCutState() }
            }
        }

        Button("Duplicate") {
            ensureSelected()
            viewModel.duplicateSelected()
        }

        if selectedCount == 1 {
            Button("Rename") {
                viewModel.beginRename(item: item)
            }
        }

        Divider()

        Button("Copy Full Path") {
            ensureSelected()
            viewModel.copySelectedPath()
        }

        Button("Open in Terminal") {
            viewModel.openInTerminal(url: item.url)
        }

        if item.isBrowsableFolder {
            Button("Pin to Sidebar") {
                viewModel.pinToSidebar(item.url)
            }
        }

        Button("Get Info") {
            viewModel.inspectorItem = item
        }

        Button("Reveal in Finder") {
            ensureSelected()
            viewModel.revealInFinder(viewModel.activeTab.selectedItems.map(\.url))
        }

        Divider()

        Button(selectedCount > 1 ? "Move \(selectedCount) Items to Trash" : "Move to Trash", role: .destructive) {
            ensureSelected()
            viewModel.trashSelected()
        }
    }

    private func ensureSelected() {
        if !viewModel.activeTab.selectedIDs.contains(item.id) {
            viewModel.selectItem(item)
        }
    }
}

struct BackgroundContextMenu: View {
    @ObservedObject var viewModel: BrowserViewModel

    var body: some View {
        Button("New Folder") {
            viewModel.createNewFolder()
        }
        Button("New Empty File") {
            viewModel.createNewEmptyFile()
        }
        if viewModel.clipboard.hasPasteableFiles() {
            Divider()
            Button("Paste") {
                viewModel.pasteIntoCurrentFolder()
            }
        }
        Divider()
        Button("Open in Terminal") {
            viewModel.openInTerminal(url: viewModel.activeTab.currentDirectory)
        }
        Button("Copy Folder Path") {
            viewModel.copyPath(viewModel.activeTab.currentDirectory)
        }
        Button("Pin Folder to Sidebar") {
            viewModel.pinToSidebar(viewModel.activeTab.currentDirectory)
        }
        Button("Reveal in Finder") {
            viewModel.revealInFinder([viewModel.activeTab.currentDirectory])
        }
        Divider()
        Button("Refresh") {
            viewModel.refresh()
        }
        Button("Get Folder Info") {
            viewModel.inspectorItem = viewModel.fileService.inspectItem(at: viewModel.activeTab.currentDirectory)
        }
    }
}
