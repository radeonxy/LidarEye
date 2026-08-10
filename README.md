# LidarEye — see what your iPhone's LiDAR sees

A live "camera" that renders **only depth** — the RGB camera image is never
shown or stored. Surfaces glow white-hot when near, fade through orange and
blue to black with distance, like thermal-camera footage of pure geometry.
Works in total darkness.

**Honest note on "LiDAR only":** Apple exposes no raw LiDAR stream (the
sensor itself is a sparse ~576-zone time-of-flight grid). Third-party apps
get a dense depth map that iOS computes internally by fusing LiDAR with the
camera. This app renders nothing but that depth map — but the camera
permission is still required because depth is delivered through the camera
subsystem.

## Requirements

- iPhone Pro / iPad Pro with LiDAR (iPhone 12 Pro or newer Pro model)
- iOS 17+
- Xcode with the iOS platform installed
- Free Apple ID is enough (personal team signing)

## Build & run

```bash
brew install xcodegen   # once
xcodegen generate       # regenerates LidarEye.xcodeproj from project.yml
open LidarEye.xcodeproj
```

In Xcode: select the LidarEye target → Signing & Capabilities → pick your
personal team. Plug in the iPhone, trust the Mac, select it as destination,
⌘R. First run: on the phone, Settings → General → VPN & Device Management →
trust your developer certificate.

## Files

- `LidarEye/DepthCamera.swift` — AVFoundation capture: selects the
  `builtInLiDARDepthCamera`, picks the highest-resolution float16 depth
  format, streams `AVDepthData`, colorizes each frame on the CPU
  (~320×240, cheap), publishes a `CGImage`.
- `LidarEye/ContentView.swift` — full-screen depth view, center crosshair
  with live distance readout, max-range slider (1–8 m).
- `project.yml` — xcodegen spec; the `.xcodeproj` is generated, don't edit
  it by hand.

## Demo ideas

- Turn the lights off completely — the view doesn't change.
- Point at a mirror and watch it "see" the reflected room as geometry
  behind the wall (the artifact that inspired the mirror-periscope project
  idea).
- Glass is invisible to it; your hand through a doorway floats in black.
