# WindowsVR iOS Host

A small iOS-only host layer for the existing WineVisionVR execution stack.

## Included
- ARKit world tracking for the device/head pose.
- Vision hand-pose detection from ARKit camera frames, throttled to 15 Hz by default.
- A Metal side-by-side stereo presenter that places one eye texture in each half of the display.

## First-slice limits
- Vision hand pose is 2D camera-space landmark detection, not 3D skeletal tracking. It only sees hands visible to the camera and is not yet wired to OpenXR hand-joint actions.
- The stereo view accepts left/right MTLTexture objects from a future adapter. It does not yet acquire frames from WindowsVRCompositorBridge.
- No lens distortion, timewarp, foveation, or reprojection.
- The host app must add NSCameraUsageDescription to Info.plist before starting ARKit.

## Build
Open this directory as a Swift package in Xcode and select an iOS 17+ destination. This package is independent of the visionOS app target and avoids importing CompositorServices.
