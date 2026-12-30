import MetalPerformanceShaders
import RealityKit

// Soft light around bright windows and lamps in the evening.
struct Glow: PostProcessEffect, @unchecked Sendable {
    private var threshold: MPSImageThresholdToZero?
    private var blur: MPSImageGaussianBlur?
    private var sum: MPSImageAdd?

    private static let start: Float = 0.62
    private static let strength: Float = 0.45
    private static let radius: Float = 14

    mutating func prepare(for device: any MTLDevice) {
        threshold = MPSImageThresholdToZero(device: device, thresholdValue: Self.start, linearGrayColorTransform: nil)
        blur = MPSImageGaussianBlur(device: device, sigma: Self.radius)
        blur?.edgeMode = .clamp
        sum = MPSImageAdd(device: device)
        sum?.secondaryScale = Self.strength
    }

    // Screen textures are often read-only for kernels, so the work happens in a plain copy.
    mutating func postProcess(context: borrowing PostProcessEffectContext<any MTLCommandBuffer>) {
        let source = context.sourceColorTexture, target = context.targetColorTexture, buffer = context.commandBuffer
        let isPlain = source.pixelFormat == .bgra8Unorm_srgb || source.pixelFormat == .bgra8Unorm
        let shape = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: isPlain ? .bgra8Unorm : source.pixelFormat, width: source.width, height: source.height, mipmapped: false
        )
        shape.usage = [.shaderRead, .shaderWrite]
        shape.storageMode = .private
        let images = (0..<4).map { _ in MPSTemporaryImage(commandBuffer: buffer, textureDescriptor: shape) }
        defer { for image in images { image.readCount = 0 } }
        let (scene, bright, soft, result) = (images[0].texture, images[1].texture, images[2].texture, images[3].texture)

        Self.copy(source, to: scene, buffer)
        threshold?.encode(commandBuffer: buffer, sourceTexture: scene, destinationTexture: bright)
        blur?.encode(commandBuffer: buffer, sourceTexture: bright, destinationTexture: soft)
        sum?.encode(commandBuffer: buffer, primaryTexture: scene, secondaryTexture: soft, destinationTexture: result)
        Self.copy(result, to: target, buffer)
    }

    private static func copy(_ source: any MTLTexture, to target: any MTLTexture, _ buffer: any MTLCommandBuffer) {
        guard let encoder = buffer.makeBlitCommandEncoder() else { return }
        encoder.copy(from: source, to: target)
        encoder.endEncoding()
    }
}
