package com.wangzan101.mika.cap.phone.setup

import android.content.Context
import android.os.SystemClock
import android.util.Log
import com.wangzan101.mika.cap.phone.a11y.ScreenAccessibility
import com.wangzan101.mika.core.shell.BuiltinShellControl
import com.wangzan101.mika.core.shell.PairingCode
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/**
 * 一次配对的全过程：找配对窗口、无障碍开着时自己读配对码（[PairingCodeReader]）、
 * 把码交给内置助手 [control]。跟着进程走，不跟界面（用户在系统设置里看配对码时本 App 已经不在前台）。
 *
 * 与 Mika 原实现的差别只在于去掉了通知输入框：本 App 的配对页自己提供输入框，
 * 读不到码时直接把错误交给页面显示，不再依赖通知栏 RemoteInput。
 */
class PairingCoordinator(context: Context, private val control: BuiltinShellControl) {
    private val app = context.applicationContext

    /** 配对、重试、解除配对这类动作也放这里跑：界面关了也要做完。 */
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private var watch: Job? = null
    private val deadline = SlidingDeadline(WINDOW_MS) { SystemClock.elapsedRealtime() }
    private val _repairing = MutableStateFlow(false)

    /** 用户点了「重新配对」且新的配对还没开始：助手即便在运行也要等新配对。 */
    val repairing: StateFlow<Boolean> = _repairing

    /** 最近一次填码的结果，配对页用它提示“不是 6 位数字”。 */
    private val _invalidCode = MutableStateFlow(false)
    val invalidCode: StateFlow<Boolean> = _invalidCode

    fun startRepair() { _repairing.value = true }

    fun cancelRepair() { _repairing.value = false }

    /** 开始一次配对：状态一变成「正在配对」就结束重新配对的等待。 */
    suspend fun pair(code: String, port: Int?) = coroutineScope {
        Log.i(TAG, "pairing with ${if (port != null) "port $port" else "the found port"}")
        val job = launch(start = CoroutineStart.UNDISPATCHED) { control.startPairing(code, port) }
        _repairing.value = false
        job.join()
    }

    /** 开始看着配对；已经在看就把时限从现在起重新算 [WINDOW_MS]。 */
    @Synchronized
    fun begin() {
        deadline.extend()
        control.startDiscovery()
        if (watch?.isActive == true) {
            Log.i(TAG, "already watching; deadline extended")
            return
        }
        Log.i(TAG, "watching for pairing (status ${control.status.value}, accessibility ${ScreenAccessibility.instance.value != null})")
        watch = scope.launch {
            val reader = launch { PairingCodeReader.run(app, control, this@PairingCoordinator) }
            if (!deadline.await(reader)) {
                Log.i(TAG, "stopped watching: no pairing within ${WINDOW_MS / 60_000} min")
                reader.cancel()
            }
            reader.cancel()
            control.stopDiscovery()
        }
    }

    @Synchronized
    fun end() {
        if (watch?.isActive == true) Log.i(TAG, "stopped watching")
        watch?.cancel()
        watch = null
        _repairing.value = false
        control.stopDiscovery()
    }

    /**
     * 配对页里填的码。不是 6 位数字就原地提示重填、不去试，返回 null；对的话马上开始配对。
     */
    fun submit(raw: String, port: Int?): Job? {
        val code = PairingCode.normalize(raw)
        if (code == null) {
            Log.i(TAG, "entered code is not 6 digits")
            _invalidCode.value = true
            return null
        }
        _invalidCode.value = false
        begin()
        return scope.launch { pair(code, port) }
    }

    private companion object {
        const val TAG = "OctopPairing"

        /** 配对窗口开着的时间有限；从最后一次 [begin] 起超过这么久没配上就不再找，下次 [begin] 再开始。 */
        const val WINDOW_MS = 10 * 60_000L
    }
}
