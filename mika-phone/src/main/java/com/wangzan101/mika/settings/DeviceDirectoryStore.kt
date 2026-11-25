package com.wangzan101.mika.settings

import android.content.Context

/**
 * 兼容层：Mika 的目录授权存储。本 App 只暴露手机操控需要的虚拟屏与输入注入，
 * 不把「设备文件浏览」能力带给 router，所以这里始终返回空授权。
 */
class DeviceDirectoryAuthorizationSnapshot(
    val revision: Long,
    val directories: List<Directory>,
) {
    data class Directory(val path: String, val includeSubdirectories: Boolean)
}

class DeviceDirectoryStore private constructor() {
    fun clearSync() = Unit

    fun authorizationSnapshot(): DeviceDirectoryAuthorizationSnapshot =
        DeviceDirectoryAuthorizationSnapshot(0L, emptyList())

    fun acknowledgeSynced(revision: Long): Boolean = true

    companion object {
        private val instance = DeviceDirectoryStore()
        fun get(context: Context): DeviceDirectoryStore = instance
    }
}
