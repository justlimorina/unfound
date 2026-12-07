import AppKit
import SwiftUI

/// Inline NSTextField for F2 renaming that auto-focuses and selects only the filename stem (excluding extension).
struct InlineRenameField: NSViewRepresentable {
    let initialName: String
    let stemLength: Int
    let onCommit: (String) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.stringValue = initialName
        field.font = .systemFont(ofSize: 13)
        field.isBezeled = true
        field.bezelStyle = .roundedBezel
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingMiddle
        field.delegate = context.coordinator

        DispatchQueue.main.async {
            field.window?.makeFirstResponder(field)
            if let editor = field.currentEditor() {
                let totalLen = (initialName as NSString).length
                let safeStem = max(0, min(stemLength, totalLen))
                editor.selectedRange = NSRange(location: 0, length: safeStem)
            }
        }
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {}

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: InlineRenameField
        private var finished = false

        init(_ parent: InlineRenameField) {
            self.parent = parent
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            guard !finished, let field = obj.object as? NSTextField else { return }
            finished = true
            parent.onCommit(field.stringValue)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                guard !finished, let field = control as? NSTextField else { return true }
                finished = true
                parent.onCommit(field.stringValue)
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                guard !finished else { return true }
                finished = true
                parent.onCancel()
                return true
            }
            return false
        }
    }
}
