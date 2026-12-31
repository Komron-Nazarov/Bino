import BinoCore
import RealityKit
import UIKit

// Lamps by the house. Only the sun casts shadows.
@MainActor
final class EveningLights {
    let root = Entity()
    private let facade = Entity(), yard = Entity(), fill = Entity()

    init(house: House, area: PlotArea, materials: SceneMaterials) throws {
        let width = area.house.east - area.house.west, height = Float(house.height)
        let count = 2
        for index in 0..<count {
            let x = area.house.west + (Float(index) + 0.5) / Float(count) * width
            facade.addChild(Self.spot(from: Vector(x, 0.4, area.house.south + 9), to: Vector(x, height * 0.55, area.house.south), height: height))
        }
        let z = (area.house.north + area.house.south) / 2
        facade.addChild(Self.spot(from: Vector(area.house.east + 9, 0.4, z), to: Vector(area.house.east, height * 0.55, z), height: height))

        let plot = area.plot
        var spots: [float4x4] = []
        for (index, share) in [Float(0.14), 0.38, 0.62, 0.86].enumerated() {
            let place = Vector(plot.x.lowerBound + share * (plot.x.upperBound - plot.x.lowerBound), 0.19, plot.z.upperBound - 5)
            spots.append(Transform(translation: place).matrix)
            // Two real lamps light the facade and the trees, the rest is painted on the ground.
            guard index == 1 || index == 2 else { continue }
            let lamp = Entity()
            lamp.components.set(PointLightComponent(color: SceneColors.lamp, intensity: 420_000, attenuationRadius: 30))
            lamp.position = Vector(plot.x.lowerBound + share * (plot.x.upperBound - plot.x.lowerBound), 3.9, plot.z.upperBound - 5)
            yard.addChild(lamp)
        }
        if let copies = try Copies(NightPainter.poolMesh(radius: 7), material: materials.lightPool, at: spots) { yard.addChild(copies.entity) }
        // Keeps the ground readable after sunset.
        let sky = fill
        sky.components.set(DirectionalLightComponent(color: SceneColors.sun.mixed(with: .white, 0.5), intensity: 420))
        sky.look(at: .zero, from: Vector(-40, 90, 60), relativeTo: nil)
        root.addChild(sky)
        root.addChild(facade)
        root.addChild(yard)
    }

    func update(_ light: LightOptions, isFinished: Bool) {
        fill.isEnabled = light.isEvening
        facade.isEnabled = light.isEvening && light.facade && isFinished
        yard.isEnabled = light.isEvening && light.yard && isFinished
    }

    private static func spot(from start: Vector, to end: Vector, height: Float) -> Entity {
        let light = Entity()
        light.components.set(SpotLightComponent(
            color: SceneColors.lamp, intensity: 90_000 + 6_000 * height, innerAngleInDegrees: 35, outerAngleInDegrees: 75,
            attenuationRadius: height * 1.3 + 14
        ))
        light.look(at: end, from: start, relativeTo: nil)
        return light
    }
}
