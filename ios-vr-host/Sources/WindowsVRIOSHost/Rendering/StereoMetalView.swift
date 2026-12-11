import Metal
import MetalKit
import UIKit

/// Minimal side-by-side stereo presenter. No lens distortion or reprojection.
public final class StereoMetalView: MTKView, MTKViewDelegate {
    private let pipeline: MTLRenderPipelineState?
    private let sampler: MTLSamplerState?
    private let commandQueue: MTLCommandQueue?
    private let frameLock = NSLock()
    private var leftEyeTexture: MTLTexture?
    private var rightEyeTexture: MTLTexture?

    public override init(frame: CGRect, device: MTLDevice?) {
        let metalDevice = device ?? MTLCreateSystemDefaultDevice()!
        let shader = """
        #include <metal_stdlib>
        using namespace metal;
        struct StereoVertexOut { float4 position [[position]]; float2 uv; };
        vertex StereoVertexOut stereo_vertex(uint vertexID [[vertex_id]]) {
            const float2 positions[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
            const float2 uvs[3] = { float2(0.0, 1.0), float2(2.0, 1.0), float2(0.0, -1.0) };
            StereoVertexOut out;
            out.position = float4(positions[vertexID], 0.0, 1.0);
            out.uv = uvs[vertexID];
            return out;
        }
        fragment float4 stereo_fragment(StereoVertexOut in [[stage_in]],
                                        texture2d<float> eyeTexture [[texture(0)]],
                                        sampler eyeSampler [[sampler(0)]]) {
            return eyeTexture.sample(eyeSampler, in.uv);
        }
        """
        let library = try? metalDevice.makeLibrary(source: shader, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library?.makeFunction(name: "stereo_vertex")
        descriptor.fragmentFunction = library?.makeFunction(name: "stereo_fragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try? metalDevice.makeRenderPipelineState(descriptor: descriptor)

        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.minFilter = .linear
        samplerDescriptor.magFilter = .linear
        samplerDescriptor.sAddressMode = .clampToEdge
        samplerDescriptor.tAddressMode = .clampToEdge
        sampler = metalDevice.makeSamplerState(descriptor: samplerDescriptor)
        commandQueue = metalDevice.makeCommandQueue()

        super.init(frame: frame, device: metalDevice)
        colorPixelFormat = .bgra8Unorm
        framebufferOnly = true
        preferredFramesPerSecond = 60
        isPaused = false
        enableSetNeedsDisplay = false
        delegate = self
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
    }

    public required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Textures must belong to this view's Metal device and contain one eye each.
    public func submit(left: MTLTexture, right: MTLTexture) {
        frameLock.lock()
        leftEyeTexture = left
        rightEyeTexture = right
        frameLock.unlock()
    }

    public func clearFrames() {
        frameLock.lock()
        leftEyeTexture = nil
        rightEyeTexture = nil
        frameLock.unlock()
    }

    public func draw(in view: MTKView) {
        guard let drawable = currentDrawable,
              let pass = currentRenderPassDescriptor,
              let commandBuffer = commandQueue?.makeCommandBuffer(),
              let pipeline,
              let sampler,
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }

        frameLock.lock()
        let left = leftEyeTexture
        let right = rightEyeTexture
        frameLock.unlock()

        encoder.setRenderPipelineState(pipeline)
        let halfWidth = Double(drawable.texture.width) * 0.5
        let fullHeight = Double(drawable.texture.height)
        if let left {
            encoder.setViewport(MTLViewport(originX: 0, originY: 0, width: halfWidth, height: fullHeight, znear: 0, zfar: 1))
            encoder.setFragmentTexture(left, index: 0)
            encoder.setFragmentSamplerState(sampler, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        if let right {
            encoder.setViewport(MTLViewport(originX: halfWidth, originY: 0, width: halfWidth, height: fullHeight, znear: 0, zfar: 1))
            encoder.setFragmentTexture(right, index: 0)
            encoder.setFragmentSamplerState(sampler, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
}
