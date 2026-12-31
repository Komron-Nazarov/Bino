import Metal
import simd

// Lookup table with the look of the picture: soft contrast, warm lights, slightly green shadows.
enum ColorGrade {
    private static let size = 32

    static func texture(device: any MTLDevice) -> (any MTLTexture)? {
        let shape = MTLTextureDescriptor()
        shape.textureType = .type3D
        shape.pixelFormat = .rgba8Unorm
        (shape.width, shape.height, shape.depth) = (size, size, size)
        shape.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: shape) else { return nil }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(size * size * size * 4)
        for blue in 0..<size {
            for green in 0..<size {
                for red in 0..<size {
                    let color = grade(SIMD3(Float(red), Float(green), Float(blue)) / Float(size - 1)) * 255
                    bytes += [UInt8(color.x.rounded()), UInt8(color.y.rounded()), UInt8(color.z.rounded()), 255]
                }
            }
        }
        texture.replace(
            region: MTLRegionMake3D(0, 0, 0, size, size, size), mipmapLevel: 0, slice: 0, withBytes: bytes,
            bytesPerRow: size * 4, bytesPerImage: size * size * 4
        )
        return texture
    }

    static func grade(_ color: SIMD3<Float>) -> SIMD3<Float> {
        // S curve around the middle.
        let curve = color * color * (3 - 2 * color)
        var c = simd_mix(color, curve, SIMD3(repeating: 0.2))
        let light = simd_dot(c, SIMD3(0.2126, 0.7152, 0.0722))
        c = SIMD3(repeating: light) + (c - light) * (1.12 - 0.10 * light)
        let bright = simd_smoothstep(0.35, 0.95, light), dark = 1 - simd_smoothstep(0, 0.45, light)
        c *= SIMD3(1 + 0.025 * bright, 1 + 0.004 * bright, 1 - 0.045 * bright)
        c += SIMD3(0.002, 0.007, 0.004) * dark
        return simd_clamp(c, SIMD3(repeating: 0), SIMD3(repeating: 1))
    }
}
