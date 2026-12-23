// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Foundation
import IOKit.ps

enum MacPowerSource {
    static func battery() -> MacBattery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let values = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  values[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  values[kIOPSIsPresentKey] as? Bool == true,
                  let current = values[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = values[kIOPSMaxCapacityKey] as? Int,
                  maximum > 0, (0...maximum).contains(current),
                  let charging = values[kIOPSIsChargingKey] as? Bool,
                  let power = values[kIOPSPowerSourceStateKey] as? String else { continue }
            let percent = Int((100 * Double(current) / Double(maximum)).rounded())
            return MacBattery(level: percent, charging: charging, onAC: power == kIOPSACPowerValue,
                              minutesLeft: values[charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int)
        }
        return nil
    }
}
