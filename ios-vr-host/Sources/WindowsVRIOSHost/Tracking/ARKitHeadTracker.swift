import ARKit
import Foundation
import simd

/// Publishes the iPhone/iPad world-tracking pose for the iOS VR host.
public final class ARKitHeadTracker: NSObject, ARSessionDelegate {
    public typealias PoseHandler = (_ worldFromCamera: simd_float4x4, _ timestampNanoseconds: UInt64) -> Void

    public let session = ARSession()
    public var onPose: PoseHandler?
    public var onTrackingState: ((String) -> Void)?
    public var onHands: (([TrackedHand]) -> Void)?

    private let handTracker: VisionHandTracker?

    public init(enableHandTracking: Bool = true) {
        handTracker = enableHandTracking ? VisionHandTracker() : nil
        super.init()
        session.delegate = self
        handTracker?.onHands = { [weak self] hands in self?.onHands?(hands) }
    }

    public static var isSupported: Bool { ARWorldTrackingConfiguration.isSupported }

    public func start() {
        guard ARWorldTrackingConfiguration.isSupported else {
            onTrackingState?("ARKit world tracking is not supported on this device.")
            return
        }
        let configuration = ARWorldTrackingConfiguration()
        configuration.worldAlignment = .gravity
        configuration.planeDetection = []
        session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
        onTrackingState?("ARKit world tracking started.")
    }

    public func pause() {
        session.pause()
        onTrackingState?("ARKit tracking paused.")
    }

    public func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let timestamp = UInt64(max(0, frame.timestamp) * 1_000_000_000)
        onPose?(frame.camera.transform, timestamp)
        handTracker?.process(frame: frame)
    }

    public func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        switch camera.trackingState {
        case .normal: onTrackingState?("Tracking normal")
        case .notAvailable: onTrackingState?("Tracking unavailable")
        case .limited(let reason): onTrackingState?("Tracking limited: \(reason)")
        }
    }

    public func session(_ session: ARSession, didFailWithError error: Error) {
        onTrackingState?("ARKit error: \(error.localizedDescription)")
    }

    public func sessionWasInterrupted(_ session: ARSession) {
        onTrackingState?("ARKit session interrupted")
    }

    public func sessionInterruptionEnded(_ session: ARSession) {
        onTrackingState?("ARKit interruption ended; relocalizing")
        start()
    }
}
