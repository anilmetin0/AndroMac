// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import SwiftUI
import WidgetKit

@main
struct AndroMacWidgets: WidgetBundle {
    var body: some Widget { PhonesWidget() }
}

/// The phones' batteries on the desktop and in Notification Center, as Apple's Batteries widget
/// draws them. The app reloads it on a change; in between only the times count on by themselves.
struct PhonesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: PhoneSnapshot.widgetKind, provider: Provider()) { entry in
            // The system takes this background away where its own glass or tint goes behind the widget.
            PhonesView(entry: entry).containerBackground(.background, for: .widget)
                .widgetURL(PhoneSnapshot.Page.phone.url)
        }
        .configurationDisplayName("Phone Battery")
        .description("Your phone’s battery, and shortcuts to its pages")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct PhonesEntry: TimelineEntry {
    var date = Date()
    let phones: [PhoneSnapshot.Phone]
    var news = false
}

struct Provider: TimelineProvider {
    private static var sample: PhonesEntry {
        PhonesEntry(phones: [.init(id: "sample", name: "Pixel 11", level: 78, charging: true, connected: true,
                                   fullAt: Date().addingTimeInterval(31 * 60))])
    }

    private static var now: PhonesEntry {
        let snapshot = PhoneSnapshot.read()
        return PhonesEntry(phones: snapshot?.phones ?? [], news: snapshot?.news ?? false)
    }

    func placeholder(in context: Context) -> PhonesEntry { Self.sample }

    func getSnapshot(in context: Context, completion: @escaping (PhonesEntry) -> Void) {
        let now = Self.now
        completion(now.phones.isEmpty && context.isPreview ? Self.sample : now)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PhonesEntry>) -> Void) {
        let now = Self.now
        // Once more when a phone should be full: a passed estimate would count up again.
        let full = now.phones.compactMap(\.fullAt).filter { $0 > now.date }.sorted()
        completion(Timeline(entries: [now] + full.map { PhonesEntry(date: $0, phones: now.phones, news: now.news) }, policy: .never))
    }
}

struct PhonesView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PhonesEntry

    var body: some View {
        if entry.phones.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "smartphone").font(.title).foregroundStyle(.secondary).widgetAccentable()
                Text("Open AndroMac to pair a phone")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        } else {
            switch family {
            case .systemSmall: SmallView(entry: entry)
            case .systemMedium: MediumView(entry: entry)
            default: LargeView(entry: entry)
            }
        }
    }
}

private extension PhonesEntry {
    /// As many as fit; with more, the connected ones come first.
    var shown: [PhoneSnapshot.Phone] {
        phones.count > 4 ? Array((phones.filter(\.connected) + phones.filter { !$0.connected }).prefix(4)) : phones
    }
}

/// The connected phones, or the one that was here last.
struct SmallView: View {
    let entry: PhonesEntry

    var body: some View {
        let here = entry.shown.filter(\.connected)
        if here.count > 2 {
            Grid(horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow { ForEach(here.prefix(2)) { cell($0) } }
                GridRow { ForEach(here.dropFirst(2)) { cell($0) } }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if here.count == 2 {
            VStack(spacing: 12) { ForEach(here) { PhoneRow(phone: $0, now: entry.date, wide: false) } }
                .frame(maxHeight: .infinity)
        } else if let phone = here.first ?? entry.phones.max(by: { ($0.lastSeen ?? .distantPast) < ($1.lastSeen ?? .distantPast) }) {
            Hero(phone: phone, now: entry.date)
        }
    }

    private func cell(_ phone: PhoneSnapshot.Phone) -> some View {
        VStack(spacing: 2) {
            Ring(phone: phone, size: 44)
            Level(phone: phone).font(.callout.weight(.medium))
        }
        .frame(maxWidth: .infinity)
        .accessibilityRepresentation { PhoneRow(phone: phone, now: entry.date, wide: true) }      // with the name
    }
}

struct MediumView: View {
    let entry: PhonesEntry

    var body: some View {
        if entry.phones.count > 2 {
            HStack(alignment: .top, spacing: 8) {
                ForEach(entry.shown) { phone in
                    VStack(spacing: 4) {
                        Ring(phone: phone, size: 56).padding(.bottom, 4)
                        Level(phone: phone).font(.title3.weight(.medium)).frame(height: 18)
                        Text(phone.name).font(.subheadline).foregroundStyle(.secondary)
                            .lineLimit(3).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
        } else {
            HStack(spacing: 16) {
                Group {
                    if entry.phones.count == 1 {
                        Hero(phone: entry.phones[0], now: entry.date)
                    } else {
                        VStack(spacing: 12) { ForEach(entry.phones) { PhoneRow(phone: $0, now: entry.date, wide: false) } }
                    }
                }
                .frame(maxWidth: .infinity)
                Shortcuts(news: entry.news, wide: false).frame(width: 160)
            }
        }
    }
}

struct LargeView: View {
    let entry: PhonesEntry

    var body: some View {
        VStack(spacing: 16) {
            if entry.phones.count == 1, let phone = entry.phones.first {
                HStack(spacing: 20) {
                    Ring(phone: phone, size: 128)
                    VStack(alignment: .leading, spacing: 2) {
                        Level(phone: phone, away: .title2).font(.system(size: 40, weight: .medium))
                        Text(phone.name).font(.title3).lineLimit(2)
                        Status(phone: phone, now: entry.date).font(.callout)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
                .frame(maxHeight: .infinity)
                Shortcuts(news: entry.news, wide: false).frame(height: 136)
            } else {
                VStack(spacing: 0) {
                    ForEach(entry.shown) { PhoneRow(phone: $0, now: entry.date, wide: true, size: entry.phones.count > 3 ? 44 : 60).frame(maxHeight: .infinity) }
                }
                Shortcuts(news: entry.news, wide: true).frame(height: 80)
            }
        }
    }
}

/// One phone by itself.
private struct Hero: View {
    let phone: PhoneSnapshot.Phone
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Ring(phone: phone, size: 56)
            Spacer(minLength: 4)
            Level(phone: phone).font(.title.weight(.medium))
            Text(phone.name).font(.subheadline).lineLimit(1)
            Status(phone: phone, now: now).font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// One of several phones. The wide one has the level at its end.
private struct PhoneRow: View {
    let phone: PhoneSnapshot.Phone
    let now: Date
    let wide: Bool
    var size: CGFloat = 44

    var body: some View {
        HStack(spacing: 10) {
            Ring(phone: phone, size: size)
            VStack(alignment: .leading, spacing: 1) {
                if !wide { Level(phone: phone).font(.title3.weight(.medium)) }
                Text(phone.name).font(wide ? .body : .subheadline).lineLimit(wide ? 1 : 2)
                if wide { Status(phone: phone, now: now).font(.subheadline) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if wide { Level(phone: phone).font(.title2.weight(.medium)) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// When it will be full, or when it was last here. Both count on without a reload.
private struct Status: View {
    let phone: PhoneSnapshot.Phone
    let now: Date

    var body: some View {
        Group {
            if let full = phone.fullAt, full > now {
                // The minutes go first when the line has no room for them.
                ViewThatFits(in: .horizontal) {
                    Text("Full in \(Self.left(until: full, fields: 2))")
                    Text("Full in \(Self.left(until: full, fields: 1))")
                }
            } else if !phone.connected, let seen = phone.lastSeen {
                Self.ago(seen)
            }
        }
        .foregroundStyle(.secondary).lineLimit(1)
    }

    private static func left(until date: Date, fields: Int) -> Text {
        if #available(macOS 15, *) {
            Text(.currentDate, format: .offset(to: date, allowedFields: [.hour, .minute], maxFieldCount: fields, sign: .never))
        } else {
            Text(date, style: .relative)
        }
    }

    private static func ago(_ date: Date) -> Text {
        if #available(macOS 15, *) {
            Text(.currentDate, format: .reference(to: date, maxFieldCount: 1))
        } else {
            Text(date, format: .dateTime.day().month().hour().minute())
        }
    }
}

/// The four pages of the window.
private struct Shortcuts: View {
    let news: Bool
    let wide: Bool

    var body: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                Shortcut(page: .messages, symbol: "message.fill", title: "Messages", wide: wide)
                Shortcut(page: .notifications, symbol: news ? "bell.badge.fill" : "bell.fill",
                         title: "Notifications", wide: wide, badge: news)
                    .accessibilityLabel(news ? "New notifications" : "Notifications")
            }
            GridRow {
                Shortcut(page: .clipboard, symbol: "list.clipboard.fill", title: "Clipboard", wide: wide)
                Shortcut(page: .apps, symbol: "square.grid.2x2.fill", title: "Apps", wide: wide)
            }
        }
    }
}

/// Opens one of the window's pages.
private struct Shortcut: View {
    @Environment(\.widgetRenderingMode) private var mode
    let page: PhoneSnapshot.Page
    let symbol: String
    let title: LocalizedStringKey
    let wide: Bool
    var badge = false

    var body: some View {
        let tint = mode == .fullColor ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary)
        let layout = wide ? AnyLayout(HStackLayout(spacing: 6)) : AnyLayout(VStackLayout(spacing: 4))
        Link(destination: page.url) {
            layout {
                Image(systemName: symbol).font(wide ? .body : .title3).frame(width: 24, height: 20)
                    .symbolRenderingMode(badge ? .palette : .monochrome)
                    .foregroundStyle(badge && mode == .fullColor ? AnyShapeStyle(.red) : tint, tint)
                    .widgetAccentable()
                Text(title).font(.subheadline).foregroundStyle(Color.primary).lineLimit(1)
            }
            .padding(.horizontal, wide ? 8 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: wide ? .leading : .center)
            .background(.fill.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

private struct Level: View {
    let phone: PhoneSnapshot.Phone
    var away = Font.body

    var body: some View {
        if let level = phone.level {
            Text(Double(level) / 100, format: .percent.precision(.fractionLength(0)))
                .contentTransition(.numericText(value: Double(level)))
                .foregroundStyle(phone.connected ? .primary : .secondary)      // what it had last
        } else {
            Text(phone.connected ? "Connected" : "Offline").foregroundStyle(.secondary).font(away)
        }
    }
}

/// The level as a ring around the phone, with a bolt in the gap at its top while charging.
private struct Ring: View {
    @Environment(\.widgetRenderingMode) private var mode
    let phone: PhoneSnapshot.Phone
    let size: CGFloat

    var body: some View {
        let width = size / 9
        // A real gap, not a patch behind the bolt: on the system's glass the patch would be a white blot.
        let gap = phone.charging ? (width * 1.8) / (.pi * (size - width)) : 0
        let level = Double(phone.level ?? 0) / 100
        let line = StrokeStyle(lineWidth: width, lineCap: .round)
        ZStack {
            Circle().trim(from: gap, to: 1 - gap).stroke(.quaternary, style: line)
                .rotationEffect(.degrees(-90))
            Circle().trim(from: gap, to: gap + (1 - 2 * gap) * level).stroke(color, style: line)
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            Image(systemName: "smartphone").font(.system(size: size * 0.4))
                .foregroundStyle(phone.connected ? .primary : .secondary)
        }
        .padding(width / 2)
        .overlay(alignment: .top) {
            if phone.charging {
                Image(systemName: "bolt.fill").font(.system(size: width * 1.7)).foregroundStyle(color)
                    .frame(height: width).widgetAccentable()
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("charging")
        .accessibilityHidden(!phone.charging)
    }

    /// Tinted and faded widgets keep only the brightness, and there green is a dull grey.
    private var color: Color {
        guard mode == .fullColor else { return .primary }
        return (phone.level ?? 0) <= 20 && !phone.charging ? .red : .green
    }
}
