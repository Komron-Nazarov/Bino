import BinoCore
import RealityKit
import UIKit

// Dust, sparks and smoke while the house is built, leaves in autumn. Rain is drawn by PostShaders.
@MainActor
final class SceneParticles {
    let root = Entity()
    private let area: PlotArea
    private let dust: SoftClouds, smoke: SoftClouds
    private let sparks = Entity(), leaves = Entity()
    private var isDense: Bool?

    init(area: PlotArea) throws {
        self.area = area
        let plot = area.plot
        dust = try SoftClouds(.init(
            count: 34, life: 8, size: 1.8...5.6, drift: Vector(0.55, 0.22, 0.1), tint: SceneColors.soil.mixed(with: .white, 0.6), opacity: 0.42
        )) { random in
            let x = plot.x.lowerBound + 5 + random.next() * (plot.x.upperBound - plot.x.lowerBound - 10)
            return Vector(x, 0.9, plot.z.lowerBound + 5 + random.next() * (plot.z.upperBound - plot.z.lowerBound - 10))
        }
        smoke = try SoftClouds(.init(
            count: 14, life: 6, size: 0.3...2.1, drift: Vector(0.35, 1.25, 0.1), tint: UIColor(white: 0.7, alpha: 1), opacity: 0.5
        )) { _ in Vector(plot.x.lowerBound + 4, 3, plot.z.upperBound - 8) }
        for entity in [dust.root, sparks, smoke.root, leaves] {
            entity.isEnabled = false
            root.addChild(entity)
        }
        leaves.position = Vector(0, 5, plot.z.upperBound + 4)
    }

    func update(_ input: SceneInput, frameLevel: Float, isCalm: Bool) {
        let isOn = input.graphics.contains(.particles) && !isCalm, progress = input.progress, isWet = [.rain, .snow].contains(input.light.weather)
        prepare(isDense: input.graphics.contains(.denseParticles))
        let isBuilding = progress.month > 0 && progress[.handover] == 0, isOutside = input.interior == nil
        for cloud in [dust, smoke] { cloud.update(isEvening: input.light.isEvening) }
        dust.root.isEnabled = isOn && isOutside && isBuilding && !isWet && progress[.excavation] > 0 && progress[.roof] < 1
        smoke.root.isEnabled = isOn && isOutside && isBuilding
        sparks.isEnabled = isOn && isOutside && progress[.foundation] == 1 && progress[.frame] < 1
        leaves.isEnabled = isOn && isOutside && !isWet && !input.light.isEvening && (9...11).contains(input.season)

        // The welder moves along the south edge as the floors go up.
        let share = (Float(progress.month) * 0.37).truncatingRemainder(dividingBy: 1)
        sparks.position = Vector(
            area.house.west + (area.house.east - area.house.west) * (0.15 + 0.7 * share), max(frameLevel, 0) * FacadeModule.height + 0.4, area.house.south - 0.4
        )
    }

    func advance(_ seconds: Double) {
        for cloud in [dust, smoke] { cloud.advance(Float(min(seconds, 0.1))) }
    }

    private func prepare(isDense: Bool) {
        guard self.isDense != isDense else { return }
        self.isDense = isDense
        let more: Float = isDense ? 1 : 0.45
        sparks.components.set(makeSparks(rate: 420 * more))
        leaves.components.set(makeLeaves(rate: 60 * more))
    }

    private func makeSparks(rate: Float) -> ParticleEmitterComponent {
        var emitter = ParticleEmitterComponent()
        emitter.emitterShape = .point
        emitter.timing = .repeating(warmUp: 0, emit: .init(duration: 0.9, variation: 0.5), idle: .init(duration: 1.3, variation: 0.9))
        emitter.speed = 4.2
        emitter.speedVariation = 2.6
        emitter.emissionDirection = Vector(0, 0.5, 1)
        emitter.mainEmitter.birthRate = rate
        emitter.mainEmitter.lifeSpan = 1.1
        emitter.mainEmitter.lifeSpanVariation = 0.5
        emitter.mainEmitter.size = 0.14
        emitter.mainEmitter.stretchFactor = 6
        emitter.mainEmitter.spreadingAngle = 1.1
        emitter.mainEmitter.acceleration = Vector(0, -9.8, 0)
        emitter.mainEmitter.blendMode = .additive
        emitter.mainEmitter.color = .evolving(start: .single(SceneColors.lamp.mixed(with: .white, 0.5)), end: .single(SceneColors.safety))
        return emitter
    }

    private func makeLeaves(rate: Float) -> ParticleEmitterComponent {
        var emitter = ParticleEmitterComponent()
        emitter.emitterShape = .box
        emitter.birthLocation = .volume
        emitter.emitterShapeSize = Vector(area.halfWidth * 2 + 40, 2, 30)
        emitter.speed = 0.5
        emitter.speedVariation = 0.4
        emitter.emissionDirection = Vector(1, -0.4, 0.3)
        emitter.mainEmitter.birthRate = rate
        emitter.mainEmitter.lifeSpan = 5.5
        emitter.mainEmitter.size = 0.26
        emitter.mainEmitter.sizeVariation = 0.06
        emitter.mainEmitter.spreadingAngle = 0.8
        emitter.mainEmitter.acceleration = Vector(0.14, -0.24, 0.03)
        emitter.mainEmitter.angularSpeed = 2.4
        emitter.mainEmitter.angularSpeedVariation = 2
        emitter.mainEmitter.opacityCurve = .quickFadeInOut
        emitter.mainEmitter.image = Self.leaf
        emitter.mainEmitter.color = .constant(.random(a: SceneColors.safety, b: SceneColors.leavesLight.mixed(with: SceneColors.safety, 0.45)))
        return emitter
    }

    private static let leaf = picture { context in
        context.setFillColor(UIColor.white.cgColor)
        context.move(to: CGPoint(x: 4, y: 32))
        context.addQuadCurve(to: CGPoint(x: 60, y: 32), control: CGPoint(x: 30, y: 2))
        context.addQuadCurve(to: CGPoint(x: 4, y: 32), control: CGPoint(x: 30, y: 62))
        context.fillPath()
    }

    private static func picture(_ paint: (CGContext) -> Void) -> TextureResource? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64), format: format).image { paint($0.cgContext) }.cgImage
        return image.flatMap { try? TextureResource(image: $0, options: .init(semantic: .color)) }
    }
}
