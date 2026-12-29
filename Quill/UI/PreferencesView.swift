import AppKit
import AVFoundation
import SwiftUI

struct PreferencesView: View {
    @EnvironmentObject private var preferences: AppPreferences
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var stats: LocalStatsStore
    @EnvironmentObject private var history: DictationHistoryStore
    @EnvironmentObject private var shortcuts: ShortcutCoordinator
    @EnvironmentObject private var audioDevices: AudioInputDeviceCatalog
    @EnvironmentObject private var updateChecker: UpdateChecker

    @State private var microphoneGranted = Permissions.microphoneStatus == .authorized
    @State private var accessibilityGranted = Permissions.hasAccessibilityAccess
    @State private var showingClearHistoryConfirmation = false
    @State private var showingResetStatsConfirmation = false

    var body: some View {
        QuillPage(
            title: "Settings",
            subtitle: "Configure your trigger, Flow Bar, microphone, formatting, and privacy."
        ) {
            triggerAndShortcutsCard
            flowBarCard
            microphoneCard
            writingAndFormattingCard
            privacyAndPermissionsCard
            systemCard
        }
        .onAppear {
            audioDevices.refresh()
            refreshPermissions()
        }
        .task {
            while !Task.isCancelled {
                refreshPermissions()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissions()
            audioDevices.refresh()
        }
        .alert("Clear all dictation history?", isPresented: $showingClearHistoryConfirmation) {
            Button("Clear History", role: .destructive) { history.clear() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes all saved transcripts on this Mac.")
        }
        .alert("Reset local statistics?", isPresented: $showingResetStatsConfirmation) {
            Button("Reset Stats", role: .destructive) { stats.reset() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears your word counts, WPM average, streak, and time saved on this Mac.")
        }
    }

    // MARK: - Trigger & Shortcuts

    private var triggerAndShortcutsCard: some View {
        QuillCard(title: "Trigger & Shortcuts") {
            QuillSettingRow(
                title: "Dictation trigger",
                detail: preferences.dictationTrigger.subtitle
            ) {
                Picker("", selection: $preferences.dictationTrigger) {
                    ForEach(DictationTrigger.allCases) { trigger in
                        Text(trigger.title).tag(trigger)
                    }
                }
                .labelsHidden()
                .frame(width: 195)
            }

            if preferences.dictationTrigger == .fnKey {
                QuillFnKeyTipBanner(compact: true)
            }

            QuillDivider()

            QuillSettingRow(
                title: "Trigger behavior",
                detail: preferences.dictationMode.shortLabel
            ) {
                Picker("", selection: $preferences.dictationMode) {
                    ForEach(DictationMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .labelsHidden()
                .frame(width: 245)
            }

            QuillDivider()

            shortcutRow(
                title: "Custom dictation shortcut",
                detail: preferences.dictationTrigger == .customShortcut
                    ? "Active global shortcut to start or stop dictation"
                    : "Used when Trigger is set to Custom shortcut",
                action: .dictation,
                shortcut: shortcuts.dictationShortcut
            )

            QuillDivider()

            shortcutRow(
                title: "Paste last transcript",
                detail: "Re-inserts your latest completed dictation at the cursor",
                action: .pasteLast,
                shortcut: shortcuts.pasteLastShortcut
            )

            Text("Click a shortcut button, then press a key with Command, Option, Control, or Shift. Press Esc to cancel.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func shortcutRow(
        title: String,
        detail: String,
        action: GlobalShortcutAction,
        shortcut: KeyboardShortcut
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            QuillSettingRow(title: title, detail: detail) {
                ShortcutRecorderControl(
                    shortcut: shortcut,
                    isEnabled: !state.phase.isActive,
                    onRecord: { shortcuts.update($0, for: action) }
                )
                .frame(width: 154, height: 28)
            }
            if let error = shortcuts.error(for: action) {
                Text(error)
                    .font(.system(size: 11.5))
                    .foregroundStyle(QuillBrand.amber)
            }
        }
    }

    // MARK: - Flow Bar

    private var flowBarCard: some View {
        QuillCard(title: "Flow Bar") {
            QuillSettingRow(
                title: "Visibility",
                detail: "Choose when the floating Flow Bar appears on screen"
            ) {
                Picker("", selection: $preferences.pillVisibility) {
                    ForEach(PillVisibility.allCases) { visibility in
                        Text(visibility.title).tag(visibility)
                    }
                }
                .labelsHidden()
                .frame(width: 175)
            }

            QuillDivider()

            QuillSettingRow(
                title: "Screen position",
                detail: "You can also drag the Flow Bar directly to dock it"
            ) {
                Picker("", selection: $preferences.pillPosition) {
                    ForEach(PillPosition.allCases) { position in
                        Text(position.title).tag(position)
                    }
                }
                .labelsHidden()
                .frame(width: 175)
            }

            QuillDivider()

            QuillSettingRow(
                title: "Sound effects",
                detail: "Play subtle audio cues when dictation starts and finishes"
            ) {
                Toggle("", isOn: $preferences.soundEffectsEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
        }
    }

    // MARK: - Microphone

    private var microphoneCard: some View {
        QuillCard(title: "Microphone") {
            QuillSettingRow(title: "Audio input", detail: microphoneDetail) {
                Picker("", selection: microphoneSelection) {
                    Text(systemDefaultTitle).tag("")
                    if let preference = preferences.microphonePreference,
                       audioDevices.device(withUID: preference.uid) == nil {
                        Text("\(preference.name) — Unavailable").tag(preference.uid)
                    }
                    ForEach(audioDevices.devices) { device in
                        Text(device.name).tag(device.uid)
                    }
                }
                .labelsHidden()
                .frame(width: 240)
            }

            if let error = audioDevices.lastError {
                Text(error)
                    .font(.system(size: 11.5))
                    .foregroundStyle(QuillBrand.amber)
            }
        }
    }

    // MARK: - Writing & Formatting

    private var writingAndFormattingCard: some View {
        QuillCard(title: "Writing & Formatting") {
            QuillSettingRow(
                title: "Smart cleanup",
                detail: "Remove filler words, apply self-corrections, and adapt tone per app"
            ) {
                Toggle("", isOn: $preferences.enableSmartCleanup)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }

            QuillDivider()

            QuillSettingRow(
                title: "Automatic paragraphing (TinyPar)",
                detail: "Insert clean paragraph breaks on natural topic shifts during longer dictations"
            ) {
                Toggle("", isOn: $preferences.enableParagraphFormatting)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }

            QuillDivider()

            QuillSettingRow(
                title: "When finished",
                detail: preferences.insertionMode == .direct
                    ? "Types formatted text directly into your active cursor"
                    : "Copies formatted text to your clipboard without typing"
            ) {
                Picker("", selection: $preferences.insertionMode) {
                    ForEach(InsertionMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .labelsHidden()
                .frame(width: 185)
            }
        }
    }

    // MARK: - Privacy & Permissions

    private var privacyAndPermissionsCard: some View {
        QuillCard(
            title: "Privacy & Permissions",
            subtitle: "100% on-device. Audio never leaves your Mac."
        ) {
            QuillPermissionRow(
                symbol: "mic.fill",
                title: "Microphone",
                detail: "Captures audio locally only while dictating",
                granted: microphoneGranted,
                onRequest: requestMicrophone,
                onOpenSettings: { QuillSystemSettings.openPrivacyPane("Privacy_Microphone") }
            )

            QuillDivider()

            QuillPermissionRow(
                symbol: "accessibility",
                title: "Accessibility",
                detail: "Inserts text at your active cursor across macOS apps",
                granted: accessibilityGranted,
                onRequest: requestAccessibility,
                onOpenSettings: { QuillSystemSettings.openPrivacyPane("Privacy_Accessibility") }
            )

            QuillDivider()

            QuillSettingRow(
                title: "Save dictation history",
                detail: "Store transcripts locally on this Mac for search, copy, and Dictionary fixes"
            ) {
                Toggle("", isOn: $preferences.saveHistory)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }

            QuillDivider()

            QuillSettingRow(
                title: "Private Mode",
                detail: "Temporarily pause saving new transcripts to History"
            ) {
                Toggle("", isOn: $preferences.privateMode)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }

            QuillDivider()

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Local data")
                        .font(.system(size: 13, weight: .semibold))
                    Text("\(history.records.count) saved transcript\(history.records.count == 1 ? "" : "s") · \(stats.totalWords.formatted()) words counted")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Clear History…") {
                    showingClearHistoryConfirmation = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(history.records.isEmpty)

                Button("Reset Stats…") {
                    showingResetStatsConfirmation = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    // MARK: - System

    private var systemCard: some View {
        QuillCard(title: "System") {
            QuillSettingRow(
                title: "Launch at login",
                detail: "Keep Quill ready in your menu bar when you sign in"
            ) {
                Toggle("", isOn: Binding(
                    get: { preferences.launchAtLogin },
                    set: { preferences.setLaunchAtLogin($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
            }

            if let error = preferences.launchAtLoginError {
                Text(error)
                    .font(.system(size: 11.5))
                    .foregroundStyle(QuillBrand.amber)
            }

            QuillDivider()

            QuillSettingRow(
                title: "Automatic updates",
                detail: "Download signed Sparkle updates and install them when Quill quits"
            ) {
                HStack(spacing: 10) {
                    Button("Check now") {
                        updateChecker.checkManually()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!updateChecker.canCheckForUpdates)

                    Toggle("", isOn: $updateChecker.automaticUpdatesEnabled)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
            }
        }
    }

    // MARK: - Helpers

    private var microphoneSelection: Binding<String> {
        Binding(
            get: { preferences.microphonePreference?.uid ?? "" },
            set: { uid in
                guard !uid.isEmpty else {
                    preferences.microphonePreference = nil
                    return
                }
                if let device = audioDevices.device(withUID: uid) {
                    preferences.microphonePreference = MicrophonePreference(uid: device.uid, name: device.name)
                }
            }
        )
    }

    private var systemDefaultTitle: String {
        if let name = audioDevices.defaultDevice?.name {
            return "System Default (\(name))"
        }
        return "System Default"
    }

    private var microphoneDetail: String {
        guard let preference = preferences.microphonePreference else {
            return "Follows the macOS default input"
        }
        if audioDevices.device(withUID: preference.uid) == nil {
            let fallback = audioDevices.defaultDevice?.name ?? "the system default"
            return "\(preference.name) is unavailable; using \(fallback)"
        }
        return "Active input for your next dictation"
    }

    private func requestMicrophone() {
        Task {
            microphoneGranted = await Permissions.requestMicrophoneAccess()
            if !microphoneGranted {
                QuillSystemSettings.openPrivacyPane("Privacy_Microphone")
            }
        }
    }

    private func requestAccessibility() {
        accessibilityGranted = Permissions.requestAccessibilityAccess()
        if !accessibilityGranted {
            QuillSystemSettings.openPrivacyPane("Privacy_Accessibility")
        }
    }

    private func refreshPermissions() {
        microphoneGranted = Permissions.microphoneStatus == .authorized
        accessibilityGranted = Permissions.hasAccessibilityAccess
    }
}
