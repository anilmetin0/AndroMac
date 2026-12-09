@file:OptIn(ExperimentalMaterial3Api::class)

package dev.andromac.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import dev.andromac.R
import dev.andromac.ui.theme.AndroMacSpacing

/**
 * The shell of every detail screen: a Material top bar, optional back button,
 * and a lazy list with 16 dp side margins. [content] adds the items.
 */
@Composable
fun AndroMacScaffold(
    title: String,
    onBack: (() -> Unit)?,
    modifier: Modifier = Modifier,
    actions: @Composable RowScope.() -> Unit = {},
    spacing: Dp = AndroMacSpacing.s,
    content: LazyListScope.() -> Unit,
) {
    Scaffold(
        modifier = modifier,
        contentWindowInsets = WindowInsets.safeDrawing,
        containerColor = MaterialTheme.colorScheme.surface,
        topBar = {
            TopAppBar(
                title = { Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                navigationIcon = {
                    if (onBack != null) IconButton(onClick = onBack) {
                        Icon(painterResource(R.drawable.ic_back), stringResource(R.string.back))
                    }
                },
                actions = actions,
            )
        },
    ) { inner ->
        LazyColumn(
            modifier = Modifier.padding(inner).consumeWindowInsets(inner),
            contentPadding = PaddingValues(
                start = AndroMacSpacing.screen,
                end = AndroMacSpacing.screen,
                top = AndroMacSpacing.s,
                bottom = AndroMacSpacing.xl,
            ),
            verticalArrangement = Arrangement.spacedBy(spacing),
            content = content,
        )
    }
}
