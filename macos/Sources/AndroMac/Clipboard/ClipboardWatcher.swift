// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import Foundation

/// The clipboard bridge (Mac side).
///
/// macOS posts no notification when the clipboard changes; polling `NSPasteboard.changeCount` is
/// the only way. It is cheap enough to live with: the poll is a single Mach
/// call, it touches no disk, network or radio, and it runs only while the phone is CONNECTED.
///
/// The poll runs only while it can matter: a phone is connected, automatic sending is on, and the
/// screen is awake and unlocked. Nobody copies on a locked or sleeping Mac, and a MacBook on
/// battery should not be woken twice a second for nothing. The sleep carries a tolerance so
/// the system can fold these wake-ups into others.
///
/// A copy follows ⌘ or a click, so for a few seconds after either the poll runs faster and a copy
/// leaves almost at once; an untouched Mac is looked at every two seconds.
actor ClipboardWatcher {

    static let shared = ClipboardWatcher()

    private var task: Task<Void, Never>?
    private var lastChangeCount: Int = NSPasteboard.general.changeCount
    /// Echo breaker: the most recent texts we wrote to the clipboard ourselves.
    ///
    /// A single value is not enough. In some environments the clipboard is bridged in both
    /// directions (the Android emulator's clipboard sharing works that way) and the same text comes
    /// back several times in a row; a single-value guard resets on the first match and the
    /// ping-pong begins. So we keep a small window instead.
    /// For a few seconds only: copying the same text again later is a new copy and goes out.
    private var recentlyWritten: [(text: String, at: Date)] = []
    private let echoWindow = 5
    private let echoSeconds: TimeInterval = 10

    /// A phone wants the clipboard. Whatever was copied before this is not sent.
    ///
    /// Except after a short drop: the phone's link often goes and comes back within seconds, and a
    /// copy made in between would otherwise be lost without a word. The phone does the same.
    /// Only for that same phone, and never after a Disconnect: then it was meant to stay here.
    func startWatching(for phone: String) {
        let back = lost.map { $0.phone == phone && -$0.at.timeIntervalSinceNow < 60 } ?? false
        wanted = true
        observeScreen()
        refresh(keepingCopies: back)
    }

    /// `dropped`: the phone whose link went without anyone asking for it. `unanswered`: it was silent before that,
    /// so the last copy may have gone into the dead link; it goes again with the next one.
    func stopWatching(dropped phone: String? = nil, unanswered: Bool = false) {
        if unanswered, let sent, sent.count == lastChangeCount, -sent.at.timeIntervalSinceNow < 60 { lastChangeCount -= 1 }
        sent = nil
        lost = task == nil ? nil : phone.map { ($0, Date()) }
        wanted = false
        refresh()
    }

    private var lost: (phone: String, at: Date)?
    /// The copy last sent by itself.
    private var sent: (count: Int, at: Date)?

    /// Start or stop the poll to match the conditions above. Settings call it when a switch moves.
    func refresh(keepingCopies: Bool = false) {
        let allowed = !displayAsleep && !locked && Store.shared.syncClipboard && Store.shared.clipboardAutoSend
        // Locked, or sending switched off, during a drop: what was copied then stays here.
        if !allowed || wanted { lost = nil }
        let run = wanted && allowed
        if run, task == nil {
            // Whatever was copied while the poll was off (auto-send switched off, the screen
            // locked) is not sent when it comes back: the user may have copied a password under
            // "Only when I ask" precisely so it would not go.
            if !keepingCopies { lastChangeCount = NSPasteboard.general.changeCount }
            task = Task { [weak self] in
                while !Task.isCancelled {
                    let wait = Self.wait
                    try? await Task.sleep(for: .milliseconds(wait), tolerance: .milliseconds(wait / 4))
                    await self?.poll()
                }
            }
        } else if !run {
            task?.cancel()
            task = nil
        }
    }

    /// Milliseconds to the next look.
    private static var wait: Int {
        func since(_ type: CGEventType) -> TimeInterval { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type) }
        if copying.contains(where: { since($0) < 3 }) { return 150 }
        return since(anyInput) < 10 ? 500 : 2_000
    }

    /// What a copy begins or ends with: ⌘, or a click. Typing, scrolling and moving the pointer copy nothing.
    private static let copying: [CGEventType] = [.flagsChanged, .leftMouseUp, .rightMouseUp]
    /// `kCGAnyInputEventType`, which Swift does not import.
    private static let anyInput = CGEventType(rawValue: ~0)!

    private var wanted = false
    private var displayAsleep = false
    private var locked = false
    private var observingScreen = false

    private func setScreen(asleep: Bool? = nil, locked: Bool? = nil) {
        if let asleep { displayAsleep = asleep }
        if let locked { self.locked = locked }
        refresh()
        let awake = !displayAsleep && !self.locked
        Task { @MainActor in DoNotDisturb.shared.poll(awake) }
    }

    /// Display sleep comes from NSWorkspace, the lock screen only as a distributed notification.
    func observeScreen() {
        guard !observingScreen else { return }
        observingScreen = true
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        let events: [(NotificationCenter, Notification.Name, Bool?, Bool?)] = [
            (workspace, NSWorkspace.screensDidSleepNotification, true, nil),
            (workspace, NSWorkspace.screensDidWakeNotification, false, nil),
            (distributed, Notification.Name("com.apple.screenIsLocked"), nil, true),
            (distributed, Notification.Name("com.apple.screenIsUnlocked"), nil, false),
        ]
        for (center, name, asleep, locked) in events {
            _ = center.addObserver(forName: name, object: nil, queue: nil) { _ in
                Task { await ClipboardWatcher.shared.setScreen(asleep: asleep, locked: locked) }
            }
        }
    }

    /// Clipboard content arriving from the phone — write it locally and arm the echo breaker.
    /// A code or password the phone marked sensitive is pasted with `ConcealedType`, so clipboard
    /// managers skip it, and stays out of our history.
    func applyFromPhone(_ text: String, sensitive: Bool = false) async {
        writeLocally(text, concealed: sensitive)
        guard !sensitive else { return }
        await MainActor.run { ClipboardHistory.shared.record(text, direction: .received) }
    }

    /// Ask the connected phones to send what is on their clipboard.
    ///
    /// Android forbids a background app from reading the clipboard, so the phone can never push a
    /// copy on its own — but it can answer a question. This is that question, and it is what makes
    /// "copy on the phone, paste on the Mac" work without touching the phone: the panel asks when
    /// it opens, the phone reads through its invisible helper activity and replies.
    ///
    /// Only the phone the panel is showing is asked; every other phone would wake its radio and
    /// launch an activity for an answer nobody looks at. Throttled: opening and closing the panel
    /// quickly is one request, not five. The phone itself ignores a request while
    /// its screen is off. The throttle is short: a second copy on the phone a few seconds later
    /// must still come across when the panel opens again.
    func requestFromPhones() async {
        guard Store.shared.syncClipboard, Store.shared.clipboardPull else { return }
        if let lastRequest, Date().timeIntervalSince(lastRequest) < 2 { return }
        lastRequest = Date()
        guard let peer = await MainActor.run(body: { AppState.shared.focusedDevice?.id }) else { return }
        await Server.shared.send(["t": "clipboard_request"], to: peer)
    }

    private var lastRequest: Date?

    /// Send a text from the history to the phone manually (works even when auto-send is off).
    @discardableResult
    func sendManually(_ text: String) async -> Bool {
        let message = ClipboardMessage(text)
        rememberWritten(message.text)          // echo breaker: reading it back must not send it again
        let sent = await Server.shared.sendToClipboardTargets(message)
        if sent { await MainActor.run { ClipboardHistory.shared.record(message.text, direction: .sent) } }
        return sent
    }

    /// Send what is on the clipboard now, under the same rules for passwords as a copy that goes by itself.
    func sendCurrent() async {
        let pb = NSPasteboard.general
        let sensitive = Self.isConcealed(pb.types ?? [])
        guard !sensitive || !Store.shared.clipboardSkipSensitive,
              let text = pb.string(forType: .string), !text.isEmpty else { return NSSound.beep() }
        guard sensitive else { _ = await sendManually(text); return }
        await Server.shared.sendToClipboardTargets(ClipboardMessage(text, sensitive: true))
    }

    /// Put an item from the history back on the clipboard. It is NOT SENT AGAIN to the phone: the
    /// user restored it to use on the Mac, and the phone already had it.
    func restore(_ text: String) {
        writeLocally(text)
    }

    private func writeLocally(_ text: String, concealed: Bool = false) {
        rememberWritten(text)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        if concealed { pb.setString("", forType: Self.concealed) }
        lastChangeCount = pb.changeCount
    }

    private func rememberWritten(_ text: String) {
        recentlyWritten.removeAll { $0.text == text }
        recentlyWritten.append((text, Date()))
        if recentlyWritten.count > echoWindow { recentlyWritten.removeFirst() }
    }

    /// Is this clipboard marked "do not record"?
    ///
    /// Password managers and anything else with something to hide flag the pasteboard with the
    /// de-facto types from nspasteboard.org, which every clipboard manager on macOS honours:
    /// `ConcealedType` for secrets, `TransientType` for content that was never meant to be kept.
    /// Syncing either one to a phone would be the worst kind of leak — the Mac's password ends up
    /// in the phone's clipboard, and the phone is the device that gets handed to other people.
    ///
    /// This is the Mac-side twin of the phone's `EXTRA_IS_SENSITIVE` check. It was missing, so
    /// PROTOCOL §5's "sensitive content is never sent" only held in the phone → Mac direction.
    static func isConcealed(_ types: [NSPasteboard.PasteboardType]) -> Bool {
        types.contains(concealed) || types.contains(transient)
    }

    private static let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
    private static let transient = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    private func poll() async {
        let pb = NSPasteboard.general
        let current = pb.changeCount
        // The settings are read only after a copy: reading them cost more than the look itself.
        guard current != lastChangeCount, !Task.isCancelled, Store.shared.syncClipboard, Store.shared.clipboardAutoSend else { return }

        // `changeCount` INCREASES on the `clearContents()` call — the content may not be written
        // yet. If we advanced the counter here we would miss that clipboard forever: on the next
        // poll the counter matches and the text is never sent. So we first check that there is content.
        guard let types = pb.types, !types.isEmpty else { return }
        lastChangeCount = current

        let sensitive = Self.isConcealed(types)
        guard !sensitive || !Store.shared.clipboardSkipSensitive else { return }
        guard let text = pb.string(forType: .string), !text.isEmpty else { return }
        guard !recentlyWritten.contains(where: { $0.text == text && -$0.at.timeIntervalSinceNow < echoSeconds }) else { return }

        let message = ClipboardMessage(text, sensitive: sensitive)
        guard await Server.shared.sendToClipboardTargets(message) else { return }
        sent = (current, Date())
        // A link that died unnoticed takes a copy without a word: the phone has to answer after it.
        await Server.shared.askClipboardTargets()
        guard !sensitive else { return }
        await MainActor.run {
            ClipboardHistory.shared.record(message.text, direction: .sent)
        }
    }
}
