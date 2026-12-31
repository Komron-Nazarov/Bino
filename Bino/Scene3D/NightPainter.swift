import CoreGraphics
import RealityKit
import UIKit

// Pictures for the evening: rooms behind lit windows and light under street lamps.
@MainActor
enum NightPainter {
    // Four by four metres-high rooms: brighter near the ceiling, with folds of curtains.
    static func rooms() -> UnlitMaterial {
        let cells = 4, size = 512
        var material = UnlitMaterial(color: SceneColors.lamp)
        let image = draw(size: size) { context in
            var random = NoiseGenerator(state: 41)
            let cell = CGFloat(size / cells)
            for row in 0..<cells {
                for column in 0..<cells {
                    let place = CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell)
                    let warm = SceneColors.lamp.mixed(with: .white, CGFloat(random.next()) * 0.32), dim = CGFloat(random.next()) * 0.22
                    let colors = [warm.mixed(with: .white, 0.3), warm.mixed(with: .black, dim), warm.mixed(with: SceneColors.trunk, 0.42)].map(\.cgColor)
                    guard let ramp = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: [0, 0.45, 1]) else { continue }
                    context.saveGState()
                    context.clip(to: place)
                    context.drawLinearGradient(ramp, start: place.origin, end: CGPoint(x: place.minX, y: place.maxY), options: [])
                    let folds = random.next() > 0.45 ? 14 : 0
                    for fold in 0..<folds {
                        context.setFillColor(UIColor(white: fold % 2 == 0 ? 1 : 0, alpha: 0.10).cgColor)
                        context.fill(CGRect(x: place.minX + CGFloat(fold) * cell / 14, y: place.minY, width: cell / 14, height: cell))
                    }
                    context.restoreGState()
                }
            }
        }
        if let image, let texture = try? TextureResource(image: image, options: .init(semantic: .color)) {
            material.color = .init(tint: .white, texture: .init(texture))
            material.textureCoordinateTransform = .init(scale: SIMD2(repeating: 1 / (FacadeModule.height * Float(cells))))
        }
        return material
    }

    // Black that fades out towards v = 1.
    static func shade(_ strength: CGFloat = 0.5) -> UnlitMaterial {
        var material = UnlitMaterial(color: .black)
        material.writesDepth = false
        let image = draw(size: 64) { context in
            for row in 0..<64 {
                let share = CGFloat(row) / 63
                context.setFillColor(gray: strength * share * share, alpha: 1)
                context.fill(CGRect(x: 0, y: row, width: 64, height: 1))
            }
        }
        if let image, let texture = try? TextureResource(image: image, options: .init(semantic: .raw)) {
            material.blending = .transparent(opacity: .init(scale: 1, texture: .init(texture)))
        }
        return material
    }

    // Table with a soft light spot in the middle, the flat stands on it as a model.
    static func stand(isEvening: Bool) -> UnlitMaterial {
        let image = draw(size: 512) { context in
            let edge = isEvening ? UIColor(red: 0.03, green: 0.05, blue: 0.09, alpha: 1) : UIColor(red: 0.70, green: 0.74, blue: 0.79, alpha: 1)
            let middle = isEvening ? UIColor(red: 0.13, green: 0.18, blue: 0.29, alpha: 1) : UIColor(red: 0.88, green: 0.90, blue: 0.92, alpha: 1)
            context.setFillColor(edge.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
            for step in 0..<48 {
                let share = CGFloat(step + 1) / 48, radius = 58 * (1 - share) + 6
                context.setFillColor(edge.mixed(with: middle, share * share).cgColor)
                context.fillEllipse(in: CGRect(x: 256 - radius, y: 256 - radius, width: 2 * radius, height: 2 * radius))
            }
        }
        guard let image, let texture = try? TextureResource(image: image, options: .init(semantic: .color)) else { return UnlitMaterial(color: .black) }
        var material = UnlitMaterial(color: .white)
        material.color = .init(texture: .init(texture))
        return material
    }

    // Dark spot under furniture.
    static func spot() -> UnlitMaterial {
        var material = UnlitMaterial(color: .black)
        material.writesDepth = false
        let image = draw(size: 128) { context in
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
            for step in 0..<20 {
                context.setFillColor(gray: CGFloat(step + 1) / 20 * 0.42, alpha: 1)
                let inset = CGFloat(step) * 1.1, rect = CGRect(x: inset, y: inset, width: 128 - 2 * inset, height: 128 - 2 * inset)
                context.addPath(CGPath(roundedRect: rect, cornerWidth: 24, cornerHeight: 24, transform: nil))
                context.fillPath()
            }
        }
        if let image, let texture = try? TextureResource(image: image, options: .init(semantic: .raw)) {
            material.blending = .transparent(opacity: .init(scale: 1, texture: .init(texture)))
        }
        return material
    }

    // Warm light of a hidden strip, fades out towards v = 1.
    static func strip() -> UnlitMaterial {
        var material = shade(0.85)
        material.color = .init(tint: SceneColors.lamp.mixed(with: .white, 0.25))
        return material
    }

    static func pool() -> UnlitMaterial {
        var material = UnlitMaterial(color: SceneColors.lamp.mixed(with: .white, 0.15))
        material.writesDepth = false
        let image = draw(size: 128) { context in
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
            // Falls off like light from a lamp above the ground.
            let steps = stride(from: 0.0, through: 1, by: 0.1)
            let colors = steps.map { UIColor(white: 0.7 * pow(1 - $0, 1.45) * (1 - $0 * 0.2), alpha: 1).cgColor }
            guard let ramp = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: steps.map { CGFloat($0) }) else { return }
            let centre = CGPoint(x: 64, y: 64)
            context.drawRadialGradient(ramp, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: 63, options: [])
        }
        if let image, let texture = try? TextureResource(image: image, options: .init(semantic: .raw)) {
            material.blending = .transparent(opacity: .init(scale: 1, texture: .init(texture)))
        }
        return material
    }

    // A flat square around the origin.
    static func poolMesh(radius: Float) -> MeshWriter {
        var mesh = MeshWriter()
        mesh.card(centre: .zero, right: Vector(radius, 0, 0), up: Vector(0, 0, -radius), normal: Vector(0, 1, 0))
        return mesh
    }

    private static func draw(size: Int, _ paint: (CGContext) -> Void) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { paint($0.cgContext) }.cgImage
    }
}
