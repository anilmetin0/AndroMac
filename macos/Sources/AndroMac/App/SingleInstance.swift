// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AppKit

/// One AndroMac per user. A second copy, a dev build next to the installed one or a second
/// double-click on a different path, would advertise a second Bonjour service, fight the first
/// over the phone and ask for the Keychain again. It hands over to the running copy and quits.
enum SingleInstance {

    /// Posted by a copy that is about to quit; the running copy answers by opening its window.
    static let showRequest = Notification.Name("dev.andromac.show")

    /// False when another copy is running. Restart and the updater start the new copy only after
    /// the old one's PID is gone, but LaunchServices can list it for a moment longer, so a copy
    /// found here is looked for once more half a second later before this one gives way.
    static func claim() -> Bool {
        guard let id = Bundle.main.bundleIdentifier else { return true }
        let me = ProcessInfo.processInfo.processIdentifier
        // The phone's window runs from inside the app and answers to the same name. One left behind by a
        // crash kept AndroMac from starting again, and nothing in the app could close it any more.
        let mirror = Bundle.main.bundleURL.appending(path: "Contents/MacOS/scrcpy").standardizedFileURL
        let other = {
            NSRunningApplication.runningApplications(withBundleIdentifier: id)
                .contains { $0.processIdentifier != me && !$0.isTerminated && $0.executableURL?.standardizedFileURL != mirror }
        }
        var running = other()
#if APPSTORE
        let tries = 12      // Restart starts this copy before the old one has said goodbye to the phones
#else
        let tries = 1
#endif
        for _ in 0..<tries where running {
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
            running = other()
        }
        if running {
            DistributedNotificationCenter.default()
                .postNotificationName(showRequest, object: nil, deliverImmediately: true)
        }
        if !running {
            for left in NSRunningApplication.runningApplications(withBundleIdentifier: id)
            where left.executableURL?.standardizedFileURL == mirror { kill(left.processIdentifier, SIGTERM) }
#if !APPSTORE
            // And what watches the phone's touchscreen (`ScreenMirror.wake`): without its AndroMac it went on for hours.
            let watchers = Process()
            watchers.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
            watchers.arguments = ["-P", "1", "-U", String(getuid()), "-f", "/adb -s [^ ]+ shell -tt getevent -lq$"]
            try? watchers.run()
#endif
        }
        return !running
    }
}
