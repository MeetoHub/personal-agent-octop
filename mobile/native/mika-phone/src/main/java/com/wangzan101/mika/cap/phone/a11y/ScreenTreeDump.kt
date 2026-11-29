package com.wangzan101.mika.cap.phone.a11y

import android.graphics.Rect
import android.view.accessibility.AccessibilityNodeInfo
import org.json.JSONArray
import org.json.JSONObject

/**
 * 把虚拟屏上的无障碍树压成一段 JSON：每个节点只留规划需要的字段（文字、类名、可点/可编辑、屏幕坐标、层级）。
 * 读的是 [ScreenAccessibility.windowsOn]（按屏号过滤），所以读的是 Mika 虚拟屏，不是用户主屏。
 */
object ScreenTreeDump {

    fun dump(service: ScreenAccessibility, displayId: Int, maxNodes: Int = 600): JSONObject {
        val nodes = JSONArray()
        val roots = service.windowsOn(displayId)
            .sortedByDescending { it.layer }
            .mapNotNull { runCatching { it.root }.getOrNull() }
        var budget = maxNodes
        fun walk(node: AccessibilityNodeInfo, depth: Int, parent: Int) {
            if (budget <= 0) return
            budget--
            val index = nodes.length()
            val bounds = Rect().also(node::getBoundsInScreen)
            val text = node.text?.toString()?.takeIf { it.isNotBlank() }
            val desc = node.contentDescription?.toString()?.takeIf { it.isNotBlank() }
            val row = JSONObject()
                .put("i", index)
                .put("d", depth)
                .put("p", parent)
                .put("cls", node.className?.toString()?.substringAfterLast('.') ?: "")
                .put("pkg", node.packageName?.toString() ?: "")
                .put("b", intArrayOf(bounds.left, bounds.top, bounds.right, bounds.bottom).let {
                    JSONArray().apply { it.forEach(::put) }
                })
            if (text != null) row.put("t", text.take(300))
            if (desc != null) row.put("desc", desc.take(300))
            node.viewIdResourceName?.let { row.put("id", it.substringAfterLast('/')) }
            if (node.isClickable) row.put("click", true)
            if (node.isEditable) row.put("edit", true)
            if (node.isScrollable) row.put("scroll", true)
            if (node.isCheckable) row.put("check", node.isChecked)
            if (!node.isEnabled) row.put("off", true)
            nodes.put(row)
            for (i in 0 until node.childCount) {
                val child = runCatching { node.getChild(i) }.getOrNull() ?: continue
                walk(child, depth + 1, index)
            }
        }
        roots.forEach { walk(it, 0, -1) }
        return JSONObject().put("nodes", nodes)
    }
}
