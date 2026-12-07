import SwiftUI
import UnfoundCore

struct HeaderBarView: View {
    @ObservedObject var viewModel: BrowserViewModel
    @ObservedObject var tab: TabState
    @ObservedObject var settings: AppSettings

    @FocusState private var isSearchFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            // Navigation cluster
            HStack(spacing: 2) {
                headerButton(
                    systemName: "chevron.left",
                    disabled: !tab.history.canGoBack,
                    help: "Back (\(settings.shortcuts.primaryCombo(for: .goBack)?.displayString ?? "⌥←"))"
                ) {
                    viewModel.goBack()
                }

                headerButton(
                    systemName: "chevron.right",
                    disabled: !tab.history.canGoForward,
                    help: "Forward (\(settings.shortcuts.primaryCombo(for: .goForward)?.displayString ?? "⌥→"))"
                ) {
                    viewModel.goForward()
                }

                headerButton(
                    systemName: "arrow.up",
                    disabled: tab.currentDirectory.path == "/",
                    help: "Parent Folder (\(settings.shortcuts.primaryCombo(for: .goUp)?.displayString ?? "⌥↑"))"
                ) {
                    viewModel.goUp()
                }
            }

            // Center editable path bar
            EditablePathBar(viewModel: viewModel, tab: tab, settings: settings)
                .frame(maxWidth: .infinity)

            // Search/filter box
            if tab.isSearchVisible {
                HStack(spacing: 4) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField("Filter folder…", text: $tab.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .focused($isSearchFocused)
                        .frame(width: 145)
                        .onExitCommand {
                            tab.searchQuery = ""
                            tab.isSearchVisible = false
                        }
                    if !tab.searchQuery.isEmpty {
                        Button {
                            tab.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                )
                .onAppear { isSearchFocused = true }
            }

            // Right utility cluster
            HStack(spacing: 4) {
                headerButton(
                    systemName: "magnifyingglass",
                    isActive: tab.isSearchVisible,
                    help: "Filter Folder (\(settings.shortcuts.primaryCombo(for: .focusSearch)?.displayString ?? "⌘F"))"
                ) {
                    tab.isSearchVisible.toggle()
                    if !tab.isSearchVisible {
                        tab.searchQuery = ""
                    } else {
                        isSearchFocused = true
                    }
                }

                Picker("", selection: $settings.viewMode) {
                    Image(systemName: "list.bullet").tag(BrowserViewMode.list)
                    Image(systemName: "square.grid.2x2").tag(BrowserViewMode.grid)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 64)
                .help("Switch List / Grid View")

                headerButton(
                    systemName: "terminal",
                    help: "Open in Terminal (\(settings.shortcuts.primaryCombo(for: .openTerminal)?.displayString ?? "⇧⌘T"))"
                ) {
                    viewModel.openInTerminal()
                }

                Menu {
                    Button {
                        viewModel.createNewFolder()
                    } label: {
                        Label("New Folder", systemImage: "folder.badge.plus")
                    }

                    Button {
                        viewModel.createNewEmptyFile()
                    } label: {
                        Label("New Empty File", systemImage: "doc.badge.plus")
                    }

                    Divider()

                    Toggle("Show Hidden Files", isOn: $settings.showHiddenFiles)
                    Toggle("Folders Always First", isOn: $settings.foldersFirst)

                    Divider()

                    Button {
                        viewModel.newTab()
                    } label: {
                        Label("New Tab", systemImage: "plus.rectangle.on.rectangle")
                    }

                    Button {
                        viewModel.showSettings = true
                    } label: {
                        Label("Settings & Shortcuts…", systemImage: "gearshape")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 14))
                        .foregroundStyle(.primary)
                        .frame(width: 28, height: 28)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 28, height: 28)
                .help("More Actions & Settings")
            }
        }
        .padding(.leading, 78)
        .padding(.trailing, 12)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: tab.isSearchVisible) { _, visible in
            if visible { isSearchFocused = true }
        }
    }

    private func headerButton(
        systemName: String,
        disabled: Bool = false,
        isActive: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(disabled ? Color.secondary.opacity(0.35) : (isActive ? Color.accentColor : Color.primary))
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isActive ? Color.accentColor.opacity(0.16) : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }
}
