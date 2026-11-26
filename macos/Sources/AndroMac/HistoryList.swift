import AndroMacKit
import AppKit
import SwiftUI

// MARK: - Notifications

struct HistoryList: View {

    @ObservedObject private var history = NotificationHistory.shared
    /// The window's search field, which belongs to the window rather than to the page.
    let query: String
    /// The app the list is narrowed to; nil is every app.
    @State private var app: String?

    private var searched: [NotificationHistory.Entry] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return history.entries }
        return history.entries.filter {
            $0.app.lowercased().contains(q)
                || $0.title.lowercased().contains(q)
                || $0.text.lowercased().contains(q)
        }
    }

    /// The apps in the history, in the order they last sent something.
    private var apps: [String] {
        var seen: [String] = []
        for entry in history.entries where !seen.contains(entry.app) { seen.append(entry.app) }
        return Array(seen.prefix(6))
    }

    private var filtered: [NotificationHistory.Entry] {
        guard let app, apps.contains(app) else { return searched }
        return searched.filter { $0.app == app }
    }

    /// Entries under "Today", "Yesterday" and then one heading per older day, newest first.
    private var days: [(day: Date, entries: [NotificationHistory.Entry])] {
        let calendar = Calendar.current
        return Dictionary(grouping: filtered) { calendar.startOfDay(for: $0.date) }
            .map { (day: $0.key, entries: $0.value) }
            .sorted { $0.day > $1.day }
    }

    /// The newest notification when it carries a code: it is set on a glass card.
    private var featured: String? {
        guard let first = filtered.first, VerificationCode.find(in: first.title + " " + first.text) != nil else { return nil }
        return first.id
    }

    var body: some View {
        VStack(spacing: 0) {
            if apps.count > 1 { chips }
            // Straight under the toolbar, so it scrolls beneath it like any Mac list. Rows are keyed by
            // their whole content, not the notification key: the list keeps a row's measured height
            // for as long as its identity lasts, so a notification updated in place (short text, then
            // the long one) stayed at the old height and showed half a line until it was scrolled.
            List {
                ForEach(days, id: \.day) { group in
                    Section {
                        ForEach(group.entries, id: \.self) { entry in
                            HistoryRow(entry: entry, featured: entry.id == featured)
                                .listRowInsets(EdgeInsets(
                                    top: Theme.Space.tight, leading: Theme.Space.small,
                                    bottom: Theme.Space.tight, trailing: Theme.Space.small
                                ))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        }
                    } header: {
                        Text(Self.heading(group.day))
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
                symbol: history.entries.isEmpty ? "bell.slash" : "magnifyingglass",
                message: history.entries.isEmpty
                    ? String(localized: "Notifications from your phone appear here.")
                    : String(localized: "No notifications match your search.")
            )
        }
        // A count says something only while a search narrows the list.
        .navigationSubtitle(query.isEmpty ? Text(verbatim: "") : Text("\(filtered.count) / \(history.entries.count)"))
    }

    /// "All" and one capsule per app: the chosen one is the prominent glass, the rest plain glass.
    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Space.small) {
                chip(String(localized: "All"), selected: app == nil) { app = nil }
                ForEach(apps, id: \.self) { name in
                    chip(name, selected: app == name) { app = name }
                }
            }
            .glassGroup()
            .padding(.horizontal, Theme.Space.xxlarge)
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .padding(.top, Theme.Space.small)
        .padding(.bottom, Theme.Space.tight)
    }

    private static let chipLabelWidth: CGFloat = 130

    @ViewBuilder
    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        let button = Button(action: action) {
            Text(verbatim: title)
                .font(Theme.Font.label)
                .lineLimit(1)
                .frame(maxWidth: Self.chipLabelWidth)
        }
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .fixedSize(horizontal: true, vertical: false)
        .help(Text(verbatim: title))
        if selected {
            button.prominentAction().accessibilityAddTraits(.isSelected)
        } else {
            button.secondaryAction()
        }
    }

    static func heading(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return String(localized: "Today") }
        if calendar.isDateInYesterday(day) { return String(localized: "Yesterday") }
        return day.formatted(date: .complete, time: .omitted)
    }
}

/// Icon, then one text column (app and time, title, text), then the code to copy and the picture
/// as a trailing square. The newest notification with a code sits on a glass card.
private struct HistoryRow: View {
    let entry: NotificationHistory.Entry
    var featured = false
    @State private var copied = false

    private var code: String? { VerificationCode.find(in: entry.title + " " + entry.text) }

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.medium) {
            AppIcon(pkg: entry.pkg, fallback: entry.app, size: Theme.Size.rowIcon)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                HStack(spacing: Theme.Space.tight) {
                    Text(entry.app).lineLimit(1)
                    Text(verbatim: "·")
                    RelativeTime(date: entry.date).fixedSize()
                }
                .font(Theme.Font.caption)
                .foregroundStyle(.secondary)
                if !entry.title.isEmpty {
                    Text(entry.title).font(.headline).lineLimit(2)
                }
                // Tidied here too, for entries saved before the Mac trimmed on arrival.
                if !entry.text.isEmpty {
                    Text(NotificationMirror.tidy(entry.text))
                        .font(.body)
                        .textSelection(.enabled)
                }
                if !entry.buttons.isEmpty {
                    NotificationActions(entry: entry, inline: true)
                        .padding(.top, Theme.Space.tight)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let code { CodeCopyPill(code: code, copied: copied, wide: true) { copy(code) } }
            else if let link = NotificationHistory.link(entry) { OpenLinkButton(url: link) }
            if entry.image != nil {
                NotificationPicture(entry: entry, size: Theme.Size.rowPicture)
            }
        }
        .padding(.horizontal, Theme.Space.large)
        .padding(.vertical, Theme.Space.tight)
        .background {
            if featured {
                Color.clear.glassSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// To the Mac clipboard only, as in the panel: the code came from the phone and goes no further.
    private func copy(_ code: String) {
        Task {
            await ClipboardWatcher.shared.restore(code)
            copied = true
            try? await Task.sleep(for: .milliseconds(1200))
            copied = false
        }
    }
}
