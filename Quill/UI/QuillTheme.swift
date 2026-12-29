import AppKit
import SwiftUI

enum QuillTheme {
    static let pageMaxWidth: CGFloat = 760
    static let cardRadius: CGFloat = 14
    static let pillRadius: CGFloat = 999
    static let hairline = Color.primary.opacity(0.08)
    static let surface = Color(nsColor: .controlBackgroundColor)
    static let windowBackground = Color(nsColor: .windowBackgroundColor)
    static let subtleFill = Color.primary.opacity(0.045)
}

enum QuillSystemSettings {
    static func openPrivacyPane(_ anchor: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    static func openKeyboardSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.Keyboard-Settings.extension",
            "x-apple.systempreferences:com.apple.preference.keyboard",
        ]
        for candidate in candidates {
            if let url = URL(string: candidate), NSWorkspace.shared.open(url) {
                return
            }
        }
    }
}

struct QuillPage<HeaderAccessory: View, Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let headerAccessory: HeaderAccessory
    @ViewBuilder let content: Content

    init(
        title: String,
        subtitle: String,
        @ViewBuilder headerAccessory: () -> HeaderAccessory,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.headerAccessory = headerAccessory()
        self.content = content()
    }

    init(
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) where HeaderAccessory == EmptyView {
        self.title = title
        self.subtitle = subtitle
        self.headerAccessory = EmptyView()
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(title)
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .tracking(-0.3)
                        Text(subtitle)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 12)
                    headerAccessory
                }

                content
            }
            .frame(maxWidth: QuillTheme.pageMaxWidth, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(QuillTheme.windowBackground)
    }
}

struct QuillCard<HeaderAccessory: View, Content: View>: View {
    let title: String?
    let subtitle: String?
    @ViewBuilder let headerAccessory: HeaderAccessory
    @ViewBuilder let content: Content

    init(
        title: String? = nil,
        subtitle: String? = nil,
        @ViewBuilder headerAccessory: () -> HeaderAccessory,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.headerAccessory = headerAccessory()
        self.content = content()
    }

    init(
        title: String? = nil,
        subtitle: String? = nil,
        @ViewBuilder content: () -> Content
    ) where HeaderAccessory == EmptyView {
        self.title = title
        self.subtitle = subtitle
        self.headerAccessory = EmptyView()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if title != nil || subtitle != nil {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let title {
                            Text(title)
                                .font(.system(size: 14, weight: .semibold))
                        }
                        if let subtitle {
                            Text(subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 8)
                    headerAccessory
                }
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            QuillTheme.surface,
            in: RoundedRectangle(cornerRadius: QuillTheme.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: QuillTheme.cardRadius, style: .continuous)
                .stroke(QuillTheme.hairline, lineWidth: 1)
        }
    }
}

struct QuillSectionLabel: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .tracking(1.2)
            .foregroundStyle(.secondary)
    }
}

struct QuillSettingRow<Control: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let control: Control

    init(title: String, detail: String, @ViewBuilder control: () -> Control) {
        self.title = title
        self.detail = detail
        self.control = control()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            control
        }
    }
}

struct QuillDivider: View {
    var body: some View {
        Rectangle()
            .fill(QuillTheme.hairline)
            .frame(height: 1)
    }
}

struct QuillKeycap: View {
    enum Style {
        case dark
        case light
    }

    let text: String
    var style: Style = .light

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundStyle(style == .dark ? .white.opacity(0.92) : .primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                style == .dark ? Color.white.opacity(0.11) : QuillTheme.subtleFill,
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(
                        style == .dark ? Color.white.opacity(0.16) : Color.primary.opacity(0.12),
                        lineWidth: 1
                    )
            }
    }
}

struct QuillBadge: View {
    enum Tone {
        case neutral
        case signal
        case ink
        case green
        case amber
    }

    let text: String
    var symbol: String? = nil
    var dotColor: Color? = nil
    var tone: Tone = .neutral

    var body: some View {
        HStack(spacing: 5) {
            if let dotColor {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6, height: 6)
            }
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(foregroundColor)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(backgroundColor, in: Capsule())
        .overlay {
            Capsule()
                .stroke(strokeColor, lineWidth: 1)
        }
    }

    private var foregroundColor: Color {
        switch tone {
        case .neutral: .secondary
        case .signal: QuillBrand.ink
        case .ink: QuillBrand.signal
        case .green: QuillBrand.emerald
        case .amber: QuillBrand.amber
        }
    }

    private var backgroundColor: Color {
        switch tone {
        case .neutral: QuillTheme.subtleFill
        case .signal: QuillBrand.signal
        case .ink: QuillBrand.ink
        case .green: QuillBrand.emerald.opacity(0.14)
        case .amber: QuillBrand.amber.opacity(0.15)
        }
    }

    private var strokeColor: Color {
        switch tone {
        case .neutral: QuillTheme.hairline
        case .signal: QuillBrand.signal.opacity(0.4)
        case .ink: QuillBrand.signal.opacity(0.25)
        case .green: QuillBrand.emerald.opacity(0.25)
        case .amber: QuillBrand.amber.opacity(0.28)
        }
    }
}

struct QuillStatCard: View {
    let value: String
    let label: String
    let symbol: String
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: symbol)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(QuillBrand.ink)
                    .frame(width: 26, height: 26)
                    .background(QuillBrand.signal, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Spacer()
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let detail {
                    Text(detail)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            QuillTheme.surface,
            in: RoundedRectangle(cornerRadius: 13, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(QuillTheme.hairline, lineWidth: 1)
        }
    }
}

struct QuillEmptyState<Action: View>: View {
    let symbol: String
    let title: String
    let subtitle: String
    @ViewBuilder let action: Action

    init(
        symbol: String,
        title: String,
        subtitle: String,
        @ViewBuilder action: () -> Action
    ) {
        self.symbol = symbol
        self.title = title
        self.subtitle = subtitle
        self.action = action()
    }

    init(
        symbol: String,
        title: String,
        subtitle: String
    ) where Action == EmptyView {
        self.symbol = symbol
        self.title = title
        self.subtitle = subtitle
        self.action = EmptyView()
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 48, height: 48)
                .background(QuillTheme.subtleFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }

            action
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
    }
}

struct QuillErrorBanner: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        if let error = state.lastError, !error.isEmpty {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(QuillBrand.amber)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Needs attention")
                        .font(.system(size: 13, weight: .semibold))
                    Text(error)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button("Dismiss") {
                    state.lastError = nil
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("Dismiss dictation error")
            }
            .padding(14)
            .background(
                QuillBrand.amber.opacity(0.09),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(QuillBrand.amber.opacity(0.3), lineWidth: 1)
            }
        }
    }
}

struct QuillWaveformBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let level: Double
    var isActive: Bool = true
    var barWidth: CGFloat = 3
    var spacing: CGFloat = 3.5
    var maxHeight: CGFloat = 28
    var color: Color = QuillBrand.signal

    private let profile: [CGFloat] = [
        0.28, 0.52, 0.78, 0.44, 0.94, 0.64, 1.0, 0.58, 0.82, 0.46, 0.32,
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduceMotion || !isActive)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: spacing) {
                ForEach(profile.indices, id: \.self) { index in
                    let wave = isActive && !reduceMotion
                        ? CGFloat(0.66 + 0.34 * abs(sin(time * (4.8 + Double(index % 3) * 0.9) + Double(index) * 0.68)))
                        : 1.0
                    let clampedLevel = max(0, min(1, level))
                    let amplitude = isActive ? (0.18 + CGFloat(clampedLevel) * 0.82) : 0.16
                    let height = max(3.5, 3.5 + (maxHeight - 3.5) * profile[index] * amplitude * wave)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    color.opacity(isActive ? 1.0 : 0.38),
                                    color.opacity(isActive ? 0.64 : 0.24),
                                ],
                                startPoint: .bottom,
                                endPoint: .top
                            )
                        )
                        .frame(width: barWidth, height: height)
                }
            }
        }
        .animation(.spring(response: 0.16, dampingFraction: 0.72), value: level)
        .accessibilityHidden(true)
    }
}

struct QuillPermissionRow: View {
    let symbol: String
    let title: String
    let detail: String
    let granted: Bool
    let onRequest: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(granted ? QuillBrand.emerald : .primary)
                .frame(width: 34, height: 34)
                .background(
                    (granted ? QuillBrand.emerald.opacity(0.14) : QuillTheme.subtleFill),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 10)

            if granted {
                QuillBadge(text: "Allowed", symbol: "checkmark.circle.fill", tone: .green)
            } else {
                HStack(spacing: 8) {
                    Button("Open Settings", action: onOpenSettings)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    Button("Enable", action: onRequest)
                        .buttonStyle(.borderedProminent)
                        .tint(QuillBrand.signal)
                        .foregroundStyle(QuillBrand.ink)
                        .controlSize(.small)
                }
            }
        }
    }
}

struct QuillFnKeyTipBanner: View {
    var compact: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "globe")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(QuillBrand.ink)
                .frame(width: 30, height: 30)
                .background(QuillBrand.signal, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text("Smooth fn (Globe) key dictation")
                    .font(.system(size: 12.5, weight: .semibold))
                Text("In System Settings → Keyboard, set \"Press 🌐 key to\" to Do Nothing so macOS doesn't pop up the emoji picker while you speak.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Button(compact ? "Keyboard…" : "Open Keyboard Settings") {
                QuillSystemSettings.openKeyboardSettings()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(12)
        .background(QuillTheme.subtleFill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(QuillTheme.hairline, lineWidth: 1)
        }
    }
}

struct QuillPrimaryButtonStyle: ButtonStyle {
    var isDisabled: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(QuillBrand.ink)
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .background(
                QuillBrand.signal.opacity(isDisabled ? 0.45 : (configuration.isPressed ? 0.82 : 1.0)),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
