import Metal
import MetalPerformanceShaders

// Bright parts go to a small float texture, get blurred and are added back while drawing to the screen.
// Phones, simulators and wide colour screens use different pixel formats, so only the shaders touch the screen textures.
final class GlowPass {
    static let workFormat = MTLPixelFormat.rgba16Float
    static let scale = 4

    private static let start: Float = 0.62
    private static let strength: Float = 0.45
    private static let radius: Float = 14

    private let device: any MTLDevice
    private let library: any MTLLibrary
    private let bright: any MTLRenderPipelineState
    private let blur: MPSImageGaussianBlur
    private var work: (small: any MTLTexture, soft: any MTLTexture)?
    private var screens: [MTLPixelFormat: any MTLRenderPipelineState] = [:]

    init?(device: any MTLDevice) {
        guard MPSSupportsMTLDevice(device), let library = try? device.makeLibrary(source: Self.shaders, options: nil),
              let bright = Self.pipeline(device, library, "bright", format: Self.workFormat) else { return nil }
        self.device = device
        self.library = library
        self.bright = bright
        blur = MPSImageGaussianBlur(device: device, sigma: Self.radius / Float(Self.scale))
        blur.edgeMode = .clamp
    }

    // Whether the texture holds linear light; the rest is already encoded for the screen.
    static func isLinear(_ format: MTLPixelFormat) -> Bool? {
        switch format {
        case .bgra8Unorm, .rgba8Unorm, .bgr10_xr, .bgra10_xr, .rgb10a2Unorm, .bgr10a2Unorm: false
        case .bgra8Unorm_srgb, .rgba8Unorm_srgb, .bgr10_xr_srgb, .bgra10_xr_srgb, .rg11b10Float, .rgba16Float: true
        default: nil
        }
    }

    static func canDraw(from source: any MTLTexture, to target: any MTLTexture) -> Bool {
        isLinear(source.pixelFormat) != nil && isLinear(target.pixelFormat) != nil
            && source.textureType == .type2D && target.textureType == .type2D
            && source.usage.contains(.shaderRead) && target.usage.contains(.renderTarget)
            && source.width >= scale && source.height >= scale
    }

    // False means that nothing was encoded.
    func encode(from source: any MTLTexture, to target: any MTLTexture, in buffer: any MTLCommandBuffer) -> Bool {
        guard Self.canDraw(from: source, to: target), let screen = screen(target.pixelFormat),
              let sourceLinear = Self.isLinear(source.pixelFormat), let targetLinear = Self.isLinear(target.pixelFormat) else { return false }
        guard let (small, soft) = workTextures(width: source.width / Self.scale, height: source.height / Self.scale) else { return false }

        var settings = SIMD4<Float>(Self.start, Self.strength, sourceLinear ? 1 : 0, targetLinear ? 1 : 0)
        guard Self.draw(bright, [source], to: small, &settings, buffer) else { return false }
        blur.encode(commandBuffer: buffer, sourceTexture: small, destinationTexture: soft)
        return Self.draw(screen, [source, soft], to: target, &settings, buffer)
    }

    // Kept between frames; the simulator cannot draw into temporary images.
    private func workTextures(width: Int, height: Int) -> (small: any MTLTexture, soft: any MTLTexture)? {
        if let work, work.small.width == width, work.small.height == height { return work }
        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.workFormat, width: width, height: height, mipmapped: false)
        shape.usage = [.shaderRead, .shaderWrite, .renderTarget]
        shape.storageMode = .private
        guard let small = device.makeTexture(descriptor: shape), let soft = device.makeTexture(descriptor: shape) else { return nil }
        work = (small, soft)
        return work
    }

    // A blit cannot convert, so it only runs between matching textures.
    @discardableResult
    static func copy(_ source: any MTLTexture, to target: any MTLTexture, in buffer: any MTLCommandBuffer) -> Bool {
        guard source.pixelFormat == target.pixelFormat, source.width == target.width, source.height == target.height,
              source.textureType == target.textureType, source.sampleCount == target.sampleCount, source.arrayLength == target.arrayLength,
              source.mipmapLevelCount == target.mipmapLevelCount, !source.isFramebufferOnly, !target.isFramebufferOnly,
              let encoder = buffer.makeBlitCommandEncoder() else { return false }
        encoder.copy(from: source, to: target)
        encoder.endEncoding()
        return true
    }

    private func screen(_ format: MTLPixelFormat) -> (any MTLRenderPipelineState)? {
        if let known = screens[format] { return known }
        screens[format] = Self.pipeline(device, library, "screen", format: format)
        return screens[format]
    }

    private static func pipeline(
        _ device: any MTLDevice, _ library: any MTLLibrary, _ fragment: String, format: MTLPixelFormat
    ) -> (any MTLRenderPipelineState)? {
        let shape = MTLRenderPipelineDescriptor()
        shape.vertexFunction = library.makeFunction(name: "cover")
        shape.fragmentFunction = library.makeFunction(name: fragment)
        shape.colorAttachments[0].pixelFormat = format
        return try? device.makeRenderPipelineState(descriptor: shape)
    }

    private static func draw(
        _ pipeline: any MTLRenderPipelineState, _ sources: [any MTLTexture], to target: any MTLTexture,
        _ settings: inout SIMD4<Float>, _ buffer: any MTLCommandBuffer
    ) -> Bool {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return false }
        encoder.setRenderPipelineState(pipeline)
        for (index, source) in sources.enumerated() { encoder.setFragmentTexture(source, index: index) }
        encoder.setFragmentBytes(&settings, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        return true
    }

    private static let shaders = """
    #include <metal_stdlib>
    using namespace metal;

    struct Corner { float4 position [[position]]; float2 uv; };

    vertex Corner cover(uint id [[vertex_id]]) {
        float2 uv = float2((id << 1) & 2, id & 2);
        return { float4(uv.x * 2 - 1, 1 - uv.y * 2, 0, 1), uv };
    }

    constexpr sampler smooth(filter::linear, address::clamp_to_edge);

    static float3 encoded(float3 c, float linear) {
        return linear > 0.5 ? sign(c) * select(1.055 * pow(abs(c), 1 / 2.4) - 0.055, abs(c) * 12.92, abs(c) <= 0.0031308) : c;
    }

    static float3 decoded(float3 c, float linear) {
        return linear > 0.5 ? sign(c) * select(pow((abs(c) + 0.055) / 1.055, 2.4), abs(c) / 12.92, abs(c) <= 0.04045) : c;
    }

    fragment float4 bright(Corner in [[stage_in]], texture2d<float> scene [[texture(0)]], constant float4 &settings [[buffer(0)]]) {
        float2 step = 1 / float2(scene.get_width(), scene.get_height());
        float3 sum = 0;
        for (int i = 0; i < 4; i++) {
            float2 shift = float2(i & 1 ? 1 : -1, i & 2 ? 1 : -1) * step;
            float3 c = encoded(scene.sample(smooth, in.uv + shift).rgb, settings.z);
            float level = dot(c, float3(0.2126, 0.7152, 0.0722));
            sum += min(c, 1.5) * smoothstep(settings.x, settings.x + 0.2, level);
        }
        return float4(sum / 4, 1);
    }

    fragment float4 screen(
        Corner in [[stage_in]], texture2d<float> scene [[texture(0)]], texture2d<float> soft [[texture(1)]], constant float4 &settings [[buffer(0)]]
    ) {
        float4 c = scene.sample(smooth, in.uv);
        float3 light = encoded(c.rgb, settings.z) + soft.sample(smooth, in.uv).rgb * settings.y;
        return float4(decoded(light, settings.w), c.a);
    }
    """
}
