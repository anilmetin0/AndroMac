// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.LogFile
import java.nio.file.Files
import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class LogFileTest {
    private val folder = Files.createTempDirectory("log").toFile().apply { deleteOnExit() }

    @Test fun survivesARestart() {
        val at = Instant.parse("2026-12-28T10:00:00.123Z")
        LogFile(folder).add("one", at)
        LogFile(folder).add("two", at)
        assertEquals("2026-12-28T10:00:00Z one\n2026-12-28T10:00:00Z two\n", LogFile(folder).text())
    }

    @Test fun dropsTheOldestWhenFull() {
        val log = LogFile(folder, limit = 300)
        for (i in 1..40) log.add("line $i")
        val text = log.text()
        assertTrue(text.length <= 600)
        assertTrue(text.endsWith("line 40\n"))
        assertFalse("line 1\n" in text)
    }
}
