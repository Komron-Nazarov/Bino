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
        var stone = MeshWriter(), band = MeshWriter(), cloth = MeshWriter()
        var rubber = MeshWriter(), accent = MeshWriter(), asphalt = MeshWriter(), lines = MeshWriter()
        paving.ground(x: plot.x, z: plot.z, y: 0.0)

        // Raised planters between the paths, with seats along their edges.
        let stops = [plot.x.lowerBound - 1.6] + doors + [plot.x.upperBound + 1.6]
        for (index, pair) in zip(stops, stops.dropFirst()).enumerated() where pair.1 - pair.0 > 6.4 {
            let x = (pair.0 + 2.9)...(pair.1 - 2.9), long = x.upperBound - x.lowerBound, count = max(1, Int((long / 9).rounded()))
            for part in 0..<count {
                let left = x.lowerBound + long * Float(part) / Float(count) + (part == 0 ? 0 : 0.9), right = x.lowerBound + long * Float(part + 1) / Float(count) - (part == count - 1 ? 0 : 0.9)
                let isDeep = (part + index) % 2 == 0
                let rect = PlotRect(x: left...right, z: (south + (isDeep ? 4.2 : 6))...(plot.z.upperBound - (isDeep ? 2.6 : 1.4)))
                planter(rect, height: isDeep ? 0.5 : 0.36, seed: index * 7 + part, &stone, &garden, &wood)
            }
            let house = max(x.lowerBound, area.house.west + 0.4)...max(min(x.upperBound, area.house.east - 0.4), area.house.west + 0.5)
            if house.upperBound - house.lowerBound > 2 {
                garden.bed(PlotRect(x: house, z: (south + 0.75)...(south + 1.75)))
                bushes(PlotRect(x: house, z: (south + 0.75)...(south + 1.75)), y: 0.1, size: 0.42, seed: index + 40, &garden)
            }
        }
        for door in doors {
            // A dark carpet of small setts leads to every entrance.
            band.ground(x: (door - 1.7)...(door + 1.7), z: (south + 3)...plot.z.upperBound, y: 0.012)
            for side in [Float(-1), 1] {
                for z in [south + 4.4, south + 8.2, plot.z.upperBound - 1.2] { bollard(at: Vector(door + side * 2.1, 0, z), &metal, &lamps) }
            }
        }
        for x in stride(from: plot.x.lowerBound + 5, through: plot.x.upperBound - 5, by: 14) where !doors.contains(where: { abs($0 - x) < 2.6 }) { lamp(at: Vector(x, 0, plot.z.upperBound - 0.8), &metal, &lamps) }
        if self.house.look.shops { terrace(doors: doors, south: south, &wood, &metal, &cloth) }

        // Behind the house: playground between two lawns, parking at the edge.
        let back = (plot.z.lowerBound + 7.6)...(north - 3.4), middle = (plot.x.lowerBound + plot.x.upperBound) / 2
        for x in [(plot.x.lowerBound + 1)...(middle - 10), (middle + 10)...(plot.x.upperBound - 1)] {
            garden.lawn(PlotRect(x: x, z: back))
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
        try add(paving, materials.surface(.pavers, tint: SceneColors.pavers.mixed(with: .white, 0.28)), castsShadow: false)
        try add(band, materials.surface(.clinker, tint: SceneColors.pavers.mixed(with: .black, 0.42)), castsShadow: false)
        try add(stone, materials.surface(.limestone, tint: SceneColors.facadeStone.mixed(with: SceneColors.concrete, 0.4)))
        try add(cloth, materials.surface(.linen, tint: SceneColors.linen), castsShadow: false)
        try add(garden.grass, materials.surface(.grass, tint: SceneColors.lawn), castsShadow: false)
        try add(garden.soil, materials.surface(.soil, tint: SceneColors.soil.mixed(with: .black, 0.3)), castsShadow: false)
        try add(garden.kerb, materials.surface(.concrete, tint: SceneColors.concrete), castsShadow: false)
        try add(garden.hedge, materials.surface(.leaves, tint: SceneColors.leaves.mixed(with: .black, 0.3)))
        try add(garden.leaves, materials.foliage(tint: SceneColors.leaves), castsShadow: false)
        try add(rubber, materials.surface(.asphalt, tint: UIColor(red: 0.30, green: 0.42, blue: 0.50, alpha: 1)), castsShadow: false)
        try add(accent, materials.surface(.asphalt, tint: SceneColors.linen), castsShadow: false)
        try add(asphalt, materials.surface(.asphalt, tint: SceneColors.asphalt), castsShadow: false)
        try add(lines, materials.plain(SceneColors.marking), castsShadow: false)
        try add(wood, materials.surface(.wood, tint: SceneColors.trunk.mixed(with: SceneColors.linen, 0.35)))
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

    // A slim post with a ring of light under a small cap.
    private func lamp(at place: Vector, _ metal: inout MeshWriter, _ lamps: inout MeshWriter) {
        metal.cylinder(base: place, radius: 0.09, height: 0.12, sides: 12)
        metal.cylinder(base: place, radius: 0.045, height: 3.7, sides: 10)
        lamps.cylinder(base: place + Vector(0, 3.7, 0), radius: 0.11, height: 0.34, sides: 14)
        metal.cylinder(base: place + Vector(0, 4.04, 0), radius: 0.14, top: 0.13, height: 0.05, sides: 14)
    }

    private func bollard(at place: Vector, _ metal: inout MeshWriter, _ lamps: inout MeshWriter) {
        metal.cylinder(base: place, radius: 0.075, height: 0.72, sides: 12)
        lamps.cylinder(base: place + Vector(0, 0.72, 0), radius: 0.07, height: 0.09, sides: 12)
        metal.cylinder(base: place + Vector(0, 0.81, 0), radius: 0.08, height: 0.04, sides: 12)
    }

    private func planter(_ rect: PlotRect, height: Float, seed: Int, _ stone: inout MeshWriter, _ garden: inout GardenWriter, _ wood: inout MeshWriter) {
        let (x0, x1, z0, z1, w) = (rect.x.lowerBound, rect.x.upperBound, rect.z.lowerBound, rect.z.upperBound, Float(0.3))
        guard x1 - x0 > 2, z1 - z0 > 2 else { return }
        for z in [z0 + w / 2, z1 - w / 2] { stone.soft(centre: Vector((x0 + x1) / 2, height / 2, z), size: Vector(x1 - x0, height, w), bevel: 0.025) }
        for x in [x0 + w / 2, x1 - w / 2] { stone.soft(centre: Vector(x, height / 2, (z0 + z1) / 2), size: Vector(w, height, z1 - z0 - 2 * w), bevel: 0.025) }
        garden.grass.ground(x: (x0 + w)...(x1 - w), z: (z0 + w)...(z1 - w), y: height - 0.07)
        bushes(PlotRect(x: (x0 + 0.6)...(x1 - 0.6), z: (z0 + 0.5)...(z0 + 1.7)), y: height - 0.05, size: 0.5, seed: seed, &garden)
        // Slatted seat on the street side.
        let long = min(x1 - x0 - 0.8, 4)
        for offset in [Float(0.02), 0.17, 0.32, 0.47] {
            wood.soft(centre: Vector((x0 + x1) / 2, height + 0.05, z1 - offset), size: Vector(long, 0.05, 0.125), bevel: 0.012)
        }
    }

    // Loose low plants of different heights instead of a clipped line.
    private func bushes(_ rect: PlotRect, y: Float, size: Float, seed: Int, _ garden: inout GardenWriter) {
        var random = NoiseGenerator(state: UInt64(seed) &* 6_151 &+ 17)
        let width = rect.x.upperBound - rect.x.lowerBound, depth = rect.z.upperBound - rect.z.lowerBound
        for index in 0..<Int(width / 0.55) {
            let centre = Vector(rect.x.lowerBound + (Float(index) + random.next()) * 0.55, y, rect.z.lowerBound + depth * (0.15 + 0.7 * random.next()))
            let tall = size * (0.55 + random.next() * 0.9), radius = Vector(0.36, tall, 0.36)
            TreeModule.cover(centre: centre + Vector(0, tall * 0.55, 0), radius: radius, middle: centre - Vector(0, 0.4, 0), count: 11, size: 0.46, seed: seed * 31 + index, into: &garden.leaves)
        }
    }

    // Tables and parasols in front of the cafe.
    private func terrace(doors: [Float], south: Float, _ wood: inout MeshWriter, _ metal: inout MeshWriter, _ cloth: inout MeshWriter) {
        guard let door = doors.last else { return }
        for index in 0..<3 {
            let place = Vector(door + 3.4 + Float(index) * 2.5, 0, south + 2.9)
            metal.cylinder(base: place, radius: 0.24, height: 0.03, sides: 14)
            metal.cylinder(base: place, radius: 0.03, height: index == 1 ? 0.74 : 2.5, sides: 8)
            wood.cylinder(base: place + Vector(0, 0.72, 0), radius: 0.38, height: 0.035, sides: 20)
            if index != 1 {
                for part in 0..<8 {
                    let (a, b) = (Float(part) / 8 * 2 * .pi, Float(part + 1) / 8 * 2 * .pi), top = place + Vector(0, 2.65, 0)
                    let (p, q) = (place + Vector(sin(a) * 1.35, 2.25, cos(a) * 1.35), place + Vector(sin(b) * 1.35, 2.25, cos(b) * 1.35))
                    cloth.triangle(top, p, q)
                    cloth.triangle(top, q, p)
                }
            }
            for side in [Float(-0.72), 0.72] {
                wood.soft(centre: place + Vector(side, 0.45, 0), size: Vector(0.44, 0.05, 0.44), bevel: 0.015)
                wood.soft(centre: place + Vector(side * 1.27, 0.72, 0), size: Vector(0.05, 0.42, 0.42), bevel: 0.015)
                for x in [Float(-0.17), 0.17] { for z in [Float(-0.17), 0.17] { metal.cylinder(base: place + Vector(side + x, 0, z), radius: 0.014, height: 0.44, sides: 6) } }
            }
        }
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
