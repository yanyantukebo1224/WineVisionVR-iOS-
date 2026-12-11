import Metal
import MetalKit
import UIKit

public final class StereoMetalView: MTKView, MTKViewDelegate {
    public struct EyeImage: @unchecked Sendable {
        public let texture: MTLTexture
        public let origin: SIMD2<Float>
        public let size: SIMD2<Float>
        public init(texture: MTLTexture, origin: SIMD2<Float>, size: SIMD2<Float>) {
            self.texture = texture; self.origin = origin; self.size = size
        }
    }
    public final class FrameLease: @unchecked Sendable {
        private let lock = NSLock()
        private var opaqueLease: UnsafeMutableRawPointer?
        private let releaseHandler: (UnsafeMutableRawPointer) -> Void
        public init(_ opaqueLease: UnsafeMutableRawPointer, release: @escaping (UnsafeMutableRawPointer) -> Void) {
            self.opaqueLease = opaqueLease; self.releaseHandler = release
        }
        public func release() {
            lock.lock(); let value = opaqueLease; opaqueLease = nil; lock.unlock()
            if let value { releaseHandler(value) }
        }
        deinit { release() }
    }
    public struct StereoFrame: @unchecked Sendable {
        public let left: EyeImage
        public let right: EyeImage
        public let lease: FrameLease
        public let producerReadyEvent: MTLSharedEvent?
        public let producerReadyValue: UInt64
        public init(left: EyeImage, right: EyeImage, lease: FrameLease,
                    producerReadyEvent: MTLSharedEvent?, producerReadyValue: UInt64) {
            self.left = left
            self.right = right
            self.lease = lease
            self.producerReadyEvent = producerReadyEvent
            self.producerReadyValue = producerReadyValue
        }
    }
    private struct UVTransform { var scale: SIMD2<Float>; var offset: SIMD2<Float> }
    private final class DisplayedFrame: @unchecked Sendable {
        let frame: StereoFrame
        private let lock = NSLock()
        private var inFlight = 0
        private var retired = false
        init(_ frame: StereoFrame) { self.frame = frame }
        func beginUse() { lock.lock(); inFlight += 1; lock.unlock() }
        func endUse() {
            lock.lock(); inFlight -= 1
            let shouldRelease = retired && inFlight == 0
            lock.unlock()
            if shouldRelease { frame.lease.release() }
        }
        func retire() {
            lock.lock(); retired = true
            let shouldRelease = inFlight == 0
            lock.unlock()
            if shouldRelease { frame.lease.release() }
        }
    }
    private let pipeline: MTLRenderPipelineState?
    private let sampler: MTLSamplerState?
    private let commandQueue: MTLCommandQueue?
    private let frameLock = NSLock()
    private var pendingFrame: StereoFrame?
    private var displayedFrame: DisplayedFrame?
    public var onDrawableSizeChange: ((CGSize) -> Void)?

    public override init(frame: CGRect, device: MTLDevice?) {
        let metalDevice = device ?? MTLCreateSystemDefaultDevice()!
        let shader = """
        #include <metal_stdlib>
        using namespace metal;
        struct StereoVertexOut { float4 position [[position]]; float2 uv; };
        struct UVTransform { float2 scale; float2 offset; };
        vertex StereoVertexOut stereo_vertex(uint vertexID [[vertex_id]]) {
            const float2 positions[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
            const float2 uvs[3] = { float2(0.0, 1.0), float2(2.0, 1.0), float2(0.0, -1.0) };
            StereoVertexOut out; out.position = float4(positions[vertexID], 0.0, 1.0); out.uv = uvs[vertexID]; return out;
        }
        fragment float4 stereo_fragment(StereoVertexOut in [[stage_in]],
            texture2d<float> eyeTexture [[texture(0)]], sampler eyeSampler [[sampler(0)]],
            constant UVTransform &uv [[buffer(0)]]) {
            return eyeTexture.sample(eyeSampler, in.uv * uv.scale + uv.offset);
        }
        """
        let library = try? metalDevice.makeLibrary(source: shader, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library?.makeFunction(name: "stereo_vertex")
        descriptor.fragmentFunction = library?.makeFunction(name: "stereo_fragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm_srgb
        pipeline = try? metalDevice.makeRenderPipelineState(descriptor: descriptor)
        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.minFilter = .linear; samplerDescriptor.magFilter = .linear
        samplerDescriptor.sAddressMode = .clampToEdge; samplerDescriptor.tAddressMode = .clampToEdge
        sampler = metalDevice.makeSamplerState(descriptor: samplerDescriptor)
        commandQueue = metalDevice.makeCommandQueue()
        super.init(frame: frame, device: metalDevice)
        colorPixelFormat = .bgra8Unorm_srgb
        framebufferOnly = true
        preferredFramesPerSecond = 60
        isPaused = false
        enableSetNeedsDisplay = false
        delegate = self
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
    }
    public required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public func submit(_ frame: StereoFrame) {
        frameLock.lock(); let replaced = pendingFrame; pendingFrame = frame; frameLock.unlock()
        replaced?.lease.release()
    }
    public func clearFrames() {
        frameLock.lock()
        let pending = pendingFrame
        let displayed = displayedFrame
        pendingFrame = nil
        displayedFrame = nil
        frameLock.unlock()
        pending?.lease.release()
        displayed?.retire()
    }
    public override func layoutSubviews() { super.layoutSubviews(); onDrawableSizeChange?(drawableSize) }

    public func draw(in view: MTKView) {
        guard let drawable = currentDrawable, let pass = currentRenderPassDescriptor,
              let commandBuffer = commandQueue?.makeCommandBuffer(), let pipeline, let sampler else { return }
        frameLock.lock()
        if let pendingFrame {
            let previous = displayedFrame
            displayedFrame = DisplayedFrame(pendingFrame)
            self.pendingFrame = nil
            previous?.retire()
        }
        let displayed = displayedFrame
        displayed?.beginUse()
        let frame = displayed?.frame
        frameLock.unlock()

        if let frame, let readyEvent = frame.producerReadyEvent {
            // Encode the GPU dependency before opening a render encoder.
            commandBuffer.encodeWaitForEvent(readyEvent, value: frame.producerReadyValue)
        }
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
            displayed?.endUse()
            return
        }
        encoder.setRenderPipelineState(pipeline)
        let half = Double(drawable.texture.width) * 0.5
        let height = Double(drawable.texture.height)
        if let frame {
            encoder.setViewport(MTLViewport(originX: 0, originY: 0, width: half, height: height, znear: 0, zfar: 1))
            var uv = UVTransform(scale: frame.left.size, offset: frame.left.origin)
            encoder.setFragmentBytes(&uv, length: MemoryLayout<UVTransform>.stride, index: 0)
            encoder.setFragmentTexture(frame.left.texture, index: 0)
            encoder.setFragmentSamplerState(sampler, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.setViewport(MTLViewport(originX: half, originY: 0, width: half, height: height, znear: 0, zfar: 1))
            uv = UVTransform(scale: frame.right.size, offset: frame.right.origin)
            encoder.setFragmentBytes(&uv, length: MemoryLayout<UVTransform>.stride, index: 0)
            encoder.setFragmentTexture(frame.right.texture, index: 0)
            encoder.setFragmentSamplerState(sampler, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        encoder.endEncoding()
        commandBuffer.present(drawable)
        if let displayed { commandBuffer.addCompletedHandler { _ in displayed.endUse() } }
        commandBuffer.commit()
    }
    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { onDrawableSizeChange?(size) }
}
