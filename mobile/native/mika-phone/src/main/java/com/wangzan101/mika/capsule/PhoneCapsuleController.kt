package com.wangzan101.mika.capsule

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Rect
import android.os.Build
import android.util.Log
import android.view.Gravity
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.wangzan101.mika.cap.phone.PhoneControlRuntime
import com.wangzan101.mika.cap.phone.PhoneServices
import com.wangzan101.mika.cap.phone.a11y.OverlayArea
import com.wangzan101.mika.cap.phone.a11y.OverlayDrag
import com.wangzan101.mika.cap.phone.a11y.OverlayHost
import com.wangzan101.mika.cap.phone.a11y.OverlayPlacement
import com.wangzan101.mika.cap.phone.a11y.OverlayWindow
import com.wangzan101.mika.cap.phone.a11y.ScreenAccessibility
import com.wangzan101.mika.ui.components.floatShadow
import com.wangzan101.mika.ui.theme.MikaIcons
import com.wangzan101.mika.ui.theme.MikaRadius
import com.wangzan101.mika.ui.theme.MikaShapes
import com.wangzan101.mika.ui.theme.MikaTheme
import com.wangzan101.mika.ui.theme.MikaType
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * 桌面悬浮胶囊（与 Mika 同一套无障碍浮层 + 停靠算法）：
 * 有手机操控会话时显示实时画面缩略；点一下展开成卡片，可直接在卡片里看/点虚拟屏。
 *
 * 与 Mika 原版的差别只在数据源：Mika 的胶囊读它的 TaskService/ChatViewModel；
 * 我们读的是 router 驱动的那块虚拟屏。外观、拖拽吸边、展开动效、无障碍浮层机制保持一致。
 */
class PhoneCapsuleController(context: Context) {
    private val app = context.applicationContext
    private val services = PhoneServices.of(app)
    private val control = services.control
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private var window: OverlayWindow? = null
    private var host: OverlayHost? = null
    private var accessibility: ScreenAccessibility? = null
    private var lastForeground: Boolean? = null
    private var expanded by mutableStateOf(false)
    private var dock = CapsuleDock(DockSide.Right, 0.62f)
    private var area: DockArea? = null
    private var curX = 0
    private var curY = 0
    private var dragStartX = 0
    private var dragStartY = 0
    private var started = false

    fun start() {
        if (started) return
        started = true
        scope.launch {
            ScreenAccessibility.instance.collectLatest { service ->
                accessibility = service
                syncWindow()
            }
        }
        scope.launch {
            control.state.collect {
                if (it is PhoneControlRuntime.State.Stopped) expanded = false
                syncWindow()
            }
        }
        // App 在前台时不显示桌面胶囊（对话页有自己的小窗）；退到后台才出现
        scope.launch {
            while (true) {
                kotlinx.coroutines.delay(500)
                val fg = appForeground()
                if (fg != lastForeground) {
                    lastForeground = fg
                    syncWindow()
                }
            }
        }
    }

    private fun appForeground(): Boolean = runCatching {
        androidx.lifecycle.ProcessLifecycleOwner.get().lifecycle.currentState
            .isAtLeast(androidx.lifecycle.Lifecycle.State.STARTED)
    }.getOrDefault(false)

    /** 只有「会话真的在用」且「App 在后台」时才挂桌面胶囊。 */
    private fun syncWindow() {
        val active = control.state.value is PhoneControlRuntime.State.Ready ||
            control.state.value is PhoneControlRuntime.State.Starting
        val service = accessibility
        if (active && service != null && !appForeground()) {
            ensureWindow(service)
        } else {
            closeWindow()
        }
    }

    fun stop() {
        started = false
        closeWindow()
    }

    private fun ensureWindow(service: ScreenAccessibility) {
        if (window != null) return
        val overlay = service.overlays().also { host = it }
        area = dockArea(overlay)
        val w = overlay.open(
            placementFor(false),
            onOutside = { if (expanded) { expanded = false; reposition() } },
            content = {
                MikaTheme(dark = isSystemInDarkTheme()) {
                    CapsuleSurface(
                        control = control,
                        expanded = expanded,
                        onToggle = { toggle(service) },
                        onBack = { scope.launch { control.pipInput.back() } },
                        onStop = { scope.launch { control.stop() } },
                        onSwipe = { a, b, c, d, ms -> scope.launch { control.pipInput.swipe(listOf(a to b, c to d), ms) } },
                        onTap = { x, y -> scope.launch { control.pipInput.tap(x, y) } },
                    )
                }
            },
        ) ?: return
        window = w
        val drag = object : OverlayDrag {
            override fun start() {
                dragStartX = curX
                dragStartY = curY
            }

            override fun move(dx: Float, dy: Float) {
                val a = area ?: return
                val x = CapsuleDocking.dragX(dragStartX + dx.roundToInt(), a, w.width)
                val y = CapsuleDocking.fitY(dragStartY + dy.roundToInt(), a, w.height)
                place(x, y)
            }

            override fun end(dx: Float, dy: Float) {
                val a = area ?: return
                val docked = CapsuleDocking.release(
                    CapsuleDocking.dragX(dragStartX + dx.roundToInt(), a, w.width),
                    CapsuleDocking.fitY(dragStartY + dy.roundToInt(), a, w.height),
                    w.width, w.height, a,
                )
                dock = docked
                reposition()
            }
        }
        w.draggable(drag)
        w.onResize {
            // 展开/收起后尺寸变了：按新的宽高重新贴边
            reposition()
            w.draggable(if (expanded) null else drag)
        }
        reposition()
    }

    private fun toggle(service: ScreenAccessibility) {
        if (!expanded && control.state.value is PhoneControlRuntime.State.Stopped) {
            scope.launch { control.start() }
        }
        expanded = !expanded
        val overlay = host ?: return
        area = dockArea(overlay)
        reposition()
    }

    private fun reposition() {
        val w = window ?: return
        val h = host ?: return
        area = dockArea(h)
        val a = area ?: return
        if (w.width <= 0 || w.height <= 0) return
        val x = CapsuleDocking.dockedX(dock.side, a, w.width)
        val y = if (expanded) {
            ((a.top + a.bottom - w.height) / 2f).roundToInt().coerceIn(a.top, maxOf(a.top, a.bottom - w.height))
        } else {
            CapsuleDocking.y(dock.fraction, a, w.height)
        }
        place(x, y)
    }

    private fun place(x: Int, y: Int) {
        curX = x
        curY = y
        window?.place(OverlayPlacement(PLACE_GRAVITY, x, y))
    }

    private fun placementFor(expandedNow: Boolean): OverlayPlacement {
        val a = area ?: DockArea(1080, 0, 0, 1080, 1920, 0, 1080)
        val x = CapsuleDocking.dockedX(dock.side, a, if (expandedNow) 720 else 168)
        val y = CapsuleDocking.y(dock.fraction, a, if (expandedNow) 720 else 168)
        return OverlayPlacement(PLACE_GRAVITY, x, y)
    }

    private fun closeWindow() {
        window?.close()
        window = null
        host = null
        expanded = false
    }

    private fun dockArea(overlay: OverlayHost): DockArea {
        val a: OverlayArea = overlay.area()
        val d = app.resources.displayMetrics.density
        return DockArea.of(
            a,
            margin = (12 * d).roundToInt(),
            gap = (12 * d).roundToInt(),
            room = (12 * d).roundToInt(),
        )
    }

    private companion object {
        val PLACE_GRAVITY = Gravity.TOP or Gravity.START
    }
}

/** 窗口里的内容：收起是一颗圆胶囊，展开是带实时画面的卡片。 */
@Composable
private fun CapsuleSurface(
    control: PhoneControlRuntime,
    expanded: Boolean,
    onToggle: () -> Unit,
    onBack: () -> Unit,
    onStop: () -> Unit,
    onTap: (Float, Float) -> Unit,
    onSwipe: (Float, Float, Float, Float, Long) -> Unit,
) {
    val state by control.state.collectAsState()
    val frame by control.frames.collectAsState()
    val target by control.targetPackage.collectAsState()
    val running = state is PhoneControlRuntime.State.Ready
    val busy = state is PhoneControlRuntime.State.Starting
    val c = MikaTheme.colors

    if (!expanded) {
        val breath = rememberInfiniteTransition(label = "capsule").animateFloat(
            1f, 0.5f, infiniteRepeatable(tween(1100), RepeatMode.Reverse), label = "capsuleBreath",
        ).value
        Box(
            Modifier
                .size(58.dp)
                .floatShadow(c, CircleShape)
                .clip(CircleShape)
                .background(c.glass)
                .border(if (busy) 2.dp else 1.dp, if (busy) c.warnSolid.copy(alpha = breath) else c.glassEdge, CircleShape)
                .pointerInput(Unit) { detectTapGestures { onToggle() } },
            contentAlignment = Alignment.Center,
        ) {
            val f = frame
            if (f != null) {
                Image(
                    f.asImageBitmap(), null,
                    Modifier.fillMaxSize().alpha(0.55f),
                    contentScale = ContentScale.Crop,
                )
            }
            Icon(
                MikaIcons.Screens, "手机操控",
                Modifier.size(24.dp),
                tint = if (running) c.ok else c.ink2,
            )
        }
        return
    }

    Row(
        Modifier
            .width(360.dp)
            .floatShadow(c, MikaShapes.Sheet)
            .clip(MikaShapes.Sheet)
            .background(c.glass)
            .border(0.5.dp, c.glassEdge, MikaShapes.Sheet)
            .padding(12.dp),
    ) {
        // 左边：状态与操控按钮（Mika 卡片左侧的对话/状态区）
        Column(Modifier.width(118.dp).height(320.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("手机操控", style = MikaType.Title, color = c.ink)
                Spacer(Modifier.weight(1f))
                Box(
                    Modifier.size(28.dp).clip(CircleShape)
                        .pointerInput(Unit) { detectTapGestures { onToggle() } },
                    contentAlignment = Alignment.Center,
                ) { Icon(MikaIcons.Close, "收起", Modifier.size(15.dp), tint = c.ink2) }
            }
            Spacer(Modifier.height(4.dp))
            Text(
                when (state) {
                    PhoneControlRuntime.State.Ready -> target?.substringAfterLast('.') ?: "虚拟屏已就绪"
                    is PhoneControlRuntime.State.Starting -> (state as PhoneControlRuntime.State.Starting).step
                    PhoneControlRuntime.State.Stopped -> "未启动"
                    is PhoneControlRuntime.State.Failed -> (state as PhoneControlRuntime.State.Failed).reason
                },
                style = MikaType.Hint, color = c.ink3, maxLines = 3,
            )
            Spacer(Modifier.weight(1f))
            CapsuleButton("返回", onBack)
            Spacer(Modifier.height(6.dp))
            CapsuleButton("收起", onToggle)
            Spacer(Modifier.height(6.dp))
            CapsuleButton("停止", onStop)
        }
        Spacer(Modifier.width(10.dp))
        // 右边：虚拟屏实时画面，可直接点/滑
        val f = frame
        Box(
            Modifier
                .weight(1f)
                .height(320.dp)
                .clip(RoundedCornerShape(16.dp))
                .background(c.fill),
            contentAlignment = Alignment.Center,
        ) {
            if (f != null) {
                var viewport by remember { mutableStateOf(IntSize.Zero) }
                var start by remember { mutableStateOf<Offset?>(null) }
                var end by remember { mutableStateOf<Offset?>(null) }
                var startAt by remember { mutableStateOf(0L) }
                fun fraction(p: Offset): Pair<Float, Float>? {
                    val vw = viewport.width.toFloat()
                    val vh = viewport.height.toFloat()
                    if (vw <= 0 || vh <= 0) return null
                    val scale = min(vw / f.width, vh / f.height)
                    val dw = f.width * scale
                    val dh = f.height * scale
                    val fx = (p.x - (vw - dw) / 2f) / dw
                    val fy = (p.y - (vh - dh) / 2f) / dh
                    return if (fx in 0f..1f && fy in 0f..1f) fx to fy else null
                }
                Image(
                    f.asImageBitmap(), "手机虚拟屏",
                    Modifier.fillMaxSize().onSizeChanged { viewport = it }
                        .pointerInput(f) {
                            detectTapGestures { fraction(it)?.let { (a, b) -> onTap(a, b) } }
                        }
                        .pointerInput(f) {
                            detectDragGestures(
                                onDragStart = { start = it; startAt = System.currentTimeMillis() },
                                onDragEnd = {
                                    val a = start
                                    val b = end
                                    if (a != null && b != null) {
                                        val fa = fraction(a)
                                        val fb = fraction(b)
                                        if (fa != null && fb != null) {
                                            onSwipe(fa.first, fa.second, fb.first, fb.second,
                                                (System.currentTimeMillis() - startAt).coerceIn(80, 1500))
                                        }
                                    }
                                    start = null; end = null
                                },
                            ) { change, _ -> end = change.position }
                        },
                    contentScale = ContentScale.Fit,
                )
            } else {
                Text(
                    when (state) {
                        is PhoneControlRuntime.State.Failed -> (state as PhoneControlRuntime.State.Failed).reason
                        is PhoneControlRuntime.State.Starting -> (state as PhoneControlRuntime.State.Starting).step
                        else -> "等待画面"
                    },
                    style = MikaType.Hint, color = c.ink3,
                )
            }
        }
    }
}

@Composable
private fun CapsuleButton(label: String, onClick: () -> Unit) {
    val c = MikaTheme.colors
    Box(
        Modifier
            .clip(MikaShapes.Pill)
            .background(c.fill)
            .border(0.5.dp, c.edge, MikaShapes.Pill)
            .pointerInput(Unit) { detectTapGestures { onClick() } }
            .padding(horizontal = 14.dp, vertical = 7.dp),
    ) { Text(label, style = MikaType.Hint, color = c.ink2) }
}
