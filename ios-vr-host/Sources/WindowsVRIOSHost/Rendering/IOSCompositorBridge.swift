import Foundation
import Metal
import simd

/// Swift adapter over WindowsVRCompositorBridge.h, imported by the app bridging header.
public enum IOSCompositorBridge {
    public enum BridgeError: Error, LocalizedError {
        case metalDeviceUnavailable
        case bindFailed(Int32)
        case targetPublishFailed(Int32)
        case frameTrackingFailed(Int32)

        public var errorDescription: String? {
            switch self {
            case .metalDeviceUnavailable: return "Metal is unavailable on this device."
            case .bindFailed(let status): return "Native compositor Metal binding failed (\(status))."
            case .targetPublishFailed(let status): return "Native compositor target publication failed (\(status))."
            case .frameTrackingFailed(let status): return "Native compositor tracking publication failed (\(status))."
            }
        }
    }

    public static func bind(device: MTLDevice) throws {
        let status = wvr_compositor_bind_metal_device_v1(Unmanaged.passUnretained(device).toOpaque())
        guard status == 0 else { throw BridgeError.bindFailed(status) }
    }

    public static func publishTargets(drawableSize: CGSize, pixelFormat: MTLPixelFormat) throws {
        let fullWidth = max(2, Int(drawableSize.width.rounded(.down)))
        let height = max(1, Int(drawableSize.height.rounded(.down)))
        let eyeWidth = UInt32(fullWidth / 2)
        let eyeHeight = UInt32(height)
        let format = UInt32(pixelFormat.rawValue)
        let status = wvr_compositor_publish_targets_v1(eyeWidth, eyeHeight, format, eyeWidth, eyeHeight, format)
        guard status == 0 else { throw BridgeError.targetPublishFailed(status) }
    }

    public static func publishTracking(worldFromDevice: simd_float4x4, timestampNanoseconds: UInt64,
                                        eyeSeparation: Float = 0.064, verticalFOV: Float = .pi / 2,
                                        aspect: Float, near: Float = 0.05, far: Float = 100) throws {
        let halfEye = eyeSeparation * 0.5
        var leftEye = matrix_identity_float4x4
        leftEye.columns.3.x = -halfEye
        var rightEye = matrix_identity_float4x4
        rightEye.columns.3.x = halfEye

        let tanY = tan(verticalFOV * 0.5)
        let tanX = tanY * max(0.1, aspect)
        let projection = simd_float4x4(
            SIMD4<Float>(1 / tanX, 0, 0, 0),
            SIMD4<Float>(0, 1 / tanY, 0, 0),
            SIMD4<Float>(0, 0, far / (near - far), -1),
            SIMD4<Float>(0, 0, (far * near) / (near - far), 0)
        )
        var head = flatten(worldFromDevice)
        var eyes = flatten(leftEye) + flatten(rightEye)
        var projections = flatten(projection) + flatten(projection)
        var tangents: [Float] = [-tanX, tanX, tanY, -tanY, -tanX, tanX, tanY, -tanY]
        var depth: [Float] = [far, near]
        let status = head.withUnsafeBufferPointer { h in
            eyes.withUnsafeBufferPointer { e in
                projections.withUnsafeBufferPointer { p in
                    tangents.withUnsafeBufferPointer { t in
                        depth.withUnsafeBufferPointer { d in
                            wvr_compositor_publish_frame_tracking_v1(
                                timestampNanoseconds, 1, h.baseAddress, e.baseAddress,
                                p.baseAddress, t.baseAddress, d.baseAddress
                            )
                        }
                    }
                }
            }
        }
        guard status == 0 else { throw BridgeError.frameTrackingFailed(status) }
    }

    public static func acquireLatestFrame(device: MTLDevice) -> StereoMetalView.StereoFrame? {
        var acquired = WVRAcquiredStereoFrameV2()
        acquired.abiVersion = 2
        acquired.structSize = UInt32(MemoryLayout<WVRAcquiredStereoFrameV2>.size)
        guard wvr_compositor_acquire_latest_stereo_frame_v2(&acquired) == 0,
              let opaqueLease = acquired.lease,
              let leftPointer = acquired.leftTexture,
              let rightPointer = acquired.rightTexture,
              let eventPointer = acquired.producerReadyEvent else { return nil }

        let lease = StereoMetalView.FrameLease(opaqueLease) { pointer in
            wvr_compositor_release_acquired_frame_v1(pointer)
        }
        let rawLeft = Unmanaged<MTLTexture>.fromOpaque(leftPointer).takeUnretainedValue()
        let rawRight = Unmanaged<MTLTexture>.fromOpaque(rightPointer).takeUnretainedValue()
        let readyEvent = Unmanaged<MTLSharedEvent>.fromOpaque(eventPointer).takeUnretainedValue()
        guard ObjectIdentifier(rawLeft.device as AnyObject) == ObjectIdentifier(device as AnyObject),
              ObjectIdentifier(rawRight.device as AnyObject) == ObjectIdentifier(device as AnyObject) else {
            lease.release()
            return nil
        }
        guard let left = makeEyeImage(texture: rawLeft, slice: acquired.leftSlice,
                                      x: acquired.leftX, y: acquired.leftY,
                                      width: acquired.leftWidth, height: acquired.leftHeight),
              let right = makeEyeImage(texture: rawRight, slice: acquired.rightSlice,
                                       x: acquired.rightX, y: acquired.rightY,
                                       width: acquired.rightWidth, height: acquired.rightHeight) else {
            lease.release()
            return nil
        }
        return StereoMetalView.StereoFrame(
            left: left, right: right, lease: lease,
            producerReadyEvent: readyEvent,
            producerReadyValue: acquired.producerReadyValue
        )
    }

    public static func pause() {
        wvr_compositor_pause_v1()
    }

    private static func makeEyeImage(texture: MTLTexture, slice: UInt32, x: UInt32, y: UInt32,
                                     width: UInt32, height: UInt32) -> StereoMetalView.EyeImage? {
        let sampledTexture: MTLTexture
        if texture.textureType == .type2DArray || texture.textureType == .typeCubeArray {
            guard let view = texture.makeTextureView(
                pixelFormat: texture.pixelFormat, textureType: .type2D,
                levels: 0..<1, slices: Int(slice)..<(Int(slice) + 1)
            ) else { return nil }
            sampledTexture = view
        } else {
            guard slice == 0 else { return nil }
            sampledTexture = texture
        }
        let sourceWidth = max(1, sampledTexture.width)
        let sourceHeight = max(1, sampledTexture.height)
        let regionWidth = width == 0 ? sourceWidth : Int(width)
        let regionHeight = height == 0 ? sourceHeight : Int(height)
        guard Int(x) + regionWidth <= sourceWidth, Int(y) + regionHeight <= sourceHeight else { return nil }
        return StereoMetalView.EyeImage(
            texture: sampledTexture,
            origin: SIMD2<Float>(Float(x) / Float(sourceWidth), Float(y) / Float(sourceHeight)),
            size: SIMD2<Float>(Float(regionWidth) / Float(sourceWidth), Float(regionHeight) / Float(sourceHeight))
        )
    }

    private static func flatten(_ matrix: simd_float4x4) -> [Float] {
        [
            matrix.columns.0.x, matrix.columns.0.y, matrix.columns.0.z, matrix.columns.0.w,
            matrix.columns.1.x, matrix.columns.1.y, matrix.columns.1.z, matrix.columns.1.w,
            matrix.columns.2.x, matrix.columns.2.y, matrix.columns.2.z, matrix.columns.2.w,
            matrix.columns.3.x, matrix.columns.3.y, matrix.columns.3.z, matrix.columns.3.w
        ]
    }
}
