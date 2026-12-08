import Foundation

public struct BreadcrumbSegment: Identifiable, Hashable, Sendable {
    public var id: URL { url }
    public let title: String
    public let url: URL
    public let isHome: Bool
    public let cloudProvider: CloudProvider?

    public init(title: String, url: URL, isHome: Bool = false, cloudProvider: CloudProvider? = nil) {
        self.title = title
        self.url = url
        self.isHome = isHome
        self.cloudProvider = cloudProvider
    }
}

public struct PathResolver: Sendable {
    public let homeDirectory: URL

    public init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectory = homeDirectory.standardizedFileURL
    }

    /// Resolves user-typed or pasted path text (`~`, relative paths, quoted paths, `..`) into a normalized file URL.
    public func resolve(_ rawInput: String, relativeTo currentDirectory: URL) -> URL {
        var cleaned = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip matching single or double quotes often copied from terminals
        if cleaned.count >= 2 {
            if (cleaned.hasPrefix("\"") && cleaned.hasSuffix("\"")) ||
               (cleaned.hasPrefix("'") && cleaned.hasSuffix("'")) {
                cleaned = String(cleaned.dropFirst().dropLast())
            }
        }

        // Unescape shell-escaped spaces when users paste paths from zsh/bash
        cleaned = cleaned.replacingOccurrences(of: "\\ ", with: " ")

        guard !cleaned.isEmpty else {
            return currentDirectory.standardizedFileURL
        }

        let expanded: String
        if cleaned == "~" {
            expanded = homeDirectory.path
        } else if cleaned.hasPrefix("~/") {
            let suffix = String(cleaned.dropFirst(2))
            expanded = homeDirectory.appendingPathComponent(suffix).path
        } else if cleaned.hasPrefix("/") {
            expanded = cleaned
        } else {
            expanded = currentDirectory.appendingPathComponent(cleaned).path
        }

        return URL(fileURLWithPath: expanded).standardizedFileURL
    }

    /// Splits a directory URL into clickable breadcrumb segments.
    /// Recognizes mounted Cloud Drives first (e.g., `Google Drive › My Drive`), then collapses `/Users/<name>` into `Home`.
    public func breadcrumbs(
        for url: URL,
        collapseHome: Bool = true,
        cloudDrives: [CloudDrive] = []
    ) -> [BreadcrumbSegment] {
        let normalized = url.standardizedFileURL
        let targetPath = normalized.path

        // Prefer matching the longest cloud drive root so virtual drives display cleanly
        if let matchedDrive = cloudDrives
            .filter({ targetPath == $0.url.path || targetPath.hasPrefix($0.url.path + "/") })
            .max(by: { $0.url.path.count < $1.url.path.count }) {
            let rootTitle: String
            if let acct = matchedDrive.accountLabel, !acct.isEmpty {
                rootTitle = "\(matchedDrive.name) (\(acct))"
            } else {
                rootTitle = matchedDrive.name
            }
            var segments: [BreadcrumbSegment] = [
                BreadcrumbSegment(
                    title: rootTitle,
                    url: matchedDrive.url,
                    isHome: false,
                    cloudProvider: matchedDrive.provider
                )
            ]
            if targetPath != matchedDrive.url.path {
                let relative = String(targetPath.dropFirst(matchedDrive.url.path.count + 1))
                var running = matchedDrive.url
                for component in relative.split(separator: "/").map(String.init) {
                    running = running.appendingPathComponent(component)
                    segments.append(BreadcrumbSegment(title: component, url: running))
                }
            }
            return segments
        }

        let homePath = homeDirectory.path

        if collapseHome && (targetPath == homePath || targetPath.hasPrefix(homePath + "/")) {
            var segments: [BreadcrumbSegment] = [
                BreadcrumbSegment(title: "Home", url: homeDirectory, isHome: true)
            ]
            if targetPath != homePath {
                let relative = String(targetPath.dropFirst(homePath.count + 1))
                var running = homeDirectory
                for component in relative.split(separator: "/").map(String.init) {
                    running = running.appendingPathComponent(component)
                    segments.append(BreadcrumbSegment(title: component, url: running))
                }
            }
            return segments
        }

        var segments: [BreadcrumbSegment] = [
            BreadcrumbSegment(title: "/", url: URL(fileURLWithPath: "/"))
        ]
        var running = URL(fileURLWithPath: "/")
        for component in normalized.pathComponents where component != "/" {
            running = running.appendingPathComponent(component)
            segments.append(BreadcrumbSegment(title: component, url: running))
        }
        return segments
    }

    /// Returns matching child directory URLs for Tab autocomplete inside the editable address bar.
    public func autocompleteDirectories(
        for input: String,
        relativeTo currentDirectory: URL,
        fileManager: FileManager = .default,
        limit: Int = 12
    ) -> [URL] {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let endsWithSlash = trimmed.hasSuffix("/")
        let resolved = resolve(trimmed, relativeTo: currentDirectory)

        let searchDir: URL
        let prefix: String
        if endsWithSlash {
            searchDir = resolved
            prefix = ""
        } else {
            searchDir = resolved.deletingLastPathComponent()
            prefix = resolved.lastPathComponent.lowercased()
        }

        guard let entries = try? fileManager.contentsOfDirectory(
            at: searchDir,
            includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey, .isHiddenKey],
            options: []
        ) else {
            return []
        }

        let showHidden = prefix.hasPrefix(".")
        let matches = entries.compactMap { candidate -> URL? in
            let values = try? candidate.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isHiddenKey])
            guard values?.isDirectory == true && values?.isPackage != true else { return nil }
            let name = candidate.lastPathComponent
            if !showHidden && (values?.isHidden == true || name.hasPrefix(".")) {
                return nil
            }
            if !prefix.isEmpty && !name.lowercased().hasPrefix(prefix) {
                return nil
            }
            return searchDir.appendingPathComponent(name)
        }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

        return Array(matches.prefix(limit))
    }

    /// Computes longest common prefix among autocomplete candidates (bash/zsh style Tab completion).
    public func commonPrefixPath(for matches: [URL]) -> String? {
        guard let first = matches.first?.path else { return nil }
        if matches.count == 1 {
            return first.hasSuffix("/") ? first : first + "/"
        }
        var prefix = first
        for url in matches.dropFirst() {
            let path = url.path
            var shared = ""
            for (c1, c2) in zip(prefix, path) {
                if c1 == c2 {
                    shared.append(c1)
                } else {
                    break
                }
            }
            prefix = shared
            if prefix.isEmpty { return nil }
        }
        return prefix
    }
}
