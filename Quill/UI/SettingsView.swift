import SwiftUI

enum QuillDestination: String, CaseIterable, Identifiable {
    case home = "Home"
    case history = "History"
    case dictionary = "Dictionary"
    case snippets = "Snippets"
    case styles = "Styles"
    case languages = "Languages"
    case settings = "Settings"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .history: "clock.arrow.circlepath"
        case .dictionary: "text.book.closed.fill"
        case .snippets: "bolt.fill"
        case .styles: "paintbrush.fill"
        case .languages: "globe"
        case .settings: "slider.horizontal.3"
        }
    }
}

struct SettingsView: View {
    @State private var selection: QuillDestination = .home
    let controller: DictationController

    var body: some View {
        HStack(spacing: 0) {
            QuillSidebar(selection: $selection)
                .frame(width: 208)

            Rectangle()
                .fill(Color.black.opacity(0.24))
                .frame(width: 1)

            Group {
                switch selection {
                case .home:
                    HomeView(controller: controller) { destination in
                        selection = destination
                    }
                case .history:
                    HistoryView(controller: controller)
                case .dictionary:
                    DictionaryView()
                case .snippets:
                    SnippetsView()
                case .styles:
                    StylesView()
                case .languages:
                    LanguagesView()
                case .settings:
                    PreferencesView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(QuillTheme.windowBackground)
        }
        .background(QuillBrand.ink)
    }
}

private struct QuillSidebar: View {
    @EnvironmentObject private var preferences: AppPreferences
    @EnvironmentObject private var modelManager: TinyASRModelManager
    @EnvironmentObject private var history: DictationHistoryStore
    @EnvironmentObject private var updateChecker: UpdateChecker
    @Binding var selection: QuillDestination
    @State private var hoveredDestination: QuillDestination?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand header
            HStack(spacing: 11) {
                QuillNibMark(color: QuillBrand.ink)
                    .padding(4.5)
                    .frame(width: 32, height: 32)
                    .background(QuillBrand.signal, in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Quill")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                    Text("On-device voice")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.48))
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.top, 22)
            .padding(.bottom, 22)

            // Primary navigation
            VStack(spacing: 4) {
                ForEach(QuillDestination.allCases) { destination in
                    sidebarItem(destination)
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 16)

            // Status pills & footer
            VStack(alignment: .leading, spacing: 10) {
                engineStatusPill

                if preferences.privateMode {
                    Button {
                        preferences.privateMode = false
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "eye.slash.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text("Private Mode")
                                .font(.system(size: 11, weight: .semibold))
                            Spacer(minLength: 4)
                            Text("On")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(QuillBrand.amber)
                        }
                        .foregroundStyle(.white.opacity(0.86))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(QuillBrand.amber.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(QuillBrand.amber.opacity(0.3), lineWidth: 1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("History recording is paused. Click to turn off Private Mode.")
                }

                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 1)
                    .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        updateChecker.checkManually()
                    } label: {
                        Label("Check for updates", systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white.opacity(updateChecker.canCheckForUpdates ? 0.68 : 0.34))
                    .disabled(!updateChecker.canCheckForUpdates)

                    Text("Version \(updateChecker.currentVersion)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.36))
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 18)
        }
        .background(QuillBrand.ink)
    }

    private func sidebarItem(_ destination: QuillDestination) -> some View {
        let isSelected = selection == destination
        let isHovered = hoveredDestination == destination

        return Button {
            selection = destination
        } label: {
            HStack(spacing: 10) {
                Image(systemName: destination.symbol)
                    .font(.system(size: 12.5, weight: .semibold))
                    .frame(width: 18, alignment: .center)
                Text(destination.rawValue)
                    .font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 4)
                if let badge = badgeText(for: destination) {
                    Text(badge)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(isSelected ? QuillBrand.ink.opacity(0.75) : .white.opacity(0.42))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            isSelected ? QuillBrand.ink.opacity(0.1) : Color.white.opacity(0.08),
                            in: Capsule()
                        )
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 36)
            .foregroundStyle(isSelected ? QuillBrand.ink : .white.opacity(isHovered ? 0.92 : 0.72))
            .background(
                isSelected
                    ? QuillBrand.signal
                    : (isHovered ? Color.white.opacity(0.07) : Color.clear),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredDestination = hovering ? destination : (hoveredDestination == destination ? nil : hoveredDestination)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func badgeText(for destination: QuillDestination) -> String? {
        switch destination {
        case .history:
            return history.records.isEmpty ? nil : "\(history.records.count)"
        case .dictionary:
            return preferences.dictionary.isEmpty ? nil : "\(preferences.dictionary.count)"
        case .snippets:
            let enabled = preferences.snippets.filter(\.isEnabled).count
            return enabled == 0 ? nil : "\(enabled)"
        default:
            return nil
        }
    }

    private var engineStatusPill: some View {
        Button {
            selection = .languages
        } label: {
            HStack(spacing: 7) {
                Circle()
                    .fill(engineDotColor)
                    .frame(width: 7, height: 7)
                    .shadow(color: engineDotColor.opacity(0.6), radius: 3)

                Text(engineLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.86))
                    .lineLimit(1)

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.35))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(QuillBrand.inkElevated, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(
                        modelManager.isReady ? Color.white.opacity(0.1) : QuillBrand.amber.opacity(0.38),
                        lineWidth: 1
                    )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(modelManager.isReady ? "TinyASR voice engine is ready offline" : "Open Languages to download TinyASR")
    }

    private var engineDotColor: Color {
        if modelManager.isDownloading { return QuillBrand.signal }
        return modelManager.isReady ? QuillBrand.emerald : QuillBrand.amber
    }

    private var engineLabel: String {
        if modelManager.isDownloading {
            return "Downloading \(Int((modelManager.overallProgress * 100).rounded()))%"
        }
        return modelManager.isReady ? "TinyASR · Offline" : "Download model"
    }
}
