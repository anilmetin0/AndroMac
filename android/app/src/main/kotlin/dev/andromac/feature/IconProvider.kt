// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import dev.andromac.core.Journal
import dev.andromac.core.Link
import java.io.ByteArrayOutputStream

/**
 * Sends app icons to the Mac, which shows them as a badge next to the notification.
 *
 * Energy: an icon goes out only when the Mac asks for it (`icon_request`), and the Mac
 * caches it on disk — once per package for its lifetime. Embedded in the notification
 * message it would have cost roughly 10 KB extra on every single notification.
 */
class IconProvider(private val context: Context) {

    fun sendIcon(pkg: String) {
        val png = renderPng(pkg) ?: return
        Link.sendAppIcon(pkg, png)
    }

    /** One canvas for every icon: the Mac's Apps page asks for a screenful at once. */
    private val bitmap by lazy { Bitmap.createBitmap(SIZE, SIZE, Bitmap.Config.ARGB_8888) }

    @Synchronized
    private fun renderPng(pkg: String): ByteArray? = try {
        bitmap.eraseColor(Color.TRANSPARENT)
        // Adaptive icons are not bitmaps; drawing makes them all alike.
        context.packageManager.getApplicationIcon(pkg).run {
            setBounds(0, 0, SIZE, SIZE)
            draw(Canvas(bitmap))
        }
        ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            out.toByteArray()
        }
    } catch (e: Exception) {
        Journal.i("could not render an icon (${e.javaClass.simpleName})")
        null
    }

    private companion object {
        const val SIZE = 128        // more than enough for a macOS notification attachment
    }
}
