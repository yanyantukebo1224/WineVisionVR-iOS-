import ARKit
import Combine
import Foundation
import Metal
import UIKit
import simd

@MainActor
public final class IOSVRHostController: ObservableObject {
    @Published public private(set) var status = "Preparing iOS VR host"
    @Published public private(set) var handStatus = "Hand tracking idle"
    public let tracker = ARKitHeadTracker(enableHandTracking: true)
    public private(set) var metalView: StereoMetalView?
    private var device: MTLDevice?
    private var pumpTask: Task<Void, Never>?
    private var lastTrackingError: String?
    private var smoothedGestures: [UInt32: (trigger: Float, grip: Float)] = [:]

    public init() {
        tracker.onPose = { [weak self] pose, timestamp in
            Task { @MainActor in self?.publishPose(pose, timestamp: timestamp) }
        }
        tracker.onTrackingState = { [weak self] message in
            Task { @MainActor in self?.status = message }
        }
        tracker.onHands = { [weak self] hands in
            Task { @MainActor in self?.publishHandGestures(hands) }
        }
    }

    public func start() {
        guard metalView == nil else { return }
        guard let device = MTLCreateSystemDefaultDevice() else {
            status = "Metal is not available on this device"
            return
        }
        do {
            try IOSCompositorBridge.bind(device: device)
            self.device = device
            let view = StereoMetalView(frame: .zero, device: device)
            view.onDrawableSizeChange = { [weak self, weak view] size in
                guard let view, size.width > 1, size.height > 1 else { return }
                do {
                    try IOSCompositorBridge.publishTargets(drawableSize: size, pixelFormat: view.colorPixelFormat)
                    Task { @MainActor in self?.status = "Stereo targets ready" }
                } catch {
                    Task { @MainActor in self?.status = error.localizedDescription }
                }
            }
            metalView = view
            tracker.start()
            pumpTask = Task { [weak self] in
                while !Task.isCancelled {
                    self?.pumpFrame()
                    try? await Task.sleep(for: .milliseconds(8))
                }
            }
        } catch {
            status = error.localizedDescription
        }
    }

    public func stop() {
        pumpTask?.cancel()
        pumpTask = nil
        tracker.pause()
        metalView?.clearFrames()
        IOSCompositorBridge.pause()
        status = "VR host stopped"
    }

    private func publishPose(_ pose: simd_float4x4, timestamp: UInt64) {
        guard let view = metalView else { return }
        let eyeWidth = max(1, Float(view.drawableSize.width * 0.5))
        let eyeHeight = max(1, Float(view.drawableSize.height))
        do {
            try IOSCompositorBridge.publishTracking(
                worldFromDevice: pose, timestampNanoseconds: timestamp,
                aspect: eyeWidth / eyeHeight
            )
            lastTrackingError = nil
        } catch {
            let message = error.localizedDescription
            if message != lastTrackingError { lastTrackingError = message; status = message }
        }
    }

    private func pumpFrame() {
        guard let device, let metalView,
              let frame = IOSCompositorBridge.acquireLatestFrame(device: device) else { return }
        metalView.submit(frame)
    }

    private func publishHandGestures(_ hands: [TrackedHand]) {
        guard !hands.isEmpty else {
            handStatus = "No hands visible to camera"
            publishGestureUnavailable(role: 0)
            publishGestureUnavailable(role: 1)
            smoothedGestures.removeAll()
            return
        }
        handStatus = "2D hand landmarks: \(hands.count) hand(s)"
        var seenRoles = Set<UInt32>()
        for hand in hands {
            let role: UInt32 = hand.chirality == .left ? 0 : 1
            let points = Dictionary(uniqueKeysWithValues: hand.joints.map { ($0.name, $0.position) })
            guard let thumb = points["thumbTip"], let index = points["indexTip"],
                  let middle = points["middleTip"] else { continue }
            seenRoles.insert(role)
            let rawTrigger = clamp((0.12 - simd_distance(thumb, index)) / 0.075)
            let rawGrip = clamp((0.14 - simd_distance(thumb, middle)) / 0.09)
            let previous = smoothedGestures[role] ?? (trigger: 0, grip: 0)
            let trigger = previous.trigger * 0.55 + rawTrigger * 0.45
            let grip = previous.grip * 0.55 + rawGrip * 0.45
            smoothedGestures[role] = (trigger, grip)
            let buttons: UInt64 = (trigger > 0.8 ? 1 : 0) | (grip > 0.8 ? 2 : 0)
            var identity = matrix_identity_float4x4
            withUnsafeBytes(of: &identity) { bytes in
                let floats = bytes.bindMemory(to: Float.self)
                guard let base = floats.baseAddress else { return }
                // Connected but not PoseTracked: gesture values are exposed without fabricating a 3D hand pose.
                _ = wvr_compositor_publish_controller_state_v1(
                    role, 4, hand.timestampNanoseconds, base, buttons, trigger, grip, 0, 0
                )
            }
        }
        for role in [UInt32(0), UInt32(1)] where !seenRoles.contains(role) {
            publishGestureUnavailable(role: role)
            smoothedGestures.removeValue(forKey: role)
        }
    }

    private func publishGestureUnavailable(role: UInt32) {
        var identity = matrix_identity_float4x4
        withUnsafeBytes(of: &identity) { bytes in
            let floats = bytes.bindMemory(to: Float.self)
            guard let base = floats.baseAddress else { return }
            _ = wvr_compositor_publish_controller_state_v1(
                role, 0, UInt64(max(0, ProcessInfo.processInfo.systemUptime * 1_000_000_000)),
                base, 0, 0, 0, 0, 0
            )
        }
    }

    private func clamp(_ value: Float) -> Float { min(1, max(0, value)) }
}
