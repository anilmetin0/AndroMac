// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import android.graphics.RenderEffect
import android.graphics.RuntimeShader
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.asComposeRenderEffect

/**
 * A drop of glass over the [TabBar] while its pill moves or is held: the icons under it are a little
 * larger, bend at its rim, and the rim catches the light. Needs Android 13's shaders.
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
            if (depth <= 0.0) return content.eval(at);
            float rim = 1.0 - smoothstep(0.0, r * 0.22, depth);
            half4 color = content.eval(center + p * (1.0 - lift * 0.08) - q * lift * rim * rim * 0.16);
            float2 face = q / max(length(q), 0.001);
            float light = pow(rim, 3.0) * (0.2 + 0.8 * abs(dot(face, float2(0.6, 0.8))));
            // Premultiplied: light adds to what is there and never beyond white.
            return min(color + half4(half(light * lift * 0.4)), half4(1.0));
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
