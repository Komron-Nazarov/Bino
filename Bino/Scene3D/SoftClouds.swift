import RealityKit
import UIKit

// Dust and smoke from soft pictures that face the camera. Unlike particle emitters they can leave the depth texture alone,
// so haze and shading do not cut squares out of the air.
@MainActor
final class SoftClouds {
    struct Look {
        let count: Int
        let life: Float
        let size: ClosedRange<Float>
        // Metres per second.
        let drift: Vector
        let tint: UIColor
        let opacity: Float
    }

    let root = Entity()
    private let look: Look
    private let place: (inout NoiseGenerator) -> Vector
    private var random = NoiseGenerator(state: 17)
    private var puffs: [(entity: ModelEntity, age: Float, start: Vector, level: Int)] = []
    private var materials: [UnlitMaterial] = []
    private var isEvening: Bool?
    private static let levels = 8

    init(_ look: Look, place: @escaping (inout NoiseGenerator) -> Vector) throws {
        self.look = look
        self.place = place
        var card = MeshWriter()
        card.card(centre: .zero, right: Vector(1, 0, 0), up: Vector(0, 1, 0), normal: Vector(0, 0, 1))
        let mesh = try card.mesh()
        for index in 0..<look.count {
            let entity = ModelEntity(mesh: mesh)
            entity.components.set(BillboardComponent())
            entity.components.set(DynamicLightShadowComponent(castsShadow: false))
            root.addChild(entity)
            puffs.append((entity, Float(index) / Float(look.count) * look.life, place(&random), -1))
        }
    }

    func update(isEvening: Bool) {
        guard self.isEvening != isEvening else { return }
        self.isEvening = isEvening
        let tint = isEvening ? look.tint.mixed(with: .black, 0.72) : look.tint
        materials = (0..<Self.levels).map { level in
            var material = UnlitMaterial(color: tint)
            material.writesDepth = false
            let strength = look.opacity * Float(level) / Float(Self.levels - 1)
            if let picture = Self.picture { material.blending = .transparent(opacity: .init(scale: strength, texture: .init(picture))) }
            return material
        }
        for index in puffs.indices { puffs[index].level = -1 }
    }

    func advance(_ seconds: Float) {
        guard root.isEnabled, !materials.isEmpty else { return }
        for index in puffs.indices {
            var puff = puffs[index]
            puff.age += seconds
            if puff.age >= look.life { (puff.age, puff.start) = (puff.age.truncatingRemainder(dividingBy: look.life), place(&random)) }
            let share = puff.age / look.life, sway = sin(puff.age * 0.9 + Float(index)) * 0.25
            puff.entity.position = puff.start + look.drift * puff.age + Vector(sway, 0, 0)
            puff.entity.scale = Vector(repeating: look.size.lowerBound + (look.size.upperBound - look.size.lowerBound) * share)
            let level = Int((sin(share.squareRoot() * .pi) * Float(Self.levels - 1)).rounded())
            if level != puff.level {
                puff.level = level
                puff.entity.isEnabled = level > 0
                puff.entity.model?.materials = [materials[level]]
            }
            puffs[index] = puff
        }
    }

    // A ragged spot, bright in the middle.
    private static let picture: TextureResource? = {
        let size = 128
        guard let context = CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: size, height: size))
        var random = NoiseGenerator(state: 5)
        for _ in 0..<46 {
            let angle = CGFloat(random.next()) * 2 * .pi, away = CGFloat(random.next()) * 34, radius = 14 + CGFloat(random.next()) * 14
            let centre = CGPoint(x: 64 + cos(angle) * away, y: 64 + sin(angle) * away)
            let colors = [CGColor(gray: 1, alpha: 0.2), CGColor(gray: 1, alpha: 0)]
            guard let ramp = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: colors as CFArray, locations: [0, 1]) else { continue }
            context.drawRadialGradient(ramp, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: radius, options: [])
        }
        return context.makeImage().flatMap { try? TextureResource(image: $0, options: .init(semantic: .raw)) }
    }()
}
