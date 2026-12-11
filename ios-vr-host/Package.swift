// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WindowsVRIOSHost",
    platforms: [.iOS(.v17)],
    products: [.library(name: "WindowsVRIOSHost", targets: ["WindowsVRIOSHost"])],
    targets: [
        .target(
            name: "WindowsVRIOSHost",
            path: "Sources/WindowsVRIOSHost",
            exclude: [
                "IOSVRHostController.swift",
                "Rendering/IOSCompositorBridge.swift",
                "Rendering/StereoMetalView.swift"
            ],
            sources: ["Tracking/ARKitHeadTracker.swift", "Tracking/VisionHandTracker.swift"]
        )
    ]
)
