import SwiftUI
import UnfoundCore

struct MainContentView: View {
    @ObservedObject var viewModel: BrowserViewModel
    @ObservedObject var settings: AppSettings
    @ObservedObject var clipboard: ClipboardStore

    var body: some View {
        let activeTab = viewModel.activeTab

        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                HeaderBarView(viewModel: viewModel, tab: activeTab, settings: settings)
                Divider()

                if viewModel.tabs.count > 1 {
                    TabBarView(viewModel: viewModel)
                    Divider()
                }

                HSplitView {
                    SidebarView(viewModel: viewModel, settings: settings)

                    Group {
                        if settings.viewMode == .list {
                            FileListView(viewModel: viewModel, tab: activeTab, clipboard: clipboard)
                        } else {
                            FileGridView(viewModel: viewModel, tab: activeTab, clipboard: clipboard)
                        }
                    }
                    .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider()
                StatusBarView(tab: activeTab, settings: settings, clipboard: clipboard)
            }

            if let toast = viewModel.toastMessage {
                Text(toast)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(Color.black.opacity(0.82))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                    )
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                    .padding(.bottom, 36)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.16), value: viewModel.toastMessage)
        .sheet(item: $viewModel.inspectorItem) { item in
            InspectorSheet(item: item) { url in
                viewModel.copyPath(url)
            }
        }
        .sheet(isPresented: $viewModel.showSettings) {
            SettingsView(settings: settings)
        }
        .alert(
            "Delete Permanently?",
            isPresented: Binding(
                get: { viewModel.pendingPermanentDelete != nil },
                set: { if !$0 { viewModel.pendingPermanentDelete = nil } }
            ),
            presenting: viewModel.pendingPermanentDelete
        ) { items in
            Button("Cancel", role: .cancel) {
                viewModel.pendingPermanentDelete = nil
            }
            Button("Delete Permanently", role: .destructive) {
                viewModel.confirmPermanentDelete()
            }
        } message: { items in
            if items.count == 1, let first = items.first {
                Text("\"\(first.name)\" will be permanently deleted and cannot be recovered from Trash.")
            } else {
                Text("\(items.count) items will be permanently deleted and cannot be recovered from Trash.")
            }
        }
    }
}
