import SwiftUI
import UniformTypeIdentifiers

struct SidebarPlace: Identifiable {
    let id: String
    let title: String
    let icon: String
    let url: URL
}

struct SidebarView: View {
    @ObservedObject var viewModel: BrowserViewModel
    @ObservedObject var settings: AppSettings

    private var standardPlaces: [SidebarPlace] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            SidebarPlace(id: "home", title: "Home", icon: "house.fill", url: home),
            SidebarPlace(id: "desktop", title: "Desktop", icon: "menubar.dock.rectangle", url: home.appendingPathComponent("Desktop")),
            SidebarPlace(id: "documents", title: "Documents", icon: "doc.text.fill", url: home.appendingPathComponent("Documents")),
            SidebarPlace(id: "downloads", title: "Downloads", icon: "arrow.down.circle.fill", url: home.appendingPathComponent("Downloads")),
            SidebarPlace(id: "applications", title: "Applications", icon: "square.grid.2x2.fill", url: URL(fileURLWithPath: "/Applications")),
            SidebarPlace(id: "root", title: "Macintosh HD", icon: "internaldrive.fill", url: URL(fileURLWithPath: "/")),
            SidebarPlace(id: "trash", title: "Trash", icon: "trash.fill", url: home.appendingPathComponent(".Trash"))
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                sectionHeader("Places")
                VStack(spacing: 2) {
                    ForEach(standardPlaces) { place in
                        sidebarRow(title: place.title, icon: place.icon, url: place.url)
                    }
                }

                if !settings.pinnedBookmarks.isEmpty {
                    sectionHeader("Pinned")
                    VStack(spacing: 2) {
                        ForEach(settings.pinnedBookmarks, id: \.self) { url in
                            sidebarRow(
                                title: url.lastPathComponent.isEmpty ? "/" : url.lastPathComponent,
                                icon: "folder.fill",
                                url: url,
                                isPinned: true
                            )
                        }
                    }
                }

                if !viewModel.mountedVolumes.isEmpty {
                    sectionHeader("Devices")
                    VStack(spacing: 2) {
                        ForEach(viewModel.mountedVolumes, id: \.self) { vol in
                            HStack(spacing: 6) {
                                sidebarRow(
                                    title: vol.lastPathComponent,
                                    icon: "externaldrive.fill",
                                    url: vol
                                )
                                Button {
                                    viewModel.ejectVolume(vol)
                                } label: {
                                    Image(systemName: "eject.fill")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 22, height: 22)
                                }
                                .buttonStyle(.plain)
                                .help("Eject \(vol.lastPathComponent)")
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
        }
        .frame(minWidth: 185, idealWidth: 205, maxWidth: 260)
        .background(Color(nsColor: .underPageBackgroundColor).opacity(0.65))
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 2)
    }

    private func sidebarRow(title: String, icon: String, url: URL, isPinned: Bool = false) -> some View {
        let isActive = viewModel.activeTab.currentDirectory.standardizedFileURL == url.standardizedFileURL

        return Button {
            viewModel.navigate(to: url)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 12.5, weight: isActive ? .semibold : .regular))
                    .foregroundStyle(isActive ? Color.primary : Color.primary.opacity(0.88))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isActive ? Color.accentColor.opacity(0.18) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Open in New Tab") {
                viewModel.newTab(at: url)
            }
            Button("Open in Terminal") {
                viewModel.openInTerminal(url: url)
            }
            Button("Copy Path") {
                viewModel.copyPath(url)
            }
            if isPinned {
                Divider()
                Button("Unpin from Sidebar") {
                    viewModel.unpinFromSidebar(url)
                }
            }
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            loadDroppedFileURLs(from: providers) { urls in
                viewModel.handleDrop(urls: urls, onto: url)
            }
            return true
        }
    }
}

func loadDroppedFileURLs(from providers: [NSItemProvider], completion: @escaping @MainActor ([URL]) -> Void) {
    let group = DispatchGroup()
    final class Box: @unchecked Sendable {
        var urls: [URL] = []
        let lock = NSLock()
        func append(_ url: URL) {
            lock.lock()
            urls.append(url)
            lock.unlock()
        }
    }
    let box = Box()

    for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
        group.enter()
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            defer { group.leave() }
            if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                box.append(url)
            } else if let url = item as? URL {
                box.append(url)
            }
        }
    }

    group.notify(queue: .main) {
        let resolved = box.urls
        Task { @MainActor in
            completion(resolved)
        }
    }
}
