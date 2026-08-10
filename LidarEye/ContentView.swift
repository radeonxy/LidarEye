import SwiftUI

struct ContentView: View {
    @StateObject private var camera = DepthCamera()
    @State private var maxRange: Double = 4.0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch camera.state {
            case .running:
                depthView
            case .starting:
                ProgressView("Starting LiDAR…")
            case .noLiDAR:
                message("This device has no LiDAR sensor.\nLidarEye needs an iPhone/iPad Pro model.")
            case .denied:
                message("Camera access denied.\nLiDAR depth is delivered through the camera subsystem — enable access in Settings.")
            case .failed(let why):
                message("Capture failed:\n\(why)")
            }
        }
        .onAppear { camera.start() }
    }

    private var depthView: some View {
        ZStack {
            if let frame = camera.frame {
                GeometryReader { geo in
                    Image(decorative: frame, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
                .ignoresSafeArea()
            }

            // center crosshair + live distance readout
            VStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.title2.weight(.thin))
                    .foregroundStyle(.white.opacity(0.8))
                Text(distanceLabel)
                    .font(.system(.title3, design: .monospaced).weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.45), in: Capsule())
            }

            VStack {
                Spacer()
                VStack(spacing: 2) {
                    Text("range \(maxRange, specifier: "%.1f") m")
                        .font(.caption.monospaced())
                        .foregroundStyle(.white.opacity(0.7))
                    Slider(value: $maxRange, in: 1...8, step: 0.5)
                        .onChange(of: maxRange) { _, value in
                            camera.maxRange = Float(value)
                        }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
        }
    }

    private var distanceLabel: String {
        if let d = camera.centerDistance {
            return String(format: "%.2f m", d)
        }
        return "— m"
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .multilineTextAlignment(.center)
            .foregroundStyle(.white.opacity(0.9))
            .padding(32)
    }
}
