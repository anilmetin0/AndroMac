// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// The row an arrow key goes to: one up or down and no further than the ends, or the first or last
/// one when none is selected.
package func listStep<ID: Equatable>(_ ids: [ID], from current: ID?, by step: Int) -> ID? {
    guard let at = ids.firstIndex(where: { $0 == current }) else { return step > 0 ? ids.first : ids.last }
    return ids[min(max(at + step, 0), ids.count - 1)]
}

/// Group newest day first, preserving row order even when updates arrive out of order.
@inlinable
package func historyDays<Entry>(_ entries: [Entry], calendar: Calendar = .current, date: (Entry) -> Date)
    -> [(day: Date, entries: [Entry])] {
    let zone = calendar.timeZone
    var last: DateInterval?
    var offset = 0
    return Dictionary(grouping: entries) { entry in
        let time = date(entry)
        let current = zone.secondsFromGMT(for: time)
        // A clock change near midnight can put the same instant in overlapping day intervals.
        if let last, offset == current, last.duration == 86_400, time >= last.start, time < last.end {
            return last.start
        }
        offset = current
        last = calendar.dateInterval(of: .day, for: time)
        return last?.start ?? calendar.startOfDay(for: time)
    }
    .map { (day: $0.key, entries: $0.value) }
    .sorted { $0.day > $1.day }
}
