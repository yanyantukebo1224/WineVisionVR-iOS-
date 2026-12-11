import ARKit
import Foundation
import Vision

/// Camera-visible 2D hand landmarks based on Vision.
/// iOS ARKit does not expose Vision-Pro-style 3D hand joints on iPhone/iPad.
public final class VisionHandTracker: @unchecked Sendable {
    private final class PixelBufferBox: @unchecked Sendable {
        let value: CVPixelBuffer
        init(_ value: CVPixelBuffer) { self.value = value }
    }

    private let stateLock = NSLock()
    private var handsCallback: (([TrackedHand]) -> Void)?
    private var configuredMaximumFramesPerSecond: Double = 15
    private var lastSubmittedTimestamp: TimeInterval = 0

    public var onHands: (([TrackedHand]) -> Void)? {
        get { stateLock.lock(); defer { stateLock.unlock() }; return handsCallback }
        set { stateLock.lock(); handsCallback = newValue; stateLock.unlock() }
    }

    public var maximumFramesPerSecond: Double {
        get { stateLock.lock(); defer { stateLock.unlock() }; return configuredMaximumFramesPerSecond }
        set { stateLock.lock(); configuredMaximumFramesPerSecond = max(1, newValue); stateLock.unlock() }
    }

    private let queue = DispatchQueue(label: "org.winevisionvr.ios-hand-tracking", qos: .userInitiated)

    public init() {}

    public func process(frame: ARFrame) {
        stateLock.lock()
        let minimumInterval = 1.0 / max(1, configuredMaximumFramesPerSecond)
        let shouldProcess = frame.timestamp - lastSubmittedTimestamp >= minimumInterval
        if shouldProcess { lastSubmittedTimestamp = frame.timestamp }
        stateLock.unlock()
        guard shouldProcess else { return }

        let pixelBuffer = PixelBufferBox(frame.capturedImage)
        let timestamp = UInt64(max(0, frame.timestamp) * 1_000_000_000)

        queue.async { [weak self, pixelBuffer] in
            guard let self else { return }
            let request = VNDetectHumanHandPoseRequest()
            request.maximumHandCount = 2
            do {
                let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer.value, orientation: .right)
                try handler.perform([request])
                let hands = (request.results ?? []).compactMap { observation -> TrackedHand? in
                    guard observation.confidence >= 0.35,
                          let points = try? observation.recognizedPoints(.all) else { return nil }
                    let jointNames: [(VNHumanHandPoseObservation.JointName, String)] = [
                        (.wrist, "wrist"),
                        (.thumbCMC, "thumbCMC"), (.thumbMP, "thumbMP"),
                        (.thumbIP, "thumbIP"), (.thumbTip, "thumbTip"),
                        (.indexMCP, "indexMCP"), (.indexPIP, "indexPIP"),
                        (.indexDIP, "indexDIP"), (.indexTip, "indexTip"),
                        (.middleMCP, "middleMCP"), (.middlePIP, "middlePIP"),
                        (.middleDIP, "middleDIP"), (.middleTip, "middleTip"),
                        (.ringMCP, "ringMCP"), (.ringPIP, "ringPIP"),
                        (.ringDIP, "ringDIP"), (.ringTip, "ringTip"),
                        (.littleMCP, "littleMCP"), (.littlePIP, "littlePIP"),
                        (.littleDIP, "littleDIP"), (.littleTip, "littleTip")
                    ]
                    let joints = jointNames.compactMap { key, name -> TrackedHand.Joint? in
                        guard let point = points[key], point.confidence > 0.15 else { return nil }
                        return TrackedHand.Joint(
                            name: name,
                            position: SIMD2<Float>(Float(point.location.x), Float(point.location.y)),
                            confidence: point.confidence
                        )
                    }
                    guard !joints.isEmpty else { return nil }
                    return TrackedHand(
                        chirality: observation.chirality == .left ? .left : .right,
                        timestampNanoseconds: timestamp,
                        joints: joints
                    )
                }
                self.emit(hands)
            } catch {
                self.emit([])
            }
        }
    }

    private func emit(_ hands: [TrackedHand]) {
        let callback = onHands
        callback?(hands)
    }
}

/// A 2D camera-space hand observation. Coordinates are normalized to 0...1.
/// This is not yet an OpenXR XR_EXT_hand_tracking 3D joint set.
public struct TrackedHand: Sendable {
    public enum Chirality: String, Sendable { case left, right }

    public struct Joint: Sendable {
        public let name: String
        public let position: SIMD2<Float>
        public let confidence: Float

        public init(name: String, position: SIMD2<Float>, confidence: Float) {
            self.name = name
            self.position = position
            self.confidence = confidence
        }
    }

    public let chirality: Chirality
    public let timestampNanoseconds: UInt64
    public let joints: [Joint]

    public init(chirality: Chirality, timestampNanoseconds: UInt64, joints: [Joint]) {
        self.chirality = chirality
        self.timestampNanoseconds = timestampNanoseconds
        self.joints = joints
    }
}
