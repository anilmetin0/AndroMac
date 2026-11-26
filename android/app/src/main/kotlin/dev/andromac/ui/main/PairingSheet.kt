package dev.andromac.ui.main

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import dev.andromac.R

/** What the pairing screen shows. [sas] is empty for a changed key: the attempt stops before a code exists. */
data class PairingUi(
    val title: String,
    val isWarning: Boolean,
    val peer: String,
    val others: String?,
    val sas: String,
    val note: String,
    val confirm: String,
    val dismiss: String,
    /** The pairing code can only be answered, never dismissed with Back. */
    val cancelable: Boolean,
)

/**
 * Compare the code, then pair or reject: full screen, like the design. Used for a new pairing and
 * for the warning that a Mac's key changed (which has no code).
 */
@Composable
fun PairingSheet(ui: PairingUi, onConfirm: () -> Unit, onDismiss: () -> Unit, onBack: () -> Unit) {
    Dialog(
        onDismissRequest = { if (ui.cancelable) onBack() },
        properties = DialogProperties(
            dismissOnBackPress = ui.cancelable, dismissOnClickOutside = false, usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
        ),
    ) {
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.surface) {
            Column(Modifier.safeDrawingPadding().padding(horizontal = 16.dp, vertical = 16.dp)) {
                Column(
                    Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(24.dp, Alignment.CenterVertically),
                ) {
                    DevicesPair()
                    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            ui.title,
                            style = MaterialTheme.typography.headlineMedium.copy(fontWeight = FontWeight.SemiBold),
                            color = if (ui.isWarning) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurface,
                            textAlign = TextAlign.Center,
                        )
                        Text(ui.peer, style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center)
                        ui.others?.let {
                            Text(it, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
                        }
                        Text(
                            ui.note, style = MaterialTheme.typography.bodyLarge,
                            color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center,
                        )
                    }
                    if (ui.sas.isNotEmpty()) CodeBoxes(ui.sas)
                    if (!ui.isWarning) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Icon(painterResource(R.drawable.ic_lock), null, Modifier.size(16.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text(stringResource(R.string.pairing_secure), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = onConfirm, shape = CircleShape, modifier = Modifier.fillMaxWidth().height(56.dp)) {
                        Text(ui.confirm, style = MaterialTheme.typography.titleMedium)
                    }
                    TextButton(onClick = onDismiss, shape = CircleShape, modifier = Modifier.fillMaxWidth().height(56.dp)) {
                        Text(ui.dismiss, style = MaterialTheme.typography.titleMedium)
                    }
                }
            }
        }
    }
}

@Composable
private fun DevicesPair() {
    val colors = MaterialTheme.colorScheme
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        for (icon in listOf(R.drawable.ic_phone, null, R.drawable.ic_laptop)) {
            if (icon == null) {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    repeat(4) { Box(Modifier.size(4.dp).clip(CircleShape).background(colors.outline)) }
                }
            } else {
                Box(Modifier.size(64.dp).clip(RoundedCornerShape(22.dp)).background(colors.primaryContainer), contentAlignment = Alignment.Center) {
                    Icon(painterResource(icon), null, Modifier.size(30.dp), tint = colors.primary)
                }
            }
        }
    }
}

/** "482915" as two boxes of three: the eye compares three digits at a time. */
@Composable
private fun CodeBoxes(sas: String) {
    Row(
        Modifier.semantics { contentDescription = sas.chunked(3).joinToString(" ") },
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        for (group in sas.chunked(3)) {
            Box(
                Modifier.width(92.dp).height(76.dp).clip(RoundedCornerShape(24.dp)).background(MaterialTheme.colorScheme.surfaceContainer),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    group, fontSize = 40.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 2.sp,
                    style = MaterialTheme.typography.displaySmall.copy(fontFeatureSettings = "tnum"),
                    color = Color.Unspecified, maxLines = 1,
                )
            }
        }
    }
}
