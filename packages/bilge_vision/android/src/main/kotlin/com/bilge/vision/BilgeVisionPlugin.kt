package com.bilge.vision

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.util.concurrent.Executors

class BilgeVisionPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {

    private lateinit var channel: MethodChannel
    private val recorder = CameraRecorder()
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private var activity: Activity? = null
    private var binding: ActivityPluginBinding? = null
    private var pendingPermission: ((Boolean) -> Unit)? = null

    override fun onAttachedToEngine(b: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(b.binaryMessenger, "bilge_vision")
        channel.setMethodCallHandler(this)
        b.platformViewRegistry.registerViewFactory("bilge_vision/preview", PreviewFactory(recorder))
    }

    override fun onDetachedFromEngine(b: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        recorder.stop()
    }

    override fun onAttachedToActivity(b: ActivityPluginBinding) {
        activity = b.activity
        binding = b
        recorder.activity = b.activity
        b.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onReattachedToActivityForConfigChanges(b: ActivityPluginBinding) = onAttachedToActivity(b)

    override fun onDetachedFromActivity() {
        binding?.removeRequestPermissionsResultListener(this)
        binding = null
        activity = null
        recorder.activity = null
    }

    override fun onRequestPermissionsResult(code: Int, perms: Array<out String>, results: IntArray): Boolean {
        if (code != PERMISSION_CODE) return false
        val ok = results.isNotEmpty() && results[0] == PackageManager.PERMISSION_GRANTED
        val cb = pendingPermission
        pendingPermission = null
        cb?.invoke(ok)
        return true
    }

    private fun ensureCamera(cb: (Boolean) -> Unit) {
        val act = activity
        if (act == null) {
            cb(false)
            return
        }
        if (ContextCompat.checkSelfPermission(act, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            cb(true)
            return
        }
        // Yanıtlanmamış önceki istek varsa kapat; Dart tarafı asılı kalmasın.
        pendingPermission?.invoke(false)
        pendingPermission = cb
        ActivityCompat.requestPermissions(act, arrayOf(Manifest.permission.CAMERA), PERMISSION_CODE)
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        worker.execute {
            try {
                val v = work()
                main.post { result.success(v) }
            } catch (_: AnalysisCancelled) {
                main.post { result.error("cancelled", null, null) }
            } catch (e: Throwable) {
                val msg = e.message ?: e.toString()
                main.post { result.error("vision", msg, null) }
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startCamera" -> {
                val fps = call.argument<Int>("fps") ?: 60
                ensureCamera { ok ->
                    if (!ok) result.error("permission", "Kamera izni verilmedi", null)
                    else recorder.start(fps, result)
                }
            }
            "stopCamera" -> {
                recorder.stop()
                result.success(null)
            }
            "startRecording" -> recorder.startRecording(result)
            "stopRecording" -> recorder.stopRecording(result)
            "keepAwake" -> {
                val flag = android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                if (call.argument<Boolean>("on") == true) activity?.window?.addFlags(flag)
                else activity?.window?.clearFlags(flag)
                result.success(null)
            }
            "progress" -> result.success(PoseAnalyzer.progress)
            "cancel" -> {
                PoseAnalyzer.cancelled = true
                result.success(null)
            }
            "analyzeImage" -> {
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("args", "path gerekli", null)
                    return
                }
                background(result) { PoseAnalyzer.analyzeImage(path) }
            }
            "analyzeVideo" -> {
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("args", "path gerekli", null)
                    return
                }
                val stride = call.argument<Int>("stride") ?: 0
                background(result) { PoseAnalyzer.analyzeVideo(path, stride) }
            }
            "frameAt" -> {
                val path = call.argument<String>("path")
                val t = call.argument<Double>("t")
                if (path == null || t == null) {
                    result.error("args", "path ve t gerekli", null)
                    return
                }
                val maxSize = call.argument<Int>("maxSize") ?: 1080
                background(result) { PoseAnalyzer.frameAt(path, t, maxSize) }
            }
            else -> result.notImplemented()
        }
    }

    companion object {
        private const val PERMISSION_CODE = 7311
    }
}
