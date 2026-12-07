import Foundation
import UnfoundCore

@MainActor
public final class TabState: Identifiable, ObservableObject {
    public let id: UUID
    @Published public var history: NavigationHistory
    @Published public var items: [FileItem] = []
    @Published public var selectedIDs: Set<URL> = []
    @Published public var lastSelectedID: URL?
    @Published public var sortOption: SortOption
    @Published public var searchQuery: String = ""
    @Published public var isSearchVisible: Bool = false
    @Published public var isEditingPath: Bool = false
    @Published public var renamingURL: URL?
    @Published public var errorMessage: String?
    @Published public var volumeFreeSpace: Int64?

    public var watcher: DirectoryWatcher?

    public init(directory: URL, foldersFirst: Bool) {
        self.id = UUID()
        self.history = NavigationHistory(initial: directory)
        self.sortOption = SortOption(field: .name, ascending: true, foldersFirst: foldersFirst)
    }

    public var currentDirectory: URL {
        history.current
    }

    public var title: String {
        let name = currentDirectory.lastPathComponent
        return name.isEmpty ? "/" : name
    }

    public var displayedItems: [FileItem] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return items }
        return items.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    public var selectedItems: [FileItem] {
        displayedItems.filter { selectedIDs.contains($0.id) }
    }
}
