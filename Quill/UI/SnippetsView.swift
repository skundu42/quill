import AppKit
import SwiftUI

struct SnippetsView: View {
    @EnvironmentObject private var preferences: AppPreferences

    @State private var cueInput = ""
    @State private var expansionInput = ""
    @State private var editingSnippetID: UUID?
    @State private var searchQuery = ""

    private struct StarterTemplate: Identifiable {
        let id: String
        let label: String
        let symbol: String
        let cue: String
        let expansion: String
    }

    private let starterTemplates: [StarterTemplate] = [
        StarterTemplate(
            id: "signoff",
            label: "Email sign-off",
            symbol: "envelope",
            cue: "my email sign off",
            expansion: "Best regards,\n[Your Name]"
        ),
        StarterTemplate(
            id: "calendar",
            label: "Calendar link",
            symbol: "calendar",
            cue: "my calendar link",
            expansion: "Feel free to grab a time that works here: https://cal.com/yourname"
        ),
        StarterTemplate(
            id: "standup",
            label: "Standup template",
            symbol: "checklist",
            cue: "standup template",
            expansion: "Yesterday:\n- \n\nToday:\n- \n\nBlockers:\n- None"
        ),
    ]

    var body: some View {
        QuillPage(
            title: "Snippets",
            subtitle: "Say a short spoken cue and Quill expands it into your full text block."
        ) {
            // Create / Edit form
            QuillCard(
                title: editingSnippetID == nil ? "Create voice snippet" : "Edit voice snippet",
                subtitle: "Trigger cues are matched case-insensitively when you speak."
            ) {
                VStack(alignment: .leading, spacing: 11) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Spoken trigger cue")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        TextField("e.g. my calendar link", text: $cueInput)
                            .textFieldStyle(.roundedBorder)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Full expansion")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        ZStack(alignment: .topLeading) {
                            TextEditor(text: $expansionInput)
                                .font(.system(size: 13))
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .frame(minHeight: 78, maxHeight: 130)
                                .background(QuillTheme.windowBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(QuillTheme.hairline, lineWidth: 1)
                                }

                            if expansionInput.isEmpty {
                                Text("Type the full link, email sign-off, address, or template Quill should insert…")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 13)
                                    .allowsHitTesting(false)
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        if editingSnippetID != nil {
                            Button("Cancel") {
                                resetEditor()
                            }
                            .buttonStyle(.bordered)
                        }
                        Spacer()
                        Button(editingSnippetID == nil ? "Add Snippet" : "Save Changes", action: saveSnippet)
                            .buttonStyle(QuillPrimaryButtonStyle(isDisabled: !canSave))
                            .disabled(!canSave)
                    }
                }
            }

            // Starter templates
            VStack(alignment: .leading, spacing: 8) {
                QuillSectionLabel("Starter templates")
                HStack(spacing: 10) {
                    ForEach(starterTemplates) { template in
                        Button {
                            editingSnippetID = nil
                            cueInput = template.cue
                            expansionInput = template.expansion
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: template.symbol)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(QuillBrand.ink)
                                    .frame(width: 26, height: 26)
                                    .background(QuillBrand.signal, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(template.label)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Text("\"\(template.cue)\"")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity)
                            .background(QuillTheme.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .stroke(QuillTheme.hairline, lineWidth: 1)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Saved snippets
            QuillCard(
                title: "Your snippets",
                subtitle: preferences.snippets.isEmpty
                    ? nil
                    : "\(preferences.snippets.filter(\.isEnabled).count) of \(preferences.snippets.count) enabled"
            ) {
                if !preferences.snippets.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                            .font(.system(size: 12))
                        TextField("Search snippets…", text: $searchQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(QuillTheme.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                if filteredSnippets.isEmpty {
                    QuillEmptyState(
                        symbol: "bolt.fill",
                        title: preferences.snippets.isEmpty ? "No voice snippets yet" : "No matching snippets",
                        subtitle: preferences.snippets.isEmpty
                            ? "Pick a starter template above or create your first spoken shortcut."
                            : "Try a different search phrase."
                    )
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(filteredSnippets.enumerated()), id: \.element.id) { index, snippet in
                            if index > 0 {
                                QuillDivider()
                                    .padding(.vertical, 10)
                            }
                            snippetRow(snippet)
                        }
                    }
                }
            }
        }
    }

    private func snippetRow(_ snippet: VoiceSnippet) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Toggle("", isOn: enabledBinding(for: snippet.id))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    QuillBadge(
                        text: "\"\(snippet.cue)\"",
                        symbol: "bolt.fill",
                        tone: snippet.isEnabled ? .signal : .neutral
                    )
                    if !snippet.isEnabled {
                        Text("Disabled")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }

                Text(snippet.expansion)
                    .font(.system(size: 12.5))
                    .foregroundStyle(snippet.isEnabled ? .primary : .secondary)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                Button("Edit") {
                    editingSnippetID = snippet.id
                    cueInput = snippet.cue
                    expansionInput = snippet.expansion
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(snippet.expansion, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Copy expansion")

                Button(role: .destructive) {
                    if editingSnippetID == snippet.id {
                        resetEditor()
                    }
                    preferences.removeSnippet(id: snippet.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Delete snippet")
                .accessibilityLabel("Delete snippet \(snippet.cue)")
            }
        }
    }

    private var canSave: Bool {
        !cueInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !expansionInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var filteredSnippets: [VoiceSnippet] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return preferences.snippets }
        return preferences.snippets.filter {
            $0.cue.lowercased().contains(query) || $0.expansion.lowercased().contains(query)
        }
    }

    private func enabledBinding(for id: UUID) -> Binding<Bool> {
        Binding(
            get: {
                preferences.snippets.first(where: { $0.id == id })?.isEnabled ?? true
            },
            set: { newValue in
                guard let index = preferences.snippets.firstIndex(where: { $0.id == id }) else { return }
                var updated = preferences.snippets
                updated[index].isEnabled = newValue
                preferences.snippets = updated
            }
        )
    }

    private func saveSnippet() {
        let cleanCue = cueInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanExpansion = expansionInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanCue.isEmpty, !cleanExpansion.isEmpty else { return }

        if let editingSnippetID,
           let index = preferences.snippets.firstIndex(where: { $0.id == editingSnippetID }) {
            var updated = preferences.snippets
            updated[index].cue = cleanCue
            updated[index].expansion = cleanExpansion
            preferences.snippets = updated
        } else {
            preferences.addSnippet(cue: cleanCue, expansion: cleanExpansion)
        }
        resetEditor()
    }

    private func resetEditor() {
        editingSnippetID = nil
        cueInput = ""
        expansionInput = ""
    }
}
