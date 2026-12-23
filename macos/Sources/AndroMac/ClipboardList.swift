// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

// MARK: - Clipboard

struct ClipboardList: View {

    @ObservedObject private var history = ClipboardHistory.shared
    /// The window's search field, which belongs to the window rather than to the page.
    let query: String
    @State private var copied: UUID?

    private var filtered: [ClipboardHistory.Entry] {
        history.matching(query)
    }

    var body: some View {
        let matches = filtered
        VStack(spacing: 0) {
            List {
                ForEach(historyDays(matches, date: \.date), id: \.day) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            ClipboardRow(entry: entry, preview: history.preview(for: entry),
                                         justCopied: copied == entry.id, onRemove: { remove(entry) }) { [feedback = $copied] in
                                Task {
                                    await ClipboardWatcher.shared.restore(entry.text)
                                    feedback.wrappedValue = entry.id
                                    try? await Task.sleep(for: .seconds(1.4))
                                    if feedback.wrappedValue == entry.id { feedback.wrappedValue = nil }
                                }
                            }
                            .equatable()
                            // As in the panel and the notification history: swiped left, Clear. Two fingers
                            // only: a mouse's drag would end in a click, and a click copies.
                            .swipeToRemove(pointer: false) { remove(entry) }
                            .listRowInsets(EdgeInsets(top: Theme.Space.tight, leading: Theme.Space.small,
                                                      bottom: Theme.Space.tight, trailing: Theme.Space.small))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .contextMenu {
                                Button("Copy to clipboard", systemImage: "doc.on.doc") {
                                    Task { await ClipboardWatcher.shared.restore(entry.text) }
                                }
                                Button("Send to phone", systemImage: "paperplane") {
                                    Task { await ClipboardWatcher.shared.sendManually(entry.text) }
                                }
                                Divider()
                                Button("Clear", systemImage: "trash", role: .destructive) { remove(entry) }
                            }
                        }
                    } header: {
                        Text(HistoryList.heading(group.day))
                            .font(Theme.Font.body.weight(.semibold))
                            .foregroundStyle(Theme.detail)
                            .padding(.leading, Theme.Space.small)
                    }
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .softScrollEdges()
            .emptyState(
                matches.isEmpty,
                symbol: "doc.on.clipboard",
                message: history.entries.isEmpty
                    ? String(localized: "Text you copy on either device appears here.")
                    : String(localized: "No entries match your search.")
            )
        }
        .onAppear { history.prune() }
        .onDisappear { history.resetListCache() }
        .navigationSubtitle(query.isEmpty ? Text(verbatim: "") : Text("\(matches.count) / \(history.entries.count)"))
    }

    private func remove(_ entry: ClipboardHistory.Entry) {
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .snappy(duration: 0.25)) { history.remove(entry) }
    }
}

/// The device's square, the text and when it was copied, on the notification history's card.
private struct ClipboardRow: View, Equatable {
    // Each immutable entry has its own UUID. The tap always restores that entry.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.entry.id == rhs.entry.id && lhs.justCopied == rhs.justCopied
    }

    let entry: ClipboardHistory.Entry
    let preview: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let justCopied: Bool
    let onRemove: () -> Void
    let onTap: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .center, spacing: Theme.Space.medium) {
                AppIconSquare(systemImage: entry.direction.symbol, tint: .blue, size: Theme.Size.rowIcon)
                    .help(entry.direction.label)

                VStack(alignment: .leading, spacing: Theme.Space.hair) {
                    Text(preview)
                        .font(.body)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: Theme.Space.tight) {
                        Text(entry.direction.label)
                        Text(verbatim: "·")
                        RelativeTime(date: entry.date)
                    }
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.detail)
                }

                Spacer(minLength: Theme.Space.small)

                // The one moment of feedback: a brief confirmation on click, then it fades away.
                Image(systemName: justCopied ? "checkmark.circle.fill" : "doc.on.doc")
                    .font(Theme.Font.body)
                    .foregroundStyle(justCopied ? Color.green : Color.secondary)
                    .accessibilityHidden(true)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: justCopied)
            }
            .padding(.horizontal, Theme.Space.large)
            .padding(.vertical, Theme.Space.medium)
            // The notification history's card.
            .contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Copy to the Mac clipboard")
        // The notification cards' ×, on the same corner.
        .overlay(alignment: .topLeading) {
            if hovered {
                ClearCorner(all: false, action: onRemove)
                    .offset(x: -6, y: -4)
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.12), value: hovered)
    }
}
