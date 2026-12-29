import AppKit
import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var preferences: AppPreferences
    @EnvironmentObject private var stats: LocalStatsStore
    @EnvironmentObject private var history: DictationHistoryStore
    @EnvironmentObject private var modelManager: TinyASRModelManager

    let controller: DictationController
    let onNavigate: (QuillDestination) -> Void

    @State private var isSandboxExpanded = false
    @State private var sandboxText = ""
    @State private var copiedRecordID: UUID?

    var body: some View {
        QuillPage(title: greetingTitle, subtitle: "Speak naturally anywhere on your Mac. Everything runs locally.") {
            heroStatusCard

            QuillErrorBanner()

            insightsSection

            quickSandboxCard

            recentActivitySection
        }
        .onAppear {
            stats.refreshDay()
            syncSandboxHandler()
        }
        .onChange(of: isSandboxExpanded) { _, _ in
            syncSandboxHandler()
        }
        .onDisappear {
            controller.setLocalSandboxHandler(nil)
        }
    }

    // MARK: - Hero Card

    private var heroStatusCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(heroStatusColor)
                            .frame(width: 8, height: 8)
                            .shadow(color: heroStatusColor.opacity(0.7), radius: 5)
                        Text(heroStatusLabel)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .tracking(1.3)
                            .foregroundStyle(.white.opacity(0.62))

                        if preferences.privateMode {
                            Text("· PRIVATE MODE")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .tracking(1.0)
                                .foregroundStyle(QuillBrand.amber)
                        }
                    }

                    Text(heroHeadline)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        QuillKeycap(text: preferences.activeTriggerTitle, style: .dark)
                        Text(preferences.dictationMode.shortLabel)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.58))
                            .lineLimit(1)

                        Text("·")
                            .foregroundStyle(.white.opacity(0.3))

                        Button {
                            onNavigate(.languages)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "globe")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(activeLanguageTitle)
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(QuillBrand.signal)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Color.white.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer(minLength: 10)

                QuillWaveformBars(
                    level: state.phase == .listening ? state.audioLevel : 0,
                    isActive: state.phase == .listening,
                    barWidth: 3.2,
                    spacing: 3.8,
                    maxHeight: 38,
                    color: QuillBrand.signal
                )
                .frame(width: 96, height: 42)

                Button {
                    if modelManager.isReady {
                        controller.toggle()
                    } else {
                        onNavigate(.languages)
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: primaryButtonSymbol)
                            .font(.system(size: 12, weight: .bold))
                        Text(primaryButtonTitle)
                    }
                    .frame(minWidth: 132)
                }
                .buttonStyle(QuillPrimaryButtonStyle(isDisabled: isPrimaryButtonDisabled))
                .disabled(isPrimaryButtonDisabled)
            }

            if state.phase == .listening, !livePreviewText.isEmpty {
                HStack(spacing: 8) {
                    Text("LIVE")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(QuillBrand.ink)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(QuillBrand.signal, in: Capsule())
                    Text(livePreviewText)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(2)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(24)
        .background(QuillBrand.ink, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(QuillBrand.signal.opacity(0.82))
                .frame(height: 2)
                .padding(.horizontal, 22)
        }
    }

    // MARK: - Insights

    private var insightsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            QuillSectionLabel("Insights")

            HStack(spacing: 12) {
                QuillStatCard(
                    value: stats.todayWords.formatted(),
                    label: "Words today",
                    symbol: "text.word.spacing",
                    detail: "\(stats.todayDictations) dictation\(stats.todayDictations == 1 ? "" : "s")"
                )
                QuillStatCard(
                    value: stats.averageWPM > 0 ? "\(stats.averageWPM)" : "—",
                    label: "Average WPM",
                    symbol: "gauge.with.dots.needle.67percent",
                    detail: stats.averageWPM > 0 ? "words per min" : "Speak to measure"
                )
                QuillStatCard(
                    value: stats.streakDays > 0 ? "\(stats.streakDays)d" : "0d",
                    label: "Day streak",
                    symbol: "flame.fill",
                    detail: stats.streakDays > 0 ? "Keep it going" : "Start today"
                )
                QuillStatCard(
                    value: "\(stats.estimatedMinutesSaved)m",
                    label: "Minutes saved",
                    symbol: "clock.fill",
                    detail: "\(stats.totalWords.formatted()) words total"
                )
            }
        }
    }

    // MARK: - Quick Sandbox

    private var quickSandboxCard: some View {
        QuillCard {
            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    isSandboxExpanded.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "text.cursor")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(QuillBrand.ink)
                        .frame(width: 30, height: 30)
                        .background(QuillBrand.signal, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Try dictating here")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text("Test styles, dictionary terms, snippets, and languages without switching windows.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if isSandboxExpanded {
                        QuillBadge(text: "Sandbox active", dotColor: QuillBrand.emerald, tone: .green)
                    }

                    Image(systemName: isSandboxExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isSandboxExpanded {
                QuillDivider()

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $sandboxText)
                        .font(.system(size: 13.5))
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(minHeight: 110, maxHeight: 160)
                        .background(QuillTheme.windowBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(
                                    state.phase == .listening ? QuillBrand.signalDeep.opacity(0.55) : QuillTheme.hairline,
                                    lineWidth: state.phase == .listening ? 1.5 : 1
                                )
                        }

                    if sandboxText.isEmpty {
                        Text("Hold \(preferences.activeTriggerTitle) or click Speak below — your formatted words will appear right here.")
                            .font(.system(size: 13))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 18)
                            .allowsHitTesting(false)
                    }
                }

                HStack(spacing: 10) {
                    QuillBadge(text: "Style: \(preferences.defaultStyle.title)", symbol: preferences.defaultStyle.symbol, tone: .neutral)

                    Spacer()

                    if !sandboxText.isEmpty {
                        Button("Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(sandboxText, forType: .string)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button("Clear") {
                            sandboxText = ""
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Button {
                        controller.toggle()
                    } label: {
                        Label(
                            state.phase == .listening ? "Stop" : "Speak",
                            systemImage: state.phase == .listening ? "stop.fill" : "mic.fill"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(state.phase == .listening ? .red : QuillBrand.signal)
                    .foregroundStyle(state.phase == .listening ? .white : QuillBrand.ink)
                    .controlSize(.small)
                    .disabled(!modelManager.isReady || state.phase == .finalizing || state.phase == .inserting)
                }
            }
        }
    }

    // MARK: - Recent Activity

    private var recentActivitySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                QuillSectionLabel("Recent activity")
                Spacer()
                if !history.records.isEmpty {
                    Button {
                        onNavigate(.history)
                    } label: {
                        HStack(spacing: 4) {
                            Text("View all")
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            if history.records.isEmpty {
                QuillCard {
                    if !state.lastTranscript.isEmpty {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "quote.opening")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(QuillBrand.ink)
                                .frame(width: 30, height: 30)
                                .background(QuillBrand.signal, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Latest dictation")
                                    .font(.system(size: 13, weight: .semibold))
                                Text(state.lastTranscript)
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(3)
                                    .textSelection(.enabled)
                            }
                            Spacer()
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(state.lastTranscript, forType: .string)
                            } label: {
                                Label("Copy", systemImage: "doc.on.doc")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    } else {
                        HStack(spacing: 12) {
                            Image(systemName: preferences.privateMode ? "eye.slash.fill" : "clock.arrow.circlepath")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 34, height: 34)
                                .background(QuillTheme.subtleFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(preferences.privateMode ? "Private Mode is active" : "No recent dictations yet")
                                    .font(.system(size: 13, weight: .semibold))
                                Text(
                                    preferences.privateMode
                                        ? "Transcripts aren't saved while Private Mode is enabled."
                                        : "Hold \(preferences.activeTriggerTitle) in any app to dictate your first message."
                                )
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                }
            } else {
                QuillCard {
                    let recent = Array(history.records.prefix(3))
                    ForEach(Array(recent.enumerated()), id: \.element.id) { index, record in
                        if index > 0 {
                            QuillDivider()
                        }
                        recentRow(record)
                    }
                }
            }
        }
    }

    private func recentRow(_ record: DictationRecord) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(record.formattedText)
                    .font(.system(size: 13))
                    .lineLimit(2)
                    .textSelection(.enabled)

                HStack(spacing: 8) {
                    if !record.targetAppName.isEmpty {
                        QuillBadge(text: record.targetAppName, tone: .neutral)
                    }
                    if !record.languageCode.isEmpty {
                        QuillBadge(text: record.languageCode.uppercased(), tone: .neutral)
                    }
                    Text("\(record.wordCount) words")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(record.timestamp, style: .relative)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            Button {
                copyRecord(record)
            } label: {
                Label(
                    copiedRecordID == record.id ? "Copied" : "Copy",
                    systemImage: copiedRecordID == record.id ? "checkmark" : "doc.on.doc"
                )
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    // MARK: - Helpers

    private func syncSandboxHandler() {
        if isSandboxExpanded {
            controller.setLocalSandboxHandler { text in
                if sandboxText.isEmpty {
                    sandboxText = text
                } else {
                    let separator = sandboxText.hasSuffix(" ") || sandboxText.hasSuffix("\n") ? "" : " "
                    sandboxText += separator + text
                }
            }
        } else {
            controller.setLocalSandboxHandler(nil)
        }
    }

    private func copyRecord(_ record: DictationRecord) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(record.formattedText, forType: .string)
        copiedRecordID = record.id
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if copiedRecordID == record.id {
                copiedRecordID = nil
            }
        }
    }

    private var greetingTitle: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }

    private var heroStatusColor: Color {
        guard modelManager.isReady else { return QuillBrand.amber }
        switch state.phase {
        case .error: return QuillBrand.amber
        case .listening, .inserted: return QuillBrand.signal
        case .finalizing, .inserting: return .white
        case .idle: return QuillBrand.emerald
        }
    }

    private var heroStatusLabel: String {
        guard modelManager.isReady else { return "SETUP NEEDED" }
        return switch state.phase {
        case .error: "NEEDS ATTENTION"
        default: state.phase.title.uppercased()
        }
    }

    private var heroHeadline: String {
        guard modelManager.isReady else {
            return "Download TinyASR to start dictating"
        }
        return switch state.phase {
        case .idle: "Speak. Quill will write."
        case .listening: state.isHandsFreeLocked ? "Listening hands-free…" : "Listening to you…"
        case .finalizing: "Refining your words…"
        case .inserting: "Inserting at your cursor…"
        case .inserted: "Inserted cleanly."
        case .error: "Quill needs your attention"
        }
    }

    private var primaryButtonTitle: String {
        guard modelManager.isReady else { return "Download TinyASR" }
        return state.phase == .listening ? "Stop" : "Start dictating"
    }

    private var primaryButtonSymbol: String {
        guard modelManager.isReady else { return "arrow.down.circle.fill" }
        return state.phase == .listening ? "stop.fill" : "mic.fill"
    }

    private var isPrimaryButtonDisabled: Bool {
        modelManager.isReady && (state.phase == .finalizing || state.phase == .inserting)
    }

    private var activeLanguageTitle: String {
        if preferences.languageCode.isEmpty {
            return "Auto-detect"
        }
        return TinyASRCatalog.language(code: preferences.languageCode)?.title ?? preferences.languageCode.uppercased()
    }

    private var livePreviewText: String {
        let committed = state.committedTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        let interim = state.interimTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        if committed.isEmpty { return interim }
        if interim.isEmpty { return committed }
        return "\(committed) \(interim)"
    }
}
