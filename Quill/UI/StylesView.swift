import SwiftUI

struct StylesView: View {
    @EnvironmentObject private var preferences: AppPreferences

    @State private var previewStyle: WritingStyle = .clean
    @State private var newRuleAppName = ""
    @State private var newRuleBundleID = ""
    @State private var newRuleStyle: WritingStyle = .clean
    @State private var newRuleMentionWithAt = false

    private struct AppPreset: Identifiable {
        let id: String
        let name: String
        let bundleID: String
        let style: WritingStyle
        let mentionWithAt: Bool
    }

    private let quickAppPresets: [AppPreset] = [
        AppPreset(id: "slack", name: "Slack", bundleID: "com.tinyspeck.slackmacgap", style: .clean, mentionWithAt: true),
        AppPreset(id: "cursor", name: "Cursor", bundleID: "com.todesktop.230313mzl4w4u92", style: .developer, mentionWithAt: false),
        AppPreset(id: "mail", name: "Apple Mail", bundleID: "com.apple.mail", style: .formal, mentionWithAt: false),
        AppPreset(id: "messages", name: "Messages", bundleID: "com.apple.MobileSMS", style: .casual, mentionWithAt: false),
    ]

    var body: some View {
        QuillPage(
            title: "Styles",
            subtitle: "Choose how you sound, app by app. Quill adapts your tone automatically."
        ) {
            if !preferences.enableSmartCleanup {
                HStack(spacing: 12) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(QuillBrand.amber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Smart cleanup is currently turned off")
                            .font(.system(size: 13, weight: .semibold))
                        Text("All apps will receive Verbatim TinyASR output until Smart cleanup is enabled.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Enable Smart Cleanup") {
                        preferences.enableSmartCleanup = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(QuillBrand.signal)
                    .foregroundStyle(QuillBrand.ink)
                    .controlSize(.small)
                }
                .padding(14)
                .background(QuillBrand.amber.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(QuillBrand.amber.opacity(0.28), lineWidth: 1)
                }
            }

            // Live style preview card
            livePreviewCard

            // App category cards
            VStack(alignment: .leading, spacing: 10) {
                QuillSectionLabel("App categories")
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                    spacing: 12
                ) {
                    ForEach(AppCategory.allCases) { category in
                        categoryCard(category)
                    }
                }
            }
            .opacity(preferences.enableSmartCleanup ? 1 : 0.6)

            // Custom per-app rules
            customAppRulesSection
        }
    }

    private var livePreviewCard: some View {
        QuillCard(
            title: "Live style preview",
            subtitle: previewStyle.subtitle
        ) {
            Picker("Preview Style", selection: $previewStyle) {
                ForEach(WritingStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        } content: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    QuillSectionLabel("You said")
                    Text("\"\(previewStyle.sampleSpoken)\"")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(QuillTheme.subtleFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                Image(systemName: "arrow.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 26)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        QuillSectionLabel("Quill writes")
                        Spacer()
                        QuillBadge(text: previewStyle.title, symbol: previewStyle.symbol, tone: .signal)
                    }
                    Text(previewStyle.sampleFormatted)
                        .font(.system(size: 13, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(QuillBrand.signal.opacity(0.11), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(QuillBrand.signalDeep.opacity(0.24), lineWidth: 1)
                }
            }
        }
    }

    private func categoryCard(_ category: AppCategory) -> some View {
        let binding = Binding<WritingStyle>(
            get: {
                category == .other ? preferences.defaultStyle : preferences.style(for: category)
            },
            set: { newStyle in
                preferences.setStyle(newStyle, for: category)
                if category == .other {
                    preferences.defaultStyle = newStyle
                }
                previewStyle = newStyle
            }
        )

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: category.symbol)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(QuillBrand.ink)
                    .frame(width: 30, height: 30)
                    .background(QuillBrand.signal, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(category.title)
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(category.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)
            }

            HStack {
                Text("Writing style")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("", selection: binding) {
                    ForEach(WritingStyle.allCases) { style in
                        Label(style.title, systemImage: style.symbol).tag(style)
                    }
                }
                .labelsHidden()
                .frame(width: 142)
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(QuillTheme.surface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(QuillTheme.hairline, lineWidth: 1)
        }
        .onTapGesture {
            previewStyle = binding.wrappedValue
        }
    }

    private var customAppRulesSection: some View {
        QuillCard(
            title: "Custom per-app rules",
            subtitle: "Override any specific app by bundle identifier and optionally tag starred names with @."
        ) {
            // Quick presets
            HStack(spacing: 8) {
                Text("Quick fill:")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                ForEach(quickAppPresets) { preset in
                    Button(preset.name) {
                        newRuleAppName = preset.name
                        newRuleBundleID = preset.bundleID
                        newRuleStyle = preset.style
                        newRuleMentionWithAt = preset.mentionWithAt
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                Spacer()
            }

            HStack(spacing: 10) {
                TextField("App name (e.g. Slack)", text: $newRuleAppName)
                    .textFieldStyle(.roundedBorder)
                TextField("Bundle ID (e.g. com.tinyspeck.slackmacgap)", text: $newRuleBundleID)
                    .textFieldStyle(.roundedBorder)
                Picker("", selection: $newRuleStyle) {
                    ForEach(WritingStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .labelsHidden()
                .frame(width: 120)
            }

            HStack {
                Toggle("Tag starred Dictionary names with @ (ideal for Slack & Discord)", isOn: $newRuleMentionWithAt)
                    .font(.system(size: 12))
                Spacer()
                Button("Add Rule", action: addCustomRule)
                    .buttonStyle(QuillPrimaryButtonStyle(isDisabled: !canAddRule))
                    .disabled(!canAddRule)
            }

            if !preferences.customAppRules.isEmpty {
                QuillDivider()
                VStack(spacing: 0) {
                    ForEach(Array(preferences.customAppRules.enumerated()), id: \.element.id) { index, rule in
                        if index > 0 {
                            QuillDivider()
                                .padding(.vertical, 8)
                        }
                        customRuleRow(rule)
                    }
                }
            }
        }
    }

    private func customRuleRow(_ rule: CustomAppRule) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(rule.appName)
                        .font(.system(size: 13, weight: .semibold))
                    if rule.mentionNamesWithAt {
                        QuillBadge(text: "Tag @names", tone: .signal)
                    }
                }
                Text(rule.appBundleID)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("", selection: ruleStyleBinding(for: rule.id)) {
                ForEach(WritingStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
            .labelsHidden()
            .frame(width: 122)

            Toggle("@names", isOn: ruleMentionBinding(for: rule.id))
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))

            Button(role: .destructive) {
                preferences.customAppRules.removeAll { $0.id == rule.id }
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel("Delete rule for \(rule.appName)")
        }
    }

    private var canAddRule: Bool {
        !newRuleAppName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !newRuleBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func addCustomRule() {
        let name = newRuleAppName.trimmingCharacters(in: .whitespacesAndNewlines)
        let bundleID = newRuleBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !bundleID.isEmpty else { return }

        var updated = preferences.customAppRules
        if let index = updated.firstIndex(where: { $0.appBundleID.caseInsensitiveCompare(bundleID) == .orderedSame }) {
            updated[index].appName = name
            updated[index].style = newRuleStyle
            updated[index].mentionNamesWithAt = newRuleMentionWithAt
        } else {
            updated.insert(
                CustomAppRule(
                    appBundleID: bundleID,
                    appName: name,
                    style: newRuleStyle,
                    mentionNamesWithAt: newRuleMentionWithAt
                ),
                at: 0
            )
        }
        preferences.customAppRules = updated
        newRuleAppName = ""
        newRuleBundleID = ""
        newRuleStyle = .clean
        newRuleMentionWithAt = false
    }

    private func ruleStyleBinding(for id: UUID) -> Binding<WritingStyle> {
        Binding(
            get: { preferences.customAppRules.first(where: { $0.id == id })?.style ?? .clean },
            set: { newValue in
                guard let index = preferences.customAppRules.firstIndex(where: { $0.id == id }) else { return }
                var updated = preferences.customAppRules
                updated[index].style = newValue
                preferences.customAppRules = updated
                previewStyle = newValue
            }
        )
    }

    private func ruleMentionBinding(for id: UUID) -> Binding<Bool> {
        Binding(
            get: { preferences.customAppRules.first(where: { $0.id == id })?.mentionNamesWithAt ?? false },
            set: { newValue in
                guard let index = preferences.customAppRules.firstIndex(where: { $0.id == id }) else { return }
                var updated = preferences.customAppRules
                updated[index].mentionNamesWithAt = newValue
                preferences.customAppRules = updated
            }
        )
    }
}
