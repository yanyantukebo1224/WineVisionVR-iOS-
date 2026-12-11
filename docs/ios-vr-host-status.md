# iOS Host Port Status

Branch: ios-ar-vr-host

## Scope

Keep the existing Wine/FEX/DXMT execution path and project-owned OpenXR guest runtime. The iOS host is intentionally simpler than the visionOS compositor:

1. ARKit world tracking publishes the device pose through the existing compositor tracking ABI.
2. Metal displays the two eye textures in a simple side-by-side layout.
3. A small adapter acquires V2 stereo frames, including array slices/subrectangles, from the existing native frame queue.
4. Vision detects camera-visible 2D hand landmarks and maps pinch gestures to controller trigger/grip values without inventing 3D hand poses.

## Added implementation

- iOS XcodeGen app project: ios-vr-host/project.yml.
- iOS SwiftUI launcher reuses the shared LauncherModel and launch/JIT flow.
- ARKit tracker publishes world pose and timestamp.
- Vision hand tracker detects up to two hands at 15 Hz.
- Pinch gestures are smoothed and sent through the existing controller-state ABI; missing hands clear stale inputs.
- Native bridge adapter binds the iOS Metal device, publishes target dimensions and per-eye tracking geometry, acquires/releases stereo frames.
- Metal presenter draws left/right eye textures in separate screen halves and keeps native frame leases alive until all in-flight GPU reads complete.
- iOS source preparation, LLVM toolchain, native runtime and app build scripts are separate from the visionOS/xros pipeline.

## Important platform separation

The existing visionOS project and its runtime build recipe target xros 27. Their Mach-O archives must not be linked into an iOS app. The new iOS profile preserves Madeira's pinned iOS device build scripts and requires a fresh iphoneos build. It starts with the D3D11 baseline; the experimental D3D12 profile is not enabled for this iOS host.

The Windows guest PE resources (OpenXR, OpenComposite, Wine ARM64EC modules and DXMT guest DLLs) remain a separate build/staging input. The app build script requires the iOS native archives and staged guest resources.

## Hand tracking limits

Vision provides 2D camera-space joints, not a 3D OpenXR hand skeleton. Index-thumb pinch maps to trigger and thumb-middle pinch maps to grip. The controller state is marked connected but not pose-tracked. The current guest OpenXR runtime explicitly does not implement XR_EXT_hand_tracking or hand joints. Full 3D skeletal tracking is not claimed.

## Build and validation

The source changes and build entrypoints are committed, but no Xcode build, simulator package build, device installation, ARKit headset test, or Windows game launch has been run from this environment.

First compile gates:
- iOS tracking Swift package builds for iOS Simulator.
- XcodeGen generates the iOS app target.
- WindowsVRNativeBridge and WindowsRuntimePlugin compile for iphoneos.
- The iOS app links only iphoneos native archives and the staged Windows guest resources.
- ARKit tracking remains stable in the actual headset/camera arrangement.
- The native queue can acquire, present and release stereo frames without reusing textures while GPU work is in flight.
- The shared LauncherModel passes compositor readiness and the runtime plugin accepts the launch request.

Potential platform-specific compile issues remain, especially the WindowsRuntimePlugin iOS target and private/SDK-availability assumptions. The GitHub Actions workflow currently builds only the standalone ARKit/Vision Swift package; it does not establish that the full app or game launch works.

## Physical limits

ARKit world tracking uses the rear camera. If the headset housing blocks the camera or the camera cannot see textured surroundings, tracking can become limited. Vision hand landmarks also require hands to remain visible to that camera.
