import BinoCore
import RealityKit
import UIKit

// Everything around the house: ground, roads, neighbours, trees, cars and hills.
@MainActor
final class SiteEnvironment {
    let root = Entity()
    private let materials: SceneMaterials
    private var generator = NoiseGenerator(state: 77)

    private struct Area {
        let x: ClosedRange<Float>
        let z: ClosedRange<Float>

        func contains(_ point: SIMD2<Float>, margin: Float = 0) -> Bool {
            point.x > x.lowerBound - margin && point.x < x.upperBound + margin
                && point.y > z.lowerBound - margin && point.y < z.upperBound + margin
        }
    }

    private static let roadWidth: Float = 9
    private static let walkWidth: Float = 3

    init(house: House, materials: SceneMaterials) throws {
        self.materials = materials
        let halfX = Float(house.parts.map { abs($0.x) + max($0.width, $0.depth) / 2 }.max() ?? 20)
        let north = Float(house.parts.map { $0.z - max($0.width, $0.depth) / 2 }.min() ?? -20)
        let south = Float(house.southEdge)
        let plot = Area(x: (-halfX - 13)...(halfX + 13), z: (north - 20)...(south + 13))
        let southRoad = south + 13 + Self.walkWidth + Self.roadWidth / 2
        let eastRoad = plot.x.upperBound + Self.walkWidth + Self.roadWidth / 2

        try addGround(plot: plot, house: house)
        try addRoads(alongX: [southRoad, plot.z.lowerBound - 12], alongZ: [eastRoad, plot.x.lowerBound - 12], plot: plot)
        let blocks = try addNeighbours(house: house, plot: plot)
        try addTrees(plot: plot, southRoad: southRoad, eastRoad: eastRoad, blocks: blocks)
        try addCars(southRoad: southRoad, eastRoad: eastRoad, halfX: halfX)
        try addHills()
    }

    // The opening shot looks from the south-east; nothing tall may stand in front of it.
    private static func blocksView(_ x: Float, _ z: Float) -> Bool {
        x > 0 && z > 0 && abs(atan2(x, z) - CameraRig.openingYaw) < 0.42 && length(SIMD2(x, z)) < 230
    }

    private static func haze(at distance: Float) -> CGFloat { CGFloat(min(max((distance - 120) / 900, 0), 0.8)) }

    private func add(_ writer: MeshWriter, _ material: any RealityKit.Material, castsShadow: Bool = true) throws {
        guard !writer.isEmpty else { return }
        let entity = ModelEntity(mesh: try writer.mesh(), materials: [material])
        if !castsShadow { entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
        root.addChild(entity)
    }

    private func addGround(plot: Area, house: House) throws {
        // Wider rings fade into the haze.
        let radii: [Float] = [0, 190, 300, 430, 600, 850, 1_400]
        for (index, inner) in radii.dropLast().enumerated() {
            var grass = MeshWriter()
            grass.ring(inner: inner, outer: radii[index + 1], y: -0.05)
            let tint = SceneColors.grass.mixed(with: SceneColors.hills, Self.haze(at: inner))
            try add(grass, materials.surface(.grass, tint: tint), castsShadow: false)
        }

        var paving = MeshWriter()
        for part in house.parts where part.baseFloor == 0 {
            let shape = HouseAssembly.outline(part)
            let turn = simd_quatf(angle: Float(part.rotation) * .pi / 180, axis: Vector(0, 1, 0))
            let outline = FacadeModule.outline(of: shape, y: 0.02 + Float(part.id) * 0.001, grow: 4)
            paving.cap(outline.map { turn.act($0) + Vector(Float(part.x), 0, Float(part.z)) })
        }
        paving.ground(x: -2.5...2.5, z: Float(house.southEdge)...plot.z.upperBound, y: 0.015)
        paving.ground(x: plot.x.lowerBound...plot.x.upperBound, z: (plot.z.upperBound - 4)...(plot.z.upperBound - 1.5), y: 0.012)
        try add(paving, materials.surface(.stone, tint: SceneColors.paving), castsShadow: false)
    }

    private func addRoads(alongX: [Float], alongZ: [Float], plot: Area) throws {
        var asphalt = MeshWriter(), walk = MeshWriter(), marking = MeshWriter()
        let reach: Float = 700, half = Self.roadWidth / 2
        for z in alongX {
            asphalt.ground(x: -reach...reach, z: (z - half)...(z + half), y: 0)
            for side in [z - half - Self.walkWidth, z + half] { walk.ground(x: -reach...reach, z: side...(side + Self.walkWidth), y: -0.01) }
            for x in stride(from: Float(-240), to: 240, by: 9) where !alongZ.contains(where: { abs($0 - x) < half + 5 }) {
                marking.ground(x: x...(x + 4), z: (z - 0.09)...(z + 0.09), y: 0.03)
            }
        }
        for x in alongZ {
            asphalt.ground(x: (x - half)...(x + half), z: -reach...reach, y: 0.005)
            for side in [x - half - Self.walkWidth, x + half] { walk.ground(x: side...(side + Self.walkWidth), z: -reach...reach, y: -0.015) }
            for z in stride(from: Float(-240), to: 240, by: 9) where !alongX.contains(where: { abs($0 - z) < half + 5 }) {
                marking.ground(x: (x - 0.09)...(x + 0.09), z: z...(z + 4), y: 0.03)
            }
            for z in alongX {
                for stripe in stride(from: -half + 0.6, to: half - 0.4, by: 1.1) {
                    marking.ground(x: (x + stripe)...(x + stripe + 0.55), z: (z - half - 3.4)...(z - half - 0.6), y: 0.03)
                    marking.ground(x: (x - half - 3.4)...(x - half - 0.6), z: (z + stripe)...(z + stripe + 0.55), y: 0.03)
                }
            }
        }
        try add(asphalt, materials.surface(.asphalt, tint: SceneColors.asphalt), castsShadow: false)
        try add(walk, materials.surface(.concrete, tint: SceneColors.paving), castsShadow: false)
        try add(marking, materials.plain(SceneColors.marking), castsShadow: false)
    }

    private func addNeighbours(house: House, plot: Area) throws -> [Area] {
        var areas: [Area] = []
        var walls: [SIMD2<Int>: MeshWriter] = [:]
        var roofs = MeshWriter()
        func block(x: Float, z: Float, width: Float, depth: Float, floors: Int, tone: Int) {
            let height = Float(floors) * FacadeModule.height
            let ring = Int(max(abs(x), abs(z)) / 140)
            for face in MeshWriter.boxFaces(centre: Vector(x, height / 2, z), size: Vector(width, height, depth)) {
                walls[SIMD2(tone, ring), default: MeshWriter()].panel(face, 0...face.width, 0...height)
            }
            roofs.cap([
                Vector(x - width / 2, height, z + depth / 2), Vector(x + width / 2, height, z + depth / 2),
                Vector(x + width / 2, height, z - depth / 2), Vector(x - width / 2, height, z - depth / 2)
            ])
            roofs.box(centre: Vector(x, height + 0.9, z), size: Vector(min(width * 0.3, 6), 1.8, min(depth * 0.3, 4)))
            areas.append(Area(x: (x - width / 2)...(x + width / 2), z: (z - depth / 2)...(z + depth / 2)))
        }
        // The same neighbour that shades southern windows in the sun calculation.
        let neighbourFloors = Int(House.neighbourHeight / House.floorHeight)
        block(x: 0, z: Float(house.neighbourNorthEdge) + 7, width: 54, depth: 14, floors: neighbourFloors, tone: 0)

        let spacing: Float = 62
        for row in -6...6 {
            for column in -6...6 {
                let x = Float(column) * spacing + (generator.next() - 0.5) * 12
                let z = Float(row) * spacing + (generator.next() - 0.5) * 12
                let width = 20 + generator.next() * 24, depth = 12 + generator.next() * 5
                let isTurned = generator.next() > 0.55
                let size = isTurned ? SIMD2(depth, width) : SIMD2(width, depth)
                let isClear = !plot.contains(SIMD2(x, z), margin: 26 + max(size.x, size.y) / 2)
                    && abs(z - Float(house.neighbourNorthEdge) - 7) > 24 + size.y / 2
                guard isClear, !Self.blocksView(x, z), generator.next() > 0.18 else { continue }
                block(x: x, z: z, width: size.x, depth: size.y, floors: 3 + Int(generator.next() * 7), tone: Int(generator.next() * 3.99))
            }
        }
        let tints = ["PlasterMilk", "PlasterSandstone", "PlasterWarmGray", "PlasterLimestone"]
        for (key, writer) in walls { try add(writer, try simpleFacade(tint: tints[key.x], haze: Self.haze(at: Float(key.y) * 140))) }
        try add(roofs, materials.surface(.concrete, tint: SceneColors.concrete))
        return areas
    }

    // Windows of distant houses are painted, not modelled.
    private func simpleFacade(tint: String, haze: CGFloat) throws -> PhysicallyBasedMaterial {
        let size = 256
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        func draw(wall: UIColor, glass: UIColor, frame: UIColor) -> CGImage? {
            UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { context in
                wall.setFill()
                context.fill(CGRect(x: 0, y: 0, width: size, height: size))
                let window = CGRect(x: 66, y: 48, width: 124, height: 128)
                frame.setFill()
                context.fill(window.insetBy(dx: -8, dy: -8))
                glass.setFill()
                context.fill(window)
                frame.setFill()
                context.fill(CGRect(x: 136, y: 48, width: 7, height: 128))
                wall.mixed(with: .black, 0.12).setFill()
                context.fill(CGRect(x: 0, y: 246, width: size, height: 10))
            }.cgImage
        }
        let wall = (Materials.all.first { $0.id == tint }.map { UIColor($0.color) } ?? .lightGray).mixed(with: SceneColors.hills.mixed(with: .white, 0.3), haze)
        var material = materials.plain(.white, roughness: 1)
        if let color = draw(wall: wall, glass: SceneColors.glass.mixed(with: SceneColors.haze, 0.12 + haze), frame: wall.mixed(with: .white, 0.5)) {
            material.baseColor = .init(texture: .init(try TextureResource(image: color, options: .init(semantic: .color))))
        }
        if let map = draw(wall: .init(white: 0.9, alpha: 1), glass: .init(white: 0.15, alpha: 1), frame: .init(white: 0.7, alpha: 1)) {
            material.roughness = .init(texture: .init(try TextureResource(image: map, options: .init(semantic: .scalar))))
        }
        material.textureCoordinateTransform = .init(scale: SIMD2(repeating: 1 / FacadeModule.height))
        return material
    }

    private func addTrees(plot: Area, southRoad: Float, eastRoad: Float, blocks: [Area]) throws {
        var places: [(position: Vector, size: Float)] = []
        func plant(_ x: Float, _ z: Float, _ size: Float) {
            places.append((Vector(x, 0, z), size * (0.8 + generator.next() * 0.45)))
        }
        let offset = Self.roadWidth / 2 + Self.walkWidth + 1.4
        for position in stride(from: Float(-170), to: 170, by: 9.5) {
            if abs(position - eastRoad) > 10 {
                plant(position, southRoad + offset, 1)
                if !plot.contains(SIMD2(position, plot.z.upperBound - 1)) || abs(position) > 5 { plant(position, southRoad - offset, 0.8) }
            }
            if abs(position - southRoad) > 10 { plant(eastRoad + offset, position, 1) }
        }
        for _ in 0..<520 {
            let point = SIMD2((generator.next() - 0.5) * 560, (generator.next() - 0.5) * 560)
            let isOnRoad = abs(point.y - southRoad) < 9 || abs(point.x - eastRoad) < 9
                || abs(point.y - plot.z.lowerBound + 12) < 9 || abs(point.x - plot.x.lowerBound + 12) < 9
            guard !isOnRoad, !Self.blocksView(point.x, point.y), !plot.contains(point, margin: 1), !blocks.contains(where: { $0.contains(point, margin: 4) }) else { continue }
            plant(point.x, point.y, 1.05)
        }
        for index in 0..<14 {
            let share = Float(index) / 13
            let x = plot.x.lowerBound + 4 + share * (plot.x.upperBound - plot.x.lowerBound - 8)
            plant(x, plot.z.lowerBound + 4 + generator.next() * 6, 0.75)
        }
        for variant in 0..<3 {
            var trunk = MeshWriter(), crown = MeshWriter()
            trunk.cylinder(base: .zero, radius: 0.17, top: 0.1, height: 2.6, sides: 6)
            let offsets: [(Vector, Float)] = [
                (Vector(0, 4.3, 0), 1.9), (Vector(1.0, 3.7, 0.5), 1.35), (Vector(-0.9, 3.8, 0.6), 1.3), (Vector(0.1, 3.6, -1.1), 1.35)
            ]
            for (index, item) in offsets.enumerated() {
                let stretch: Float = variant == 1 ? 1.35 : 0.95
                crown.blob(
                    centre: item.0 * Vector(1, variant == 1 ? 1.1 : 1, 1), radius: Vector(item.1, item.1 * stretch, item.1),
                    seed: index + variant * 7
                )
            }
            let mine = places.enumerated().filter { $0.offset % 3 == variant }.map { item in
                Transform(
                    scale: Vector(repeating: item.element.size * 1.05),
                    rotation: simd_quatf(angle: Float(item.offset) * 1.7, axis: Vector(0, 1, 0)), translation: item.element.position
                ).matrix
            }
            let tint = SceneColors.leaves.mixed(with: SceneColors.leavesLight, CGFloat(variant) * 0.5)
            try addInstances(trunk, materials.surface(.wood, tint: SceneColors.trunk), mine)
            try addInstances(crown, materials.surface(.leaves, tint: tint), mine)
        }
    }

    private func addInstances(_ writer: MeshWriter, _ material: any RealityKit.Material, _ transforms: [float4x4]) throws {
        guard let copies = try Copies(writer, material: material, at: transforms) else { return }
        root.addChild(copies.entity)
    }

    private func addCars(southRoad: Float, eastRoad: Float, halfX: Float) throws {
        var body = MeshWriter(), cabin = MeshWriter(), wheels = MeshWriter()
        body.box(centre: Vector(0, 0.62, 0), size: Vector(4.3, 0.62, 1.78))
        body.box(centre: Vector(-0.2, 1.38, 0), size: Vector(2.1, 0.06, 1.5))
        cabin.box(centre: Vector(-0.2, 1.13, 0), size: Vector(2.3, 0.46, 1.6))
        for x in [Float(-1.35), 1.35] {
            wheels.box(centre: Vector(x, 0.32, 0), size: Vector(0.62, 0.62, 1.84))
        }
        let quarter = simd_quatf(angle: .pi / 2, axis: Vector(0, 1, 0)), straight = simd_quatf(angle: 0, axis: Vector(0, 1, 0))
        var places: [Transform] = []
        for index in 0..<16 {
            let along = Float(index) * 23 - 170 + generator.next() * 9
            let lane: Float = index % 2 == 0 ? 2.2 : -2.2
            places.append(Transform(rotation: straight, translation: Vector(along, 0, southRoad + lane)))
            if index % 2 == 0 { places.append(Transform(rotation: quarter, translation: Vector(eastRoad + lane, 0, along))) }
        }
        let paints = ["PlasterMilk", "MetalSteel", "BrickDarkClinker", "MetalGraphite"]
        for (index, paint) in paints.enumerated() {
            let mine = places.enumerated().filter { $0.offset % paints.count == index }.map(\.element.matrix)
            let color = Materials.all.first { $0.id == paint }.map { UIColor($0.color) } ?? .gray
            try addInstances(body, materials.plain(color, roughness: 0.3, metallic: 0.2), mine)
        }
        try addInstances(cabin, materials.glass(tint: SceneColors.glass), places.map(\.matrix))
        try addInstances(wheels, materials.plain(SceneColors.asphalt.mixed(with: .black, 0.6)), places.map(\.matrix))
    }

    private func addHills() throws {
        for (layer, radius) in [Float(1_000), 1_250].enumerated() {
            var hills = MeshWriter()
            let steps = 160
            func top(_ index: Int) -> Vector {
                let angle = Float(index % steps) / Float(steps) * 2 * .pi
                let wave = 0.5 + 0.22 * sin(angle * 5 + Float(layer)) + 0.16 * sin(angle * 13 + 2) + 0.09 * sin(angle * 31) + 0.05 * sin(angle * 67)
                let northern = 0.55 + 0.45 * cos(angle)
                let height = (60 + Float(layer) * 90) * wave * (0.35 + northern)
                return Vector(sin(angle) * radius, height, -cos(angle) * radius)
            }
            for index in 0..<steps {
                let a = top(index), b = top(index + 1)
                hills.quad(Vector(a.x, -20, a.z), Vector(b.x, -20, b.z), b, a)
            }
            var material = UnlitMaterial(color: SceneColors.hills.mixed(with: SceneColors.skyTop, 0.25 + 0.4 * CGFloat(layer)))
            material.faceCulling = .none
            try add(hills, material, castsShadow: false)
        }
    }
}
