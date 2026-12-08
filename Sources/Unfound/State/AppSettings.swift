import AppKit
import Combine
import Foundation
import UnfoundCore

public enum AppearancePreference: String, CaseIterable, Codable, Identifiable, Sendable {
    case dark
    case system
    case light

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .dark: return "Dark (Default)"
        case .system: return "Follow System"
        case .light: return "Light"
        }
    }
}

public enum BrowserViewMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case list
    case grid

    public var id: String { rawValue }
}

public enum TerminalPreference: String, CaseIterable, Codable, Identifiable, Sendable {
    case auto
    case terminal
    case iterm
    case ghostty
    case warp
    case kitty
    case wezterm

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .auto: return "Auto-detect"
        case .terminal: return "Terminal.app"
        case .iterm: return "iTerm2"
        case .ghostty: return "Ghostty"
        case .warp: return "Warp"
        case .kitty: return "Kitty"
        case .wezterm: return "WezTerm"
        }
    }
}

@MainActor
public final class AppSettings: ObservableObject {
    public static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let appearance = "unfound.appearance"
        static let viewMode = "unfound.viewMode"
        static let showHiddenFiles = "unfound.showHiddenFiles"
        static let foldersFirst = "unfound.foldersFirst"
        static let collapseHome = "unfound.collapseHome"
        static let terminal = "unfound.terminal"
        static let bookmarks = "unfound.bookmarks"
        static let shortcuts = "unfound.shortcuts"
        static let showCloudDrives = "unfound.showCloudDrives"
        static let customCloudDrives = "unfound.customCloudDrives"
        static let hiddenCloudDrives = "unfound.hiddenCloudDrives"
    }

    @Published public var appearance: AppearancePreference {
        didSet {
            defaults.set(appearance.rawValue, forKey: Keys.appearance)
            applyAppearance()
        }
    }

    @Published public var viewMode: BrowserViewMode {
        didSet { defaults.set(viewMode.rawValue, forKey: Keys.viewMode) }
    }

    @Published public var showHiddenFiles: Bool {
        didSet { defaults.set(showHiddenFiles, forKey: Keys.showHiddenFiles) }
    }

    @Published public var foldersFirst: Bool {
        didSet { defaults.set(foldersFirst, forKey: Keys.foldersFirst) }
    }

    @Published public var collapseHomeBreadcrumb: Bool {
        didSet { defaults.set(collapseHomeBreadcrumb, forKey: Keys.collapseHome) }
    }

    @Published public var terminalPreference: TerminalPreference {
        didSet { defaults.set(terminalPreference.rawValue, forKey: Keys.terminal) }
    }

    @Published public var pinnedBookmarks: [URL] {
        didSet {
            defaults.set(pinnedBookmarks.map(\.path), forKey: Keys.bookmarks)
        }
    }

    @Published public var shortcuts: ShortcutMap {
        didSet {
            if let data = try? JSONEncoder().encode(shortcuts) {
                defaults.set(data, forKey: Keys.shortcuts)
            }
        }
    }

    @Published public var showCloudDrives: Bool {
        didSet { defaults.set(showCloudDrives, forKey: Keys.showCloudDrives) }
    }

    @Published public var customCloudDrives: [CloudDrive] {
        didSet {
            if let data = try? JSONEncoder().encode(customCloudDrives) {
                defaults.set(data, forKey: Keys.customCloudDrives)
            }
        }
    }

    @Published public var hiddenCloudDrivePaths: Set<String> {
        didSet {
            defaults.set(Array(hiddenCloudDrivePaths), forKey: Keys.hiddenCloudDrives)
        }
    }

    /// True while the user is actively recording a new shortcut in Settings so global key routing pauses.
    @Published public var isRecordingShortcut: Bool = false

    private init() {
        if let raw = defaults.string(forKey: Keys.appearance),
           let pref = AppearancePreference(rawValue: raw) {
            self.appearance = pref
        } else {
            self.appearance = .dark
        }

        if let raw = defaults.string(forKey: Keys.viewMode),
           let mode = BrowserViewMode(rawValue: raw) {
            self.viewMode = mode
        } else {
            self.viewMode = .list
        }

        self.showHiddenFiles = defaults.object(forKey: Keys.showHiddenFiles) as? Bool ?? false
        self.foldersFirst = defaults.object(forKey: Keys.foldersFirst) as? Bool ?? true
        self.collapseHomeBreadcrumb = defaults.object(forKey: Keys.collapseHome) as? Bool ?? true

        if let raw = defaults.string(forKey: Keys.terminal),
           let term = TerminalPreference(rawValue: raw) {
            self.terminalPreference = term
        } else {
            self.terminalPreference = .auto
        }

        let storedPaths = defaults.stringArray(forKey: Keys.bookmarks) ?? []
        self.pinnedBookmarks = storedPaths.map { URL(fileURLWithPath: $0) }

        if let data = defaults.data(forKey: Keys.shortcuts),
           let decoded = try? JSONDecoder().decode(ShortcutMap.self, from: data) {
            self.shortcuts = decoded.mergedWithDefaults()
        } else {
            self.shortcuts = ShortcutMap()
        }

        self.showCloudDrives = defaults.object(forKey: Keys.showCloudDrives) as? Bool ?? true

        if let data = defaults.data(forKey: Keys.customCloudDrives),
           let decoded = try? JSONDecoder().decode([CloudDrive].self, from: data) {
            self.customCloudDrives = decoded
        } else {
            self.customCloudDrives = []
        }

        let hiddenArray = defaults.stringArray(forKey: Keys.hiddenCloudDrives) ?? []
        self.hiddenCloudDrivePaths = Set(hiddenArray)
    }

    public func applyAppearance() {
        switch appearance {
        case .dark:
            NSApp?.appearance = NSAppearance(named: .darkAqua)
        case .light:
            NSApp?.appearance = NSAppearance(named: .aqua)
        case .system:
            NSApp?.appearance = nil
        }
    }
}
