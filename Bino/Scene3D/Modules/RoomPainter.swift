import CoreGraphics
import RealityKit
import UIKit

// Pictures of rooms behind the windows. Columns are eight kinds of rooms; rows are back wall, side wall, ceiling, floor, curtain.
@MainActor
enum RoomPainter {
    nonisolated static let kinds = 8
    nonisolated static let rows = 5
    private static let cell = 256

    private struct Look {
        let wall: UIColor
        let lamp: UIColor
        let level: CGFloat
        let cloth: UIColor
    }

    // Lamps differ in warmth and strength, as they do in a real house.
    private static let looks: [Look] = {
        let amber = UIColor(red: 1, green: 0.76, blue: 0.48, alpha: 1), warm = UIColor(red: 1, green: 0.83, blue: 0.60, alpha: 1)
        let soft = UIColor(red: 1, green: 0.88, blue: 0.70, alpha: 1), cool = UIColor(red: 0.86, green: 0.91, blue: 1, alpha: 1)
        return [
            Look(wall: UIColor(white: 0.86, alpha: 1), lamp: warm, level: 1, cloth: UIColor(red: 0.93, green: 0.89, blue: 0.82, alpha: 1)),
            Look(wall: UIColor(red: 0.62, green: 0.70, blue: 0.68, alpha: 1), lamp: amber, level: 0.92, cloth: UIColor(red: 0.78, green: 0.74, blue: 0.68, alpha: 1)),
            Look(wall: UIColor(red: 0.90, green: 0.84, blue: 0.74, alpha: 1), lamp: soft, level: 1, cloth: UIColor(red: 0.96, green: 0.94, blue: 0.90, alpha: 1)),
            Look(wall: UIColor(red: 0.78, green: 0.66, blue: 0.56, alpha: 1), lamp: amber, level: 0.86, cloth: UIColor(red: 0.84, green: 0.78, blue: 0.70, alpha: 1)),
            Look(wall: UIColor(white: 0.92, alpha: 1), lamp: warm, level: 0.85, cloth: UIColor(red: 0.80, green: 0.80, blue: 0.80, alpha: 1)),
            Look(wall: UIColor(red: 0.55, green: 0.60, blue: 0.70, alpha: 1), lamp: cool, level: 0.6, cloth: UIColor(red: 0.50, green: 0.55, blue: 0.62, alpha: 1)),
            Look(wall: UIColor(red: 0.88, green: 0.80, blue: 0.70, alpha: 1), lamp: amber, level: 0.9, cloth: UIColor(red: 0.90, green: 0.80, blue: 0.64, alpha: 1)),
            Look(wall: UIColor(red: 0.80, green: 0.82, blue: 0.76, alpha: 1), lamp: soft, level: 0.68, cloth: UIColor(red: 0.70, green: 0.72, blue: 0.62, alpha: 1))
        ]
    }()

    static func material(isLit: Bool, isAiry: Bool = false) -> UnlitMaterial {
        var material = UnlitMaterial(color: isLit ? SceneColors.lamp : SceneColors.night)
        if let image = paint(isLit: isLit, isAiry: isAiry), let texture = try? TextureResource(image: image, options: .init(semantic: .color)) {
            material.color = .init(tint: .white, texture: .init(texture))
        }
        return material
    }

    private static func paint(isLit: Bool, isAiry: Bool) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let size = CGSize(width: cell * kinds, height: cell * rows)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            for (kind, look) in looks.enumerated() {
                for row in 0..<rows {
                    let place = CGRect(x: kind * cell, y: row * cell, width: cell, height: cell)
                    context.cgContext.saveGState()
                    context.cgContext.clip(to: place)
                    context.cgContext.translateBy(x: place.minX, y: place.minY)
                    draw(row: row, kind: kind, look: look, in: context.cgContext)
                    light(row: row, kind: kind, look: look, isLit: isLit, isAiry: isAiry, in: context.cgContext)
                    context.cgContext.restoreGState()
                }
            }
        }.cgImage
    }

    private static func draw(row: Int, kind: Int, look: Look, in context: CGContext) {
        let side = CGFloat(cell)
        func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: UIColor, round: CGFloat = 0) {
            context.setFillColor(color.cgColor)
            context.addPath(CGPath(
                roundedRect: CGRect(x: x * side, y: y * side, width: width * side, height: height * side), cornerWidth: round * side, cornerHeight: round * side, transform: nil
            ))
            context.fillPath()
        }
        let wood = SceneColors.trunk.mixed(with: SceneColors.lamp, 0.25), dark = SceneColors.screen
        switch row {
        case 0:
            box(0, 0, 1, 1, look.wall)
            box(0, 0.955, 1, 0.045, look.wall.mixed(with: .white, 0.4))
            switch kind {
            case 0, 6:
                box(0.12, 0.66, 0.6, 0.26, look.cloth.mixed(with: .black, 0.25), round: 0.03)
                box(0.1, 0.76, 0.64, 0.17, look.cloth.mixed(with: .black, 0.15), round: 0.03)
                box(0.24, 0.3, 0.32, 0.2, dark)
                box(0.255, 0.315, 0.29, 0.17, SceneColors.fabric.mixed(with: SceneColors.leaves, 0.3))
                box(0.84, 0.42, 0.012, 0.5, dark)
            case 1, 7:
                box(0, 0.52, 1, 0.05, wood.mixed(with: .white, 0.2))
                box(0, 0.6, 1, 0.36, wood)
                box(0, 0.12, 0.7, 0.26, look.wall.mixed(with: .white, 0.5))
                for x in [CGFloat(0.17), 0.35, 0.53] { box(x, 0.12, 0.006, 0.26, look.wall.mixed(with: .black, 0.3)) }
                box(0.76, 0.2, 0.2, 0.75, UIColor(white: 0.7, alpha: 1))
            case 2, 4:
                box(0.55, 0.12, 0.4, 0.84, wood.mixed(with: .white, 0.12))
                for y in [CGFloat(0.28), 0.44, 0.6, 0.76] {
                    box(0.57, y, 0.36, 0.014, wood.mixed(with: .black, 0.45))
                    for item in 0..<6 where (item * 3 + Int(y * 100)) % 4 != 0 {
                        let tones = [SceneColors.fabricAccent, SceneColors.linen, SceneColors.leaves, dark]
                        box(0.59 + CGFloat(item) * 0.052, y - 0.1, 0.036, 0.1, tones[(item + kind) % tones.count])
                    }
                }
                box(0.1, 0.08, 0.3, 0.88, look.wall.mixed(with: .white, 0.55))
                box(0.36, 0.54, 0.02, 0.03, dark)
            default:
                box(0.15, 0.5, 0.7, 0.24, wood, round: 0.02)
                box(0.13, 0.7, 0.74, 0.25, look.cloth, round: 0.03)
                box(0.2, 0.62, 0.26, 0.12, .white, round: 0.03)
                box(0.54, 0.62, 0.26, 0.12, .white, round: 0.03)
                box(0.33, 0.2, 0.34, 0.18, SceneColors.leavesLight.mixed(with: look.wall, 0.4))
            }
        case 1:
            box(0, 0, 1, 1, look.wall)
            box(0, 0.955, 1, 0.045, look.wall.mixed(with: .white, 0.4))
            if kind % 2 == 0 { box(0.45, 0.14, 0.4, 0.82, wood.mixed(with: .white, 0.25)) } else { box(0.4, 0.3, 0.24, 0.26, SceneColors.fabric) }
        case 2: box(0, 0, 1, 1, UIColor(white: 0.95, alpha: 1))
        case 3:
            box(0, 0, 1, 1, wood)
            for index in 0..<8 where index % 2 == 0 { box(CGFloat(index) / 8, 0, 0.125, 1, wood.mixed(with: .white, 0.08)) }
            box(0.2, 0.25, 0.6, 0.5, look.cloth, round: 0.02)
        default:
            for fold in 0..<16 {
                let shade = 0.5 + 0.5 * sin(CGFloat(fold) * 2.3)
                box(CGFloat(fold) / 16, 0, 1 / 16 + 0.01, 1, look.cloth.mixed(with: .black, 0.05 + 0.2 * shade))
            }
        }
    }

    // Painted light: full lamps in the evening, only daylight from the window otherwise.
    private static func light(row: Int, kind: Int, look: Look, isLit: Bool, isAiry: Bool, in context: CGContext) {
        let side = CGFloat(cell), whole = CGRect(x: 0, y: 0, width: side, height: side)
        context.setBlendMode(.multiply)
        let tone = isLit ? look.lamp.mixed(with: .white, 0.22).mixed(with: .black, (1 - look.level) * 0.55) : isAiry ? UIColor(red: 0.74, green: 0.76, blue: 0.78, alpha: 1) : UIColor(red: 0.42, green: 0.45, blue: 0.48, alpha: 1)
        context.setFillColor(tone.cgColor)
        context.fill(whole)
        func fade(_ from: CGPoint, _ to: CGPoint, _ start: CGFloat, _ end: CGFloat) {
            let colors = [UIColor(white: start, alpha: 1).cgColor, UIColor(white: end, alpha: 1).cgColor]
            guard let ramp = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 1]) else { return }
            context.drawLinearGradient(ramp, start: from, end: to, options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
        }
        let (top, bottom, right) = (CGPoint.zero, CGPoint(x: 0, y: side), CGPoint(x: side, y: 0))
        if isLit {
            switch row {
            case 0, 1: fade(top, bottom, 1, 0.8)
            case 3: fade(top, right, 0.8, 0.66)
            case 4: fade(top, bottom, 0.95, 0.62)
            default: break
            }
            context.setBlendMode(.plusLighter)
            let spot: (CGPoint, CGFloat)? = switch row {
            case 0: (CGPoint(x: (kind == 0 || kind == 6 ? 0.85 : 0.5) * side, y: 0.34 * side), 0.5)
            case 2: (CGPoint(x: 0.5 * side, y: 0.5 * side), 0.6)
            default: nil
            }
            if let spot {
                let colors = [look.lamp.withAlphaComponent(0.55 * look.level).cgColor, look.lamp.withAlphaComponent(0).cgColor]
                if let ramp = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 1]) {
                    context.drawRadialGradient(ramp, startCenter: spot.0, startRadius: 0, endCenter: spot.0, endRadius: spot.1 * side, options: [])
                }
            }
        } else {
            switch row {
            // Side walls, ceiling and floor start bright at the window.
            case 1: fade(top, right, 1, 0.3)
            case 2, 3: fade(top, bottom, 1, 0.3)
            case 4:
                context.setBlendMode(.plusLighter)
                context.setFillColor(UIColor(white: 0.32, alpha: 1).cgColor)
                context.fill(whole)
            default: fade(top, bottom, 0.55, 0.8)
            }
        }
        context.setBlendMode(.normal)
    }
}

// A room behind a window as five pictures, so it shifts correctly when the camera moves.
struct WindowRoom {
    let face: Face
    let u: ClosedRange<Float>
    let v: ClosedRange<Float>
    let front: Float
    let depth: Float
    let kind: Int
    // Share of the window covered by curtains on each side.
    let curtain: Float

    func add(to mesh: inout MeshWriter, window: ClosedRange<Float>) {
        let (u0, u1, v0, v1, near, far) = (u.lowerBound, u.upperBound, v.lowerBound, v.upperBound, front, front - depth)
        func part(_ row: Int, _ a: Vector, _ b: Vector, _ c: Vector, _ d: Vector) {
            let left = Float(kind % RoomPainter.kinds) / Float(RoomPainter.kinds), width = 1 / Float(RoomPainter.kinds), inset: Float = 0.004
            let top = 1 - Float(row) / Float(RoomPainter.rows), height = 1 / Float(RoomPainter.rows)
            let (x0, x1, y0, y1) = (left + inset, left + width - inset, top - height + inset, top - inset)
            mesh.picture(a, b, c, d, uv: [SIMD2(x0, y0), SIMD2(x1, y0), SIMD2(x1, y1), SIMD2(x0, y1)])
        }
        part(0, face.point(u0, v0, far), face.point(u1, v0, far), face.point(u1, v1, far), face.point(u0, v1, far))
        part(1, face.point(u0, v0, near), face.point(u0, v0, far), face.point(u0, v1, far), face.point(u0, v1, near))
        mesh.picture(face.point(u1, v0, far), face.point(u1, v0, near), face.point(u1, v1, near), face.point(u1, v1, far), uv: Self.mirrored(kind))
        part(2, face.point(u0, v1, far), face.point(u1, v1, far), face.point(u1, v1, near), face.point(u0, v1, near))
        part(3, face.point(u1, v0, far), face.point(u0, v0, far), face.point(u0, v0, near), face.point(u1, v0, near))
        guard curtain > 0 else { return }
        let width = (window.upperBound - window.lowerBound) * curtain, hang = near - 0.06
        for (a, b) in [(window.lowerBound - 0.1, window.lowerBound + width), (window.upperBound - width, window.upperBound + 0.1)] {
            part(4, face.point(a, v0, hang), face.point(b, v0, hang), face.point(b, v1, hang), face.point(a, v1, hang))
        }
    }

    // Side wall seen from the other side: the window end stays at the window.
    private static func mirrored(_ kind: Int) -> [SIMD2<Float>] {
        let left = Float(kind % RoomPainter.kinds) / Float(RoomPainter.kinds), width = 1 / Float(RoomPainter.kinds), inset: Float = 0.004
        let height = 1 / Float(RoomPainter.rows), top = 1 - height
        let (x0, x1, y0, y1) = (left + inset, left + width - inset, top - height + inset, top - inset)
        return [SIMD2(x1, y0), SIMD2(x0, y0), SIMD2(x0, y1), SIMD2(x1, y1)]
    }
}
