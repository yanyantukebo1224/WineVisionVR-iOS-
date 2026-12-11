# iOS Host Port Status

Branch: ios-ar-vr-host

## Scope decision

Keep the existing Wine/FEX/DXMT execution path and the project-owned OpenXR guest runtime. Do not recreate the visionOS compositor feature set on iOS. The iOS host should provide only:

1. ARKit world tracking and publish the head pose through the existing compositor tracking ABI.
2. A simple Metal side-by-side display: left eye in the left half, right eye in the right half.
3. A small frame adapter that acquires the existing native stereo-frame queue and supplies the two textures to the iOS presenter.
4. Optional camera-visible hand landmarks, then an explicit OpenXR input mapping if the chosen tracking signal can support it.

## Existing reusable interfaces

- The native compositor bridge already has a bounded stereo-frame queue and acquire/release APIs.
- The native bridge already exposes a frame-tracking publish API accepting the head pose, per-eye transforms, projection matrices, frustum tangents and depth range.
- The existing OpenXR README explicitly lists hand tracking and hand joints as unsupported. Hand tracking therefore needs a separate feature implementation in the host and guest runtime; it is not already available.

## First iOS host slice

The package in ios-vr-host provides:
- ARKit world-tracking callbacks.
- Vision hand-pose landmarks from ARFrame camera images, limited to 2D normalized image coordinates and throttled to 15 Hz.
- A Metal presenter accepting separate left/right MTLTexture objects and drawing them into the two display halves.

This is a host-layer scaffold, not an integrated app. It does not yet call the native compositor ABI, create an iOS application target, or implement OpenXR hand-joint actions. It must be compiled with Xcode and validated on-device before being treated as working.

## Estimate

Assuming the existing Wine/FEX/DXMT runtime artifacts can be reused and no platform-specific linker blocker appears:

- iOS app target and host lifecycle: 1-2 working days.
- ARKit pose conversion and native bridge integration: 1-3 working days.
- Stereo frame acquisition and side-by-side presentation: 1-3 working days.
- iPhone/iPad build and runtime debugging: 2-4 working days.
- Vision 2D hand landmarks and basic gesture/input prototype: 1-3 working days.
- True 3D OpenXR hand-joint support is a separate, higher-risk task; the current Vision prototype does not provide it.

A first end-to-end iOS stereo/6DoF prototype is roughly 1-2 weeks of focused work if the runtime artifacts and build environment cooperate. A more complete, device-tested hand-tracking implementation can extend that to 2-4 weeks or more. These are engineering estimates, not verified build durations.

## Validation gates

- Package compiles for iOS 17+.
- iOS app target links the existing native bridge and runtime plugin without visionOS-only frameworks.
- ARKit tracking remains valid in the actual headset/camera arrangement.
- Both eye textures are acquired, presented and released without starving the producer queue.
- OpenXR receives correctly timed head pose and per-eye geometry.
- Hand tracking reports honest confidence/availability and does not synthesize 3D joint poses from 2D points.
