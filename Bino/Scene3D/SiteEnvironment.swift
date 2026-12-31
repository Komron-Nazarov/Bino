import BinoCore
import RealityKit
import UIKit

// Everything around the house: ground, roads, neighbours, trees, cars and hills.
@MainActor
final class SiteEnvironment {
    let root = Entity()
    private let materials: SceneMaterials
    private var generator = NoiseGenerator(state: 77)

    private var facades: [ModelEntity] = []
    private let distant = Entity()
    private var pools: Entity?
    private var lamps: [(entity: ModelEntity, day: any RealityKit.Material, night: any RealityKit.Material)] = []

    private(set) var obstacles: [(area: PlotRect, height: Float)] = []

    // Middle lines: two along x, then two along z.
    let roads: SIMD4<Float>
    private static let roadWidth: Float = 9
    private static let walkWidth: Float = 3

    init(house: House, area: PlotArea, materials: SceneMaterials) throws {
        self.materials = materials
        let halfX = area.halfWidth, south = Float(house.southEdge), plot = area.plot
        let southRoad = south + 13 + Self.walkWidth + Self.roadWidth / 2
        let eastRoad = plot.x.upperBound + Self.walkWidth + Self.roadWidth / 2

        root.addChild(distant)
        roads = SIMD4(southRoad, plot.z.lowerBound - 12, eastRoad, plot.x.lowerBound - 12)
        try addGround(plot: plot, roads: (southRoad, plot.z.lowerBound - 12, eastRoad, plot.x.lowerBound - 12))
        try addRoads(alongX: [southRoad, plot.z.lowerBound - 12], alongZ: [eastRoad, plot.x.lowerBound - 12], plot: plot)
        let blocks = try addNeighbours(house: house, plot: plot)
        let lawns = try addGardens(plot: plot, blocks: blocks)
        try addTrees(lawns: lawns, plot: plot, southRoad: southRoad, eastRoad: eastRoad, blocks: blocks)
        try addCars(southRoad: southRoad, eastRoad: eastRoad, halfX: halfX)
        try addStreet(southRoad: southRoad, eastRoad: eastRoad, plot: plot, blocks: blocks)
        try addMountains()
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

    private func addGround(plot: PlotRect, roads: (south: Float, north: Float, east: Float, west: Float)) throws {
        // The plot itself is left open, the pit goes below the ground.
        let reach: Float = 190
        var near = MeshWriter()
        near.ground(x: -reach...reach, z: -reach...plot.z.lowerBound, y: -0.05)
        near.ground(x: -reach...reach, z: plot.z.upperBound...reach, y: -0.05)
        near.ground(x: -reach...plot.x.lowerBound, z: plot.z, y: -0.05)
        near.ground(x: plot.x.upperBound...reach, z: plot.z, y: -0.05)
        try add(near, materials.surface(.flagstone, tint: SceneColors.paving.mixed(with: SceneColors.asphalt, 0.3)), castsShadow: false)
        // Rolling land beyond the last houses. Roads keep a flat corridor.
        let radii: [Float] = [reach - 5, 300, 430, 600, 800, 1_050]
        for (index, inner) in radii.dropLast().enumerated() {
            let outer = radii[index + 1], rows = index < 2 ? 2 : 8
            var land = MeshWriter()
            land.grid(columns: 120, rows: rows) { column, row in
                let angle = Float(column) / 120 * 2 * .pi, radius = inner + (outer - inner) * Float(row) / Float(rows)
                let x = sin(angle) * radius, z = -cos(angle) * radius
                let gap = min(abs(z - roads.south), abs(z - roads.north), abs(x - roads.east), abs(x - roads.west))
                let rise = simd_smoothstep(Float(540), 900, radius) * simd_smoothstep(Float(12), 110, gap)
                let wave = sin(x * 0.011 + 1) * cos(z * 0.013) + 0.5 * sin(x * 0.027 - z * 0.019) + 0.25 * cos(x * 0.05 + z * 0.043)
                return Vector(x, -0.09 + rise * (17 + 12 * wave), z)
            }
            let tint = SceneColors.grass.mixed(with: SceneColors.asphalt, 0.35).mixed(with: SceneColors.hills, Self.haze(at: inner))
            try add(land, materials.surface(.grass, tint: tint), castsShadow: false)
        }
    }

    private func addRoads(alongX: [Float], alongZ: [Float], plot: PlotRect) throws {
        var asphalt = MeshWriter(), walk = MeshWriter(), edge = MeshWriter(), marking = MeshWriter()
        let reach: Float = 700, half = Self.roadWidth / 2
        // Raised pavement with a kerb, broken at every crossing.
        func kerb(alongX isAlongX: Bool, road: Float, side: Float, crossings: [Float]) {
            var start = -reach
            for stop in crossings.sorted() + [reach + half] {
                let end = stop - half
                if end - start > 1 {
                    for (offset, width, height, isEdge) in [(half + 0.1, Float(0.2), Float(0.15), true), (half + 0.2 + (Self.walkWidth - 0.2) / 2, Self.walkWidth - 0.2, 0.12, false)] {
                        let along = (start + end) / 2, across = road + side * offset
                        let centre = isAlongX ? Vector(along, height / 2 - 0.05, across) : Vector(across, height / 2 - 0.05, along)
                        let size = isAlongX ? Vector(end - start, height + 0.1, width) : Vector(width, height + 0.1, end - start)
                        if isEdge { edge.box(centre: centre, size: size) } else { walk.box(centre: centre, size: size) }
                    }
                }
                start = stop + half
            }
        }
        for z in alongX {
            asphalt.ground(x: -reach...reach, z: (z - half)...(z + half), y: 0)
for side in [Float(-1), 1] { kerb(alongX: true, road: z, side: side, crossings: alongZ) }
            for x in stride(from: Float(-420), to: 420, by: 9) where !alongZ.contains(where: { abs($0 - x) < half + 5 }) {
                marking.ground(x: x...(x + 4), z: (z - 0.09)...(z + 0.09), y: 0.03)
            }
        }
        for x in alongZ {
            asphalt.ground(x: (x - half)...(x + half), z: -reach...reach, y: 0.005)
            for side in [Float(-1), 1] { kerb(alongX: false, road: x, side: side, crossings: alongX) }
            for z in stride(from: Float(-420), to: 420, by: 9) where !alongX.contains(where: { abs($0 - z) < half + 5 }) {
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
        try add(walk, materials.surface(.stone, tint: SceneColors.paving), castsShadow: false)
        try add(edge, materials.surface(.concrete, tint: SceneColors.concrete), castsShadow: false)
        try add(marking, materials.plain(SceneColors.marking), castsShadow: false)
    }

    private func addNeighbours(house: House, plot: PlotRect) throws -> [PlotRect] {
        var areas: [PlotRect] = []
        var walls: [SIMD2<Int>: MeshWriter] = [:]
        var roofs = MeshWriter(), near: [NeighbourSurface: MeshWriter] = [:]
        func block(x: Float, z: Float, width: Float, depth: Float, floors: Int, tone: Int) {
            let height = Float(floors) * FacadeModule.height
            areas.append(PlotRect(x: (x - width / 2)...(x + width / 2), z: (z - depth / 2)...(z + depth / 2)))
            if let area = areas.last, max(abs(x), abs(z)) < 420 { obstacles.append((area, height)) }
            if max(abs(x), abs(z)) < Self.detailReach {
                return NeighbourModule(
                    centre: Vector(x, 0, z), width: width, depth: depth, floors: floors, tone: (areas.count + tone) % Self.tones.count, seed: areas.count
                ).build(into: &near)
            }
            let ring = Int(max(abs(x), abs(z)) / 140)
            for face in MeshWriter.boxFaces(centre: Vector(x, height / 2, z), size: Vector(width, height, depth)) {
                walls[SIMD2(tone, ring), default: MeshWriter()].panel(face, 0...face.width, 0...height)
            }
            roofs.cap([
                Vector(x - width / 2, height, z + depth / 2), Vector(x + width / 2, height, z + depth / 2),
                Vector(x + width / 2, height, z - depth / 2), Vector(x - width / 2, height, z - depth / 2)
            ])
            roofs.box(centre: Vector(x, height + 0.9, z), size: Vector(min(width * 0.3, 6), 1.8, min(depth * 0.3, 4)))
        }
        // The same neighbour that shades southern windows in the sun calculation.
        let neighbourFloors = Int(House.neighbourHeight / House.floorHeight)
        block(x: 0, z: Float(house.neighbourNorthEdge) + 7, width: 54, depth: 14, floors: neighbourFloors, tone: 0)

        let spacing: Float = 62
        for row in -8...8 {
            for column in -8...8 {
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
        // A second, taller row of houses fills the distance.
        for row in -13...13 {
            for column in -13...13 {
                let x = (Float(column) + 0.5) * spacing + (generator.next() - 0.5) * 16, z = (Float(row) + 0.5) * spacing + (generator.next() - 0.5) * 16
                let isTurned = generator.next() > 0.5, long = 18 + generator.next() * 30, short = 13 + generator.next() * 4, floors = 5 + Int(generator.next() * generator.next() * 17)
                let far = max(abs(x), abs(z)), gap = min(abs(z - roads.x), abs(z - roads.y), abs(x - roads.z), abs(x - roads.w))
                guard far > Self.detailReach + 25, gap > 30, generator.next() > 0.22 else { continue }
                block(x: x, z: z, width: isTurned ? short : long, depth: isTurned ? long : short, floors: floors, tone: Int(generator.next() * 3.99))
            }
        }
        let tints = ["PlasterMilk", "PlasterSandstone", "PlasterWarmGray", "PlasterLimestone"]
        let lit = try litWindows()
        for (key, writer) in walls {
            let facade = ModelEntity(mesh: try writer.mesh(), materials: [
                try simpleFacade(tint: tints[key.x], haze: Self.haze(at: Float(key.y) * 140), lit: lit)
            ])
            if key.y > 1 { facade.components.set(DynamicLightShadowComponent(castsShadow: false)) }
            facades.append(facade)
            root.addChild(facade)
        }
        try add(roofs, materials.surface(.concrete, tint: SceneColors.concrete))
        for (surface, writer) in near { try addNeighbourPart(surface, writer) }
        return areas
    }

    private static let detailReach: Float = 165
    private static let tones: [(material: String, share: CGFloat)] = [
        ("PlasterMilk", 0), ("PlasterSandstone", 0.1), ("BrickTerracotta", 0), ("PlasterWarmGray", 0), ("PlasterLimestone", 0.16), ("PlasterSandstone", 0.3)
    ]

    private func addNeighbourPart(_ surface: NeighbourSurface, _ writer: MeshWriter) throws {
        let material: any RealityKit.Material = switch surface {
        case .wall(let tone): wall(Self.tones[tone])
        case .base: materials.surface(.concrete, tint: SceneColors.concrete)
        case .trim: materials.plain(SceneColors.porcelain, roughness: 0.6)
        case .glass, .lit: materials.glass(tint: SceneColors.glass)
        case .rail: materials.material("MetalGraphite")
        case .roof: materials.surface(.ceramic, tint: SceneColors.soil.mixed(with: SceneColors.safety, 0.18))
        case .sign: materials.plain(SceneColors.trunk, roughness: 0.4)
        }
        let entity = ModelEntity(mesh: try writer.mesh(), materials: [material])
        if surface == .lit { lamps.append((entity, material, materials.litRooms)) }
        if surface == .sign { lamps.append((entity, material, UnlitMaterial(color: SceneColors.lamp.mixed(with: .white, 0.3)))) }
        if surface == .trim || surface == .glass || surface == .lit { entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
        root.addChild(entity)
    }

    private func wall(_ tone: (material: String, share: CGFloat)) -> PhysicallyBasedMaterial {
        let entry = Materials.material(tone.material)
        // Older houses are less clean than the new one.
        let surface = tone.share > 0 ? .concrete : entry.surface
        return materials.surface(surface, tint: UIColor(entry.color).mixed(with: SceneColors.soil, tone.share), roughness: entry.roughness)
    }

    // Windows of distant houses are painted, not modelled. One tile holds eight by eight windows.
    private static let tile = 8

    private func drawWindows(wall: UIColor, frame: UIColor, glass: (Int) -> UIColor) -> CGImage? {
        let cell = 64
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: cell * Self.tile, height: cell * Self.tile)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            wall.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for index in 0..<Self.tile * Self.tile {
                let x = CGFloat(index % Self.tile * cell), y = CGFloat(index / Self.tile * cell)
                let window = CGRect(x: x + (index % 8 % 3 == 1 ? 11 : 16), y: y + 11, width: index % 8 % 3 == 1 ? 42 : 30, height: index % 8 % 3 == 1 ? 40 : 34)
                frame.setFill()
                context.fill(window.insetBy(dx: -2, dy: -2))
                glass(index).setFill()
                context.fill(window)
                frame.setFill()
                context.fill(CGRect(x: x + 31, y: y + 11, width: 2, height: 34))
                wall.mixed(with: .black, 0.12).setFill()
                context.fill(CGRect(x: x, y: y + 61, width: CGFloat(cell), height: 3))
            }
        }.cgImage
    }

    private func litWindows() throws -> TextureResource? {
        let map = drawWindows(wall: .black, frame: .black) { index in
            var random = NoiseGenerator(state: UInt64(index) &* 2_971 &+ 5)
            _ = random.next()
            guard random.next() < 0.36 else { return .black }
            return SceneColors.lamp.mixed(with: random.next() > 0.8 ? .white : .orange, CGFloat(random.next()) * 0.4).mixed(with: .black, CGFloat(random.next()) * 0.45)
        }
        return try map.map { try TextureResource(image: $0, options: .init(semantic: .color)) }
    }

    private func simpleFacade(tint: String, haze: CGFloat, lit: TextureResource?) throws -> PhysicallyBasedMaterial {
        let wall = (Materials.all.first { $0.id == tint }.map { UIColor($0.color) } ?? .lightGray)
            .mixed(with: SceneColors.dayHaze, haze)
        var material = materials.plain(.white, roughness: 1)
        let glass = SceneColors.glass.mixed(with: SceneColors.haze, 0.12 + haze)
        if let color = drawWindows(wall: wall, frame: wall.mixed(with: .white, 0.5), glass: { _ in glass }) {
            material.baseColor = .init(texture: .init(try TextureResource(image: color, options: .init(semantic: .color))))
        }
        if let map = drawWindows(wall: .init(white: 0.9, alpha: 1), frame: .init(white: 0.7, alpha: 1), glass: { _ in .init(white: 0.15, alpha: 1) }) {
            material.roughness = .init(texture: .init(try TextureResource(image: map, options: .init(semantic: .scalar))))
        }
        if let lit { material.emissiveColor = .init(texture: .init(lit)) }
        material.emissiveIntensity = 0
        material.textureCoordinateTransform = .init(scale: SIMD2(repeating: 1 / (FacadeModule.height * Float(Self.tile))))
        return material
    }

    func update(isEvening: Bool, showsDistrict: Bool) {
        distant.isEnabled = showsDistrict
        pools?.isEnabled = isEvening
        for lamp in lamps { lamp.entity.model?.materials = [isEvening ? lamp.night : lamp.day] }
        for facade in facades {
            guard var material = facade.model?.materials.first as? PhysicallyBasedMaterial else { continue }
            let intensity: Float = isEvening ? 0.9 : 0
            guard material.emissiveIntensity != intensity else { continue }
            material.emissiveIntensity = intensity
            facade.model?.materials = [material]
        }
    }

    private static let gardenReach: Float = 188

    // Paved yards with lawns, hedges along the streets and flower beds.
    private func addGardens(plot: PlotRect, blocks: [PlotRect]) throws -> [PlotRect] {
        let reach = Self.gardenReach, half = Self.roadWidth / 2 + Self.walkWidth + 0.4, step: Float = 62
        var holes = [PlotRect(x: (plot.x.lowerBound - 1)...(plot.x.upperBound + 1), z: (plot.z.lowerBound - 1)...(plot.z.upperBound + 1))]
        for z in [roads.x, roads.y] { holes.append(PlotRect(x: -reach...reach, z: (z - half)...(z + half))) }
        for x in [roads.z, roads.w] { holes.append(PlotRect(x: (x - half)...(x + half), z: -reach...reach)) }
        var cells: [PlotRect] = []
        for row in -3...2 {
            for column in -3...2 {
                let (x, z) = (Float(column) * step, Float(row) * step)
                cells.append(PlotRect(x: (x + 1.5)...(x + step - 1.5), z: (z + 1.5)...(z + step - 1.5)))
            }
        }
        let lawns = BlockPlan(cells: cells, houses: blocks, holes: holes).lawns
        var garden = GardenWriter()
        for (index, lawn) in lawns.enumerated() {
            garden.lawn(lawn)
            let inner = BlockPlan.grown(lawn, -0.7), isNear = min(abs(lawn.z.lowerBound), abs(lawn.z.upperBound)) < 95 && min(abs(lawn.x.lowerBound), abs(lawn.x.upperBound)) < 95
            guard isNear, index % 3 != 1 else { continue }
            let z = abs(inner.z.lowerBound - roads.x) < abs(inner.z.upperBound - roads.x) ? inner.z.lowerBound : inner.z.upperBound
            garden.hedge(from: SIMD2(inner.x.lowerBound, z), to: SIMD2(inner.x.upperBound, z), seed: index)
        }
        try add(garden)
        return lawns
    }

    private func add(_ garden: GardenWriter) throws {
        try add(garden.grass, materials.surface(.grass, tint: SceneColors.lawn), castsShadow: false)
        try add(garden.kerb, materials.surface(.concrete, tint: SceneColors.concrete), castsShadow: false)
        try add(garden.hedge, materials.surface(.leaves, tint: SceneColors.leaves.mixed(with: .black, 0.3)))
        try add(garden.leaves, materials.foliage(tint: SceneColors.leaves), castsShadow: false)
    }

    private func addTrees(lawns: [PlotRect], plot: PlotRect, southRoad: Float, eastRoad: Float, blocks: [PlotRect]) throws {
        var places: [(position: Vector, size: Float)] = []
        func plant(_ x: Float, _ z: Float, _ size: Float) {
            places.append((Vector(x, 0, z), size * (0.8 + generator.next() * 0.45)))
        }
        let offset = Self.roadWidth / 2 + Self.walkWidth + 1.4
        for position in stride(from: Float(-170), to: 170, by: 9.5) {
            if abs(position - eastRoad) > 10 {
                plant(position, southRoad + offset, 1)
                if !plot.contains(SIMD2(position, plot.z.upperBound - 1), margin: 2) { plant(position, southRoad - offset, 0.8) }
            }
            if abs(position - southRoad) > 10 { plant(eastRoad + offset, position, 1) }
        }
        for _ in 0..<1_100 {
            let point = SIMD2((generator.next() - 0.5) * 560, (generator.next() - 0.5) * 560)
            let isOnRoad = abs(point.y - southRoad) < 9 || abs(point.x - eastRoad) < 9
                || abs(point.y - plot.z.lowerBound + 12) < 9 || abs(point.x - plot.x.lowerBound + 12) < 9
            let isInTown = max(abs(point.x), abs(point.y)) < Self.gardenReach
            if isInTown, !lawns.contains(where: { $0.contains(point, margin: -1.1) }) { continue }
            guard !isOnRoad, !Self.blocksView(point.x, point.y), !plot.contains(point, margin: 1), !blocks.contains(where: { $0.contains(point, margin: 4) }) else { continue }
            plant(point.x, point.y, 1.05)
        }
        for variant in 0..<3 {
            let mine = places.enumerated().filter { $0.offset % 3 == variant }
            func matrices(isNear: Bool) -> [float4x4] {
                mine.filter { (length($0.element.position) < 95) == isNear }.map { item in
                    Transform(
                        scale: Vector(repeating: item.element.size * 1.05),
                        rotation: simd_quatf(angle: Float(item.offset) * 1.7, axis: Vector(0, 1, 0)), translation: item.element.position
                    ).matrix
                }
            }
            let bark = materials.surface(.wood, tint: SceneColors.trunk)
            let tint = SceneColors.leaves.mixed(with: SceneColors.leavesLight, CGFloat(variant) * 0.5)
            let core = materials.surface(.leaves, tint: tint.mixed(with: .black, 0.45)), leaves = materials.foliage(tint: tint)
            for isNear in [true, false] {
                var trunk = MeshWriter(), crown = MeshWriter(), cards = MeshWriter()
                TreeModule(variant: variant).build(trunk: &trunk, crown: &crown, leaves: &cards, isFar: !isNear)
                try addInstances(trunk, bark, matrices(isNear: isNear), to: isNear ? root : distant)
                try addInstances(crown, core, matrices(isNear: isNear), to: isNear ? root : distant)
                try addInstances(cards, leaves, matrices(isNear: isNear), to: isNear ? root : distant, castsShadow: isNear)
            }
        }
    }

    private func addInstances(_ writer: MeshWriter, _ material: any RealityKit.Material, _ transforms: [float4x4], to parent: Entity? = nil, castsShadow: Bool = true) throws {
        guard !transforms.isEmpty, let copies = try Copies(writer, material: material, at: transforms) else { return }
        if !castsShadow { copies.entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
        (parent ?? root).addChild(copies.entity)
    }

    private func addCars(southRoad: Float, eastRoad: Float, halfX: Float) throws {
        var places: [Transform] = []
        for index in 0..<22 {
            let along = Float(index) * 23 - 240 + generator.next() * 9
            let isBack = index % 2 == 0, lane: Float = isBack ? 2.2 : -2.2
            // Traffic keeps to the right.
            places.append(Transform(rotation: Self.turn(isBack ? 0 : .pi), translation: Vector(along, 0, southRoad + lane)))
            if index % 3 != 0 { places.append(Transform(rotation: Self.turn(isBack ? .pi / 2 : -.pi / 2), translation: Vector(eastRoad + lane, 0, along))) }
        }
        try addCars(at: places)
    }

    private static func turn(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: Vector(0, 1, 0)) }

    private func addCars(at places: [Transform]) throws {
        let paints: [(color: UIColor, metal: Float)] = [
            (SceneColors.porcelain, 0), (SceneColors.concrete, 0.6), (SceneColors.night, 0.4), (SceneColors.glass.mixed(with: SceneColors.concrete, 0.3), 0.5), (SceneColors.trunk.mixed(with: .black, 0.3), 0.5)
        ]
        for isVan in [false, true] {
            for isNear in [true, false] {
                let car = isNear ? StreetModule.detailedCar(isVan: isVan) : StreetModule.car(isVan: isVan)
                let mine = places.enumerated().filter { ($0.offset % 4 == 3) == isVan && (length($0.element.translation) < 80) == isNear }
                for (index, paint) in paints.enumerated() {
                    var coat = materials.plain(paint.color, roughness: 0.38, metallic: paint.metal)
                    coat.clearcoat = .init(floatLiteral: 1)
                    coat.clearcoatRoughness = .init(floatLiteral: 0.06)
                    try addInstances(car.body, coat, mine.filter { $0.offset * 7 % 11 % paints.count == index }.map(\.element.matrix))
                }
                let all = mine.map(\.element.matrix)
                try addInstances(car.glass, materials.glass(tint: SceneColors.glass.mixed(with: .black, 0.6)), all)
                try addInstances(car.dark, materials.plain(SceneColors.asphalt.mixed(with: .black, 0.7), roughness: 0.7), all)
                try addInstances(car.rim, materials.plain(SceneColors.concrete, roughness: 0.3, metallic: 0.9), all)
                try addLights(car.front, day: SceneColors.porcelain, night: SceneColors.lamp.mixed(with: .white, 0.5), all)
                try addLights(car.rear, day: SceneColors.safety.mixed(with: .red, 0.7).mixed(with: .black, 0.45), night: SceneColors.safety.mixed(with: .red, 0.7), all)
            }
        }
    }

    private func addLights(_ writer: MeshWriter, day: UIColor, night: UIColor, _ transforms: [float4x4]) throws {
        let material = materials.plain(day, roughness: 0.3)
        guard !transforms.isEmpty, let copies = try Copies(writer, material: material, at: transforms) else { return }
        copies.entity.components.set(DynamicLightShadowComponent(castsShadow: false))
        lamps.append((copies.entity, material, UnlitMaterial(color: night)))
        root.addChild(copies.entity)
    }

    // Street lamps, fences, bushes and parked cars.
    private func addStreet(southRoad: Float, eastRoad: Float, plot: PlotRect, blocks: [PlotRect]) throws {
        let offset = Self.roadWidth / 2 + 0.7
        var poles: [float4x4] = [], rails: [float4x4] = [], bushes: [float4x4] = [], parked: [Transform] = []
        for (index, along) in stride(from: Float(-220), through: 220, by: 20).enumerated() {
            let side: Float = index % 2 == 0 ? 1 : -1
            if abs(along - eastRoad) > 9 {
                poles.append(Transform(rotation: Self.turn(side > 0 ? .pi : 0), translation: Vector(along, 0.1, southRoad + side * offset)).matrix)
            }
            if abs(along - southRoad) > 9 {
                poles.append(Transform(rotation: Self.turn(side > 0 ? -.pi / 2 : .pi / 2), translation: Vector(eastRoad + side * offset, 0.1, along)).matrix)
            }
        }
        let reserve = Self.roadWidth / 2 + Self.walkWidth + 0.5
        func isFree(_ x: Float, _ z: Float) -> Bool {
            abs(z - southRoad) > reserve && abs(x - eastRoad) > reserve && abs(z - plot.z.lowerBound + 12) > reserve
                && abs(x - plot.x.lowerBound + 12) > reserve && !plot.contains(SIMD2(x, z), margin: 1)
                && !blocks.contains { $0.contains(SIMD2(x, z), margin: 1) }
        }
        for (index, block) in blocks.enumerated() {
            let centre = SIMD2((block.x.lowerBound + block.x.upperBound) / 2, (block.z.lowerBound + block.z.upperBound) / 2)
            guard max(abs(centre.x), abs(centre.y)) < Self.detailReach else { continue }
            let (x0, x1) = (block.x.lowerBound - 7, block.x.upperBound + 7), (z0, z1) = (block.z.lowerBound - 7, block.z.upperBound + 7)
            if index % 3 != 2 {
                for x in stride(from: x0 + 1.2, through: x1 - 1.2, by: 2.4) where abs(x - centre.x) > 3 {
                    for z in [z0, z1] where isFree(x, z) { rails.append(Transform(translation: Vector(x, 0, z)).matrix) }
                }
                for z in stride(from: z0 + 1.2, through: z1 - 1.2, by: 2.4) {
                    for x in [x0, x1] where isFree(x, z) { rails.append(Transform(rotation: Self.turn(.pi / 2), translation: Vector(x, 0, z)).matrix) }
                }
            }
            for x in stride(from: x0 + 1, through: x1 - 1, by: 3.4) where abs(x - centre.x) > 3.5 {
                let z = block.z.upperBound + 1.6, size = 0.8 + generator.next() * 0.6
                guard generator.next() > 0.3, isFree(x, z) else { continue }
                bushes.append(Transform(scale: Vector(repeating: size), rotation: Self.turn(generator.next() * 6), translation: Vector(x, 0, z)).matrix)
            }
            for slot in 0..<4 where generator.next() > 0.4 {
                let x = centre.x - 6 + Float(slot) * 2.9, z = block.z.lowerBound - 4
                if isFree(x, z - 2), isFree(x, z + 2) { parked.append(Transform(rotation: Self.turn(.pi / 2), translation: Vector(x, 0, z))) }
            }
        }
        for x in stride(from: Float(-160), through: 160, by: 5.2) where abs(x - eastRoad) > 12 && generator.next() > 0.35 {
            let z = southRoad + Self.roadWidth / 2 + Self.walkWidth + 0.9
            bushes.append(Transform(scale: Vector(repeating: 0.7 + generator.next() * 0.5), rotation: Self.turn(x), translation: Vector(x, 0, z)).matrix)
        }
        let lamp = StreetModule.lamp()
        try addInstances(lamp.pole, materials.material("MetalGraphite"), poles)
        try addLights(lamp.head, day: SceneColors.porcelain, night: SceneColors.lamp.mixed(with: .white, 0.55), poles)
        // Light on the ground without a real lamp, so dozens of them cost nothing.
        if let copies = try Copies(NightPainter.poolMesh(radius: 11), material: materials.lightPool, at: poles.map { pole in
            let under = pole * SIMD4<Float>(0, 0, 1.6, 1)
            return Transform(translation: Vector(under.x, 0.17, under.z)).matrix
        }) {
            copies.entity.components.set(DynamicLightShadowComponent(castsShadow: false))
            pools = copies.entity
            root.addChild(copies.entity)
        }
        try addInstances(StreetModule.fence(), materials.material("MetalGraphite"), rails)
        let bush = StreetModule.bush()
        try addInstances(bush.core, materials.surface(.leaves, tint: SceneColors.leaves.mixed(with: .black, 0.35)), bushes)
        try addInstances(bush.leaves, materials.foliage(tint: SceneColors.leaves), bushes)
        try addCars(at: parked)
    }

    // Three chains, each paler than the one before it.
    private func addMountains() throws {
        for layer in 0..<3 {
            let module = MountainModule(layer: layer), day = module.material(isEvening: false)
            let entity = ModelEntity(mesh: try module.mesh(), materials: [day])
            entity.components.set(DynamicLightShadowComponent(castsShadow: false))
            lamps.append((entity, day, module.material(isEvening: true)))
            root.addChild(entity)
        }
    }
}
