import AppKit
import Combine
import SwiftUI

struct DictationPillView: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var preferences: AppPreferences
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onToggleDictation: @MainActor () -> Void
    let onCancelDictation: @MainActor () -> Void
    let onOpenApp: @MainActor () -> Void
    let onHoverIdleChanged: @MainActor (Bool) -> Void
    let onDragChanged: @MainActor (CGSize) -> Void
    let onDragEnded: @MainActor () -> Void

    @State private var isHoveringIdle = false
    @State private var isDragging = false

    init(
        onToggleDictation: @escaping @MainActor () -> Void = {},
        onCancelDictation: @escaping @MainActor () -> Void = {},
        onOpenApp: @escaping @MainActor () -> Void = {},
        onHoverIdleChanged: @escaping @MainActor (Bool) -> Void = { _ in },
        onDragChanged: @escaping @MainActor (CGSize) -> Void = { _ in },
        onDragEnded: @escaping @MainActor () -> Void = {}
    ) {
        self.onToggleDictation = onToggleDictation
        self.onCancelDictation = onCancelDictation
        self.onOpenApp = onOpenApp
        self.onHoverIdleChanged = onHoverIdleChanged
        self.onDragChanged = onDragChanged
        self.onDragEnded = onDragEnded
    }

    var body: some View {
        Group {
            if state.phase == .idle {
                idleCapsule
            } else {
                activeCapsule
            }
        }
        .animation(.snappy(duration: reduceMotion ? 0.01 : 0.22), value: state.phase)
        .animation(.snappy(duration: reduceMotion ? 0.01 : 0.18), value: isHoveringIdle)
        .animation(.linear(duration: reduceMotion ? 0 : 0.08), value: state.audioLevel)
        .highPriorityGesture(dragGesture)
        .contextMenu {
            Button(state.phase == .listening ? "Stop Dictation" : "Start Dictation") {
                onToggleDictation()
            }
            Button("Open Quill") {
                onOpenApp()
            }
            Divider()
            Menu("Flow Bar Position") {
                ForEach(PillPosition.allCases) { position in
                    Button {
                        preferences.pillPosition = position
                    } label: {
                        if preferences.pillPosition == position {
                            Label(position.title, systemImage: "checkmark")
                        } else {
                            Text(position.title)
                        }
                    }
                }
            }
            Menu("Flow Bar Visibility") {
                ForEach(PillVisibility.allCases) { visibility in
                    Button {
                        preferences.pillVisibility = visibility
                    } label: {
                        if preferences.pillVisibility == visibility {
                            Label(visibility.title, systemImage: "checkmark")
                        } else {
                            Text(visibility.title)
                        }
                    }
                }
            }
        }
    }

    private var idleCapsule: some View {
        Button {
            onToggleDictation()
        } label: {
            HStack(spacing: isHoveringIdle ? 8 : 6) {
                Circle()
                    .fill(QuillBrand.signal)
                    .frame(width: 6, height: 6)
                    .shadow(color: QuillBrand.signal.opacity(0.65), radius: 4)

                if isHoveringIdle {
                    Text("Hold \(preferences.activeTriggerTitle) · Click to speak")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                } else {
                    QuillNibMark(color: .white.opacity(0.84))
                        .frame(width: 11, height: 11)
                    Text("Quill")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.76))
                }
            }
            .padding(.horizontal, isHoveringIdle ? 13 : 11)
            .frame(height: isHoveringIdle ? 30 : 22)
            .background(QuillBrand.ink.opacity(0.94), in: Capsule())
            .overlay {
                Capsule()
                    .stroke(
                        isHoveringIdle ? QuillBrand.signal.opacity(0.42) : Color.white.opacity(0.16),
                        lineWidth: 1
                    )
            }
            .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHoveringIdle = hovering
            onHoverIdleChanged(hovering)
        }
        .accessibilityLabel("Quill ready. Click to start dictating.")
    }

    private var activeCapsule: some View {
        HStack(spacing: 10) {
            phaseIcon

            if state.phase == .listening {
                LiveWaveformView(level: state.audioLevel)
                    .frame(width: 68, height: 24)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))

                languagePill

                if state.isHandsFreeLocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(QuillBrand.signal)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3.5)
                        .background(QuillBrand.signal.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .help("Hands-free mode active")
                }
            }

            statusTextView

            if state.phase == .listening {
                HStack(spacing: 6) {
                    Button {
                        onToggleDictation()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(QuillBrand.ink)
                            .frame(width: 22, height: 22)
                            .background(QuillBrand.signal, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Finish dictation")
                    .accessibilityLabel("Stop dictation")

                    cancelKeyButton
                }
            } else if state.phase == .finalizing {
                cancelKeyButton
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .foregroundStyle(.white)
        .background(QuillBrand.ink.opacity(0.96), in: Capsule())
        .overlay {
            Capsule()
                .stroke(borderColor, lineWidth: 1)
        }
        .shadow(color: listeningGlow, radius: 20, y: 6)
        .shadow(color: .black.opacity(0.32), radius: 16, y: 8)
        .contentShape(Capsule())
        .onTapGesture {
            if case .error = state.phase {
                onOpenApp()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Quill \(accessibleStatusText)")
    }

    @ViewBuilder
    private var phaseIcon: some View {
        switch state.phase {
        case .listening:
            ListeningOrb(level: state.audioLevel)
                .frame(width: 22, height: 22)
        case .finalizing, .inserting:
            QuillNibMark(color: QuillBrand.signal)
                .frame(width: 16, height: 16)
                .rotationEffect(.degrees(state.phase == .finalizing && !reduceMotion ? 8 : 0))
                .symbolEffect(.pulse, options: reduceMotion ? .nonRepeating : .repeating)
        case .inserted:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(QuillBrand.signal)
                .transition(.scale(scale: 0.7).combined(with: .opacity))
        case .error:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(QuillBrand.amber)
        case .idle:
            QuillNibMark(color: .white)
                .frame(width: 16, height: 16)
        }
    }

    private var languagePill: some View {
        Text(activeLanguageBadge)
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .foregroundStyle(QuillBrand.signal)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }

    @ViewBuilder
    private var statusTextView: some View {
        switch state.phase {
        case .listening:
            let streamText = combinedLiveTranscript
            if streamText.isEmpty {
                Text("Listening…")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.76))
                    .lineLimit(1)
            } else {
                Text(tailPreview(streamText))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(1)
                    .truncationMode(.head)
                    .frame(maxWidth: 230, alignment: .leading)
            }
        case .finalizing:
            Text("Refining…")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
        case .inserting:
            Text("Inserting…")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
        case .inserted:
            Text("Inserted")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(QuillBrand.signal)
                .lineLimit(1)
        case .error(let message):
            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.94))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 320, alignment: .leading)
        case .idle:
            EmptyView()
        }
    }

    private var cancelKeyButton: some View {
        Button {
            onCancelDictation()
        } label: {
            Text("esc")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.66))
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Cancel dictation (Esc)")
        .accessibilityLabel("Cancel dictation")
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                isDragging = true
                onDragChanged(value.translation)
            }
            .onEnded { _ in
                if isDragging {
                    isDragging = false
                    onDragEnded()
                }
            }
    }

    private var combinedLiveTranscript: String {
        let committed = state.committedTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        let interim = state.interimTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        if committed.isEmpty { return interim }
        if interim.isEmpty { return committed }
        if interim.lowercased().hasPrefix(committed.lowercased()) {
            return interim
        }
        return "\(committed) \(interim)"
    }

    private func tailPreview(_ text: String) -> String {
        let flattened = text.replacingOccurrences(of: "\n", with: " ")
        guard flattened.count > 72 else { return flattened }
        return "…" + flattened.suffix(70)
    }

    private var activeLanguageBadge: String {
        let detected = state.lastDetectedLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !detected.isEmpty {
            return shortLanguageTag(detected)
        }
        let configured = preferences.languageCode.trimmingCharacters(in: .whitespacesAndNewlines)
        if configured.isEmpty {
            return "AUTO"
        }
        return shortLanguageTag(configured)
    }

    private func shortLanguageTag(_ code: String) -> String {
        let base = code.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? code
        return base.uppercased()
    }

    private var accessibleStatusText: String {
        switch state.phase {
        case .idle: "Ready"
        case .listening: combinedLiveTranscript.isEmpty ? "Listening" : combinedLiveTranscript
        case .finalizing: "Refining"
        case .inserting: "Inserting"
        case .inserted: "Inserted"
        case .error(let message): message
        }
    }

    private var borderColor: Color {
        switch state.phase {
        case .listening:
            QuillBrand.signal.opacity(0.24 + state.audioLevel * 0.34)
        case .inserted:
            QuillBrand.signal.opacity(0.45)
        case .error:
            QuillBrand.amber.opacity(0.5)
        default:
            Color.white.opacity(0.16)
        }
    }

    private var listeningGlow: Color {
        switch state.phase {
        case .listening:
            QuillBrand.signal.opacity(0.06 + state.audioLevel * 0.14)
        case .inserted:
            QuillBrand.signal.opacity(0.12)
        default:
            .clear
        }
    }
}

private struct ListeningOrb: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let level: Double

    var body: some View {
        ZStack {
            Circle()
                .fill(QuillBrand.signal.opacity(0.12))
                .frame(width: 22, height: 22)
                .scaleEffect(reduceMotion ? 1 : 0.78 + level * 0.42)
            Circle()
                .fill(QuillBrand.signal.opacity(0.26))
                .frame(width: 13, height: 13)
                .scaleEffect(0.86 + level * 0.26)
            Circle()
                .fill(QuillBrand.signal)
                .frame(width: 6.5, height: 6.5)
                .shadow(color: QuillBrand.signal.opacity(0.7), radius: 5)
        }
        .animation(.spring(response: 0.14, dampingFraction: 0.68), value: level)
    }
}

private struct LiveWaveformView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let level: Double
    private let profiles: [CGFloat] = [
        0.34, 0.56, 0.78, 0.96, 0.68, 1.0, 0.74, 0.92, 0.62, 0.48, 0.36,
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(profiles.indices, id: \.self) { index in
                    let motion = reduceMotion
                        ? 1.0
                        : 0.66 + 0.34 * abs(sin(time * (5.2 + Double(index % 3) * 0.8) + Double(index) * 0.65))
                    let amplitude = 0.16 + CGFloat(max(0, min(1, level))) * 0.84
                    let height = 3.5 + 18.5 * profiles[index] * amplitude * motion
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [QuillBrand.signal, QuillBrand.signal.opacity(0.58)],
                                startPoint: .bottom,
                                endPoint: .top
                            )
                        )
                        .frame(width: 3, height: height)
                }
            }
        }
    }
}

private final class FlowBarPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class DictationPillPanelController {
    private let panel: NSPanel
    private let state: AppState
    private let preferences: AppPreferences
    private var cancellables = Set<AnyCancellable>()
    private var isHoveringIdle = false
    private var dragStartOrigin: NSPoint?

    init(
        state: AppState,
        preferences: AppPreferences,
        onToggleDictation: @escaping @MainActor () -> Void = {},
        onCancelDictation: @escaping @MainActor () -> Void = {},
        onOpenApp: @escaping @MainActor () -> Void = {}
    ) {
        self.state = state
        self.preferences = preferences

        let panel = FlowBarPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 60),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.ignoresMouseEvents = true
        self.panel = panel

        let rootView = DictationPillView(
            onToggleDictation: onToggleDictation,
            onCancelDictation: onCancelDictation,
            onOpenApp: onOpenApp,
            onHoverIdleChanged: { [weak self] hovering in
                self?.isHoveringIdle = hovering
                self?.refreshLayout()
            },
            onDragChanged: { [weak self] translation in
                self?.handleDrag(translation: translation)
            },
            onDragEnded: { [weak self] in
                self?.finishDragAndSnap()
            }
        )
        .environmentObject(state)
        .environmentObject(preferences)

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = []
        hostingView.frame = NSRect(x: 0, y: 0, width: 320, height: 60)
        hostingView.autoresizingMask = [.width, .height]
        panel.contentView = hostingView

        let stateStream = Publishers.CombineLatest3(
            state.$phase,
            state.$interimTranscript,
            state.$committedTranscript
        )
        let prefStream = Publishers.CombineLatest3(
            preferences.$pillVisibility,
            preferences.$pillPosition,
            state.$isHandsFreeLocked
        )

        Publishers.CombineLatest(stateStream, prefStream)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in
                self?.refreshLayout()
            }
            .store(in: &cancellables)

        refreshLayout()
    }

    private func refreshLayout() {
        let phase = state.phase
        let visibility = preferences.pillVisibility

        let shouldShow: Bool
        switch visibility {
        case .hidden:
            shouldShow = false
        case .alwaysVisible:
            shouldShow = true
        case .whileDictating:
            switch phase {
            case .idle:
                shouldShow = false
            case .listening, .finalizing, .inserting, .inserted, .error:
                shouldShow = true
            }
        }

        guard shouldShow else {
            hidePanel()
            return
        }

        panel.ignoresMouseEvents = false

        let size = targetSize(for: phase)
        if dragStartOrigin == nil {
            positionOnActiveScreen(size: size, animated: panel.isVisible)
        }

        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
            }
        } else if panel.alphaValue < 1 {
            panel.alphaValue = 1
        }
    }

    private func hidePanel() {
        isHoveringIdle = false
        dragStartOrigin = nil
        panel.ignoresMouseEvents = true
        panel.orderOut(nil)
        panel.alphaValue = 1
    }

    private func targetSize(for phase: DictationPhase) -> NSSize {
        switch phase {
        case .idle:
            return isHoveringIdle ? NSSize(width: 248, height: 42) : NSSize(width: 96, height: 34)
        case .listening:
            let hasStream = !state.interimTranscript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !state.committedTranscript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return NSSize(width: hasStream ? 470 : 308, height: 60)
        case .finalizing:
            return NSSize(width: 210, height: 60)
        case .inserting:
            return NSSize(width: 175, height: 60)
        case .inserted:
            return NSSize(width: 155, height: 60)
        case .error:
            return NSSize(width: 400, height: 60)
        }
    }

    private func activeScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        for screen in NSScreen.screens {
            if screen.frame.contains(mouse) {
                return screen
            }
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func positionOnActiveScreen(size: NSSize, animated: Bool) {
        guard let visibleFrame = activeScreen()?.visibleFrame else { return }
        let marginX: CGFloat = 24
        let marginY: CGFloat = 20

        let originX: CGFloat
        let originY: CGFloat
        switch preferences.pillPosition {
        case .bottomCenter:
            originX = visibleFrame.midX - size.width / 2
            originY = visibleFrame.minY + marginY
        case .topCenter:
            originX = visibleFrame.midX - size.width / 2
            originY = visibleFrame.maxY - size.height - marginY
        case .bottomLeft:
            originX = visibleFrame.minX + marginX
            originY = visibleFrame.minY + marginY
        case .bottomRight:
            originX = visibleFrame.maxX - size.width - marginX
            originY = visibleFrame.minY + marginY
        }

        let targetFrame = NSRect(x: originX, y: originY, width: size.width, height: size.height)
        panel.setFrame(targetFrame, display: true, animate: animated)
    }

    private func handleDrag(translation: CGSize) {
        if dragStartOrigin == nil {
            dragStartOrigin = panel.frame.origin
        }
        guard let start = dragStartOrigin else { return }
        let nextOrigin = NSPoint(
            x: start.x + translation.width,
            y: start.y - translation.height
        )
        panel.setFrameOrigin(nextOrigin)
    }

    private func finishDragAndSnap() {
        defer { dragStartOrigin = nil }
        guard let visibleFrame = activeScreen()?.visibleFrame else {
            refreshLayout()
            return
        }
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        let normalizedX = (center.x - visibleFrame.minX) / max(1, visibleFrame.width)
        let normalizedY = (center.y - visibleFrame.minY) / max(1, visibleFrame.height)

        let nextPosition: PillPosition
        if normalizedY > 0.66 {
            nextPosition = .topCenter
        } else if normalizedX < 0.30 {
            nextPosition = .bottomLeft
        } else if normalizedX > 0.70 {
            nextPosition = .bottomRight
        } else {
            nextPosition = .bottomCenter
        }

        preferences.pillPosition = nextPosition
        positionOnActiveScreen(size: targetSize(for: state.phase), animated: true)
    }
}
