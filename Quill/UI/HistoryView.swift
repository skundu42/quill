import AppKit
import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var preferences: AppPreferences
    @EnvironmentObject private var history: DictationHistoryStore
    @EnvironmentObject private var state: AppState

    let controller: DictationController

    @State private var searchQuery = ""
    @State private var expandedRawIDs: Set<UUID> = []
    @State private var copiedID: UUID?
    @State private var showingClearConfirmation = false
    @State private var fixSheetRecord: DictationRecord?

    var body: some View {
        QuillPage(
            title: "History",
            subtitle: "Stored locally on this Mac. Search, copy, re-paste, or teach Quill a spelling."
        ) {
            if !history.records.isEmpty {
                Button("Clear all") {
                    showingClearConfirmation = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        } content: {
            if preferences.privateMode || !preferences.saveHistory {
                privateHistoryBanner
            }

            // Search bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 13))
                TextField("Search transcripts, apps, or languages…", text: $searchQuery)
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

            if filteredRecords.isEmpty {
                QuillCard {
                    QuillEmptyState(
                        symbol: searchQuery.isEmpty ? "clock.arrow.circlepath" : "magnifyingglass",
                        title: searchQuery.isEmpty ? "No dictation history yet" : "No matching dictations",
                        subtitle: searchQuery.isEmpty
                            ? "Completed dictations appear here so you can copy, re-paste, or add corrections to your Dictionary."
                            : "Try searching by another keyword, app name, or language code."
                    )
                }
            } else {
                ForEach(groupedSections, id: \.title) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            QuillSectionLabel(section.title)
                            Spacer()
                            Text("\(section.records.count)")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }

                        VStack(spacing: 10) {
                            ForEach(section.records) { record in
                                historyCard(record)
                            }
                        }
                    }
                }
            }
        }
        .alert("Clear all dictation history?", isPresented: $showingClearConfirmation) {
            Button("Clear All", role: .destructive) {
                history.clear()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes all saved transcripts on this Mac. Your dictionary, snippets, and settings are unaffected.")
        }
        .sheet(item: $fixSheetRecord) { record in
            FixWordDictionarySheet(record: record) { term, aliases in
                preferences.addDictionaryTerm(term, heardAs: aliases)
            }
        }
    }

    private var privateHistoryBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "eye.slash.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(QuillBrand.amber)
                .frame(width: 32, height: 32)
                .background(QuillBrand.amber.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(preferences.privateMode ? "Private Mode is enabled" : "History saving is turned off")
                    .font(.system(size: 13, weight: .semibold))
                Text("New dictations are not being recorded to history on this Mac.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(preferences.privateMode ? "Resume History" : "Enable History") {
                preferences.privateMode = false
                preferences.saveHistory = true
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(14)
        .background(QuillBrand.amber.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(QuillBrand.amber.opacity(0.26), lineWidth: 1)
        }
    }

    private func historyCard(_ record: DictationRecord) -> some View {
        let showingRaw = expandedRawIDs.contains(record.id)

        return QuillCard {
            VStack(alignment: .leading, spacing: 11) {
                Text(record.formattedText)
                    .font(.system(size: 13.5))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                if record.wasFormatted && showingRaw {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("RAW TINYASR OUTPUT")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .tracking(0.9)
                            .foregroundStyle(.secondary)
                        Text(record.rawText)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(QuillTheme.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                HStack(spacing: 8) {
                    if !record.targetAppName.isEmpty {
                        QuillBadge(text: record.targetAppName, symbol: "macwindow", tone: .neutral)
                    }
                    if !record.languageCode.isEmpty {
                        QuillBadge(text: record.languageCode.uppercased(), tone: .neutral)
                    }
                    QuillBadge(text: record.style.title, tone: .neutral)

                    Text("\(record.wordCount) words")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    Text("·")
                        .foregroundStyle(.tertiary)

                    Text(record.timestamp, format: .dateTime.hour().minute())
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 6)

                    if record.wasFormatted {
                        Button(showingRaw ? "Hide raw" : "Show raw") {
                            if showingRaw {
                                expandedRawIDs.remove(record.id)
                            } else {
                                expandedRawIDs.insert(record.id)
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Button {
                        fixSheetRecord = record
                    } label: {
                        Label("Fix word", systemImage: "text.book.closed")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Teach Quill a correction in your Personal Dictionary")

                    Button {
                        copy(record)
                    } label: {
                        Label(
                            copiedID == record.id ? "Copied" : "Copy",
                            systemImage: copiedID == record.id ? "checkmark" : "doc.on.doc"
                        )
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        controller.pasteText(record.formattedText)
                    } label: {
                        Label("Paste", systemImage: "arrow.uturn.left")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(state.phase.isActive)
                    .help("Paste at your last active cursor")

                    Button(role: .destructive) {
                        history.delete(id: record.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Delete entry")
                    .accessibilityLabel("Delete transcript")
                }
            }
        }
    }

    private var filteredRecords: [DictationRecord] {
        history.filtered(query: searchQuery)
    }

    private struct HistoryGroup {
        let title: String
        let records: [DictationRecord]
    }

    private var groupedSections: [HistoryGroup] {
        let calendar = Calendar.current
        var today: [DictationRecord] = []
        var yesterday: [DictationRecord] = []
        var earlier: [DictationRecord] = []

        for record in filteredRecords {
            if calendar.isDateInToday(record.timestamp) {
                today.append(record)
            } else if calendar.isDateInYesterday(record.timestamp) {
                yesterday.append(record)
            } else {
                earlier.append(record)
            }
        }

        var sections: [HistoryGroup] = []
        if !today.isEmpty { sections.append(HistoryGroup(title: "Today", records: today)) }
        if !yesterday.isEmpty { sections.append(HistoryGroup(title: "Yesterday", records: yesterday)) }
        if !earlier.isEmpty { sections.append(HistoryGroup(title: "Earlier", records: earlier)) }
        return sections
    }

    private func copy(_ record: DictationRecord) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(record.formattedText, forType: .string)
        copiedID = record.id
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if copiedID == record.id {
                copiedID = nil
            }
        }
    }
}

private struct FixWordDictionarySheet: View {
    @Environment(\.dismiss) private var dismiss
    let record: DictationRecord
    let onSave: (String, [String]) -> Void

    @State private var misheardText = ""
    @State private var exactTerm = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Fix word → Personal Dictionary")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                Text("Quill will bias TinyASR and automatically fix this word next time you speak.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                QuillSectionLabel("From transcript")
                Text(record.formattedText)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(QuillTheme.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .textSelection(.enabled)
            }

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Exact spelling")
                        .font(.system(size: 12, weight: .semibold))
                    TextField("e.g. Siddharth, TinyASR, userService.ts", text: $exactTerm)
                        .textFieldStyle(.roundedBorder)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("What Quill heard instead (optional, comma-separated)")
                        .font(.system(size: 12, weight: .semibold))
                    TextField("e.g. Sidharth, siddhart", text: $misheardText)
                        .textFieldStyle(.roundedBorder)
                }
            }

            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(.bordered)
                Spacer()
                Button("Save to Dictionary") {
                    let aliases = misheardText
                        .split(separator: ",")
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    onSave(exactTerm, aliases)
                    dismiss()
                }
                .buttonStyle(QuillPrimaryButtonStyle(isDisabled: exactTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                .disabled(exactTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 440)
    }
}
