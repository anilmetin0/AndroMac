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
                            HistoryRow(entry: entry) { remove(entry) }
                                // The row's own top and leading room holds the × (HistoryRow.closeRoom).
                                .listRowInsets(EdgeInsets(
                                    top: 0, leading: 0,
                                    bottom: Theme.Space.tight, trailing: Theme.Space.small
                                ))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                // The system's own swipe: Clear is uncovered, a full swipe clears.
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    // Grey, as Notification Center's: clearing is not a deletion on the phone.
                                    Button("Clear") { remove(entry) }.tint(.gray)
                                }
                                .contextMenu { NotificationAppMenu(entry: entry) { remove(entry) } }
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

    private func remove(_ entry: NotificationHistory.Entry) {
        withAnimation(.snappy(duration: 0.25)) { history.remove(id: entry.id) }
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

/// A notification as Notification Center draws one: its own glass card, the icon, then app and
/// time on one line over the title and text, the code to copy and the picture at the trailing
/// edge, and × on the card's corner under the pointer. The newest with a code is tinted.
struct HistoryRow: View {
    let entry: NotificationHistory.Entry
    let onClear: () -> Void
    @State private var copied = false
    @State private var hovered = false
    /// A long notification shows its first lines until opened, as Notification Center folds one.
    @State private var expanded = false
    /// Half the × button: how far it reaches past the card's corner.
    static let closeRoom: CGFloat = 10

    private var code: String? { VerificationCode.find(in: entry.title + " " + entry.text) }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.medium) {
            AppIcon(pkg: entry.pkg, fallback: entry.app, size: Theme.Size.rowIcon)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                // The time on the card's corner whatever sits under it, as in Notification Center.
                HStack(spacing: Theme.Space.tight) {
                    Text(entry.app).lineLimit(1)
                    Spacer(minLength: Theme.Space.small)
                    RelativeTime(date: entry.date).fixedSize()
                }
                .font(Theme.Font.caption)
                .foregroundStyle(.secondary)
                HStack(alignment: .center, spacing: Theme.Space.medium) {
                VStack(alignment: .leading, spacing: Theme.Space.hair) {
                if !entry.title.isEmpty {
                    Text(entry.title).font(.headline).lineLimit(2)
                }
                // Tidied here too, for entries saved before the Mac trimmed on arrival.
                if !entry.text.isEmpty {
                    Text(NotificationMirror.tidy(entry.text))
                        .font(.body)
                        .lineLimit(expanded ? nil : Self.foldedLines)
                        .textSelection(.enabled)
                    if Self.isLong(entry) {
                        Button(expanded ? "Show less" : "Show more") {
                            withAnimation(.snappy(duration: 0.25)) { expanded.toggle() }
                        }
                        .buttonStyle(.link)
                        .font(Theme.Font.label)
                    }
                }
                // Opened, the picture is shown whole under the text, as large as the card allows.
                if expanded, entry.image != nil {
                    NotificationPicture(entry: entry, size: Theme.Size.rowPicture * 6, fit: true)
                        .padding(.top, Theme.Space.small)
                        .transition(.opacity)
                }
                // Only while the phone still has the notification: a dead button is just grey.
                if !entry.buttons.isEmpty, NotificationHistory.shared.activeIDs.contains(entry.id) {
                    NotificationActions(entry: entry, inline: true)
                        .padding(.top, Theme.Space.tight)
                }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let code { CodeCopyPill(code: code, copied: copied, wide: true) { copy(code) } }
                else if let link = NotificationHistory.link(entry) { OpenLinkButton(url: link) }
                if entry.image != nil, !expanded {
                    NotificationPicture(entry: entry, size: Theme.Size.rowPicture)
                        .contentShape(Rectangle())
                        .onTapGesture { withAnimation(.snappy(duration: 0.25)) { expanded = true } }
                        .help("Show the picture")
                }
                }
            }
        }
        .padding(.horizontal, Theme.Space.large)
        .padding(.vertical, Theme.Space.medium)
        .background {
            Color.clear.glassSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous),
                                     tint: nil)
        }
        // Room for the × to sit over the card's corner: the list clips each row at its own
        // bounds, and a button reaching past them lost its top half.
        .padding(.top, Self.closeRoom)
        .padding(.leading, Self.closeRoom)
        .overlay(alignment: .topLeading) {
            if hovered {
                Button(action: onClear) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(.regularMaterial))
                        .overlay(Circle().strokeBorder(.separator, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .help("Clear")
                .accessibilityLabel("Clear")
                .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.12), value: hovered)
        .accessibilityElement(children: .contain)
    }

    private static let foldedLines = 4

    /// More than the folded lines hold: a rough count, by length and by line breaks.
    private static func isLong(_ entry: NotificationHistory.Entry) -> Bool {
        let text = NotificationMirror.tidy(entry.text)
        return text.count > 280 || text.filter(\.isNewline).count >= foldedLines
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
