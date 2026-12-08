import Foundation

public enum FileSystemError: LocalizedError, Equatable, Sendable {
    case directoryNotFound(String)
    case notADirectory(String)
    case invalidName(String)
    case destinationAlreadyExists(String)
    case operationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .directoryNotFound(let path):
            return "Folder does not exist: \(path)"
        case .notADirectory(let path):
            return "Path is not a folder: \(path)"
        case .invalidName(let name):
            return "Invalid file name: \"\(name)\""
        case .destinationAlreadyExists(let name):
            return "An item named \"\(name)\" already exists."
        case .operationFailed(let message):
            return message
        }
    }
}

public struct FileSystemService: Sendable {
    public init() {}

    public func listDirectory(
        _ url: URL,
        showHidden: Bool,
        sort: SortOption = SortOption()
    ) throws -> [FileItem] {
        let fm = FileManager.default
        let normalized = url.standardizedFileURL
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: normalized.path, isDirectory: &isDir) else {
            throw FileSystemError.directoryNotFound(normalized.path)
        }
        guard isDir.boolValue else {
            throw FileSystemError.notADirectory(normalized.path)
        }

        let keys: [URLResourceKey] = [
            .nameKey,
            .isDirectoryKey,
            .isPackageKey,
            .isHiddenKey,
            .isSymbolicLinkKey,
            .fileSizeKey,
            .contentModificationDateKey,
            .creationDateKey,
            .localizedTypeDescriptionKey,
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey,
            .ubiquitousItemIsDownloadingKey,
            .ubiquitousItemIsUploadingKey
        ]

        let options: FileManager.DirectoryEnumerationOptions = showHidden ? [] : [.skipsHiddenFiles]
        let rawURLs: [URL]
        do {
            rawURLs = try fm.contentsOfDirectory(
                at: normalized,
                includingPropertiesForKeys: keys,
                options: options
            )
        } catch {
            throw FileSystemError.operationFailed(error.localizedDescription)
        }

        let items: [FileItem] = rawURLs.compactMap { itemURL in
            makeFileItem(at: itemURL, keys: Set(keys), fileManager: fm)
        }

        return sortItems(items, by: sort)
    }

    public func inspectItem(at url: URL) -> FileItem? {
        let keys: Set<URLResourceKey> = [
            .nameKey,
            .isDirectoryKey,
            .isPackageKey,
            .isHiddenKey,
            .isSymbolicLinkKey,
            .fileSizeKey,
            .contentModificationDateKey,
            .creationDateKey,
            .localizedTypeDescriptionKey,
            .isUbiquitousItemKey,
            .ubiquitousItemDownloadingStatusKey,
            .ubiquitousItemIsDownloadingKey,
            .ubiquitousItemIsUploadingKey
        ]
        return makeFileItem(at: url.standardizedFileURL, keys: keys, fileManager: .default)
    }

    public func startCloudDownload(at url: URL) throws {
        do {
            try FileManager.default.startDownloadingUbiquitousItem(at: url)
        } catch {
            throw FileSystemError.operationFailed(error.localizedDescription)
        }
    }

    public func evictCloudCopy(at url: URL) throws {
        do {
            try FileManager.default.evictUbiquitousItem(at: url)
        } catch {
            throw FileSystemError.operationFailed(error.localizedDescription)
        }
    }

    private func makeFileItem(at url: URL, keys: Set<URLResourceKey>, fileManager: FileManager) -> FileItem? {
        let values = try? url.resourceValues(forKeys: keys)
        let attrs = try? fileManager.attributesOfItem(atPath: url.path)

        let name = values?.name ?? url.lastPathComponent
        let isSymlink = values?.isSymbolicLink ?? false
        var isDirectory = values?.isDirectory ?? false
        let isPackage = values?.isPackage ?? false

        // If symlink points to a directory, treat it as a browsable folder
        if isSymlink && !isDirectory {
            var targetIsDir: ObjCBool = false
            if fileManager.fileExists(atPath: url.path, isDirectory: &targetIsDir) {
                isDirectory = targetIsDir.boolValue
            }
        }

        let isHidden = (values?.isHidden ?? false) || name.hasPrefix(".")
        let size: Int64? = (isDirectory && !isPackage) ? nil : (values?.fileSize.map(Int64.init) ?? (attrs?[.size] as? NSNumber)?.int64Value)
        let modifiedDate = values?.contentModificationDate ?? (attrs?[.modificationDate] as? Date)
        let createdDate = values?.creationDate ?? (attrs?[.creationDate] as? Date)
        let kind = values?.localizedTypeDescription ?? (isDirectory ? "Folder" : "File")
        let posixNumber = (attrs?[.posixPermissions] as? NSNumber)?.intValue ?? 0
        let perms = FileItem.formatPosixPermissions(posixNumber, isDirectory: isDirectory, isSymlink: isSymlink)

        let cloudStatus: CloudSyncStatus
        if values?.isUbiquitousItem == true {
            if values?.ubiquitousItemIsDownloading == true {
                cloudStatus = .downloading
            } else if values?.ubiquitousItemIsUploading == true {
                cloudStatus = .uploading
            } else if values?.ubiquitousItemDownloadingStatus == .notDownloaded {
                cloudStatus = .cloudOnly
            } else {
                cloudStatus = .synced
            }
        } else {
            cloudStatus = .local
        }

        return FileItem(
            url: url,
            name: name,
            isDirectory: isDirectory,
            isPackage: isPackage,
            isHidden: isHidden,
            isSymlink: isSymlink,
            size: size,
            modifiedDate: modifiedDate,
            createdDate: createdDate,
            kindDescription: kind,
            posixPermissions: perms,
            cloudStatus: cloudStatus
        )
    }

    public func sortItems(_ items: [FileItem], by option: SortOption) -> [FileItem] {
        items.sorted { lhs, rhs in
            if option.foldersFirst && lhs.isBrowsableFolder != rhs.isBrowsableFolder {
                return lhs.isBrowsableFolder
            }

            let comparison: ComparisonResult
            switch option.field {
            case .name:
                comparison = lhs.name.localizedStandardCompare(rhs.name)
            case .dateModified:
                let lDate = lhs.modifiedDate ?? .distantPast
                let rDate = rhs.modifiedDate ?? .distantPast
                if lDate == rDate {
                    comparison = lhs.name.localizedStandardCompare(rhs.name)
                } else {
                    comparison = lDate < rDate ? .orderedAscending : .orderedDescending
                }
            case .size:
                let lSize = lhs.size ?? -1
                let rSize = rhs.size ?? -1
                if lSize == rSize {
                    comparison = lhs.name.localizedStandardCompare(rhs.name)
                } else {
                    comparison = lSize < rSize ? .orderedAscending : .orderedDescending
                }
            case .kind:
                let kindCmp = lhs.kindDescription.localizedStandardCompare(rhs.kindDescription)
                comparison = kindCmp == .orderedSame
                    ? lhs.name.localizedStandardCompare(rhs.name)
                    : kindCmp
            }

            if option.ascending {
                return comparison == .orderedAscending
            } else {
                return comparison == .orderedDescending
            }
        }
    }

    @discardableResult
    public func createFolder(named baseName: String = "Untitled Folder", in directory: URL) throws -> URL {
        let clean = sanitizeNewName(baseName)
        let target = uniqueURL(baseName: clean, isDirectory: true, in: directory)
        do {
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
            return target
        } catch {
            throw FileSystemError.operationFailed(error.localizedDescription)
        }
    }

    @discardableResult
    public func createEmptyFile(named baseName: String = "untitled.txt", in directory: URL) throws -> URL {
        let clean = sanitizeNewName(baseName)
        let target = uniqueURL(baseName: clean, isDirectory: false, in: directory)
        let created = FileManager.default.createFile(atPath: target.path, contents: Data())
        guard created else {
            throw FileSystemError.operationFailed("Could not create file at \(target.path)")
        }
        return target
    }

    @discardableResult
    public func rename(itemAt url: URL, to newName: String) throws -> URL {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed != ".",
              trimmed != "..",
              !trimmed.contains("/"),
              !trimmed.contains(":") else {
            throw FileSystemError.invalidName(newName)
        }

        let source = url.standardizedFileURL
        let destination = source.deletingLastPathComponent().appendingPathComponent(trimmed)
        if source == destination {
            return source
        }

        let fm = FileManager.default
        // Allow case-only renames on case-insensitive APFS volumes
        let isCaseOnlyRename = source.lastPathComponent.lowercased() == trimmed.lowercased()
        if !isCaseOnlyRename && fm.fileExists(atPath: destination.path) {
            throw FileSystemError.destinationAlreadyExists(trimmed)
        }

        do {
            try fm.moveItem(at: source, to: destination)
            return destination
        } catch {
            throw FileSystemError.operationFailed(error.localizedDescription)
        }
    }

    @discardableResult
    public func copyItems(
        _ sources: [URL],
        to destinationDirectory: URL,
        conflictPolicy: ConflictPolicy = .keepBoth
    ) throws -> [URL] {
        let fm = FileManager.default
        var created: [URL] = []

        for source in sources.map(\.standardizedFileURL) {
            var target = destinationDirectory.standardizedFileURL.appendingPathComponent(source.lastPathComponent)

            if fm.fileExists(atPath: target.path) {
                switch conflictPolicy {
                case .skip:
                    continue
                case .replace:
                    if target == source { continue }
                    try fm.removeItem(at: target)
                case .keepBoth:
                    var isDir: ObjCBool = false
                    fm.fileExists(atPath: source.path, isDirectory: &isDir)
                    target = uniqueURL(baseName: source.lastPathComponent, isDirectory: isDir.boolValue, in: destinationDirectory)
                }
            }

            do {
                try fm.copyItem(at: source, to: target)
                created.append(target)
            } catch {
                throw FileSystemError.operationFailed(error.localizedDescription)
            }
        }
        return created
    }

    @discardableResult
    public func moveItems(
        _ sources: [URL],
        to destinationDirectory: URL,
        conflictPolicy: ConflictPolicy = .keepBoth
    ) throws -> [URL] {
        let fm = FileManager.default
        var moved: [URL] = []

        for source in sources.map(\.standardizedFileURL) {
            let destDir = destinationDirectory.standardizedFileURL
            var target = destDir.appendingPathComponent(source.lastPathComponent)

            if source == target {
                moved.append(source)
                continue
            }

            // Prevent moving a folder into itself
            if destDir.path.hasPrefix(source.path + "/") {
                throw FileSystemError.operationFailed("Cannot move \"\(source.lastPathComponent)\" inside itself.")
            }

            if fm.fileExists(atPath: target.path) {
                switch conflictPolicy {
                case .skip:
                    continue
                case .replace:
                    try fm.removeItem(at: target)
                case .keepBoth:
                    var isDir: ObjCBool = false
                    fm.fileExists(atPath: source.path, isDirectory: &isDir)
                    target = uniqueURL(baseName: source.lastPathComponent, isDirectory: isDir.boolValue, in: destDir)
                }
            }

            do {
                try fm.moveItem(at: source, to: target)
                moved.append(target)
            } catch {
                // Fallback for cross-volume moves: copy then remove
                do {
                    try fm.copyItem(at: source, to: target)
                    try fm.removeItem(at: source)
                    moved.append(target)
                } catch let fallbackError {
                    throw FileSystemError.operationFailed(fallbackError.localizedDescription)
                }
            }
        }
        return moved
    }

    public func trashItems(_ urls: [URL]) throws {
        let fm = FileManager.default
        for url in urls {
            do {
                try fm.trashItem(at: url, resultingItemURL: nil)
            } catch {
                throw FileSystemError.operationFailed(error.localizedDescription)
            }
        }
    }

    public func permanentlyDeleteItems(_ urls: [URL]) throws {
        let fm = FileManager.default
        for url in urls {
            do {
                try fm.removeItem(at: url)
            } catch {
                throw FileSystemError.operationFailed(error.localizedDescription)
            }
        }
    }

    public func volumeFreeSpace(for url: URL) -> Int64? {
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        if let important = values?.volumeAvailableCapacityForImportantUsage {
            return important
        }
        if let standard = values?.volumeAvailableCapacity {
            return Int64(standard)
        }
        return nil
    }

    public func uniqueURL(baseName: String, isDirectory: Bool, in directory: URL) -> URL {
        let fm = FileManager.default
        let first = directory.appendingPathComponent(baseName)
        if !fm.fileExists(atPath: first.path) {
            return first
        }

        let nsName = baseName as NSString
        let ext = isDirectory ? "" : nsName.pathExtension
        let stem = ext.isEmpty ? baseName : nsName.deletingPathExtension

        var counter = 2
        while counter < 10_000 {
            let candidateName = ext.isEmpty ? "\(stem) \(counter)" : "\(stem) \(counter).\(ext)"
            let candidate = directory.appendingPathComponent(candidateName)
            if !fm.fileExists(atPath: candidate.path) {
                return candidate
            }
            counter += 1
        }
        return directory.appendingPathComponent("\(stem)-\(UUID().uuidString)\(ext.isEmpty ? "" : ".\(ext)")")
    }

    private func sanitizeNewName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = trimmed.replacingOccurrences(of: "/", with: "-")
        return cleaned.isEmpty ? "Untitled" : cleaned
    }
}
