// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.Protocol
import org.json.JSONObject
import kotlin.test.Test
import kotlin.test.assertEquals

class AppModesTest {
    @Test fun launcherAppsCarryNameAndPackage() {
        val message = Protocol.launcherApps(listOf(Protocol.AppLabel("com.whatsapp", "WhatsApp \"İş\"")))
        assertEquals("launcher_apps", message.getString("t"))
        val app = JSONObject(message.toString()).getJSONArray("apps").getJSONObject(0)
        assertEquals("com.whatsapp", app.getString("pkg"))
        assertEquals("WhatsApp \"İş\"", app.getString("label"))
    }

    @Test fun cachedLabelsKeepOrderAndEscapingButNotPreviousTiers() {
        val labels = listOf("İş/📚", "a\u0000b\n\t", "\\\"},{\"mode\":0", "")
        val apps = labels.mapIndexed { index, label -> Protocol.AppLabel("app.$index", label) }
        for (tier in listOf(0, 1, 2)) {
            val modes = mapOf("app.1" to tier, "unknown" to 0)
            val message = JSONObject(Protocol.appModes(apps, modes, 2).decodeToString())
            assertEquals("app_modes", message.getString("t"))
            val rows = message.getJSONArray("apps")
            assertEquals(apps.size, rows.length())
            apps.forEachIndexed { index, app ->
                val row = rows.getJSONObject(index)
                assertEquals(app.pkg, row.getString("pkg"))
                assertEquals(app.label, row.getString("label"))
                assertEquals(if (index == 1) tier else 2, row.getInt("mode"))
            }
        }
        val cleared = JSONObject(Protocol.appModes(emptyList(), emptyMap(), 2).decodeToString())
        assertEquals(0, cleared.getJSONArray("apps").length())
    }
}
