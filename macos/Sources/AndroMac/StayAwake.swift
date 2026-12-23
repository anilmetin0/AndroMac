// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import IOKit.pwr_mgt

/// Settings → Away from home → Keep this Mac awake on power. macOS honours this assertion only on
/// power, so nothing here watches the charger; on battery the Mac sleeps as always.
@MainActor
enum StayAwake {
    private static var assertion = IOPMAssertionID(kIOPMNullAssertionID)

    static func apply() {
        let on = Store.shared.stayAwake && !DemoMode.isOn, held = assertion != IOPMAssertionID(kIOPMNullAssertionID)
        if on, !held {
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                        "Reachable by the phone away from home" as CFString, &assertion)
        } else if !on, held {
            IOPMAssertionRelease(assertion)
            assertion = IOPMAssertionID(kIOPMNullAssertionID)
        }
    }
}
