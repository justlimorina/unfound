import Foundation
import Testing
@testable import UnfoundCore

@Suite("NavigationHistory & ShortcutMap")
struct HistoryAndShortcutTests {
    @Test("Tracks back/forward history and clears forward branch on new navigation")
    func navigationHistory() {
        let root = URL(fileURLWithPath: "/Users/tester")
        let docs = URL(fileURLWithPath: "/Users/tester/Documents")
        let dl = URL(fileURLWithPath: "/Users/tester/Downloads")
        let desktop = URL(fileURLWithPath: "/Users/tester/Desktop")

        var history = NavigationHistory(initial: root)
        #expect(!history.canGoBack)
        #expect(!history.canGoForward)

        history.navigate(to: docs)
        history.navigate(to: dl)
        #expect(history.current == dl)
        #expect(history.goBack() == docs)
        #expect(history.canGoForward)

        history.navigate(to: desktop)
        #expect(!history.canGoForward)
        #expect(history.current == desktop)
        #expect(history.goBack() == docs)
    }

    @Test("Matches Windows/Linux defaults and resolves remapped shortcut conflicts")
    func shortcutCustomization() throws {
        var map = ShortcutMap()
        #expect(map.action(matching: KeyCode.f2, modifiers: []) == .renameItem)
        #expect(map.action(matching: KeyCode.l, modifiers: [.control]) == .editPath)
        #expect(map.action(matching: KeyCode.l, modifiers: [.command]) == .editPath)
        #expect(map.action(matching: KeyCode.h, modifiers: [.control]) == .toggleHiddenFiles)
        #expect(map.action(matching: KeyCode.backspace, modifiers: []) == .trashItem)

        // Remap renameItem to Cmd+R (previously bound to refresh)
        let cmdR = KeyCombo(keyCode: KeyCode.r, modifiers: [.command])
        map.replaceAll(with: cmdR, for: .renameItem)
        #expect(map.action(matching: KeyCode.r, modifiers: [.command]) == .renameItem)
        #expect(map.action(matching: KeyCode.f2, modifiers: []) == nil)

        // Verify JSON Codable roundtrip
        let encoded = try JSONEncoder().encode(map)
        let decoded = try JSONDecoder().decode(ShortcutMap.self, from: encoded)
        #expect(decoded == map)
    }
}
