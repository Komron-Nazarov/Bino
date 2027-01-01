import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Cuts tiles of real size out of photographed stone and lays them with joints: 2.4 × 1.2 m, one picture per map.
// usage: make_tiles <folder with CC0 sources> <output folder>
struct Map {
    var width: Int, height: Int
    var data: [SIMD3<Float>]

    init(width: Int, height: Int, fill: SIMD3<Float> = .zero) {
        (self.width, self.height, data) = (width, height, Array(repeating: fill, count: width * height))
    }

    init?(_ url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        (width, height) = (image.width, image.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        data = (0..<(width * height)).map { SIMD3(Float(bytes[$0 * 4]), Float(bytes[$0 * 4 + 1]), Float(bytes[$0 * 4 + 2])) / 255 }
    }

    func at(_ x: Float, _ y: Float) -> SIMD3<Float> {
        let fx = x - x.rounded(.down), fy = y - y.rounded(.down), px = fx * Float(width), py = fy * Float(height)
        let x0 = Int(px) % width, y0 = Int(py) % height, x1 = (x0 + 1) % width, y1 = (y0 + 1) % height, sx = px - Float(Int(px)), sy = py - Float(Int(py))
        let top = data[y0 * width + x0] * (1 - sx) + data[y0 * width + x1] * sx, low = data[y1 * width + x0] * (1 - sx) + data[y1 * width + x1] * sx
        return top * (1 - sy) + low * sy
    }

    func save(_ url: URL, quality: Double) {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for index in data.indices { for part in 0..<3 { bytes[index * 4 + part] = UInt8(min(max(data[index][part], 0), 1) * 255 + 0.5) } }
        let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let target = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(target, context.makeImage()!, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        CGImageDestinationFinalize(target)
    }
}

struct Tile {
    let name: String
    let source: String?
    // Metres.
    let size: SIMD2<Float>, joint: Float, sourceSize: Float
    let spread: Float, gloss: Float, wave: Float
    var isShifted = false
}

let tiles = [
    Tile(name: "porcelain", source: "plaster", size: [0.6, 1.2], joint: 0.002, sourceSize: 2.2, spread: 0.02, gloss: 0.5, wave: 0),
    Tile(name: "travertine", source: "Travertine009", size: [0.6, 1.2], joint: 0.002, sourceSize: 1.5, spread: 0.03, gloss: 0.45, wave: 0),
    Tile(name: "terrazzo", source: "Terrazzo005", size: [0.6, 0.6], joint: 0.002, sourceSize: 0.9, spread: 0.015, gloss: 0.35, wave: 0),
    Tile(name: "marble", source: "Marble012", size: [0.6, 1.2], joint: 0.0016, sourceSize: 1.8, spread: 0.01, gloss: 0.16, wave: 0),
    Tile(name: "nero", source: "Marble016", size: [0.6, 1.2], joint: 0.0016, sourceSize: 1.8, spread: 0.01, gloss: 0.16, wave: 0),
    Tile(name: "glaze", source: nil, size: [0.075, 0.3], joint: 0.0028, sourceSize: 1, spread: 0.07, gloss: 0.14, wave: 0.05, isShifted: true),
    Tile(name: "mosaic", source: nil, size: [0.05, 0.05], joint: 0.003, sourceSize: 1, spread: 0.1, gloss: 0.2, wave: 0.03)
]

var seed: UInt64 = 7
func random() -> Float {
    seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return Float(seed >> 40) / Float(1 << 24)
}

let input = URL(fileURLWithPath: CommandLine.arguments[1]), output = URL(fileURLWithPath: CommandLine.arguments[2])
func read(_ source: String, _ map: String) -> Map {
    let own = input.appendingPathComponent("\(source)_\(map).jpg")
    if let known = Map(own) { return known }
    let names = ["color": "Color", "normal": "NormalGL", "roughness": "Roughness"]
    return Map(input.appendingPathComponent("\(source)/\(source)_1K-JPG_\(names[map]!).jpg"))!
}

for tile in tiles {
    let width = 2_048, height = 1_024, metre = Float(width) / 2.4
    let maps = tile.source.map { (read($0, "color"), read($0, "normal"), read($0, "roughness")) }
    var mean = SIMD3<Float>(repeating: 1), top: Float = 1
    if let color = maps?.0 {
        mean = color.data.reduce(.zero, +) / Float(color.data.count)
        let bright = color.data.map { ($0 / mean).max() }.sorted()
        top = min(bright[bright.count * 97 / 100], 1.9)
    }
    let columns = Int((2.4 / tile.size.x).rounded()), rows = Int((1.2 / tile.size.y).rounded())
    let pieces = (0..<(columns * rows)).map { _ in (SIMD2(random(), random()), 1 - tile.spread * random(), random() > 0.5, SIMD2(random() - 0.5, random() - 0.5)) }
    var color = Map(width: width, height: height), normal = color, rough = Map(width: width / 2, height: height / 2)
    for y in 0..<height {
        for x in 0..<width {
            let place = SIMD2(Float(x) + 0.5, Float(y) + 0.5) / metre, column = min(Int(place.x / tile.size.x), columns - 1)
            var down = place.y
            if tile.isShifted, column % 2 == 1 { down += tile.size.y / 2 }
            let row = Int(down / tile.size.y) % rows, piece = pieces[row * columns + column]
            let inside = SIMD2(place.x - Float(column) * tile.size.x, down - (down / tile.size.y).rounded(.down) * tile.size.y)
            let edge = SIMD2(min(inside.x, tile.size.x - inside.x), min(inside.y, tile.size.y - inside.y)), near = edge.min()
            let isJoint = near < tile.joint / 2 + 0.0002
            var tone = SIMD3<Float>(repeating: 1), slope = SIMD2<Float>(0, 0), gloss = tile.gloss
            if let maps {
                let u = (piece.2 ? tile.size.x - inside.x : inside.x) / tile.sourceSize + piece.0.x, v = inside.y / tile.sourceSize + piece.0.y
                tone = maps.0.at(u, v) / mean / top
                let bump = maps.1.at(u, v)
                slope = SIMD2(bump.x * 2 - 1, bump.y * 2 - 1) * 0.5
                if piece.2 { slope.x = -slope.x }
                gloss = tile.gloss * (0.75 + 0.5 * maps.2.at(u, v).x)
            } else {
                // Hand-made glaze: every piece leans a little and has soft waves.
                let w = inside / tile.size
                slope = piece.3 * tile.wave * 1.2 + SIMD2(sin(w.x * 5 + piece.0.x * 9) + sin(w.y * 7 + piece.0.y * 9), cos(w.y * 6 + piece.0.x * 8)) * tile.wave * 0.5
                tone *= 0.97 + 0.03 * sin(w.y * 4 + piece.0.y * 9)
            }
            tone *= piece.1
            let bevel: Float = tile.source == nil ? 0.004 : 0.0016
            if near < bevel {
                let strength = (1 - near / bevel) * 0.7
                if edge.x < edge.y { slope.x += (inside.x < tile.size.x / 2 ? -1 : 1) * strength } else { slope.y += (inside.y < tile.size.y / 2 ? 1 : -1) * strength }
            }
            if isJoint { (tone, gloss) = (SIMD3(repeating: tile.name == "nero" ? 1 : 0.7), 0.9) }
            let z = 1 / (1 + slope.x * slope.x + slope.y * slope.y).squareRoot()
            color.data[y * width + x] = tone
            normal.data[y * width + x] = SIMD3(slope.x * z, slope.y * z, z) * 0.5 + 0.5
            if x % 2 == 0, y % 2 == 0 { rough.data[y / 2 * width / 2 + x / 2] = SIMD3(repeating: gloss) }
        }
    }
    color.save(output.appendingPathComponent("\(tile.name)_color.jpg"), quality: 0.82)
    normal.save(output.appendingPathComponent("\(tile.name)_normal.jpg"), quality: 0.85)
    rough.save(output.appendingPathComponent("\(tile.name)_roughness.jpg"), quality: 0.8)
    print(tile.name, mean, top)
}
