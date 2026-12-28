// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import dev.andromac.BuildConfig
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.ProblemReport
import dev.andromac.core.Store
import dev.andromac.feature.FileTransfer
import dev.andromac.feature.PhoneReport
import dev.andromac.feature.UpdateCheck
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.components.StepRow
import dev.andromac.ui.setup.Permission
import dev.andromac.ui.theme.setAndroMacContent
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * Reporting a problem in three steps: save a report without personal data, open the form on GitHub,
 * attach the file. Nothing is sent from here; the user sees the file and the form first.
 */
class ReportActivity : ComponentActivity() {

    private var file by mutableStateOf<Uri?>(null)
    private var name by mutableStateOf("")
    private var opened by mutableStateOf(false)
    /** Saving or sending: a second tap would do it twice. */
    private var busy = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        savedInstanceState?.let {
            file = it.getString("file")?.let(Uri::parse)
            name = it.getString("name").orEmpty()
            opened = it.getBoolean("opened")
        }
        setAndroMacContent {
            AndroMacScaffold(stringResource(R.string.report_title), onBack = ::finish) {
                item { NoteText(stringResource(R.string.report_note)) }
                item {
                    GroupCard {
                        item {
                            StepRow(1, file != null, stringResource(R.string.report_save),
                                if (file == null) stringResource(R.string.report_save_note) else stringResource(R.string.report_saved, name), onClick = ::save)
                        }
                        item { StepRow(2, opened, stringResource(R.string.report_form), stringResource(R.string.report_form_note), onClick = ::openForm) }
                        item { StepRow(3, false, stringResource(R.string.report_attach), stringResource(R.string.report_attach_note)) }
                    }
                }
                val saved = file
                if (saved != null) item {
                    GroupCard {
                        item { NavRow(stringResource(R.string.report_read), icon = R.drawable.ic_licenses, chevron = false) { view(saved) } }
                        if (Link.isConnected) item {
                            NavRow(stringResource(R.string.report_to_mac), subtitle = stringResource(R.string.report_to_mac_note), icon = R.drawable.ic_laptop, chevron = false) { sendToMac(saved) }
                        }
                        item { NavRow(stringResource(R.string.report_share), icon = R.drawable.ic_send, chevron = false) { share(saved) } }
                    }
                }
            }
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString("file", file?.toString())
        outState.putString("name", name)
        outState.putBoolean("opened", opened)
    }

    private fun save() {
        if (busy) return
        busy = true
        Thread {
            val title = "AndroMac-${BuildConfig.VERSION_NAME}-Android-report-${LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyyMMdd-HHmmss", Locale.ROOT))}.txt"
            val saved = runCatching {
                val text = "# AndroMac problem report\n" + PhoneReport.text(this, versionLabel())
                val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, title)
                    put(MediaStore.MediaColumns.MIME_TYPE, "text/plain")
                    put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                })!!
                contentResolver.openOutputStream(uri, "w")!!.use { it.write(text.toByteArray()) }
                uri
            }.getOrNull()
            runOnUiThread {
                busy = false
                if (saved != null) { file = saved; name = title } else toast(R.string.report_failed)
            }
        }.start()
    }

    private fun openForm() {
        val form = Uri.parse("https://github.com/${UpdateCheck.REPO}/issues/new").buildUpon()
            .appendQueryParameter("template", "bug_report.yml")
            .appendQueryParameter("android-version", versionLabel())
            .appendQueryParameter("android", PhoneReport.SYSTEM)
            .apply { Link.macVersion?.let { appendQueryParameter("mac-version", it.toString()) } }
            .build()
        opened = openOutside(Intent(Intent.ACTION_VIEW, form))
    }

    private fun view(uri: Uri) {
        val page = Intent(Intent.ACTION_VIEW).setDataAndType(uri, "text/plain").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        if (!openOutside(page)) share(uri)   // no app that shows text
    }

    private fun share(uri: Uri) {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        val _ = openOutside(Intent.createChooser(send, name))
    }

    private fun sendToMac(uri: Uri) {
        if (busy) return
        busy = true
        Thread {
            val dropped = FileTransfer.enqueue(this, listOf(uri to name)) { isFinishing || isDestroyed }
            runOnUiThread {
                busy = false
                toast(if (dropped == 0 to 0) R.string.report_sent else R.string.file_none_queued)
            }
        }.start()
    }

    private fun toast(text: Int) = Toast.makeText(this, text, Toast.LENGTH_LONG).show()
}
