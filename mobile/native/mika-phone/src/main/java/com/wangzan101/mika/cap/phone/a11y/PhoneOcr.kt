package com.wangzan101.mika.cap.phone.a11y

import android.graphics.Bitmap
import android.util.Log
import com.google.android.gms.tasks.Task
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.Text
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.TextRecognizer
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import kotlinx.coroutines.suspendCancellableCoroutine
import java.util.Collections
import java.util.concurrent.atomic.AtomicInteger
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/** OCR 读到的一行文字；bounds 是图片像素坐标（左、上、右、下）。 */
data class OcrLine(
    val text: String,
    val bounds: List<Int>,
    val confidence: Float? = null,
)

/**
 * 本机文字识别（Mika 同款）：中文、拉丁两套 ML Kit 模型都在手机上离线运行。
 * 同一帧并行识别，两套都完成才回收 bitmap；两套都失败时抛异常，不能当成「屏上没字」。
 *
 * 调用方传进来的 bitmap 由这里负责 recycle。
 */
object PhoneOcr {
    private const val TAG = "OctopPhoneOcr"

    private val chinese: TextRecognizer by lazy {
        TextRecognition.getClient(ChineseTextRecognizerOptions.Builder().build())
    }
    private val latin: TextRecognizer by lazy {
        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
    }

    suspend fun read(bitmap: Bitmap): List<OcrLine> {
        val recognizers = try {
            listOf(chinese, latin)
        } catch (e: Exception) {
            bitmap.recycle()
            throw e
        }
        val image = try {
            InputImage.fromBitmap(bitmap, 0)
        } catch (e: Exception) {
            bitmap.recycle()
            throw e
        }
        return suspendCancellableCoroutine { continuation ->
            val remaining = AtomicInteger(recognizers.size)
            val succeeded = AtomicInteger(0)
            val lines = Collections.synchronizedList(mutableListOf<OcrLine>())

            fun finish(result: Text?) {
                if (result != null) succeeded.incrementAndGet()
                result?.textBlocks?.forEach { block ->
                    block.lines.forEach { line ->
                        val box = line.boundingBox ?: return@forEach
                        val value = line.text.trim()
                        if (value.isNotEmpty()) {
                            lines += OcrLine(
                                text = value,
                                bounds = listOf(box.left, box.top, box.right, box.bottom),
                                confidence = line.confidence.takeIf { it > 0f },
                            )
                        }
                    }
                }
                if (remaining.decrementAndGet() == 0) {
                    val complete = lines.toList()
                    bitmap.recycle()
                    if (continuation.isActive) {
                        if (succeeded.get() == 0) {
                            continuation.resumeWithException(IllegalStateException("text recognition failed"))
                        } else {
                            continuation.resume(complete)
                        }
                    }
                }
            }

            for (recognizer in recognizers) {
                try {
                    val task: Task<Text> = recognizer.process(image)
                    task.addOnCompleteListener { done ->
                        if (!done.isSuccessful) Log.w(TAG, "recognizer failed", done.exception)
                        finish(if (done.isSuccessful) done.result else null)
                    }
                } catch (e: Exception) {
                    Log.w(TAG, "recognizer failed", e)
                    finish(null)
                }
            }
        }
    }
}
