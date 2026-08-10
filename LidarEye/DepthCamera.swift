import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation


final class DepthCamera: NSObject, ObservableObject {
    enum State {
        case starting
        case running
        case noLiDAR
        case denied
        case failed(String)
    }

    @Published var frame: CGImage?
    @Published var centerDistance: Float?
    @Published var state: State = .starting


    var maxRange: Float = 4.0

    private let session = AVCaptureSession()
    private let depthOutput = AVCaptureDepthDataOutput()
    private let queue = DispatchQueue(label: "lidareye.depth")
    private var rgba: [UInt8] = []

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            guard let self else { return }
            guard granted else {
                DispatchQueue.main.async { self.state = .denied }
                return
            }
            self.queue.async { self.configure() }
        }
    }

    private func configure() {
        guard let device = AVCaptureDevice.default(
            .builtInLiDARDepthCamera, for: .video, position: .back
        ) else {
            DispatchQueue.main.async { self.state = .noLiDAR }
            return
        }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            session.beginConfiguration()
            session.sessionPreset = .inputPriority
            guard session.canAddInput(input), session.canAddOutput(depthOutput) else {
                throw NSError(domain: "LidarEye", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "Could not attach LiDAR input/output"
                ])
            }
            session.addInput(input)
            session.addOutput(depthOutput)
            depthOutput.isFilteringEnabled = true
            depthOutput.setDelegate(self, callbackQueue: queue)


            var bestVideo: AVCaptureDevice.Format?
            var bestDepth: AVCaptureDevice.Format?
            var bestWidth: Int32 = 0
            for format in device.formats {
                for depth in format.supportedDepthDataFormats {
                    let desc = depth.formatDescription
                    guard CMFormatDescriptionGetMediaSubType(desc)
                        == kCVPixelFormatType_DepthFloat16 else { continue }
                    let dims = CMVideoFormatDescriptionGetDimensions(desc)
                    if dims.width > bestWidth {
                        bestWidth = dims.width
                        bestVideo = format
                        bestDepth = depth
                    }
                }
            }
            if let bestVideo, let bestDepth {
                try device.lockForConfiguration()
                device.activeFormat = bestVideo
                device.activeDepthDataFormat = bestDepth
                device.unlockForConfiguration()
            }
            session.commitConfiguration()

            if let conn = depthOutput.connection(with: .depthData),
               conn.isVideoRotationAngleSupported(90) {
                conn.videoRotationAngle = 90  // portrait
            }
            session.startRunning()
            DispatchQueue.main.async { self.state = .running }
        } catch {
            let message = error.localizedDescription
            DispatchQueue.main.async { self.state = .failed(message) }
        }
    }
}

extension DepthCamera: AVCaptureDepthDataOutputDelegate {
    func depthDataOutput(
        _ output: AVCaptureDepthDataOutput,
        didOutput depthData: AVDepthData,
        timestamp: CMTime,
        connection: AVCaptureConnection
    ) {
        let depth = depthData.converting(toDepthDataType: kCVPixelFormatType_DepthFloat32)
        let map = depth.depthDataMap
        guard CVPixelBufferLockBaseAddress(map, .readOnly) == kCVReturnSuccess else { return }
        defer { CVPixelBufferUnlockBaseAddress(map, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(map) else { return }

        let width = CVPixelBufferGetWidth(map)
        let height = CVPixelBufferGetHeight(map)
        let stride = CVPixelBufferGetBytesPerRow(map) / MemoryLayout<Float32>.size
        let far = max(maxRange, 0.3)

        if rgba.count != width * height * 4 {
            rgba = [UInt8](repeating: 0, count: width * height * 4)
        }
        var center: Float?
        rgba.withUnsafeMutableBufferPointer { out in
            let px = base.assumingMemoryBound(to: Float32.self)
            for y in 0..<height {
                for x in 0..<width {
                    let d = px[y * stride + x]
                    let i = (y * width + x) * 4
                    if d.isFinite && d > 0 {
                        let (r, g, b) = Self.colormap(min(d / far, 1))
                        out[i] = r; out[i + 1] = g; out[i + 2] = b
                    } else {
                        out[i] = 0; out[i + 1] = 0; out[i + 2] = 0
                    }
                    out[i + 3] = 255
                }
            }
            let c = px[(height / 2) * stride + width / 2]
            center = (c.isFinite && c > 0) ? c : nil
        }

        guard let ctx = CGContext(
            data: &rgba, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let image = ctx.makeImage() else { return }

        DispatchQueue.main.async {
            self.frame = image
            self.centerDistance = center
        }
    }


    private static func colormap(_ t: Float) -> (UInt8, UInt8, UInt8) {
        let stops: [(Float, Float, Float)] = [
            (255, 255, 240),  // nearest: white hot
            (255, 170, 60),   // orange
            (200, 60, 90),    // magenta-red
            (60, 90, 200),    // blue
            (10, 15, 60),     // deep blue
            (0, 0, 0),        // farthest: black
        ]
        let scaled = t * Float(stops.count - 1)
        let i = min(Int(scaled), stops.count - 2)
        let f = scaled - Float(i)
        let (r0, g0, b0) = stops[i]
        let (r1, g1, b1) = stops[i + 1]
        return (
            UInt8(r0 + (r1 - r0) * f),
            UInt8(g0 + (g1 - g0) * f),
            UInt8(b0 + (b1 - b0) * f)
        )
    }
}
