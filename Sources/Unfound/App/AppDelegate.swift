import AppKit
import SwiftUI
import UnfoundCore

@MainActor
final class BrowserWindowController: NSWindowController, NSWindowDelegate {
    let viewModel: BrowserViewModel

    init(initialDirectory: URL) {
        self.viewModel = BrowserViewModel(initialDirectory: initialDirectory)

        let rootView = MainContentView(
            viewModel: viewModel,
            settings: AppSettings.shared,
            clipboard: ClipboardStore.shared
        )
        let hostingController = NSHostingController(rootView: rootView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1080, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Unfound"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.minSize = NSSize(width: 700, height: 440)
        window.contentViewController = hostingController
        window.center()
        window.setFrameAutosaveName("UnfoundMainWindow")

        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func windowWillClose(_ notification: Notification) {
        for tab in viewModel.tabs {
            tab.watcher?.stop()
        }
        AppDelegate.shared?.unregisterWindowController(self)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static weak var shared: AppDelegate?

    private var windowControllers: [BrowserWindowController] = []
    private let keyMonitor = KeyEventMonitor()

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.shared = self
        NSApp.setActivationPolicy(.regular)
        AppSettings.shared.applyAppearance()
        setupMainMenu()
        setupKeyboardMonitor()

        let startDir = initialDirectoryFromArguments() ?? FileManager.default.homeDirectoryForCurrentUser
        openNewWindow(at: startDir)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            openNewWindow(at: FileManager.default.homeDirectoryForCurrentUser)
        }
        return true
    }

    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        let url = URL(fileURLWithPath: filename)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return false }
        let targetDir = isDir.boolValue ? url : url.deletingLastPathComponent()
        if let active = activeWindowController() {
            active.viewModel.newTab(at: targetDir)
            active.window?.makeKeyAndOrderFront(nil)
        } else {
            openNewWindow(at: targetDir)
        }
        return true
    }

    func openNewWindow(at directory: URL) {
        let controller = BrowserWindowController(initialDirectory: directory)
        windowControllers.append(controller)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    func unregisterWindowController(_ controller: BrowserWindowController) {
        windowControllers.removeAll { $0 === controller }
    }

    private func activeWindowController() -> BrowserWindowController? {
        if let keyWindow = NSApp.keyWindow,
           let match = windowControllers.first(where: { $0.window === keyWindow }) {
            return match
        }
        return windowControllers.first
    }

    private func initialDirectoryFromArguments() -> URL? {
        let args = ProcessInfo.processInfo.arguments.dropFirst()
        for arg in args where !arg.hasPrefix("-") {
            let expanded = PathResolver().resolve(arg, relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: expanded.path, isDirectory: &isDir), isDir.boolValue {
                return expanded
            }
        }
        return nil
    }

    // MARK: - Keyboard Routing

    private func setupKeyboardMonitor() {
        keyMonitor.start { [weak self] event in
            guard let self else { return false }
            let settings = AppSettings.shared

            // Pause interception while recording custom shortcuts in Settings
            if settings.isRecordingShortcut {
                return false
            }

            guard let controller = self.activeWindowController(),
                  let window = controller.window,
                  event.window === window else {
                return false
            }

            let vm = controller.viewModel
            let tab = vm.activeTab
            let modifiers = event.modifierFlags.unfoundModifiers
            let isEditing = KeyEventMonitor.isEditingText(in: window)

            // Always allow Esc to close QuickLook or cancel overlays when not editing a text field
            if event.keyCode == KeyCode.escape && !isEditing {
                if QuickLookCoordinator.shared.isPanelVisible {
                    QuickLookCoordinator.shared.toggle(urls: [])
                    return true
                }
                if tab.isSearchVisible {
                    tab.searchQuery = ""
                    tab.isSearchVisible = false
                    return true
                }
                if !tab.selectedIDs.isEmpty {
                    vm.clearSelection()
                    return true
                }
                return false
            }

            // While typing inside address bar / rename / search box, only intercept editPath or tab shortcuts
            if isEditing {
                if let action = settings.shortcuts.action(matching: event.keyCode, modifiers: modifiers) {
                    switch action {
                    case .editPath, .newTab, .closeTab:
                        vm.perform(action: action)
                        return true
                    default:
                        return false
                    }
                }
                return false
            }

            // Arrow-key navigation inside file list (plain or Shift-extended)
            if modifiers.isEmpty || modifiers == [.shift] {
                let extend = modifiers == [.shift]
                if event.keyCode == KeyCode.downArrow {
                    vm.moveSelection(delta: 1, extend: extend)
                    return true
                }
                if event.keyCode == KeyCode.upArrow {
                    vm.moveSelection(delta: -1, extend: extend)
                    return true
                }
            }

            // Dynamic user-customizable shortcuts
            if let action = settings.shortcuts.action(matching: event.keyCode, modifiers: modifiers) {
                vm.perform(action: action)
                return true
            }

            return false
        }
    }

    // MARK: - Native Menu Bar

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Unfound", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Settings & Shortcuts…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Unfound", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit Unfound", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // File menu
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(withTitle: "New Window", action: #selector(menuNewWindow), keyEquivalent: "n")
        fileMenu.addItem(withTitle: "New Tab", action: #selector(menuNewTab), keyEquivalent: "")
        fileMenu.addItem(withTitle: "Close Tab", action: #selector(menuCloseTab), keyEquivalent: "")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "New Folder", action: #selector(menuNewFolder), keyEquivalent: "")
        fileMenu.addItem(withTitle: "New Empty File", action: #selector(menuNewEmptyFile), keyEquivalent: "")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Open in Terminal", action: #selector(menuOpenTerminal), keyEquivalent: "")
        fileMenu.addItem(withTitle: "Get Info", action: #selector(menuGetInfo), keyEquivalent: "")
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // Edit menu (targets nil first responder so standard text fields get native editing!)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // View menu
        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(withTitle: "List View", action: #selector(menuListView), keyEquivalent: "1")
        viewMenu.addItem(withTitle: "Grid View", action: #selector(menuGridView), keyEquivalent: "2")
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "Toggle Hidden Files", action: #selector(menuToggleHidden), keyEquivalent: "")
        viewMenu.addItem(withTitle: "Refresh", action: #selector(menuRefresh), keyEquivalent: "")
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        // Go menu
        let goMenuItem = NSMenuItem()
        let goMenu = NSMenu(title: "Go")
        goMenu.addItem(withTitle: "Edit Address Bar", action: #selector(menuEditPath), keyEquivalent: "")
        goMenu.addItem(withTitle: "Back", action: #selector(menuGoBack), keyEquivalent: "")
        goMenu.addItem(withTitle: "Forward", action: #selector(menuGoForward), keyEquivalent: "")
        goMenu.addItem(withTitle: "Parent Folder", action: #selector(menuGoUp), keyEquivalent: "")
        goMenu.addItem(.separator())
        goMenu.addItem(withTitle: "Home", action: #selector(menuGoHome), keyEquivalent: "")
        goMenuItem.submenu = goMenu
        mainMenu.addItem(goMenuItem)

        // Window menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    @objc private func menuOpenSettings() {
        activeWindowController()?.viewModel.showSettings = true
    }

    @objc private func menuNewWindow() {
        let dir = activeWindowController()?.viewModel.activeTab.currentDirectory ?? FileManager.default.homeDirectoryForCurrentUser
        openNewWindow(at: dir)
    }

    @objc private func menuNewTab() { activeWindowController()?.viewModel.newTab() }
    @objc private func menuCloseTab() { activeWindowController()?.viewModel.closeActiveTab() }
    @objc private func menuNewFolder() { activeWindowController()?.viewModel.createNewFolder() }
    @objc private func menuNewEmptyFile() { activeWindowController()?.viewModel.createNewEmptyFile() }
    @objc private func menuOpenTerminal() { activeWindowController()?.viewModel.openInTerminal() }
    @objc private func menuGetInfo() { activeWindowController()?.viewModel.showInspectorForSelection() }
    @objc private func menuListView() { AppSettings.shared.viewMode = .list }
    @objc private func menuGridView() { AppSettings.shared.viewMode = .grid }
    @objc private func menuToggleHidden() { activeWindowController()?.viewModel.toggleHiddenFiles() }
    @objc private func menuRefresh() { activeWindowController()?.viewModel.refresh() }
    @objc private func menuEditPath() { activeWindowController()?.viewModel.perform(action: .editPath) }
    @objc private func menuGoBack() { activeWindowController()?.viewModel.goBack() }
    @objc private func menuGoForward() { activeWindowController()?.viewModel.goForward() }
    @objc private func menuGoUp() { activeWindowController()?.viewModel.goUp() }
    @objc private func menuGoHome() { activeWindowController()?.viewModel.goHome() }
}
