import AVFoundation
import ImageIO
import UIKit
import Vision

extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

enum PoseAnalyzer {
    static var progress: Double = 0
    static var cancelled = false

    static let jointNames: [(VNHumanBodyPoseObservation.JointName, String)] = [
        (.nose, "nose"),
        (.leftEar, "lEar"), (.rightEar, "rEar"),
        (.leftShoulder, "lShoulder"), (.rightShoulder, "rShoulder"),
        (.leftElbow, "lElbow"), (.rightElbow, "rElbow"),
        (.leftWrist, "lWrist"), (.rightWrist, "rWrist"),
        (.leftHip, "lHip"), (.rightHip, "rHip"),
        (.leftKnee, "lKnee"), (.rightKnee, "rKnee"),
        (.leftAnkle, "lAnkle"), (.rightAnkle, "rAnkle"),
    ]

    /// Eklem noktalarını [x, y, güven] olarak döndürür. x,y: 0..1, sol-üst orijinli (dik duran görüntüye göre).
    static func extract(_ obs: VNHumanBodyPoseObservation) -> [String: [Double]] {
        var out = [String: [Double]]()
        guard let pts = try? obs.recognizedPoints(.all) else { return out }
        for (name, key) in jointNames {
            if let p = pts[name], p.confidence > 0.1 {
                out[key] = [Double(p.location.x), Double(1.0 - p.location.y), Double(p.confidence)]
            }
        }
        return out
    }

    static func confidenceSum(_ obs: VNHumanBodyPoseObservation) -> Float {
        guard let pts = try? obs.recognizedPoints(.all) else { return 0 }
        return pts.values.reduce(0) { $0 + $1.confidence }
    }

    static func bestObservation(_ list: [VNHumanBodyPoseObservation]) -> VNHumanBodyPoseObservation? {
        return list.max(by: { confidenceSum($0) < confidenceSum($1) })
    }

    static func isRotated(_ o: CGImagePropertyOrientation) -> Bool {
        return o == .left || o == .right || o == .leftMirrored || o == .rightMirrored
    }

    static func orientation(from t: CGAffineTransform) -> CGImagePropertyOrientation {
        if t.a == 0 && t.b == 1 && t.c == -1 && t.d == 0 { return .right }
        if t.a == 0 && t.b == -1 && t.c == 1 && t.d == 0 { return .left }
        if t.a == -1 && t.d == -1 { return .down }
        return .up
    }

    // MARK: Fotoğraf

    static func analyzeImage(path: String) throws -> [String: Any] {
        guard let img = UIImage(contentsOfFile: path), let cg = img.cgImage else {
            throw VisionError(message: "Görüntü okunamadı")
        }
        let ori = CGImagePropertyOrientation(img.imageOrientation)
        let handler = VNImageRequestHandler(cgImage: cg, orientation: ori, options: [:])
        let request = VNDetectHumanBodyPoseRequest()
        try handler.perform([request])
        let results = request.results ?? []
        guard let best = bestObservation(results) else {
            throw VisionError(message: "Görüntüde kişi bulunamadı")
        }
        let rotated = isRotated(ori)
        let w = rotated ? cg.height : cg.width
        let h = rotated ? cg.width : cg.height
        return ["width": w, "height": h, "joints": extract(best)]
    }

    // MARK: Video

    static func analyzeVideo(path: String, stride: Int) throws -> [String: Any] {
        cancelled = false
        progress = 0
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        guard let track = asset.tracks(withMediaType: .video).first else {
            throw VisionError(message: "Videoda görüntü izi yok")
        }
        let reader = try AVAssetReader(asset: asset)
        let settings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else {
            throw VisionError(message: "Video okunamadı")
        }

        let nominal = Double(track.nominalFrameRate)
        let step = stride > 0 ? stride : (nominal >= 120 ? 2 : 1)
        let ori = orientation(from: track.preferredTransform)
        let nat = track.naturalSize
        let rotated = isRotated(ori)
        let w = Int(rotated ? nat.height : nat.width)
        let h = Int(rotated ? nat.width : nat.height)
        let duration = CMTimeGetSeconds(asset.duration)
        let total = max(1, Int(duration * max(nominal, 1)))

        var frames = [[String: Any]]()
        var index = 0
        let request = VNDetectHumanBodyPoseRequest()

        // Her kare kendi autorelease havuzunda işlenir; yoksa 240 fps videoda bellek döngü bitene dek büyür.
        var more = true
        while more && !cancelled {
            autoreleasepool {
            guard let sample = output.copyNextSampleBuffer() else { more = false; return }
            defer { index += 1 }
            if index % step != 0 { return }
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
            let t = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample))
            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: ori, options: [:])
            var joints = [String: [Double]]()
            do {
                try handler.perform([request])
                if let best = bestObservation(request.results ?? []) {
                    joints = extract(best)
                }
            } catch {
                joints = [:]
            }
            frames.append(["t": t, "j": joints])
            progress = min(1.0, Double(index) / Double(total))
            }
        }
        let failed = reader.status == .failed
        let readError = reader.error
        reader.cancelReading()
        if cancelled { throw VisionCancelled() }
        if failed {
            // Uygulama arka plana geçince okuma kesilir; yarım sonuç döndürme.
            throw VisionError(message: "Video sonuna kadar okunamadı, tekrar deneyin. " + (readError?.localizedDescription ?? ""))
        }
        progress = 1.0
        return [
            "fps": nominal,
            "width": w,
            "height": h,
            "duration": duration,
            "frames": frames,
        ]
    }

    // MARK: Tek kare

    static func frameAt(path: String, t: Double, maxSize: Int) throws -> Data {
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .zero
        gen.maximumSize = CGSize(width: maxSize, height: maxSize)
        let cg = try gen.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 6000), actualTime: nil)
        guard let data = UIImage(cgImage: cg).jpegData(compressionQuality: 0.85) else {
            throw VisionError(message: "Kare kodlanamadı")
        }
        return data
    }
}
