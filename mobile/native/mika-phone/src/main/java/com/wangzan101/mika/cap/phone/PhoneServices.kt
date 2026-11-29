package com.wangzan101.mika.cap.phone

import android.content.Context
import com.wangzan101.mika.cap.phone.setup.BuiltinShellManager
import com.wangzan101.mika.cap.phone.setup.PairingCoordinator
import com.wangzan101.mika.cap.phone.shell.BuiltinShellConnection
import com.wangzan101.mika.cap.phone.shell.HelperHub
import com.wangzan101.mika.cap.phone.shell.SharedShell
import com.wangzan101.mika.core.shell.BuiltinShellControl
import com.wangzan101.mika.settings.RecoverySettings

/**
 * 手机能力在 Octop 进程里的服务，由 App 建一份、经 [Owner] 给出：
 * 配对、经无线调试起内置助手、看门狗，以及任务共用的那条 shell 连接。
 * 助手进程（HelperMain、ShellService）跑在 shell 身份下，没有 App 对象，不经这里。
 */
class PhoneServices(context: Context) {
    private val app = context.applicationContext

    /** 助手交来 Binder 的落点：助手只认一个进程里的一个落点。 */
    val hub = HelperHub(app)

    /** 配对、经 adbd 起助手、看门狗。 */
    val shellManager = BuiltinShellManager(app, hub) { recoverySettings.consent.value }

    /** 内置助手本身（状态、配对、重试、解除配对）。 */
    val shellControl: BuiltinShellControl get() = shellManager.engine

    /** 自动恢复与授权开关的设置。 */
    val recoverySettings: RecoverySettings by lazy { RecoverySettings(RecoverySettings.prefs(app)) }

    /** 任务与启动恢复共用的那条 shell 连接。 */
    val sharedShell = SharedShell { BuiltinShellConnection(hub) { shellManager.need() } }

    /** 一次配对的全过程。 */
    val pairing: PairingCoordinator by lazy { PairingCoordinator(app, shellControl) }

    /** 手机操控会话：虚拟屏、实时画面、触摸注入。 */
    val control: PhoneControlRuntime by lazy { PhoneControlRuntime(app, this) }

    /** 桌面悬浮胶囊：无障碍浮层 + 实时画面 + 点按操控。 */
    private var capsule: com.wangzan101.mika.capsule.PhoneCapsuleController? = null

    private var started = false

    /** App 启动时调一次：开始看着助手、无线调试一打开就试着连回去。 */
    @Synchronized
    fun start() {
        if (started) return
        started = true
        shellManager.start()
        capsule = com.wangzan101.mika.capsule.PhoneCapsuleController(app).also { it.start() }
    }

    interface Owner {
        val phone: PhoneServices
    }

    companion object {
        fun of(context: Context): PhoneServices =
            (context.applicationContext as? Owner)?.phone
                ?: error(
                    "the Application (${context.applicationContext.javaClass.name}) must implement " +
                        "PhoneServices.Owner to provide the phone's shared services",
                )
    }
}
