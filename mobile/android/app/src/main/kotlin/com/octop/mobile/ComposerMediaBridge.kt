package com.octop.mobile

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.provider.MediaStore
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * 对话输入条的原生能力：最近相册、拍照、录音、相册权限。
 * 单独一条 channel（octop/media），和系统能力通道分开，避免互相牵连。
 */
object ComposerMediaBridge {
    private const val NAME = "octop/media"
    private const val REQ_CAMERA = 3101
    private const val REQ_MEDIA_PERM = 3102
    private const val REQ_RECORD_PERM = 3103
    private const val REQ_CAMERA_PERM = 3104

    private var activity: Activity? = null
    private var pendingCamera: MethodChannel.Result? = null
    private var pendingMediaPerm: MethodChannel.Result? = null
    private var pendingRecordPerm: MethodChannel.Result? = null
    private var pendingCapture: MethodChannel.Result? = null
    private var cameraFile: File? = null
    private var recorder: MediaRecorder? = null
    private var recordFile: File? = null
    private var recordStartedAt = 0L

    fun register(activity: Activity, engine: io.flutter.embedding.engine.FlutterEngine) {
        this.activity = activity
        MethodChannel(engine.dartExecutor.binaryMessenger, NAME)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "media.permission" -> result.success(hasMediaPermission(activity))
                    "media.requestPermission" -> requestMediaPermission(result)
                    "media.recent" -> {
                        val limit = call.argument<Int>("limit") ?: 60
                        val offset = call.argument<Int>("offset") ?: 0
                        val bucketId = call.argument<Number>("bucketId")?.toLong()
                        recentImages(activity, limit, offset, bucketId, result)
                    }
                    "media.buckets" -> buckets(activity, result)
                    "media.bytes" -> {
                        val id = call.argument<Number>("id")?.toLong() ?: -1L
                        imageBytes(activity, id, result)
                    }
                    "camera.capture" -> capture(activity, result)
                    "voice.permission" -> result.success(hasRecordPermission(activity))
                    "voice.requestPermission" -> requestRecordPermission(result)
                    "voice.start" -> startRecording(activity, result)
                    "voice.stop" -> stopRecording(result)
                    "voice.cancel" -> cancelRecording(result)
                    else -> result.notImplemented()
                }
            }
    }

    fun onPermissionResult(requestCode: Int, grantResults: IntArray) {
        val granted = grantResults.isNotEmpty() &&
            grantResults.all { it == PackageManager.PERMISSION_GRANTED }
        when (requestCode) {
            REQ_MEDIA_PERM -> {
                pendingMediaPerm?.success(granted)
                pendingMediaPerm = null
            }
            REQ_RECORD_PERM -> {
                pendingRecordPerm?.success(granted)
                pendingRecordPerm = null
            }
            REQ_CAMERA_PERM -> {
                val pending = pendingCapture
                pendingCapture = null
                if (pending != null) {
                    if (granted) {
                        val act = activity
                        if (act != null) capture(act, pending) else pending.success(null)
                    } else {
                        pending.error("permission", "camera permission missing", null)
                    }
                }
            }
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQ_CAMERA) return
        val result = pendingCamera ?: return
        pendingCamera = null
        val file = cameraFile
        cameraFile = null
        if (resultCode != Activity.RESULT_OK || file == null || !file.exists()) {
            result.success(null)
            return
        }
        CoroutineScope(Dispatchers.IO).launch {
            val bytes = runCatching { file.readBytes() }.getOrNull()
            val name = file.name
            withContext(Dispatchers.Main) {
                result.success(
                    mapOf(
                        "name" to name,
                        "path" to file.absolutePath,
                        "bytes" to bytes
                    )
                )
            }
        }
    }

    private fun hasMediaPermission(activity: Activity): Boolean {
        if (Build.VERSION.SDK_INT >= 33) {
            if (ContextCompat.checkSelfPermission(
                    activity,
                    android.Manifest.permission.READ_MEDIA_IMAGES
                ) == PackageManager.PERMISSION_GRANTED
            ) {
                return true
            }
            // Android 14+ 允许「仅选择部分照片」，此时只拿到 VISUAL_USER_SELECTED
            if (Build.VERSION.SDK_INT >= 34 &&
                ContextCompat.checkSelfPermission(
                    activity,
                    "android.permission.READ_MEDIA_VISUAL_USER_SELECTED"
                ) == PackageManager.PERMISSION_GRANTED
            ) {
                return true
            }
            return false
        }
        return ContextCompat.checkSelfPermission(
            activity,
            android.Manifest.permission.READ_EXTERNAL_STORAGE
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestMediaPermission(result: MethodChannel.Result) {
        val activity = activity ?: run {
            result.success(false)
            return
        }
        if (hasMediaPermission(activity)) {
            result.success(true)
            return
        }
        pendingMediaPerm = result
        val perms = when {
            Build.VERSION.SDK_INT >= 34 -> arrayOf(
                android.Manifest.permission.READ_MEDIA_IMAGES,
                "android.permission.READ_MEDIA_VISUAL_USER_SELECTED"
            )
            Build.VERSION.SDK_INT >= 33 -> arrayOf(
                android.Manifest.permission.READ_MEDIA_IMAGES
            )
            else -> arrayOf(android.Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        androidx.core.app.ActivityCompat.requestPermissions(
            activity,
            perms,
            REQ_MEDIA_PERM
        )
    }

    private fun hasRecordPermission(activity: Activity): Boolean =
        ContextCompat.checkSelfPermission(
            activity,
            android.Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED

    private fun requestRecordPermission(result: MethodChannel.Result) {
        val activity = activity ?: run {
            result.success(false)
            return
        }
        if (hasRecordPermission(activity)) {
            result.success(true)
            return
        }
        pendingRecordPerm = result
        androidx.core.app.ActivityCompat.requestPermissions(
            activity,
            arrayOf(android.Manifest.permission.RECORD_AUDIO),
            REQ_RECORD_PERM
        )
    }

    private fun recentImages(
        activity: Activity,
        limit: Int,
        offset: Int,
        bucketId: Long?,
        result: MethodChannel.Result,
    ) {
        if (!hasMediaPermission(activity)) {
            result.success(null)
            return
        }
        CoroutineScope(Dispatchers.IO).launch {
            val out = ArrayList<Map<String, Any?>>()
            // WIDTH/HEIGHT 是 API 29 才有的列，28 上不查，避免整页空白
            val projection = if (Build.VERSION.SDK_INT >= 29) {
                arrayOf(
                    MediaStore.Images.Media._ID,
                    MediaStore.Images.Media.DISPLAY_NAME,
                    MediaStore.Images.Media.MIME_TYPE,
                    MediaStore.Images.Media.DATE_ADDED,
                    MediaStore.Images.Media.WIDTH,
                    MediaStore.Images.Media.HEIGHT
                )
            } else {
                arrayOf(
                    MediaStore.Images.Media._ID,
                    MediaStore.Images.Media.DISPLAY_NAME,
                    MediaStore.Images.Media.MIME_TYPE,
                    MediaStore.Images.Media.DATE_ADDED
                )
            }
            runCatching {
                val selection = if (bucketId != null && bucketId > 0) {
                    "${MediaStore.Images.Media.BUCKET_ID}=?"
                } else {
                    null
                }
                val selectionArgs = if (selection != null) {
                    arrayOf(bucketId.toString())
                } else {
                    null
                }
                activity.contentResolver.query(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    projection,
                    selection,
                    selectionArgs,
                    "${MediaStore.Images.Media.DATE_ADDED} DESC"
                )?.use { cursor ->
                    val idCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
                    val nameCol =
                        cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DISPLAY_NAME)
                    val mimeCol =
                        cursor.getColumnIndexOrThrow(MediaStore.Images.Media.MIME_TYPE)
                    val dateCol =
                        cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_ADDED)
                    val wCol = if (Build.VERSION.SDK_INT >= 29) {
                        cursor.getColumnIndex(MediaStore.Images.Media.WIDTH)
                    } else {
                        -1
                    }
                    val hCol = if (Build.VERSION.SDK_INT >= 29) {
                        cursor.getColumnIndex(MediaStore.Images.Media.HEIGHT)
                    } else {
                        -1
                    }
                    if (offset > 0 && !cursor.moveToPosition(offset - 1)) {
                        // 越界就是没有更多了
                    }
                    while (cursor.moveToNext() && out.size < limit) {
                        val id = cursor.getLong(idCol)
                        val uri = Uri.withAppendedPath(
                            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                            id.toString()
                        )
                        val thumb = runCatching { thumbnail(activity, id, uri) }.getOrNull()
                        out.add(
                            mapOf(
                                "id" to id,
                                "name" to (cursor.getString(nameCol) ?: ""),
                                "mime" to (cursor.getString(mimeCol) ?: "image/jpeg"),
                                "date" to cursor.getLong(dateCol),
                                "width" to if (wCol >= 0) cursor.getInt(wCol) else 0,
                                "height" to if (hCol >= 0) cursor.getInt(hCol) else 0,
                                "thumb" to thumb
                            )
                        )
                    }
                }
            }
            withContext(Dispatchers.Main) { result.success(out) }
        }
    }

    @Suppress("DEPRECATION")
    private fun thumbnail(activity: Activity, id: Long, uri: Uri): ByteArray? {
        val bitmap: Bitmap? = if (Build.VERSION.SDK_INT >= 29) {
            runCatching {
                activity.contentResolver.loadThumbnail(uri, android.util.Size(240, 240), null)
            }.getOrNull()
        } else {
            MediaStore.Images.Thumbnails.getThumbnail(
                activity.contentResolver,
                id,
                MediaStore.Images.Thumbnails.MINI_KIND,
                null
            )
        }
        if (bitmap == null) {
            // 部分 ROM 的 loadThumbnail 会失败，直接降采样解码原图兜底
            return runCatching {
                val options = android.graphics.BitmapFactory.Options().apply {
                    inSampleSize = 8
                }
                val decoded = activity.contentResolver.openInputStream(uri)?.use {
                    android.graphics.BitmapFactory.decodeStream(it, null, options)
                } ?: return null
                ByteArrayOutputStream().use { stream ->
                    decoded.compress(Bitmap.CompressFormat.JPEG, 75, stream)
                    decoded.recycle()
                    stream.toByteArray()
                }
            }.getOrNull()
        }
        return runCatching {
            ByteArrayOutputStream().use { stream ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, 78, stream)
                bitmap.recycle()
                stream.toByteArray()
            }
        }.getOrNull()
    }

    private fun buckets(activity: Activity, result: MethodChannel.Result) {
        if (!hasMediaPermission(activity)) {
            result.success(null)
            return
        }
        CoroutineScope(Dispatchers.IO).launch {
            val out = ArrayList<Map<String, Any?>>()
            val projection = arrayOf(
                MediaStore.Images.Media.BUCKET_ID,
                MediaStore.Images.Media.BUCKET_DISPLAY_NAME,
                MediaStore.Images.Media._ID,
                MediaStore.Images.Media.DATE_ADDED
            )
            runCatching {
                activity.contentResolver.query(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    projection,
                    null,
                    null,
                    "${MediaStore.Images.Media.DATE_ADDED} DESC"
                )?.use { cursor ->
                    val idCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.BUCKET_ID)
                    val nameCol =
                        cursor.getColumnIndexOrThrow(MediaStore.Images.Media.BUCKET_DISPLAY_NAME)
                    val imageCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
                    val grouped = LinkedHashMap<Long, MutableMap<String, Any?>>()
                    while (cursor.moveToNext()) {
                        val bucketId = cursor.getLong(idCol)
                        val name = cursor.getString(nameCol) ?: "未命名相册"
                        val imageId = cursor.getLong(imageCol)
                        val entry = grouped.getOrPut(bucketId) {
                            mutableMapOf(
                                "id" to bucketId,
                                "name" to name,
                                "count" to 0,
                                "coverId" to imageId
                            )
                        }
                        entry["count"] = (entry["count"] as Int) + 1
                    }
                    grouped.values.forEach { entry ->
                        val coverId = entry["coverId"] as Long
                        val uri = Uri.withAppendedPath(
                            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                            coverId.toString()
                        )
                        entry["thumb"] = runCatching {
                            thumbnail(activity, coverId, uri)
                        }.getOrNull()
                        out.add(entry)
                    }
                }
            }
            // 最近照片最多的相册排前面
            out.sortByDescending { (it["count"] as? Int) ?: 0 }
            withContext(Dispatchers.Main) { result.success(out) }
        }
    }

    private fun imageBytes(activity: Activity, id: Long, result: MethodChannel.Result) {
        if (id <= 0) {
            result.success(null)
            return
        }
        CoroutineScope(Dispatchers.IO).launch {
            val uri = Uri.withAppendedPath(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                id.toString()
            )
            val bytes = runCatching {
                activity.contentResolver.openInputStream(uri)?.use { it.readBytes() }
            }.getOrNull()
            withContext(Dispatchers.Main) { result.success(bytes) }
        }
    }

    private fun capture(activity: Activity, result: MethodChannel.Result) {
        if (pendingCamera != null) {
            result.error("busy", "camera already open", null)
            return
        }
        if (ContextCompat.checkSelfPermission(
                activity,
                android.Manifest.permission.CAMERA
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            pendingCapture = result
            androidx.core.app.ActivityCompat.requestPermissions(
                activity,
                arrayOf(android.Manifest.permission.CAMERA),
                REQ_CAMERA_PERM
            )
            return
        }
        val dir = File(activity.cacheDir, "media").apply { mkdirs() }
        val stamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
        val file = File(dir, "IMG_$stamp.jpg")
        val uri = FileProvider.getUriForFile(
            activity,
            "${activity.packageName}.fileprovider",
            file
        )
        val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
            putExtra(MediaStore.EXTRA_OUTPUT, uri)
            addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        }
        pendingCamera = result
        cameraFile = file
        runCatching { activity.startActivityForResult(intent, REQ_CAMERA) }
            .onFailure {
                pendingCamera = null
                cameraFile = null
                result.error("camera", it.message, null)
            }
    }

    @Suppress("DEPRECATION")
    private fun startRecording(activity: Activity, result: MethodChannel.Result) {
        if (recorder != null) {
            result.error("busy", "already recording", null)
            return
        }
        if (!hasRecordPermission(activity)) {
            result.error("permission", "record audio permission missing", null)
            return
        }
        val dir = File(activity.cacheDir, "voice").apply { mkdirs() }
        val stamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
        val file = File(dir, "VOICE_$stamp.m4a")
        val rec = if (Build.VERSION.SDK_INT >= 31) {
            MediaRecorder(activity)
        } else {
            MediaRecorder()
        }
        runCatching {
            rec.setAudioSource(MediaRecorder.AudioSource.MIC)
            rec.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            rec.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            rec.setAudioEncodingBitRate(64_000)
            rec.setAudioSamplingRate(44_100)
            rec.setOutputFile(file.absolutePath)
            rec.prepare()
            rec.start()
        }.onFailure {
            runCatching { rec.release() }
            result.error("record", it.message, null)
            return
        }
        recorder = rec
        recordFile = file
        recordStartedAt = SystemClock.elapsedRealtime()
        result.success(true)
    }

    private fun stopRecording(result: MethodChannel.Result) {
        val rec = recorder
        val file = recordFile
        if (rec == null || file == null) {
            result.success(null)
            return
        }
        recorder = null
        recordFile = null
        val duration = SystemClock.elapsedRealtime() - recordStartedAt
        val ok = runCatching {
            rec.stop()
            true
        }.getOrDefault(false)
        runCatching { rec.release() }
        if (!ok || !file.exists() || file.length() <= 0L) {
            runCatching { file.delete() }
            result.success(null)
            return
        }
        result.success(
            mapOf(
                "path" to file.absolutePath,
                "name" to file.name,
                "durationMs" to duration,
                "mime" to "audio/mp4"
            )
        )
    }

    private fun cancelRecording(result: MethodChannel.Result) {
        val rec = recorder
        val file = recordFile
        recorder = null
        recordFile = null
        if (rec != null) {
            runCatching { rec.stop() }
            runCatching { rec.release() }
        }
        if (file != null) runCatching { file.delete() }
        result.success(null)
    }
}
