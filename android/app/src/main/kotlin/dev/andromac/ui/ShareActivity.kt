// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import android.content.ClipDescription
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Store
import dev.andromac.feature.ClipboardBridge
import dev.andromac.feature.FileTransfer
import dev.andromac.feature.SharePreview
import dev.andromac.net.LinkService
import dev.andromac.ui.theme.AndroMacTheme
import kotlinx.coroutines.delay

/**
 * The share-sheet target ("Send to Mac"). Files queue without opening a screen.
 * Text without a stream goes out as a `clipboard` message
 * (PROTOCOL §5); streams are queued in [FileTransfer], which opens them while this activity,
 * and with it the sheet's temporary read grant, is still there. Nothing is persisted.
 *
 * This is an EXPORTED activity, so it only ever reads what the intent carries — it never
 * touches the clipboard itself (see [ClipHelperActivity]) and accepts `content://` Uris only.
 * Any app can start it with an explicit intent, and the system chooser starts it with the
 * sharing app's identity, so the two look the same here. Text therefore waits for one tap on
 * "Send to Mac": otherwise any app could overwrite the Mac's clipboard without the user knowing.
 */
class ShareActivity : ComponentActivity() {

    @Suppress("DEPRECATION")        // overridePendingTransition / getParcelableExtra: the replacements are above minSdk
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        overridePendingTransition(0, 0)
        val streams: List<Uri> = when (intent?.action) {
            Intent.ACTION_SEND -> listOfNotNull(
                if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else intent.getParcelableExtra(Intent.EXTRA_STREAM)
            )
            Intent.ACTION_SEND_MULTIPLE -> (
                if (Build.VERSION.SDK_INT >= 33) intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
            ).orEmpty()
            else -> { finish(); return }
        }
        val store = Store(this)
        val mac = store.pairedName.ifEmpty { "Mac" }
        val message = when {
            // Files wait in the queue for the Mac; text has nowhere to wait.
            !Link.isConnected && (streams.isEmpty() || !store.isPaired) -> getString(R.string.file_not_connected, mac)
            streams.isEmpty() -> {
                val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString().orEmpty()     // may be styled
                val description = intent.clipData?.description
                if (text.isNotBlank()) { confirmText(store, text, description); return }
                getString(R.string.clip_nothing_to_send)
            }
            !store.fileTransfer -> getString(R.string.file_disabled)
            else -> { queueFiles(streams, mac); return }
        }
        done(message)
    }

    /** Off the main thread: opening a file of a cloud provider can download it first. */
    private fun queueFiles(streams: List<Uri>, mac: String) {
        // One dial now, also with auto-connect off: the user is waiting on this link.
        if (!Link.isConnected) LinkService.start(this, LinkService.ACTION_CONNECT)
        setContent {
            // A file on the phone opens at once; one that comes from a cloud says so and can be stopped.
            var slow by remember { mutableStateOf(false) }
            LaunchedEffect(Unit) { delay(400); slow = true }
            if (slow) AndroMacTheme {
                AlertDialog(
                    onDismissRequest = { done(null) },
                    title = { Text(stringResource(R.string.file_opening)) },
                    text = { LinearProgressIndicator(Modifier.fillMaxWidth()) },
                    confirmButton = {
                        TextButton(onClick = { done(null) }) { Text(stringResource(R.string.file_cancel)) }
                    },
                )
            }
        }
        Thread {
            val (noRoom, unusable) = FileTransfer.enqueue(this, streams) { isFinishing || isDestroyed }
            val queued = streams.size - noRoom - unusable
            runOnUiThread {
                if (isFinishing) return@runOnUiThread
                done(
                    listOfNotNull(
                        if (queued == 0) null
                        else if (Link.isConnected) resources.getQuantityString(R.plurals.file_queued, queued, queued)
                        else resources.getQuantityString(R.plurals.file_waiting, queued, queued, mac),
                        if (noRoom > 0) getString(R.string.file_dropped, noRoom) else null,
                        if (unusable > 0) getString(R.string.file_unusable, unusable) else null,
                    ).joinToString("\n"),
                    if (queued < streams.size) Toast.LENGTH_LONG else Toast.LENGTH_SHORT,
                )
            }
        }.start()
    }

    /** One tap sends; Cancel, Back or tapping outside sends nothing. */
    private fun confirmText(store: Store, text: String, description: ClipDescription?) {
        // A password manager's share keeps its text off the screen.
        val preview = if (ClipboardBridge.isSensitive(description)) null else SharePreview.of(text)
        setContent {
            AndroMacTheme {
                AlertDialog(
                    onDismissRequest = { done(null) },
                    title = { Text(stringResource(R.string.share_text_title)) },
                    text = preview?.let { { Text(it, Modifier.verticalScroll(rememberScrollState())) } },
                    confirmButton = {
                        GuardApproval()
                        Button(onClick = {
                            // The Mac opens a link in it, so the whole text must have been on this screen.
                            val seen = preview == text.trim()
                            done(getString(ClipboardBridge(this, store).sendText(text, description, shared = seen)))
                        }) { Text(stringResource(R.string.share_target)) }
                    },
                    dismissButton = {
                        TextButton(onClick = { done(null) }) { Text(stringResource(R.string.file_cancel)) }
                    },
                )
            }
        }
    }

    @Suppress("DEPRECATION")        // overridePendingTransition: the replacement is above minSdk
    private fun done(message: String?, length: Int = Toast.LENGTH_SHORT) {
        if (message != null) Toast.makeText(this, message, length).show()
        if (isFinishing) return
        finish()
        overridePendingTransition(0, 0)
    }
}
