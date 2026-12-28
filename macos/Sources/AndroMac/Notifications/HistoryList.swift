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
    /// Asked first when the day is all there is, as the toolbar's Clear does.
    var question: LocalizedStringKey?
    /// Or somebody else asks, and `onClear` is not used.
    var asks: (() -> Void)?
    let onClear: () -> Void
    @State private var asking = false

    var body: some View {
        let title = HistoryList.heading(day)
        HStack(spacing: Theme.Space.small) {
            HeadingText(Text(title))
            Spacer(minLength: 0)
            ClearCorner(all: true, pinned: .trailing, opensOver: true) { if let asks { asks() } else if question == nil { onClear() } else { asking = true } }
                .accessibilityLabel(String(localized: "Clear all from \(title)"))
                // The pill's own edge on the cards' edge below it.
                .padding(.trailing, -ClearCorner.reach)
        }
            .padding(EdgeInsets(top: Theme.Space.medium, leading: Theme.pageInset + Theme.Space.tight,
                                bottom: Theme.Space.tight, trailing: Theme.pageInset))
            .confirmationDialog(question ?? "", isPresented: $asking) { Button("Clear", role: .destructive, action: onClear) }
    }
}

private struct HeadingText: View {
    let text: Text
    init(_ text: Text) { self.text = text }
    var body: some View {
        text.font(Theme.Font.body.weight(.semibold)).foregroundStyle(Theme.detail).accessibilityAddTraits(.isHeader)
    }
}

/// A heading over cards that are not a day's, with nothing to fold or clear.
private struct PageHeading: View {
    let title: LocalizedStringKey
    init(_ title: LocalizedStringKey) { self.title = title }
    var body: some View {
        HeadingText(Text(title))
            .padding(EdgeInsets(top: Theme.Space.medium, leading: Theme.pageInset + Theme.Space.tight,
                                bottom: Theme.Space.tight, trailing: Theme.pageInset))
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
    @ObservedObject private var summaries = NotificationSummaries.shared
    /// The window's search field, which belongs to the window rather than to the page.
    @Binding var query: String
    @State private var highlighted: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appearsActive) private var active
    /// The app the list is narrowed to; nil is every app. The window's too: Clear waits while it hides some.
    @Binding var app: String?
    /// The stacks opened with a click, as in the panel. A closed one shows its newest card.
    @State private var openStacks: Set<String> = []
    @State private var leaving: Set<String> = []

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
        // Under way, not past: above the days, as they sit at the top of a phone's own notifications.
        let live = query.isEmpty ? LiveActivities.shared.items.filter { app == nil || $0.activity.app == app } : []
        Group {
            // Straight under the toolbar, so it scrolls beneath it like any Mac list.
            ScrollViewReader { proxy in
                CardColumn {
                    if !live.isEmpty {
                        PageHeading("Live Activities").transition(.opacity)
                        ForEach(live) { item in
                            LiveCard(item: item)
                                .padding(.horizontal, Theme.Space.large)
                                .padding(.vertical, Theme.Space.medium)
                                .contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
                                .padding(HistoryRow.room)
                                .transition(.row())
                        }
                    }
                    ForEach(historyDays(matches, date: \.date), id: \.day) { group in
                        // Narrowed to one app or to a search, every card stands on its own.
                        let stacks = query.isEmpty && app == nil ? NotificationHistory.stacks(group.entries) : group.entries.map { .init(entries: [$0]) }
                        DayHeading(day: group.day, question: group.entries.count == history.entries.count ? "Clear the notification history?" : nil) {
                            clear(group.entries, rows: stacks.count)
                        }
                        ForEach(NotificationHistory.StackRow.list(stacks, open: isOpen)) { row in
                            let stack = row.stack
                            if let index = row.index {
                                let entry = stack.entries[index], open = isOpen(stack)
                                let under = open ? 0 : stack.entries.count - 1
                                HistoryRow(entry: entry, stack: stack, selected: highlighted == entry.id, stacked: under, summary: under > 0 ? summaries.text(stack) : nil,
                                           onRemove: { under > 0 ? clear(stack.entries) : clear([entry], from: open ? stack : nil) },
                                           onOpenStack: { set(stack, open: true) })
                                    .equatable()
                                    .task(id: under > 0 ? summaries.wanted(stack) : nil) { if under > 0 { await summaries.make(stack) } }
                                    // An opened stack reads as one group with its title.
                                    .padding(.bottom, open && entry.id == stack.id ? Theme.Space.small : 0)
                                    .zIndex(-Double(index))
                                    .modifier(Leaving(on: leaving.contains(entry.id), delay: leaving.count > 1 ? Double(min(row.place + index, 8)) * Leaving.step : 0))
                                    .transition(index == 0 ? .top(new: entry.date.timeIntervalSinceNow > -3) : .stacked(from: 64))
                            } else {
                                StackTitle(app: stack.top.app) { set(stack, open: false) } onClear: { clear(stack.entries, rows: stack.entries.count) }
                                    .padding(EdgeInsets(top: Theme.Space.large, leading: Theme.pageInset + Theme.Space.tight, bottom: 0, trailing: Theme.pageInset))
                                    .transition(.opacity)
                            }
                        }
                    }
                }
                .animation(reduceMotion ? nil : Theme.Motion.unfold, value: live.map(\.id))
                .softScrollEdges()
                .pageBar { if options.count > 1 { chips(options) } }
                .emptyState(
                    matches.isEmpty && live.isEmpty,
                    symbol: history.entries.isEmpty ? "bell.slash" : "magnifyingglass",
                    message: history.entries.isEmpty
                        ? String(localized: "Notifications from your phone appear here.")
                        : String(localized: "No notifications match your search.")
                )
                .onChange(of: history.reveal?.token, initial: true) {
                    guard history.reveal != nil else { return }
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
                    // Out of a closed stack first; the scroll needs the row to be there.
                    if let stack = NotificationHistory.stacks(matches).first(where: { $0.entries.contains(target) }), stack.top != target {
                        openStacks.formUnion(stack.ids)
                        try? await Task.sleep(for: .milliseconds(50))
                    }
                    proxy.scrollTo(target.id, anchor: .center)
                    highlighted = target.id
                    try? await Task.sleep(for: .seconds(1.4))
                    guard history.reveal?.token == request.token else { return }
                    withAnimation(reduceMotion ? nil : Theme.Motion.fade) { highlighted = nil }
                }
            }
        }
        // Seen while the window is in front; behind another app the sidebar goes on counting.
        // Its last notification is gone: All is the marked chip again.
        .onChange(of: options) { _, now in if let app, !now.contains(app) { self.app = nil } }
        .onChange(of: active ? history.unseen : -1, initial: true) {
            if active { history.markSeen() }
        }
        .onDisappear { history.endSearch() }
        // A count says something only while a search narrows the list.
        .onAppear { history.prune() }
        .navigationSubtitle(query.isEmpty ? Text(verbatim: "") : Text("\(matches.count) / \(history.entries.count)"))
    }

    private func isOpen(_ stack: NotificationHistory.Stack) -> Bool { stack.entries.count > 1 && stack.entries.contains { openStacks.contains($0.id) } }

    private func set(_ stack: NotificationHistory.Stack, open: Bool) {
        withAnimation(reduceMotion ? nil : Theme.Motion.unfold) {
            if open { openStacks.formUnion(stack.ids) } else { openStacks.subtract(stack.ids) }
        }
    }

    /// `rows`: how many cards are seen to go; a closed stack is one.
    private func clear(_ entries: [NotificationHistory.Entry], from stack: NotificationHistory.Stack? = nil, rows: Int = 1) {
        $leaving.leave(Set(entries.map(\.id)), rows: rows, still: reduceMotion) {
            // The rest of an open stack stays open.
            if let stack { openStacks.formUnion(stack.ids) }
            openStacks.subtract(entries.map(\.id))
            history.remove(ids: Set(entries.map(\.id)))
        }
    }

    private func chips(_ apps: [String]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Space.small) {
                chip(String(localized: "All"), selected: app == nil) { app = nil }
                ForEach(apps, id: \.self) { name in
                    chip(name, selected: app == name) { app = name }
                }
            }
            .glassGroup()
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
        let label = Text(verbatim: title)
            .font(Theme.Font.label.weight(.medium))
            .lineLimit(1)
            .frame(maxWidth: Self.chipLabelWidth)
        Group {
            if #available(macOS 26.1, *) {
                Button(action: action) { label.padding(.horizontal, Theme.Space.tight) }
                    .buttonStyle(.glass(selected ? .regular.tint(Color.accentColor.opacity(0.35)) : .regular))
                    .buttonBorderShape(.capsule)
                    // Tinted glass loses its colour in a window behind others.
                    .overlay { if selected { Capsule().strokeBorder(.tint).allowsHitTesting(false) } }
            } else {
                Button(action: action) {
                    label
                        .frame(minHeight: Theme.Size.sectionTitle)
                        .padding(.horizontal, Theme.Space.medium)
                        .background(selected ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.primary.opacity(0.06)), in: Capsule())
                        .overlay { if selected { Capsule().strokeBorder(.tint) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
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
struct HistoryRow: View, Equatable {
    /// Closures cannot be compared, and with them every card on the page was built again for each
    /// change beside it. What they were made for can: a stack that kept its ends and its size.
    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.entry == b.entry && a.selected == b.selected && a.stacked == b.stacked && a.summary == b.summary
            && a.stack.entries.count == b.stack.entries.count && a.stack.top.id == b.stack.top.id && a.stack.id == b.stack.id
    }

    let entry: NotificationHistory.Entry
    let stack: NotificationHistory.Stack
    let selected: Bool
    /// The cards under this one, while its stack is closed.
    var stacked = 0
    /// What they say together, in place of the newest one's words.
    var summary: String?
    let onRemove: () -> Void
    let onOpenStack: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copied = false
    @State private var hovered = false
    /// A long notification shows its first lines until opened, as Notification Center folds one.
    @State private var expanded = false
    /// Half the × button: how far it reaches past the card's corner.
    static let closeRoom = Theme.Space.small
    /// The row starts at the pane's edge, so that a swiped card can leave under it.
    static let room = EdgeInsets(top: closeRoom, leading: Theme.pageInset, bottom: 0, trailing: Theme.pageInset)
    private var room: EdgeInsets {
        var room = Self.room
        room.bottom = StackEdges.height(stacked)
        return room
    }

    private var code: String? { VerificationCode.find(title: entry.title, text: entry.text) }
    /// The room for an opened picture. An avatar or a logo stays a thumbnail: blown up it is a blur.
    private var largePicture: CGSize? {
        NotificationPicture.largeSize(entry, fitting: CGSize(width: Theme.Size.rowPicture * 8, height: Theme.Size.rowPicture * 6))
    }

    private func toggle() {
        if stacked > 0 { return onOpenStack() }
        withAnimation(reduceMotion ? nil : Theme.Motion.unfold) { expanded.toggle() }
    }

    var body: some View {
        let all = NotificationText.tidy(entry.allText)
        // Folded, a chat shows its newest messages.
        let text = expanded || entry.earlier == nil ? all
            : ((entry.earlier ?? []) + [entry.text]).suffix(Self.foldedLines).map(NotificationText.oneLine).joined(separator: "\n")
        let large = largePicture
        let link = NotificationHistory.link(entry)
        let foldable = stacked == 0 && (large != nil || NotificationText.isLong(all, foldedLines: Self.foldedLines))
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
                // The picture stays beside the title: in the middle of a long mail it hung in the air.
                HStack(alignment: expanded ? .top : .center, spacing: Theme.Space.medium) {
                VStack(alignment: .leading, spacing: Theme.Space.hair) {
                if let summary {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Space.small) {
                        Image(systemName: "text.alignleft").font(Theme.Font.label).foregroundStyle(Theme.detail).accessibilityHidden(true)
                        Text(verbatim: summary).font(.body).lineLimit(3)
                    }
                    .help("Summary by Apple Intelligence. Click to see the notifications.")
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(Text("Summary by Apple Intelligence. Click to see the notifications."))
                    .transition(.opacity)
                }
                if summary == nil, !entry.title.isEmpty {
                    Text(entry.title).font(.headline).lineLimit(2)
                }
                // Tidied here too, for entries saved before the Mac trimmed on arrival.
                if summary == nil, !entry.text.isEmpty {
                    LinkedText(text: text, linked: link != nil && (expanded || !foldable && stacked == 0))
                        .font(.body)
                        .lineLimit(expanded ? nil : Self.foldedLines)
                        .textSelection(.enabled)
                        // Folded, a click on the text opens the card like one beside it.
                        .allowsHitTesting(expanded || !foldable && stacked == 0)
                }
                // Opened, the picture is shown whole under the text, as large as the card allows.
                if expanded, let large {
                    NotificationPicture(entry: entry, size: max(large.width, large.height), box: large)
                        .modifier(PictureHandle(entry: entry))
                        .padding(.top, Theme.Space.small)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing)))
                }
                if stacked == 0, !entry.buttons.isEmpty || code == nil && link != nil {
                    HStack(spacing: Theme.Space.tight) {
                        if !entry.buttons.isEmpty { NotificationActions(entry: entry) }
                        if code == nil, let link {
                            OpenLinkButton(url: link).padding(.top, Theme.Space.tight)
                        }
                    }
                }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let code { CodeCopyPill(code: code, copied: copied, wide: true) { copy(code) } }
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
        .gesture(TapGesture().onEnded(toggle), including: foldable || stacked > 0 ? .all : .subviews)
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
                ClearCorner(all: stacked > 0, action: onRemove)
                    .transition(ClearCorner.pop)
                    .offset(ClearCorner.corner)
            }
        }
        .background { if stacked > 0 { StackEdges(count: stacked, radius: Theme.Radius.large).onTapGesture(perform: onOpenStack).transition(.opacity) } }
        // The gap to the card above, which the × reaches into, and the stack's edges below.
        .padding(room)
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovered)
        .animation(reduceMotion ? nil : Theme.Motion.move, value: summary)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Show all from \(entry.app)")) { if stacked > 0 { onOpenStack() } }
        // The panel's swipe, so Clear looks and moves the same in both places.
        .swipeToRemove(pointer: false, room: room, onRemove)
        .contextMenu { NotificationAppMenu(entry: entry, onClear: onRemove) }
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
