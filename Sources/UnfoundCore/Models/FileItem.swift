import Foundation

public enum CloudSyncStatus: String, Hashable, Sendable {
    case local
    case cloudOnly
    case downloading
    case uploading
    case synced
}

public struct FileItem: Identifiable, Hashable, Sendable {
    public var id: URL { url }
    public let url: URL
    public let name: String
    public let isDirectory: Bool
    public let isPackage: Bool
    public let isHidden: Bool
    public let isSymlink: Bool
    public let size: Int64?
    public let modifiedDate: Date?
    public let createdDate: Date?
    public let kindDescription: String
    public let posixPermissions: String
    public let cloudStatus: CloudSyncStatus

    /// True if navigating into this item should open it as a folder in Unfound (excludes `.app` / bundles).
    public var isBrowsableFolder: Bool {
        isDirectory && !isPackage
    }

    public init(
        url: URL,
        name: String,
        isDirectory: Bool,
        isPackage: Bool = false,
        isHidden: Bool = false,
        isSymlink: Bool = false,
        size: Int64? = nil,
        modifiedDate: Date? = nil,
        createdDate: Date? = nil,
        kindDescription: String = "",
        posixPermissions: String = "",
        cloudStatus: CloudSyncStatus = .local
    ) {
        self.url = url
        self.name = name
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.isHidden = isHidden
        self.isSymlink = isSymlink
        self.size = size
        self.modifiedDate = modifiedDate
        self.createdDate = createdDate
        self.kindDescription = kindDescription
        self.posixPermissions = posixPermissions
        self.cloudStatus = cloudStatus
    }

    /// Character count of the filename stem before the extension (for F2 smart inline rename).
    public var editableStemLength: Int {
        if isBrowsableFolder {
            return name.count
        }
        // Hidden dotfiles without an additional extension like `.gitignore` or `.env`
        if name.hasPrefix(".") {
            let withoutLeadingDot = name.dropFirst()
            if !withoutLeadingDot.contains(".") {
                return name.count
            }
        }
        let nsName = name as NSString
        let ext = nsName.pathExtension
        guard !ext.isEmpty else { return name.count }
        let stem = nsName.deletingPathExtension
        return stem.isEmpty ? name.count : stem.count
    }

    public static func formatPosixPermissions(_ mode: Int, isDirectory: Bool, isSymlink: Bool) -> String {
        let prefix: String
        if isSymlink {
            prefix = "l"
        } else if isDirectory {
            prefix = "d"
        } else {
            prefix = "-"
        }
        let flags = [
            (0o400, "r"), (0o200, "w"), (0o100, "x"),
            (0o040, "r"), (0o020, "w"), (0o010, "x"),
            (0o004, "r"), (0o002, "w"), (0o001, "x")
        ]
        var result = prefix
        for (bit, char) in flags {
            result += (mode & bit) != 0 ? char : "-"
        }
        return result
    }
}

public enum SortField: String, CaseIterable, Codable, Sendable {
    case name
    case dateModified
    case size
    case kind

    public var title: String {
        switch self {
        case .name: return "Name"
        case .dateModified: return "Date Modified"
        case .size: return "Size"
        case .kind: return "Kind"
        }
    }
}

public struct SortOption: Equatable, Codable, Sendable {
    public var field: SortField
    public var ascending: Bool
    public var foldersFirst: Bool

    public init(field: SortField = .name, ascending: Bool = true, foldersFirst: Bool = true) {
        self.field = field
        self.ascending = ascending
        self.foldersFirst = foldersFirst
    }

    public mutating func toggle(field newField: SortField) {
        if field == newField {
            ascending.toggle()
        } else {
            field = newField
            ascending = (newField == .name || newField == .kind)
        }
    }
}

public enum ConflictPolicy: Sendable {
    case keepBoth
    case replace
    case skip
}
