// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import Combine
import SwiftUI

/// The phone's SMS conversations, held only while the main window's Messages page is open
/// (PROTOCOL §5, Messages). Nothing is written to disk: leaving the page drops every thread and
/// message, and opening it asks the phone again. No timer and no polling: the phone says
/// `sms_changed` and the page asks again only then (§6).
@MainActor
final class Messages: ObservableObject {

    static let shared = Messages()

    enum Phase: Equatable { case disconnected, unsupported, loading, off, noPermission, ready }

    /// A text sent from this window, shown before the phone has it in its own store.
    struct Outgoing: Identifiable, Equatable {
        enum State: Equatable { case pending, sent, failed(String) }
        /// The `sms_send` id, which `sms_sent` echoes.
        let id: String
        let to: String
        let body: String
        let date: Date
        var thread: Int64?
        var state: State
    }

    enum Bubble: Identifiable, Equatable {
        case message(SMS.Message)
        case local(Outgoing)

        var id: String {
            switch self {
            case .message(let m): return "m\(m.id)"
            case .local(let o): return "l\(o.id)"
            }
        }

        var date: Date {
            switch self {
            case .message(let m): return m.date
            case .local(let o): return o.date
            }
        }
    }

    /// The phone the window shows: the panel's open phone when it has Messages, otherwise the first
    /// connected one that does.
    @Published private(set) var deviceID: String?
    @Published private(set) var phoneName = ""
    @Published private(set) var phase: Phase = .disconnected
    @Published private(set) var threads: [SMS.Thread] = []
    @Published private(set) var selection: Int64?
    @Published private(set) var composingNew = false
    @Published var newNumber = ""
    @Published private(set) var messages: [SMS.Message] = []
    @Published private(set) var conversationLoading = false
    @Published private(set) var outgoing: [Outgoing] = []
    /// Kept apart from the model, so a keystroke redraws the composer and not the whole window.
    let draft = Draft()

    @MainActor
    final class Draft: ObservableObject {
        @Published var text = ""
    }

    /// Replies left unsent, by phone and conversation. Memory only, like the rest.
    private var drafts: [String: String] = [:]

    /// A new message left before it was sent, by phone.
    private var unfinished: [String: (number: String, text: String)] = [:]
    /// Texts the phone has not taken when the page is left, by phone: they wait here, a failed one with its Retry.
    private var unsent: [String: [Outgoing]] = [:]

    private func keepDraft() {
        guard let deviceID else { return }
        if let selection {
            if !draft.text.isEmpty { drafts["\(deviceID)/\(selection)"] = draft.text }
        } else if composingNew, !draft.text.isEmpty || !newNumber.isEmpty && selectWhenListed == nil {
            unfinished[deviceID] = (newNumber, draft.text)
        }
    }

    private func keepUnsent() {
        guard let deviceID else { return }
        let left = outgoing.filter { $0.state != .sent }
        unsent[deviceID] = left.isEmpty ? nil : left
    }

    /// How many Messages pages are on screen. Changing to it from another page, SwiftUI shows a
    /// second one before the first leaves: a yes or no was closed by the one that left, and the
    /// page said "Phone not connected".
    private var pages = 0
    private var isOpen: Bool { pages > 0 }
    private var watch: AnyCancellable?
    /// A text went to a number with no conversation in the list yet; once the list has one, it opens.
    private var selectWhenListed: String?

    // MARK: window

    func open() {
        pages += 1
        guard pages == 1 else { return }
        // Event-driven: AppState publishes when a phone connects, leaves, advertises its caps or the
        // panel switches phones. The first value arrives at once and picks the phone.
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
        keepDraft()
        keepUnsent()
        deviceID = nil
        reset()
        phase = .disconnected
    }

    /// Pending texts from before the last reconnect.
    @ObservationIgnored private var unanswered = Set<String>()

    private func reset() {
        unanswered = []
        phoneName = ""
        threads = []; messages = []; outgoing = []
        selection = nil; composingNew = false; newNumber = ""; draft.text = ""
        conversationLoading = false; selectWhenListed = nil
    }

    private func follow(_ devices: [AppState.DeviceState], focused: String?) {
        let capable = devices.filter { $0.caps.contains("sms") }
        let target = capable.first { $0.id == focused } ?? capable.first
        // A connected phone whose app has no messages is not a missing phone.
        let without: Phase = SMS.unsupported(by: devices.map(\.caps)) ? .unsupported : .disconnected
        guard target?.id != deviceID else {
            if target == nil, phase != without { phase = without }
            // Every battery reading republishes the list; only a rename is worth a redraw here.
            if let target, let name = AppState.displayName(target.name), name != phoneName { phoneName = name }
            // Back after a short drop: the page picks up where it was.
            if target != nil, phase == .disconnected || phase == .unsupported {
                phase = .loading
                awaitAnswers()
                request()
                if let selection { request(thread: selection) }
            }
            return
        }
        // The phone dropped off and no other can take its place: what was typed and what is still
        // being sent wait for it.
        if target == nil, let deviceID, Store.shared.device(id: deviceID) != nil {
            phase = devices.contains { $0.id == deviceID } ? without : .disconnected
            return
        }
        keepDraft()
        keepUnsent()
        deviceID = target?.id
        reset()
        guard let target else { phase = without; return }
        outgoing = unsent.removeValue(forKey: target.id) ?? []
        awaitAnswers()
        phoneName = AppState.displayName(target.name) ?? ""
        phase = .loading
        request()
    }

    // MARK: navigation

    func select(_ thread: Int64?) {
        guard thread != selection || composingNew else { return }
        keepDraft()
        selection = thread
        composingNew = false
        newNumber = ""
        // A reply typed for one conversation waits there and must not go to the next.
        draft.text = thread.flatMap { id in deviceID.flatMap { drafts.removeValue(forKey: "\($0)/\(id)") } } ?? ""
        messages = []
        conversationLoading = thread != nil
        if let thread { request(thread: thread) }
    }

    func startNew() {
        keepDraft()
        selection = nil
        messages = []
        conversationLoading = false
        let left = deviceID.flatMap { unfinished.removeValue(forKey: $0) }
        newNumber = left?.number ?? ""
        draft.text = left?.text ?? ""
        composingNew = true
    }

    /// The contact picked for a new message: the conversation there already is, else its number.
    func address(to number: String) {
        // A text already typed goes along; `send` finds the conversation.
        guard draft.text.isEmpty, let known = threads.first(where: { SMS.sameNumber($0.address, number) }) else { return newNumber = number }
        newNumber = ""
        select(known.id)
    }

    var selectedThread: SMS.Thread? {
        guard let selection else { return nil }
        return threads.first { $0.id == selection }
    }

    /// Where Send goes: the open conversation's number, or the one typed for a new message.
    var address: String {
        composingNew ? newNumber.trimmingCharacters(in: .whitespaces) : selectedThread?.address ?? ""
    }

    var canReply: Bool { SMS.isValidAddress(address) }
    var canSend: Bool { phase == .ready && canReply && SMS.sendable(draft.text) != nil }

    /// The phone's messages, then this window's own texts the phone does not list yet.
    var bubbles: [Bubble] {
        let address = address
        let here = outgoing.filter { o in
            o.thread.map { $0 == selection } ?? (!address.isEmpty && SMS.sameNumber(o.to, address))
        }
        let listed = Self.listed(here, in: messages)
        return messages.map(Bubble.message) + here.filter { !listed.contains($0.id) }.map(Bubble.local)
    }

    /// The phone writes a text into its store while sending it, so the same text could show twice:
    /// once as the window's pending bubble and once from the phone. The phone's copy wins unless
    /// this one failed, which is the one that carries Retry.
    ///
    /// Each of the phone's messages stands in for one bubble at most, so "ok" sent twice stays two
    /// bubbles until the phone lists both. Ten minutes either way absorbs a phone clock that is off.
    private static func listed(_ local: [Outgoing], in messages: [SMS.Message]) -> Set<String> {
        var used = Set<Int64>()
        var listed = Set<String>()
        for o in local {
            if case .failed = o.state { continue }
            guard let match = messages.first(where: {
                $0.outgoing && !used.contains($0.id) && $0.body == o.body
                    && abs($0.date.timeIntervalSince(o.date)) <= 600
            }) else { continue }
            used.insert(match.id)
            listed.insert(o.id)
        }
        return listed
    }

    // MARK: sending

    func send() {
        guard canSend, let body = SMS.sendable(draft.text) else { return }
        let to = address
        draft.text = ""
        if composingNew {
            if let known = threads.first(where: { SMS.sameNumber($0.address, to) }) {
                newNumber = ""       // sent, so nothing is left unfinished
                select(known.id)
            } else {
                selectWhenListed = to
            }
        }
        let item = Outgoing(id: SMS.newID(), to: to, body: body, date: Date(), thread: selection, state: .pending)
        outgoing.append(item)
        transmit(item)
    }

    func retry(_ id: String) {
        guard let index = outgoing.firstIndex(where: { $0.id == id }) else { return }
        let old = outgoing.remove(at: index)
        let item = Outgoing(id: SMS.newID(), to: old.to, body: old.body, date: Date(), thread: old.thread, state: .pending)
        outgoing.append(item)
        transmit(item)
    }

    private func transmit(_ item: Outgoing) {
        guard let deviceID else { return }
        if DemoMode.isOn { demoSend(item); return }
        Task {
            let sent = await Server.shared.sendSMS(
                ["t": "sms_send", "id": item.id, "to": item.to, "body": item.body], to: deviceID
            )
            if !sent { self.result(SMS.Sent(id: item.id, ok: false, reason: "offline"), from: deviceID) }
        }
    }

    // MARK: from the phone

    func threadsArrived(_ list: SMS.Threads, from device: String) {
        guard isOpen, device == deviceID else { return }
        let next: Phase = switch list.state {
        case .off: .off
        case .noPermission: .noPermission
        case .ok: .ready
        }
        if phase != next { phase = next }
        var listed = list.threads
        // The open conversation can fall out of the newest 50 the phone lists. Kept at the end, it
        // still has its number, so it can still be replied to. A shorter list means it was deleted.
        if list.state == .ok, listed.count >= SMS.maxThreads, let selection,
           !listed.contains(where: { $0.id == selection }),
           let open = threads.first(where: { $0.id == selection }) {
            listed.append(open)
        }
        if threads != listed { threads = listed }
        guard phase == .ready, let wanted = selectWhenListed,
              let match = threads.first(where: { SMS.sameNumber($0.address, wanted) }) else { return }
        selectWhenListed = nil
        for index in outgoing.indices where outgoing[index].thread == nil && SMS.sameNumber(outgoing[index].to, wanted) {
            outgoing[index].thread = match.id
        }
        if composingNew && SMS.sameNumber(address, wanted) {
            let typed = draft.text
            draft.text = ""          // it goes along, and is not a new message left behind
            newNumber = ""
            select(match.id)
            if !typed.isEmpty { draft.text = typed }
        }
    }

    func messagesArrived(_ list: SMS.Messages, from device: String) {
        guard isOpen, device == deviceID, list.thread == selection else { return }
        switch list.state {
        case .off:
            if phase != .off { phase = .off }
            return
        case .noPermission:
            if phase != .noPermission { phase = .noPermission }
            return
        case .ok: break
        }
        if !messages.elementsEqual(list.messages, by: { $0.sameContent(as: $1) }) {
            messages = list.messages
        }
        if conversationLoading { conversationLoading = false }
        settleUnanswered(in: list)
        // Sent texts are in the phone's list now; the pending and failed ones stay.
        guard !outgoing.isEmpty else { return }
        let address = selectedThread?.address ?? ""
        let remaining = outgoing.filter { o in
            o.state != .sent || (o.thread != list.thread && !SMS.sameNumber(o.to, address))
        }
        if remaining.count != outgoing.count { outgoing = remaining }
    }

    /// Texts under way when the link dropped get no answer any more. The phone's list says whether
    /// they went out; one that is not in it is offered again rather than left "sending".
    private func settleUnanswered(in list: SMS.Messages) {
        guard !unanswered.isEmpty else { return }
        let number = selectedThread?.address ?? ""
        for item in outgoing where unanswered.contains(item.id) && (item.thread == list.thread || SMS.sameNumber(item.to, number)) {
            unanswered.remove(item.id)
            let index = outgoing.firstIndex { $0.id == item.id }!
            // The two clocks can differ by a little.
            let went = list.messages.contains { $0.outgoing && $0.body == item.body && $0.date > item.date.addingTimeInterval(-120) }
            outgoing[index].state = went ? .sent : .failed(Self.reason(nil))
        }
    }

    func result(_ sent: SMS.Sent, from device: String) {
        guard isOpen, device == deviceID else {
            guard let index = unsent[device]?.firstIndex(where: { $0.id == sent.id }) else { return }
            if sent.ok { unsent[device]?.remove(at: index) } else { unsent[device]?[index].state = .failed(Self.reason(sent.reason)) }
            return
        }
        guard let index = outgoing.firstIndex(where: { $0.id == sent.id }) else { return }
        if sent.ok {
            outgoing[index].state = .sent
            refresh()
        } else {
            outgoing[index].state = .failed(Self.reason(sent.reason))
        }
    }

    /// Also how the window learns Messages was turned on or off on the phone, so it asks again
    /// from any phase, `off` and `no_permission` included.
    func changed(from device: String) {
        guard isOpen, device == deviceID else { return }
        refresh()
    }

    /// The phone came back before the Mac noticed that it was away: a text sent meanwhile went into the dead socket.
    func reconnected(from device: String) {
        guard isOpen, device == deviceID else { return }
        awaitAnswers()
        refresh()
    }

    private func awaitAnswers() { unanswered = Set(outgoing.filter { $0.state == .pending }.map(\.id)) }

    private func refresh() {
        request()
        if let selection { request(thread: selection) }
    }

    private func request(thread: Int64? = nil) {
        guard let deviceID else { return }
        if DemoMode.isOn { demoAnswer(thread: thread); return }
        Task {
            var msg: [String: Any] = ["t": "sms_request"]
            if let thread { msg["thread"] = thread }
            await Server.shared.sendSMS(msg, to: deviceID)
        }
    }

    static func reason(_ code: String?) -> String {
        switch code {
        case "off": return String(localized: "Messages is off on the phone")
        case "no_permission": return String(localized: "No SMS access on the phone")
        case "invalid": return String(localized: "Invalid number")
        case "no_service": return String(localized: "No service")
        case "offline": return String(localized: "Phone not connected")
        default: return String(localized: "Not sent")
        }
    }

    // MARK: demo

    private func demoAnswer(thread: Int64?) {
        guard let deviceID else { return }
        if let thread {
            messagesArrived(SMS.Messages(thread: thread, state: .ok, messages: DemoMode.smsMessages(thread)), from: deviceID)
        } else {
            threadsArrived(SMS.Threads(state: .ok, threads: DemoMode.smsThreads), from: deviceID)
            if let typed = DemoMode.typed { startNew(); newNumber = typed }
            if selection == nil, !composingNew, let first = threads.first { select(first.id) }
        }
    }

    /// The demo has no radio: a text to the first conversation stays pending, any other fails, so
    /// both states can be seen.
    private func demoSend(_ item: Outgoing) {
        guard let deviceID, item.thread != DemoMode.smsThreads.first?.id else { return }
        result(SMS.Sent(id: item.id, ok: false, reason: "no_service"), from: deviceID)
    }
}

// MARK: - window

/// The main window's Messages page, two panes like a small Messages.app: conversations on the
/// left, the open one on the right. The texts are held only while the page is on screen.
struct MessagesView: View {

    let query: String
    @ObservedObject private var model = Messages.shared

    var body: some View {
        HSplitView {
            threadList
            detail
                .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
                .background(.background)
        }
        .navigationTitle(title)
        .navigationSubtitle(subtitle)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { model.startNew() } label: {
                    Label("New message", systemImage: "square.and.pencil")
                }
                .help("New message")
                .keyboardShortcut("n", modifiers: .command)
                .disabled(model.phase != .ready)
            }
        }
        .onAppear { model.open() }
        .onDisappear { model.close() }
    }

    private var title: String {
        if model.composingNew { return String(localized: "New message") }
        return model.selectedThread?.title ?? String(localized: "Messages")
    }

    private var subtitle: String {
        if let thread = model.selectedThread, thread.name != nil { return thread.address }
        return model.phoneName
    }

    private var threadList: some View {
        let shown = query.isEmpty ? model.threads : model.threads.filter {
            CallBook.matches(query, name: $0.title, numbers: [$0.address]) || $0.snippet.localizedStandardContains(query)
        }
        return List(selection: Binding(get: { model.selection }, set: { model.select($0) })) {
            ForEach(shown) { thread in
                // The list's own selection, as Messages marks the open conversation; a glass card
                // under it put a second highlight inside the first.
                ThreadRow(thread: thread)
                    .tag(thread.id)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .overlay {
            if model.phase == .loading { ProgressView().accessibilityLabel(Text("Messages")).controlSize(.small) }
        }
        .emptyState(model.phase == .ready && shown.isEmpty, symbol: "message",
                    message: query.isEmpty ? String(localized: "No messages") : String(localized: "No results"))
        .softScrollEdges()
        .frame(minWidth: 220, idealWidth: 270, maxWidth: 360, maxHeight: .infinity)
    }

    @ViewBuilder
    private var detail: some View {
        switch model.phase {
        case .disconnected:
            EmptyState(symbol: "smartphone", message: String(localized: "Phone not connected"))
        case .unsupported:
            EmptyState(symbol: "message", message: String(localized: "The Google Play version of the phone app does not show messages yet"))
        case .loading:
            ProgressView().accessibilityLabel(Text("Messages"))
        case .off:
            EmptyState(symbol: "message", message: String(localized: "Turn on Messages on your phone"))
        case .noPermission:
            EmptyState(symbol: "lock", message: String(localized: "Allow SMS access on your phone"))
        case .ready:
            if model.selection != nil || model.composingNew {
                ConversationView()
            } else {
                EmptyState(symbol: "bubble.left.and.bubble.right",
                           message: String(localized: "No conversation selected"))
            }
        }
    }
}

private struct ThreadRow: View {
    let thread: SMS.Thread
    /// Increased only while the list paints its selection in the accent colour. With the reply
    /// field focused the selection is grey, and white text on it could not be read in light mode.
    @Environment(\.backgroundProminence) private var prominence
    private var detail: Color { prominence == .increased ? .white : Theme.detail }

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.medium) {
            // The accent dot beside the time marks unread.
            Initial(title: thread.title)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.tight) {
                    Text(thread.title)
                        .font(Theme.Font.heading)
                        .lineLimit(1)
                    Spacer(minLength: Theme.Space.tight)
                    if thread.unread > 0 {
                        Circle().fill(.tint).frame(width: Theme.Size.statusDot, height: Theme.Size.statusDot)
                    }
                    RelativeTime(date: thread.date)
                        .font(Theme.Font.label)
                        .foregroundStyle(detail)
                        .fixedSize()
                }
                Text(thread.snippet)
                    .font(Theme.Font.body)
                    .foregroundStyle(detail)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, Theme.Space.small)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private var label: String {
        let time = RelativeTime.string(thread.date)
        return thread.unread > 0
            ? String(localized: "\(thread.title), unread, \(time): \(thread.snippet)")
            : String(localized: "\(thread.title), \(time): \(thread.snippet)")
    }
}

// MARK: - conversation

private struct ConversationView: View {

    @ObservedObject private var model = Messages.shared
    @ObservedObject private var book = PhoneCalls.shared
    @FocusState private var numberFocused: Bool
    @State private var marked = 0
    /// The number a new message was settled on, and how often: each time the keyboard goes on to the text.
    @State private var addressed = (number: "", times: 0)

    /// Nobody more to suggest once the number is somebody's.
    private var found: [CallBook.Suggestion] {
        model.composingNew && book.name(of: model.newNumber) == nil ? CallBook.suggestions(model.newNumber, in: book.contacts) : []
    }

    private func pick(_ person: CallBook.Suggestion) {
        model.address(to: person.number.number)
        settle()
    }

    private func settle() { addressed = (model.newNumber, addressed.times + 1) }

    var body: some View {
        let found = found
        let bubbles = model.bubbles
        let sender = model.selectedThread?.title ?? model.address
        VStack(spacing: 0) {
            if model.composingNew {
                to(found)
                    .onAppear { book.open() }
                    .onDisappear { book.close() }
                Divider()
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: Theme.Space.tight) {
                        ForEach(Array(bubbles.enumerated()), id: \.element.id) { index, bubble in
                            if SMS.startsGroup(previous: index > 0 ? bubbles[index - 1].date : nil, current: bubble.date) {
                                Text(Self.stamp(bubble.date))
                                    .font(Theme.Font.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, Theme.Space.small)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            row(bubble, sender: sender).id(bubble.id)
                        }
                    }
                    .padding(Theme.inset)
                }
                .defaultScrollAnchor(.bottom)
                .onChange(of: bubbles.last?.id) { _, last in
                    if let last { proxy.scrollTo(last, anchor: .bottom) }
                }
            }
            .overlay {
                if model.conversationLoading && bubbles.isEmpty { ProgressView().accessibilityLabel(Text("Messages")).controlSize(.small) }
                if model.composingNew, found.isEmpty, model.newNumber.contains(where: \.isLetter) { nobody }
            }
            .overlay(alignment: .top) {
                if !found.isEmpty { ContactSuggestions(found: found, marked: marked, pick: pick) }
            }
            Divider()
            Composer(model: model, draft: model.draft, times: addressed.times,
                     ready: !model.composingNew || !model.newNumber.isEmpty && model.newNumber == addressed.number)
        }
        .onAppear { if model.composingNew { numberFocused = true } }
        .onChange(of: model.composingNew) { _, new in if new { numberFocused = true } }
    }

    /// Why a typed name finds no one.
    @ViewBuilder
    private var nobody: some View {
        switch book.contactsPhase {
        case .ready: EmptyState(symbol: "person.crop.circle", message: String(localized: "No results"))
        case .off: EmptyState(symbol: "person.crop.circle", message: String(localized: "On your phone, open AndroMac → Settings → Calls and turn on Recent calls and contacts"))
        case .noPermission: EmptyState(symbol: "lock", message: String(localized: "On your phone, open AndroMac → Settings → Calls and allow access"))
        case .disconnected, .unsupported, .loading: EmptyView()
        }
    }

    private func to(_ found: [CallBook.Suggestion]) -> some View {
        HStack(spacing: Theme.Space.small) {
            Text("To:").foregroundStyle(.secondary)
            TextField("Name or number", text: $model.newNumber)
                .textFieldStyle(.plain)
                .focused($numberFocused)
                .marksSuggestions(found, $marked)
                .onSubmit { if found.indices.contains(marked) { pick(found[marked]) } else if model.canReply { settle() } }
                .onChange(of: model.newNumber) { marked = 0 }
                .accessibilityLabel("To")
            if let name = book.name(of: model.newNumber) {
                Text(verbatim: name).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .font(Theme.Font.body)
        .padding(.horizontal, Theme.inset)
        .padding(.vertical, Theme.Space.small)
    }

    @ViewBuilder
    private func row(_ bubble: Messages.Bubble, sender: String) -> some View {
        switch bubble {
        case .message(let m):
            BubbleView(text: m.body, outgoing: m.outgoing, date: m.date, sender: sender,
                       note: m.status == .pending ? String(localized: "Sending…")
                           : m.status == .failed ? String(localized: "Not sent") : nil,
                       failed: m.status == .failed, retry: nil)
        case .local(let o):
            switch o.state {
            case .pending:
                BubbleView(text: o.body, outgoing: true, date: o.date, sender: sender,
                           note: String(localized: "Sending…"), failed: false, retry: nil)
            case .sent:
                BubbleView(text: o.body, outgoing: true, date: o.date, sender: sender,
                           note: nil, failed: false, retry: nil)
            case .failed(let reason):
                BubbleView(text: o.body, outgoing: true, date: o.date, sender: sender,
                           note: reason, failed: true, retry: { model.retry(o.id) })
            }
        }
    }

    /// The time alone today, the day and time before.
    static func stamp(_ date: Date) -> String {
        Calendar.current.isDateInToday(date)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
    }
}

/// The reply field and Send. It watches the draft, which the rest of the conversation does not.
private struct Composer: View {

    @ObservedObject var model: Messages
    @ObservedObject var draft: Messages.Draft
    /// `ConversationView.addressed`; not ready while the address still has the keyboard.
    let times: Int
    let ready: Bool
    @State private var composeHeight: CGFloat = ComposeField.minHeight

    @ViewBuilder
    var body: some View {
        if !model.canReply && !model.composingNew {
            Text("Can’t reply to this sender")
                .font(Theme.Font.body)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(Theme.inset)
        } else {
            let canSend = model.canSend
            HStack(alignment: .bottom, spacing: Theme.Space.small) {
                ComposeField(text: $draft.text, height: $composeHeight,
                             placeholder: String(localized: "Text message"),
                             focusKey: "\(model.selection ?? -1) \(times)", focusNow: ready,
                             submit: model.send)
                    .frame(height: composeHeight)
                    .padding(.horizontal, Theme.Space.small)
                    .glassSurface(in: Capsule())
                Button(action: model.send) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                        .foregroundStyle(canSend ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary.opacity(0.5)))
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .help("Send")
                .accessibilityLabel("Send")
            }
            .padding(Theme.inset)
            .overlay(alignment: .topTrailing) { counter }
        }
    }

    /// Only near the limit, where it helps.
    @ViewBuilder
    private var counter: some View {
        let count = draft.text.utf16.count
        if count > SMS.maxBody - 200 {
            Text(verbatim: "\(count)/\(SMS.maxBody)")
                .font(Theme.Font.caption.monospacedDigit())
                .foregroundStyle(count > SMS.maxBody ? Color.red : Color.secondary)
                .padding(.trailing, Theme.inset + 32)
                .padding(.top, Theme.Space.hair)
        }
    }
}

private struct BubbleView: View {
    let text: String
    let outgoing: Bool
    let date: Date
    let sender: String
    let note: String?
    let failed: Bool
    let retry: (() -> Void)?
    @AppStorage(AppTheme.accentKey) private var accent = ""

    var body: some View {
        VStack(alignment: outgoing ? .trailing : .leading, spacing: Theme.Space.hair) {
            LinkedText(text: text)
                .font(Theme.Font.body)
                .textSelection(.enabled)
                .foregroundStyle(outgoing ? AppTheme.onAccent(accent) : Color.primary)
                .tint(outgoing ? AppTheme.onAccent(accent) : nil)
                .padding(.horizontal, Theme.Space.medium)
                .padding(.vertical, Theme.Space.small)
                .background(outgoing ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary.opacity(0.18)),
                            in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
                .opacity(note != nil && !failed ? 0.7 : 1)
                .contextMenu {
                    TextLinks(text: text)
                    Button("Copy Text", systemImage: "doc.on.doc") { Task { await ClipboardWatcher.shared.restore(text) } }
                }
                .frame(maxWidth: 440, alignment: outgoing ? .trailing : .leading)
                .accessibilityLabel(label)
            if let note {
                HStack(spacing: Theme.Space.tight) {
                    if failed { Image(systemName: "exclamationmark.circle.fill") }
                    Text(note)
                    if let retry {
                        Button(action: retry) {
                            Text("Retry").frame(minHeight: Theme.Size.actionRow).contentShape(Rectangle())
                        }
                        .buttonStyle(.link)
                    }
                }
                .font(Theme.Font.caption)
                .foregroundStyle(failed ? Color.red : Color.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: outgoing ? .trailing : .leading)
    }

    private var label: String {
        let time = date.formatted(date: .omitted, time: .shortened)
        return outgoing
            ? String(localized: "You, \(time): \(text)")
            : String(localized: "\(sender), \(time): \(text)")
    }
}

/// The compose field: Return sends, Shift-Return or Option-Return starts a new line. SwiftUI's
/// vertical `TextField` cannot tell those apart, so this is a plain `NSTextView`.
private struct ComposeField: NSViewRepresentable {

    static let minHeight: CGFloat = 30
    static let maxHeight: CGFloat = 120

    @Binding var text: String
    @Binding var height: CGFloat
    let placeholder: String
    /// The conversation it belongs to; a new one takes the keyboard focus.
    let focusKey: String
    let focusNow: Bool
    let submit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let view = scroll.documentView as! NSTextView
        view.delegate = context.coordinator
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.font = Coordinator.font
        view.textContainerInset = NSSize(width: 0, height: 7)
        view.setAccessibilityLabel(placeholder)
        view.setAccessibilityPlaceholderValue(placeholder)
        context.coordinator.placeholder.stringValue = placeholder
        context.coordinator.attachPlaceholder(to: view)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        guard let view = scroll.documentView as? NSTextView else { return }
        if view.string != text {
            view.string = text
            coordinator.textChanged(view)
        }
        if focusNow, coordinator.focusedKey != focusKey {
            coordinator.focusedKey = focusKey
            let byKeyboard = NSApp.currentEvent.map { $0.type == .keyDown || $0.type == .keyUp } ?? false
            DispatchQueue.main.async {
                // Arrow keys walk through the conversations: the list keeps the focus.
                if byKeyboard, view.window?.firstResponder is NSTableView { return }
                view.window?.makeFirstResponder(view)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        static let font = NSFont.systemFont(ofSize: 13)
        var parent: ComposeField
        var focusedKey: String?
        let placeholder = NSTextField(labelWithString: "")

        init(_ parent: ComposeField) { self.parent = parent }

        func attachPlaceholder(to view: NSTextView) {
            placeholder.font = Self.font
            placeholder.textColor = .placeholderTextColor
            placeholder.translatesAutoresizingMaskIntoConstraints = false
            placeholder.setAccessibilityElement(false)
            view.addSubview(placeholder)
            NSLayoutConstraint.activate([
                placeholder.leadingAnchor.constraint(equalTo: view.leadingAnchor,
                                                     constant: view.textContainer?.lineFragmentPadding ?? 5),
                placeholder.topAnchor.constraint(equalTo: view.topAnchor, constant: view.textContainerInset.height),
            ])
        }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent.text = view.string
            textChanged(view)
        }

        func textChanged(_ view: NSTextView) {
            placeholder.isHidden = !view.string.isEmpty
            // Grows with the text up to a few lines, then scrolls.
            let padding = view.textContainer?.lineFragmentPadding ?? 5
            let width = max(view.bounds.width - padding * 2, 50)
            var text = view.string
            if text.isEmpty || text.hasSuffix("\n") { text += " " }
            let used = (text as NSString).boundingRect(
                with: NSSize(width: width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin], attributes: [.font: Self.font]
            ).height
            let height = min(max(ceil(used) + view.textContainerInset.height * 2, ComposeField.minHeight),
                             ComposeField.maxHeight)
            if height != parent.height {
                let binding = parent.$height
                DispatchQueue.main.async { binding.wrappedValue = height }
            }
        }

        func textView(_ view: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.insertNewline(_:)), !view.hasMarkedText() else { return false }
            let flags = NSApp.currentEvent?.modifierFlags ?? []
            if flags.contains(.shift) || flags.contains(.option) {
                view.insertNewlineIgnoringFieldEditor(nil)
            } else {
                parent.submit()
            }
            return true
        }
    }
}
