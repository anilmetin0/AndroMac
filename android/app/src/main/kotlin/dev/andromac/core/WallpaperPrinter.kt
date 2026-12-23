// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import android.annotation.SuppressLint
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Bundle
import android.os.IBinder
import android.os.ParcelFileDescriptor
import android.util.Base64
import java.io.ByteArrayOutputStream
import kotlin.system.exitProcess

/**
 * Prints the home screen's picture, small, as a Base64 JPEG. Not run by the app: Android keeps the
 * picture from apps and gives it to adb, so a Mac that is allowed to debug this phone starts this
 * class from the installed APK (PROTOCOL §3). Exits 1 when there is none, as with a live wallpaper.
 */
object WallpaperPrinter {
    private const val HEIGHT = 700
    private const val FLAG_SYSTEM = 1

    @JvmStatic
    fun main(args: Array<String>) {
        val jpeg = runCatching { jpeg() }.getOrNull() ?: exitProcess(1)
        println(Base64.encodeToString(jpeg, Base64.NO_WRAP))
        exitProcess(0)
    }

    private fun jpeg(): ByteArray? {
        val data = open()?.let { ParcelFileDescriptor.AutoCloseInputStream(it).use { file -> file.readBytes() } } ?: return null
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(data, 0, data.size, options)
        options.inSampleSize = (options.outHeight / HEIGHT).coerceAtLeast(1)
        options.inJustDecodeBounds = false
        val picture = BitmapFactory.decodeByteArray(data, 0, data.size, options) ?: return null
        return ByteArrayOutputStream().also { picture.compress(Bitmap.CompressFormat.JPEG, 82, it) }.toByteArray()
    }

    /** There is no Context here, so the service is asked directly; its parameters grew over the versions. */
    @SuppressLint("PrivateApi", "DiscouragedPrivateApi")
    private fun open(): ParcelFileDescriptor? {
        val binder = Class.forName("android.os.ServiceManager").getMethod("getService", String::class.java).invoke(null, "wallpaper")
        val service = Class.forName("android.app.IWallpaperManager\$Stub").getMethod("asInterface", IBinder::class.java).invoke(null, binder)
            ?: return null
        val methods = service.javaClass.methods
        val get = methods.firstOrNull { it.name == "getWallpaperWithFeature" } ?: methods.first { it.name == "getWallpaper" }
        var strings = 0
        var ints = 0
        return get.invoke(service, *get.parameterTypes.map { type ->
            when (type) {
                String::class.java -> if (strings++ == 0) "com.android.shell" else null     // the caller, its feature
                Int::class.javaPrimitiveType -> if (ints++ == 0) FLAG_SYSTEM else 0         // which one, the user
                Boolean::class.javaPrimitiveType -> true                                    // as cropped for the screen
                Bundle::class.java -> Bundle()
                else -> null
            }
        }.toTypedArray()) as ParcelFileDescriptor?
    }
}
