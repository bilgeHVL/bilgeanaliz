package com.bilge.vision

import android.app.Activity
import android.content.Context
import android.graphics.Color
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CaptureRequest
import android.media.MediaMetadataRetriever
import android.os.Build
import android.util.Range
import android.view.Surface
import android.view.View
import androidx.camera.camera2.interop.Camera2Interop
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.CameraSelector
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.FallbackStrategy
import androidx.camera.video.FileOutputOptions
import androidx.camera.video.Quality
import androidx.camera.video.QualitySelector
import androidx.camera.video.Recorder
import androidx.camera.video.Recording
import androidx.camera.video.VideoCapture
import androidx.camera.video.VideoRecordEvent
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import io.flutter.plugin.common.StandardMessageCodec
import java.io.File

/**
 * CameraX ile kamera önizleme ve video kaydı.
 * Not: Normal oturumda kare hızı çoğu cihazda 60 fps ile sınırlıdır; gerçek değer
 * kayıttan sonra dosyadan ölçülür ve Dart tarafına bildirilir.
 */
class CameraRecorder {
    var activity: Activity? = null

    private var provider: ProcessCameraProvider? = null
    private var preview: Preview? = null
    private var previewView: PreviewView? = null
    private var videoCapture: VideoCapture<Recorder>? = null
    private var recording: Recording? = null
    private var stopResult: MethodChannel.Result? = null
    private var chosenFps = 30.0
    private var recordPath: String? = null

    // MARK: Kamera

    fun start(requestedFps: Int, result: MethodChannel.Result) {
        val act = activity
        val owner = act as? LifecycleOwner
        if (act == null || owner == null) {
            result.error("camera", "Etkinlik hazır değil", null)
            return
        }
        val future = ProcessCameraProvider.getInstance(act)
        future.addListener({
            try {
                val cp = future.get()
                provider = cp
                val range = chooseRange(act, requestedFps)
                val info = try {
                    bindUseCases(cp, owner, range)
                } catch (e: Throwable) {
                    // Cihaz seçilen kare hızı aralığını bu çözünürlükte desteklemiyorsa aralıksız dene.
                    if (range == null) throw e
                    bindUseCases(cp, owner, null)
                }
                result.success(info)
            } catch (e: Throwable) {
                result.error("camera", e.message ?: e.toString(), null)
            }
        }, ContextCompat.getMainExecutor(act))
    }

    @androidx.annotation.OptIn(ExperimentalCamera2Interop::class)
    private fun bindUseCases(cp: ProcessCameraProvider, owner: LifecycleOwner, range: Range<Int>?): Map<String, Any> {
        cp.unbindAll()
        chosenFps = (range?.upper ?: 30).toDouble()

        val previewBuilder = Preview.Builder()
        val recorder = Recorder.Builder()
            .setQualitySelector(
                QualitySelector.fromOrderedList(
                    listOf(Quality.FHD, Quality.HD, Quality.SD),
                    FallbackStrategy.lowerQualityOrHigherThan(Quality.SD),
                ),
            )
            .build()
        val vcBuilder = VideoCapture.Builder(recorder)
        if (range != null) {
            Camera2Interop.Extender(previewBuilder)
                .setCaptureRequestOption(CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE, range)
            Camera2Interop.Extender(vcBuilder)
                .setCaptureRequestOption(CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE, range)
        }
        val pv = previewBuilder.build()
        val vc = vcBuilder.build()
        previewView?.let { pv.setSurfaceProvider(it.surfaceProvider) }
        preview = pv
        videoCapture = vc

        cp.bindToLifecycle(owner, CameraSelector.DEFAULT_BACK_CAMERA, pv, vc)

        var w = 0
        var h = 0
        try {
            val res = pv.resolutionInfo?.resolution
            if (res != null) {
                w = res.width
                h = res.height
            }
        } catch (_: Throwable) {
        }
        val fov = activity?.let { longSideFov(it) } ?: 0.0
        return mapOf("fps" to chosenFps, "width" to w, "height" to h, "fov" to fov)
    }

    /** Arka kameranın sensör uzun kenarındaki görüş açısı (derece); okunamazsa 0. */
    private fun longSideFov(ctx: Context): Double {
        return try {
            val cm = ctx.getSystemService(Context.CAMERA_SERVICE) as CameraManager
            val id = cm.cameraIdList.firstOrNull {
                cm.getCameraCharacteristics(it).get(CameraCharacteristics.LENS_FACING) ==
                    CameraCharacteristics.LENS_FACING_BACK
            } ?: return 0.0
            val c = cm.getCameraCharacteristics(id)
            val size = c.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE) ?: return 0.0
            val focal = c.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)?.firstOrNull() ?: return 0.0
            val long = maxOf(size.width, size.height).toDouble()
            Math.toDegrees(2 * Math.atan(long / (2.0 * focal)))
        } catch (_: Throwable) {
            0.0
        }
    }

    /** Desteklenen en yüksek sabit aralığı seçer (en çok 60 fps). */
    private fun chooseRange(ctx: Context, requested: Int): Range<Int>? {
        return try {
            val cm = ctx.getSystemService(Context.CAMERA_SERVICE) as CameraManager
            val id = cm.cameraIdList.firstOrNull {
                cm.getCameraCharacteristics(it).get(CameraCharacteristics.LENS_FACING) ==
                    CameraCharacteristics.LENS_FACING_BACK
            } ?: return null
            val ranges = cm.getCameraCharacteristics(id)
                .get(CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES) ?: return null
            val cap = minOf(requested, 60)
            ranges.filter { it.upper <= cap }
                .sortedWith(compareBy({ it.upper }, { it.lower }))
                .lastOrNull()
        } catch (_: Throwable) {
            null
        }
    }

    fun attachPreview(view: PreviewView) {
        previewView = view
        preview?.setSurfaceProvider(view.surfaceProvider)
    }

    fun detachPreview(view: PreviewView) {
        if (previewView === view) previewView = null
    }

    fun stop() {
        try {
            recording?.stop()
        } catch (_: Throwable) {
        }
        recording = null
        try {
            provider?.unbindAll()
        } catch (_: Throwable) {
        }
        preview = null
        videoCapture = null
    }

    // MARK: Kayıt

    private fun displayRotation(act: Activity): Int {
        return if (Build.VERSION.SDK_INT >= 30) {
            act.display?.rotation ?: Surface.ROTATION_0
        } else {
            @Suppress("DEPRECATION")
            act.windowManager.defaultDisplay.rotation
        }
    }

    fun startRecording(result: MethodChannel.Result) {
        val act = activity
        val vc = videoCapture
        if (act == null || vc == null || recording != null) {
            result.error("state", "Kamera kayda hazır değil", null)
            return
        }
        try {
            // Arayüz yönüne göre dikey/yatay kayıt.
            val rot = displayRotation(act)
            vc.targetRotation = rot
            preview?.targetRotation = rot
            val file = File(act.cacheDir, "rec_${System.currentTimeMillis()}.mp4")
            recordPath = file.path
            val opts = FileOutputOptions.Builder(file).build()
            var pending: MethodChannel.Result? = result
            recording = vc.output
                .prepareRecording(act, opts)
                .start(ContextCompat.getMainExecutor(act)) { ev ->
                    // Kayıt gerçekten başlayınca dön: komut zamanlaması video ile uyumlu olsun.
                    if (ev is VideoRecordEvent.Start) {
                        pending?.success(file.path)
                        pending = null
                    }
                    if (ev is VideoRecordEvent.Finalize) {
                        pending?.error("record", "Kayıt başlamadı (kod ${ev.error})", null)
                        pending = null
                        onFinalized(ev, file)
                    }
                }
        } catch (e: Throwable) {
            recording = null
            result.error("record", e.message ?: e.toString(), null)
        }
    }

    fun stopRecording(result: MethodChannel.Result) {
        val r = recording
        if (r == null) {
            result.error("state", "Kayıt yok", null)
            return
        }
        stopResult = result
        r.stop()
    }

    private fun onFinalized(ev: VideoRecordEvent.Finalize, file: File) {
        recording = null
        val cb = stopResult
        stopResult = null
        if (ev.hasError() && (!file.exists() || file.length() == 0L)) {
            cb?.error("record", "Kayıt tamamlanamadı (kod ${ev.error})", null)
            return
        }
        var fps = chosenFps
        try {
            val r = MediaMetadataRetriever()
            r.setDataSource(file.path)
            val measured = VideoInfo.fps(r)
            r.release()
            if (measured > 1) fps = measured
        } catch (_: Throwable) {
        }
        cb?.success(mapOf("path" to file.path, "fps" to fps))
    }
}

object VideoInfo {
    /** Dosyadan ortalama kare hızı; bulunamazsa 30. */
    fun fps(r: MediaMetadataRetriever): Double {
        val durMs = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toDoubleOrNull()
        if (Build.VERSION.SDK_INT >= 28) {
            val frames = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT)?.toDoubleOrNull()
            if (frames != null && durMs != null && durMs > 0 && frames > 1) {
                return frames / (durMs / 1000.0)
            }
        }
        val cap = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_CAPTURE_FRAMERATE)?.toDoubleOrNull()
        if (cap != null && cap > 1) return cap
        return 30.0
    }
}

// MARK: Önizleme (PlatformView)

class PreviewPlatformView(context: Context, private val recorder: CameraRecorder) : PlatformView {
    private val view = PreviewView(context).apply {
        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        scaleType = PreviewView.ScaleType.FIT_CENTER
        setBackgroundColor(Color.BLACK)
    }

    init {
        recorder.attachPreview(view)
    }

    override fun getView(): View = view

    override fun dispose() {
        recorder.detachPreview(view)
    }
}

class PreviewFactory(private val recorder: CameraRecorder) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        return PreviewPlatformView(context, recorder)
    }
}
