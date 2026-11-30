package com.octop.mobile

import android.app.Activity
import android.content.Context
import androidx.core.app.NotificationManagerCompat
import com.wangzan101.mika.cap.phone.PhoneControlRuntime
import com.wangzan101.mika.cap.phone.PhoneServices
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * 手机能力的补充诊断通道。
 *
 * 为什么单独开一条：[OctopNativeChannel] 只暴露状态，不暴露「会话有没有真的建屏」
 * 和「第一帧有没有到」。设置页和虚拟屏小窗需要这两项来判断
 * 「ready 但黑屏」是无线调试/无障碍问题还是只是还没出帧；该通道只读本地状态，不发网络请求。
 */
object PhoneControlExtChannel {

    private const val NAME = "octop/phone_ext"

    fun register(activity: Activity, engine: FlutterEngine) {
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, NAME)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "phoneExt.notificationAccess" ->
                    result.success(notificationAccess(activity))

                "phoneExt.screenInfo" ->
                    result.success(screenInfo(activity))

                "phoneExt.startScreen" -> runScreen(activity, result, restart = false)

                "phoneExt.restartScreen" -> runScreen(activity, result, restart = true)

                "phoneExt.stopScreen" -> CoroutineScope(Dispatchers.IO).launch {
                    runCatching { services(activity)?.control?.stop() }
                    withContext(Dispatchers.Main) { result.success(null) }
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun services(context: Context): PhoneServices? =
        runCatching { PhoneServices.of(context) }.getOrNull()

    /** 通知使用权：系统「通知使用权」列表里有没有本 App。 */
    private fun notificationAccess(context: Context): Boolean = runCatching {
        NotificationManagerCompat.getEnabledListenerPackages(context)
            .contains(context.packageName)
    }.getOrDefault(false)

    /**
     * 虚拟屏会话的实时诊断：状态、逻辑尺寸、有没有收到过帧。
     * 直接读 PhoneControlRuntime 的 StateFlow，不做额外截屏或输入注入。
     */
    private fun screenInfo(context: Context): Map<String, Any?> {
        val control = services(context)?.control
        val runtimeState = runCatching { control?.state?.value }.getOrNull()
        val size = runCatching { control?.displaySize?.value }.getOrNull()
        val frame = runCatching { control?.frames?.value }.getOrNull()
        val frameOk = runCatching {
            frame != null && !frame.isRecycled && frame.width > 0 && frame.height > 0
        }.getOrDefault(false)
        return mapOf(
            "state" to when (runtimeState) {
                is PhoneControlRuntime.State.Ready -> "ready"
                is PhoneControlRuntime.State.Starting -> "starting"
                is PhoneControlRuntime.State.Failed -> "failed"
                else -> "stopped"
            },
            "detail" to when (runtimeState) {
                is PhoneControlRuntime.State.Starting -> runtimeState.step
                is PhoneControlRuntime.State.Failed -> runtimeState.reason
                else -> ""
            },
            "frameAvailable" to frameOk,
            "frameWidth" to if (frameOk) frame?.width ?: 0 else 0,
            "frameHeight" to if (frameOk) frame?.height ?: 0 else 0,
            "displayWidth" to (size?.first ?: 0),
            "displayHeight" to (size?.second ?: 0),
        )
    }

    private fun runScreen(
        activity: Activity,
        result: MethodChannel.Result,
        restart: Boolean,
    ) {
        CoroutineScope(Dispatchers.IO).launch {
            val control = services(activity)?.control
            val ok = runCatching {
                if (control == null) return@runCatching false
                if (restart) {
                    control.stop()
                    // 等 DisplayManager 把上一块虚拟屏拆干净，再建新的
                    delay(300)
                }
                control.start()
            }.getOrDefault(false)
            withContext(Dispatchers.Main) { result.success(ok) }
        }
    }
}
