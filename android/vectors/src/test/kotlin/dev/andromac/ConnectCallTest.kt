// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.Crypto
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.Test

class ConnectCallTest {
    private val secret = ByteArray(32) { it.toByte() }
    private val now = 1_798_218_000_123
    private val call = Crypto.connectCall(secret, now)

    @Test
    fun onlyThePairedMacsFreshCallCounts() {
        assertEquals(now, Crypto.connectCallTime(call, secret, now + 5_000, 0))
        assertNull(Crypto.connectCallTime(call, secret, now + 5_000, now), "played again")
        assertNull(Crypto.connectCallTime(call, secret, now + 700_000, 0), "too old")
        assertNull(Crypto.connectCallTime(call, ByteArray(32), now, 0), "another pair's")
        assertNull(Crypto.connectCallTime(call.clone().also { it[23]++ }, secret, now, 0), "another time put in")
        assertNull(Crypto.connectCallTime("andromac-connect".toByteArray(), secret, now, 0), "the word alone")
    }
}
