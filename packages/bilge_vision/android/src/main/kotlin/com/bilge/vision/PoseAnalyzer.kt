package com.bilge.vision

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.MediaMetadataRetriever
import android.os.Build
import androidx.exifinterface.media.ExifInterface
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.pose.Pose
import com.google.mlkit.vision.pose.PoseDetection
import com.google.mlkit.vision.pose.PoseDetector
import com.google.mlkit.vision.pose.PoseLandmark
import com.google.mlkit.vision.pose.defaults.PoseDetectorOptions
import java.io.ByteArrayOutputStream

/** Kullanıcı analizi iptal etti. */
class AnalysisCancelled : Exception()

/** ML Kit Pose Detection ile eklem çıkarımı; çıktı biçimi iOS eklentisiyle aynıdır. */
object PoseAnalyzer {
    @Volatile var progress: Double = 0.0
    @Volatile var cancelled: Boolean = false

    private val names = listOf(
        PoseLandmark.NOSE to "nose",
        PoseLandmark.LEFT_EAR to "lEar", PoseLandmark.RIGHT_EAR to "rEar",
        PoseLandmark.LEFT_SHOULDER to "lShoulder", PoseLandmark.RIGHT_SHOULDER to "rShoulder",
        PoseLandmark.LEFT_ELBOW to "lElbow", PoseLandmark.RIGHT_ELBOW to "rElbow",
        PoseLandmark.LEFT_WRIST to "lWrist", PoseLandmark.RIGHT_WRIST to "rWrist",
        PoseLandmark.LEFT_HIP to "lHip", PoseLandmark.RIGHT_HIP to "rHip",
        PoseLandmark.LEFT_KNEE to "lKnee", PoseLandmark.RIGHT_KNEE to "rKnee",
        PoseLandmark.LEFT_ANKLE to "lAnkle", PoseLandmark.RIGHT_ANKLE to "rAnkle",
    )

    private fun extract(pose: Pose, w: Int, h: Int): Map<String, List<Double>> {
        val out = HashMap<String, List<Double>>()
        for ((type, key) in names) {
            val lm = pose.getPoseLandmark(type) ?: continue
            if (lm.inFrameLikelihood <= 0.1f) continue
            out[key] = listOf(
                (lm.position.x / w).toDouble(),
                (lm.position.y / h).toDouble(),
                lm.inFrameLikelihood.toDouble(),
            )
        }
        return out
    }

    private fun detector(stream: Boolean): PoseDetector {
        val mode = if (stream) PoseDetectorOptions.STREAM_MODE else PoseDetectorOptions.SINGLE_IMAGE_MODE
        return PoseDetection.getClient(PoseDetectorOptions.Builder().setDetectorMode(mode).build())
    }

    // MARK: Fotoğraf

    fun analyzeImage(path: String): Map<String, Any> {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 1600) sample *= 2
        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        val raw = BitmapFactory.decodeFile(path, opts) ?: throw IllegalStateException("Görüntü okunamadı")
        val bmp = applyExif(raw, path)
        val det = detector(false)
        try {
            val pose = Tasks.await(det.process(InputImage.fromBitmap(bmp, 0)))
            if (pose.allPoseLandmarks.isEmpty()) throw IllegalStateException("Görüntüde kişi bulunamadı")
            return mapOf("width" to bmp.width, "height" to bmp.height, "joints" to extract(pose, bmp.width, bmp.height))
        } finally {
            det.close()
        }
    }

    private fun applyExif(src: Bitmap, path: String): Bitmap {
        val orientation = try {
            ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        } catch (_: Throwable) {
            ExifInterface.ORIENTATION_NORMAL
        }
        val m = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> m.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> m.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> m.postRotate(270f)
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> m.postScale(-1f, 1f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> m.postScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> { m.postRotate(90f); m.postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_TRANSVERSE -> { m.postRotate(270f); m.postScale(-1f, 1f) }
            else -> return src
        }
        return Bitmap.createBitmap(src, 0, 0, src.width, src.height, m, true)
    }

    // MARK: Video

    private fun scaledFrame(r: MediaMetadataRetriever, tUs: Long, dw: Int, dh: Int): Bitmap? {
        return if (Build.VERSION.SDK_INT >= 27 && dw > 0 && dh > 0) {
            r.getScaledFrameAtTime(tUs, MediaMetadataRetriever.OPTION_CLOSEST, dw, dh)
        } else {
            val b = r.getFrameAtTime(tUs, MediaMetadataRetriever.OPTION_CLOSEST) ?: return null
            val side = maxOf(b.width, b.height)
            if (side <= 720) b else {
                val k = 720.0 / side
                Bitmap.createScaledBitmap(b, (b.width * k).toInt(), (b.height * k).toInt(), true)
            }
        }
    }

    fun analyzeVideo(path: String, stride: Int): Map<String, Any> {
        cancelled = false
        progress = 0.0
        val r = MediaMetadataRetriever()
        val det = detector(true)
        try {
            r.setDataSource(path)
            val durMs = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toDoubleOrNull()
                ?: throw IllegalStateException("Video okunamadı")
            val duration = durMs / 1000.0
            val fps = VideoInfo.fps(r)
            val step = if (stride > 0) stride else if (fps >= 100) 2 else 1

            // Hedef boyut: en uzun kenar 720; döndürme meta verisi dikkate alınır.
            val rot = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
            var vw = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 0
            var vh = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
            if (rot == 90 || rot == 270) { val tmp = vw; vw = vh; vh = tmp }
            var dw = 0
            var dh = 0
            if (vw > 0 && vh > 0) {
                val k = minOf(1.0, 720.0 / maxOf(vw, vh))
                dw = maxOf(1, (vw * k).toInt())
                dh = maxOf(1, (vh * k).toInt())
            }

            val total = maxOf(1, (duration * fps).toInt())
            val frames = ArrayList<Map<String, Any>>()
            var outW = 0
            var outH = 0
            var i = 0
            while (i < total) {
                if (cancelled) break
                val t = i / fps
                val bmp = scaledFrame(r, (t * 1_000_000).toLong(), dw, dh)
                if (bmp != null) {
                    if (outW == 0) { outW = bmp.width; outH = bmp.height }
                    val joints: Map<String, List<Double>> = try {
                        val pose = Tasks.await(det.process(InputImage.fromBitmap(bmp, 0)))
                        extract(pose, bmp.width, bmp.height)
                    } catch (_: Throwable) {
                        emptyMap()
                    }
                    frames.add(mapOf("t" to t, "j" to joints))
                }
                progress = minOf(1.0, i.toDouble() / total)
                i += step
            }
            if (cancelled) throw AnalysisCancelled()
            progress = 1.0
            return mapOf(
                "fps" to fps,
                "width" to outW,
                "height" to outH,
                "duration" to duration,
                "frames" to frames,
            )
        } finally {
            det.close()
            try { r.release() } catch (_: Throwable) {}
        }
    }

    // MARK: Tek kare

    fun frameAt(path: String, t: Double, maxSize: Int): ByteArray {
        val r = MediaMetadataRetriever()
        try {
            r.setDataSource(path)
            val src = r.getFrameAtTime((t * 1_000_000).toLong(), MediaMetadataRetriever.OPTION_CLOSEST)
                ?: throw IllegalStateException("Kare okunamadı")
            val side = maxOf(src.width, src.height)
            val bmp = if (side <= maxSize) src else {
                val k = maxSize.toDouble() / side
                Bitmap.createScaledBitmap(src, (src.width * k).toInt(), (src.height * k).toInt(), true)
            }
            val out = ByteArrayOutputStream()
            bmp.compress(Bitmap.CompressFormat.JPEG, 85, out)
            return out.toByteArray()
        } finally {
            try { r.release() } catch (_: Throwable) {}
        }
    }
}
