import BinoCore
import RealityKit
import UIKit

// Yard of the showpiece house: paths to every entrance, lawns in kerbs, hedges, a playground and parking.
@MainActor
struct ShowpieceYard {
    let house: House
    let area: PlotArea
    let materials: SceneMaterials

    static func entrances(_ house: House) -> [Float] {
        house.parts.filter { $0.baseFloor == 0 && !$0.sides.isEmpty }.map { part in
            let face = FacadeModule.faces(of: HouseAssembly.outline(part))[0], bays = FacadeModule.bayCount(face)
            return Float(part.x) - Float(part.width) / 2 + (Float(bays / 2) + 0.5) * face.width / Float(bays)
        }
    }

    func build() throws -> Entity {
        let root = Entity(), plot = area.plot, south = Float(house.southEdge), north = area.house.north, doors = Self.entrances(house).sorted()
        var garden = GardenWriter(), paving = MeshWriter(), wood = MeshWriter(), metal = MeshWriter(), lamps = MeshWriter()
        var rubber = MeshWriter(), accent = MeshWriter(), asphalt = MeshWriter(), lines = MeshWriter()
        paving.ground(x: plot.x, z: plot.z, y: 0.0)

        // Between the paths, in front of the house.
        let stops = [plot.x.lowerBound - 1.6] + doors + [plot.x.upperBound + 1.6]
        for (index, pair) in zip(stops, stops.dropFirst()).enumerated() where pair.1 - pair.0 > 6.4 {
            let x = (pair.0 + 2.6)...(pair.1 - 2.6)
            garden.lawn(PlotRect(x: x, z: (south + 3.6)...(plot.z.upperBound - 1.6)))
            garden.hedge(from: SIMD2(x.lowerBound + 0.5, plot.z.upperBound - 2.2), to: SIMD2(x.upperBound - 0.5, plot.z.upperBound - 2.2), seed: index)
            let house = max(x.lowerBound, area.house.west + 0.4)...max(min(x.upperBound, area.house.east - 0.4), area.house.west + 0.5)
            if house.upperBound - house.lowerBound > 2 {
                garden.bed(PlotRect(x: house, z: (south + 0.35)...(south + 1.35)))
                garden.hedge(from: SIMD2(house.lowerBound + 0.3, south + 0.85), to: SIMD2(house.upperBound - 0.3, south + 0.85), height: 0.55, width: 0.7, seed: index + 20)
            }
        }
        for door in doors {
            for side in [Float(-1), 1] {
                let x = door + side * 2.15
                bench(at: Vector(x, 0, south + 7.5), alongZ: true, &wood, &metal)
                lamp(at: Vector(x, 0, south + 4.4), &metal, &lamps)
                lamp(at: Vector(x, 0, plot.z.upperBound - 1.4), &metal, &lamps)
            }
        }

        // Behind the house: playground between two lawns, parking at the edge.
        let back = (plot.z.lowerBound + 7.6)...(north - 3.4), middle = (plot.x.lowerBound + plot.x.upperBound) / 2
        for x in [(plot.x.lowerBound + 1)...(middle - 10), (middle + 10)...(plot.x.upperBound - 1)] {
            garden.lawn(PlotRect(x: x, z: back))
            garden.hedge(from: SIMD2(x.lowerBound + 0.5, back.lowerBound + 0.6), to: SIMD2(x.upperBound - 0.5, back.lowerBound + 0.6), seed: Int(x.lowerBound))
        }
        rubber.ground(x: (middle - 8.4)...(middle + 8.4), z: back, y: 0.03)
        let play = Vector(middle, 0, (back.lowerBound + back.upperBound) / 2)
        for (offset, radius) in [(Float(-4), Float(2.6)), (3.6, 3.1)] {
            accent.cap((0..<28).map { index in
                let angle = Float(index) / 28 * 2 * .pi
                return play + Vector(offset + sin(angle) * radius, 0.036, cos(angle) * radius)
            })
        }
        playground(at: play, wood: &wood, metal: &metal, accent: &accent)
        asphalt.ground(x: plot.x, z: (plot.z.lowerBound + 0.4)...(plot.z.lowerBound + 6.8), y: 0.02)
        for x in stride(from: plot.x.lowerBound + 2, through: plot.x.upperBound - 2, by: 2.7) {
            lines.ground(x: (x - 0.06)...(x + 0.06), z: (plot.z.lowerBound + 0.8)...(plot.z.lowerBound + 5.8), y: 0.03)
        }
        for x in [middle - 9.4, middle + 9.4] {
            lamp(at: Vector(x, 0, back.lowerBound + 1), &metal, &lamps)
            lamp(at: Vector(x, 0, back.upperBound - 1), &metal, &lamps)
            bench(at: Vector(x, 0, play.z), alongZ: true, &wood, &metal)
        }

        func add(_ writer: MeshWriter, _ material: any RealityKit.Material, castsShadow: Bool = true) throws {
            guard !writer.isEmpty else { return }
            let entity = ModelEntity(mesh: try writer.mesh(), materials: [material])
            if !castsShadow { entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
            root.addChild(entity)
        }
        try add(paving, materials.surface(.flagstone, tint: SceneColors.paving), castsShadow: false)
        try add(garden.grass, materials.surface(.grass, tint: SceneColors.lawn), castsShadow: false)
        try add(garden.soil, materials.surface(.soil, tint: SceneColors.soil.mixed(with: .black, 0.3)), castsShadow: false)
        try add(garden.kerb, materials.surface(.concrete, tint: SceneColors.concrete), castsShadow: false)
        try add(garden.hedge, materials.surface(.leaves, tint: SceneColors.leaves.mixed(with: .black, 0.3)))
        try add(garden.leaves, materials.foliage(tint: SceneColors.leaves), castsShadow: false)
        try add(rubber, materials.surface(.asphalt, tint: SceneColors.fabricAccent.mixed(with: SceneColors.paving, 0.35)), castsShadow: false)
        try add(accent, materials.surface(.asphalt, tint: SceneColors.linen), castsShadow: false)
        try add(asphalt, materials.surface(.asphalt, tint: SceneColors.asphalt), castsShadow: false)
        try add(lines, materials.plain(SceneColors.marking), castsShadow: false)
        try add(wood, materials.material("WoodLarch"))
        try add(metal, materials.material("MetalGraphite"))
        try add(lamps, UnlitMaterial(color: SceneColors.lamp.mixed(with: .white, 0.3)), castsShadow: false)
        return root
    }

    private func bench(at place: Vector, alongZ: Bool, _ wood: inout MeshWriter, _ metal: inout MeshWriter) {
        func size(_ long: Float, _ y: Float, _ short: Float) -> Vector { alongZ ? Vector(short, y, long) : Vector(long, y, short) }
        for offset in [Float(-0.17), 0, 0.17] {
            wood.soft(centre: place + Vector(alongZ ? offset : 0, 0.46, alongZ ? 0 : offset), size: size(1.9, 0.05, 0.14), bevel: 0.012)
        }
        for end in [Float(-0.75), 0.75] { metal.box(centre: place + (alongZ ? Vector(0, 0.22, end) : Vector(end, 0.22, 0)), size: size(0.07, 0.44, 0.44)) }
    }

    private func lamp(at place: Vector, _ metal: inout MeshWriter, _ lamps: inout MeshWriter) {
        metal.cylinder(base: place, radius: 0.05, height: 3.2, sides: 8)
        metal.cylinder(base: place + Vector(0, 3.42, 0), radius: 0.3, top: 0.26, height: 0.05, sides: 14)
        lamps.cylinder(base: place + Vector(0, 3.2, 0), radius: 0.1, height: 0.22, sides: 10)
    }

    private func playground(at play: Vector, wood: inout MeshWriter, metal: inout MeshWriter, accent: inout MeshWriter) {
        let tower = play + Vector(-4, 0, 0)
        for x in [Float(-0.8), 0.8] { for z in [Float(-0.8), 0.8] { wood.box(centre: tower + Vector(x, 1.5, z), size: Vector(0.12, 3, 0.12)) } }
        wood.box(centre: tower + Vector(0, 1.4, 0), size: Vector(1.7, 0.1, 1.7))
        wood.quad(tower + Vector(-1.1, 2.9, 1.1), tower + Vector(1.1, 2.9, 1.1), tower + Vector(1.1, 3.6, 0), tower + Vector(-1.1, 3.6, 0))
        wood.quad(tower + Vector(1.1, 2.9, -1.1), tower + Vector(-1.1, 2.9, -1.1), tower + Vector(-1.1, 3.6, 0), tower + Vector(1.1, 3.6, 0))
        let (top, end) = (tower + Vector(0.85, 1.42, 0), tower + Vector(3.1, 0.25, 0))
        accent.quad(top + Vector(0, 0, 0.3), end + Vector(0, 0, 0.3), end + Vector(0, 0, -0.3), top + Vector(0, 0, -0.3))
        for z in [Float(-0.32), 0.32] { metal.quad(top + Vector(0, 0, z), end + Vector(0, 0, z), end + Vector(0, 0.18, z), top + Vector(0, 0.18, z)) }
        let swing = play + Vector(4.2, 0, 0)
        metal.box(centre: swing + Vector(0, 2.3, 0), size: Vector(3.6, 0.09, 0.09))
        for x in [Float(-1.8), 1.8] { for z in [Float(-0.7), 0.7] {
            let foot = swing + Vector(x, 0, z), head = swing + Vector(x, 2.3, 0)
            metal.quad(foot + Vector(-0.05, 0, 0), foot + Vector(0.05, 0, 0), head + Vector(0.05, 0, 0), head + Vector(-0.05, 0, 0))
            metal.quad(foot + Vector(0.05, 0, 0), foot + Vector(-0.05, 0, 0), head + Vector(-0.05, 0, 0), head + Vector(0.05, 0, 0))
        } }
        for x in [Float(-0.8), 0.8] {
            for side in [Float(-0.24), 0.24] { metal.box(centre: swing + Vector(x + side, 1.4, 0), size: Vector(0.02, 1.8, 0.02)) }
            wood.box(centre: swing + Vector(x, 0.5, 0), size: Vector(0.55, 0.05, 0.24))
        }
    }
}
