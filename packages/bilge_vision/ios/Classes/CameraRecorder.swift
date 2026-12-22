import AVFoundation
import Flutter
import UIKit

/// Arayüzün o anki yönüne göre video yönü (dikey/yatay). Flutter tarafı yönü
/// SystemChrome ile ayarlar; kayıt ve önizleme bu yönü izler.
func currentVideoOrientation() -> AVCaptureVideoOrientation {
    var io: UIInterfaceOrientation = .portrait
    if #available(iOS 13.0, *) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        io = scene?.interfaceOrientation ?? .portrait
    }
    switch io {
    case .landscapeLeft: return .landscapeLeft
    case .landscapeRight: return .landscapeRight
    case .portraitUpsideDown: return .portraitUpsideDown
    default: return .portrait
    }
}

final class CameraRecorder: NSObject, AVCaptureFileOutputRecordingDelegate {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "bilgeanaliz.camera")
    private let movieOutput = AVCaptureMovieFileOutput()
    private var device: AVCaptureDevice?
    private var configured = false
    private var currentFps: Double = 30
    private var stopResult: FlutterResult?
    private var startResult: FlutterResult?

    // MARK: Kamera

    func start(fps: Int, result: @escaping FlutterResult) {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else {
                DispatchQueue.main.async {
                    result(FlutterError(code: "permission", message: "Kamera izni verilmedi", details: nil))
                }
                return
            }
            self.queue.async {
                do {
                    let info = try self.configure(fps: fps)
                    if !self.session.isRunning { self.session.startRunning() }
                    DispatchQueue.main.async { result(info) }
                } catch {
                    let msg = error.localizedDescription
                    DispatchQueue.main.async { result(FlutterError(code: "camera", message: msg, details: nil)) }
                }
            }
        }
    }

    private func configure(fps: Int) throws -> [String: Any] {
        if !configured {
            session.beginConfiguration()
            guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                session.commitConfiguration()
                throw VisionError(message: "Arka kamera bulunamadı")
            }
            let input = try AVCaptureDeviceInput(device: dev)
            if session.canAddInput(input) { session.addInput(input) }
            if session.canAddOutput(movieOutput) { session.addOutput(movieOutput) }
            session.commitConfiguration()
            device = dev
            configured = true
        }
        guard let dev = device else { throw VisionError(message: "Kamera hazır değil") }

        // İstenen kare hızını destekleyen en yüksek çözünürlüklü (en çok 1920 geniş) formatı seç.
        var chosenFps = 30
        var chosenFormat: AVCaptureDevice.Format?
        var chosenDims = CMVideoDimensions(width: 0, height: 0)
        for candidate in [fps, 120, 60, 30] {
            var best: AVCaptureDevice.Format?
            var bestWidth: Int32 = 0
            for f in dev.formats {
                let dims = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
                if dims.width > 1920 { continue }
                let ok = f.videoSupportedFrameRateRanges.contains {
                    $0.maxFrameRate >= Double(candidate) && $0.minFrameRate <= Double(candidate)
                }
                if ok && dims.width > bestWidth {
                    best = f
                    bestWidth = dims.width
                    chosenDims = dims
                }
            }
            if let b = best {
                chosenFormat = b
                chosenFps = candidate
                break
            }
        }
        guard let format = chosenFormat else { throw VisionError(message: "Uygun kamera formatı bulunamadı") }

        try dev.lockForConfiguration()
        dev.activeFormat = format
        let d = CMTime(value: 1, timescale: CMTimeScale(chosenFps))
        dev.activeVideoMinFrameDuration = d
        dev.activeVideoMaxFrameDuration = d
        dev.unlockForConfiguration()
        currentFps = Double(chosenFps)

        if let conn = movieOutput.connection(with: .video) {
            if conn.isVideoOrientationSupported { conn.videoOrientation = .portrait }
            if conn.isVideoStabilizationSupported { conn.preferredVideoStabilizationMode = .off }
        }
        return ["fps": Double(chosenFps), "width": Int(chosenDims.width), "height": Int(chosenDims.height), "fov": Double(format.videoFieldOfView)]
    }

    func stop() {
        queue.async {
            if self.movieOutput.isRecording { self.movieOutput.stopRecording() }
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    // MARK: Kayıt

    func startRecording(result: @escaping FlutterResult) {
        // Arayüz yönü ana iş parçacığında okunur (yatay/dikey kayıt).
        let orientation = Thread.isMainThread
            ? currentVideoOrientation()
            : DispatchQueue.main.sync { currentVideoOrientation() }
        queue.async {
            guard self.session.isRunning, !self.movieOutput.isRecording else {
                DispatchQueue.main.async {
                    result(FlutterError(code: "state", message: "Kamera kayda hazır değil", details: nil))
                }
                return
            }
            if let conn = self.movieOutput.connection(with: .video), conn.isVideoOrientationSupported {
                conn.videoOrientation = orientation
            }
            let name = "rec_\(Int(Date().timeIntervalSince1970 * 1000)).mov"
            let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(name)
            self.startResult = result
            self.movieOutput.startRecording(to: url, recordingDelegate: self)
        }
    }

    func stopRecording(result: @escaping FlutterResult) {
        queue.async {
            guard self.movieOutput.isRecording else {
                DispatchQueue.main.async {
                    result(FlutterError(code: "state", message: "Kayıt yok", details: nil))
                }
                return
            }
            self.stopResult = result
            self.movieOutput.stopRecording()
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput,
                    didStartRecordingTo fileURL: URL,
                    from connections: [AVCaptureConnection]) {
        queue.async {
            let cb = self.startResult
            self.startResult = nil
            DispatchQueue.main.async { cb?(fileURL.path) }
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput,
                    didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection],
                    error: Error?) {
        var failed = false
        if let e = error as NSError? {
            let ok = (e.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool) ?? false
            failed = !ok
        }
        // Bekleyen çağrılar yalnızca kamera kuyruğunda okunur/yazılır (yarış durumunu önler).
        queue.async {
            let started = self.startResult
            self.startResult = nil
            let cb = self.stopResult
            self.stopResult = nil
            let fps = self.currentFps
            DispatchQueue.main.async {
                // Kayıt hiç başlamadan bittiyse bekleyen başlatma çağrısını kapat.
                started?(FlutterError(code: "record", message: error?.localizedDescription ?? "Kayıt başlamadı", details: nil))
                if failed {
                    cb?(FlutterError(code: "record", message: "Kayıt tamamlanamadı", details: nil))
                } else {
                    cb?(["path": outputFileURL.path, "fps": fps])
                }
            }
        }
    }
}

// MARK: Önizleme (PlatformView)

final class PreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let c = previewLayer.connection, c.isVideoOrientationSupported {
            c.videoOrientation = currentVideoOrientation()
        }
    }
}

final class PreviewPlatformView: NSObject, FlutterPlatformView {
    private let preview: PreviewUIView

    init(frame: CGRect, recorder: CameraRecorder) {
        preview = PreviewUIView(frame: frame)
        preview.backgroundColor = .black
        preview.previewLayer.session = recorder.session
        preview.previewLayer.videoGravity = .resizeAspect
        super.init()
    }

    func view() -> UIView { preview }
}

final class CameraPreviewFactory: NSObject, FlutterPlatformViewFactory {
    private let recorder: CameraRecorder

    init(recorder: CameraRecorder) {
        self.recorder = recorder
        super.init()
    }

    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
        PreviewPlatformView(frame: frame, recorder: recorder)
    }

    func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
        FlutterStandardMessageCodec.sharedInstance()
    }
}
