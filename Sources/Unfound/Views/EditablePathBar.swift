import AppKit
import SwiftUI
import UnfoundCore

struct EditablePathBar: View {
    @ObservedObject var viewModel: BrowserViewModel
    @ObservedObject var tab: TabState
    @ObservedObject var settings: AppSettings

    @State private var draftPath: String = ""
    @State private var suggestions: [URL] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                if tab.isEditingPath {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 8)

                    PathEditorField(
                        text: $draftPath,
                        onSubmit: {
                            let submitted = draftPath
                            suggestions = []
                            tab.isEditingPath = false
                            viewModel.navigateFromAddressBar(submitted)
                        },
                        onCancel: {
                            suggestions = []
                            tab.isEditingPath = false
                        },
                        onTabAutocomplete: {
                            runAutocomplete()
                        }
                    )
                    .frame(height: 24)
                } else {
                    breadcrumbBar
                }

                Button {
                    viewModel.copyPath(tab.currentDirectory)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Copy current path (\(settings.shortcuts.primaryCombo(for: .copyPath)?.displayString ?? "⇧⌘C"))")
                .padding(.trailing, 4)
            }
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(tab.isEditingPath ? 1.0 : 0.72))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        tab.isEditingPath ? Color.accentColor.opacity(0.85) : Color.primary.opacity(0.12),
                        lineWidth: tab.isEditingPath ? 1.5 : 1
                    )
            )
            .onChange(of: tab.isEditingPath) { _, isEditing in
                if isEditing {
                    draftPath = tab.currentDirectory.path
                    suggestions = []
                } else {
                    suggestions = []
                }
            }
            .onChange(of: draftPath) { _, newValue in
                if tab.isEditingPath {
                    suggestions = viewModel.pathResolver.autocompleteDirectories(
                        for: newValue,
                        relativeTo: tab.currentDirectory,
                        limit: 6
                    )
                }
            }
        }
        .popover(
            isPresented: Binding(
                get: { tab.isEditingPath && !suggestions.isEmpty },
                set: { if !$0 { suggestions = [] } }
            ),
            arrowEdge: .bottom
        ) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(suggestions, id: \.self) { url in
                    Button {
                        draftPath = url.path + "/"
                        tab.isEditingPath = false
                        suggestions = []
                        viewModel.navigate(to: url)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder.fill")
                                .foregroundStyle(Color.accentColor)
                                .font(.system(size: 12))
                            Text(url.lastPathComponent)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(url.path)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.head)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
            .frame(minWidth: 320, maxWidth: 480)
        }
    }

    private var breadcrumbBar: some View {
        let segments = viewModel.pathResolver.breadcrumbs(
            for: tab.currentDirectory,
            collapseHome: settings.collapseHomeBreadcrumb,
            cloudDrives: viewModel.cloudDrives
        )

        return HStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                            if index > 0 {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 1)
                            }

                            Button {
                                viewModel.navigate(to: segment.url)
                            } label: {
                                HStack(spacing: 4) {
                                    if let provider = segment.cloudProvider {
                                        Image(systemName: provider.symbolName)
                                            .font(.system(size: 11))
                                            .foregroundStyle(Color.cyan.opacity(0.9))
                                    } else if segment.isHome {
                                        Image(systemName: "house.fill")
                                            .font(.system(size: 11))
                                    }
                                    Text(segment.title)
                                        .font(.system(size: 12.5, weight: index == segments.count - 1 ? .semibold : .regular))
                                        .foregroundStyle(index == segments.count - 1 ? .primary : .secondary)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(index == segments.count - 1 ? Color.primary.opacity(0.08) : Color.clear)
                                )
                            }
                            .buttonStyle(.plain)
                            .id(segment.id)
                            .contextMenu {
                                Button("Open in New Tab") {
                                    viewModel.newTab(at: segment.url)
                                }
                                Button("Copy Path") {
                                    viewModel.copyPath(segment.url)
                                }
                                Button("Open in Terminal") {
                                    viewModel.openInTerminal(url: segment.url)
                                }
                            }
                        }

                        // Clickable trailing space inside the address bar switches directly to editable text mode!
                        Color.clear
                            .frame(minWidth: 40, maxWidth: .infinity, minHeight: 28)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                beginEditing()
                            }
                    }
                    .padding(.leading, 6)
                }
                .onChange(of: tab.currentDirectory) { _, _ in
                    if let last = segments.last {
                        proxy.scrollTo(last.id, anchor: .trailing)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                beginEditing()
            }

            Button {
                beginEditing()
            } label: {
                Image(systemName: "pencil.line")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Edit path (\(settings.shortcuts.primaryCombo(for: .editPath)?.displayString ?? "⌘L"))")
        }
    }

    private func beginEditing() {
        draftPath = tab.currentDirectory.path
        tab.isEditingPath = true
    }

    private func runAutocomplete() {
        let matches = viewModel.pathResolver.autocompleteDirectories(
            for: draftPath,
            relativeTo: tab.currentDirectory,
            limit: 12
        )
        suggestions = Array(matches.prefix(6))
        if let completed = viewModel.pathResolver.commonPrefixPath(for: matches) {
            draftPath = completed
        }
    }
}

/// AppKit NSTextField wrapper for bulletproof focus, select-all, Enter, Esc, and Tab autocomplete.
struct PathEditorField: NSViewRepresentable {
    @Binding var text: String
    let onSubmit: () -> Void
    let onCancel: () -> Void
    let onTabAutocomplete: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .monospacedSystemFont(ofSize: 12.5, weight: .regular)
        field.textColor = .labelColor
        field.lineBreakMode = .byTruncatingHead
        field.usesSingleLineMode = true
        field.delegate = context.coordinator
        field.stringValue = text

        DispatchQueue.main.async {
            field.window?.makeFirstResponder(field)
            field.currentEditor()?.selectAll(nil)
        }
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        if nsView.stringValue != text {
            nsView.stringValue = text
            if let editor = nsView.currentEditor() {
                editor.selectedRange = NSRange(location: (text as NSString).length, length: 0)
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: PathEditorField

        init(_ parent: PathEditorField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                parent.onSubmit()
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                parent.onCancel()
                return true
            }
            if commandSelector == #selector(NSResponder.insertTab(_:)) {
                parent.onTabAutocomplete()
                return true
            }
            return false
        }
    }
}
