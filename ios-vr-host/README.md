# WineVision VR — iOS host

This is an iOS device host port, separate from the visionOS compositor app target. It reuses the shared launcher/runtime model, native compositor bridge, Windows runtime plugin, Wine/FEX/DXMT integration and project-owned Windows OpenXR guest runtime.

## iOS host implementation

- ARKitHeadTracker.swift: ARKit world tracking and timestamped device pose.
- VisionHandTracker.swift: camera-visible hand landmarks (2D, 15 Hz default).
- IOSCompositorBridge.swift: adapter for the existing native compositor C ABI.
- StereoMetalView.swift: two Metal viewports in one display surface, with V2 array-slice/subrectangle support and GPU-safe native frame leases.
- IOSVRHostController.swift: host lifecycle, frame pump and pinch gesture mapping.
- Sources/IOSApp: iOS launcher reusing the existing LauncherModel.

The host publishes a simple 90-degree stereo projection with a 64 mm eye separation as an initial baseline. Calibrate these values against the physical headset before treating them as final. The iOS native bridge intentionally builds only the direct compositor and basic validation path; visionOS-specific foveation, neural reconstruction, frame synthesis, FSR and MetalFX entrypoints fail closed as unsupported on this first slice.

## Hand tracking scope

Vision detects 2D joints in the rear-camera image. Index-thumb pinch maps to trigger and thumb-middle pinch maps to grip through the existing controller-state ABI. The input is marked connected but not pose-tracked: the app does not invent 3D hand/controller poses. The current guest OpenXR runtime does not implement XR_EXT_hand_tracking or 3D hand joints. Full 3D hand skeleton support remains a separate guest-runtime feature.

## Build the iOS native runtime

The visionOS source preparation/build path retargets the pinned Madeira scripts to xros 27 and must not be linked into an iOS app. Use the separate iOS profile instead.

On a Mac with full Xcode, CMake, Ninja, Git, Python, Bison, Meson and the pinned dependency caches:

```sh
export AVPPLAY_RUNTIME_SOURCE="/absolute/path/to/runtime-source-ios"
python3 windows-vr-tools/prepare_ios_runtime.py \
  --source "/absolute/path/to/third-party/madeira" \
  --output "$AVPPLAY_RUNTIME_SOURCE"
export AVPPLAY_ALLOW_RUNTIME_BUILD=1
bash windows-vr-tools/prepare_llvm_ios.sh build
bash windows-vr-tools/build_runtime_ios.sh
```

The source overlay deliberately excludes cached archives. The native runtime build recompiles the iOS device archives and writes the same provenance receipt used by resource staging. This initial iOS profile is D3D11-only; the experimental D3D12 profile is not enabled here.

The Windows guest PE side (OpenXR runtime, OpenComposite, Wine ARM64EC builtins and DXMT guest DLLs) is a separate build and must be staged into visionos-windows-vr/Resources/WindowsVR and Resources/Runtime with matching source/build receipts. Do not copy visionOS Mach-O archives into the iOS app.

## Generate and build the app

After the iOS runtime archives and matching guest resources are staged:

```sh
export AVPPLAY_RUNTIME_SOURCE="/absolute/path/to/runtime-source-ios"
export AVPPLAY_ALLOW_IOS_APP_BUILD=1
export AVPPLAY_SIGN_APP=0  # build-only; unsigned apps cannot be installed
bash windows-vr-tools/build_ios_app.sh
```

For device installation, set AVPPLAY_SIGN_APP=1 and AVPPLAY_DEVELOPMENT_TEAM to a valid development team. JIT must also be enabled for the app using the supported sideload/debugger workflow.

## Validation status

The iOS host sources, app target, and runtime build entrypoints are in the branch. CI separately compiles the ARKit/Vision tracking package for iOS Simulator, and is being extended to compile the ARM64 native compositor and the complete Swift launcher/host target. These checks do not build the full Wine/FEX/DXMT runtime or sign an installable app. No device installation, headset tracking test, or Windows game launch has been run from this environment. The first compile is expected to expose any remaining iOS SDK availability or platform-specific linker issues. In particular, verify the WindowsRuntimePlugin iOS target and its sys/proc.h use against the selected iOS SDK.

## Important physical limitation

ARKit world tracking uses the rear camera. If the phone's headset housing blocks the camera or the camera cannot see textured surroundings, tracking may become limited. Vision hand landmarks likewise require hands to remain visible to that camera.
