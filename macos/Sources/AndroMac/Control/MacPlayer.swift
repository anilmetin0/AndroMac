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

    /// Seconds into the song.
    func position() -> Double? {
        let event = event("core", "getd")
        event.setParam(Self.playerPosition, forKeyword: keyDirectObject)
        return send(event)?.paramDescriptor(forKeyword: keyDirectObject)?.doubleValue
    }

    func press(_ key: MacCommand.MediaKey) -> Bool {
        let spotify = id == "com.spotify.client"
        // Back, as the key on a keyboard: to the start of the song first.
        let event = switch key {
        case .play: spotify ? event("spfy", "PlPs") : event("hook", "PlPs")
        case .next: spotify ? event("spfy", "Next") : event("hook", "Next")
        case .previous: spotify ? event("spfy", "Prev") : event("hook", "Back")
        }
        return send(event) != nil
    }

    func seek(to seconds: Double) {
        let event = event("core", "setd")
        event.setParam(Self.playerPosition, forKeyword: keyDirectObject)
        event.setParam(NSAppleEventDescriptor(double: seconds), forKeyword: keyAEData)
        _ = send(event)
    }

    /// `player position` of the application, the same in both players' dictionaries.
    private static var playerPosition: NSAppleEventDescriptor {
        let property = NSAppleEventDescriptor.record()
        property.setDescriptor(.init(typeCode: code("prop")), forKeyword: AEKeyword(keyAEDesiredClass))
        property.setDescriptor(.null(), forKeyword: AEKeyword(keyAEContainer))
        property.setDescriptor(.init(enumCode: code("prop")), forKeyword: AEKeyword(keyAEKeyForm))
        property.setDescriptor(.init(typeCode: code("pPos")), forKeyword: AEKeyword(keyAEKeyData))
        return property.coerce(toDescriptorType: typeObjectSpecifier) ?? property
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
