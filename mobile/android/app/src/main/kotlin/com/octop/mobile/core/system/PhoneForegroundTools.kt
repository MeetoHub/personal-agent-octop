package com.octop.mobile.core.system

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
import android.graphics.Path
import android.os.Bundle
import android.view.Display
import android.view.accessibility.AccessibilityNodeInfo
import com.octop.mobile.core.phone.PhoneControlPrefs
import com.wangzan101.mika.cap.phone.PhoneServices
import com.wangzan101.mika.cap.phone.a11y.ScreenAccessibility
import com.wangzan101.mika.cap.phone.a11y.ScreenTreeDump
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * 第二层：无障碍前台操作。router 在用户当前的主屏上打开 App、读界面、点/滑/输入。
 *
 * 和第三层虚拟屏完全分开：这里动的是用户看得见的主屏，所以默认关闭，
 * 只有用户打开「允许 router 在前台操作」且无障碍服务在运行时才执行。
 */
object PhoneForegroundTools {

    const val FG_OPEN_APP = "fg.open_app"
    const val FG_UI = "fg.ui"
    const val FG_TAP = "fg.tap"
    const val FG_SWIPE = "fg.swipe"
    const val FG_BACK = "fg.back"
    const val FG_TEXT = "fg.text"

    val TOOLS: List<String> = listOf(FG_OPEN_APP, FG_UI, FG_TAP, FG_SWIPE, FG_BACK, FG_TEXT)

    suspend fun call(ctx: Context, tool: String, args: JSONObject): JSONObject? {
        if (tool !in TOOLS) return null
        if (!PhoneControlPrefs.allowForeground(ctx)) return fail("foreground_disabled")
        val service = ScreenAccessibility.instance.value
        if (service == null && tool != FG_OPEN_APP) return fail("accessibility_unavailable")

        return try {
            when (tool) {
                FG_OPEN_APP -> openApp(ctx, args.optString("app", args.optString("package", "")))
                FG_UI -> {
                    val tree = withContext(Dispatchers.IO) {
                        ScreenTreeDump.dump(service!!, Display.DEFAULT_DISPLAY, args.optInt("max_nodes", 600))
                    }
                    ok(JSONObject().put("tree", tree))
                }
                FG_TAP -> {
                    val x = args.optInt("x", -1)
                    val y = args.optInt("y", -1)
                    if (x < 0 || y < 0) return fail("missing_coordinates")
                    val path = Path().apply { moveTo(x.toFloat(), y.toFloat()) }
                    if (service!!.gesture(Display.DEFAULT_DISPLAY, path, 60)) ok(JSONObject().put("x", x).put("y", y))
                    else fail("tap_failed")
                }
                FG_SWIPE -> {
                    val path = Path().apply {
                        moveTo(args.optInt("x1", 0).toFloat(), args.optInt("y1", 0).toFloat())
                        lineTo(args.optInt("x2", 0).toFloat(), args.optInt("y2", 0).toFloat())
                    }
                    val ms = args.optLong("duration_ms", 300L).coerceIn(50, 5000)
                    if (service!!.gesture(Display.DEFAULT_DISPLAY, path, ms)) ok(JSONObject())
                    else fail("swipe_failed")
                }
                FG_BACK -> {
                    if (service!!.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)) ok(JSONObject())
                    else fail("back_failed")
                }
                FG_TEXT -> {
                    val text = args.optString("text", "")
                    if (text.isEmpty()) return fail("empty_text")
                    val focus = service!!.rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
                        ?: return fail("no_focused_field")
                    val bundle = Bundle().apply {
                        putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, text)
                    }
                    if (focus.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, bundle)) {
                        ok(JSONObject().put("chars", text.length))
                    } else {
                        fail("text_failed")
                    }
                }
                else -> null
            }
        } catch (e: Exception) {
            fail(e.message ?: "internal_error")
        }
    }

    private fun openApp(ctx: Context, needle: String): JSONObject {
        if (needle.isBlank()) return fail("missing_app")
        val pkg = com.wangzan101.mika.cap.phone.PhoneServices.of(ctx).control.launchableApps()
            .firstOrNull { (p, label) ->
                p.equals(needle, ignoreCase = true) ||
                    label.equals(needle, ignoreCase = true) ||
                    label.contains(needle)
            }?.first ?: return fail("app_not_found")
        val intent = ctx.packageManager.getLaunchIntentForPackage(pkg) ?: return fail("no_launch_entry")
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
        return runCatching {
            ctx.startActivity(intent)
            ok(JSONObject().put("package", pkg))
        }.getOrElse { fail("launch_failed") }
    }

    private fun ok(data: JSONObject) = JSONObject().put("ok", true).put("data", data)

    private fun fail(code: String) = JSONObject().put("ok", false).put("error", code)
}
