// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct LiveActivityTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func activity(_ fields: [String: Any]) -> LiveActivity? {
        LiveActivity(["id": "k", "app": "Clock", "pkg": "com.clock"].merging(fields) { $1 }, now: now)
    }

    @Test func countdownRunsOnThisMacsClock() throws {
        let tea = try #require(activity(["timer": ["ms": 249_000.0, "down": true]]))
        // Android rounds its own chronometer down.
        #expect(tea.clock(at: now.addingTimeInterval(0.5)) == "4:08")
        #expect(tea.clock(at: now.addingTimeInterval(8.5)) == "4:00")
        #expect(tea.clock(at: now.addingTimeInterval(254)) == "0:00")
        #expect(tea.nextTick(after: now.addingTimeInterval(254)) == nil)
        #expect(tea.ticks)
    }

    @Test func stopwatchCountsUp() throws {
        let run = try #require(activity(["timer": ["ms": 3_723_900.0, "down": false]]))
        #expect(run.clock(at: now) == "1:02:03")
        #expect(run.clock(at: now.addingTimeInterval(60)) == "1:03:03")
    }

    @Test func ticksOnTheSecond() throws {
        let tea = try #require(activity(["timer": ["ms": 9_400.0, "down": true]]))
        let tick = try #require(tea.nextTick(after: now))
        #expect(abs(tick - 0.4) < 0.001)
        #expect(tea.clock(at: now) == "0:09" && tea.clock(at: now.addingTimeInterval(tick)) == "0:08")
        let run = try #require(activity(["timer": ["ms": 3_400.0, "down": false]]))
        #expect(abs(try #require(run.nextTick(after: now)) - 0.6) < 0.001)
        #expect(activity(["progress": 5])?.nextTick(after: now) == nil)
    }

    @Test func pausedTimerStands() throws {
        let paused = try #require(activity(["timer": ["ms": 7_000.0, "down": true, "paused": true]]))
        #expect(paused.clock(at: now.addingTimeInterval(500)) == "0:07")
        #expect(!paused.ticks)
    }

    @Test func menuBarTextPrefersThePhonesOwn() throws {
        let all: [String: Any] = ["short": "5 min", "progress": 40, "timer": ["ms": 1000.0, "down": true]]
        #expect(activity(all)?.compact(at: now) == "5 min")
        #expect(activity(["progress": 40, "timer": ["ms": 1500.0, "down": true]])?.compact(at: now) == "0:01")
        #expect(activity(["progress": 29])?.compact(at: now) == "29%")
        #expect(activity([:])?.compact(at: now) == "")
    }

    @Test func cardLeavesOutWhatItAlreadySays() throws {
        func repeats(_ short: String, _ title: String, _ text: String = "") -> Bool? {
            activity(["short": short, "title": title, "text": text])?.shortRepeats
        }
        #expect(repeats("2 live", "2 working") == true)
        #expect(repeats("Working", "1 working") == true)
        #expect(repeats("5 min", "Your ride", "Arrives in 5 minutes") == true)
        #expect(repeats("15 min", "Your order", "Arrives around 12:15") == false)
        #expect(repeats("5 min", "Your ride", "15 min to go") == false)
        #expect(repeats("Arriving", "Your order") == false)
        #expect(repeats("", "Tea") == false)
        #expect(activity(["app": "Torch", "short": "Torch", "title": "Light is on"])?.shortRepeats == true)
        #expect(activity(["title": "Fener açık", "text": "Açık"])?.textRepeats == true)
        #expect(activity(["title": "Your order", "text": "On its way"])?.textRepeats == false)
    }

    @Test func whatComesUpCountsInMinutes() throws {
        let event = try #require(activity(["starts_in": 750_000.0]))        // 12:30
        #expect(event.minutesLeft(at: now) == 13)
        #expect(event.nextTick(after: now) == 30 && event.step == 60 && !event.ticks)
        #expect(event.minutesLeft(at: now.addingTimeInterval(30)) == 12)
        #expect(event.minutesLeft(at: now.addingTimeInterval(749)) == 1)
        #expect(event.minutesLeft(at: now.addingTimeInterval(750)) == nil)
        #expect(event.nextTick(after: now.addingTimeInterval(750)) == nil)
        for bad: Any in [0.0, -5.0, 86_400_001.0, 1e300, "60000"] { #expect(activity(["starts_in": bad])?.starts == nil) }
        #expect(activity([:])?.minutesLeft(at: now) == nil && activity([:])?.step == nil)
    }

    @Test func anAlarmIsOneOnlyWhenThePhoneSaysSo() {
        #expect(activity(["alarm": true])?.alarm == true)
        #expect(activity([:])?.alarm == false && activity(["alarm": "yes"])?.alarm == false)
    }

    @Test func theNextAlarmShowsWithinADay() {
        #expect(NextAlarm.shown(now.addingTimeInterval(3600), now: now) != nil)
        #expect(NextAlarm.shown(now.addingTimeInterval(86_400), now: now) == nil)
        #expect(NextAlarm.shown(now.addingTimeInterval(-1), now: now) == nil)
        #expect(NextAlarm.shown(nil, now: now) == nil)
    }

    @Test func malformedFieldsAreDropped() throws {
        #expect(LiveActivity(["app": "Clock"]) == nil)
        #expect(LiveActivity(["id": "", "app": "Clock"]) == nil)
        #expect(LiveActivity(["id": String(repeating: "x", count: 257), "app": "Clock"]) == nil)
        let odd = try #require(activity(["progress": 900, "timer": ["ms": 1e300, "down": true], "title": 5]))
        #expect(odd.progress == nil && odd.timer == nil && odd.title.isEmpty && !odd.indeterminate)
        #expect(activity(["progress": -1])?.indeterminate == true)
        #expect(activity(["text": String(repeating: "x", count: 900)])?.text.count == 200)
    }
}
