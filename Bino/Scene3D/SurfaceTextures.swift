import Accelerate
import CoreGraphics
import Foundation

enum SurfaceKind: String, CaseIterable, Sendable {
    case plaster, brick, stone, wood, metal, ceramic, concrete, asphalt, grass, leaves, rust, flagstone, soil, fabric, parquet, linen, veneer, limestone, clinker, pavers, herringbone, tiles, bark

    // Patterns with thin joints need the detail, the rest is soft noise.
    var pixels: Int {
        switch self {
        case .brick, .stone, .wood, .ceramic: 1_024
        default: 512
        }
    }

    // The rest is drawn in code.
    var isPhoto: Bool {
        switch self {
        case .plaster, .brick, .concrete, .asphalt, .grass, .rust, .flagstone, .soil, .parquet, .linen, .veneer, .limestone, .clinker, .pavers, .herringbone, .tiles, .bark: true
        default: false
        }
    }

    // Size of one repeat in metres. Facade tiles divide the 3 m floor evenly.
    var tile: Float {
        switch self {
        case .plaster, .stone, .wood, .concrete, .flagstone: 3
        case .brick: 1
        case .ceramic, .metal, .rust: 1.5
        case .asphalt: 6
        case .grass, .soil: 5
        case .fabric: 0.24
        case .parquet: 1.4
        case .linen: 0.36
        case .veneer: 1.2
        case .leaves, .pavers: 2
        case .limestone, .clinker: 1.5
        case .herringbone: 2.6
        case .tiles: 1.2
        case .bark: 1
        }
    }
}

struct SurfaceImages: @unchecked Sendable {
    let color: CGImage
    let normal: CGImage
    let roughness: CGImage
}

// Grey maps drawn in code: colour comes from the material tint. Accelerate keeps it fast in debug builds too.
struct SurfacePainter: Sendable {
    let size: Int

    func paint(_ kind: SurfaceKind) -> SurfaceImages? {
        var height: [Float]
        var shade: [Float]
        var bump: Float = 1
        var rough: (Float, Float) = (0.9, 0.1)
        switch kind {
        case .plaster:
            height = fractal(periods: [96, 192], seed: 1)
            shade = mix(fractal(periods: [2, 5, 11], seed: 2), height, 0.35, low: 0.9, high: 1)
            bump = 1.6
        case .concrete:
            let joints = drawn { drawPanels($0, columns: 2, rows: 2, gap: 0.004, spread: 0.05) }
            height = mix(joints, fractal(periods: [60, 140], seed: 3), 0.25, low: 0, high: 1)
            shade = mix(fractal(periods: [3, 7, 20], seed: 4), joints, 0.4, low: 0.8, high: 1)
        case .brick:
            let bricks = drawn(drawBricks)
            height = mix(drawn { drawBricks($0, isMask: true) }, fractal(periods: [50, 130], seed: 5), 0.25, low: 0, high: 1)
            shade = mix(bricks, fractal(periods: [4, 40], seed: 6), 0.2, low: 0.55, high: 1.05)
            bump = 3
        case .stone:
            let panels = drawn { drawPanels($0, columns: 3, rows: 5, gap: 0.0045, spread: 0.16) }
            height = mix(panels, fractal(periods: [30, 90], seed: 7), 0.2, low: 0, high: 1)
            shade = mix(panels, fractal(periods: [3, 9, 31], seed: 8), 0.35, low: 0.68, high: 1.03)
            bump = 2
            rough = (0.75, 0.15)
        case .wood:
            let boards = drawn { drawPanels($0, columns: 20, rows: 1, gap: 0.0035, spread: 0.3) }
            let grain = noise(columns: 180, rows: 5, seed: 9)
            height = mix(boards, grain, 0.3, low: 0, high: 1)
            shade = mix(boards, grain, 0.4, low: 0.55, high: 1.08)
            bump = 2.4
            rough = (0.7, 0.2)
        case .metal:
            let panels = drawn { drawPanels($0, columns: 1, rows: 1, gap: 0.004, spread: 0) }
            height = mix(panels, noise(columns: 4, rows: 200, seed: 10), 0.05, low: 0, high: 1)
            shade = mix(panels, fractal(periods: [3, 8], seed: 11), 0.4, low: 0.85, high: 1)
            rough = (0.4, 0.15)
        case .ceramic:
            let tiles = drawn { drawPanels($0, columns: 5, rows: 20, gap: 0.003, spread: 0.25) }
            height = tiles
            shade = mix(tiles, fractal(periods: [5, 21], seed: 12), 0.2, low: 0.6, high: 1.05)
            bump = 2.4
            rough = (0.3, 0.2)
        case .asphalt:
            height = fractal(periods: [160, 256], seed: 13)
            shade = mix(fractal(periods: [2, 6, 15], seed: 14), height, 0.4, low: 0.78, high: 1)
        case .grass:
            height = fractal(periods: [70, 150, 256], seed: 15)
            shade = mix(fractal(periods: [2, 5, 12, 40], seed: 16), height, 0.45, low: 0.62, high: 1.08)
            bump = 2.5
        case .fabric:
            let weave = drawn { drawWeave($0) }
            height = mix(weave, fractal(periods: [64, 128], seed: 19), 0.3, low: 0, high: 1)
            shade = mix(weave, fractal(periods: [4, 9], seed: 20), 0.4, low: 0.88, high: 1.03)
            bump = 0.5
            rough = (1, 0.05)
        case .rust, .flagstone, .soil, .parquet, .linen, .veneer, .limestone, .clinker, .pavers, .herringbone, .tiles, .bark:
            height = fractal(periods: [30, 90], seed: 21)
            shade = mix(fractal(periods: [4, 12], seed: 22), height, 0.4, low: 0.6, high: 1)
        case .leaves:
            height = fractal(periods: [40, 90, 160], seed: 17)
            shade = mix(height, fractal(periods: [8, 20], seed: 18), 0.3, low: 0.45, high: 1.15)
            bump = 2.2
        }
        let roughness = vDSP.add(rough.0, vDSP.multiply(-rough.1, height))
        guard let color = image(shade), let normal = normalImage(height, strength: bump), let rough = image(roughness) else { return nil }
        return SurfaceImages(color: color, normal: normal, roughness: rough)
    }

    private func mix(_ a: [Float], _ b: [Float], _ share: Float, low: Float, high: Float) -> [Float] {
        let sum = vDSP.add(vDSP.multiply(1 - share, a), vDSP.multiply(share, b))
        return vDSP.add(low, vDSP.multiply(high - low, sum))
    }

    private func fractal(periods: [Int], seed: UInt64) -> [Float] {
        var result = [Float](repeating: 0, count: size * size)
        var weight: Float = 1, total: Float = 0
        for (index, period) in periods.enumerated() {
            let layer = noise(columns: min(period, size / 2), rows: min(period, size / 2), seed: seed &* 31 &+ UInt64(index))
            result = vDSP.add(result, vDSP.multiply(weight, layer))
            total += weight
            weight *= 0.62
        }
        return vDSP.multiply(1 / total, result)
    }

    // Random lattice scaled up; the border is copied from the opposite side so the tile repeats without a seam.
    private func noise(columns: Int, rows: Int, seed: UInt64) -> [Float] {
        var generator = NoiseGenerator(state: seed)
        let lattice = (0..<columns * rows).map { _ in generator.next() }
        let border = 2
        let paddedColumns = columns + 2 * border, paddedRows = rows + 2 * border
        var padded = [Float](repeating: 0, count: paddedColumns * paddedRows)
        for row in 0..<paddedRows {
            for column in 0..<paddedColumns {
                padded[row * paddedColumns + column] = lattice[
                    (row + rows - border) % rows * columns + (column + columns - border) % columns
                ]
            }
        }
        let width = size * paddedColumns / columns, height = size * paddedRows / rows
        var large = [Float](repeating: 0, count: width * height)
        padded.withUnsafeMutableBytes { source in
            large.withUnsafeMutableBytes { target in
                var input = vImage_Buffer(
                    data: source.baseAddress, height: vImagePixelCount(paddedRows), width: vImagePixelCount(paddedColumns),
                    rowBytes: paddedColumns * 4
                )
                var output = vImage_Buffer(
                    data: target.baseAddress, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: width * 4
                )
                _ = vImageScale_PlanarF(&input, &output, nil, vImage_Flags(kvImageEdgeExtend))
            }
        }
        let left = (width - size) / 2, top = (height - size) / 2
        var result: [Float] = []
        result.reserveCapacity(size * size)
        for row in 0..<size { result += large[((row + top) * width + left)..<((row + top) * width + left + size)] }
        return vDSP.clip(result, to: 0...1)
    }

    private func drawn(_ body: (CGContext) -> Void) -> [Float] {
        var bytes = [UInt8](repeating: 0, count: size * size)
        bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return }
            context.scaleBy(x: CGFloat(size), y: CGFloat(size))
            body(context)
        }
        return vDSP.multiply(1 / 255, vDSP.integerToFloatingPoint(bytes, floatingPointType: Float.self))
    }

    private func drawBricks(_ context: CGContext) { drawBricks(context, isMask: false) }

    private func drawBricks(_ context: CGContext, isMask: Bool) {
        let columns = 6, rows = 20, gap = 0.0055
        var generator = NoiseGenerator(state: 40)
        context.setFillColor(gray: isMask ? 0 : 0.86, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        let width = 1 / Double(columns), height = 1 / Double(rows)
        for row in 0..<rows {
            for column in 0..<columns {
                let tone = 0.45 + 0.5 * Double(generator.next())
                context.setFillColor(gray: isMask ? 1 : tone, alpha: 1)
                let x = (Double(column) + (row % 2 == 0 ? 0 : 0.5)) * width
                for shift in [0.0, -1.0] {
                    context.fill(CGRect(
                        x: x + shift + gap / 2, y: Double(row) * height + gap / 2, width: width - gap, height: height - gap
                    ))
                }
            }
        }
    }

    private func drawWeave(_ context: CGContext) {
        let count = 48, step = 1 / Double(count)
        for row in 0..<count {
            for column in 0..<count {
                let isOver = (row + column) % 2 == 0
                context.setFillColor(gray: isOver ? 1 : 0.6, alpha: 1)
                context.fillEllipse(in: CGRect(
                    x: (Double(column) + (isOver ? 0 : 0.12)) * step, y: (Double(row) + (isOver ? 0.12 : 0)) * step,
                    width: step * (isOver ? 1 : 0.76), height: step * (isOver ? 0.76 : 1)
                ))
            }
        }
    }

    private func drawPanels(_ context: CGContext, columns: Int, rows: Int, gap: Double, spread: Double) {
        var generator = NoiseGenerator(state: 41)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        let width = 1 / Double(columns), height = 1 / Double(rows)
        for row in 0..<rows {
            for column in 0..<columns {
                context.setFillColor(gray: 1 - spread * Double(generator.next()), alpha: 1)
                context.fill(CGRect(
                    x: Double(column) * width + gap / 2, y: Double(row) * height + gap / 2, width: width - gap, height: height - gap
                ))
            }
        }
    }

    private func image(_ values: [Float]) -> CGImage? {
        let bytes = vDSP.floatingPointToInteger(
            vDSP.multiply(255, vDSP.clip(values, to: 0...1)), integerType: UInt8.self, rounding: .towardNearestInteger
        )
        let rgba = interleave(bytes, bytes, bytes)
        return image(rgba: rgba)
    }

    private func normalImage(_ height: [Float], strength: Float) -> CGImage? {
        let count = size * size
        var dx = [Float](repeating: 0, count: count), dy = dx
        for row in 0..<size {
            let start = row * size, above = (row + 1) % size * size, below = (row + size - 1) % size * size
            for (target, plus, minus) in [(0, 1, size - 1), (size - 1, 0, size - 2)] {
                dx[start + target] = height[start + plus] - height[start + minus]
            }
            height.withUnsafeBufferPointer { source in
                dx.withUnsafeMutableBufferPointer { target in
                    vDSP_vsub(
                        source.baseAddress! + start, 1, source.baseAddress! + start + 2, 1,
                        target.baseAddress! + start + 1, 1, vDSP_Length(size - 2)
                    )
                }
                dy.withUnsafeMutableBufferPointer { target in
                    vDSP_vsub(
                        source.baseAddress! + above, 1, source.baseAddress! + below, 1,
                        target.baseAddress! + start, 1, vDSP_Length(size)
                    )
                }
            }
        }
        let nx = vDSP.multiply(-strength, dx), ny = vDSP.multiply(-strength, dy)
        let length = vForce.sqrt(vDSP.add(1, vDSP.add(vDSP.square(nx), vDSP.square(ny))))
        func packed(_ values: [Float]) -> [UInt8] {
            let scaled = vDSP.add(127.5, vDSP.multiply(127.5, vDSP.divide(values, length)))
            return vDSP.floatingPointToInteger(vDSP.clip(scaled, to: 0...255), integerType: UInt8.self, rounding: .towardNearestInteger)
        }
        return image(rgba: interleave(packed(nx), packed(ny), packed([Float](repeating: 1, count: count))))
    }

    private func interleave(_ r: [UInt8], _ g: [UInt8], _ b: [UInt8]) -> [UInt8] {
        var result = [UInt8](repeating: 255, count: size * size * 4)
        var red = r, green = g, blue = b, alpha = [UInt8](repeating: 255, count: size * size)
        func buffer(_ pointer: UnsafeMutableRawPointer?, _ bytes: Int) -> vImage_Buffer {
            vImage_Buffer(data: pointer, height: vImagePixelCount(size), width: vImagePixelCount(size), rowBytes: size * bytes)
        }
        red.withUnsafeMutableBytes { r in green.withUnsafeMutableBytes { g in blue.withUnsafeMutableBytes { b in
            alpha.withUnsafeMutableBytes { a in result.withUnsafeMutableBytes { target in
                var planes = [r, g, b, a].map { buffer($0.baseAddress, 1) }
                var output = buffer(target.baseAddress, 4)
                _ = vImageConvert_Planar8toARGB8888(&planes[0], &planes[1], &planes[2], &planes[3], &output, 0)
            } }
        } } }
        return result
    }

    private func image(rgba: [UInt8]) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(rgba) as CFData) else { return nil }
        return CGImage(
            width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}

struct NoiseGenerator {
    var state: UInt64

    mutating func next() -> Float {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Float((state >> 40) & 0xFFFF) / 65_535
    }
}
