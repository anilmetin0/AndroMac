// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import Combine
import SwiftUI

/// The phone's recent calls and contacts, held only while the Calls page is open (PROTOCOL §5,
/// Calls). Nothing is written to disk and nothing polls: the phone says `calls_changed` after a
/// call, and the page asks again only then.
@MainActor
final class PhoneCalls: ObservableObject {

    static let shared = PhoneCalls()

    enum Phase: Equatable { case disconnected, unsupported, loading, off, noPermission, ready }

    @Published private(set) var logPhase = Phase.disconnected
    @Published private(set) var contactsPhase = Phase.disconnected
    @Published private(set) var recents: [CallBook.Recent] = []
    @Published private(set) var contacts: [CallBook.Contact] = []
    @Published private(set) var sections: [CallBook.Section] = []

    /// The contacts by number, so that a list of calls does not search them once per row.
    private var names: [String: String] = [:]
    private var deviceID: String?
    /// How many Calls pages are on screen; see `Messages.pages`.
    private var pages = 0
    private var watch: AnyCancellable?

    func open() {
        pages += 1
        guard pages == 1 else { return }
        watch = AppState.shared.$devices
            .combineLatest(AppState.shared.$focusedDeviceID)
            .sink { [weak self] devices, focused in
                MainActor.assumeIsolated { self?.follow(devices, focused: focused) }
            }
    }

    func close() {
        pages -= 1
        guard pages == 0 else { return }
        watch = nil
        deviceID = nil
        clear(.disconnected)
    }

    private func clear(_ phase: Phase) {
        logPhase = phase; contactsPhase = phase
        recents = []; contacts = []; sections = []; names = [:]
    }

    private func follow(_ devices: [AppState.DeviceState], focused: String?) {
        let capable = devices.filter { $0.caps.contains("calls") }
        let target = capable.first { $0.id == focused } ?? capable.first
        if target == nil {
            // An older phone app has no lists to give; the keypad still works with it.
            let phase: Phase = devices.isEmpty ? .disconnected : .unsupported
            if deviceID != nil || logPhase != phase { deviceID = nil; clear(phase) }
            return
        }
        guard target?.id != deviceID else { return }
        deviceID = target?.id
        clear(.loading)
        request("log")
        request("contacts")
    }

    private func request(_ list: String) {
        guard let deviceID else { return }
        if DemoMode.isOn {
            if list == "log" { logArrived(DemoMode.callLog, from: deviceID) } else { contactsArrived(DemoMode.contacts, from: deviceID) }
            return
        }
        Task { await Server.shared.send(["t": "calls_request", "list": list], to: deviceID) }
    }

    func logArrived(_ list: (state: SMS.State, recents: [CallBook.Recent]), from device: String) {
        guard pages > 0, device == deviceID else { return }
        // The phone's one switch covers both lists.
        if list.state == .off { return clear(.off) }
        logPhase = Self.phase(list.state)
        if recents != list.recents { recents = list.recents }
    }

    func contactsArrived(_ list: (state: SMS.State, contacts: [CallBook.Contact]), from device: String) {
        guard pages > 0, device == deviceID else { return }
        contactsPhase = Self.phase(list.state)
        guard contacts != list.contacts else { return }
        contacts = list.contacts
        sections = CallBook.sections(list.contacts)
        names = CallBook.names(list.contacts)
    }

    /// A call ended, or the phone's switch or permission changed.
    func changed(from device: String) {
        guard pages > 0, device == deviceID else { return }
        request("log")
        if contactsPhase != .ready { request("contacts") }
    }

    private static func phase(_ state: SMS.State) -> Phase {
        switch state {
        case .ok: .ready
        case .off: .off
        case .noPermission: .noPermission
        }
    }

    /// Whose number it is, for one that is being typed.
    func name(of number: String) -> String? {
        guard let key = CallBook.key(number) else { return nil }
        return names[key] ?? recents.first { $0.name != nil && SMS.sameNumber($0.number, number) }?.name
    }
}

/// The main window's Calls page: who called and who to call on the left, the keypad on the right,
/// which a call in progress takes the place of.
struct CallsPage: View {
    let query: String
    @ObservedObject private var model = PhoneCalls.shared
    @ObservedObject private var calls = BluetoothCalls.shared
    @AppStorage("callsShowContacts") private var showsContacts = false
    @State private var number = ""
    @State private var width: CGFloat = 0

    static let keypadWidth: CGFloat = 256
    /// With the settings open on a small screen the list needs the room more; a call always shows.
    private var showsKeypad: Bool { width == 0 || width >= Self.keypadWidth + 240 || calls.busy }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                Picker("Calls", selection: $showsContacts) {
                    Text("Recents").tag(false)
                    Text("Contacts").tag(true)
                }
                .tabs()
                .labelsHidden()
                .padding(.horizontal, Theme.Space.large)
                .padding(.vertical, Theme.Space.medium)
                if showsContacts { contacts } else { recents }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if showsKeypad {
                Divider()
                Dialer(number: $number)
                    .frame(width: Self.keypadWidth)
                    .frame(maxHeight: .infinity)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onAppear { model.open() }
        .onDisappear { model.close() }
        .onChange(of: calls.linkedNumber, initial: true) { _, linked in
            if let linked { number = linked; calls.linkedNumber = nil }
        }
    }

    private var recents: some View {
        // The phone's log has no name for a contact added after the call.
        let shown = model.recents.map { (call: $0, name: $0.name ?? model.name(of: $0.number)) }
            .filter { CallBook.matches(query, name: $0.name, numbers: [$0.call.number]) }
        return CardColumn {
            ForEach(shown, id: \.call.id) { call, name in
                CallRow(title: name ?? (call.number.isEmpty ? String(localized: "Private number") : call.number),
                        count: call.count, missed: call.kind == .missed, detail: Self.detail(call), symbol: Self.symbol(call.kind),
                        date: call.date, numbers: call.number.isEmpty ? [] : [.init(number: call.number, label: nil)], number: $number)
            }
        }
        .softScrollEdges()
        .overlay { note(model.logPhase, empty: shown.isEmpty, symbol: "clock", none: String(localized: "No recent calls")) }
    }

    private var contacts: some View {
        let sections = query.isEmpty ? model.sections : CallBook.sections(model.contacts.filter { contact in
            CallBook.matches(query, name: contact.name, numbers: contact.numbers.map(\.number))
        })
        let starred = query.isEmpty ? model.contacts.filter(\.starred) : []
        return CardColumn {
            if !starred.isEmpty {
                heading(String(localized: "Favorites"))
                // The same contact is under its letter too, and a lazy column draws an identity only once.
                ForEach(starred, id: \.favoriteID) { row($0) }
            }
            ForEach(sections) { section in
                heading(section.id)
                ForEach(section.contacts) { row($0) }
            }
        }
        .softScrollEdges()
        .overlay { note(model.contactsPhase, empty: sections.isEmpty, symbol: "person.crop.circle", none: String(localized: "No contacts")) }
    }

    /// A row, not a section header: those stay at the top on a dark band of their own.
    private func heading(_ title: String) -> some View {
        Text(verbatim: title)
            .font(Theme.Font.label.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(EdgeInsets(top: Theme.Space.medium, leading: Theme.Space.large, bottom: Theme.Space.tight, trailing: Theme.Space.large))
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ contact: CallBook.Contact) -> some View {
        CallRow(title: contact.name, detail: contact.numbers.map(\.number).joined(separator: ", "),
                numbers: contact.numbers, number: $number)
    }

    @ViewBuilder
    private func note(_ phase: PhoneCalls.Phase, empty: Bool, symbol: String, none: String) -> some View {
        switch phase {
        case .disconnected: EmptyState(symbol: "smartphone", message: String(localized: "Phone not connected"))
        case .unsupported: EmptyState(symbol: "arrow.down.circle", message: String(localized: "This phone’s version of AndroMac does not share this list"))
        case .loading: ProgressView().controlSize(.small).accessibilityLabel(Text("Calls"))
        case .off: EmptyState(symbol: symbol, message: String(localized: "On your phone, open AndroMac → Settings → Calls and turn on Recent calls and contacts"))
        case .noPermission: EmptyState(symbol: "lock", message: String(localized: "On your phone, open AndroMac → Settings → Calls and allow access"))
        case .ready: if empty { EmptyState(symbol: symbol, message: query.isEmpty ? none : String(localized: "No results")) }
        }
    }

    private static func symbol(_ kind: CallBook.Kind) -> String {
        switch kind {
        case .incoming, .missed: "phone.arrow.down.left"
        case .outgoing: "phone.arrow.up.right"
        case .declined: "xmark"
        }
    }

    private static func detail(_ call: CallBook.Recent) -> String {
        let what: String = switch call.kind {
            case .incoming: String(localized: "Incoming")
            case .outgoing: String(localized: "Outgoing")
            case .missed: String(localized: "Missed")
            case .declined: String(localized: "Declined")
        }
        guard call.seconds > 0 else { return what }
        return "\(what) · \(Duration.seconds(call.seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2)))"
    }
}

/// A person or a number. A click puts the number on the keypad; only the green button calls.
private struct CallRow: View {
    let title: String
    var count = 1
    var missed = false
    let detail: String
    var symbol: String?
    var date: Date?
    let numbers: [CallBook.Number]
    @Binding var number: String
    @ObservedObject private var calls = BluetoothCalls.shared
    @State private var hovering = DemoMode.pointed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var canCall: Bool { calls.connected && !calls.busy && !calls.asking }
    /// Its number is on the keypad.
    private var chosen: Bool { !number.isEmpty && numbers.contains { $0.number == number } }

    var body: some View {
        HStack(spacing: Theme.Space.medium) {
            // A withheld number is nobody's initial.
            Initial(title: numbers.isEmpty ? "" : title, size: 34)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                Text(verbatim: count > 1 ? "\(title) (\(count))" : title)
                    .font(Theme.Font.heading)
                    .foregroundStyle(missed ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                    .lineLimit(1)
                HStack(spacing: Theme.Space.tight) {
                    if let symbol { Image(systemName: symbol).imageScale(.small).accessibilityHidden(true) }
                    Text(verbatim: detail).lineLimit(1)
                }
                .font(Theme.Font.label)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: Theme.Space.tight)
            // The time gives its place to the button, as a row in Notification Center does.
            ZStack(alignment: .trailing) {
                if let date {
                    RelativeTime(date: date).font(Theme.Font.label).foregroundStyle(.secondary).fixedSize()
                        .opacity(hovering && canCall && numbers.contains(where: dialable) ? 0 : 1)
                }
                if hovering, canCall, numbers.contains(where: dialable) { call.transition(.opacity) }
            }
        }
        .padding(Theme.Space.small)
        .background(chosen ? Color(nsColor: .tertiarySystemFill) : hovering ? Theme.hover : .clear,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous))
        .padding(.horizontal, Theme.Space.small)
        .contentShape(Rectangle())
        .onTapGesture { if let first = numbers.first { number = first.number } }
        .onHover { inside in withAnimation(reduceMotion ? nil : Theme.Motion.hover) { hovering = inside } }
        .contextMenu {
            ForEach(numbers, id: \.self) { n in
                Button(String(localized: "Call \(label(n))"), systemImage: "phone") { dial(n) }.disabled(!canCall || !dialable(n))
            }
            Divider()
            ForEach(numbers, id: \.self) { n in
                Button(String(localized: "Copy \(n.number)"), systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(n.number, forType: .string)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: Text("Call")) { if canCall, let first = numbers.first { dial(first) } }
    }

    @ViewBuilder
    private var call: some View {
        if numbers.count == 1 {
            CallButton(ends: false, size: 28, title: Text("Call \(title)")) { dial(numbers[0]) }
        } else if numbers.count > 1 {
            Menu {
                ForEach(numbers, id: \.self) { n in Button(label(n)) { dial(n) }.disabled(!dialable(n)) }
            } label: {
                CallButton.face(ends: false, size: 28)
            }
            .menuStyle(.button)
            .buttonStyle(PressDown())
            .menuIndicator(.hidden)
            .fixedSize()
            .help(Text("Call \(title)"))
        }
    }

    private func dialable(_ n: CallBook.Number) -> Bool { CallNumber.dialable(String(n.number.beforeExtension)) != nil }
    private func dial(_ n: CallBook.Number) { calls.dial(String(n.number.beforeExtension)) }
    private func label(_ n: CallBook.Number) -> String { n.label.map { "\($0): \(n.number)" } ?? n.number }
}

/// Whom a typed name or number may mean. The keyboard stays in the field: the arrows move the mark, Return takes it.
struct ContactSuggestions: View {
    let found: [CallBook.Suggestion]
    let marked: Int
    let pick: (CallBook.Suggestion) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(found.enumerated()), id: \.element.id) { index, person in
                Button { pick(person) } label: {
                    HStack(spacing: Theme.Space.medium) {
                        Initial(title: person.name, size: 30)
                        VStack(alignment: .leading, spacing: Theme.Space.hair) {
                            Text(verbatim: person.name).font(Theme.Font.heading)
                            Text(verbatim: person.number.label.map { "\($0) · \(person.number.number)" } ?? person.number.number)
                                .font(Theme.Font.label).foregroundStyle(.secondary)
                        }
                        .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(Theme.Space.small)
                    .background(index == marked ? Color(nsColor: .tertiarySystemFill) : .clear,
                                in: RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(index == marked ? .isSelected : [])
            }
        }
        .padding(Theme.Space.small)
    }
}

extension View {
    /// The arrow keys of a field with `ContactSuggestions` under it.
    func marksSuggestions(_ found: [CallBook.Suggestion], _ marked: Binding<Int>) -> some View {
        onKeyPress(keys: [.upArrow, .downArrow]) { press in
            guard !found.isEmpty else { return .ignored }
            marked.wrappedValue = min(max(marked.wrappedValue + (press.key == .downArrow ? 1 : -1), 0), found.count - 1)
            return .handled
        }
    }
}

/// The keypad, with the number above it and whose it is. A call takes its place.
private struct Dialer: View {
    @Binding var number: String
    @ObservedObject private var calls = BluetoothCalls.shared
    @ObservedObject private var model = PhoneCalls.shared
    @EnvironmentObject private var state: AppState
    @AppStorage("bluetoothCallsEnabled") private var enabled = false
    @FocusState private var typing: Bool
    @State private var marked = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A name is typed: it finds the number, and only a number is dialled.
    private var naming: Bool { number.contains(where: \.isLetter) }

    private static let keys = [("1", ""), ("2", "ABC"), ("3", "DEF"), ("4", "GHI"), ("5", "JKL"), ("6", "MNO"),
                               ("7", "PQRS"), ("8", "TUV"), ("9", "WXYZ"), ("+", ""), ("0", ""), ("⌫", "")]
    private static let key: CGFloat = 58

    private var ready: Bool { calls.connected && CallNumber.dialable(number) != nil }

    var body: some View {
        VStack(spacing: Theme.Space.large) {
            ZStack {
                if calls.busy { CallCard(tall: true).transition(.opacity) } else { keypad.transition(.opacity) }
            }
            if let error = calls.error {
                Text(error).font(Theme.Font.label).foregroundStyle(.red).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(reduceMotion ? nil : Theme.Motion.unfold, value: calls.busy)
        .padding(Theme.Space.large)
        .frame(maxHeight: .infinity)
    }

    private var keypad: some View {
        let found = CallBook.suggestions(number, in: model.contacts, limit: 5)
        return VStack(spacing: Theme.Space.large) {
            display(found)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.key), spacing: Theme.Space.medium), count: 3),
                      spacing: Theme.Space.medium) {
                ForEach(Self.keys, id: \.0) { key, letters in button(key, letters) }
            }
            .glassGroup()
            // A name has no use for the keys: whom it may mean stands in their place.
            .opacity(naming ? 0 : 1)
            .allowsHitTesting(!naming)
            .accessibilityHidden(naming)
            .overlay(alignment: .top) {
                if naming { ContactSuggestions(found: found, marked: marked) { number = $0.number.number } }
            }
            CallButton(ends: false, size: Self.key, title: Text("Call"), action: call)
                .disabled(!ready)
                .opacity(ready ? 1 : 0.35)
            if !calls.connected { connect }
        }
    }

    private func display(_ found: [CallBook.Suggestion]) -> some View {
        VStack(spacing: Theme.Space.hair) {
            TextField("Name or number", text: $number, prompt: Text("Name or number"))
                .labelsHidden()
                .textFieldStyle(.plain)
                .font(.system(size: 24, weight: .regular).monospacedDigit())
                .multilineTextAlignment(.center)
                .focused($typing)
                .marksSuggestions(naming ? found : [], $marked)
                .onSubmit { if !naming { call() } else if found.indices.contains(marked) { number = found[marked].number.number } }
                // Not on the click: a refused microphone leaves the number to try again.
                .onChange(of: calls.dialing) { _, dialing in if dialing { number = "" } }
                .onChange(of: number) { _, typed in
                    marked = 0
                    // A pasted "Tel: 0212 …" is its number; a name may hold a digit or two.
                    let hasNumber = CallBook.key(typed) != nil
                    let clean = String(typed.beforeExtension.filter { "0123456789+*# ()-.".contains($0) || !hasNumber && $0.isLetter }.prefix(32))
                    if clean != typed { number = clean }
                }
            // Keeps its line when empty, so the keys stay where they are.
            if !naming, model.name(of: number) == nil, CallBook.key(number) != nil, let guess = found.first {
                Button { number = guess.number.number } label: { Text(verbatim: "\(guess.name) · \(guess.number.number)") }
                    .buttonStyle(.plain)
                    .font(Theme.Font.label).foregroundStyle(.tint).lineLimit(1)
            } else {
                Text(verbatim: model.name(of: number) ?? (state.devices.count > 1 && calls.connected ? calls.phoneName : " "))
                    .font(Theme.Font.label).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private func button(_ key: String, _ letters: String) -> some View {
        GlassKey(shape: .circle) { press(key) } label: {
            VStack(spacing: 0) {
                if key == "⌫" { Image(systemName: "delete.backward").font(.title3) } else {
                    Text(verbatim: key).font(.system(size: 23, weight: .regular).monospacedDigit())
                }
                if !letters.isEmpty {
                    Text(verbatim: letters).font(.system(size: 9, weight: .semibold)).kerning(1).foregroundStyle(.secondary)
                }
            }
            .frame(width: Self.key, height: Self.key)
        }
        .disabled(key == "⌫" && number.isEmpty)
        .buttonRepeatBehavior(key == "⌫" ? .enabled : .disabled)
        .accessibilityLabel(key == "⌫" ? Text("Delete") : Text(verbatim: key))
    }

    private var connect: some View {
        VStack(spacing: Theme.Space.small) {
            Text("Calls go through your phone over Bluetooth")
                .font(Theme.Font.label).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if calls.connecting || calls.pairing {
                ProgressView().controlSize(.small).accessibilityLabel(Text("Connecting…"))
            } else {
                Button(enabled ? "Connect" : "Set up calls…") {
                    if enabled, !calls.phones.isEmpty { calls.connect() } else { MainWindow.toggleSettings(state, animate: !reduceMotion) }
                }
                .disabled(state.pageSettingsShown && (!enabled || calls.phones.isEmpty))
            }
        }
    }

    private func press(_ key: String) {
        if key == "⌫" { number = String(number.dropLast()) } else if number.count < 32 { number += key }
    }

    private func call() {
        guard ready else { return }
        calls.dial(number)
    }
}

private extension String {
    /// `0212 123 45 67,105`: what follows the comma is keyed in once the call is answered.
    var beforeExtension: Substring { prefix { $0 != "," && $0 != ";" } }
}

/// White initials on a grey circle, as Messages and Phone draw a contact without a photo; a number
/// with no name gets the person.
struct Initial: View {
    let title: String
    var size: CGFloat = 40

    var body: some View {
        Group {
            if let letter = title.first(where: { $0.isLetter }), title.first?.isNumber != true {
                Text(verbatim: String(letter).uppercased(with: .current))
            } else {
                Image(systemName: "person.fill")
            }
        }
        .font(.system(size: size * 0.44, weight: .semibold))
        .foregroundStyle(.white)
        .frame(width: size, height: size)
        .background(Color(white: 0.42), in: Circle())
        .accessibilityHidden(true)
    }
}

private extension CallBook.Contact {
    var favoriteID: String { "favorite \(id)" }
}
