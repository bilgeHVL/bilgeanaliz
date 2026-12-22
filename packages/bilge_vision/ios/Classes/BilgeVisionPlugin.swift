import Flutter
import UIKit

struct VisionError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct VisionCancelled: Error {}

public class BilgeVisionPlugin: NSObject, FlutterPlugin {
    static let recorder = CameraRecorder()

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "bilge_vision", binaryMessenger: registrar.messenger())
        let instance = BilgeVisionPlugin()
        registrar.addMethodCallDelegate(instance, channel: channel)
        registrar.register(CameraPreviewFactory(recorder: recorder), withId: "bilge_vision/preview")
    }

    private func background(_ result: @escaping FlutterResult, _ work: @escaping () throws -> Any?) {
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let value = try work()
                DispatchQueue.main.async { result(value) }
            } catch is VisionCancelled {
                DispatchQueue.main.async { result(FlutterError(code: "cancelled", message: nil, details: nil)) }
            } catch {
                let msg = error.localizedDescription
                DispatchQueue.main.async { result(FlutterError(code: "vision", message: msg, details: nil)) }
            }
        }
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any] ?? [:]
        switch call.method {
        case "startCamera":
            let fps = (args["fps"] as? Int) ?? 240
            BilgeVisionPlugin.recorder.start(fps: fps, result: result)
        case "stopCamera":
            BilgeVisionPlugin.recorder.stop()
            result(nil)
        case "startRecording":
            BilgeVisionPlugin.recorder.startRecording(result: result)
        case "stopRecording":
            BilgeVisionPlugin.recorder.stopRecording(result: result)
        case "keepAwake":
            UIApplication.shared.isIdleTimerDisabled = (args["on"] as? Bool) ?? false
            result(nil)
        case "progress":
            result(PoseAnalyzer.progress)
        case "cancel":
            PoseAnalyzer.cancelled = true
            result(nil)
        case "analyzeImage":
            guard let path = args["path"] as? String else {
                result(FlutterError(code: "args", message: "path gerekli", details: nil)); return
            }
            background(result) { try PoseAnalyzer.analyzeImage(path: path) }
        case "analyzeVideo":
            guard let path = args["path"] as? String else {
                result(FlutterError(code: "args", message: "path gerekli", details: nil)); return
            }
            let stride = (args["stride"] as? Int) ?? 0
            background(result) { try PoseAnalyzer.analyzeVideo(path: path, stride: stride) }
        case "frameAt":
            guard let path = args["path"] as? String, let t = args["t"] as? Double else {
                result(FlutterError(code: "args", message: "path ve t gerekli", details: nil)); return
            }
            let maxSize = (args["maxSize"] as? Int) ?? 1080
            background(result) {
                let data = try PoseAnalyzer.frameAt(path: path, t: t, maxSize: maxSize)
                return FlutterStandardTypedData(bytes: data)
            }
        default:
            result(FlutterMethodNotImplemented)
        }
    }
}
