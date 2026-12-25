// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import androidx.activity.ComponentActivity
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import dev.andromac.core.Store

/** Runs [refresh] whenever the screen comes into view, and when a shared switch or an app's tier changes meanwhile, here or on the Mac. */
internal fun ComponentActivity.onSharedChange(store: Store, refresh: () -> Unit) =
    lifecycle.addObserver(object : DefaultLifecycleObserver {
        private var stop: (() -> Unit)? = null
        override fun onStart(owner: LifecycleOwner) {
            refresh()
            stop = store.observeShared(refresh)
        }
        override fun onStop(owner: LifecycleOwner) { stop?.invoke() }
    })
