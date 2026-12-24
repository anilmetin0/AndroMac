// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

// MARK: - Notifications

/// A day's name over its rows. A row itself: as a section header it stuck under the toolbar with a
/// background and a hard line of its own.
struct DayHeading: View {
    let day: Date
    let open: Bool
    /// Asked first when the day is all there is, as the toolbar's Clear does.
    var question: LocalizedStringKey?
    let onFold: () -> Void
    let onClear: () -> Void
    @State private var asking = false

    var body: some View {
        let title = HistoryList.heading(day)
        HStack(spacing: Theme.Space.small) {
            Text(title)
                .font(Theme.Font.body.weight(.semibold))
                .foregroundStyle(Theme.detail)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            FoldAndClear(open: open, clearLabel: String(localized: "Clear everything from \(title)"), onFold: onFold) {
                if question == nil { onClear() } else { asking = true }
            }
        }
            .padding(EdgeInsets(top: Theme.Space.medium, leading: Theme.pageInset + Theme.Space.tight,
                                bottom: Theme.Space.tight, trailing: Theme.pageInset))
            .confirmationDialog(question ?? "", isPresented: $asking) { Button("Clear", role: .destructive, action: onClear) }
    }
}

/// The cards of a history page. A `List` hosts and measures each row by itself, which held up the
/// change to this page for a fifth of a second.
struct CardColumn<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) { content }
                .padding(.bottom, Theme.pageInset)
        }
    }
}

struct HistoryList: View {

    @ObservedObject private var history = NotificationHistory.shared
    /// The window's search field, which belongs to the window rather than to the page.
    @Binding var query: String
    @State private var highlighted: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState
    /// The app the list is narrowed to; nil is every app.
    @State private var app: String?
    /// The days folded with Show Less.
    @State private var folded: Set<Date> = []

    /// The apps in the history, in the order they last sent something.
    private var apps: [String] {
        var seen: [String] = []
        for entry in history.entries where !seen.contains(entry.app) {
            seen.append(entry.app)
            if seen.count == 6 { break }
        }
        // The chosen one keeps its chip when newer apps push it out of the six.
        if let app, !seen.contains(app), history.entries.contains(where: { $0.app == app }) { seen.append(app) }
        return seen
    }

    var body: some View {
        let options = apps
        let matches = history.matching(query, app: app.flatMap { options.contains($0) ? $0 : nil })
        Group {
            // Straight under the toolbar, so it scrolls beneath it like any Mac list.
            ScrollViewReader { proxy in
                CardColumn {
                    ForEach(historyDays(matches, date: \.date), id: \.day) { group in
                        let open = !folded.contains(group.day) || !query.isEmpty || history.reveal != nil
                        DayHeading(day: group.day, open: open, question: group.entries.count == history.entries.count ? "Clear the notification history?" : nil) {
                            withAnimation(reduceMotion ? nil : Theme.Motion.unfold) { folded.formSymmetricDifference([group.day]) }
                        } onClear: {
                            withAnimation(reduceMotion ? nil : Theme.Motion.unfold) { history.remove(ids: Set(group.entries.map(\.id))) }
                        }
                        ForEach(open ? group.entries : [], id: \.self) { entry in
                            HistoryRow(entry: entry, showActions: !entry.buttons.isEmpty, selected: highlighted == entry.id)
                                // The panel's swipe, so Clear looks and moves the same in both places.
                                .swipeToRemove(pointer: false, room: HistoryRow.room) { Self.remove(entry) }
                                .contextMenu { NotificationAppMenu(entry: entry) { Self.remove(entry) } }
                                .transition(.row())
                        }
                    }
                }
                .softScrollEdges()
                .pageBar { if options.count > 1 { chips(options) } }
                .emptyState(
                    matches.isEmpty,
                    symbol: history.entries.isEmpty ? "bell.slash" : "magnifyingglass",
                    message: history.entries.isEmpty
                        ? String(localized: "Notifications from your phone appear here.")
                        : String(localized: "No notifications match your search.")
                )
                .onChange(of: history.reveal?.token, initial: true) {
                    guard history.reveal != nil else { return }
                    folded = []
                    query = ""
                    app = nil
                    highlighted = nil
                }
                // Wait for both the disk load and the unfiltered List to commit before scrolling.
                .task(id: query.isEmpty && app == nil && (history.loaded || DemoMode.isOn) ? history.reveal?.token : nil) {
                    guard query.isEmpty, app == nil, history.loaded || DemoMode.isOn,
                          let request = history.reveal else { return }
                    defer {
                        if history.reveal?.token == request.token { history.reveal = nil }
                    }
                    guard let target = matches.first(where: { $0.matchesBanner(id: request.id, peer: request.peer) }) else { return }
                    proxy.scrollTo(target, anchor: .center)
                    highlighted = target.id
                    try? await Task.sleep(for: .seconds(1.4))
                    guard history.reveal?.token == request.token else { return }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) { highlighted = nil }
                }
            }
        }
        // Seen while the window is in front; behind another app the sidebar goes on counting.
        // Its last notification is gone: All is the marked chip again.
        .onChange(of: options) { _, now in if let app, !now.contains(app) { self.app = nil } }
        .onChange(of: activeState == .inactive ? -1 : history.unseen, initial: true) {
            if activeState != .inactive { history.markSeen() }
        }
        .onDisappear { history.endSearch() }
        // A count says something only while a search narrows the list.
        .onAppear { history.prune() }
        .navigationSubtitle(query.isEmpty ? Text(verbatim: "") : Text("\(matches.count) / \(history.entries.count)"))
    }

    fileprivate static func remove(_ entry: NotificationHistory.Entry) {
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : Theme.Motion.unfold) { NotificationHistory.shared.remove(ids: [entry.id]) }
    }

    /// Filters stay in the content layer below the window toolbar.
    private func chips(_ apps: [String]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Space.small) {
                chip(String(localized: "All"), selected: app == nil) { app = nil }
                ForEach(apps, id: \.self) { name in
                    chip(name, selected: app == name) { app = name }
                }
            }
            .padding(.horizontal, Theme.pageInset)
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .padding(.top, Theme.Space.small)
        .padding(.bottom, Theme.Space.tight)
    }

    private static let chipLabelWidth: CGFloat = 130

    @ViewBuilder
    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(Theme.Font.label.weight(.medium))
                .lineLimit(1)
                .frame(maxWidth: Self.chipLabelWidth, minHeight: Theme.Size.sectionTitle)
                .padding(.horizontal, Theme.Space.medium)
                .background(selected ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.primary.opacity(0.06)), in: Capsule())
                .overlay { if selected { Capsule().strokeBorder(.tint) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .help(Text(verbatim: title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    static func heading(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return String(localized: "Today") }
        if calendar.isDateInYesterday(day) { return String(localized: "Yesterday") }
        return day.formatted(date: .complete, time: .omitted)
    }
}

/// A notification as Notification Center draws one: a flat card, the icon, then app and
/// time on one line over the title and text, the code to copy and the picture at the trailing
/// edge, and × on the card's corner under the pointer. The newest with a code is tinted.
struct HistoryRow: View {
    let entry: NotificationHistory.Entry
    let showActions: Bool
    let selected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copied = false
    @State private var hovered = false
    /// A long notification shows its first lines until opened, as Notification Center folds one.
    @State private var expanded = false
    /// Half the × button: how far it reaches past the card's corner.
    static let closeRoom = Theme.Space.small
    /// The row starts at the pane's edge, so that a swiped card can leave under it.
    static let room = EdgeInsets(top: closeRoom, leading: Theme.pageInset, bottom: 0, trailing: Theme.pageInset)

    private var code: String? { VerificationCode.find(title: entry.title, text: entry.text) }
    /// The room for an opened picture. An avatar or a logo stays a thumbnail: blown up it is a blur.
    private var largePicture: CGSize? {
        NotificationPicture.largeSize(entry, fitting: CGSize(width: Theme.Size.rowPicture * 8, height: Theme.Size.rowPicture * 6))
    }

    private func toggle() {
        withAnimation(reduceMotion ? nil : Theme.Motion.unfold) { expanded.toggle() }
    }

    var body: some View {
        let text = NotificationText.tidy(entry.text)
        let large = largePicture
        let foldable = large != nil || NotificationText.isLong(text, foldedLines: Self.foldedLines)
        HStack(alignment: .top, spacing: Theme.Space.medium) {
            AppIcon(pkg: entry.pkg, fallback: entry.app, size: Theme.Size.rowIcon)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                // The time on the card's corner whatever sits under it, as in Notification Center.
                HStack(spacing: Theme.Space.tight) {
                    Text(entry.app).lineLimit(1)
                    Spacer(minLength: Theme.Space.small)
                    RelativeTime(date: entry.date).fixedSize()
                    // Notification Center's own way to the rest: an arrow at the card's corner.
                    if foldable {
                        Button(action: toggle) {
                            Image(systemName: "chevron.down")
                                .font(Theme.Font.caption.weight(.semibold))
                                .rotationEffect(.degrees(expanded ? 180 : 0))
                                .frame(width: Theme.Size.capsule, height: Theme.Size.capsule)
                                .contentShape(Circle())
                                .hoverCircle()
                        }
                        .buttonStyle(.plain)
                        .help(expanded ? "Show less" : "Show more")
                        .accessibilityLabel(expanded ? Text("Show less") : Text("Show more"))
                        .padding(.vertical, -3)
                    }
                }
                .font(Theme.Font.label)
                .foregroundStyle(Theme.detail)
                HStack(alignment: .center, spacing: Theme.Space.medium) {
                VStack(alignment: .leading, spacing: Theme.Space.hair) {
                if !entry.title.isEmpty {
                    Text(entry.title).font(.headline).lineLimit(2)
                }
                // Tidied here too, for entries saved before the Mac trimmed on arrival.
                if !entry.text.isEmpty {
                    Text(text)
                        .font(.body)
                        .lineLimit(expanded ? nil : Self.foldedLines)
                        .textSelection(.enabled)
                        // Folded, a click on the text opens the card like one beside it.
                        .allowsHitTesting(expanded || !foldable)
                }
                // Opened, the picture is shown whole under the text, as large as the card allows.
                if expanded, let large {
                    NotificationPicture(entry: entry, size: max(large.width, large.height), box: large)
                        .modifier(PictureHandle(entry: entry))
                        .padding(.top, Theme.Space.small)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing)))
                }
                if showActions { NotificationActions(entry: entry) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let code { CodeCopyPill(code: code, copied: copied, wide: true) { copy(code) } }
                else if let link = NotificationHistory.link(entry) { OpenLinkButton(url: link) }
                if entry.image != nil, large == nil {
                    NotificationPicture(entry: entry, size: Theme.Size.rowPicture)
                } else if entry.image != nil, !expanded {
                    Button(action: toggle) {
                        NotificationPicture(entry: entry, size: Theme.Size.rowPicture)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Show the picture"))
                    .help("Show the picture")
                }
                }
            }
        }
        .padding(.horizontal, Theme.Space.large)
        .padding(.vertical, Theme.Space.medium)
        .background {
            Color.clear.contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
        }
        .contentShape(Rectangle())
        // Opened, everything but the text, which can be selected, folds it again.
        .gesture(TapGesture().onEnded(toggle), including: foldable ? .all : .subviews)
        .overlay {
            if selected {
                // The card a banner led to lights up for a moment.
                RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
                    .fill(.tint.opacity(0.16))
                    .allowsHitTesting(false)
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        // The panel's own ×, on the card's rounded corner as Notification Center puts it: the
        // overlay sits on the card, not on the room around it, whose corner is off the card.
        .overlay(alignment: .topLeading) {
            if hovered {
                ClearCorner(all: false) { HistoryList.remove(entry) }
                    .offset(ClearCorner.corner)
                    .transition(.opacity)
            }
        }
        // The gap to the card above, which the × reaches into.
        .padding(Self.room)
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovered)
        .accessibilityElement(children: .contain)
    }

    private static let foldedLines = 4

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
