import Foundation

public enum ShortcutAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case editPath
    case openItem
    case renameItem
    case trashItem
    case permanentDelete
    case quickLook
    case cut
    case copy
    case paste
    case copyPath
    case toggleHiddenFiles
    case goUp
    case goBack
    case goForward
    case goHome
    case newFolder
    case newEmptyFile
    case newTab
    case closeTab
    case focusSearch
    case openTerminal
    case getInfo
    case refresh
    case selectAll

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .editPath: return "Edit Address Bar"
        case .openItem: return "Open Selected"
        case .renameItem: return "Rename Selected"
        case .trashItem: return "Move to Trash"
        case .permanentDelete: return "Delete Permanently"
        case .quickLook: return "Quick Look Preview"
        case .cut: return "Cut"
        case .copy: return "Copy"
        case .paste: return "Paste"
        case .copyPath: return "Copy Full Path"
        case .toggleHiddenFiles: return "Toggle Hidden Files"
        case .goUp: return "Go to Parent Folder"
        case .goBack: return "Go Back"
        case .goForward: return "Go Forward"
        case .goHome: return "Go to Home"
        case .newFolder: return "New Folder"
        case .newEmptyFile: return "New Empty File"
        case .newTab: return "New Tab"
        case .closeTab: return "Close Tab"
        case .focusSearch: return "Filter / Search Folder"
        case .openTerminal: return "Open in Terminal"
        case .getInfo: return "Get Info"
        case .refresh: return "Refresh Folder"
        case .selectAll: return "Select All"
        }
    }

    public var category: String {
        switch self {
        case .editPath, .goUp, .goBack, .goForward, .goHome, .focusSearch, .refresh:
            return "Navigation"
        case .openItem, .renameItem, .trashItem, .permanentDelete, .quickLook, .newFolder, .newEmptyFile, .getInfo, .openTerminal:
            return "File Actions"
        case .cut, .copy, .paste, .copyPath, .selectAll:
            return "Clipboard & Selection"
        case .toggleHiddenFiles, .newTab, .closeTab:
            return "View & Tabs"
        }
    }
}

public struct ShortcutModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let command = ShortcutModifiers(rawValue: 1 << 0)
    public static let control = ShortcutModifiers(rawValue: 1 << 1)
    public static let option  = ShortcutModifiers(rawValue: 1 << 2)
    public static let shift   = ShortcutModifiers(rawValue: 1 << 3)

    public var displaySymbols: String {
        var result = ""
        if contains(.control) { result += "⌃" }
        if contains(.option)  { result += "⌥" }
        if contains(.shift)   { result += "⇧" }
        if contains(.command) { result += "⌘" }
        return result
    }
}

/// Canonical virtual key codes matching macOS Carbon/HIToolbox key codes so KeyCombo stays platform-clean in UnfoundCore.
public enum KeyCode {
    public static let a: UInt16 = 0
    public static let c: UInt16 = 8
    public static let f: UInt16 = 3
    public static let g: UInt16 = 5
    public static let h: UInt16 = 4
    public static let i: UInt16 = 34
    public static let l: UInt16 = 37
    public static let n: UInt16 = 45
    public static let r: UInt16 = 15
    public static let t: UInt16 = 17
    public static let v: UInt16 = 9
    public static let w: UInt16 = 13
    public static let x: UInt16 = 7
    public static let period: UInt16 = 47
    public static let leftBracket: UInt16 = 33
    public static let rightBracket: UInt16 = 30
    public static let returnKey: UInt16 = 36
    public static let numpadEnter: UInt16 = 76
    public static let space: UInt16 = 49
    public static let backspace: UInt16 = 51
    public static let forwardDelete: UInt16 = 117
    public static let escape: UInt16 = 53
    public static let tab: UInt16 = 48
    public static let f2: UInt16 = 120
    public static let f5: UInt16 = 96
    public static let leftArrow: UInt16 = 123
    public static let rightArrow: UInt16 = 124
    public static let downArrow: UInt16 = 125
    public static let upArrow: UInt16 = 126
}

public struct KeyCombo: Codable, Hashable, Sendable {
    public let keyCode: UInt16
    public let modifiers: ShortcutModifiers
    public let keyLabel: String

    public init(keyCode: UInt16, modifiers: ShortcutModifiers = [], keyLabel: String? = nil) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyLabel = keyLabel ?? Self.label(for: keyCode)
    }

    public var displayString: String {
        modifiers.displaySymbols + keyLabel
    }

    public func matches(keyCode: UInt16, modifiers: ShortcutModifiers) -> Bool {
        if self.keyCode == KeyCode.returnKey && keyCode == KeyCode.numpadEnter && self.modifiers == modifiers {
            return true
        }
        return self.keyCode == keyCode && self.modifiers == modifiers
    }

    public static func label(for keyCode: UInt16) -> String {
        switch keyCode {
        case KeyCode.a: return "A"
        case KeyCode.c: return "C"
        case KeyCode.f: return "F"
        case KeyCode.g: return "G"
        case KeyCode.h: return "H"
        case KeyCode.i: return "I"
        case KeyCode.l: return "L"
        case KeyCode.n: return "N"
        case KeyCode.r: return "R"
        case KeyCode.t: return "T"
        case KeyCode.v: return "V"
        case KeyCode.w: return "W"
        case KeyCode.x: return "X"
        case KeyCode.period: return "."
        case KeyCode.leftBracket: return "["
        case KeyCode.rightBracket: return "]"
        case KeyCode.returnKey, KeyCode.numpadEnter: return "↵"
        case KeyCode.space: return "Space"
        case KeyCode.backspace: return "⌫"
        case KeyCode.forwardDelete: return "⌦"
        case KeyCode.escape: return "Esc"
        case KeyCode.tab: return "⇥"
        case KeyCode.f2: return "F2"
        case KeyCode.f5: return "F5"
        case KeyCode.leftArrow: return "←"
        case KeyCode.rightArrow: return "→"
        case KeyCode.downArrow: return "↓"
        case KeyCode.upArrow: return "↑"
        default: return "Key(\(keyCode))"
        }
    }
}

public struct ShortcutMap: Codable, Equatable, Sendable {
    public var bindings: [ShortcutAction: [KeyCombo]]

    public init(bindings: [ShortcutAction: [KeyCombo]] = ShortcutMap.windowsLinuxDefaults) {
        self.bindings = bindings
    }

    /// Standard Windows Explorer + GNOME Nautilus ergonomics (with macOS Command equivalents included where helpful).
    public static let windowsLinuxDefaults: [ShortcutAction: [KeyCombo]] = [
        .editPath: [
            KeyCombo(keyCode: KeyCode.l, modifiers: [.command]),
            KeyCombo(keyCode: KeyCode.l, modifiers: [.control]),
            KeyCombo(keyCode: KeyCode.g, modifiers: [.command, .shift])
        ],
        .openItem: [
            KeyCombo(keyCode: KeyCode.returnKey)
        ],
        .renameItem: [
            KeyCombo(keyCode: KeyCode.f2)
        ],
        .trashItem: [
            KeyCombo(keyCode: KeyCode.backspace),
            KeyCombo(keyCode: KeyCode.forwardDelete),
            KeyCombo(keyCode: KeyCode.backspace, modifiers: [.command])
        ],
        .permanentDelete: [
            KeyCombo(keyCode: KeyCode.backspace, modifiers: [.shift]),
            KeyCombo(keyCode: KeyCode.forwardDelete, modifiers: [.shift])
        ],
        .quickLook: [
            KeyCombo(keyCode: KeyCode.space)
        ],
        .cut: [
            KeyCombo(keyCode: KeyCode.x, modifiers: [.command])
        ],
        .copy: [
            KeyCombo(keyCode: KeyCode.c, modifiers: [.command])
        ],
        .paste: [
            KeyCombo(keyCode: KeyCode.v, modifiers: [.command])
        ],
        .copyPath: [
            KeyCombo(keyCode: KeyCode.c, modifiers: [.command, .shift])
        ],
        .toggleHiddenFiles: [
            KeyCombo(keyCode: KeyCode.h, modifiers: [.control]),
            KeyCombo(keyCode: KeyCode.period, modifiers: [.command, .shift])
        ],
        .goUp: [
            KeyCombo(keyCode: KeyCode.upArrow, modifiers: [.option]),
            KeyCombo(keyCode: KeyCode.upArrow, modifiers: [.command])
        ],
        .goBack: [
            KeyCombo(keyCode: KeyCode.leftArrow, modifiers: [.option]),
            KeyCombo(keyCode: KeyCode.leftBracket, modifiers: [.command])
        ],
        .goForward: [
            KeyCombo(keyCode: KeyCode.rightArrow, modifiers: [.option]),
            KeyCombo(keyCode: KeyCode.rightBracket, modifiers: [.command])
        ],
        .goHome: [
            KeyCombo(keyCode: KeyCode.h, modifiers: [.command, .shift])
        ],
        .newFolder: [
            KeyCombo(keyCode: KeyCode.n, modifiers: [.command, .shift])
        ],
        .newEmptyFile: [
            KeyCombo(keyCode: KeyCode.n, modifiers: [.command, .option])
        ],
        .newTab: [
            KeyCombo(keyCode: KeyCode.t, modifiers: [.command])
        ],
        .closeTab: [
            KeyCombo(keyCode: KeyCode.w, modifiers: [.command])
        ],
        .focusSearch: [
            KeyCombo(keyCode: KeyCode.f, modifiers: [.command])
        ],
        .openTerminal: [
            KeyCombo(keyCode: KeyCode.t, modifiers: [.command, .shift])
        ],
        .getInfo: [
            KeyCombo(keyCode: KeyCode.i, modifiers: [.command])
        ],
        .refresh: [
            KeyCombo(keyCode: KeyCode.f5),
            KeyCombo(keyCode: KeyCode.r, modifiers: [.command])
        ],
        .selectAll: [
            KeyCombo(keyCode: KeyCode.a, modifiers: [.command])
        ]
    ]

    public func primaryCombo(for action: ShortcutAction) -> KeyCombo? {
        bindings[action]?.first
    }

    public func allCombos(for action: ShortcutAction) -> [KeyCombo] {
        bindings[action] ?? []
    }

    public func action(matching keyCode: UInt16, modifiers: ShortcutModifiers) -> ShortcutAction? {
        for action in ShortcutAction.allCases {
            guard let combos = bindings[action] else { continue }
            if combos.contains(where: { $0.matches(keyCode: keyCode, modifiers: modifiers) }) {
                return action
            }
        }
        return nil
    }

    /// Assigns a new primary shortcut to `action`, removing conflicting duplicates from other actions.
    public mutating func setPrimary(_ combo: KeyCombo, for action: ShortcutAction) {
        for other in ShortcutAction.allCases where other != action {
            if var list = bindings[other] {
                list.removeAll { $0 == combo }
                bindings[other] = list
            }
        }
        var current = bindings[action] ?? []
        current.removeAll { $0 == combo }
        current.insert(combo, at: 0)
        bindings[action] = current
    }

    /// Replaces all shortcuts for an action with a single user-chosen combo.
    public mutating func replaceAll(with combo: KeyCombo, for action: ShortcutAction) {
        for other in ShortcutAction.allCases where other != action {
            if var list = bindings[other] {
                list.removeAll { $0 == combo }
                bindings[other] = list
            }
        }
        bindings[action] = [combo]
    }

    public mutating func reset(action: ShortcutAction) {
        bindings[action] = Self.windowsLinuxDefaults[action] ?? []
    }

    public mutating func resetAll() {
        bindings = Self.windowsLinuxDefaults
    }

    public func mergedWithDefaults() -> ShortcutMap {
        var copy = self
        for action in ShortcutAction.allCases where copy.bindings[action] == nil {
            copy.bindings[action] = Self.windowsLinuxDefaults[action] ?? []
        }
        return copy
    }
}
