import CoreGraphics
import RealityKit
import UIKit

// Hazy chains on the horizon. Light and snow are looked up from a small picture, so the slopes are smooth and never brighter than the sky.
@MainActor
struct MountainModule {
    let layer: Int
    private static let columns = 1_080
    private static let starts: [Float] = [1_150, 1_600, 2_150], heights: [Float] = [95, 250, 470]

    private var rows: Int { layer == 0 ? 10 : 30 }

    private nonisolated static func hash(_ x: Int, _ y: Int, _ seed: Int) -> Float {
        var value = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263 &+ seed &* 974_634_777)
        value = (value ^ (value >> 13)) &* 1_274_126_177
        return Float((value ^ (value >> 16)) & 0xFFFF) / 65_535
    }

    // Repeats after `period` steps in x, so the ring closes.
    private nonisolated static func noise(_ x: Float, _ y: Float, period: Int, seed: Int) -> Float {
        let (ix, iy) = (Int(x.rounded(.down)), Int(y.rounded(.down))), fx = x - Float(ix), fy = y - Float(iy)
        let (sx, sy) = (fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)), a = ix % period, b = (ix + 1) % period
        let low = hash(a, iy, seed) + (hash(b, iy, seed) - hash(a, iy, seed)) * sx
        let high = hash(a, iy + 1, seed) + (hash(b, iy + 1, seed) - hash(a, iy + 1, seed)) * sx
        return low + (high - low) * sy
    }

    func mesh() throws -> MeshResource {
        let columns = Self.columns, rows = rows, start = Self.starts[layer], tall = Self.heights[layer]
        var heights = [[Float]](repeating: [Float](repeating: 0, count: columns), count: rows + 1)
        for row in 0...rows {
            let share = Float(row) / Float(rows)
            for column in 0..<columns {
                let around = Float(column) / Float(columns)
                var sum: Float = 0, weight: Float = 0.55
                for octave in 0..<7 {
                    let period = (9 + layer * 2) << octave
                    let value = Self.noise(around * Float(period), share * Float(1 << octave) * 1.6, period: period, seed: layer * 17 + octave)
                    sum += (1 - abs(2 * value - 1)) * weight
                    weight *= 0.53
                }
                let north = 0.62 + 0.38 * cos(around * 2 * .pi)
                heights[row][column] = tall * north * (0.25 + 0.8 * sum * sum) * pow(share, 1.15)
            }
        }
        let light = normalize(Vector(-0.62, 0.5, 0.42))
        func position(_ row: Int, _ column: Int) -> Vector {
            let angle = Float(column) / Float(columns) * 2 * .pi, radius = start + Float(row) / Float(rows) * 420
            return Vector(sin(angle) * radius, heights[row][column % columns] - 12, -cos(angle) * radius)
        }
        var positions: [Vector] = [], uvs: [SIMD2<Float>] = [], indices: [UInt32] = []
        for row in 0...rows {
            for column in 0...columns {
                let point = position(row, column)
                let dx = position(row, (column + 1) % columns) - position(row, (column + columns - 1) % columns)
                let dz = position(min(row + 1, rows), column) - position(max(row - 1, 0), column)
                let normal = normalize(cross(dx, dz)), lit = min(max(dot(normalize(normal * Vector(1, 0.42, 1)), light) * 1.25 + 0.30, 0.02), 0.98)
                let jag = Self.noise(Float(column) * 0.35, Float(row) * 0.8, period: 1 << 20, seed: 91) * 60
                let snow = simd_smoothstep(Float(150), 215, point.y + jag - max(0, 0.86 - normal.y) * 330)
                positions.append(point)
                uvs.append(SIMD2(lit, min(max(snow, 0.02), 0.98)))
            }
        }
        let stride = UInt32(columns + 1)
        for row in 0..<UInt32(rows) {
            for column in 0..<UInt32(columns) {
                let a = row * stride + column
                indices += [a, a + 1, a + 1 + stride, a, a + 1 + stride, a + stride]
            }
        }
        var descriptor = MeshDescriptor()
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(uvs)
        descriptor.primitives = .triangles(indices)
        return try MeshResource.generate(from: [descriptor])
    }

    func material(isEvening: Bool) -> UnlitMaterial {
        let far = CGFloat(layer) * 0.10
        let haze = isEvening ? SceneColors.eveningHaze : SceneColors.dayHaze
        let tones = isEvening
            ? [UIColor(red: 0.08, green: 0.12, blue: 0.22, alpha: 1), UIColor(red: 0.17, green: 0.23, blue: 0.36, alpha: 1), UIColor(red: 0.27, green: 0.36, blue: 0.54, alpha: 1), UIColor(red: 0.55, green: 0.55, blue: 0.66, alpha: 1)]
            : [UIColor(red: 0.13, green: 0.21, blue: 0.32, alpha: 1), UIColor(red: 0.45, green: 0.49, blue: 0.46, alpha: 1), UIColor(red: 0.42, green: 0.56, blue: 0.76, alpha: 1), UIColor(red: 1, green: 0.99, blue: 0.96, alpha: 1)]
        let mixed = tones.map { $0.mixed(with: haze, far) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32), format: format).image { context in
            for row in 0..<32 {
                for column in 0..<32 {
                    let lit = CGFloat(column) / 31, snow = 1 - CGFloat(row) / 31
                    mixed[0].mixed(with: mixed[1], lit).mixed(with: mixed[2].mixed(with: mixed[3], lit), snow).setFill()
                    context.fill(CGRect(x: column, y: row, width: 1, height: 1))
                }
            }
        }
        var material = UnlitMaterial(color: haze)
        if let picture = image.cgImage, let texture = try? TextureResource(image: picture, options: .init(semantic: .color)) {
            material.color = .init(tint: .white, texture: .init(texture))
        }
        return material
    }
}
