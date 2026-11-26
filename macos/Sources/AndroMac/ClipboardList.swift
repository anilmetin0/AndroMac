import AppKit
import SwiftUI

// MARK: - Clipboard

struct ClipboardList: View {

    @ObservedObject private var history = ClipboardHistory.shared
    /// The window's search field, which belongs to the window rather than to the page.
    let query: String
    @State private var copied: UUID?

    private var filtered: [ClipboardHistory.Entry] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return history.entries }
        return history.entries.filter { $0.text.lowercased().contains(q) }
    }

    /// Entries under "Today", "Yesterday" and then one heading per older day, newest first.
    private var days: [(day: Date, entries: [ClipboardHistory.Entry])] {
        let calendar = Calendar.current
        return Dictionary(grouping: filtered) { calendar.startOfDay(for: $0.date) }
            .map { (day: $0.key, entries: $0.value) }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        VStack(spacing: 0) {
            List {
                ForEach(days, id: \.day) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            ClipboardRow(entry: entry, featured: entry.id == filtered.first?.id,
                                         justCopied: copied == entry.id) {
                                Task {
                                    await ClipboardWatcher.shared.restore(entry.text)
                                    copied = entry.id
                                    try? await Task.sleep(for: .seconds(1.4))
                                    if copied == entry.id { copied = nil }
                                }
                            }
                            .listRowInsets(EdgeInsets(top: Theme.Space.tight, leading: Theme.Space.small,
                                                      bottom: Theme.Space.tight, trailing: Theme.Space.small))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .contextMenu {
                                Button("Copy to clipboard") {
                                    Task { await ClipboardWatcher.shared.restore(entry.text) }
                                }
                                Button("Send to phone") {
                                    Task { await ClipboardWatcher.shared.sendManually(entry.text) }
                                }
                                Divider()
                                Button("Delete", role: .destructive) { history.remove(entry) }
                            }
                        }
                    } header: {
                        Text(HistoryList.heading(group.day))
                            .font(Theme.Font.body.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.leading, Theme.Space.small)
                    }
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .softScrollEdges()
            .emptyState(
                filtered.isEmpty,
                symbol: "doc.on.clipboard",
                message: history.entries.isEmpty
                    ? String(localized: "Text you copy on either device appears here.")
                    : String(localized: "No entries match your search.")
            )
        }
        .navigationSubtitle(query.isEmpty ? Text(verbatim: "") : Text("\(filtered.count) / \(history.entries.count)"))
    }
}

/// The device's square, the text and when it was copied; the newest copy sits on a glass card.
private struct ClipboardRow: View {
    let entry: ClipboardHistory.Entry
    var featured = false
    let justCopied: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .center, spacing: Theme.Space.medium) {
                AppIconSquare(systemImage: entry.direction.symbol, tint: .blue, size: Theme.Size.rowIcon)
                    .help(entry.direction.label)

                VStack(alignment: .leading, spacing: Theme.Space.hair) {
                    Text(entry.preview)
                        .font(.body)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: Theme.Space.tight) {
                        Text(entry.direction.label)
                        Text(verbatim: "·")
                        RelativeTime(date: entry.date)
                    }
                    .font(Theme.Font.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: Theme.Space.small)

                // The one moment of feedback: a brief confirmation on click, then it fades away.
                Image(systemName: justCopied ? "checkmark.circle.fill" : "doc.on.doc")
                    .font(Theme.Font.body)
                    .foregroundStyle(justCopied ? Color.green : Color.secondary)
                    .accessibilityHidden(true)
                    .contentTransition(.symbolEffect(.replace))
                    .animation(.easeOut(duration: 0.18), value: justCopied)
            }
            .padding(.horizontal, Theme.Space.large)
            .padding(.vertical, Theme.Space.tight)
            .contentShape(Rectangle())
            .background {
                if featured {
                    Color.clear.glassSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
                }
            }
        }
        .buttonStyle(.plain)
        .help("Copy to the Mac clipboard")
    }
}
