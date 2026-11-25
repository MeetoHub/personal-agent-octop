package com.wangzan101.mika.cap.phone.a11y

import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.max
import kotlin.math.min

/**
 * 把无障碍树和本机 OCR 合并成一份紧凑的屏幕 JSON（Mika `ScreenMap` 的同类做法）。
 *
 * 树里的控件提供可点击性、类名、bounds；OCR 补上树里没有的文字（抖音封面、图片里的标题等）。
 * 每一行 OCR 只在确实落在某个可操作控件内部时才挂到那个控件上；重叠、归属不明时不硬挂。
 *
 * 坐标全部是屏幕像素，和 `screen.tap` / `screen.swipe` 一致。
 */
object ScreenMapBuilder {
    private const val MAX_ELEMENTS = 250
    private const val MAX_OCR = 150
    private const val MAX_TEXT = 300

    fun build(
        width: Int,
        height: Int,
        tree: JSONObject,
        ocr: List<OcrLine>,
    ): JSONObject {
        val nodes = tree.optJSONArray("nodes") ?: JSONArray()
        val elements = JSONArray()
        val controls = mutableListOf<Control>()
        val elementRef = HashMap<Int, String>()
        val parentOf = HashMap<Int, Int>()

        for (i in 0 until nodes.length()) {
            if (elements.length() >= MAX_ELEMENTS) break
            val node = nodes.optJSONObject(i) ?: continue
            val index = node.optInt("i", i)
            val parent = node.optInt("p", -1)
            if (parent >= 0) parentOf[index] = parent
            val text = firstText(node)
            val clickable = node.optBoolean("click")
            val editable = node.optBoolean("edit")
            val scrollable = node.optBoolean("scroll")
            val bounds = bounds(node)
            if (text.isBlank() && !clickable && !editable && !scrollable) continue
            if (bounds == null || area(bounds) <= 0) continue
            val ref = "e$index"
            elementRef[index] = ref
            val row = JSONObject()
                .put("ref", ref)
                .put("bounds", JSONArray(bounds))
                .put("source", "tree")
            if (text.isNotBlank()) row.put("text", text.take(MAX_TEXT))
            if (node.optString("cls").isNotBlank()) row.put("cls", node.optString("cls"))
            if (node.optString("id").isNotBlank()) row.put("id", node.optString("id"))
            if (clickable) row.put("click", true)
            if (editable) row.put("edit", true)
            if (scrollable) row.put("scroll", true)
            if (node.has("off")) row.put("off", true)
            elements.put(row)
            if (clickable || editable) {
                controls += Control(index, bounds, elementRef[index] ?: ref)
            }
        }

        val ocrRows = JSONArray()
        val ocrBounds = ArrayList<List<Int>>()
        val linked = LinkedHashMap<String, MutableList<String>>()
        for ((index, line) in ocr.take(MAX_OCR).withIndex()) {
            val ref = "o$index"
            val row = JSONObject()
                .put("ref", ref)
                .put("text", line.text.take(MAX_TEXT))
                .put("bounds", JSONArray(line.bounds))
                .put("source", "ocr")
            line.confidence?.let { row.put("confidence", (it * 100).toInt() / 100.0) }
            ocrRows.put(row)
            ocrBounds += line.bounds
            val owner = ownerOf(line.bounds, controls, parentOf) ?: continue
            linked.getOrPut(owner.ref) { mutableListOf() } += ref
        }

        val links = JSONArray()
        linked.forEach { (element, refs) ->
            links.put(
                JSONObject()
                    .put("element", element)
                    .put("ocr", JSONArray(refs)),
            )
        }

        return JSONObject()
            .put("screen", JSONObject().put("w", width).put("h", height))
            .put("elements", elements)
            .put("ocr", ocrRows)
            .put("ocrToControl", links)
    }

    private data class Control(val index: Int, val bounds: List<Int>, val ref: String)

    private fun firstText(node: JSONObject): String =
        node.optString("t").ifBlank { node.optString("desc") }.trim()

    private fun bounds(node: JSONObject): List<Int>? {
        val arr = node.optJSONArray("b") ?: return null
        if (arr.length() < 4) return null
        return listOf(arr.optInt(0), arr.optInt(1), arr.optInt(2), arr.optInt(3))
    }

    private fun ownerOf(line: List<Int>, controls: List<Control>, parentOf: Map<Int, Int>): Control? {
        val candidates = controls.filter { containsMost(it.bounds, line) }
        if (candidates.isEmpty()) return null
        val best = candidates.minByOrNull { area(it.bounds) } ?: return null
        // 两个控件大小相近、又没有父子关系时，不武断把文字挂到其中一个上。
        val ambiguous = candidates.any { other ->
            other !== best &&
                area(other.bounds) <= area(best.bounds) * 12 / 10 &&
                !isAncestor(other.index, best.index, parentOf) &&
                !isAncestor(best.index, other.index, parentOf)
        }
        return if (ambiguous) null else best
    }

    private fun containsMost(box: List<Int>, line: List<Int>): Boolean {
        if (area(box) <= 0 || area(line) <= 0) return false
        val width = (min(box[2], line[2]) - max(box[0], line[0])).coerceAtLeast(0)
        val height = (min(box[3], line[3]) - max(box[1], line[1])).coerceAtLeast(0)
        return width.toLong() * height * 10 >= area(line) * 9
    }

    private fun isAncestor(ancestor: Int, node: Int, parentOf: Map<Int, Int>): Boolean {
        var current = node
        var guard = 0
        while (guard++ < 64) {
            val parent = parentOf[current] ?: return false
            if (parent == ancestor) return true
            current = parent
        }
        return false
    }

    private fun area(bounds: List<Int>): Long {
        if (bounds.size < 4) return 0
        return (bounds[2] - bounds[0]).coerceAtLeast(0).toLong() *
            (bounds[3] - bounds[1]).coerceAtLeast(0).toLong()
    }
}
