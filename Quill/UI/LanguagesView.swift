import SwiftUI

struct LanguagesView: View {
    @EnvironmentObject private var preferences: AppPreferences
    @EnvironmentObject private var modelManager: TinyASRModelManager
    @EnvironmentObject private var state: AppState

    @State private var searchQuery = ""
    @State private var selectedCategory: TinyASRPackCategory? = nil
    @State private var deleteError: String?

    var body: some View {
        QuillPage(
            title: "Languages",
            subtitle: "Download lightweight Telegram TinyASR language packs for 100% offline dictation."
        ) {
            tinyASRHeroCard

            if let error = deleteError ?? modelManager.lastError, !error.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(QuillBrand.amber)
                    Text(error)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if deleteError != nil {
                        Button("Dismiss") { deleteError = nil }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                    }
                }
                .padding(12)
                .background(QuillBrand.amber.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(QuillBrand.amber.opacity(0.28), lineWidth: 1)
                }
            }

            activeLanguageCard

            packsBrowserSection
        }
    }

    // MARK: - TinyASR Hero Card

    private var tinyASRHeroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                QuillNibMark(color: QuillBrand.ink)
                    .padding(6)
                    .frame(width: 40, height: 40)
                    .background(QuillBrand.signal, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Telegram TinyASR · 100% On-Device")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Streaming Zipformer + Silero VAD + TinyLID + TinyPar running natively on your Mac.")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.64))
                }

                Spacer(minLength: 8)

                if modelManager.isReady && !modelManager.isDownloading {
                    QuillBadge(
                        text: "\(modelManager.installedPackIDs.count) pack\(modelManager.installedPackIDs.count == 1 ? "" : "s") installed",
                        dotColor: QuillBrand.emerald,
                        tone: .ink
                    )
                } else if !modelManager.isDownloading {
                    Button("Download Default (~40 MB)") {
                        Task { await modelManager.downloadDefaultSetup() }
                    }
                    .buttonStyle(QuillPrimaryButtonStyle())
                    .disabled(state.phase.isActive)
                }
            }

            HStack(spacing: 8) {
                specPill("~30–38 MB INT4")
                specPill("155× realtime")
                specPill("75 languages")
                specPill("Apache 2.0")
            }

            if modelManager.isDownloading {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: max(0.02, modelManager.overallProgress))
                        .tint(QuillBrand.signal)
                    HStack {
                        Text(modelManager.statusMessage ?? "Downloading TinyASR assets…")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.75))
                        Spacer()
                        Text("\(Int((modelManager.overallProgress * 100).rounded()))%")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(QuillBrand.signal)
                        Button("Cancel") {
                            modelManager.cancelDownloads()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(20)
        .background(QuillBrand.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        }
    }

    private func specPill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white.opacity(0.84))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.09), in: Capsule())
    }

    // MARK: - Active Language Picker

    private var activeLanguageCard: some View {
        QuillCard(
            title: "Active dictation language",
            subtitle: "Auto-detect uses TinyLID to automatically identify any language from your installed packs."
        ) {
            QuillSettingRow(
                title: "Language",
                detail: preferences.languageCode.isEmpty
                    ? "Automatically detects among \(installedLanguageOptions.count) installed language option\(installedLanguageOptions.count == 1 ? "" : "s")"
                    : "Pinned for faster startup with zero language-switching delay"
            ) {
                Picker("", selection: $preferences.languageCode) {
                    Text("Auto-detect via TinyLID").tag("")
                    if !installedLanguageOptions.isEmpty {
                        Divider()
                        ForEach(installedLanguageOptions) { option in
                            Text(languageOptionLabel(option)).tag(option.code)
                        }
                    }
                    if !preferences.languageCode.isEmpty,
                       !installedLanguageOptions.contains(where: { $0.code == preferences.languageCode }) {
                        let fallbackTitle = TinyASRCatalog.language(code: preferences.languageCode)?.title ?? preferences.languageCode
                        Text("\(fallbackTitle) (Pack not installed)").tag(preferences.languageCode)
                    }
                }
                .labelsHidden()
                .frame(width: 240)
                .disabled(state.phase.isActive)
            }

            if preferences.languageCode.isEmpty,
               modelManager.isReady,
               !modelManager.hasLIDModel,
               !modelManager.isDownloading {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(QuillBrand.amber)
                    Text("TinyLID language detector is missing. Download it to enable automatic language switching.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Button("Download TinyLID") {
                        Task { await modelManager.ensureCoreAssetsInstalled() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(QuillBrand.signal)
                    .foregroundStyle(QuillBrand.ink)
                    .controlSize(.small)
                    .disabled(state.phase.isActive)
                }
                .padding(.top, 8)
            }
        }
    }

    // MARK: - Packs Browser

    private var packsBrowserSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                QuillSectionLabel("Language packs (\(filteredPacks.count) of \(TinyASRCatalog.packs.count))")
                Spacer()
            }

            // Search bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 12.5))
                TextField("Search languages (e.g. Hindi, Tamil, Spanish, Japanese, Arabic)…", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(QuillTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(QuillTheme.hairline, lineWidth: 1)
            }

            // Category filter pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    categoryFilterPill(title: "All", category: nil)
                    ForEach(TinyASRPackCategory.allCases) { category in
                        categoryFilterPill(title: shortCategoryTitle(category), category: category)
                    }
                }
            }

            if filteredPacks.isEmpty {
                QuillCard {
                    QuillEmptyState(
                        symbol: "globe",
                        title: "No language packs match \"\(searchQuery)\"",
                        subtitle: "Try searching by language name, native script, or ISO code."
                    )
                }
            } else {
                VStack(spacing: 10) {
                    ForEach(filteredPacks) { pack in
                        packRowCard(pack)
                    }
                }
            }
        }
    }

    private func categoryFilterPill(title: String, category: TinyASRPackCategory?) -> some View {
        let isSelected = selectedCategory == category
        return Button {
            selectedCategory = category
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isSelected ? QuillBrand.ink : .secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    isSelected ? QuillBrand.signal : QuillTheme.surface,
                    in: Capsule()
                )
                .overlay {
                    Capsule()
                        .stroke(isSelected ? QuillBrand.signalDeep.opacity(0.3) : QuillTheme.hairline, lineWidth: 1)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func packRowCard(_ pack: TinyASRLanguagePack) -> some View {
        let isInstalled = modelManager.isPackInstalled(pack.id)
        let downloadProgress = modelManager.activeDownloads[pack.id]
        let isLastInstalledPack = isInstalled && modelManager.installedPackIDs.count <= 1

        return QuillCard {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(pack.displayName)
                            .font(.system(size: 13.5, weight: .semibold))
                        if pack.id == TinyASRCatalog.defaultPackID {
                            QuillBadge(text: "Default", tone: .signal)
                        }
                        QuillBadge(text: shortCategoryTitle(pack.category), tone: .neutral)
                    }

                    HStack(spacing: 8) {
                        Text(packSizeLabel(pack, isInstalled: isInstalled))
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)

                        Text("·")
                            .foregroundStyle(.tertiary)

                        Text(pack.languageCodes.joined(separator: ", "))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    if let downloadProgress {
                        HStack(spacing: 8) {
                            ProgressView(value: max(0.02, downloadProgress))
                                .tint(QuillBrand.signalDeep)
                                .frame(maxWidth: 220)
                            Text("\(Int((downloadProgress * 100).rounded()))%")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 2)
                    }
                }

                Spacer(minLength: 10)

                if downloadProgress != nil {
                    Button("Cancel") {
                        modelManager.cancelDownloads()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else if isInstalled {
                    HStack(spacing: 8) {
                        QuillBadge(text: "Installed", symbol: "checkmark.circle.fill", tone: .green)

                        Button(role: .destructive) {
                            deletePack(pack)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(isLastInstalledPack || state.phase.isActive)
                        .help(
                            isLastInstalledPack
                                ? "Keep at least one language pack installed for offline dictation."
                                : "Delete \(pack.displayName) from this Mac"
                        )
                        .accessibilityLabel("Delete \(pack.displayName)")
                    }
                } else {
                    Button {
                        Task { await modelManager.downloadPack(pack.id) }
                    } label: {
                        Label("Download", systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(QuillBrand.signal)
                    .foregroundStyle(QuillBrand.ink)
                    .controlSize(.small)
                    .disabled(state.phase.isActive)
                }
            }
        }
    }

    // MARK: - Helpers

    private var installedLanguageOptions: [TinyASRLanguageOption] {
        TinyASRCatalog.languages.filter { option in
            guard !option.isAutoDetect, let packID = option.packID else { return false }
            return modelManager.isPackInstalled(packID)
        }
    }

    private var filteredPacks: [TinyASRLanguagePack] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return TinyASRCatalog.packs.filter { pack in
            if let selectedCategory, pack.category != selectedCategory {
                return false
            }
            guard !query.isEmpty else { return true }
            if pack.displayName.lowercased().contains(query) { return true }
            if pack.id.lowercased().contains(query) { return true }
            if pack.languageCodes.contains(where: { $0.lowercased().contains(query) }) { return true }
            return pack.languageCodes.contains { code in
                guard let option = TinyASRCatalog.language(code: code) else { return false }
                return option.title.lowercased().contains(query)
                    || option.nativeName.lowercased().contains(query)
            }
        }
    }

    private func shortCategoryTitle(_ category: TinyASRPackCategory) -> String {
        switch category {
        case .popular: "Popular"
        case .indian: "Indian"
        case .european: "European"
        case .asian: "Asian"
        case .middleEastAfrica: "Middle East & Africa"
        }
    }

    private func languageOptionLabel(_ option: TinyASRLanguageOption) -> String {
        if option.nativeName.isEmpty || option.nativeName.caseInsensitiveCompare(option.title) == .orderedSame {
            return option.title
        }
        return "\(option.title) (\(option.nativeName))"
    }

    private func packSizeLabel(_ pack: TinyASRLanguagePack, isInstalled: Bool) -> String {
        if isInstalled, let bytes = modelManager.installedSizeBytes(for: pack.id) {
            return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        }
        return String(format: "%.1f MB", pack.sizeMB)
    }

    private func deletePack(_ pack: TinyASRLanguagePack) {
        guard modelManager.installedPackIDs.count > 1 else {
            deleteError = "Keep at least one language pack installed so Quill can transcribe offline."
            return
        }
        do {
            try modelManager.deletePack(pack.id)
            deleteError = nil
            if !preferences.languageCode.isEmpty,
               let activeOption = TinyASRCatalog.language(code: preferences.languageCode),
               activeOption.packID == pack.id {
                preferences.languageCode = ""
            }
        } catch {
            deleteError = error.localizedDescription
        }
    }
}
