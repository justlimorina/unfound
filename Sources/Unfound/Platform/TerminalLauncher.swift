import AppKit
import Foundation

public struct OpenWithApp: Identifiable, Hashable, Sendable {
    public var id: URL { appURL }
    public let appURL: URL
    public let name: String
}

@MainActor
public enum TerminalLauncher {
    private static let candidates: [(pref: TerminalPreference, bundleID: String)] = [
        (.ghostty, "com.mitchellh.ghostty"),
        (.warp, "dev.warp.Warp-Stable"),
        (.iterm, "com.googlecode.iterm2"),
        (.kitty, "net.kovidgoyal.kitty"),
        (.wezterm, "com.github.wez.wezterm"),
        (.terminal, "com.apple.Terminal")
    ]

    public static func openTerminal(at directory: URL, preference: TerminalPreference) {
        let dirURL = directory.standardizedFileURL
        let chosenBundleID: String

        if preference == .auto {
            chosenBundleID = candidates.first {
                NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.bundleID) != nil
            }?.bundleID ?? "com.apple.Terminal"
        } else {
            let match = candidates.first { $0.pref == preference }?.bundleID ?? "com.apple.Terminal"
            if NSWorkspace.shared.urlForApplication(withBundleIdentifier: match) != nil {
                chosenBundleID = match
            } else {
                chosenBundleID = "com.apple.Terminal"
            }
        }

        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: chosenBundleID) {
            let config = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.open([dirURL], withApplicationAt: appURL, configuration: config)
        } else {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            proc.arguments = ["-a", "Terminal", dirURL.path]
            try? proc.run()
        }
    }

    public static func applicationsForOpening(_ fileURL: URL) -> [OpenWithApp] {
        let urls = NSWorkspace.shared.urlsForApplications(toOpen: fileURL)
        let seen = NSMutableSet()
        var result: [OpenWithApp] = []
        for appURL in urls {
            let path = appURL.path
            if seen.contains(path) { continue }
            seen.add(path)
            let name = appURL.deletingPathExtension().lastPathComponent
            result.append(OpenWithApp(appURL: appURL, name: name))
        }
        return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
