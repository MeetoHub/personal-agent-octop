package com.wangzan101.mika.ui.theme

import android.content.Context
import android.provider.Settings
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf

/** 系统「移除动画」（动画时长缩放为 0）时为真。 */
fun animationsOff(context: Context): Boolean =
    Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f

val LocalReduceMotion = staticCompositionLocalOf { false }

object MikaTheme {
    val colors: MikaColors
        @Composable @ReadOnlyComposable get() = LocalMikaColors.current

    val reduceMotion: Boolean
        @Composable @ReadOnlyComposable get() = LocalReduceMotion.current
}

/**
 * 简化自 Mika 的 `ui/theme/Theme.kt`：只保留 PiP / 浮层要用的颜色与动效开关。
 * 本 App 的页面主题是 Octop 自己的；这里只在 Mika 同款组件外面套一层，保证 1:1 观感。
 */
@Composable
fun MikaTheme(
    dark: Boolean = isSystemInDarkTheme(),
    reduceMotion: Boolean = false,
    content: @Composable () -> Unit,
) {
    CompositionLocalProvider(
        LocalMikaColors provides if (dark) DarkColors else LightColors,
        LocalReduceMotion provides reduceMotion,
        content = content,
    )
}
