// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.CallBook
import dev.andromac.core.Protocol
import dev.andromac.core.Sms
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.test.Test

class CallBookTest {

    @Test fun callsKeepTheirKindAndSkipVoicemailAndBlocked() {
        val c = CallBook.CallCollector()
        for ((i, type) in listOf(1, 2, 3, 4, 5, 6, 7).withIndex()) assertTrue(c.add("+90$i", " ", 1000L + i, -5, type))
        assertTrue(c.add(null, "x".repeat(100), 1, 3, 3))
        assertEquals(listOf("in", "out", "missed", "declined", "in", "missed"), c.calls().map { it.kind })
        assertEquals(null, c.calls()[0].name)
        assertEquals(0L, c.calls()[0].seconds)
        assertEquals("", c.calls().last().number)
        assertEquals(CallBook.MAX_NAME, c.calls().last().name!!.length)
    }

    @Test fun theLogStopsAtItsLimit() {
        val c = CallBook.CallCollector()
        var n = 0
        while (c.add("+90555", null, n.toLong(), 0, 1)) n++
        assertEquals(CallBook.MAX_CALLS, c.calls().size)
    }

    @Test fun aContactIsOneEntryWithEachNumberOnce() {
        val c = CallBook.ContactCollector()
        c.add(7, "Deniz", true, "+90 555 111 22 33", "Cep")
        c.add(9, "Ece", false, "0532", null)
        c.add(7, "Deniz", true, "+905551112233", "Cep")      // the same, from another account
        c.add(7, "Deniz", true, "0212 555", "")
        c.add(8, "", false, "112", null)
        c.add(10, "Mail only", false, "", null)
        assertEquals(listOf("Deniz", "Ece"), c.contacts().map { it.name })
        assertEquals(listOf("+90 555 111 22 33", "0212 555"), c.contacts()[0].numbers.map { it.number })
        assertEquals(listOf("Cep", null), c.contacts()[0].numbers.map { it.label })
    }

    @Test fun aFullBookStillFitsAFrame() {
        val c = CallBook.ContactCollector()
        var i = 0L
        while (c.add(i, "😀".repeat(64), false, "+90$i", "ü".repeat(24)) && i < 100_000) i++
        val bytes = Protocol.contacts(Sms.STATE_OK, c.contacts()).toString().toByteArray().size
        assertTrue(bytes < 1 shl 20, "$bytes")
        assertTrue(c.contacts().size > 1_000)
    }

    @Test fun messagesCarryNothingWhenRefused() {
        val call = CallBook.Call("1", null, 1, 1, CallBook.KIND_IN)
        assertEquals(0, Protocol.callLog(Sms.STATE_OFF, listOf(call)).getJSONArray("calls").length())
        val json = Protocol.callLog(Sms.STATE_OK, listOf(call)).getJSONArray("calls").getJSONObject(0)
        assertFalse(json.has("name"))
        assertEquals("in", json.getString("kind"))
        val contact = CallBook.Contact("Ece", false, listOf(CallBook.Number("2", null)))
        val c = Protocol.contacts(Sms.STATE_OK, listOf(contact)).getJSONArray("contacts").getJSONObject(0)
        assertFalse(c.has("star"))
        assertEquals("2", c.getJSONArray("numbers").getJSONObject(0).getString("addr"))
    }
}
