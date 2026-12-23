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
/// draws them. The app reloads it on a change, so it has no timeline of its own to run.
struct PhonesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: PhoneSnapshot.widgetKind, provider: Provider()) { entry in
            PhonesView(phones: entry.phones).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Phone Battery")
        .description("Your phone's battery and connection")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct PhonesEntry: TimelineEntry {
    var date = Date()
    let phones: [PhoneSnapshot.Phone]
}

struct Provider: TimelineProvider {
    private static let sample = [PhoneSnapshot.Phone(id: "sample", name: "Pixel 9", level: 78, charging: true, connected: true)]

    func placeholder(in context: Context) -> PhonesEntry { PhonesEntry(phones: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping (PhonesEntry) -> Void) {
        let phones = PhoneSnapshot.read()?.phones ?? []
        completion(PhonesEntry(phones: phones.isEmpty && context.isPreview ? Self.sample : phones))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PhonesEntry>) -> Void) {
        completion(Timeline(entries: [PhonesEntry(phones: PhoneSnapshot.read()?.phones ?? [])], policy: .never))
    }
}

struct PhonesView: View {
    @Environment(\.widgetFamily) private var family
    let phones: [PhoneSnapshot.Phone]

    var body: some View {
        if phones.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "smartphone").font(.title).foregroundStyle(.secondary)
                Text("Open AndroMac to pair a phone")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        } else if family == .systemSmall, let phone = phones.first(where: \.connected) ?? phones.first {
            VStack(alignment: .leading, spacing: 0) {
                Ring(phone: phone).frame(width: 58, height: 58)
                Spacer(minLength: 8)
                Level(phone: phone).font(.title.weight(.medium))
                Text(phone.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .top, spacing: 12) {
                ForEach(phones.prefix(4)) { phone in
                    VStack(spacing: 6) {
                        Ring(phone: phone).frame(width: 58, height: 58)
                        Level(phone: phone).font(.title3.weight(.medium))
                        Text(phone.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

private struct Level: View {
    let phone: PhoneSnapshot.Phone
    var body: some View {
        if let level = phone.level {
            Text(Double(level) / 100, format: .percent.precision(.fractionLength(0))).monospacedDigit()
        } else {
            Text(phone.connected ? "Connected" : "Offline").foregroundStyle(.secondary).font(.body)
        }
    }
}

/// The level as a ring around the phone, a bolt at its top while charging.
private struct Ring: View {
    let phone: PhoneSnapshot.Phone

    var body: some View {
        let level = phone.level ?? 0
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 6)
            Circle().trim(from: 0, to: CGFloat(level) / 100)
                .stroke(level <= 20 && !phone.charging ? Color.red : .green, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            Image(systemName: "smartphone").font(.title2).foregroundStyle(phone.connected ? .primary : .secondary)
        }
        .padding(3)
        .overlay(alignment: .top) {
            if phone.charging {
                Image(systemName: "bolt.fill").font(.caption2).foregroundStyle(.green)
                    .padding(.horizontal, 2).background(.background, in: Capsule()).offset(y: -3)
            }
        }
        .accessibilityHidden(true)
    }
}
