// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.Protocol
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class AdbProofTest {
    @Test fun anOpenPortAndEveryDoubtCountAsOpen() {
        for (closed in listOf("", "\n\n", "0\n\n", "-1\n0\n")) assertFalse(Protocol.plainAdb(36, closed), closed)
        for (open in listOf("5555\n\n", "\n4444\n", "0\n5555\n", null)) assertTrue(Protocol.plainAdb(36, open), open)
        assertTrue(Protocol.plainAdb(29, ""))           // Android 10 has no other wireless adb
    }

    @Test fun theAnswerRepeatsTheProof() {
        val msg = Protocol.adbProof("ab", plain = true)
        assertEquals("adb_proof", msg.getString("t"))
        assertEquals("ab", msg.getString("proof"))
        assertTrue(msg.getBoolean("plain"))
    }
}
