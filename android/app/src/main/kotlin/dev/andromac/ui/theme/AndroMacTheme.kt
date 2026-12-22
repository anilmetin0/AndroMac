// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

@file:OptIn(ExperimentalMaterial3ExpressiveApi::class)

package dev.andromac.ui.theme

import android.os.Build
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.MaterialExpressiveTheme
import androidx.compose.animation.core.FiniteAnimationSpec
import androidx.compose.animation.core.EaseOut
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.material3.MotionScheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext

/** Seed #00658B, used where dynamic colour does not exist (before Android 12) and as the light/dark base. */
private val LightScheme = lightColorScheme(
    primary = Color(0xFF00658B), onPrimary = Color(0xFFFFFFFF),
    primaryContainer = Color(0xFFC5E7FF), onPrimaryContainer = Color(0xFF001E2D),
    secondary = Color(0xFF4E616D), onSecondary = Color(0xFFFFFFFF),
    secondaryContainer = Color(0xFFD2E5F4), onSecondaryContainer = Color(0xFF0B4A64),
    tertiary = Color(0xFF625A7D), onTertiary = Color(0xFFFFFFFF),
    tertiaryContainer = Color(0xFFE8DDFF), onTertiaryContainer = Color(0xFF1E1736),
    error = Color(0xFFBA1A1A), onError = Color(0xFFFFFFFF),
    errorContainer = Color(0xFFFFDAD6), onErrorContainer = Color(0xFF410002),
    background = Color(0xFFF6FAFE), onBackground = Color(0xFF171C20),
    surface = Color(0xFFF6FAFE), onSurface = Color(0xFF171C20),
    surfaceVariant = Color(0xFFDCE3E9), onSurfaceVariant = Color(0xFF40484E),
    outline = Color(0xFF6F7980), outlineVariant = Color(0xFFC3CCD3),
    inverseSurface = Color(0xFF2C3135), inverseOnSurface = Color(0xFFEDF1F5), inversePrimary = Color(0xFF7DD0FF),
    surfaceDim = Color(0xFFD6DADE), surfaceBright = Color(0xFFF6FAFE),
    surfaceContainerLowest = Color(0xFFFFFFFF), surfaceContainerLow = Color(0xFFF0F4F8),
    surfaceContainer = Color(0xFFEAEEF2), surfaceContainerHigh = Color(0xFFE4E9ED),
    surfaceContainerHighest = Color(0xFFDEE3E8),
)

private val DarkScheme = darkColorScheme(
    primary = Color(0xFF7DD0FF), onPrimary = Color(0xFF00344A),
    primaryContainer = Color(0xFF004C69), onPrimaryContainer = Color(0xFFC5E7FF),
    secondary = Color(0xFFB6C9D8), onSecondary = Color(0xFF20333E),
    secondaryContainer = Color(0xFF364955), onSecondaryContainer = Color(0xFFD2E5F4),
    tertiary = Color(0xFFCCC1E9), onTertiary = Color(0xFF332C4C),
    tertiaryContainer = Color(0xFF4A4263), onTertiaryContainer = Color(0xFFE8DDFF),
    error = Color(0xFFFFB4AB), onError = Color(0xFF690005),
    errorContainer = Color(0xFF93000A), onErrorContainer = Color(0xFFFFDAD6),
    background = Color(0xFF0F1417), onBackground = Color(0xFFDEE3E8),
    surface = Color(0xFF0F1417), onSurface = Color(0xFFDEE3E8),
    surfaceVariant = Color(0xFF40484E), onSurfaceVariant = Color(0xFFC0C7CD),
    outline = Color(0xFF8A9298), outlineVariant = Color(0xFF40484E),
    inverseSurface = Color(0xFFDEE3E8), inverseOnSurface = Color(0xFF2C3135), inversePrimary = Color(0xFF00658B),
    surfaceDim = Color(0xFF0F1417), surfaceBright = Color(0xFF353A3E),
    surfaceContainerLowest = Color(0xFF0A0F12), surfaceContainerLow = Color(0xFF171C20),
    surfaceContainer = Color(0xFF1B2024), surfaceContainerHigh = Color(0xFF262B2E),
    surfaceContainerHighest = Color(0xFF303539),
)

/** Link state colours: they mean something, so they do not follow the wallpaper. */
@Immutable
class StatusColors(val ok: Color, val pending: Color, val idle: Color)

val LocalStatusColors = staticCompositionLocalOf { StatusColors(Color.Unspecified, Color.Unspecified, Color.Unspecified) }

@Composable
fun AndroMacTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val context = LocalContext.current
    val colors: ColorScheme = when {
        Build.VERSION.SDK_INT >= 31 -> if (dark) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
        dark -> DarkScheme
        else -> LightScheme
    }
    val status = if (dark) StatusColors(Color(0xFF6DD58C), Color(0xFFFFB95A), Color(0xFF8A9298))
    else StatusColors(Color(0xFF1E7A3C), Color(0xFF8B5000), Color(0xFF6F7980))
    androidx.compose.runtime.CompositionLocalProvider(LocalStatusColors provides status) {
        MaterialExpressiveTheme(colorScheme = colors, motionScheme = MacMotion, content = content)
    }
}

/**
 * The Mac app's timings, so both apps move alike: SwiftUI's snappy(0.2/0.3) and spring(0.35,
 * bounce 0.15) for things that move, and the 0.12/0.18/0.3 s fades for colour and opacity.
 * A SwiftUI spring of duration d and bounce b is stiffness (2π/d)² and damping 1 − b; the fades
 * are the same easeOut curves.
 */
private object MacMotion : MotionScheme {
    private const val BOUNCE = 0.85f
    override fun <T> fastSpatialSpec(): FiniteAnimationSpec<T> = spring(BOUNCE, 987f)
    override fun <T> defaultSpatialSpec(): FiniteAnimationSpec<T> = spring(BOUNCE, 439f)
    override fun <T> slowSpatialSpec(): FiniteAnimationSpec<T> = spring(BOUNCE, 322f)
    override fun <T> fastEffectsSpec(): FiniteAnimationSpec<T> = tween(120, easing = EaseOut)
    override fun <T> defaultEffectsSpec(): FiniteAnimationSpec<T> = tween(180, easing = EaseOut)
    override fun <T> slowEffectsSpec(): FiniteAnimationSpec<T> = tween(300, easing = EaseOut)
}
