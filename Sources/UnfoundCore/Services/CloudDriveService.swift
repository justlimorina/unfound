import Foundation

public enum CloudProvider: String, CaseIterable, Codable, Identifiable, Sendable {
    case googleDrive
    case oneDrive
    case iCloudDrive
    case dropbox
    case box
    case protonDrive
    case nextcloud
    case pCloud
    case mega
    case synology
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .googleDrive: return "Google Drive"
        case .oneDrive: return "OneDrive"
        case .iCloudDrive: return "iCloud Drive"
        case .dropbox: return "Dropbox"
        case .box: return "Box"
        case .protonDrive: return "Proton Drive"
        case .nextcloud: return "Nextcloud"
        case .pCloud: return "pCloud"
        case .mega: return "MEGA"
        case .synology: return "Synology Drive"
        case .custom: return "Cloud Drive"
        }
    }

    public var symbolName: String {
        switch self {
        case .googleDrive: return "externaldrive.badge.icloud"
        case .oneDrive: return "cloud.fill"
        case .iCloudDrive: return "icloud.fill"
        case .dropbox: return "shippingbox.fill"
        case .box: return "archivebox.fill"
        case .protonDrive: return "lock.icloud.fill"
        case .nextcloud: return "cloud.circle.fill"
        case .pCloud: return "cloud.bolt.fill"
        case .mega: return "m.circle.fill"
        case .synology: return "server.rack"
        case .custom: return "network"
        }
    }
}

public struct CloudDrive: Identifiable, Hashable, Codable, Sendable {
    public var id: String { url.standardizedFileURL.path }
    public let name: String
    public let accountLabel: String?
    public let provider: CloudProvider
    public let url: URL
    public let isCustom: Bool

    public init(
        name: String,
        accountLabel: String? = nil,
        provider: CloudProvider,
        url: URL,
        isCustom: Bool = false
    ) {
        self.name = name
        self.accountLabel = accountLabel
        self.provider = provider
        self.url = url.standardizedFileURL
        self.isCustom = isCustom
    }
}

public struct CloudDriveService: Sendable {
    public let homeDirectory: URL

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectory = homeDirectory.standardizedFileURL
    }

    public var cloudStorageRoot: URL {
        homeDirectory.appendingPathComponent("Library/CloudStorage")
    }

    public var iCloudDriveURL: URL {
        homeDirectory.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
    }

    /// Discovers macOS FileProvider virtual cloud drives (`~/Library/CloudStorage`), iCloud Drive,
    /// legacy home-folder cloud mounts, and merges user-added custom virtual drives.
    public func discoverCloudDrives(
        customDrives: [CloudDrive] = [],
        hiddenPaths: Set<String> = [],
        fileManager: FileManager = .default
    ) -> [CloudDrive] {
        var drives: [CloudDrive] = []
        var seenPaths: Set<String> = []

        func appendIfValid(_ drive: CloudDrive) {
            let path = drive.url.standardizedFileURL.path
            guard !seenPaths.contains(path), !hiddenPaths.contains(path) else { return }
            var isDir: ObjCBool = false
            guard fileManager.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { return }
            seenPaths.insert(path)
            drives.append(drive)
        }

        // 1. macOS FileProvider CloudStorage mounts (Google Drive, OneDrive, Dropbox, Box, Proton Drive, etc.)
        if let entries = try? fileManager.contentsOfDirectory(
            at: cloudStorageRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            let sorted = entries.sorted {
                $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
            }
            for entry in sorted {
                var isDir: ObjCBool = false
                guard fileManager.fileExists(atPath: entry.path, isDirectory: &isDir), isDir.boolValue else { continue }
                let parsed = Self.parseCloudStorageFolder(name: entry.lastPathComponent, url: entry)
                appendIfValid(parsed)
            }
        }

        // 2. iCloud Drive
        if fileManager.fileExists(atPath: iCloudDriveURL.path) {
            appendIfValid(
                CloudDrive(
                    name: "iCloud Drive",
                    accountLabel: nil,
                    provider: .iCloudDrive,
                    url: iCloudDriveURL,
                    isCustom: false
                )
            )
        }

        // 3. Legacy non-FileProvider cloud folders in Home (only if not already represented)
        let legacyCandidates: [(folder: String, provider: CloudProvider)] = [
            ("Google Drive", .googleDrive),
            ("OneDrive", .oneDrive),
            ("Dropbox", .dropbox),
            ("Box", .box),
            ("pCloud Drive", .pCloud),
            ("Nextcloud", .nextcloud),
            ("MEGA", .mega)
        ]
        for candidate in legacyCandidates {
            let url = homeDirectory.appendingPathComponent(candidate.folder)
            var isDir: ObjCBool = false
            if fileManager.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                // Skip if a FileProvider drive of the exact same provider was already found unless user explicitly has separate legacy folder with distinct path
                let alreadyHasProvider = drives.contains { $0.provider == candidate.provider }
                if !alreadyHasProvider {
                    appendIfValid(
                        CloudDrive(
                            name: candidate.provider.displayName,
                            accountLabel: nil,
                            provider: candidate.provider,
                            url: url,
                            isCustom: false
                        )
                    )
                }
            }
        }

        // 4. User-configured custom virtual/cloud drives (rclone mounts, Mountain Duck, Cryptomator, NAS)
        for custom in customDrives {
            appendIfValid(custom)
        }

        return drives
    }

    /// Parses macOS `~/Library/CloudStorage/<Provider>-<Account>` directory names into human-friendly labels.
    public static func parseCloudStorageFolder(name: String, url: URL) -> CloudDrive {
        let lower = name.lowercased()

        func suffixAfterDash() -> String? {
            guard let dashIndex = name.firstIndex(of: "-") else { return nil }
            let raw = String(name[name.index(after: dashIndex)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return raw.isEmpty ? nil : raw
        }

        if lower.hasPrefix("googledrive") || lower.hasPrefix("google drive") {
            let acct = suffixAfterDash()
            return CloudDrive(name: "Google Drive", accountLabel: acct, provider: .googleDrive, url: url)
        }
        if lower.hasPrefix("onedrive") {
            let acct = suffixAfterDash()
            let cleanAcct = (acct?.lowercased() == "personal") ? "Personal" : acct
            return CloudDrive(name: "OneDrive", accountLabel: cleanAcct, provider: .oneDrive, url: url)
        }
        if lower.hasPrefix("dropbox") {
            return CloudDrive(name: "Dropbox", accountLabel: suffixAfterDash(), provider: .dropbox, url: url)
        }
        if lower.hasPrefix("box") {
            let acct = suffixAfterDash()
            let cleanAcct = (acct?.lowercased() == "box") ? nil : acct
            return CloudDrive(name: "Box", accountLabel: cleanAcct, provider: .box, url: url)
        }
        if lower.hasPrefix("protondrive") || lower.hasPrefix("proton") {
            return CloudDrive(name: "Proton Drive", accountLabel: suffixAfterDash(), provider: .protonDrive, url: url)
        }
        if lower.hasPrefix("nextcloud") {
            return CloudDrive(name: "Nextcloud", accountLabel: suffixAfterDash(), provider: .nextcloud, url: url)
        }
        if lower.hasPrefix("pcloud") {
            return CloudDrive(name: "pCloud", accountLabel: suffixAfterDash(), provider: .pCloud, url: url)
        }
        if lower.hasPrefix("mega") {
            return CloudDrive(name: "MEGA", accountLabel: suffixAfterDash(), provider: .mega, url: url)
        }
        if lower.hasPrefix("synology") {
            return CloudDrive(name: "Synology Drive", accountLabel: suffixAfterDash(), provider: .synology, url: url)
        }

        return CloudDrive(name: name, accountLabel: nil, provider: .custom, url: url)
    }
}
