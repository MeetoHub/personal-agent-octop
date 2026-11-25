package com.octop.mobile

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Paint
import android.graphics.Rect
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.view.TextureRegistry
import com.wangzan101.mika.cap.phone.PhoneServices
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/**
 * 把虚拟屏 Bitmap 帧画到 Flutter 纹理上，Flutter 侧用 Texture 直接显示。
 * 不走 MethodChannel 传图，避免 10fps 全尺寸帧被序列化复制。
 */
class PipTextureBridge(
    private val activity: Activity,
    engine: FlutterEngine
) {
    private val producer: TextureRegistry.SurfaceProducer =
        engine.renderer.createSurfaceProducer()
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    private var job: Job? = null

    fun textureId(): Long = producer.id()

    fun start() {
        if (job != null) return
        val services = runCatching {
            PhoneServices.of(activity.applicationContext)
        }.getOrNull() ?: return
        job = CoroutineScope(Dispatchers.Main).launch {
            services.control.frames.collect { bitmap -> draw(bitmap) }
        }
    }

    private fun draw(bitmap: Bitmap?) {
        if (bitmap == null || bitmap.isRecycled) return
        runCatching {
            val width = bitmap.width
            val height = bitmap.height
            if (width <= 0 || height <= 0) return
            if (producer.width != width || producer.height != height) {
                producer.setSize(width, height)
            }
            val surface = producer.surface ?: return
            val canvas = surface.lockCanvas(null) ?: return
            try {
                canvas.drawColor(android.graphics.Color.BLACK)
                canvas.drawBitmap(
                    bitmap,
                    null,
                    Rect(0, 0, producer.width, producer.height),
                    paint
                )
            } finally {
                surface.unlockCanvasAndPost(canvas)
            }
        }
    }

    fun release() {
        job?.cancel()
        job = null
        runCatching { producer.release() }
    }
}
