package dev.andromac.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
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
import dev.andromac.R
import dev.andromac.ui.theme.AndroMacShapes
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing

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
        Column(Modifier.padding(AndroMacSpacing.inCard), verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.m)) {
                Box(
                    Modifier.size(AndroMacSize.cardIcon).clip(AndroMacShapes.box).background(colors.surfaceContainerLowest),
                    contentAlignment = Alignment.Center,
                ) { Icon(painterResource(R.drawable.ic_laptop), null, tint = colors.primary, modifier = Modifier.size(AndroMacSize.icon)) }
                Column(Modifier.weight(1f)) {
                    Text(state.title, style = MaterialTheme.typography.titleLarge, color = colors.onPrimaryContainer)
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.xs)) {
                        // The dot is colour only; the text beside it says the same to TalkBack.
                        Box(Modifier.size(AndroMacSpacing.s).clip(CircleShape).background(state.dot))
                        Text(state.status, style = MaterialTheme.typography.bodyMedium, color = colors.onPrimaryContainer)
                    }
                    state.detail?.let {
                        Text(it, style = MaterialTheme.typography.bodyMedium, color = colors.onPrimaryContainer.copy(alpha = 0.8f))
                    }
                }
            }
            if (state.primaryLabel != null || state.secondaryLabel != null) {
                Row(horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
                    state.primaryLabel?.let {
                        Button(onClick = onPrimary, shape = CircleShape, modifier = Modifier.weight(1f)) {
                            Text(it)
                        }
                    }
                    state.secondaryLabel?.let {
                        Button(
                            onClick = onSecondary, shape = CircleShape, modifier = Modifier.weight(1f),
                            colors = ButtonDefaults.buttonColors(containerColor = colors.surfaceContainerLowest, contentColor = colors.onPrimaryContainer),
                        ) { Text(it) }
                    }
                }
            }
        }
    }
    if (onClick != null) {
        Surface(onClick = onClick, color = colors.primaryContainer, shape = AndroMacShapes.card, modifier = modifier.fillMaxWidth(), content = body)
    } else {
        Surface(color = colors.primaryContainer, shape = AndroMacShapes.card, modifier = modifier.fillMaxWidth(), content = body)
    }
}
