// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.net.Uri
import android.os.Handler
import android.provider.CallLog
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.util.Log
import dev.andromac.core.CallBook
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.Sms
import dev.andromac.core.Store

/**
 * Recent calls and contacts for the Mac's Calls page (PROTOCOL §5 `calls_*`). Read only when the
 * Mac asks, which it does while that page is open; the call itself goes over Bluetooth.
 *
 * Energy (PROTOCOL §6): no timer and no polling. The call log is observed only while the link is up
 * and this is on, and a call becomes one `calls_changed`. Contacts are not observed: accounts that
 * sync touch them all day, and the page reads them again each time it opens.
 *
 * [handler] is Messages' own thread, so this costs none of its own.
 */
class CallBridge(context: Context, private val store: Store, private val handler: Handler) {

    // As in SmsBridge, the Context is not held: [active] is static.
    private val resolver = context.contentResolver
    private val packages = context.packageManager
    private val pkg = context.packageName
    private val resources = context.applicationContext.resources

    private var connected = false
    private var watching = false
    private var lastStates: Pair<String, String>? = null

    private val notify = Runnable { if (watching) Link.send(Protocol.callsChanged()) }

    private val observer = object : ContentObserver(handler) {
        override fun onChange(selfChange: Boolean) = onChange(selfChange, null)
        override fun onChange(selfChange: Boolean, uri: Uri?) {
            // The row of one call is written in several steps.
            handler.removeCallbacks(notify)
            handler.postDelayed(notify, CHANGED_COALESCE_MS)
        }
    }

    fun start() { handler.post { active = this; connected = true; apply() } }

    fun stop() { handler.post { connected = false; apply() } }

    fun close() {
        handler.post {
            if (active === this) active = null
            connected = false
            apply()
        }
    }

    /** `calls_request`. Called from the read thread; an unknown list gets no answer. */
    fun request(list: String) {
        handler.post {
            when (list) {
                CallBook.LIST_LOG -> Link.send(log())
                CallBook.LIST_CONTACTS -> Link.send(contacts())
            }
        }
    }

    private fun state(permission: String): String = when {
        !store.calls -> Sms.STATE_OFF
        packages.checkPermission(permission, pkg) != PackageManager.PERMISSION_GRANTED -> Sms.STATE_NO_PERMISSION
        else -> Sms.STATE_OK
    }

    /** Observe exactly while connected, on and allowed; a new switch or grant tells an open page to ask again. */
    private fun apply(tellMac: Boolean = false) {
        val log = state(Manifest.permission.READ_CALL_LOG)
        val states = log to state(Manifest.permission.READ_CONTACTS)
        if (tellMac && connected && lastStates != null && states != lastStates) Link.send(Protocol.callsChanged())
        lastStates = states
        val want = connected && log == Sms.STATE_OK
        if (want == watching) return
        if (want) {
            watching = runCatching { resolver.registerContentObserver(CallLog.Calls.CONTENT_URI, true, observer) }
                .onFailure { Log.i(Link.TAG, "call log observer not registered: ${it.message}") }.isSuccess
        } else {
            watching = false
            val _ = runCatching { resolver.unregisterContentObserver(observer) }
            handler.removeCallbacks(notify)
        }
    }

    private fun log(): org.json.JSONObject {
        val state = state(Manifest.permission.READ_CALL_LOG)
        if (state != Sms.STATE_OK) return Protocol.callLog(state)
        val collector = CallBook.CallCollector()
        val read = runCatching {
            resolver.query(
                CallLog.Calls.CONTENT_URI,
                arrayOf(CallLog.Calls.NUMBER, CallLog.Calls.CACHED_NAME, CallLog.Calls.DATE, CallLog.Calls.DURATION, CallLog.Calls.TYPE),
                null, null, "${CallLog.Calls.DATE} DESC",
            )?.use { c ->
                while (c.moveToNext()) if (!collector.add(c.getString(0), c.getString(1), c.getLong(2), c.getLong(3), c.getInt(4))) break
            }
        }.onFailure { Log.w(Link.TAG, "call log unreadable", it) }
        return Protocol.callLog(if (read.exceptionOrNull() is SecurityException) Sms.STATE_NO_PERMISSION else Sms.STATE_OK, collector.calls())
    }

    private fun contacts(): org.json.JSONObject {
        val state = state(Manifest.permission.READ_CONTACTS)
        if (state != Sms.STATE_OK) return Protocol.contacts(state)
        val collector = CallBook.ContactCollector()
        val read = runCatching {
            resolver.query(
                Phone.CONTENT_URI,
                arrayOf(Phone.CONTACT_ID, Phone.DISPLAY_NAME_PRIMARY, Phone.STARRED, Phone.NUMBER, Phone.TYPE, Phone.LABEL),
                null, null, Phone.SORT_KEY_PRIMARY,
            )?.use { c ->
                while (c.moveToNext()) {
                    val label = Phone.getTypeLabel(resources, c.getInt(4), c.getString(5))?.toString()
                    if (!collector.add(c.getLong(0), c.getString(1), c.getInt(2) != 0, c.getString(3), label)) break
                }
            }
        }.onFailure { Log.w(Link.TAG, "contacts unreadable", it) }
        return Protocol.contacts(if (read.exceptionOrNull() is SecurityException) Sms.STATE_NO_PERMISSION else Sms.STATE_OK, collector.contacts())
    }

    companion object {
        private const val CHANGED_COALESCE_MS = 1_000L

        @Volatile
        private var active: CallBridge? = null

        /** The switch or a permission changed: apply it to a live link now. */
        fun settingChanged() {
            val bridge = active ?: return
            bridge.handler.post { bridge.apply(tellMac = true) }
        }
    }
}
