package com.octop.mobile.core.system

import android.content.Context
import android.graphics.Bitmap
import android.util.Base64
import android.view.KeyEvent
import com.octop.mobile.core.phone.PhoneControlPrefs
import com.wangzan101.mika.cap.phone.PhoneControlRuntime
import com.wangzan101.mika.cap.phone.PhoneServices
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream

/**
 * Router 操作手机的原子工具：Mika 同款「无线调试 → shell 助手 → 虚拟屏」。
 *
 * 所有写操作都要先打开「允许 router 操作手机」；未打开时返回 control_disabled，
 * 不去偷偷点用户的手机。画面走虚拟屏，不会碰用户主屏。
 */
object PhoneControlTools {

    const val SCREEN_START = "screen.start"
    const val SCREEN_STOP = "screen.stop"
    const val SCREEN_STATUS = "screen.status"
    const val SCREEN_CAPTURE = "screen.capture"
    const val SCREEN_MAP = "screen.map"
    const val SCREEN_UI = "screen.ui"
    const val SCREEN_TAP = "screen.tap"
    const val SCREEN_SWIPE = "screen.swipe"
    const val SCREEN_TEXT = "screen.text"
    const val SCREEN_KEY = "screen.key"
    const val SCREEN_OPEN_APP = "screen.open_app"
    const val SCREEN_APPS = "screen.apps"

    val TOOLS: List<String> = listOf(
        SCREEN_START, SCREEN_STOP, SCREEN_STATUS, SCREEN_CAPTURE, SCREEN_MAP, SCREEN_UI,
        SCREEN_TAP, SCREEN_SWIPE, SCREEN_TEXT, SCREEN_KEY, SCREEN_OPEN_APP, SCREEN_APPS,
    )

    /** 不是本类的工具返回 null，交回 [PhoneTools] 处理。 */
    suspend fun call(ctx: Context, tool: String, args: JSONObject): JSONObject? {
        if (tool !in TOOLS) return null
        val allowed = PhoneControlPrefs.allowRouter(ctx)
        if (!allowed && tool !in setOf(SCREEN_STATUS, SCREEN_APPS)) return fail("control_disabled")

        val services = runCatching { PhoneServices.of(ctx) }.getOrNull()
            ?: return fail("phone_not_configured")
        val control = services.control

        return try {
            when (tool) {
                SCREEN_STATUS -> status(control, allowed)
                SCREEN_APPS -> ok(JSONObject().put("apps", appArray(control)))
                SCREEN_START -> {
                    if (!control.start()) return fail(stateReason(control))
                    args.optString("app").takeIf { it.isNotBlank() }?.let { openApp(control, it) }
                    status(control, allowed)
                }
                SCREEN_STOP -> {
                    control.stop()
                    ok(JSONObject().put("state", "stopped"))
                }
                SCREEN_CAPTURE -> capture(control)
                SCREEN_MAP -> {
                    if (!control.start()) return fail(stateReason(control))
                    val map = control.screenMap(args.optInt("max_nodes", 600))
                        ?: return fail("screen_map_unavailable")
                    ok(JSONObject().put("map", map))
                }
                SCREEN_UI -> {
                    if (!control.start()) return fail(stateReason(control))
                    val tree = control.uiDump(args.optInt("max_nodes", 600))
                        ?: return fail("accessibility_unavailable")
                    ok(JSONObject().put("tree", tree))
                }
                SCREEN_TAP -> {
                    if (!control.start()) return fail(stateReason(control))
                    val (w, h) = control.displaySize.value
                    val x = args.optInt("x", -1)
                    val y = args.optInt("y", -1)
                    val fx = args.optDouble("fx", -1.0)
                    val fy = args.optDouble("fy", -1.0)
                    if (x < 0 && (fx < 0 || fy < 0)) return fail("missing_coordinates")
                    val hit = if (x >= 0 && y >= 0) {
                        control.tap(x, y)
                    } else {
                        control.tapFraction(fx.toFloat(), fy.toFloat())
                    }
                    if (hit) ok(JSONObject().put("x", x).put("y", y).put("size", sizeJson(w, h))) else fail("tap_failed")
                }
                SCREEN_SWIPE -> {
                    if (!control.start()) return fail(stateReason(control))
                    val (w, h) = control.displaySize.value
                    val okSwipe = control.swipe(
                        args.optInt("x1", 0), args.optInt("y1", 0),
                        args.optInt("x2", 0), args.optInt("y2", 0),
                        args.optLong("duration_ms", 300L),
                    )
                    if (okSwipe) ok(JSONObject().put("size", sizeJson(w, h))) else fail("swipe_failed")
                }
                SCREEN_TEXT -> {
                    if (!control.start()) return fail(stateReason(control))
                    val text = args.optString("text", "")
                    if (text.isEmpty()) return fail("empty_text")
                    if (control.text(text)) ok(JSONObject().put("chars", text.length)) else fail("text_failed")
                }
                SCREEN_KEY -> {
                    if (!control.start()) return fail(stateReason(control))
                    val code = keyCode(args.optString("key", "")) ?: return fail("unknown_key")
                    if (control.key(code)) ok(JSONObject().put("key", args.optString("key"))) else fail("key_failed")
                }
                SCREEN_OPEN_APP -> {
                    if (!control.start()) return fail(stateReason(control))
                    openApp(control, args.optString("app", args.optString("package", "")))
                }
                else -> null
            }
        } catch (e: Exception) {
            fail(e.message ?: "internal_error")
        }
    }

    private fun status(control: PhoneControlRuntime, allowed: Boolean): JSONObject {
        val (w, h) = control.displaySize.value
        val state = when (val s = control.state.value) {
            PhoneControlRuntime.State.Stopped -> "stopped"
            is PhoneControlRuntime.State.Starting -> "starting"
            PhoneControlRuntime.State.Ready -> "ready"
            is PhoneControlRuntime.State.Failed -> "failed"
        }
        val data = JSONObject()
            .put("state", state)
            .put("allowed", allowed)
            .put("size", sizeJson(w, h))
            .put("target", control.targetPackage.value ?: JSONObject.NULL)
        if (control.state.value is PhoneControlRuntime.State.Failed) {
            data.put("reason", (control.state.value as PhoneControlRuntime.State.Failed).reason)
        }
        return ok(data)
    }

    private suspend fun capture(control: PhoneControlRuntime): JSONObject {
        if (!control.start()) return fail(stateReason(control))
        val bitmap = control.captureBitmap() ?: return fail("no_frame")
        val scaled = scale(bitmap, 720)
        val bytes = withContext(Dispatchers.IO) {
            ByteArrayOutputStream().also { scaled.compress(Bitmap.CompressFormat.JPEG, 70, it) }.toByteArray()
        }
        val (w, h) = control.displaySize.value
        return ok(
            JSONObject()
                .put("mime", "image/jpeg")
                .put("image_b64", Base64.encodeToString(bytes, Base64.NO_WRAP))
                .put("size", sizeJson(w, h))
                .put("hint", "画面坐标与 size 一致；点击用 screen.tap {x,y}"),
        )
    }

    private suspend fun openApp(control: PhoneControlRuntime, needle: String): JSONObject {
        if (needle.isBlank()) return fail("missing_app")
        val pkg = control.launchableApps().firstOrNull { (p, label) ->
            p.equals(needle, ignoreCase = true) || label.equals(needle, ignoreCase = true) || label.contains(needle)
        }?.first ?: return fail("app_not_found")
        val result = control.openApp(pkg)
        return when (result) {
            0 -> ok(JSONObject().put("package", pkg))
            1 -> fail("app_in_use_on_main_screen")
            2 -> fail("no_launch_entry")
            else -> fail("launch_failed")
        }
    }

    private fun appArray(control: PhoneControlRuntime): JSONArray {
        val arr = JSONArray()
        control.launchableApps().forEach { (pkg, label) ->
            arr.put(JSONObject().put("package", pkg).put("name", label))
        }
        return arr
    }

    private fun keyCode(name: String): Int? = when (name.lowercase()) {
        "back" -> KeyEvent.KEYCODE_BACK
        "home" -> KeyEvent.KEYCODE_HOME
        "enter" -> KeyEvent.KEYCODE_ENTER
        "delete", "backspace" -> KeyEvent.KEYCODE_DEL
        "tab" -> KeyEvent.KEYCODE_TAB
        "space" -> KeyEvent.KEYCODE_SPACE
        "app_switch", "recent" -> KeyEvent.KEYCODE_APP_SWITCH
        else -> null
    }

    private fun scale(src: Bitmap, maxShortSide: Int): Bitmap {
        val short = minOf(src.width, src.height)
        if (short <= maxShortSide) return src
        val ratio = maxShortSide.toFloat() / short
        val w = (src.width * ratio).toInt().coerceAtLeast(1)
        val h = (src.height * ratio).toInt().coerceAtLeast(1)
        return Bitmap.createScaledBitmap(src, w, h, true)
    }

    private fun sizeJson(w: Int, h: Int) = JSONObject().put("width", w).put("height", h)

    private fun stateReason(control: PhoneControlRuntime): String = when (val s = control.state.value) {
        is PhoneControlRuntime.State.Failed -> s.reason
        else -> "phone_not_ready"
    }

    private fun ok(data: JSONObject) = JSONObject().put("ok", true).put("data", data)

    private fun fail(code: String) = JSONObject().put("ok", false).put("error", code)
}
