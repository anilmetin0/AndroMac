// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct HistoryDaysTests {
    @Test func arrowsStepThroughTheRowsAndStopAtTheEnds() {
        let rows = ["a", "b", "c"]
        #expect(listStep(rows, from: "a", by: 1) == "b")
        #expect(listStep(rows, from: "c", by: 1) == "c")
        #expect(listStep(rows, from: "a", by: -1) == "a")
        #expect(listStep(rows, from: nil, by: 1) == "a")
        // The selected row was removed or filtered out.
        #expect(listStep(rows, from: "gone", by: -1) == "c")
        #expect(listStep([String](), from: "a", by: 1) == nil)
    }

    @Test func groupingMatchesCalendarAcrossMidnightAndClockChanges() throws {
        for (zone, epoch) in [
            ("UTC", 1_704_067_200), ("America/New_York", 1_710_054_000),
            ("America/New_York", 1_730_613_600), ("Pacific/Apia", 1_325_239_200),
            ("America/Goose_Bay", 972_788_460), ("America/Montreal", -1_601_753_400)
        ] {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try #require(TimeZone(identifier: zone))
            let dates = [-86400, -3600, -60, -1, 0, 1, 1800, 3600, 86400].map {
                Date(timeIntervalSince1970: Double(epoch + $0))
            }
            let rows = dates + dates.reversed()
            let expected = Dictionary(grouping: rows) { calendar.startOfDay(for: $0) }
            let groups = historyDays(rows, calendar: calendar, date: { $0 })
            #expect(groups.map(\.day) == expected.keys.sorted(by: >))
            for group in groups {
                #expect(group.entries == expected[group.day])
            }
        }
    }
}
