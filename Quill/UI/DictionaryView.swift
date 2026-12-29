import SwiftUI

struct DictionaryView: View {
    @EnvironmentObject private var preferences: AppPreferences

    @State private var termInput = ""
    @State private var aliasesInput = ""
    @State private var searchQuery = ""
    @State private var showStarredOnly = false

    var body: some View {
        QuillPage(
            title: "Dictionary",
            subtitle: "Teach Quill your names, jargon, code symbols, and custom spellings."
        ) {
            // Signature Wispr Flow / Kivi banner
            HStack(spacing: 14) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(QuillBrand.ink)
                    .frame(width: 38, height: 38)
                    .background(QuillBrand.signal, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Fix it once. Remembered.")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                    Text("Saved terms bias TinyASR directly on-device and automatically rewrite misheard aliases. Star people's names to tag them with @ in Work Chat rules.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)
            }
            .padding(16)
            .background(QuillTheme.surface, in: RoundedRectangle(cornerRadius: QuillTheme.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: QuillTheme.cardRadius, style: .continuous)
                    .stroke(QuillBrand.signalDeep.opacity(0.24), lineWidth: 1)
            }

            // Inline add form
            QuillCard(title: "Add a word or correction") {
                HStack(alignment: .bottom, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Exact term")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        TextField("e.g. Siddharth, userService.ts", text: $termInput)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(addTerm)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Often heard as (optional, comma-separated)")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        TextField("e.g. Sidharth, siddhart", text: $aliasesInput)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(addTerm)
                    }

                    Button("Add", action: addTerm)
                        .buttonStyle(QuillPrimaryButtonStyle(isDisabled: trimmedTerm.isEmpty))
                        .disabled(trimmedTerm.isEmpty)
                }
            }

            // Search & filter bar
            if !preferences.dictionary.isEmpty {
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                            .font(.system(size: 12.5))
                        TextField("Filter saved terms…", text: $searchQuery)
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
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(QuillTheme.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(QuillTheme.hairline, lineWidth: 1)
                    }

                    Button {
                        showStarredOnly.toggle()
                    } label: {
                        Label(
                            "Starred",
                            systemImage: showStarredOnly ? "star.fill" : "star"
                        )
                        .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(showStarredOnly ? QuillBrand.amber : nil)
                }
            }

            // Saved entries
            QuillCard(
                title: "Saved terms",
                subtitle: preferences.dictionary.isEmpty
                    ? nil
                    : "\(preferences.dictionary.count) term\(preferences.dictionary.count == 1 ? "" : "s") active on this Mac"
            ) {
                if filteredEntries.isEmpty {
                    QuillEmptyState(
                        symbol: preferences.dictionary.isEmpty ? "text.book.closed" : "magnifyingglass",
                        title: preferences.dictionary.isEmpty ? "Your dictionary is empty" : "No matching terms",
                        subtitle: preferences.dictionary.isEmpty
                            ? "Add colleague names, product acronyms, or file names so Quill always spells them your way."
                            : "Try clearing your search or filter."
                    )
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(filteredEntries.enumerated()), id: \.element.id) { index, entry in
                            if index > 0 {
                                QuillDivider()
                                    .padding(.vertical, 10)
                            }
                            entryRow(entry)
                        }
                    }
                }
            }
        }
    }

    private func entryRow(_ entry: DictionaryEntry) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                toggleStar(for: entry.id)
            } label: {
                Image(systemName: entry.starred ? "star.fill" : "star")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(entry.starred ? QuillBrand.amber : .secondary.opacity(0.6))
                    .frame(width: 26, height: 26)
                    .background(QuillTheme.subtleFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(entry.starred ? "Unstar term" : "Star as a contact/name (enables @-mentions in Work Chat rules)")
            .accessibilityLabel(entry.starred ? "Unstar \(entry.term)" : "Star \(entry.term)")

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(entry.term)
                        .font(.system(size: 13.5, weight: .semibold))
                        .textSelection(.enabled)
                    if entry.starred {
                        QuillBadge(text: "Contact / @", tone: .amber)
                    }
                }

                if !entry.heardAs.isEmpty {
                    HStack(spacing: 6) {
                        Text("Heard as:")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        ForEach(entry.heardAs, id: \.self) { alias in
                            Text(alias)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(QuillTheme.subtleFill, in: Capsule())
                        }
                    }
                }
            }

            Spacer(minLength: 8)

            Button(role: .destructive) {
                preferences.removeDictionaryEntry(id: entry.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Remove term")
            .accessibilityLabel("Remove \(entry.term)")
        }
    }

    private var trimmedTerm: String {
        termInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredEntries: [DictionaryEntry] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return preferences.dictionary.filter { entry in
            if showStarredOnly && !entry.starred { return false }
            guard !query.isEmpty else { return true }
            if entry.term.lowercased().contains(query) { return true }
            return entry.heardAs.contains { $0.lowercased().contains(query) }
        }
    }

    private func addTerm() {
        guard !trimmedTerm.isEmpty else { return }
        let aliases = aliasesInput
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        preferences.addDictionaryTerm(trimmedTerm, heardAs: aliases)
        termInput = ""
        aliasesInput = ""
    }

    private func toggleStar(for id: UUID) {
        guard let index = preferences.dictionary.firstIndex(where: { $0.id == id }) else { return }
        var updated = preferences.dictionary
        updated[index].starred.toggle()
        preferences.dictionary = updated
    }
}
