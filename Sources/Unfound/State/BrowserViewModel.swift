import AppKit
import Combine
import Foundation
import UnfoundCore

@MainActor
public final class BrowserViewModel: ObservableObject {
    @Published public var tabs: [TabState]
    @Published public var activeTabID: UUID
    @Published public var mountedVolumes: [URL] = []
    @Published public var cloudDrives: [CloudDrive] = []
    @Published public var inspectorItem: FileItem?
    @Published public var pendingPermanentDelete: [FileItem]?
    @Published public var showSettings: Bool = false
    @Published public var toastMessage: String?

    public let settings: AppSettings
    public let clipboard: ClipboardStore
    public let fileService = FileSystemService()
    public let pathResolver = PathResolver()
    public let cloudDriveService = CloudDriveService()

    private var cancellables: Set<AnyCancellable> = []
    private var toastTask: Task<Void, Never>?
    private var cloudStorageWatcher: DirectoryWatcher?

    public init(
        initialDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        settings: AppSettings = .shared,
        clipboard: ClipboardStore = .shared
    ) {
        self.settings = settings
        self.clipboard = clipboard
        let firstTab = TabState(directory: initialDirectory.standardizedFileURL, foldersFirst: settings.foldersFirst)
        self.tabs = [firstTab]
        self.activeTabID = firstTab.id

        observeSettings()
        observeVolumes()
        refreshMountedVolumes()
        refreshCloudDrives()
        startCloudStorageWatcher()
        loadTab(firstTab)
    }

    public var activeTab: TabState {
        if let match = tabs.first(where: { $0.id == activeTabID }) {
            return match
        }
        return tabs[0]
    }

    public func tabTitle(for tab: TabState) -> String {
        let current = tab.currentDirectory.standardizedFileURL
        if let drive = cloudDrives.first(where: { $0.url.standardizedFileURL == current }) {
            return drive.name
        }
        return tab.title
    }

    private func observeSettings() {
        settings.$showHiddenFiles
            .dropFirst()
            .sink { [weak self] _ in
                guard let self else { return }
                self.loadTab(self.activeTab)
            }
            .store(in: &cancellables)

        settings.$foldersFirst
            .dropFirst()
            .sink { [weak self] foldersFirst in
                guard let self else { return }
                for tab in self.tabs {
                    tab.sortOption.foldersFirst = foldersFirst
                }
                self.loadTab(self.activeTab)
            }
            .store(in: &cancellables)

        settings.$customCloudDrives
            .dropFirst()
            .sink { [weak self] _ in self?.refreshCloudDrives() }
            .store(in: &cancellables)

        settings.$hiddenCloudDrivePaths
            .dropFirst()
            .sink { [weak self] _ in self?.refreshCloudDrives() }
            .store(in: &cancellables)

        settings.$showCloudDrives
            .dropFirst()
            .sink { [weak self] _ in self?.refreshCloudDrives() }
            .store(in: &cancellables)
    }

    private func observeVolumes() {
        let nc = NSWorkspace.shared.notificationCenter
        nc.publisher(for: NSWorkspace.didMountNotification)
            .merge(with: nc.publisher(for: NSWorkspace.didUnmountNotification))
            .merge(with: nc.publisher(for: NSWorkspace.didRenameVolumeNotification))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshMountedVolumes()
            }
            .store(in: &cancellables)
    }

    public func refreshMountedVolumes() {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeIsInternalKey, .volumeIsBrowsableKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        mountedVolumes = urls.filter { $0.path != "/" }
    }

    public func refreshCloudDrives() {
        guard settings.showCloudDrives else {
            cloudDrives = []
            return
        }
        cloudDrives = cloudDriveService.discoverCloudDrives(
            customDrives: settings.customCloudDrives,
            hiddenPaths: settings.hiddenCloudDrivePaths
        )
    }

    private func startCloudStorageWatcher() {
        let cloudRoot = cloudDriveService.cloudStorageRoot
        guard FileManager.default.fileExists(atPath: cloudRoot.path) else { return }
        cloudStorageWatcher?.stop()
        cloudStorageWatcher = DirectoryWatcher(url: cloudRoot, debounceInterval: 0.4) { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshCloudDrives()
            }
        }
    }

    public func stopWatchers() {
        cloudStorageWatcher?.stop()
        cloudStorageWatcher = nil
        for tab in tabs {
            tab.watcher?.stop()
        }
    }

    public func presentAddCustomCloudDrivePanel() {
        let panel = NSOpenPanel()
        panel.title = "Add Virtual / Cloud Drive"
        panel.message = "Select a mounted cloud drive folder (e.g., Google Drive, rclone mount, Cryptomator, NAS)."
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.directoryURL = FileManager.default.fileExists(atPath: cloudDriveService.cloudStorageRoot.path)
            ? cloudDriveService.cloudStorageRoot
            : FileManager.default.homeDirectoryForCurrentUser

        if panel.runModal() == .OK, let url = panel.url {
            let parsed = CloudDriveService.parseCloudStorageFolder(name: url.lastPathComponent, url: url)
            let custom = CloudDrive(
                name: parsed.name,
                accountLabel: parsed.accountLabel,
                provider: parsed.provider,
                url: url,
                isCustom: true
            )
            // Unhide if it was previously hidden
            settings.hiddenCloudDrivePaths.remove(url.standardizedFileURL.path)
            if !settings.customCloudDrives.contains(where: { $0.url.standardizedFileURL == custom.url.standardizedFileURL }) {
                settings.customCloudDrives.append(custom)
            }
            refreshCloudDrives()
            navigate(to: url)
            showToast("Added cloud drive: \(custom.name)")
        }
    }

    public func removeOrHideCloudDrive(_ drive: CloudDrive) {
        if drive.isCustom {
            settings.customCloudDrives.removeAll { $0.url.standardizedFileURL == drive.url.standardizedFileURL }
            showToast("Removed \(drive.name)")
        } else {
            settings.hiddenCloudDrivePaths.insert(drive.url.standardizedFileURL.path)
            showToast("Hidden \(drive.name) (restore in Settings)")
        }
        refreshCloudDrives()
    }

    public func downloadCloudItems(_ items: [FileItem]) {
        guard !items.isEmpty else { return }
        var started = 0
        for item in items {
            do {
                try fileService.startCloudDownload(at: item.url)
                started += 1
            } catch {
                showToast(error.localizedDescription)
                return
            }
        }
        if started > 0 {
            showToast("Downloading \(started) \(started == 1 ? "item" : "items") from cloud…")
            loadTab(activeTab, preserveSelection: true)
        }
    }

    public func evictCloudItems(_ items: [FileItem]) {
        guard !items.isEmpty else { return }
        var evicted = 0
        for item in items {
            do {
                try fileService.evictCloudCopy(at: item.url)
                evicted += 1
            } catch {
                showToast(error.localizedDescription)
                return
            }
        }
        if evicted > 0 {
            showToast("Freed local space for \(evicted) \(evicted == 1 ? "item" : "items")")
            loadTab(activeTab, preserveSelection: true)
        }
    }

    public func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }

    // MARK: - Loading & Watching

    public func loadTab(_ tab: TabState, preserveSelection: Bool = false) {
        let dir = tab.currentDirectory
        let showHidden = settings.showHiddenFiles
        let sort = tab.sortOption
        let previousSelection = tab.selectedIDs

        do {
            let items = try fileService.listDirectory(dir, showHidden: showHidden, sort: sort)
            tab.items = items
            tab.errorMessage = nil
            tab.volumeFreeSpace = fileService.volumeFreeSpace(for: dir)

            if preserveSelection {
                let valid = Set(items.map(\.id))
                tab.selectedIDs = previousSelection.intersection(valid)
            } else {
                tab.selectedIDs = []
                tab.lastSelectedID = nil
            }
        } catch {
            tab.items = []
            tab.errorMessage = error.localizedDescription
        }

        // Restart watcher for the directory
        tab.watcher?.stop()
        tab.watcher = DirectoryWatcher(url: dir) { [weak self, weak tab] in
            Task { @MainActor [weak self, weak tab] in
                guard let self, let tab else { return }
                if tab.renamingURL == nil {
                    self.loadTab(tab, preserveSelection: true)
                }
            }
        }
        objectWillChange.send()
    }

    public func refresh() {
        loadTab(activeTab, preserveSelection: true)
    }

    // MARK: - Navigation

    public func navigate(to url: URL, in targetTab: TabState? = nil) {
        let tab = targetTab ?? activeTab
        let resolved = url.standardizedFileURL

        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDir) else {
            showToast("Folder not found: \(resolved.path)")
            return
        }

        if !isDir.boolValue {
            NSWorkspace.shared.open(resolved)
            return
        }

        tab.renamingURL = nil
        tab.isEditingPath = false
        tab.searchQuery = ""
        tab.history.navigate(to: resolved)
        loadTab(tab)
    }

    public func navigateFromAddressBar(_ input: String) {
        let resolved = pathResolver.resolve(input, relativeTo: activeTab.currentDirectory)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDir) else {
            showToast("Path does not exist: \(resolved.path)")
            return
        }
        if isDir.boolValue {
            navigate(to: resolved)
        } else {
            // If user typed a file path, navigate to its parent and select that file!
            let parent = resolved.deletingLastPathComponent()
            navigate(to: parent)
            activeTab.selectedIDs = [resolved]
            activeTab.lastSelectedID = resolved
        }
    }

    public func goBack() {
        guard activeTab.history.goBack() != nil else { return }
        activeTab.renamingURL = nil
        loadTab(activeTab)
    }

    public func goForward() {
        guard activeTab.history.goForward() != nil else { return }
        activeTab.renamingURL = nil
        loadTab(activeTab)
    }

    public func goUp() {
        let current = activeTab.currentDirectory
        let parent = current.deletingLastPathComponent().standardizedFileURL
        guard parent != current else { return }
        navigate(to: parent)
        activeTab.selectedIDs = [current]
        activeTab.lastSelectedID = current
    }

    public func goHome() {
        navigate(to: FileManager.default.homeDirectoryForCurrentUser)
    }

    public func toggleSort(field: SortField) {
        activeTab.sortOption.toggle(field: field)
        activeTab.items = fileService.sortItems(activeTab.items, by: activeTab.sortOption)
        objectWillChange.send()
    }

    // MARK: - Tabs

    public func newTab(at directory: URL? = nil) {
        let dir = (directory ?? activeTab.currentDirectory).standardizedFileURL
        let tab = TabState(directory: dir, foldersFirst: settings.foldersFirst)
        tabs.append(tab)
        activeTabID = tab.id
        loadTab(tab)
    }

    public func selectTab(id: UUID) {
        guard tabs.contains(where: { $0.id == id }) else { return }
        activeTabID = id
        objectWillChange.send()
    }

    public func closeTab(id: UUID) {
        guard tabs.count > 1 else {
            NSApp.keyWindow?.performClose(nil)
            return
        }
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs[index].watcher?.stop()
        tabs.remove(at: index)
        if activeTabID == id {
            let nextIndex = min(index, tabs.count - 1)
            activeTabID = tabs[nextIndex].id
        }
        objectWillChange.send()
    }

    public func closeActiveTab() {
        closeTab(id: activeTabID)
    }

    // MARK: - Selection

    public func selectItem(_ item: FileItem, extending: Bool = false, toggling: Bool = false) {
        let tab = activeTab
        let displayed = tab.displayedItems

        if toggling {
            if tab.selectedIDs.contains(item.id) {
                tab.selectedIDs.remove(item.id)
            } else {
                tab.selectedIDs.insert(item.id)
            }
            tab.lastSelectedID = item.id
        } else if extending,
                  let anchor = tab.lastSelectedID,
                  let startIdx = displayed.firstIndex(where: { $0.id == anchor }),
                  let endIdx = displayed.firstIndex(where: { $0.id == item.id }) {
            let range = min(startIdx, endIdx)...max(startIdx, endIdx)
            tab.selectedIDs = Set(displayed[range].map(\.id))
        } else {
            tab.selectedIDs = [item.id]
            tab.lastSelectedID = item.id
        }

        updateQuickLookIfVisible()
        objectWillChange.send()
    }

    public func clearSelection() {
        activeTab.selectedIDs = []
        activeTab.lastSelectedID = nil
        activeTab.renamingURL = nil
        updateQuickLookIfVisible()
        objectWillChange.send()
    }

    public func selectAll() {
        let all = activeTab.displayedItems
        activeTab.selectedIDs = Set(all.map(\.id))
        activeTab.lastSelectedID = all.last?.id
        updateQuickLookIfVisible()
        objectWillChange.send()
    }

    public func moveSelection(delta: Int, extend: Bool = false) {
        let tab = activeTab
        let items = tab.displayedItems
        guard !items.isEmpty else { return }

        let currentIndex: Int
        if let last = tab.lastSelectedID, let idx = items.firstIndex(where: { $0.id == last }) {
            currentIndex = idx
        } else if let firstSelected = tab.selectedIDs.first, let idx = items.firstIndex(where: { $0.id == firstSelected }) {
            currentIndex = idx
        } else {
            currentIndex = delta > 0 ? -1 : items.count
        }

        let targetIndex = max(0, min(items.count - 1, currentIndex + delta))
        let target = items[targetIndex]
        if extend {
            tab.selectedIDs.insert(target.id)
            tab.lastSelectedID = target.id
        } else {
            tab.selectedIDs = [target.id]
            tab.lastSelectedID = target.id
        }
        updateQuickLookIfVisible()
        objectWillChange.send()
    }

    // MARK: - File Actions

    public func openSelected() {
        let selected = activeTab.selectedItems
        guard !selected.isEmpty else { return }
        if selected.count == 1, let single = selected.first {
            openItem(single)
        } else {
            for item in selected {
                if item.isBrowsableFolder {
                    newTab(at: item.url)
                } else {
                    NSWorkspace.shared.open(item.url)
                }
            }
        }
    }

    public func openItem(_ item: FileItem) {
        if item.isBrowsableFolder {
            navigate(to: item.url)
        } else {
            NSWorkspace.shared.open(item.url)
        }
    }

    public func openItem(_ item: FileItem, withApp appURL: URL) {
        let config = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open([item.url], withApplicationAt: appURL, configuration: config)
    }

    public func openInTerminal(url: URL? = nil) {
        let target: URL
        if let url {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                target = url
            } else {
                target = url.deletingLastPathComponent()
            }
        } else if let first = activeTab.selectedItems.first, first.isBrowsableFolder {
            target = first.url
        } else {
            target = activeTab.currentDirectory
        }
        TerminalLauncher.openTerminal(at: target, preference: settings.terminalPreference)
    }

    public func revealInFinder(_ urls: [URL]) {
        let targets = urls.isEmpty ? [activeTab.currentDirectory] : urls
        NSWorkspace.shared.activateFileViewerSelecting(targets)
    }

    public func createNewFolder() {
        do {
            let created = try fileService.createFolder(in: activeTab.currentDirectory)
            loadTab(activeTab)
            activeTab.selectedIDs = [created]
            activeTab.lastSelectedID = created
            activeTab.renamingURL = created
            objectWillChange.send()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func createNewEmptyFile() {
        do {
            let created = try fileService.createEmptyFile(in: activeTab.currentDirectory)
            loadTab(activeTab)
            activeTab.selectedIDs = [created]
            activeTab.lastSelectedID = created
            activeTab.renamingURL = created
            objectWillChange.send()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func beginRenameSelected() {
        guard let item = activeTab.selectedItems.first else { return }
        activeTab.renamingURL = item.url
        objectWillChange.send()
    }

    public func beginRename(item: FileItem) {
        activeTab.selectedIDs = [item.id]
        activeTab.lastSelectedID = item.id
        activeTab.renamingURL = item.url
        objectWillChange.send()
    }

    public func commitRename(url: URL, newName: String) {
        activeTab.renamingURL = nil
        do {
            let renamed = try fileService.rename(itemAt: url, to: newName)
            loadTab(activeTab)
            activeTab.selectedIDs = [renamed]
            activeTab.lastSelectedID = renamed
            objectWillChange.send()
        } catch {
            showToast(error.localizedDescription)
            loadTab(activeTab, preserveSelection: true)
        }
    }

    public func cancelRename() {
        activeTab.renamingURL = nil
        objectWillChange.send()
    }

    // MARK: - Clipboard (Cut / Copy / Paste)

    public func cutSelected() {
        let urls = activeTab.selectedItems.map(\.url)
        guard !urls.isEmpty else { return }
        clipboard.cut(urls: urls)
        showToast("Cut \(urls.count) \(urls.count == 1 ? "item" : "items")")
        objectWillChange.send()
    }

    public func copySelected() {
        let urls = activeTab.selectedItems.map(\.url)
        guard !urls.isEmpty else { return }
        clipboard.copy(urls: urls)
        showToast("Copied \(urls.count) \(urls.count == 1 ? "item" : "items")")
        objectWillChange.send()
    }

    public func pasteIntoCurrentFolder() {
        let payload = clipboard.currentPastePayload()
        guard !payload.urls.isEmpty else {
            showToast("Clipboard has no files")
            return
        }

        let destination = activeTab.currentDirectory
        do {
            if payload.isCut {
                let moved = try fileService.moveItems(payload.urls, to: destination, conflictPolicy: .keepBoth)
                clipboard.clearCutState()
                loadTab(activeTab)
                activeTab.selectedIDs = Set(moved)
                showToast("Moved \(moved.count) \(moved.count == 1 ? "item" : "items")")
            } else {
                let copied = try fileService.copyItems(payload.urls, to: destination, conflictPolicy: .keepBoth)
                loadTab(activeTab)
                activeTab.selectedIDs = Set(copied)
                showToast("Copied \(copied.count) \(copied.count == 1 ? "item" : "items")")
            }
            objectWillChange.send()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func duplicateSelected() {
        let urls = activeTab.selectedItems.map(\.url)
        guard !urls.isEmpty else { return }
        do {
            let duplicated = try fileService.copyItems(urls, to: activeTab.currentDirectory, conflictPolicy: .keepBoth)
            loadTab(activeTab)
            activeTab.selectedIDs = Set(duplicated)
            objectWillChange.send()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func copySelectedPath() {
        let items = activeTab.selectedItems
        let text: String
        if items.isEmpty {
            text = activeTab.currentDirectory.path
        } else {
            text = items.map(\.url.path).joined(separator: "\n")
        }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        showToast("Copied path")
    }

    public func copyPath(_ url: URL) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(url.path, forType: .string)
        showToast("Copied: \(url.path)")
    }

    // MARK: - Trash / Delete

    public func trashSelected() {
        let items = activeTab.selectedItems
        guard !items.isEmpty else { return }
        do {
            try fileService.trashItems(items.map(\.url))
            loadTab(activeTab)
            showToast("Moved \(items.count) \(items.count == 1 ? "item" : "items") to Trash")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func requestPermanentDelete() {
        let items = activeTab.selectedItems
        guard !items.isEmpty else { return }
        pendingPermanentDelete = items
    }

    public func confirmPermanentDelete() {
        guard let items = pendingPermanentDelete else { return }
        pendingPermanentDelete = nil
        do {
            try fileService.permanentlyDeleteItems(items.map(\.url))
            loadTab(activeTab)
            showToast("Permanently deleted \(items.count) \(items.count == 1 ? "item" : "items")")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    // MARK: - Quick Look, Inspector, Sidebar, Drag & Drop

    public func toggleQuickLook() {
        let urls = activeTab.selectedItems.map(\.url)
        QuickLookCoordinator.shared.toggle(urls: urls)
    }

    public func updateQuickLookIfVisible() {
        let urls = activeTab.selectedItems.map(\.url)
        QuickLookCoordinator.shared.updateSelection(urls: urls)
    }

    public func showInspectorForSelection() {
        if let first = activeTab.selectedItems.first {
            inspectorItem = first
        } else if let current = fileService.inspectItem(at: activeTab.currentDirectory) {
            inspectorItem = current
        }
    }

    public func toggleHiddenFiles() {
        settings.showHiddenFiles.toggle()
        showToast(settings.showHiddenFiles ? "Showing hidden files" : "Hidden files hidden")
    }

    public func pinToSidebar(_ url: URL) {
        let normalized = url.standardizedFileURL
        guard !settings.pinnedBookmarks.contains(normalized) else { return }
        settings.pinnedBookmarks.append(normalized)
        showToast("Pinned \(normalized.lastPathComponent)")
    }

    public func unpinFromSidebar(_ url: URL) {
        settings.pinnedBookmarks.removeAll { $0.standardizedFileURL == url.standardizedFileURL }
    }

    public func ejectVolume(_ url: URL) {
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: url)
            if activeTab.currentDirectory.path.hasPrefix(url.path) {
                goHome()
            }
            refreshMountedVolumes()
            showToast("Ejected \(url.lastPathComponent)")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func handleDrop(urls: [URL], onto destination: URL, copy: Bool = false) {
        let validSources = urls.filter { $0.standardizedFileURL != destination.standardizedFileURL }
        guard !validSources.isEmpty else { return }
        do {
            if copy {
                _ = try fileService.copyItems(validSources, to: destination, conflictPolicy: .keepBoth)
                showToast("Copied \(validSources.count) item(s)")
            } else {
                _ = try fileService.moveItems(validSources, to: destination, conflictPolicy: .keepBoth)
                showToast("Moved \(validSources.count) item(s)")
            }
            loadTab(activeTab, preserveSelection: true)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    // MARK: - Unified Shortcut Action Dispatcher

    public func perform(action: ShortcutAction) {
        switch action {
        case .editPath:
            activeTab.isEditingPath = true
            objectWillChange.send()
        case .openItem:
            openSelected()
        case .renameItem:
            beginRenameSelected()
        case .trashItem:
            trashSelected()
        case .permanentDelete:
            requestPermanentDelete()
        case .quickLook:
            toggleQuickLook()
        case .cut:
            cutSelected()
        case .copy:
            copySelected()
        case .paste:
            pasteIntoCurrentFolder()
        case .copyPath:
            copySelectedPath()
        case .toggleHiddenFiles:
            toggleHiddenFiles()
        case .goUp:
            goUp()
        case .goBack:
            goBack()
        case .goForward:
            goForward()
        case .goHome:
            goHome()
        case .newFolder:
            createNewFolder()
        case .newEmptyFile:
            createNewEmptyFile()
        case .newTab:
            newTab()
        case .closeTab:
            closeActiveTab()
        case .focusSearch:
            activeTab.isSearchVisible = true
            objectWillChange.send()
        case .openTerminal:
            openInTerminal()
        case .getInfo:
            showInspectorForSelection()
        case .refresh:
            refresh()
        case .selectAll:
            selectAll()
        }
    }
}
