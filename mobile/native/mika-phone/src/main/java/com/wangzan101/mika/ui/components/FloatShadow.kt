package com.wangzan101.mika.ui.components

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.unit.dp
import com.wangzan101.mika.ui.theme.MikaColors

/** 悬浮元素的阴影（输入栏、浮在内容上的按钮）；与 Mika `Surfaces.kt` 一致。 */
fun Modifier.floatShadow(colors: MikaColors, shape: Shape): Modifier =
    shadow(
        14.dp, shape, clip = false,
        ambientColor = colors.floatShadow.copy(alpha = 0.3f),
        spotColor = colors.floatShadow.copy(alpha = 0.35f),
    )
