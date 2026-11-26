package dev.andromac.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import dev.andromac.R

/**
 * What the connection card shows. [dot] is the state colour; [detail] a second line (the Mac's
 * address, or the code to compare). Both buttons are optional: only what there is to do is shown.
 */
data class CardState(
    val title: String,
    val status: String,
    val dot: Color,
    val detail: String? = null,
    val primaryLabel: String? = null,
    val secondaryLabel: String? = null,
)

@Composable
fun ConnectionCard(
    state: CardState,
    onPrimary: () -> Unit,
    onSecondary: () -> Unit,
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
) {
    val colors = MaterialTheme.colorScheme
    val body: @Composable () -> Unit = {
        Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                Box(
                    Modifier.size(56.dp).clip(RoundedCornerShape(20.dp)).background(colors.surfaceContainerLowest),
                    contentAlignment = Alignment.Center,
                ) { Icon(painterResource(R.drawable.ic_laptop), null, tint = colors.primary, modifier = Modifier.size(30.dp)) }
                Column(Modifier.weight(1f)) {
                    Text(state.title, style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.SemiBold), color = colors.onPrimaryContainer)
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        // The dot is colour only; the text beside it says the same to TalkBack.
                        Box(Modifier.size(8.dp).clip(CircleShape).background(state.dot))
                        Text(state.status, style = MaterialTheme.typography.bodyMedium, color = colors.onPrimaryContainer)
                    }
                    state.detail?.let {
                        Text(it, style = MaterialTheme.typography.bodySmall, color = colors.onPrimaryContainer.copy(alpha = 0.8f))
                    }
                }
            }
            if (state.primaryLabel != null || state.secondaryLabel != null) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    state.primaryLabel?.let {
                        Button(onClick = onPrimary, shape = CircleShape, modifier = Modifier.weight(1f).height(48.dp)) {
                            Text(it, maxLines = 2)
                        }
                    }
                    state.secondaryLabel?.let {
                        Button(
                            onClick = onSecondary, shape = CircleShape, modifier = Modifier.weight(1f).height(48.dp),
                            colors = ButtonDefaults.buttonColors(containerColor = colors.surfaceContainerLowest, contentColor = colors.onPrimaryContainer),
                        ) { Text(it, maxLines = 2) }
                    }
                }
            }
        }
    }
    if (onClick != null) {
        Surface(onClick = onClick, color = colors.primaryContainer, shape = RoundedCornerShape(32.dp), modifier = modifier.fillMaxWidth(), content = body)
    } else {
        Surface(color = colors.primaryContainer, shape = RoundedCornerShape(32.dp), modifier = modifier.fillMaxWidth(), content = body)
    }
}
