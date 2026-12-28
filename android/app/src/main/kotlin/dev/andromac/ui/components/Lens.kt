// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import android.graphics.RenderEffect
import android.graphics.RuntimeShader
import android.graphics.Shader
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asComposeRenderEffect
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.toArgb

/**
 * A drop of glass that rises out of the [TabBar] while its pill moves or is held: what lies under it is a
 * sixth larger, bends at its rim with a trace of colour, and the rim catches the light. Needs Android 13's shaders.
 */
@RequiresApi(Build.VERSION_CODES.TIRAMISU)
class Lens {
    private val shader = RuntimeShader(
        """
        uniform shader content;
        uniform float2 center;
        uniform float2 extent;
        uniform float lift;

        half4 main(float2 at) {
            float2 p = at - center;
            float r = min(extent.x, extent.y);
            // How far inside the capsule's edge, and which way that edge faces.
            float2 q = p - clamp(p, -(extent - r), extent - r);
            float depth = r - length(q);
            if (depth <= 0.0) {
                // It stands above the bar, so it throws a soft shadow on it.
                half4 under = content.eval(at);
                half shade = half(exp(depth * 6.0 / r) * 0.16 * lift);
                return under * (1.0 - shade) + half4(0.0, 0.0, 0.0, shade);
            }
            float rim = 1.0 - smoothstep(0.0, r * 0.3, depth);
            float2 seen = center + p * (1.0 - lift * 0.16) - q * lift * rim * rim * 0.28;
            half4 color = content.eval(seen);
            // Thick glass splits the light where it bends most: red inwards, blue outwards.
            float2 split = q * lift * rim * rim * 0.06;
            color.r = content.eval(seen - split).r;
            color.b = content.eval(seen + split).b;
            float2 face = q / max(length(q), 0.001);
            float light = pow(1.0 - smoothstep(0.0, r * 0.13, depth), 2.0) * (0.25 + 0.75 * abs(dot(face, float2(0.6, 0.8))));
            // Premultiplied: light adds to what is there and never beyond white.
            return min(color + half4(half(lift * (light * 0.6 + 0.03))), half4(1.0));
        }
        """,
    )

    fun effect(center: Offset, pill: Size, lift: Float): androidx.compose.ui.graphics.RenderEffect {
        shader.setFloatUniform("center", center.x, center.y)
        shader.setFloatUniform("extent", pill.width / 2, pill.height / 2)
        shader.setFloatUniform("lift", lift)
        return RenderEffect.createRuntimeShaderEffect(shader, "content").asComposeRenderEffect()
    }
}

/**
 * The sheet of glass the [TabBar] lies on: the page behind it blurred and a little more colourful, bent
 * along the edge as in a thick pane, with light on the two edges that face it. What is behind is kept
 * dark enough, or light enough, for the labels to be read over a white or a black picture.
 */
@RequiresApi(Build.VERSION_CODES.TIRAMISU)
class Pane {
    private val shader = RuntimeShader(
        """
        uniform shader content;
        uniform float2 size;
        uniform float band;
        uniform float dark;
        layout(color) uniform half4 tint;

        half4 main(float2 at) {
            float2 middle = size * 0.5;
            float2 p = at - middle;
            float r = min(middle.x, middle.y);
            float2 q = p - clamp(p, -(middle - r), middle - r);
            float depth = r - length(q);
            float2 face = q / max(length(q), 0.001);
            float rim = 1.0 - smoothstep(0.0, band, depth);
            half3 color = content.eval(at - face * rim * rim * band * 1.6).rgb;
            half level = dot(color, half3(0.2126, 0.7152, 0.0722));
            color = clamp(mix(half3(level), color, 1.5), 0.0, 1.0);
            if (dark > 0.5) color *= min(1.0, 0.4 / max(level, 0.001));
            else color = mix(color, half3(1.0), clamp((0.72 - level) / max(1.0 - level, 0.001), 0.0, 1.0));
            color = mix(color, tint.rgb, tint.a);
            float light = pow(1.0 - smoothstep(0.0, band * 0.3, depth), 2.0) * pow(abs(dot(face, float2(0.5, 0.866))), 2.0);
            return half4(min(color + half3(light * (dark > 0.5 ? 0.28 : 0.5)), half3(1.0)), 1.0);
        }
        """,
    )
    private var made: Triple<Size, Color, Float>? = null
    private var effect: androidx.compose.ui.graphics.RenderEffect? = null

    /** [dp] is one dp in pixels. Built again only for another size or theme. */
    fun effect(size: Size, tint: Color, dp: Float): androidx.compose.ui.graphics.RenderEffect {
        val key = Triple(size, tint, dp)
        effect?.takeIf { made == key }?.let { return it }
        shader.setFloatUniform("size", size.width, size.height)
        shader.setFloatUniform("band", 12 * dp)
        shader.setFloatUniform("dark", if (tint.luminance() < 0.5f) 1f else 0f)
        shader.setColorUniform("tint", tint.toArgb())
        val blur = RenderEffect.createBlurEffect(14 * dp, 14 * dp, Shader.TileMode.CLAMP)
        made = key
        return RenderEffect.createChainEffect(RenderEffect.createRuntimeShaderEffect(shader, "content"), blur)
            .asComposeRenderEffect().also { effect = it }
    }
}
