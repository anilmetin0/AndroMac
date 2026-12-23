// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.ProblemReport
import kotlin.test.Test
import kotlin.test.assertEquals

/** The same cases as `ProblemReportTests.swift`. */
class ProblemReportTest {
    @Test fun redacts() {
        for ((line, expected) in listOf(
            "failed to connect to /192.168.1.23 (port 48653)" to "failed to connect to /<ip> (port 48653)",
            "from fe80::1c2d:3e4f%en0 and 2a02:e0:1:2:3:4:5:6" to "from <ip> and <ip>",
            "The file “Kira sözleşmesi.pdf” couldn’t be saved" to "The file “…” couldn’t be saved",
            "open failed: /storage/emulated/0/Download/my cv.pdf: EACCES" to "open failed: <path>: EACCES",
            "ada@example.com sent https://example.com/a?b=c" to "<email> sent <link>",
            "Ada's Mac mini and Ada, not Adana" to "<name> and <name>, not Adana",
            "peer 3f:2a:11:9c:00:fe +90 532 000 00 00" to "peer <mac address> <number>",
            "key 9f86d081884c7d659a2feaa0c55ad015" to "key <key>",
            "12-23 18:07:42.120 I/AndroMac( 1234): send failed" to "12-23 18:07:42.120 I/AndroMac( 1234): send failed",
            "at dev.andromac.net.LinkService\$connect\$2.invokeSuspend(LinkService.kt:408)" to
                "at dev.andromac.net.LinkService\$connect\$2.invokeSuspend(LinkService.kt:408)",
            "AndroMac 2.0.0 (361)" to "AndroMac 2.0.0 (361)",
        )) assertEquals(expected, ProblemReport.redacted(line, listOf("Ada", "Ada's Mac mini", "", "M")))
    }
}
