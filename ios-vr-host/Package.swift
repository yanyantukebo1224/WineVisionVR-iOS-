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
            sources: ["Tracking/ARKitHeadTracker.swift", "Tracking/VisionHandTracker.swift"]
        )
    ]
)
