// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// Fills the UI with invented data so the screenshots in the README can be taken without a phone —
/// and without a real phone's notifications ending up in a public repository.
///
/// Off unless `ANDROMAC_DEMO=1` is in the environment, which no normal launch sets: double-clicking
/// the app, launching it at login and installing it from the release all leave this untouched. When
/// it is on the app also skips the listener, so a demo instance never binds a port, never advertises
/// over Bonjour and never asks for the local network permission.
///
/// Run it against a throwaway home directory so it writes nothing into the real one:
///
///     HOME=$(mktemp -d) ANDROMAC_DEMO=1 macos/build/AndroMac.app/Contents/MacOS/AndroMac
enum DemoMode {

    /// Read once: views ask on every redraw (`AppIcon`).
    static let isOn = ProcessInfo.processInfo.environment["ANDROMAC_DEMO"] == "1"
    /// ANDROMAC_DEMO_SWIPED=1 opens every row's Clear.
    static let swiped = isOn && ProcessInfo.processInfo.environment["ANDROMAC_DEMO_SWIPED"] == "1"
    /// ANDROMAC_DEMO_POINTED=1 shows every notification card as it is under the pointer.
    static let pointed = isOn && ProcessInfo.processInfo.environment["ANDROMAC_DEMO_POINTED"] == "1"
    /// ANDROMAC_DEMO_TYPED: a name or number in a new message's address, or on the keypad.
    static let typed = isOn ? ProcessInfo.processInfo.environment["ANDROMAC_DEMO_TYPED"] : nil
    static let panelOpen = isOn && ProcessInfo.processInfo.environment["ANDROMAC_DEMO_PANEL"] == "open"

    @MainActor
    static func seed() {
        guard isOn else { return }
        // ANDROMAC_DEMO_APPEARANCE=light or dark, for both screenshots without touching the system's.
        switch ProcessInfo.processInfo.environment["ANDROMAC_DEMO_APPEARANCE"] {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }

        Store.shared.updateCheck = false
        if ProcessInfo.processInfo.environment["ANDROMAC_DEMO_SETTINGS"] == "updates" {
            Store.shared.updateBeta = true
        }

        var phone = PairedDevice(key: key(0x11), name: "Pixel 11", lastAddress: "192.168.1.42")
        phone.about = .init(model: "Google Pixel 11", os: "17", patch: Date().addingTimeInterval(-14 * 86400), app: "2.0.0",
                            colors: [0x2F6F8F, 0xE8A36B, 0x1C3A4A])
        let tablet = PairedDevice(key: key(0x22), name: "Galaxy Tab S9",
                                  lastSeen: Date().addingTimeInterval(-2 * 3600), lastAddress: "192.168.1.57")
        Store.shared.pairedDevices = [phone, tablet]

        let state = AppState.shared
        state.macEndpoints = ["192.168.1.20:47390", "100.64.0.20:47390", "[fd7a:115c:a1e0::20]:47390"]
        state.status = .connected(phone.name)
        state.devices = [
            AppState.DeviceState(
                id: phone.id,
                name: phone.name,
                battery: AppState.Battery(level: 78, charging: true, status: "charging",
                                          temperature: 29.4, minutesLeft: 31, cycles: 214),
                caps: ["clipboard", "media", "find_phone", "file", "system", "bt_pair", "sms", "calls", "apps", "disconnect"],
                lastClipboard: "https://github.com/anilmetin0/AndroMac",
                host: "192.168.1.42"
            ),
            AppState.DeviceState(
                id: tablet.id,
                name: tablet.name,
                battery: AppState.Battery(level: 41, charging: false, status: "discharging",
                                          temperature: 27.1, minutesLeft: 560),
                caps: ["clipboard", "file"],
                host: "192.168.1.57"
            ),
        ]
        // ANDROMAC_DEMO_CALL=ready, ringing or active
        if let call = ProcessInfo.processInfo.environment["ANDROMAC_DEMO_CALL"] {
            BluetoothCalls.shared.showDemo(incoming: call == "ready" ? nil : call == "ringing")
        }
        state.devices[0].controls.media = .init(
            playing: true, title: sample("Evening Walk", "Akşam Yürüyüşü"), artist: sample("Paper Boats", "Kâğıt Gemiler"),
            app: sample("Music", "Müzik"), pkg: "com.example.music",
            progress: .init(position: 74, duration: 214),
            art: picture(named: "demo-sunset").flatMap {
                NSBitmapImageRep(cgImage: $0).representation(using: .jpeg, properties: [:])
            },
            actions: [
                .init(id: "shuffle", name: "Shuffle", icon: symbolPNG("shuffle")),
                .init(id: "like", name: "Add to Liked Songs", icon: symbolPNG("heart")),
            ]
        )
        state.devices[0].controls.system = .init(
            ringer: "vibrate", volume: 9, volumeMax: 15, canSilence: true,
            streams: ["ring": .init(value: 5, max: 7),
                      "notification": .init(value: 4, max: 7),
                      "alarm": .init(value: 6, max: 7)],
            nextAlarm: Date().addingTimeInterval(9 * 3600)
        )
        // ANDROMAC_DEMO_LIVE=1 has a delivery and a timer under way; "card" draws only their cards, "call" one of a call.
        // "chat" one whose chip repeats its title, "talk" a call under way, "alarm" one that rings, "soon" what comes up.
        if let demo = ProcessInfo.processInfo.environment["ANDROMAC_DEMO_LIVE"] {
            for live in demo == "chat" ? [
                ["id": "chat", "app": "Studio", "pkg": "com.example.studio", "title": "2 working", "text": "Working on the holiday photos",
                 "short": "2 live", "actions": [["title": "Open"], ["title": "Dismiss"]]],
            ] : demo == "talk" ? [
                ["id": "call", "app": sample("Phone", "Telefon"), "pkg": "com.google.android.dialer", "call": "ongoing",
                 "title": sample("Alex", "Deniz"), "timer": ["ms": 72_000.0, "down": false],
                 "actions": [["title": sample("Hang up", "Kapat"), "call": "end"]]],
            ] : demo == "alarm" ? [
                ["id": "alarm", "app": sample("Clock", "Saat"), "pkg": "com.google.android.deskclock", "alarm": true,
                 "title": sample("Pick up the kids", "Çocukları al"), "text": "15:30",
                 "actions": [["title": sample("Snooze", "Ertele")], ["title": sample("Dismiss", "Kapat")]]],
            ] : demo == "soon" ? [
                ["id": "event", "app": sample("Calendar", "Takvim"), "pkg": "com.google.android.calendar",
                 "title": sample("Design review", "Tasarım toplantısı"), "text": "15:30 – 16:30", "starts_in": 590_000.0],
                ["id": "next", "app": sample("Clock", "Saat"), "pkg": "com.google.android.deskclock", "starts_in": 770_000.0,
                 "title": sample("Dismiss upcoming alarm?", "Yaklaşan alarm kapatılsın mı?"), "text": "15:33", "actions": [["title": sample("Dismiss", "Kapat")]]],
            ] : demo == "call" ? [
                ["id": "call", "app": sample("Phone", "Telefon"), "pkg": "com.google.android.dialer", "call": "ringing",
                 "title": sample("Alex", "Deniz"), "actions": [["title": sample("Decline", "Reddet"), "call": "end"],
                                                               ["title": sample("Answer", "Yanıtla"), "call": "answer"]]],
            ] : [
                ["id": "food", "app": sample("Fork & Bowl", "Çatal Kaşık"), "pkg": "com.example.food",
                 "title": sample("Your order is on its way", "Siparişin yolda"),
                 "text": sample("Arrives around 12:15", "12.15 gibi kapında"),
                 "short": sample("15 min", "15 dk"), "progress": 65],
                ["id": "tea", "app": sample("Clock", "Saat"), "pkg": "com.google.android.deskclock",
                 "title": sample("Tea", "Çay"), "timer": ["ms": 249_000.0, "down": true],
                 "actions": [["title": sample("Pause", "Duraklat")], ["title": sample("Add 1 min", "1 dk ekle")]]],
            ] as [[String: Any]] {
                LiveActivity(live).map { LiveActivities.shared.arrived($0, from: phone.id) }
            }
            if demo == "talk" {
                state.update(deviceID: phone.id, name: phone.name) {
                    $0.callSound = CallSound(["allowed": true, "routes": [["id": "phone"], ["id": "speaker", "on": true], ["id": "bluetooth0", "name": "Buds"]]])
                }
            }
        }
        // ANDROMAC_DEMO_SINGLE=1 pairs only the phone: the panel without its phone switcher.
        if ProcessInfo.processInfo.environment["ANDROMAC_DEMO_SINGLE"] == "1" {
            Store.shared.pairedDevices = [phone]
            state.devices.removeAll { $0.id == tablet.id }
        }
        // ANDROMAC_DEMO_OFFLINE=1 leaves the tablet paired but not connected, for the offline card; 2 the phone.
        if let away = ProcessInfo.processInfo.environment["ANDROMAC_DEMO_OFFLINE"].map({ $0 == "2" ? phone.id : tablet.id }) {
            Store.shared.updateDevice(id: away) {
                $0.lastSeen = Date().addingTimeInterval(-40 * 60)
                $0.lastBattery = KeptBattery(level: 64, charging: false, minutesLeft: 350, date: Date().addingTimeInterval(-40 * 60))
            }
            state.devices.removeAll { $0.id == away }
        }
        // ANDROMAC_DEMO_PLAY=1: the phone app from Google Play, which has no messages.
        if ProcessInfo.processInfo.environment["ANDROMAC_DEMO_PLAY"] == "1" { state.devices[0].caps.remove("sms") }
        state.focusedDeviceID = phone.id
        // ANDROMAC_DEMO_UNPAIRED=1 starts with nothing paired: the panel's setup card and the
        // welcome window's pairing steps.
        if ProcessInfo.processInfo.environment["ANDROMAC_DEMO_UNPAIRED"] == "1" {
            Store.shared.pairedDevices = []
            state.devices = []
            state.focusedDeviceID = nil
            state.status = .listening
        }
        state.refocus()

        // Oldest first: `add` puts each one on top, so the list ends up newest first, as it would be.
        let now = Date()
        // ANDROMAC_DEMO_LONG=1 gives the second notification names that do not fit the panel.
        let long = ProcessInfo.processInfo.environment["ANDROMAC_DEMO_LONG"] == "1"
        // ANDROMAC_DEMO_MANY=1 repeats them, enough for the grown list to scroll.
        let rounds = ProcessInfo.processInfo.environment["ANDROMAC_DEMO_MANY"] == "1" ? 4 : 1
        for round in (0..<rounds).reversed() {
        for (index, entry) in notifications.enumerated().reversed() {
            NotificationHistory.shared.add(
                NotificationHistory.Entry(
                    id: round == 0 ? "demo-\(index)" : "demo-\(round)-\(index)",
                    // The second round all from one app, so the list shows a stack.
                    app: long && index == 1 ? "A messenger with a very long name"
                        : round == 1 ? notifications[0].app : entry.app,
                    pkg: round == 1 ? notifications[0].pkg : entry.pkg,
                    title: long && index == 1 ? "Deniz and the whole family group chat" : entry.title,
                    text: long && index == 1
                        ? "A photo and a long description of where it was taken and why it matters" : entry.text,
                    date: now.addingTimeInterval(Double(round * notifications.count + index) * -420),
                    image: entry.image, peer: phone.id,
                    actions: index == 1 ? [NotificationAction(index: 0, title: sample("Reply", "Yanıtla"), reply: true),
                                          NotificationAction(index: 1, title: long ? sample("Mark as read and archive", "Okundu işaretle ve arşivle") : sample("Mark as read", "Okundu işaretle"), reply: false)] : []
                )
            )
        }
        }

        NotificationHistory.shared.entries.forEach { NotificationHistory.shared.markActive($0.id) }

        if ProcessInfo.processInfo.environment["ANDROMAC_DEMO_APPS_EMPTY"] != "1" {
            PhoneApps.shared.replace(with: PhoneApp.list(launcher.map { ["pkg": $0.0, "label": $0.1] }), from: phone.id)
            let modes: [String: AppModes.Mode] = [
                "com.example.chat": .titleOnly,
                "com.google.android.apps.photos": .off,
            ]
            let sending = notifications.map { ($0.pkg, $0.app) }
            let others = launcher.filter { app in !sending.contains { $0.0 == app.0 } }
            AppModes.shared.replace(with: AppModes.parse((sending + others).map {
                ["pkg": $0.0, "label": $0.1, "mode": (modes[$0.0] ?? .full).rawValue]
            }), from: phone.id)
        }

        for extra in 0..<(rounds > 1 ? 14 : 0) {
            ClipboardHistory.shared.record("https://example.com/\(extra + 1)", direction: extra.isMultiple(of: 2) ? .sent : .received)
        }
        ClipboardHistory.shared.record("https://github.com/anilmetin0/AndroMac", direction: .sent)
        ClipboardHistory.shared.record(sample("Meeting room B, 14:30", "B toplantı odası, 14.30"), direction: .received)
        ClipboardHistory.shared.record("brew install --cask andromac", direction: .sent)

        // Real files, so the page draws their own pictures.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("AndroMac demo \(ProcessInfo.processInfo.processIdentifier)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, picture, sent) in [(sample("Packing list.pdf", "Yanına al.pdf"), nil, true), (sample("Boarding pass.pdf", "Uçuş kartı.pdf"), nil, false),
                                      (sample("Coast.png", "Sahil.png"), "demo-beach", false), (sample("Sunset.png", "Gün batımı.png"), "demo-sunset", false)] as [(String, String?, Bool)] {
            let file = folder.appendingPathComponent(name)
            let png = picture.flatMap(DemoMode.picture(named:)).flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
            try? (png ?? page(sent ? sample("Packing list\n\nPassport\nCharger\nCoat\nBook", "Yanına al\n\nPasaport\nŞarj aleti\nMont\nKitap")
                              : "IST  →  ESB\n\nTK 1985\n\(sample("Gate", "Kapı")) 214\n12A\n14:30")).write(to: file)
            FileHistory.shared.record(file, sent: sent, phone: phone.name)
        }

        // ANDROMAC_DEMO_TAB picks which tab the window opens on, so each screenshot is one launch
        // rather than a click nobody can script reliably.
        // ANDROMAC_DEMO_SETTINGS=permissions picks the settings section the same way.
        let settings = ProcessInfo.processInfo.environment["ANDROMAC_DEMO_SETTINGS"] ?? ""
        let section: SettingsSection? = switch settings {
        case "mirroring": .control
        case "permissions": .privacy
        default: SettingsSection(rawValue: settings)
        }
        switch ProcessInfo.processInfo.environment["ANDROMAC_DEMO_TAB"] ?? (section == nil ? nil : "settings") {
        case "notifications": state.requestedTab = .notifications
        case "settings":
            let tab = MainWindow.Tab.setting(section ?? .general)
            state.requestedTab = tab.page
            state.pageSettingsShown = tab.page != tab
        case "clipboard": state.requestedTab = .clipboard
        case "files": state.requestedTab = .files
        case "apps": state.requestedTab = .apps
        case "appNotifications": state.requestedTab = .appNotifications
        case let tab? where tab.hasPrefix("appNotification:"): state.requestedTab = .appNotification(String(tab.dropFirst(16)))
        case "messages": state.requestedTab = .messages
        case "calls":
            state.requestedTab = .calls
            BluetoothCalls.shared.linkedNumber = typed
        case "phone": state.requestedTab = .phone
        default: break
        }

        // ANDROMAC_DEMO_PAIRING=1 also raises the pairing dialog, which is otherwise only reachable
        // by actually pairing a phone.
        if ProcessInfo.processInfo.environment["ANDROMAC_DEMO_PAIRING"] == "1" {
            state.pairing = AppState.PairingRequest(
                peerKey: key(0x33), peerName: "Pixel 11", sas: "123456", isFirstDevice: true,
                address: "192.168.1.63"
            )
        }
    }

    /// ANDROMAC_DEMO_SELECT=1 selects the newest file on the Files page.
    @MainActor static var selectedFile: UUID? {
        isOn && ProcessInfo.processInfo.environment["ANDROMAC_DEMO_SELECT"] == "1" ? FileHistory.shared.entries.first?.id : nil
    }

    /// Newest first. The two pictures are drawn in code (`picture`), so no photo is in the repository.
    private static let notifications: [(app: String, pkg: String, title: String, text: String, image: String?)] = [
        (sample("Messages", "Mesajlar"), "com.google.android.apps.messaging", sample("Bank", "Banka"),
         sample("Your verification code is 123456", "Doğrulama kodunuz: 123456"), nil),
        (sample("Chat", "Sohbet"), "com.example.chat", "Deniz", sample("Photo", "Fotoğraf"), "demo-beach"),
        (sample("Calendar", "Takvim"), "com.google.android.calendar", sample("Standup", "Haftalık toplantı"),
         sample("In 10 minutes · Room B", "10 dakika sonra · B odası"), nil),
        (sample("Photos", "Fotoğraflar"), "com.google.android.apps.photos", sample("Memories", "Anılar"),
         sample("A day at the coast, one year ago", "Bir yıl önce, sahilde bir gün"), "demo-sunset"),
        (sample("Maps", "Haritalar"), "com.google.android.apps.maps", sample("Traffic", "Trafik"),
         sample("12 min to home, light traffic", "Eve 12 dk, trafik az"), nil),
        ("Podcasts", "com.google.android.apps.podcasts", sample("New episode", "Yeni bölüm"), sample("The Long Way Home · 41 min", "Eve Uzun Yol · 41 dk"), nil),
    ]

    // MARK: messages

    /// The sample's own language, so a Turkish screenshot is Turkish throughout.
    private static func sample(_ en: String, _ tr: String) -> String {
        Bundle.main.preferredLocalizations.first == "tr" ? tr : en
    }

    /// Invented calls and people for the Calls page.
    static var callLog: (state: SMS.State, recents: [CallBook.Recent]) {
        let now = Date()
        let rows: [(String?, String, TimeInterval, Int, CallBook.Kind, Int)] = [
            ("Deniz", "+90 555 111 22 33", -1200, 252, .incoming, 1), ("Ece", "+90 555 010 30 40", -5400, 0, .missed, 2),
            (sample("Dentist", "Diş hekimi"), "+90 312 555 01 10", -4 * 3600, 95, .outgoing, 1), (nil, "+44 20 7946 0958", -26 * 3600, 0, .missed, 1),
            ("Mert", "+90 555 010 20 30", -27 * 3600, 1830, .outgoing, 1), ("Deniz", "+90 555 111 22 33", -50 * 3600, 0, .declined, 1),
            (nil, "", -3 * 86400, 0, .missed, 1), (sample("Mum", "Annem"), "+90 555 010 40 50", -4 * 86400, 744, .incoming, 3),
        ]
        return (.ok, rows.enumerated().map { i, r in
            CallBook.Recent(id: i, number: r.1, name: r.0, date: now.addingTimeInterval(r.2), seconds: r.3, kind: r.4, count: r.5)
        })
    }

    static var contacts: (state: SMS.State, contacts: [CallBook.Contact]) {
        let mobile = sample("Mobile", "Cep"), work = sample("Work", "İş")
        let people: [(String, Bool, [CallBook.Number])] = [
            (sample("Mum", "Annem"), true, [.init(number: "+90 555 010 40 50", label: mobile)]),
            ("Aylin", false, [.init(number: "+90 555 010 11 12", label: mobile)]),
            ("Deniz", true, [.init(number: "+90 555 111 22 33", label: mobile), .init(number: "+90 212 555 01 20", label: work)]),
            (sample("Dentist", "Diş hekimi"), false, [.init(number: "+90 312 555 01 10", label: work)]),
            ("Ece", false, [.init(number: "+90 555 010 30 40", label: mobile)]),
            ("Mert", false, [.init(number: "+90 555 010 20 30", label: mobile)]),
        ]
        // In the order of the names shown, as the phone sends them.
        let sorted = people.sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
        return (.ok, sorted.enumerated().map { i, p in CallBook.Contact(id: i, name: p.0, starred: p.1, numbers: p.2) })
    }

    /// Invented conversations for the Messages page, newest first, as the phone sends them.
    static var smsThreads: [SMS.Thread] {
        let now = Date()
        return [
            SMS.Thread(id: 42, address: "+90 555 111 22 33", name: "Deniz", snippet: smsMessages(42).last!.body,
                       date: now.addingTimeInterval(-240), unread: 1),
            SMS.Thread(id: 17, address: "+90 555 010 30 40", name: "Ece", snippet: smsMessages(17).last!.body,
                       date: now.addingTimeInterval(-3 * 3600), unread: 0),
            SMS.Thread(id: 8, address: "+44 20 7946 0958", name: nil, snippet: smsMessages(8).last!.body,
                       date: now.addingTimeInterval(-26 * 3600), unread: 0),
            SMS.Thread(id: 3, address: sample("BANK", "BANKA"), name: nil, snippet: smsMessages(3).last!.body,
                       date: now.addingTimeInterval(-3 * 86400), unread: 0),
        ]
    }

    /// Oldest first.
    static func smsMessages(_ thread: Int64) -> [SMS.Message] {
        let now = Date()
        let lines: [(String, Bool, TimeInterval)]
        switch thread {
        case 42: lines = [
            (sample("Are we still on for dinner tonight?", "Akşam yemeği hâlâ geçerli mi?"), false, -26 * 3600),
            (sample("Yes! 8 at the usual place", "Evet! 8'de her zamanki yerde"), true, -25.9 * 3600),
            (sample("Perfect", "Harika"), false, -25.8 * 3600),
            (sample("Leaving the office now", "Ofisten şimdi çıkıyorum"), true, -900),
            (sample("On my way, 10 minutes", "Yoldayım, 10 dakikaya oradayım"), false, -240),
        ]
        case 17: lines = [
            (sample("Did you book the cabin?", "Dağ evini ayırttın mı?"), true, -3.2 * 3600),
            (sample("Done, two nights", "Tamamdır, iki gece"), false, -3.1 * 3600),
            (sample("See you Saturday", "Cumartesi görüşürüz"), false, -3 * 3600),
        ]
        case 8: lines = [(sample("Your parcel arrives tomorrow between 9 and 12", "Kargonuz yarın 9 ile 12 arasında teslim edilecek"), false, -26 * 3600)]
        case 3: lines = [(sample("Your verification code is 123456", "Doğrulama kodunuz 123456"), false, -3 * 86400)]
        default: lines = []
        }
        return lines.enumerated().map { index, line in
            SMS.Message(id: thread * 100 + Int64(index), body: line.0, date: now.addingTimeInterval(line.2),
                        outgoing: line.1, status: line.1 ? .sent : .received)
        }
    }

    // MARK: drawn assets

    /// A one-page PDF, for a file whose thumbnail shows something.
    @MainActor
    private static func page(_ text: String) -> Data {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 40, weight: .semibold)
        label.textColor = .black
        label.appearance = NSAppearance(named: .aqua)
        label.drawsBackground = true
        label.backgroundColor = .white
        label.frame = NSRect(x: 0, y: 0, width: 360, height: 360)
        return label.dataWithPDF(inside: label.bounds)
    }

    /// Stand-ins for the phone's app icons: a symbol on a colour, nobody's logo.
    @MainActor
    static func icon(for pkg: String) -> NSImage? {
        guard isOn, let (symbol, color) = iconStyle[pkg] else { return nil }
        if let cached = icons[pkg] { return cached }
        let side: CGFloat = 64
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            color.setFill()
            rect.fill()
            let config = NSImage.SymbolConfiguration(pointSize: 30, weight: .semibold)
                .applying(.init(paletteColors: [.white]))
            if let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) {
                let size = glyph.size
                glyph.draw(in: NSRect(x: (side - size.width) / 2, y: (side - size.height) / 2,
                                      width: size.width, height: size.height))
            }
            return true
        }
        icons[pkg] = image
        return image
    }

    @MainActor private static var icons: [String: NSImage] = [:]

    @MainActor private static let iconStyle: [String: (String, NSColor)] = [
        "com.google.android.apps.messaging": ("message.fill", .systemBlue),
        "com.example.chat": ("bubble.left.and.bubble.right.fill", .systemIndigo),
        "com.google.android.calendar": ("calendar", .systemRed),
        "com.google.android.apps.photos": ("photo.on.rectangle", .systemOrange),
        "com.google.android.apps.maps": ("map.fill", .systemGreen),
        "com.google.android.apps.podcasts": ("mic.fill", .systemPurple),
        "com.example.music": ("music.note", .systemGreen),
        "com.android.settings": ("gearshape.fill", .systemGray),
        "com.android.camera2": ("camera.fill", .darkGray),
        "com.google.android.deskclock": ("clock.fill", .systemIndigo),
        "com.google.android.dialer": ("phone.fill", .systemGreen),
        "com.google.android.contacts": ("person.fill", .systemBlue),
        "com.google.android.calculator": ("plus.forwardslash.minus", .systemOrange),
        "com.google.android.keep": ("note.text", .systemYellow),
        "com.google.android.apps.weather": ("cloud.sun.fill", .systemCyan),
        "com.google.android.apps.recorder": ("waveform", .systemRed),
        "com.google.android.apps.fitness": ("figure.run", .systemPink),
        "com.google.android.documentsui": ("folder.fill", .systemTeal),
        "com.example.food": ("takeoutbag.and.cup.and.straw.fill", .systemOrange),
    ]

    /// The Apps page: the phone's launcher, in the language the picture is taken in.
    @MainActor private static let launcher: [(String, String)] = [
        ("com.google.android.apps.messaging", sample("Messages", "Mesajlar")),
        ("com.example.chat", sample("Chat", "Sohbet")),
        ("com.google.android.calendar", sample("Calendar", "Takvim")),
        ("com.google.android.apps.photos", sample("Photos", "Fotoğraflar")),
        ("com.google.android.apps.maps", sample("Maps", "Haritalar")),
        ("com.google.android.apps.podcasts", "Podcasts"),
        ("com.example.music", sample("Music", "Müzik")),
        ("com.android.settings", sample("Settings", "Ayarlar")),
        ("com.android.camera2", sample("Camera", "Kamera")),
        ("com.google.android.deskclock", sample("Clock", "Saat")),
        ("com.google.android.contacts", sample("Contacts", "Kişiler")),
        ("com.google.android.calculator", sample("Calculator", "Hesap Makinesi")),
        ("com.google.android.keep", sample("Notes", "Notlar")),
        ("com.google.android.apps.weather", sample("Weather", "Hava Durumu")),
        ("com.google.android.apps.recorder", sample("Recorder", "Ses Kaydedici")),
        ("com.google.android.apps.fitness", "Fitness"),
        ("com.google.android.documentsui", sample("Files", "Dosyalar")),
    ]

    /// A small landscape for a notification picture: sky, sun, sea.
    static func picture(named name: String) -> CGImage? {
        guard isOn else { return nil }
        let side = 240
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let sunset = name == "demo-sunset"
        let sky = sunset
            ? [CGColor(srgbRed: 0.35, green: 0.22, blue: 0.55, alpha: 1), CGColor(srgbRed: 0.98, green: 0.55, blue: 0.30, alpha: 1)]
            : [CGColor(srgbRed: 0.25, green: 0.55, blue: 0.90, alpha: 1), CGColor(srgbRed: 0.70, green: 0.88, blue: 0.98, alpha: 1)]
        let top = CGFloat(side), horizon = CGFloat(side) * 0.38
        if let gradient = CGGradient(colorsSpace: space, colors: sky as CFArray, locations: [0, 1]) {
            ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: horizon), options: [])
        }
        ctx.setFillColor(sunset ? CGColor(srgbRed: 1, green: 0.85, blue: 0.55, alpha: 1)
                                : CGColor(srgbRed: 1, green: 0.97, blue: 0.85, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: sunset ? 90 : 150, y: horizon - (sunset ? 28 : -70), width: 56, height: 56))
        ctx.setFillColor(sunset ? CGColor(srgbRed: 0.20, green: 0.16, blue: 0.35, alpha: 1)
                                : CGColor(srgbRed: 0.05, green: 0.40, blue: 0.60, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(side), height: horizon))
        ctx.setFillColor(CGColor(srgbRed: 0.93, green: 0.84, blue: 0.66, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: -60, y: -150, width: 300, height: 200))
        return ctx.makeImage()
    }

    @MainActor @ViewBuilder
    private static func snapshot() -> some View {
        let env = ProcessInfo.processInfo.environment
        let state = AppState.shared
#if !APPSTORE
        if env["ANDROMAC_DEMO_UPDATE"] == "1" {
            UpdateView(release: UpdateWindow.demoRelease) {}
        } else if let kind = env["ANDROMAC_DEMO_ACCESS"] {
            AccessGuideView(close: {}, adds: kind == "add")
        }
#endif
        if env["ANDROMAC_DEMO_UPDATE"] != nil || env["ANDROMAC_DEMO_ACCESS"] != nil {
            EmptyView()
        } else if env["ANDROMAC_DEMO_WHATSNEW"] == "1" {
            WhatsNewView {}
        } else if let page = env["ANDROMAC_DEMO_ONBOARDING"] {
            OnboardingView(step: OnboardingView.Step(rawValue: page) ?? .welcome) {}
        } else if let request = state.pairing {
            PairingView(request: request, decide: { _ in })
        } else if ["card", "call", "chat", "talk", "alarm", "soon"].contains(env["ANDROMAC_DEMO_LIVE"] ?? "") {
            LiveCards(island: { let s = IslandState(); s.open = true; return s }())
                .frame(width: 394, height: env["ANDROMAC_DEMO_CALL"] == nil ? 200 : 420)
        } else if env["ANDROMAC_DEMO_FILE"] == "1" {
            FileConsentView(phone: "Pixel 11", name: "Holiday photos.zip", size: 48_200_000) { _ in }
        } else if let target = env["ANDROMAC_DEMO_SHELF"] {
            ShelfView(model: { let m = DropShelf.Model(); m.phones = DropShelf.phones(); m.target = m.phones.first { $0.name == target }?.id; m.open = true; m.count = Int(env["ANDROMAC_DEMO_COUNT"] ?? "") ?? 1; m.drop = ["send": .sending(62), "done": .done][env["ANDROMAC_DEMO_DROP"] ?? ""]; return m }())
        } else if let path = env["ANDROMAC_DEMO_SHARE"] {
            ShareFilesView(urls: [URL(fileURLWithPath: path)]) {}
        } else if env["ANDROMAC_DEMO_SETTINGS"] != nil || env["ANDROMAC_DEMO_TAB"] != nil || env["ANDROMAC_DEMO_REOPEN"] != nil {
            // ANDROMAC_DEMO_WIDTH: the window as narrow or as wide as somebody may drag it.
            MainWindow().frame(width: Double(env["ANDROMAC_DEMO_WIDTH"] ?? "") ?? 900, height: 640)
        } else {
            MenuPanel().frame(width: MenuPanel.width(wide: UserDefaults.standard.bool(forKey: PanelLayoutPicker.key)))
        }
    }

    @MainActor
    static func render() throws {
        seed()
        let env = ProcessInfo.processInfo.environment
        if let tab = env["ANDROMAC_DEMO_REOPEN"] {
            AppState.shared.requestedTab = tab == "settings" ? .setting(.general) : .notifications
        }
        if let times = Int(env["ANDROMAC_DEMO_INSPECTOR"] ?? ""), !times.isMultiple(of: 2) {
            AppState.shared.pageSettingsShown.toggle()
        }
        // AppKit-backed controls need a hosting view. Never order the backing window in.
        let view = NSHostingView(rootView: snapshot().environmentObject(AppState.shared).themed()
            .environment(\.appearsActive, true))
        let window = KeyableWindow(contentRect: NSRect(x: -32000, y: -32000, width: 900, height: 640),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.orderOut(nil)
        window.contentView = view
        window.setContentSize(view.fittingSize)
        view.layoutSubtreeIfNeeded()
        // Liquid Glass draws only in a window on screen. ANDROMAC_DEMO_ONSCREEN=1 shows it and
        // prints its window number for `screencapture -l`; the caller ends the process.
        onScreen: if env["ANDROMAC_DEMO_ONSCREEN"] == "1" {
            window.backgroundColor = .windowBackgroundColor
            window.setFrameOrigin(NSPoint(x: 80, y: 80))
            NSApp.setActivationPolicy(.regular)
            NSApp.finishLaunching()
            NSApp.activate(ignoringOtherApps: true)
            if env["ANDROMAC_DEMO_REPORT"] == "1" { print(ReportWindow.show().windowNumber) }
#if !APPSTORE
            if env["ANDROMAC_DEMO_UPDATE"] == "1" { print(UpdateWindow.show(UpdateWindow.demoRelease).windowNumber); break onScreen }
#endif
            window.makeKeyAndOrderFront(nil)
            print(window.windowNumber)
            fflush(stdout)
            NSApp.run()
        }
        // What fades in on appearing (onboarding, the prompts) is still invisible in the first pass.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.8))
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            throw CocoaError(.fileWriteUnknown)
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        // Offscreen material has no desktop behind it. Supply an opaque backdrop for the PNG.
        guard let context = NSGraphicsContext(bitmapImageRep: bitmap)?.cgContext else {
            throw CocoaError(.fileWriteUnknown)
        }
        context.setBlendMode(.destinationOver)
        window.effectiveAppearance.performAsCurrentDrawingAppearance {
            context.setFillColor(NSColor.windowBackgroundColor.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: bitmap.pixelsWide, height: bitmap.pixelsHigh))
        }
        guard !window.isVisible, !NSApp.isActive,
              let png = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try png.write(to: URL(fileURLWithPath: env["ANDROMAC_DEMO_OUTPUT"] ?? "build/andromac-demo.png"))
    }

    /// Borderless, yet key: controls on screen then draw active, as in the open panel.
    private final class KeyableWindow: NSWindow {
        override var canBecomeKey: Bool { true }
    }

    /// A key that only has to be a stable 33 bytes: the demo never runs a handshake.
    private static func key(_ byte: UInt8) -> Data {
        Data([0x02] + [UInt8](repeating: byte, count: 32))
    }
}

/// A player's icon as the phone sends one: a white glyph drawn into a PNG.
private func symbolPNG(_ name: String) -> Data? {
    guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 30, weight: .regular)) else { return nil }
    let image = NSImage(size: NSSize(width: 48, height: 48), flipped: false) { rect in
        let s = symbol.size
        symbol.draw(in: NSRect(x: (rect.width - s.width) / 2, y: (rect.height - s.height) / 2,
                               width: s.width, height: s.height))
        NSColor.white.set()
        rect.fill(using: .sourceIn)
        return true
    }
    return image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))?.representation(using: .png, properties: [:])
}
