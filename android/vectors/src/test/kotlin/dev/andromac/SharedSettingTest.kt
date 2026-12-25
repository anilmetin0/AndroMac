// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.SettingState
import org.json.JSONObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** The Mac's `SharedSettingTests` checks the same rules. */
class SharedSettingTest {

    @Test fun `the newer change counts on both sides`() {
        assertEquals(SettingState(false, 9), SettingState(true, 5).merged(SettingState(false, 9)))
        assertEquals(SettingState(false, 9), SettingState(false, 9).merged(SettingState(true, 5)))
        assertEquals(SettingState(true, 9), SettingState(false, 5).merged(SettingState(true, 9)))
    }

    @Test fun `off settles a tie`() {
        assertEquals(SettingState(false, 0), SettingState(true, 0).merged(SettingState(false, 0)))
        assertEquals(SettingState(false, 0), SettingState(false, 0).merged(SettingState(true, 0)))
    }

    @Test fun `a change by hand wins over a clock that is ahead`() {
        val mine = SettingState(false, 9_000).moved(true, 2_000)
        assertEquals(mine, SettingState(false, 9_000).merged(mine))
    }

    @Test fun `reads only what it knows`() {
        assertEquals(SettingState(false, 1_766_600_000_000), SettingState.read(JSONObject("""{"on":false,"ts":1766600000000}""")))
        listOf("""{"on":1,"ts":true}""", """{"on":true}""", """{"on":true,"ts":-1}""", """{"on":true,"ts":"5"}""", """{"on":true,"ts":9223372036854775807}""")
            .forEach { assertNull(SettingState.read(JSONObject(it)), it) }
        assertNull(SettingState.read(null))
    }
}
