// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit

/// Music or Spotify, running on this Mac, through Apple Events. Fixed codes and a number, never a
/// script, so nothing a phone sends is ever run. Each call waits for its answer: only inside `run`.
struct MacPlayer: Sendable {
    let id: String
    let name: String
    /// Events go to the process, not to the bundle identifier: that can never open a player.
    private let pid: pid_t

    /// nil while it is not running.
    init?(_ id: String) {
#if APPSTORE
        // Spotify offers no scripting access group, so a sandboxed app may only hear what it plays.
        guard id == "com.apple.Music" else { return nil }
#endif
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else { return nil }
        self.init(id: id, name: app.localizedName ?? id, pid: app.processIdentifier)
    }

    init(id: String, name: String, pid: pid_t) { (self.id, self.name, self.pid) = (id, name, pid) }

    private static let queue = DispatchQueue(label: "dev.andromac.player", qos: .userInitiated)

    /// One after the other, away from the main thread.
    static func run<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { done in queue.async { done.resume(returning: work()) } }
    }

    /// Automation in Privacy & Security, which macOS keeps for each player apart.
    func grant(asking: Bool) -> SystemPermissions.Grant {
        let target = NSAppleEventDescriptor(processIdentifier: pid)
        return switch Int(AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, asking)) {
        case Int(noErr): .allowed
        case errAEEventWouldRequireUserConsent: .notAsked
        case errAEEventNotPermitted: .denied
        default: .checking
        }
    }

    /// Seconds into the song: `player position`, the same in both players' dictionaries.
    func position() -> Double? {
        value("pPos")?.doubleValue
    }

    /// A property of the application itself.
    private func value(_ name: String) -> NSAppleEventDescriptor? {
        let event = event("core", "getd")
        event.setParam(Self.property(name), forKeyword: keyDirectObject)
        return send(event)?.paramDescriptor(forKeyword: keyDirectObject)
    }

    private func setting(_ name: String, to value: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let event = event("core", "setd")
        event.setParam(Self.property(name), forKeyword: keyDirectObject)
        event.setParam(value, forKeyword: keyAEData)
        return event
    }

    private var spotify: Bool { id == "com.spotify.client" }

    /// Shuffle and repeat.
    func order() -> MacTrack.Order? {
        guard let shuffle = value(spotify ? "pShu" : "pShE")?.booleanValue, let again = value(spotify ? "pRep" : "pRpt") else { return nil }
        if spotify { return .init(shuffle: shuffle, repeats: again.booleanValue ? .all : .off) }
        return .init(shuffle: shuffle, repeats: Self.repeats.first { Self.code($0.value) == again.enumCodeValue }?.key ?? .off)
    }

    private static let repeats: [MacTrack.Order.Repeat: String] = [.off: "kRpO", .all: "kAll", .one: "kRp1"]

    func press(_ key: MacCommand.MediaKey) -> Bool {
        // Back, as the key on a keyboard: to the start of the song first.
        let event: NSAppleEventDescriptor? = switch key {
        case .play: spotify ? event("spfy", "PlPs") : event("hook", "PlPs")
        case .next: spotify ? event("spfy", "Next") : event("hook", "Next")
        case .previous: spotify ? event("spfy", "Prev") : event("hook", "Back")
        case .shuffle, .repeat:
            order().map { now in
                if key == .shuffle { return setting(spotify ? "pShu" : "pShE", to: .init(boolean: !now.shuffle)) }
                let next = now.repeats.next(one: !spotify)
                return spotify ? setting("pRep", to: .init(boolean: next != .off)) : setting("pRpt", to: .init(enumCode: Self.code(Self.repeats[next]!)))
            }
        }
        guard let event else { return false }
        return send(event) != nil
    }

    func seek(to seconds: Double) {
        _ = send(setting("pPos", to: .init(double: seconds)))
    }

    /// The song's cover. Spotify has only its address on the internet, which AndroMac does not open.
    func cover() -> Data? {
        guard id == "com.apple.Music" else { return nil }
        let first = Self.specifier("cArt", form: "indx", .init(int32: 1), of: Self.property("pTrk"))
        let event = event("core", "getd")
        event.setParam(Self.property("pRaw", of: first), forKeyword: keyDirectObject)
        return (send(event)?.paramDescriptor(forKeyword: keyDirectObject)?.data).flatMap(NotificationImage.cover)
    }

    private static func property(_ name: String, of owner: NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor {
        specifier("prop", form: "prop", .init(typeCode: code(name)), of: owner)
    }

    private static func specifier(_ kind: String, form: String, _ which: NSAppleEventDescriptor, of owner: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(.init(typeCode: code(kind)), forKeyword: AEKeyword(keyAEDesiredClass))
        record.setDescriptor(owner, forKeyword: AEKeyword(keyAEContainer))
        record.setDescriptor(.init(enumCode: code(form)), forKeyword: AEKeyword(keyAEKeyForm))
        record.setDescriptor(which, forKeyword: AEKeyword(keyAEKeyData))
        return record.coerce(toDescriptorType: typeObjectSpecifier) ?? record
    }

    private static func code(_ text: String) -> FourCharCode { text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }

    private func event(_ suite: String, _ name: String) -> NSAppleEventDescriptor {
        NSAppleEventDescriptor(
            eventClass: Self.code(suite), eventID: Self.code(name), targetDescriptor: .init(processIdentifier: pid),
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
    }

    /// nil when the player refused it or did not answer.
    private func send(_ event: NSAppleEventDescriptor) -> NSAppleEventDescriptor? {
        guard let reply = try? event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 2),
              (reply.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value ?? 0) == 0 else { return nil }
        return reply
    }
}
