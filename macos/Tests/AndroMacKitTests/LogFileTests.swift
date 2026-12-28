// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Foundation
import Testing

struct LogFileTests {
    private func folder() -> URL { FileManager.default.temporaryDirectory.appending(path: UUID().uuidString) }

    @Test func survivesARestart() {
        let folder = folder(), day = Date(timeIntervalSince1970: 1_798_000_000)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = LogFile(folder: folder)
        first.add("one", at: day)
        #expect(first.text() == "\(day.ISO8601Format()) one\n")
        let second = LogFile(folder: folder)
        second.add("two", at: day)
        #expect(second.text().split(separator: "\n").map { $0.suffix(3) } == ["one", "two"])
        second.clear()
        #expect(second.text().isEmpty)
    }

    @Test func dropsTheOldestWhenFull() {
        let folder = folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = LogFile(folder: folder, limit: 300)
        for i in 1...40 { log.add("line \(i)") }
        let text = log.text()
        #expect(text.utf8.count <= 600)
        #expect(text.hasSuffix("line 40\n"))
        #expect(!text.contains("line 1\n"))
    }
}

struct CrashReportTests {
    private let file = """
    {"app_name":"AndroMac","timestamp":"2026-12-26 15:31:03.00 +0300","app_version":"2.0.0","build_version":"574","bundleID":"dev.andromac","os_version":"macOS 27.3.1 (26C91)"}
    {"exception":{"type":"EXC_BREAKPOINT","signal":"SIGTRAP"},"termination":{"indicator":"Trace/BPT trap: 5"},"faultingThread":0,
    "crashReporterKey":"SECRET","threads":[{"frames":[{"imageOffset":12,"symbol":"assertion","symbolLocation":4,"imageIndex":0},{"imageOffset":99,"imageIndex":1}]}],
    "usedImages":[{"name":"libswiftCore.dylib"},{"name":"AndroMac","path":"/Users/ada/AndroMac"}]
    }

    System Profile:
    Network Service: Wi-Fi
    """

    @Test func saysWhereItWentDown() {
        #expect(CrashReport.summary(file, of: "dev.andromac") == """
        2026-12-26 15:31:03.00 +0300  AndroMac 2.0.0 (574), macOS 27.3.1 (26C91)
          EXC_BREAKPOINT SIGTRAP Trace/BPT trap: 5
          libswiftCore.dylib assertion + 4
          AndroMac + 99
        """)
    }

    @Test func leavesOtherAppsAndBrokenFilesOut() {
        #expect(CrashReport.summary(file, of: "dev.other") == nil)
        #expect(CrashReport.summary("", of: "dev.andromac") == nil)
        #expect(CrashReport.summary(String(file.prefix(260)), of: "dev.andromac") == nil)
    }
}
