import Metal
import MetalPerformanceShaders
import simd

// All screen effects in one chain: small textures first, a single pass to the screen at the end.
// Phones, simulators and wide colour screens use different pixel formats, so only the shaders touch the screen textures.
final class PostChain {
    static let scale = 4

    private static let glowRadius: Float = 14

    // Same layout as in PostShaders.
    struct Settings {
        var cameraToWorld = matrix_identity_float4x4
        // 1 / horizontal scale, 1 / vertical scale, then the two numbers that turn depth into metres.
        var lens = SIMD4<Float>()
        var sun = SIMD4<Float>()
        var sky = SIMD4<Float>()
        // Wetness, time, ambient occlusion, contact shadows.
        var ground = SIMD4<Float>()
        // Start, strength, whether the source and the target are linear.
        var glow = SIMD4<Float>()
        // Edge smoothing, rain, whether the camera is in a room.
        var look = SIMD4<Float>()
        var roads = SIMD4<Float>()
        var haze = SIMD4<Float>()
        // The w component is the strength of the rays.
        var sunHaze = SIMD4<Float>()
        // Colour grading, vignette, distance of the sharp place, blur of the rest.
        var look2 = SIMD4<Float>()
        // Place of the sun on the screen.
        var sunPlace = SIMD4<Float>()
        // Lying snow, falling snow.
        var weather = SIMD4<Float>()
        var pane = SIMD4<Float>()
    }

    private struct Work {
        let distance, shade, softShade, mirror, bright, glow, small, wide, rays, half, soft: any MTLTexture
        let width, height: Int
    }

    private let device: any MTLDevice
    private let library: any MTLLibrary
    private let blur: MPSImageGaussianBlur
    private var pipelines: [String: any MTLRenderPipelineState] = [:]
    private var work: Work?
    private let lookup: any MTLTexture

    init?(device: any MTLDevice) {
        guard MPSSupportsMTLDevice(device), let library = try? device.makeLibrary(source: PostShaders.source, options: nil) else { return nil }
        self.device = device
        self.library = library
        guard let lookup = ColorGrade.texture(device: device) else { return nil }
        self.lookup = lookup
        blur = MPSImageGaussianBlur(device: device, sigma: Self.glowRadius / Float(Self.scale))
        blur.edgeMode = .clamp
        // Everything is compiled at the start, so the first rain or evening does not stop the picture.
        let passes: [(String, MTLPixelFormat)] = [
            ("distance", .r32Float), ("shade", .rg8Unorm), ("softShade", .rg8Unorm), ("rays", .rg8Unorm), ("mirror", .rgba16Float),
            ("bright", .rgba16Float), ("shrink", .rgba16Float), ("shrinkScene", .rgba16Float)
        ]
        guard passes.allSatisfy({ pipeline($0.0, $0.1) != nil }) else { return nil }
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

    private static func canRead(depth: any MTLTexture) -> Bool {
        depth.textureType == .type2D && depth.usage.contains(.shaderRead) && [.depth32Float, .depth32Float_stencil8, .depth16Unorm].contains(depth.pixelFormat)
    }

    // False means that nothing was encoded.
    func encode(
        from source: any MTLTexture, depth: any MTLTexture, to target: any MTLTexture, projection: float4x4, time: Float,
        frame: EffectFrame, photo: PhotoRequest? = nil, in buffer: any MTLCommandBuffer
    ) -> Bool {
        guard Self.canDraw(from: source, to: target), let sourceLinear = Self.isLinear(source.pixelFormat),
              let targetLinear = Self.isLinear(target.pixelFormat), pipeline("screen", target.pixelFormat) != nil,
              let work = textures(width: source.width, height: source.height) else { return false }
        let features = frame.features, hasDepth = Self.canRead(depth: depth) && !features.isDisjoint(with: GraphicsFeatures.depth)
        let shades = hasDepth && !features.isDisjoint(with: [.shading, .contactShadows])
        let mirrors = hasDepth && features.contains(.reflections) && frame.wetness > 0 && !frame.isInside
        let glows = features.contains(.glow) && frame.isEvening

        var settings = Settings()
        settings.cameraToWorld = frame.cameraToWorld
        settings.lens = SIMD4(1 / projection[0][0], 1 / projection[1][1], projection[2][2], projection[3][2])
        settings.sun = frame.sun
        settings.sky = SIMD4(frame.sky, 1)
        settings.ground = SIMD4(
            mirrors ? frame.wetness : 0, time, shades && features.contains(.shading) ? (frame.isInside ? 0.38 : 1) : 0,
            shades && features.contains(.contactShadows) && !frame.isInside ? min(frame.sun.w, 1) : 0
        )
        settings.glow = SIMD4(0.5, glows ? 1.25 : 0, sourceLinear ? 1 : 0, targetLinear ? 1 : 0)

        settings.roads = frame.roads
        settings.haze = features.contains(.haze) && hasDepth ? frame.haze : .zero
        let toSun = (frame.cameraToWorld.transpose * SIMD4(frame.sun.x, frame.sun.y, frame.sun.z, 0))
        // Rays fade out as the sun leaves the view.
        let facing = min(max((-toSun.z - 0.35) / 0.4, 0), 1)
        let rays = features.contains(.sunRays) && hasDepth ? facing * frame.sunHaze.w : 0
        settings.sunHaze = SIMD4(frame.sunHaze.x, frame.sunHaze.y, frame.sunHaze.z, rays)
        if rays > 0 {
            settings.sunPlace = SIMD4(
                toSun.x / -toSun.z * projection[0][0] * 0.5 + 0.5, 0.5 - toSun.y / -toSun.z * projection[1][1] * 0.5, 0, 0
            )
        }
        settings.look = SIMD4(features.contains(.smoothEdges) ? 1 : 0, frame.rain, frame.isInside ? 1 : 0, 0)

        settings.weather = SIMD4(hasDepth ? frame.snow.x : 0, frame.snow.y, 0, 0)
        settings.pane = hasDepth ? frame.pane : .zero

        let focus = features.contains(.depthOfField) && hasDepth ? frame.focus : .zero
        settings.look2 = SIMD4(features.contains(.grading) ? 1 : 0, features.contains(.vignette) ? 1 : 0, focus.x, focus.y)
        if focus.y > 0 {
            draw("shrinkScene", [source], to: work.half, &settings, buffer)
            blur.encode(commandBuffer: buffer, sourceTexture: work.half, destinationTexture: work.soft)
        }

        if hasDepth { draw("distance", [depth], to: work.distance, &settings, buffer) }
        if shades {
            draw("shade", [work.distance], to: work.shade, &settings, buffer)
            draw("softShade", [work.distance, work.shade], to: work.softShade, &settings, buffer)
        }
        if mirrors { draw("mirror", [work.distance, source], to: work.mirror, &settings, buffer) }
        if rays > 0 { draw("rays", [work.distance], to: work.rays, &settings, buffer) }
        if glows {
            draw("bright", [source], to: work.bright, &settings, buffer)
            blur.encode(commandBuffer: buffer, sourceTexture: work.bright, destinationTexture: work.glow)
            draw("shrink", [work.glow], to: work.small, &settings, buffer)
            blur.encode(commandBuffer: buffer, sourceTexture: work.small, destinationTexture: work.wide)
        }
        let pass = hasDepth ? "screen" : "flatScreen"
        let parts = [source, work.distance, work.softShade, work.mirror, work.glow, depth, work.wide, work.rays, work.soft, lookup]
        if let answer = photo?.take() {
            var copy = settings
            copy.glow.w = 0
            if let print = PhotoRequest.texture(like: source, device: device), draw(pass, parts, to: print, &copy, buffer) {
                // Nobody writes into the picture after this pass.
                nonisolated(unsafe) let finished = print
                buffer.addCompletedHandler { _ in answer(PhotoRequest.image(finished)) }
            } else {
                answer(nil)
            }
        }
        return draw(pass, parts, to: target, &settings, buffer)
    }

    // Kept between frames; the simulator cannot draw into temporary images.
    private func textures(width: Int, height: Int) -> Work? {
        if let work, work.width == width, work.height == height { return work }
        func make(_ format: MTLPixelFormat, _ scale: Int) -> (any MTLTexture)? {
            let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width / scale, height: height / scale, mipmapped: false)
            shape.usage = format == .rgba16Float ? [.shaderRead, .shaderWrite, .renderTarget] : [.shaderRead, .renderTarget]
            shape.storageMode = .private
            return device.makeTexture(descriptor: shape)
        }
        guard let distance = make(.r32Float, 2), let shade = make(.rg8Unorm, 2), let softShade = make(.rg8Unorm, 2),
              let mirror = make(.rgba16Float, 2), let bright = make(.rgba16Float, Self.scale), let glow = make(.rgba16Float, Self.scale),
              let small = make(.rgba16Float, Self.scale * 4), let wide = make(.rgba16Float, Self.scale * 4),
              let rays = make(.rg8Unorm, Self.scale),
              let half = make(.rgba16Float, 2), let soft = make(.rgba16Float, 2) else { return nil }
        work = Work(
            distance: distance, shade: shade, softShade: softShade, mirror: mirror, bright: bright, glow: glow,
            small: small, wide: wide, rays: rays, half: half, soft: soft, width: width, height: height
        )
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

    private func pipeline(_ fragment: String, _ format: MTLPixelFormat) -> (any MTLRenderPipelineState)? {
        let key = "\(fragment) \(format.rawValue)"
        if let known = pipelines[key] { return known }
        let shape = MTLRenderPipelineDescriptor()
        shape.vertexFunction = library.makeFunction(name: "cover")
        shape.fragmentFunction = library.makeFunction(name: fragment)
        shape.colorAttachments[0].pixelFormat = format
        pipelines[key] = try? device.makeRenderPipelineState(descriptor: shape)
        return pipelines[key]
    }

    @discardableResult
    private func draw(
        _ fragment: String, _ sources: [any MTLTexture], to target: any MTLTexture, _ settings: inout Settings, _ buffer: any MTLCommandBuffer
    ) -> Bool {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let pipeline = pipeline(fragment, target.pixelFormat), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return false }
        encoder.setRenderPipelineState(pipeline)
        for (index, source) in sources.enumerated() { encoder.setFragmentTexture(source, index: index) }
        encoder.setFragmentBytes(&settings, length: MemoryLayout<Settings>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        return true
    }
}
