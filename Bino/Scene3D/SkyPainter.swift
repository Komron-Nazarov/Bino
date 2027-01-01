import CoreGraphics
import Metal
import simd

// Draws the sky around the scene in linear light, much brighter than white near the sun. The same picture lights everything.
actor SkyPainter {
    private let queue: any MTLCommandQueue
    private let pipeline: any MTLComputePipelineState
    private static let width = 1_024, height = 512

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: Self.shader, options: nil), let kernel = library.makeFunction(name: "sky"),
              let pipeline = try? device.makeComputePipelineState(function: kernel) else { return nil }
        self.queue = queue
        self.pipeline = pipeline
    }

    // Unit vector towards the sun; ground is the linear colour below the horizon.
    func paint(sun: SIMD3<Float>, ground: SIMD3<Float>, clouds: Float, hasCity: Bool = false) async -> CGImage? {
        let bytes = Self.width * Self.height * 8
        guard let pixels = queue.device.makeBuffer(length: bytes, options: .storageModeShared), let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeComputeCommandEncoder() else { return nil }
        var values = (SIMD4(sun, clouds), SIMD4(ground, hasCity ? 1 : 0), SIMD2(UInt32(Self.width), UInt32(Self.height)))
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(pixels, offset: 0, index: 0)
        encoder.setBytes(&values, length: MemoryLayout.size(ofValue: values), index: 1)
        encoder.dispatchThreads(
            MTLSize(width: Self.width, height: Self.height, depth: 1),
            threadsPerThreadgroup: MTLSize(width: pipeline.threadExecutionWidth, height: 4, depth: 1)
        )
        encoder.endEncoding()
        buffer.commit()
        await buffer.completed()
        guard buffer.status == .completed, let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB),
              let provider = CGDataProvider(data: Data(bytes: pixels.contents(), count: bytes) as CFData) else { return nil }
        let info = CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder16Little.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue
        return CGImage(
            width: Self.width, height: Self.height, bitsPerComponent: 16, bitsPerPixel: 64, bytesPerRow: Self.width * 8, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;

    struct Settings { float4 sun; float4 ground; uint2 size; };

    static float hash(float3 p) {
        p = fract(p * 0.3183099 + 0.1);
        p *= 17.0;
        return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
    }

    static float noise(float3 x) {
        float3 i = floor(x), f = fract(x);
        f = f * f * (3 - 2 * f);
        return mix(
            mix(mix(hash(i), hash(i + float3(1, 0, 0)), f.x), mix(hash(i + float3(0, 1, 0)), hash(i + float3(1, 1, 0)), f.x), f.y),
            mix(mix(hash(i + float3(0, 0, 1)), hash(i + float3(1, 0, 1)), f.x), mix(hash(i + float3(0, 1, 1)), hash(i + float3(1, 1, 1)), f.x), f.y), f.z);
    }

    static float fbm(float3 p) {
        float sum = 0, weight = 0.5;
        for (int i = 0; i < 6; i++) { sum += noise(p) * weight; p = p * 2.03 + 7.1; weight *= 0.5; }
        return sum;
    }

    static float cover(float2 p, float amount) {
        float shape = fbm(float3(p * 0.55, 3.0)) * 0.7 + fbm(float3(p * 1.7, 9.0)) * 0.42;
        return smoothstep(0.62 - amount * 0.32, 0.86 - amount * 0.24, shape);
    }

    kernel void sky(device half4 *pixels [[buffer(0)]], constant Settings &s [[buffer(1)]], uint2 id [[thread_position_in_grid]]) {
        float azimuth = (id.x + 0.5) / s.size.x * 2 * M_PI_F, elevation = (0.5 - (id.y + 0.5) / s.size.y) * M_PI_F;
        float3 dir = float3(sin(azimuth) * cos(elevation), sin(elevation), -cos(azimuth) * cos(elevation));
        float3 sun = s.sun.xyz;
        float day = smoothstep(-0.10, 0.22, sun.y), dusk = exp(-pow((sun.y + 0.01) / 0.17, 2.0));
        float toSun = max(dot(dir, sun), 0.0), up = max(dir.y, 0.0);
        float side = 0.5 + 0.5 * dot(normalize(dir.xz + 1e-4), normalize(sun.xz + 1e-4));

        float3 zenith = mix(float3(0.010, 0.016, 0.040), float3(0.09, 0.26, 0.62), day);
        float3 horizon = mix(float3(0.040, 0.044, 0.075), float3(0.66, 0.76, 0.86), day);
        zenith = mix(zenith, float3(0.040, 0.125, 0.31), dusk * 0.9);
        horizon = mix(horizon, mix(float3(0.17, 0.26, 0.44), float3(1.0, 0.50, 0.28), side * side), dusk * 0.92);
        float3 color = mix(horizon, zenith, 1 - exp(-up * mix(4.2, 5.5, dusk)));

        float3 warm = mix(float3(1.0, 0.42, 0.14), float3(1.0, 0.88, 0.70), smoothstep(0.0, 0.45, sun.y));
        float shown = smoothstep(-0.12, 0.02, sun.y);
        float open = 1 - smoothstep(0.7, 1.4, s.sun.w) * 0.92;
        color += warm * shown * open * (pow(toSun, 6.0) * 0.16 + pow(toSun, 60.0) * 0.45);

        // Stars come out when the sun is well below the horizon.
        float dark = 1 - smoothstep(-0.32, -0.12, sun.y);
        float3 cell = floor(dir * 170);
        float star = step(0.9975, hash(cell)) * smoothstep(0.42, 0.1, length(fract(dir * 170) - 0.5));
        color += star * dark * smoothstep(0.02, 0.3, dir.y) * 0.5;

        float disc = smoothstep(0.99982, 0.99992, toSun) * shown;
        if (dir.y > 0.01) {
            float2 plane = dir.xz / (dir.y + 0.16) * 1.15;
            float amount = cover(plane, s.sun.w), toward = cover(plane + sun.xz * 0.16, s.sun.w);
            float lit = clamp(1 - toward * 0.72, 0.0, 1.0);
            float3 grey = float3(dot(horizon, float3(0.3, 0.5, 0.2)));
            float3 shade = mix(zenith * 1.25 + horizon * 0.42, horizon * 0.8, dusk);
            shade = mix(grey * 0.9, shade, open);
            float3 cloud = shade * mix(0.42, 0.75, open) + warm * open * lit * mix(0.035, 0.62, max(day, dusk * 0.62)) * (1 + pow(toSun, 8.0) * 0.9);
            float mask = amount * smoothstep(0.015, 0.16, dir.y) * mix(1.0, 0.9, open);
            color = mix(color, cloud, mask);
            disc *= (1 - mask) * step(0.5, open);
        }
        color += warm * disc * 30;

        // Houses across the street, only for mirrors in windows.
        if (s.ground.w > 0) {
            float turn = azimuth / (2 * M_PI_F) * 96, block = floor(turn);
            float tall = 0.03 + 0.15 * hash(float3(block, 3, 7)) * (0.5 + 0.5 * hash(float3(floor(block / 5), 1, 4)));
            if (elevation < tall) {
                float3 wall = horizon * mix(mix(0.16, 0.42, hash(float3(block, 8, 2))), mix(0.50, 0.78, hash(float3(block, 8, 2))), day);
                float2 pane = float2(fract(turn) * 5, elevation * 62);
                float window = step(0.25, fract(pane.x)) * step(0.4, fract(pane.y));
                float lamp = step(0.62, hash(float3(block * 5 + floor(pane.x), floor(pane.y), 5))) * (1 - day);
                wall = mix(wall, mix(zenith * 0.6, float3(1.0, 0.58, 0.24) * 0.9, lamp), window * 0.85);
                color = mix(wall, horizon, 0.18);
            }
        }
        float3 ground = s.ground.rgb * mix(0.05, 0.85, day) + horizon * 0.10;
        // Seen from above, windows mirror pale streets and haze, not a black floor.
        if (s.ground.w > 0) ground = mix(ground, mix(horizon, zenith, 0.3) * mix(0.55, 0.92, day), 0.85 * smoothstep(-0.9, -0.05, dir.y));
        // From a hundredth floor the land ends below eye level, and haze has to fill the gap.
        else ground = mix(horizon, ground, smoothstep(-0.07, -0.22, dir.y));
        color = mix(color, ground, smoothstep(0.004, -0.02, dir.y));
        pixels[id.y * s.size.x + id.x] = half4(half3(color), 1);
    }
    """
}
