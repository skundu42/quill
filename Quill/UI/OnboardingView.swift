import AppKit
import AVFoundation
import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var preferences: AppPreferences
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var modelManager: TinyASRModelManager

    let controller: DictationController?
    let onComplete: () -> Void

    @State private var step = 0
    @State private var microphoneGranted = Permissions.microphoneStatus == .authorized
    @State private var accessibilityGranted = Permissions.hasAccessibilityAccess
    @State private var selectedExtraPackIDs: Set<String> = []
    @State private var sandboxText = ""
    @State private var didReceiveLiveText = false
    @State private var isInstallingStarterPacks = false

    private let stepTitles = ["Welcome", "Permissions", "Voice Model", "Try It Live"]

    init(controller: DictationController? = nil, onComplete: @escaping () -> Void) {
        self.controller = controller
        self.onComplete = onComplete
    }

    var body: some View {
        VStack(spacing: 0) {
            stepHeader
                .padding(.horizontal, 36)
                .padding(.top, 24)
                .padding(.bottom, 16)

            QuillDivider()

            Group {
                switch step {
                case 0: welcomeStep
                case 1: permissionsStep
                case 2: modelStep
                default: tryItLiveStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 38)
            .padding(.vertical, 26)
        }
        .background(QuillTheme.windowBackground)
        .task(id: step) {
            guard step == 1 else { return }
            while !Task.isCancelled {
                refreshPermissionStatuses()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissionStatuses()
        }
        .onDisappear {
            controller?.setLocalSandboxHandler(nil)
        }
    }

    private var stepHeader: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                QuillNibMark(color: QuillBrand.ink)
                    .padding(4)
                    .frame(width: 24, height: 24)
                    .background(QuillBrand.signal, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                Text("Quill")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
            }

            Spacer()

            HStack(spacing: 8) {
                ForEach(stepTitles.indices, id: \.self) { index in
                    HStack(spacing: 5) {
                        Capsule()
                            .fill(index <= step ? QuillBrand.signal : Color.primary.opacity(0.12))
                            .frame(width: index == step ? 26 : 8, height: 7)
                        if index == step {
                            Text("\(index + 1)/\(stepTitles.count) · \(stepTitles[index])")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .animation(.snappy(duration: 0.22), value: step)
        }
    }

    // MARK: - Step 1: Welcome

    private var welcomeStep: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 4)

            QuillLogoView(size: 82)

            VStack(spacing: 9) {
                Text("Speak naturally. Type anywhere.")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .tracking(-0.4)
                    .multilineTextAlignment(.center)

                Text("Powered 100% locally by Telegram TinyASR — 75 languages, zero API keys, complete privacy.")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                QuillBadge(text: "100% On-Device", symbol: "lock.shield.fill", tone: .neutral)
                QuillBadge(text: "75 Languages", symbol: "globe", tone: .neutral)
                QuillBadge(text: "Zero API Keys", symbol: "checkmark.seal.fill", tone: .neutral)
            }

            Spacer(minLength: 8)

            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    step = 1
                }
            } label: {
                HStack(spacing: 8) {
                    Text("Get Started")
                    Image(systemName: "arrow.right")
                        .font(.system(size: 12, weight: .bold))
                }
                .frame(minWidth: 168)
            }
            .buttonStyle(QuillPrimaryButtonStyle())
            .contentShape(Rectangle())
            .keyboardShortcut(.defaultAction)

            Spacer(minLength: 4)
        }
    }

    // MARK: - Step 2: Permissions

    private var permissionsStep: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text("Two permissions. Total control.")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text("Quill listens only while you trigger dictation, then inserts crisp text directly at your cursor.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
            }

            QuillCard {
                QuillPermissionRow(
                    symbol: "mic.fill",
                    title: "Microphone",
                    detail: "Capture your voice on-device while dictating",
                    granted: microphoneGranted,
                    onRequest: requestMicrophone,
                    onOpenSettings: { QuillSystemSettings.openPrivacyPane("Privacy_Microphone") }
                )

                QuillDivider()

                QuillPermissionRow(
                    symbol: "accessibility",
                    title: "Accessibility",
                    detail: "Type formatted text into any app at your active cursor",
                    granted: accessibilityGranted,
                    onRequest: requestAccessibility,
                    onOpenSettings: { QuillSystemSettings.openPrivacyPane("Privacy_Accessibility") }
                )
            }
            .frame(maxWidth: 540)

            QuillFnKeyTipBanner()
                .frame(maxWidth: 540)

            Spacer(minLength: 4)

            HStack {
                Button("Back") {
                    withAnimation(.snappy(duration: 0.2)) { step = 0 }
                }
                .buttonStyle(.bordered)
                .contentShape(Rectangle())

                Spacer()

                Button("Continue") {
                    withAnimation(.snappy(duration: 0.2)) { step = 2 }
                }
                .buttonStyle(QuillPrimaryButtonStyle())
                .contentShape(Rectangle())
                .keyboardShortcut(.defaultAction)
            }
            .frame(maxWidth: 540)
        }
    }

    // MARK: - Step 3: Voice Model (TinyASR)

    private var modelStep: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Text("Download TinyASR voice engine")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text("A one-time ~40 MB offline download (Silero VAD, TinyLID 78-language detection, TinyPar paragraphing, and English).")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    QuillCard {
                        HStack(spacing: 12) {
                            Image(systemName: modelManager.isReady ? "checkmark.circle.fill" : "cpu")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(modelManager.isReady ? QuillBrand.emerald : QuillBrand.ink)
                                .frame(width: 36, height: 36)
                                .background(
                                    modelManager.isReady ? QuillBrand.emerald.opacity(0.14) : QuillBrand.signal,
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(modelManager.isReady ? "TinyASR is ready on this Mac" : "Core Engine + English Pack")
                                    .font(.system(size: 13.5, weight: .semibold))
                                Text(
                                    modelManager.isReady
                                        ? "\(modelManager.installedPackIDs.count) language pack(s) installed · 100% offline"
                                        : "Silero VAD + TinyLID + TinyPar + English/Russian/Ukrainian (~40 MB)"
                                )
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if modelManager.isReady && !modelManager.isDownloading {
                                QuillBadge(text: "Ready", symbol: "checkmark", tone: .green)
                            } else if !modelManager.isDownloading {
                                Button("Download TinyASR") {
                                    startStarterDownload()
                                }
                                .buttonStyle(QuillPrimaryButtonStyle())
                                .contentShape(Rectangle())
                            }
                        }

                        if modelManager.isDownloading || isInstallingStarterPacks {
                            VStack(alignment: .leading, spacing: 6) {
                                ProgressView(value: max(0.02, modelManager.overallProgress))
                                    .tint(QuillBrand.signalDeep)
                                HStack {
                                    Text(modelManager.statusMessage ?? "Downloading TinyASR assets…")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text("\(Int((modelManager.overallProgress * 100).rounded()))%")
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                    Button("Cancel") {
                                        modelManager.cancelDownloads()
                                        isInstallingStarterPacks = false
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                            }
                            .padding(.top, 4)
                        }

                        if let error = modelManager.lastError, !error.isEmpty {
                            Text(error)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.red)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        QuillSectionLabel("Optional starter language packs")
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(optionalStarterPacks) { pack in
                                starterPackToggle(pack)
                            }
                        }
                    }
                }
                .padding(2)
            }
            .frame(maxWidth: 540, maxHeight: .infinity)

            HStack {
                Button("Back") {
                    withAnimation(.snappy(duration: 0.2)) { step = 1 }
                }
                .buttonStyle(.bordered)
                .contentShape(Rectangle())

                Spacer()

                if !modelManager.isReady && !modelManager.isDownloading {
                    Button("Skip for now") {
                        withAnimation(.snappy(duration: 0.2)) { step = 3 }
                    }
                    .buttonStyle(.bordered)
                    .contentShape(Rectangle())
                }

                Button("Continue") {
                    withAnimation(.snappy(duration: 0.2)) { step = 3 }
                }
                .buttonStyle(QuillPrimaryButtonStyle(isDisabled: !modelManager.isReady))
                .disabled(!modelManager.isReady)
                .contentShape(Rectangle())
                .keyboardShortcut(.defaultAction)
            }
            .frame(maxWidth: 540)
        }
    }

    private func starterPackToggle(_ pack: TinyASRLanguagePack) -> some View {
        let installed = modelManager.isPackInstalled(pack.id)
        let selected = installed || selectedExtraPackIDs.contains(pack.id)

        return Button {
            guard !installed else { return }
            if selectedExtraPackIDs.contains(pack.id) {
                selectedExtraPackIDs.remove(pack.id)
            } else {
                selectedExtraPackIDs.insert(pack.id)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: installed ? "checkmark.circle.fill" : (selected ? "checkmark.square.fill" : "square"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(installed ? QuillBrand.emerald : (selected ? QuillBrand.signalDeep : .secondary))

                VStack(alignment: .leading, spacing: 2) {
                    Text(pack.displayName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(installed ? "Installed" : "~\(Int(pack.sizeMB.rounded())) MB · \(pack.languageCodes.prefix(4).joined(separator: ", "))")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)
            }
            .padding(10)
            .background(
                selected ? QuillBrand.signal.opacity(0.14) : QuillTheme.surface,
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(selected ? QuillBrand.signalDeep.opacity(0.35) : QuillTheme.hairline, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(modelManager.isDownloading || isInstallingStarterPacks)
    }

    // MARK: - Step 4: Try It Live

    private var tryItLiveStep: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Text("Try it live right here")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                HStack(spacing: 6) {
                    Text("Hold")
                    QuillKeycap(text: preferences.activeTriggerTitle)
                    Text("or click the mic button below and speak a sentence.")
                }
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            }

            QuillCard {
                HStack(spacing: 12) {
                    Circle()
                        .fill(state.phase == .listening ? QuillBrand.signal : (didReceiveLiveText ? QuillBrand.emerald : .secondary.opacity(0.4)))
                        .frame(width: 8, height: 8)

                    Text(liveSandboxStatus)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(state.phase == .listening ? .primary : .secondary)
                        .lineLimit(1)

                    Spacer()

                    if state.phase == .listening {
                        QuillWaveformBars(
                            level: state.audioLevel,
                            isActive: true,
                            barWidth: 2.5,
                            spacing: 2.5,
                            maxHeight: 18,
                            color: QuillBrand.signalDeep
                        )
                        .frame(width: 66, height: 20)
                    }

                    Button {
                        controller?.toggle()
                    } label: {
                        Label(
                            state.phase == .listening ? "Stop" : "Start speaking",
                            systemImage: state.phase == .listening ? "stop.fill" : "mic.fill"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(state.phase == .listening ? .red : QuillBrand.signal)
                    .foregroundStyle(state.phase == .listening ? .white : QuillBrand.ink)
                    .controlSize(.small)
                    .disabled(controller == nil || !modelManager.isReady || state.phase == .finalizing || state.phase == .inserting)
                }

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $sandboxText)
                        .font(.system(size: 14))
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(minHeight: 130, maxHeight: 170)
                        .background(QuillTheme.windowBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(
                                    state.phase == .listening ? QuillBrand.signalDeep.opacity(0.6) : QuillTheme.hairline,
                                    lineWidth: state.phase == .listening ? 1.5 : 1
                                )
                        }

                    if sandboxText.isEmpty {
                        Text("Try saying: \"So um, let's meet Friday, no wait, Thursday at 3 pm.\"")
                            .font(.system(size: 13.5))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 18)
                            .allowsHitTesting(false)
                    }
                }

                if state.phase == .listening, !state.interimTranscript.isEmpty {
                    HStack(spacing: 6) {
                        QuillBadge(text: "Live", tone: .signal)
                        Text(state.interimTranscript)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: 540)
            .onAppear {
                controller?.setLocalSandboxHandler { text in
                    if sandboxText.isEmpty {
                        sandboxText = text
                    } else {
                        let separator = sandboxText.hasSuffix(" ") || sandboxText.hasSuffix("\n") ? "" : " "
                        sandboxText += separator + text
                    }
                    didReceiveLiveText = true
                }
            }
            .onDisappear {
                controller?.setLocalSandboxHandler(nil)
            }

            Spacer(minLength: 4)

            HStack {
                Button("Back") {
                    controller?.setLocalSandboxHandler(nil)
                    withAnimation(.snappy(duration: 0.2)) { step = 2 }
                }
                .buttonStyle(.bordered)
                .contentShape(Rectangle())

                Spacer()

                if !sandboxText.isEmpty {
                    Button("Clear") {
                        sandboxText = ""
                    }
                    .buttonStyle(.bordered)
                    .contentShape(Rectangle())
                }

                Button("Start Using Quill") {
                    controller?.setLocalSandboxHandler(nil)
                    onComplete()
                }
                .buttonStyle(QuillPrimaryButtonStyle())
                .contentShape(Rectangle())
                .keyboardShortcut(.defaultAction)
            }
            .frame(maxWidth: 540)
        }
    }

    // MARK: - Helpers

    private var optionalStarterPacks: [TinyASRLanguagePack] {
        let codes = ["hi", "ta", "es", "fr"]
        var result: [TinyASRLanguagePack] = []
        for code in codes {
            if let pack = TinyASRCatalog.pack(forLanguageCode: code),
               pack.id != TinyASRCatalog.defaultPackID,
               !result.contains(pack) {
                result.append(pack)
            }
        }
        return result
    }

    private var liveSandboxStatus: String {
        if !modelManager.isReady {
            return "Download TinyASR in the previous step to test live dictation"
        }
        switch state.phase {
        case .idle:
            return didReceiveLiveText ? "Great! Quill inserted your words cleanly." : "Ready to listen"
        case .listening:
            return "Listening locally via TinyASR…"
        case .finalizing:
            return "Refining transcript…"
        case .inserting, .inserted:
            return "Inserted!"
        case .error(let message):
            return message
        }
    }

    private func startStarterDownload() {
        isInstallingStarterPacks = true
        let extraIDs = Array(selectedExtraPackIDs)
        Task {
            await modelManager.downloadDefaultSetup()
            if modelManager.isReady {
                for packID in extraIDs where !modelManager.isPackInstalled(packID) {
                    await modelManager.downloadPack(packID)
                }
            }
            isInstallingStarterPacks = false
        }
    }

    private func requestMicrophone() {
        Task {
            microphoneGranted = await Permissions.requestMicrophoneAccess()
        }
    }

    private func requestAccessibility() {
        accessibilityGranted = Permissions.requestAccessibilityAccess()
    }

    private func refreshPermissionStatuses() {
        microphoneGranted = Permissions.microphoneStatus == .authorized
        accessibilityGranted = Permissions.hasAccessibilityAccess
    }
}
