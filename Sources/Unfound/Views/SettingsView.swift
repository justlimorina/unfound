import AppKit
import SwiftUI
import UnfoundCore

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: SettingsTab = .shortcuts
    @State private var recordingAction: ShortcutAction?
    @State private var recorderMonitor: Any?

    enum SettingsTab: String, CaseIterable, Identifiable {
        case general = "General"
        case shortcuts = "Shortcuts"
        var id: String { rawValue }
    }

    private let categories = ["Navigation", "File Actions", "Clipboard & Selection", "View & Tabs"]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Unfound Settings")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Picker("", selection: $selectedTab) {
                    ForEach(SettingsTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 210)
                Spacer()
                Button("Done") {
                    stopRecording()
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            Group {
                if selectedTab == .general {
                    generalPane
                } else {
                    shortcutsPane
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 620, height: 500)
        .onDisappear {
            stopRecording()
        }
    }

    private var generalPane: some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: $settings.appearance) {
                    ForEach(AppearancePreference.allCases) { pref in
                        Text(pref.title).tag(pref)
                    }
                }
                Toggle("Collapse Home folder in Breadcrumb bar", isOn: $settings.collapseHomeBreadcrumb)
            }

            Section("Browsing") {
                Toggle("Always keep folders on top of files", isOn: $settings.foldersFirst)
                Toggle("Show hidden dotfiles (.env, .git, ...)", isOn: $settings.showHiddenFiles)
            }

            Section("Terminal Integration") {
                Picker("Open in Terminal App", selection: $settings.terminalPreference) {
                    ForEach(TerminalPreference.allCases) { pref in
                        Text(pref.title).tag(pref)
                    }
                }
            }

            Section("Cloud Drives") {
                Toggle("Show Cloud Drives in Sidebar (Google Drive, OneDrive, iCloud, ...)", isOn: $settings.showCloudDrives)

                if !settings.customCloudDrives.isEmpty {
                    ForEach(settings.customCloudDrives) { drive in
                        HStack {
                            Image(systemName: drive.provider.symbolName)
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(drive.name)
                                Text(drive.url.path)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            Button("Remove") {
                                settings.customCloudDrives.removeAll { $0.id == drive.id }
                            }
                            .controlSize(.small)
                        }
                    }
                }

                if !settings.hiddenCloudDrivePaths.isEmpty {
                    Button("Restore \(settings.hiddenCloudDrivePaths.count) Hidden Cloud Drive(s)") {
                        settings.hiddenCloudDrivePaths.removeAll()
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var shortcutsPane: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Click any shortcut pill to record a new key combination. Press Esc to cancel recording.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Reset All Defaults") {
                    stopRecording()
                    settings.shortcuts.resetAll()
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(categories, id: \.self) { category in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(category.uppercased())
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)

                            VStack(spacing: 0) {
                                let actions = ShortcutAction.allCases.filter { $0.category == category }
                                ForEach(Array(actions.enumerated()), id: \.element.id) { idx, action in
                                    shortcutRow(action)
                                    if idx < actions.count - 1 {
                                        Divider().padding(.leading, 10)
                                    }
                                }
                            }
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.6))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                            )
                        }
                    }
                }
                .padding(16)
            }
        }
    }

    private func shortcutRow(_ action: ShortcutAction) -> some View {
        let isRecording = recordingAction == action
        let combos = settings.shortcuts.allCombos(for: action)

        return HStack(spacing: 10) {
            Text(action.displayName)
                .font(.system(size: 12.5))
                .foregroundStyle(.primary)

            Spacer()

            if isRecording {
                Text("Press key combo…")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.accentColor)
                    )
            } else {
                HStack(spacing: 4) {
                    if combos.isEmpty {
                        shortcutPill("Unassigned", isMuted: true)
                    } else {
                        ForEach(combos, id: \.self) { combo in
                            shortcutPill(combo.displayString, isMuted: false)
                        }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    startRecording(for: action)
                }
            }

            Button {
                if isRecording { stopRecording() }
                settings.shortcuts.reset(action: action)
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help("Reset to default")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private func shortcutPill(_ text: String, isMuted: Bool) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
            .foregroundStyle(isMuted ? .secondary : .primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
            )
    }

    private func startRecording(for action: ShortcutAction) {
        stopRecording()
        recordingAction = action
        settings.isRecordingShortcut = true

        recorderMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated {
                if event.keyCode == KeyCode.escape {
                    self.stopRecording()
                    return
                }
                let combo = KeyCombo.from(event: event)
                self.settings.shortcuts.replaceAll(with: combo, for: action)
                self.stopRecording()
            }
            return nil
        }
    }

    private func stopRecording() {
        if let recorderMonitor {
            NSEvent.removeMonitor(recorderMonitor)
            self.recorderMonitor = nil
        }
        recordingAction = nil
        settings.isRecordingShortcut = false
    }
}
