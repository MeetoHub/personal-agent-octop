package com.wangzan101.mika.cap.phone

import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.hardware.display.DisplayManager
import android.util.DisplayMetrics
import android.util.Log
import android.view.Display
import android.view.KeyEvent
import com.wangzan101.mika.cap.phone.display.AgentDisplay
import com.wangzan101.mika.cap.phone.display.PipInput
import com.wangzan101.mika.cap.phone.shell.ShellBinding
import com.wangzan101.mika.core.shell.BuiltinShellStatus
import com.wangzan101.mika.shell.IMikaShell
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/**
 * 手机操控会话：拿一条 shell 连接，建一块 Mika 同款虚拟屏，把画面与触摸交给上层。
 *
 * 这一层刻意只暴露原子能力（画面、点/滑/按键/文字、开 App），
 * 规划交给 NAS 上的 router；本地不跑 Mika 的 agent 循环。
 */
class PhoneControlRuntime(
    context: Context,
    private val services: PhoneServices,
) {
    private val app = context.applicationContext
    private val lock = Mutex()

    private var binding: ShellBinding? = null
    private var shell: IMikaShell? = null
    private var display: AgentDisplay? = null
    private var frameJob: kotlinx.coroutines.Job? = null
    private var ocrFrameAt = -1L
    private var ocrWidth = 0
    private var ocrHeight = 0
    private var ocrCache: List<com.wangzan101.mika.cap.phone.a11y.OcrLine> = emptyList()

    private val _frames = MutableStateFlow<Bitmap?>(null)
    val frames: StateFlow<Bitmap?> = _frames.asStateFlow()

    private val _state = MutableStateFlow<State>(State.Stopped)
    val state: StateFlow<State> = _state.asStateFlow()

    private val _displaySize = MutableStateFlow(0 to 0)
    /** 虚拟屏逻辑尺寸（输入注入使用这套坐标）。 */
    val displaySize: StateFlow<Pair<Int, Int>> = _displaySize.asStateFlow()

    /** 虚拟屏编号；没建屏时为 null。无障碍读屏按它过滤窗口。 */
    val displayId: Int? get() = display?.displayId

    private val _targetPackage = MutableStateFlow<String?>(null)
    val targetPackage: StateFlow<String?> = _targetPackage.asStateFlow()

    sealed interface State {
        data object Stopped : State
        data class Starting(val step: String) : State
        data object Ready : State
        data class Failed(val reason: String) : State
    }

    /** 屏幕画面上的触摸口，坐标是预览画面的 0..1。 */
    val pipInput: PipInput = object : PipInput {
        override suspend fun tap(fx: Float, fy: Float) {
            tapFraction(fx, fy)
        }

        override suspend fun swipe(points: List<Pair<Float, Float>>, durationMs: Long) {
            swipeFraction(points, durationMs)
        }

        override suspend fun back() {
            this@PhoneControlRuntime.back()
        }
    }

    suspend fun start(): Boolean = lock.withLock {
        if (_state.value == State.Ready) return true
        _state.value = State.Starting("连接手机助手")
        val sh = ensureHelper() ?: run {
            _state.value = State.Failed("手机助手未运行：请先在设置里完成无线调试配对")
            return false
        }
        if (display == null) {
            _state.value = State.Starting("创建虚拟屏")
            val metrics = DisplayMetrics().also {
                app.getSystemService(DisplayManager::class.java)
                    .getDisplay(Display.DEFAULT_DISPLAY).getRealMetrics(it)
            }
            val made = runCatching {
                AgentDisplay(
                    sh, metrics.widthPixels, metrics.heightPixels, metrics.densityDpi,
                    app.getSystemService(DisplayManager::class.java),
                )
            }.getOrElse { e ->
                Log.w(TAG, "create display failed", e)
                _state.value = State.Failed("创建虚拟屏失败：${e.message ?: e.javaClass.simpleName}")
                return false
            }
            display = made
            _displaySize.value = made.width to made.height
            frameJob?.cancel()
            frameJob = kotlinx.coroutines.CoroutineScope(Dispatchers.Default).launch {
                made.frames.collect { _frames.value = it }
            }
        }
        _state.value = State.Ready
        true
    }

    private suspend fun ensureHelper(): IMikaShell? {
        services.shellManager.need()
        val conn = binding ?: services.sharedShell.acquire().also { binding = it }
        val running = conn.shell.value ?: withTimeoutOrNull(HELPER_WAIT_MS) { conn.shell.filterNotNull().first() }
            ?: withTimeoutOrNull(HELPER_RETRY_WAIT_MS) {
                // 看门狗可能还在连：再催一次并多等一会儿
                services.shellManager.need()
                conn.shell.filterNotNull().first()
            }
        shell = running
        return running
    }

    suspend fun stop() = lock.withLock {
        _frames.value = null
        frameJob?.cancel()
        frameJob = null
        display?.release()
        display = null
        shell = null
        _displaySize.value = 0 to 0
        _targetPackage.value = null
        binding?.let { services.sharedShell.release() }
        binding = null
        _state.value = State.Stopped
    }

    /** 打开一个 App，把它放到虚拟屏上。返回 0 表示成功。 */
    suspend fun openApp(packageName: String): Int = withContext(Dispatchers.IO) {
        val d = display ?: return@withContext -1
        val sh = shell ?: return@withContext -1
        val result = runCatching { sh.startApp(d.displayId, packageName) }.getOrElse { -1 }
        if (result == 0) _targetPackage.value = packageName
        result
    }

    suspend fun tap(x: Int, y: Int): Boolean = withContext(Dispatchers.IO) {
        val d = display ?: return@withContext false
        val sh = shell ?: return@withContext false
        runCatching { sh.injectTap(d.displayId, x.coerceIn(0, d.width - 1), y.coerceIn(0, d.height - 1)) }
            .getOrDefault(false)
    }

    /** 归一化坐标点按。 */
    suspend fun tapFraction(fx: Float, fy: Float): Boolean {
        val (w, h) = displaySize.value
        if (w <= 0 || h <= 0) return false
        return tap((fx.coerceIn(0f, 1f) * (w - 1)).toInt(), (fy.coerceIn(0f, 1f) * (h - 1)).toInt())
    }

    suspend fun swipe(x1: Int, y1: Int, x2: Int, y2: Int, durationMs: Long): Boolean =
        withContext(Dispatchers.IO) {
            val d = display ?: return@withContext false
            val sh = shell ?: return@withContext false
            val duration = durationMs.coerceIn(50, 5_000)
            runCatching {
                sh.injectStroke(
                    d.displayId,
                    intArrayOf(x1.coerceIn(0, d.width - 1), x2.coerceIn(0, d.width - 1)),
                    intArrayOf(y1.coerceIn(0, d.height - 1), y2.coerceIn(0, d.height - 1)),
                    longArrayOf(0, duration),
                )
            }.getOrDefault(false)
        }

    suspend fun swipeFraction(points: List<Pair<Float, Float>>, durationMs: Long): Boolean =
        withContext(Dispatchers.IO) {
            if (points.size < 2) return@withContext false
            val d = display ?: return@withContext false
            val sh = shell ?: return@withContext false
            val duration = durationMs.coerceIn(50, 5_000)
            val n = points.size
            runCatching {
                sh.injectStroke(
                    d.displayId,
                    IntArray(n) { (points[it].first.coerceIn(0f, 1f) * (d.width - 1)).toInt() },
                    IntArray(n) { (points[it].second.coerceIn(0f, 1f) * (d.height - 1)).toInt() },
                    LongArray(n) { duration * it / (n - 1) },
                )
            }.getOrDefault(false)
        }

    suspend fun back(): Boolean = withContext(Dispatchers.IO) {
        val d = display ?: return@withContext false
        val sh = shell ?: return@withContext false
        runCatching { sh.injectKey(d.displayId, KeyEvent.KEYCODE_BACK) }.getOrDefault(false)
    }

    suspend fun key(keyCode: Int): Boolean = withContext(Dispatchers.IO) {
        val d = display ?: return@withContext false
        val sh = shell ?: return@withContext false
        runCatching { sh.injectKey(d.displayId, keyCode) }.getOrDefault(false)
    }

    suspend fun text(text: String): Boolean = withContext(Dispatchers.IO) {
        val d = display ?: return@withContext false
        val sh = shell ?: return@withContext false
        val taskId = runCatching { sh.topTaskId(d.displayId) }.getOrDefault(-1)
        val pkg = _targetPackage.value ?: runCatching { sh.packageOfTask(taskId) }.getOrNull() ?: return@withContext false
        // 先走 shell 键盘注入（ASCII 最稳），失败再退回剪贴板粘贴
        val direct = runCatching { sh.injectAsciiText(d.displayId, taskId, pkg, text) }.getOrDefault(0)
        if (direct == 1) return@withContext true
        runCatching {
            val saved = sh.savedClipText()
            if (sh.setClipText(text) != 0) return@runCatching false
            val ok = sh.injectCtrlKey(d.displayId, KeyEvent.KEYCODE_V)
            if (saved != null) sh.restoreClipText(saved, text) else sh.restoreClip()
            ok == 1
        }.getOrDefault(false)
    }

    /** 最新一帧的 PNG（已转正、原始分辨率）。 */
    suspend fun capturePng(): ByteArray? = withContext(Dispatchers.IO) {
        display?.latestFramePng()
    }

    suspend fun captureBitmap(): Bitmap? = withContext(Dispatchers.IO) {
        display?.latestFrameBitmap()
    }

    /** 虚拟屏最上面的包名；没有任务时为 null。 */
    suspend fun foregroundPackage(): String? = withContext(Dispatchers.IO) {
        val d = display ?: return@withContext null
        val sh = shell ?: return@withContext null
        runCatching { sh.topActivity(d.displayId)?.substringBefore('/') }.getOrNull()
    }

    /** 虚拟屏上的无障碍树（需要无障碍服务开着）。 */
    suspend fun uiDump(maxNodes: Int = 600): org.json.JSONObject? = withContext(Dispatchers.IO) {
        val id = displayId ?: return@withContext null
        val service = com.wangzan101.mika.cap.phone.a11y.ScreenAccessibility.instance.value
            ?: return@withContext null
        runCatching {
            com.wangzan101.mika.cap.phone.a11y.ScreenTreeDump.dump(service, id, maxNodes)
        }.getOrNull()
    }

    /**
     * 屏幕 JSON：无障碍树 + 本机 OCR（Mika 同款）。OCR 只在画面变化时重跑，
     * 同一帧复用上一次结果；返回的 JSON 用屏幕像素坐标，可直接给 tap/swipe。
     */
    suspend fun screenMap(maxNodes: Int = 600): org.json.JSONObject? = withContext(Dispatchers.IO) {
        val d = display ?: return@withContext null
        val service = com.wangzan101.mika.cap.phone.a11y.ScreenAccessibility.instance.value
            ?: return@withContext null
        val bitmap = d.latestFrameBitmap() ?: return@withContext null
        val width = bitmap.width
        val height = bitmap.height
        try {
            val tree = runCatching {
                com.wangzan101.mika.cap.phone.a11y.ScreenTreeDump.dump(service, d.displayId, maxNodes)
            }.getOrNull() ?: return@withContext null
            val ocr = ocrForFrame(bitmap, d.lastFrameAt() ?: 0L)
            com.wangzan101.mika.cap.phone.a11y.ScreenMapBuilder.build(width, height, tree, ocr)
        } finally {
            if (!bitmap.isRecycled) bitmap.recycle()
        }
    }

    private suspend fun ocrForFrame(
        bitmap: Bitmap,
        frameAt: Long,
    ): List<com.wangzan101.mika.cap.phone.a11y.OcrLine> {
        if (frameAt > 0 && frameAt == ocrFrameAt && bitmap.width == ocrWidth && bitmap.height == ocrHeight) {
            return ocrCache
        }
        val width = bitmap.width
        val height = bitmap.height
        val scale = minOf(1f, OCR_MAX_SIDE.toFloat() / maxOf(width, height))
        val scaled = if (scale < 1f) {
            Bitmap.createScaledBitmap(
                bitmap,
                (width * scale).toInt().coerceAtLeast(1),
                (height * scale).toInt().coerceAtLeast(1),
                true,
            )
        } else {
            bitmap
        }
        // PhoneOcr 负责回收传入的 bitmap；缩放过时原图由这里回收。
        if (scaled !== bitmap) bitmap.recycle()
        val lines = runCatching {
            com.wangzan101.mika.cap.phone.a11y.PhoneOcr.read(scaled)
        }.getOrElse { emptyList() }
        val mapped = if (scale < 1f) {
            val fx = width.toFloat() / scaled.width.coerceAtLeast(1)
            val fy = height.toFloat() / scaled.height.coerceAtLeast(1)
            lines.map { line ->
                line.copy(
                    bounds = listOf(
                        (line.bounds[0] * fx).toInt(),
                        (line.bounds[1] * fy).toInt(),
                        (line.bounds[2] * fx).toInt(),
                        (line.bounds[3] * fy).toInt(),
                    ),
                )
            }
        } else {
            lines
        }
        ocrFrameAt = frameAt
        ocrWidth = width
        ocrHeight = height
        ocrCache = mapped
        return mapped
    }

    /** 可启动的 App 列表（包名 + 显示名），给 router 选目标。 */
    fun launchableApps(): List<Pair<String, String>> {
        val pm = app.packageManager
        val intent = android.content.Intent(android.content.Intent.ACTION_MAIN).addCategory(android.content.Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(intent, 0)
            .mapNotNull { info ->
                val pkg = info.activityInfo?.packageName ?: return@mapNotNull null
                pkg to (info.loadLabel(pm).toString())
            }
            .distinctBy { it.first }
            .sortedBy { it.second }
    }

    /** 助手/配对状态，给设置页显示。 */
    val helperStatus: BuiltinShellStatus get() = services.shellControl.status.value

    private companion object {
        const val TAG = "OctopPhoneControl"
        const val HELPER_WAIT_MS = 20_000L
        const val HELPER_RETRY_WAIT_MS = 30_000L
        const val OCR_MAX_SIDE = 1920
    }
}
