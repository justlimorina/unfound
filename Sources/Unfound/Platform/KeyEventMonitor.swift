import AppKit
import UnfoundCore

public extension NSEvent.ModifierFlags {
    var unfoundModifiers: ShortcutModifiers {
        var result: ShortcutModifiers = []
        if contains(.command) { result.insert(.command) }
        if contains(.control) { result.insert(.control) }
        if contains(.option)  { result.insert(.option) }
        if contains(.shift)   { result.insert(.shift) }
        return result
    }
}

public extension KeyCombo {
    static func from(event: NSEvent) -> KeyCombo {
        let mods = event.modifierFlags.unfoundModifiers
        let label = Self.label(for: event.keyCode, charactersIgnoringModifiers: event.charactersIgnoringModifiers)
        return KeyCombo(keyCode: event.keyCode, modifiers: mods, keyLabel: label)
    }

    static func label(for keyCode: UInt16, charactersIgnoringModifiers: String?) -> String {
        let known = KeyCombo.label(for: keyCode)
        if !known.hasPrefix("Key(") {
            return known
        }
        if let chars = charactersIgnoringModifiers?.uppercased(), !chars.isEmpty {
            let trimmed = chars.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        return known
    }
}

@MainActor
public final class KeyEventMonitor {
    private var monitor: Any?

    public init() {}

    public func start(handler: @escaping @MainActor (NSEvent) -> Bool) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let handled = MainActor.assumeIsolated {
                handler(event)
            }
            return handled ? nil : event
        }
    }

    public func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    public static func isEditingText(in window: NSWindow?) -> Bool {
        guard let responder = window?.firstResponder else { return false }
        return responder is NSTextView || responder is NSTextField
    }
}
