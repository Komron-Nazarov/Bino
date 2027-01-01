import BinoCore
import RealityKit
import UIKit

// Everything around the house: ground, roads, neighbours, trees, cars and hills.
@MainActor
final class SiteEnvironment {
    let root = Entity()
    private let materials: SceneMaterials
    private var generator = NoiseGenerator(state: 77)
    private let pace = Pace()

    private var facades: [ModelEntity] = []
    // Roughness and evening windows of the painted houses, shared by all distances.
    private var paintedMaps: [NeighbourModule.Style: (rough: MaterialParameters.Texture?, lit: MaterialParameters.Texture?)] = [:]
    private var parts: [NeighbourSurface: any RealityKit.Material] = [:]
    private let distant = Entity()
    // Trees by the house twice: as one mesh for a view from afar and one by one for a close look at the wind.
    private let calm = Entity(), swaying = Entity()
    private static let windDistance: ClosedRange<Float> = 52...70
    private var pools: Entity?
    private var isEvening: Bool?
    private var traffic: [(entity: Entity, direction: Vector)] = []
    private(set) var clock = 0.0
    private var wind = Wind()
    private(set) var panes: [ModelEntity] = []
    private let isHigh: Bool
    private var lamps: [(entity: ModelEntity, day: any RealityKit.Material, night: any RealityKit.Material)] = []

    private(set) var obstacles: [(area: PlotRect, height: Float)] = []
    let clearView: ClearView
    // The house that shades our southern windows, for its caption.
    private(set) var southern: Vector = .zero

    // Middle lines: two along x, then two along z.
    let roads: SIMD4<Float>
    private let plan: CityPlan
    private static let roadWidth: Float = 9
    private static let walkWidth: Float = 3

    init(house: House, area: PlotArea, materials: SceneMaterials) async throws {
        self.materials = materials
        isHigh = house.height > 130
        clearView = ClearView(house: house)
        let south = Float(house.southEdge), plot = area.plot
        let southRoad = south + 13 + Self.walkWidth + Self.roadWidth / 2
        let eastRoad = plot.x.upperBound + Self.walkWidth + Self.roadWidth / 2

        for part in [distant, calm, swaying] { root.addChild(part) }
        swaying.isEnabled = false
        roads = SIMD4(southRoad, plot.z.lowerBound - 12, eastRoad, plot.x.lowerBound - 12)
        let north = Float(house.neighbourNorthEdge)
        southern = Vector(0, ClearView.ghostHeight, north + 7)
        plan = CityPlan(
            roads: roads, neighbour: PlotRect(x: -27...27, z: north...(north + 14)), neighbourFloors: Int(House.neighbourHeight / House.floorHeight),
            isView: Self.blocksView
        )
        try await pace.rest()
        try addGround(plot: plot, roads: (southRoad, plot.z.lowerBound - 12, eastRoad, plot.x.lowerBound - 12))
        try addRoads(alongX: plan.alongX, alongZ: plan.alongZ, plot: plot)
        try await addNeighbours()
        try addGardens()
        try await addTrees(plot: plot)
        if isHigh { try addFarTrees() }
        try await pace.rest()
        try addTraffic()
        try await pace.rest()
        try addStreet(plot: plot)
        try await pace.rest()
        try addMountains()
    }

    // The opening shot looks from the south-east; nothing tall may stand in front of it.
    private static func blocksView(_ x: Float, _ z: Float) -> Bool {
        x > 0 && z > 0 && abs(atan2(x, z) - CameraRig.openingYaw) < 0.42 && length(SIMD2(x, z)) < 230
    }

    private static func haze(at distance: Float) -> CGFloat { CGFloat(min(max((distance - 120) / 900, 0), 0.8)) }

    private func add(_ writer: MeshWriter, _ material: any RealityKit.Material, castsShadow: Bool = true, to parent: Entity? = nil) throws {
        guard !writer.isEmpty else { return }
        let entity = ModelEntity(mesh: try writer.mesh(), materials: [material])
        if !castsShadow { entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
        (parent ?? root).addChild(entity)
    }

    private static let cityReach: Float = 352
    private var land: (Float, Float) -> Float = { _, _ in 0 }

    private func addGround(plot: PlotRect, roads: (south: Float, north: Float, east: Float, west: Float)) throws {
        // The plot itself is left open, the pit goes below the ground.
        let reach = Self.cityReach
        var near = MeshWriter()
        near.ground(x: -reach...reach, z: -reach...plot.z.lowerBound, y: -0.05)
        near.ground(x: -reach...reach, z: plot.z.upperBound...reach, y: -0.05)
        near.ground(x: -reach...plot.x.lowerBound, z: plot.z, y: -0.05)
        near.ground(x: plot.x.upperBound...reach, z: plot.z, y: -0.05)
        try add(near, materials.surface(.pavers, tint: SceneColors.pavers), castsShadow: false)
        // Rolling land beyond the last houses. Roads keep a flat corridor.
        let radii: [Float] = [reach - 5, 480, 640, 820, 1_050]
        land = { x, z in
            let gap = min(abs(z - roads.south), abs(z - roads.north), abs(x - roads.east), abs(x - roads.west))
            let rise = simd_smoothstep(Float(540), 900, length(SIMD2(x, z))) * simd_smoothstep(Float(12), 110, gap)
            let wave = sin(x * 0.011 + 1) * cos(z * 0.013) + 0.5 * sin(x * 0.027 - z * 0.019) + 0.25 * cos(x * 0.05 + z * 0.043)
            return -0.09 + rise * (17 + 12 * wave)
        }
        for (index, inner) in radii.dropLast().enumerated() {
            let outer = radii[index + 1], rows = index < 1 ? 2 : 8
            var ground = MeshWriter()
            ground.grid(columns: 120, rows: rows) { column, row in
                let angle = Float(column) / 120 * 2 * .pi, radius = inner + (outer - inner) * Float(row) / Float(rows)
                let x = sin(angle) * radius, z = -cos(angle) * radius
                return Vector(x, land(x, z), z)
            }
            let tint = SceneColors.grass.mixed(with: SceneColors.asphalt, 0.35).mixed(with: SceneColors.hills, Self.haze(at: inner))
            try add(ground, materials.surface(.grass, tint: tint), castsShadow: false)
        }
    }

    private func addRoads(alongX: [Float], alongZ: [Float], plot: PlotRect) throws {
        var asphalt = MeshWriter(), walk = MeshWriter(), edge = MeshWriter(), marking = MeshWriter()
        let reach: Float = isHigh ? 1_040 : 700, half = Self.roadWidth / 2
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
            for x in stride(from: -Self.cityReach, to: Self.cityReach, by: 9) where !alongZ.contains(where: { abs($0 - x) < half + 5 }) {
                marking.ground(x: x...(x + 4), z: (z - 0.09)...(z + 0.09), y: 0.03)
            }
        }
        for x in alongZ {
            asphalt.ground(x: (x - half)...(x + half), z: -reach...reach, y: 0.005)
            for side in [Float(-1), 1] { kerb(alongX: false, road: x, side: side, crossings: alongX) }
            for z in stride(from: -Self.cityReach, to: Self.cityReach, by: 9) where !alongX.contains(where: { abs($0 - z) < half + 5 }) {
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
        try add(walk, materials.surface(.pavers, tint: SceneColors.pavers.mixed(with: .white, 0.18)), castsShadow: false)
        try add(edge, materials.surface(.concrete, tint: SceneColors.concrete), castsShadow: false)
        try add(marking, materials.plain(SceneColors.marking), castsShadow: false)
    }

    // Windows and balconies of the houses nearby are counted away from the main thread.
    private nonisolated static func detailed(_ houses: [CityPlan.Building]) async -> [Int: [NeighbourSurface: MeshWriter]] {
        await withTaskGroup(of: (Int, [NeighbourSurface: MeshWriter]).self) { group in
            for (index, house) in houses.enumerated() where max(abs(house.x), abs(house.z)) < detailReach {
                group.addTask {
                    var near: [NeighbourSurface: MeshWriter] = [:]
                    NeighbourModule(centre: Vector(house.x, 0, house.z), width: house.width, depth: house.depth, floors: house.floors, style: house.style, seed: index + 1).build(into: &near)
                    return (index, near)
                }
            }
            return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
    }

    private func addNeighbours() async throws {
        let detailed = await Self.detailed(plan.buildings)
        var walls: [SIMD3<Int>: MeshWriter] = [:], roofs = MeshWriter()
        let roof = materials.surface(.concrete, tint: SceneColors.concrete)
        func block(_ house: CityPlan.Building, base: Float = 0) throws {
            let height = Float(house.floors) * FacadeModule.height, (x, z, width, depth) = (house.x, house.z, house.width, house.depth), far = max(abs(x), abs(z))
            obstacles.append((house.area, height))
            if far < Self.detailReach {
                let entity = Entity()
                for (surface, writer) in detailed[obstacles.count - 1] ?? [:] { try addNeighbourPart(surface, writer, to: entity) }
                return try stand(entity, house.area, height: height)
            }
            var random = NoiseGenerator(state: UInt64(obstacles.count) &* 6_151 &+ 29)
            _ = random.next()
            // Every house starts at its own place of the painted tile, so no two look alike.
            let module = FacadeModule.height, shift = SIMD2(Float(Int(random.next() * 16)), Float(Int(random.next() * 16))) * module
            let isAlone = far < Self.cityReach, key = SIMD3(house.style.rawValue, far < 280 ? 0 : far < 420 ? 1 : 2, random.next() > 0.5 ? 1 : 0)
            var own = MeshWriter(), top = MeshWriter()
            defer {
                if !isAlone {
                    walls[key, default: MeshWriter()].append(own)
                    roofs.append(top)
                }
            }
            func volume(_ middle: Vector, _ size: Vector) {
                let centre = middle + Vector(0, base, 0)
                for face in MeshWriter.boxFaces(centre: centre, size: size) {
                    own.quad(face.point(0, 0), face.point(face.width, 0), face.point(face.width, size.y), face.point(0, size.y), uv: shift)
                }
                top.box(centre: Vector(centre.x, centre.y + size.y / 2 + 0.3, centre.z), size: Vector(size.x + 0.4, 0.6, size.z + 0.4))
            }
            let isWide = width > depth, long = max(width, depth), short = min(width, depth)
            // A lower wing, bays that stand out of the wall and a set-back top give the outline some depth.
            let wing: Float = house.floors > 6 && long > 24 ? long * (0.3 + random.next() * 0.15) : 0, side: Float = random.next() > 0.5 ? 1 : -1
            let low = (Float(house.floors) * (0.55 + random.next() * 0.25)).rounded() * module
            func place(_ along: Float, _ across: Float, _ size: Vector) {
                volume(Vector(x + (isWide ? along : across), size.y / 2, z + (isWide ? across : along)), isWide ? size : Vector(size.z, size.y, size.x))
            }
            place(-side * wing / 2, 0, Vector(long - wing, height, short))
            if wing > 0 { place(side * (long - wing) / 2, 0, Vector(wing, low, short - 1.6)) }
            let bays = Int((long - wing) / 11)
            for index in 0..<bays where house.style != .office {
                let along = -side * wing / 2 + (long - wing) * ((Float(index) + 0.5) / Float(bays) - 0.5)
                place(along, 0, Vector(module * 1.0, height - module * (index % 2 == 0 ? 1 : 2), short + 2.2))
            }
            top.box(centre: Vector(x, base + height + 1.7, z), size: Vector(min(width * 0.3, 6), 2.4, min(depth * 0.4, 5)))
            guard isAlone else { return }
            let entity = Entity()
            try addPainted(own, key, to: entity)
            try add(top, roof, castsShadow: false, to: entity)
            try stand(entity, house.area, height: height)
        }
        for house in plan.buildings {
            try block(house)
            try await pace.rest()
        }
        // Loose houses fill the distance behind the last planned street.
        let spacing: Float = 58
        var wide = NoiseGenerator(state: 913)
        for row in -13...13 {
            for column in -13...13 {
                let x = (Float(column) + 0.5) * spacing + (generator.next() - 0.5) * 16, z = (Float(row) + 0.5) * spacing + (generator.next() - 0.5) * 16
                let isTurned = generator.next() > 0.5, long = 20 + generator.next() * 30, short = 14 + generator.next() * 6, floors = 5 + Int(generator.next() * generator.next() * 18)
                let gap = min(abs(z - roads.x), abs(z - roads.y), abs(x - roads.z), abs(x - roads.w))
                guard max(abs(x), abs(z)) > Self.cityReach + 22, gap > 30, generator.next() > 0.22 else { continue }
                try block(CityPlan.Building(x: x, z: z, width: isTurned ? short : long, depth: isTurned ? long : short, floors: floors, style: NeighbourModule.Style(rawValue: Int(generator.next() * 5.99)) ?? .loft))
            }
        }
        // From the top of a tall tower the city has to go on up to the hills.
        for row in -17...17 where isHigh {
            for column in -17...17 where max(abs(row), abs(column)) > 13 {
                let x = (Float(column) + 0.5 + (wide.next() - 0.5) * 0.4) * spacing, z = (Float(row) + 0.5 + (wide.next() - 0.5) * 0.4) * spacing
                let isTurned = wide.next() > 0.5, long = 18 + wide.next() * 30, short = 13 + wide.next() * 6, floors = 4 + Int(wide.next() * wide.next() * 14), style = Int(wide.next() * 5.99)
                guard length(SIMD2(x, z)) < 1_030, wide.next() > 0.3 else { continue }
                try block(CityPlan.Building(x: x, z: z, width: isTurned ? short : long, depth: isTurned ? long : short, floors: floors, style: NeighbourModule.Style(rawValue: style) ?? .loft), base: land(x, z) - 1.5)
            }
        }
        for (key, writer) in walls {
            try addPainted(writer, key, to: root)
            try await pace.rest()
        }
        try add(roofs, roof, castsShadow: false)
        for (index, house) in plan.glass.enumerated() {
            try await pace.rest()
            try addGlassHouse(house, index: index)
        }
    }

    // The same flat panels as on our glass houses, with pictures of rooms close behind them.
    private func addGlassHouse(_ house: CityPlan.Building, index: Int) throws {
        let shape = StoreyKey.Outline(isOctagon: false, width: house.width, depth: house.depth, radius: [7, 1.2, 4][index % 3]), sides = GlassFacade.sides(of: shape)
        let tint = [GlassTint.clear, .smoked, .blue][index % 3], height = Float(house.floors) * FacadeModule.height
        var meshes: FacadeMeshes = [:], lit = MeshWriter(), dark = MeshWriter(), random = NoiseGenerator(state: UInt64(index) + 51)
        for floor in 0..<house.floors {
            let lift = Vector(0, Float(floor) * FacadeModule.height, 0)
            for (side, line) in sides.enumerated() {
                let raised = line.map { $0 + lift }
                for panel in 0..<(line.count - 1) {
                    let face = GlassFacade.face(raised[panel], raised[panel + 1])
                    GlassFacade.addGlass(face, 0...face.width, 0...FacadeModule.height, seed: floor * 97 + side * 23 + panel, to: &meshes)
                    meshes[.panel, default: MeshWriter()].panel(face, 0...face.width, GlassFacade.head...FacadeModule.height, depth: -0.07)
                }
                for room in GlassFacade.rooms(along: raised, seed: floor * 5 + side * 3, isOffice: index == 1) {
                    if random.next() < 0.5 || floor == 0 { room.add(to: &lit, isFlat: true) } else { room.add(to: &dark, isFlat: true) }
                }
            }
        }
        for (surface, writer) in RoofModule(shape: shape, style: .flat, facade: .curtain, index: 0).build() where surface != .lamp { meshes[surface, default: MeshWriter()].append(writer.placed(at: Transform(translation: Vector(0, height, 0)).matrix)) }
        let entity = Entity()
        entity.position = Vector(house.x, 0, house.z)
        for (surface, writer) in meshes where !writer.isEmpty {
            let material: any RealityKit.Material = switch surface {
            case .pane: materials.curtain(tint, isEvening: false)
            case .panel, .cloth: materials.spandrel(tint)
            case .frame: materials.plain(SceneColors.anthracite, roughness: 0.5)
            default: materials.surface(.concrete, tint: SceneColors.concrete)
            }
            let part = ModelEntity(mesh: try writer.mesh(), materials: [material])
            if surface == .pane {
                panes.append(part)
                lamps.append((part, material, materials.curtain(tint, isEvening: true)))
            }
            if surface == .cloth { lamps.append((part, material, UnlitMaterial(color: SceneColors.lamp.mixed(with: SceneColors.bronze, 0.5)))) }
            if surface != .panel { part.components.set(DynamicLightShadowComponent(castsShadow: false)) }
            entity.addChild(part)
        }
        for (writer, isLit) in [(lit, true), (dark, false)] where !writer.isEmpty {
            let part = ModelEntity(mesh: try writer.mesh(), materials: [materials.airyRooms])
            lamps.append((part, materials.airyRooms, isLit ? materials.brightRooms : materials.darkRooms))
            part.components.set(DynamicLightShadowComponent(castsShadow: false))
            entity.addChild(part)
        }
        obstacles.append((house.area, height))
        try stand(entity, house.area, height: height)
    }

    // Instanced greenery between the far houses, seen only from a tall tower.
    private func addFarTrees() throws {
        var random = NoiseGenerator(state: 377), places: [float4x4] = [], crown = MeshWriter()
        crown.blob(centre: Vector(0, 3.4, 0), radius: Vector(2.2, 2.9, 2.2), seed: 3, rings: 3, segments: 5)
        crown.blob(centre: Vector(1.6, 2.6, 0.9), radius: Vector(1.7, 2.1, 1.7), seed: 8, rings: 3, segments: 5)
        for _ in 0..<1_500 {
            let angle = random.next() * 2 * .pi, radius = 360 + random.next() * 560, x = sin(angle) * radius, z = cos(angle) * radius, size = 1.1 + random.next() * 0.9
            guard !plan.isRoad(x, z, margin: 9) else { continue }
            places.append(Transform(scale: Vector(size * 1.5, size, size * 1.5), rotation: simd_quatf(angle: angle * 9, axis: Vector(0, 1, 0)), translation: Vector(x, land(x, z), z)).matrix)
        }
        let material = materials.surface(.leaves, tint: SceneColors.leaves.mixed(with: SceneColors.hills, 0.3))
        try addInstances(crown, material, places, castsShadow: false)
    }

    private func addPainted(_ writer: MeshWriter, _ key: SIMD3<Int>, to parent: Entity) throws {
        let material = try materials.paintedHouses[key] ?? simpleFacade(NeighbourModule.Style(rawValue: key.x) ?? .loft, isPale: key.z == 1, isFar: key.y > 0, haze: Self.haze(at: [200, 340, 560][key.y]))
        materials.paintedHouses[key] = material
        let facade = ModelEntity(mesh: try writer.mesh(), materials: [material])
        if key.y > 0 { facade.components.set(DynamicLightShadowComponent(castsShadow: false)) }
        facades.append(facade)
        parent.addChild(facade)
    }

    // A house near ours stands on its own, with a pale outline that takes its place when it is in the way.
    private func stand(_ entity: Entity, _ area: PlotRect, height: Float) throws {
        root.addChild(entity)
        let ghost = Entity(), h = ClearView.ghostHeight, size = Vector(BlockPlan.width(area), h, BlockPlan.depth(area))
        let centre = Vector((area.x.lowerBound + area.x.upperBound) / 2, h / 2, (area.z.lowerBound + area.z.upperBound) / 2)
        var block = MeshWriter(), edge = MeshWriter()
        block.box(centre: centre, size: size)
        for y in [Float(0.15), h] {
            for side in [Float(-1), 1] {
                edge.box(centre: centre + Vector(0, y - h / 2, side * size.z / 2), size: Vector(size.x + 0.3, 0.22, 0.3))
                edge.box(centre: centre + Vector(side * size.x / 2, y - h / 2, 0), size: Vector(0.3, 0.22, size.z + 0.3))
            }
        }
        try add(block, materials.ghost, castsShadow: false, to: ghost)
        try add(edge, materials.ghostEdge, castsShadow: false, to: ghost)
        root.addChild(ghost)
        clearView.add(entity, ghost: ghost, area: area, height: height)
    }

    private nonisolated static let detailReach: Float = 170
    // One wall for every kind of house.
    private static let tones: [(surface: SurfaceKind, color: UIColor)] = [
        (.clinker, UIColor(red: 0.60, green: 0.43, blue: 0.36, alpha: 1)), (.metal, UIColor(red: 0.33, green: 0.37, blue: 0.41, alpha: 1)),
        (.plaster, UIColor(red: 0.90, green: 0.90, blue: 0.88, alpha: 1)), (.limestone, UIColor(red: 0.72, green: 0.68, blue: 0.62, alpha: 1)),
        (.plaster, UIColor(red: 0.58, green: 0.60, blue: 0.62, alpha: 1)), (.clinker, UIColor(red: 0.84, green: 0.79, blue: 0.71, alpha: 1))
    ]

    private func addNeighbourPart(_ surface: NeighbourSurface, _ writer: MeshWriter, to parent: Entity) throws {
        let material = parts[surface] ?? neighbourMaterial(surface)
        parts[surface] = material
        let entity = ModelEntity(mesh: try writer.mesh(), materials: [material])
        if surface == .lit { lamps.append((entity, material, materials.litRooms)) }
        if surface == .sign { lamps.append((entity, material, UnlitMaterial(color: SceneColors.lamp.mixed(with: .white, 0.3)))) }
        if [.frame, .glass, .lit, .railing, .sign, .trim, .metal, .green, .base].contains(surface) { entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
        parent.addChild(entity)
    }

    private func neighbourMaterial(_ surface: NeighbourSurface) -> any RealityKit.Material {
        switch surface {
        case .wall(let tone): materials.surface(Self.tones[tone].surface, tint: Self.tones[tone].color)
        case .base: materials.surface(.limestone, tint: SceneColors.concrete.mixed(with: SceneColors.asphalt, 0.35))
        case .trim: materials.surface(.plaster, tint: SceneColors.porcelain)
        case .frame: materials.plain(SceneColors.anthracite, roughness: 0.5)
        case .metal: materials.plain(SceneColors.anthracite.mixed(with: SceneColors.concrete, 0.18), roughness: 0.45, metallic: 0.4)
        case .glass, .lit: materials.glass(tint: SceneColors.cityGlass)
        case .railing: materials.pane(opacity: 0.3)
        case .roof: materials.surface(.concrete, tint: SceneColors.concrete)
        case .green: materials.surface(.leaves, tint: SceneColors.leaves)
        case .sign: materials.plain(SceneColors.porcelain, roughness: 0.4)
        }
    }

    // Houses further away are painted. One tile holds sixteen storeys of sixteen bays.
    private static let tile = 16

    private func paint(_ style: NeighbourModule.Style, wall: UIColor, frame: UIColor, band: UIColor, cell: CGFloat = 64, hasShade: Bool = false, glass: (Int) -> UIColor) -> CGImage? {
        let count = Self.tile
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let size = CGSize(width: cell * CGFloat(count), height: cell * CGFloat(count))
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            func fill(_ color: UIColor, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
                color.setFill()
                context.fill(CGRect(x: x * cell, y: y * cell, width: width * cell, height: height * cell))
            }
            fill(wall, 0, 0, CGFloat(count), CGFloat(count))
            for index in 0..<count * count {
                let column = index % count, row = index / count, (x, y) = (CGFloat(column), CGFloat(row))
                let (left, width, top, height): (CGFloat, CGFloat, CGFloat, CGFloat) = switch style {
                case .loft: (0.14, 0.72, 0.12, 0.7)
                case .office: (0, 1, 0.02, 0.86)
                case .ribbon: (0, 1, 0.14, 0.8)
                case .tower: (0.2, 0.6, 0.08, 0.82)
                case .shifted: ((column + row) % 3 == 0 ? 0.1 : (row % 2 == 0 ? 0.2 : 0.32), (column + row) % 3 == 0 ? 0.8 : 0.48, 0.1, 0.83)
                case .terraced: (0.12, 0.76, 0.12, 0.83)
                }
                fill(frame, x + left, y + top, width, height)
                fill(glass(index), x + left + 0.02, y + top + 0.03, width / 2 - 0.03, height - 0.06)
                fill(glass(index + 256), x + left + width / 2 + 0.01, y + top + 0.03, width / 2 - 0.03, height - 0.06)
                if hasShade {
                    // The lintel and one side throw a shadow into the opening, the sill catches light.
                    fill(.black.withAlphaComponent(0.42), x + left, y + top, width, 0.13)
                    fill(.black.withAlphaComponent(0.25), x + left, y + top, 0.06, height)
                    fill(.white.withAlphaComponent(0.35), x + left - 0.02, y + top + height, width + 0.04, 0.03)
                    if style == .loft || style == .terraced || style == .shifted, (column + style.rawValue) % 4 < 2, row > 0 {
                        // Balcony: a pale slab, a glass rail and the shadow below.
                        fill(SceneColors.cityGlass.withAlphaComponent(0.55), x, y + 0.58, 1, 0.34)
                        fill(band, x, y + 0.9, 1, 0.08)
                        fill(.black.withAlphaComponent(0.35), x, y - 0.02, 1, 0.12)
                    }
                }
                switch style {
                case .ribbon: fill(band, x, y + 0.9, 1, 0.14); fill(band, x, y, 1, 0.05)
                case .tower: fill(band, x, y, 0.1, 1); fill(band, x + 0.9, y, 0.1, 1)
                case .terraced, .loft: fill(band, x, y + 0.96, 1, 0.04)
                case .office: fill(frame, x + 0.49, y, 0.02, 1); fill(frame, x, y, 0.02, 1)
                case .shifted: break
                }
            }
        }.cgImage
    }

    private func simpleFacade(_ style: NeighbourModule.Style, isPale: Bool, isFar: Bool, haze: CGFloat) throws -> PhysicallyBasedMaterial {
        let tone = Self.tones[style.rawValue].color.mixed(with: isPale ? .white : .black, isPale ? 0.38 : 0.06)
        let wall = tone.mixed(with: SceneColors.dayHaze, haze), band = SceneColors.porcelain.mixed(with: SceneColors.dayHaze, haze)
        func picture(_ image: CGImage?, _ semantic: TextureResource.Semantic) throws -> MaterialParameters.Texture? {
            try image.map { .init(try TextureResource(image: $0, options: .init(semantic: semantic))) }
        }
        func random(_ index: Int, _ salt: UInt64) -> CGFloat {
            var random = NoiseGenerator(state: UInt64(index + style.rawValue * 1_024) &* 2_971 &+ salt)
            _ = random.next()
            return CGFloat(random.next())
        }
        var material = materials.plain(.white, roughness: 1)
        // Panes mirror the sky and one another, so they are never the same tone.
        let color = paint(style, wall: wall, frame: SceneColors.anthracite.mixed(with: SceneColors.dayHaze, haze), band: band, cell: isFar ? 32 : 64, hasShade: true) { index in
            SceneColors.cityGlass.mixed(with: .black, 0.18).mixed(with: SceneColors.dayHaze, min(haze + 0.12 + random(index, 5) * 0.4, 0.95))
        }
        if let map = try picture(color, .color) { material.baseColor = .init(texture: map) }
        let shared = try paintedMaps[style] ?? {
            let rough = paint(style, wall: .init(white: 0.9, alpha: 1), frame: .init(white: 0.6, alpha: 1), band: .init(white: 0.9, alpha: 1)) { _ in .init(white: 0.18, alpha: 1) }
            let lit = paint(style, wall: .black, frame: .black, band: .black) { index in
                // A flat is two or three windows in a row with one light in them; offices are lit by the floor.
                let pane = index % 256, column = pane % Self.tile, row = pane / Self.tile
                let home = style == .office ? row * 32 + column / 6 : row * 32 + (column + row * 5 % 3) / (2 + (row * 7 + style.rawValue) % 2)
                let isStairs = style != .office && column == 5 + style.rawValue
                if isStairs { return SceneColors.porcelain.mixed(with: .black, 0.62) }
                guard random(home, 9) < (style == .office ? 0.26 : 0.22) else { return .black }
                let warmth = random(home, 13), tone = warmth > 0.8 ? UIColor(red: 0.80, green: 0.89, blue: 1, alpha: 1) : SceneColors.lamp.mixed(with: .white, 0.15 + warmth * 0.6)
                // One of the rooms is often dimmer or behind a curtain.
                let dim = random(home, 21) * 0.55 + (random(index, 25) > 0.6 ? 0.25 : 0)
                return tone.mixed(with: .black, dim)
            }
            let maps = (rough: try picture(rough, .scalar), lit: try picture(lit, .color))
            paintedMaps[style] = maps
            return maps
        }()
        if let map = shared.rough { material.roughness = .init(texture: map) }
        if let map = shared.lit { material.emissiveColor = .init(texture: map) }
        material.emissiveIntensity = 0
        material.textureCoordinateTransform = .init(scale: SIMD2(repeating: 1 / (FacadeModule.height * Float(Self.tile))))
        return material
    }

    func update(isEvening: Bool, showsDistrict: Bool) {
        distant.isEnabled = showsDistrict
        guard self.isEvening != isEvening else { return }
        self.isEvening = isEvening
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

    // Large quiet lawns inside the blocks, parks with paths and rows of parking.
    private func addGardens() throws {
        var garden = GardenWriter(), asphalt = MeshWriter(), lines = MeshWriter()
        for lawn in plan.lawns where BlockPlan.width(lawn) > 3 && BlockPlan.depth(lawn) > 3 { garden.lawn(lawn) }
        for park in plan.parks {
            // Two paths cross the park.
            let (x, z) = ((park.x.lowerBound + park.x.upperBound) / 2, (park.z.lowerBound + park.z.upperBound) / 2)
            for sideX in [(park.x.lowerBound + 1)...(x - 2), (x + 2)...(park.x.upperBound - 1)] {
                for sideZ in [(park.z.lowerBound + 1)...(z - 2), (z + 2)...(park.z.upperBound - 1)] { garden.lawn(PlotRect(x: sideX, z: sideZ)) }
            }
        }
        for place in plan.parking {
            asphalt.ground(x: place.x, z: (place.z.lowerBound - 5)...place.z.upperBound, y: 0)
            for x in stride(from: place.x.lowerBound, through: place.x.upperBound, by: 2.7) { lines.ground(x: (x - 0.06)...(x + 0.06), z: place.z, y: 0.02) }
        }
        try add(asphalt, materials.surface(.asphalt, tint: SceneColors.asphalt), castsShadow: false)
        try add(lines, materials.plain(SceneColors.marking), castsShadow: false)
        try add(garden)
    }

    private func add(_ garden: GardenWriter) throws {
        try add(garden.grass, materials.surface(.grass, tint: SceneColors.lawn), castsShadow: false)
        try add(garden.kerb, materials.surface(.concrete, tint: SceneColors.concrete), castsShadow: false)
        try add(garden.hedge, materials.surface(.leaves, tint: SceneColors.leaves.mixed(with: .black, 0.3)))
        try add(garden.leaves, materials.foliage(tint: SceneColors.leaves), castsShadow: false)
    }

    // Trees by the house and on the way from the opening camera get real branches.
    private static let windReach: Float = 48

    private static func detail(at place: Vector) -> TreeModule.Detail {
        let far = length(place)
        if far < 72 || (far < 130 && blocksView(place.x, place.z)) { return .near }
        return far < 190 ? .middle : .far
    }

    // Nothing grows right in front of the opening camera.
    private static let openingEye = SIMD2<Float>(145, 115)

    private func addTrees(plot: PlotRect) async throws {
        var places: [(position: Vector, size: Float)] = []
        func plant(_ x: Float, _ z: Float, _ size: Float) { places.append((Vector(x, 0, z), size * (0.75 + generator.next() * 0.5))) }
        func isFree(_ x: Float, _ z: Float) -> Bool {
            !plan.isRoad(x, z, margin: Self.roadWidth / 2 + 1) && !plot.contains(SIMD2(x, z), margin: 1) && !obstacles.contains { $0.area.contains(SIMD2(x, z), margin: 3) }
                && distance(SIMD2(x, z), Self.openingEye) > 34
        }
        let offset = Self.roadWidth / 2 + 1.5
        for (index, along) in stride(from: Float(-250), to: 250, by: 12).enumerated() {
            for (row, road) in plan.alongX.enumerated() where abs(road) < 230 {
                for side in [Float(-1), 1] where (index + row) % 9 != 4 && isFree(along, road + side * offset) { plant(along, road + side * offset, 0.95) }
            }
            for (row, road) in plan.alongZ.enumerated() where abs(road) < 230 {
                for side in [Float(-1), 1] where (index + row) % 9 != 7 && isFree(road + side * offset, along) { plant(road + side * offset, along, 0.95) }
            }
        }
        for (index, lawn) in (plan.lawns + plan.parks).enumerated() {
            // A loose grid: no bare half of a lawn and no trees inside one another.
            let isPark = index >= plan.lawns.count, middle = SIMD2((lawn.x.lowerBound + lawn.x.upperBound) / 2, (lawn.z.lowerBound + lawn.z.upperBound) / 2)
            let step: Float = max(abs(middle.x), abs(middle.y)) < 170 ? 8.5 : 11.5
            for column in 0..<max(1, Int(BlockPlan.width(lawn) / step)) {
                for row in 0..<max(1, Int(BlockPlan.depth(lawn) / step)) {
                    let shift = SIMD2(generator.next(), generator.next()) * 0.6 + 0.2, isSkipped = generator.next() < 0.22
                    let x = lawn.x.lowerBound + (Float(column) + shift.x) * step, z = lawn.z.lowerBound + (Float(row) + shift.y) * step
                    guard !isSkipped, !isPark || min(abs(x - middle.x), abs(z - middle.y)) > 3, x < lawn.x.upperBound - 1.4, z < lawn.z.upperBound - 1.4, isFree(x, z) else { continue }
                    plant(x, z, 1.15)
                }
            }
        }
        for variant in 0..<3 {
            let mine = places.enumerated().filter { $0.offset % 3 == variant }
            func matrices(_ detail: TreeModule.Detail) -> [float4x4] {
                mine.filter { Self.detail(at: $0.element.position) == detail }.map { item in
                    Transform(
                        scale: Vector(repeating: item.element.size * 1.05),
                        rotation: simd_quatf(angle: Float(item.offset) * 1.7, axis: Vector(0, 1, 0)), translation: item.element.position
                    ).matrix
                }
            }
            let bark = materials.surface(.bark, tint: SceneColors.trunk.mixed(with: SceneColors.concrete, 0.35))
            let tint = SceneColors.leaves.mixed(with: SceneColors.leavesLight, CGFloat(variant) * 0.5)
            let core = materials.surface(.leaves, tint: tint.mixed(with: .black, 0.45)), leaves = materials.foliage(tint: tint)
            for detail in [TreeModule.Detail.near, .middle, .far] {
                var trunk = MeshWriter(), crown = MeshWriter(), cards = MeshWriter()
                TreeModule(variant: variant).build(trunk: &trunk, crown: &crown, leaves: &cards, detail: detail)
                try await pace.rest()
                let trunkMesh = try trunk.mesh(), leafMesh = try cards.mesh(), crownMesh = try crown.mesh()
                if detail == .near {
                    // Trees by the house stand on their own, so the wind can move them; the others share one mesh.
                    let all = matrices(.near)
                    func moves(_ matrix: float4x4) -> Bool { length(SIMD2(matrix.columns.3.x, matrix.columns.3.z)) < Self.windReach }
                    try addGrove([(trunkMesh, bark, true), (crownMesh, core, true), (leafMesh, leaves, false)], all.filter { !moves($0) }, to: root)
                    try addGrove([(trunkMesh, bark, true), (crownMesh, core, true), (leafMesh, leaves, false)], all.filter(moves), to: calm)
                    for matrix in all.filter(moves) {
                        let tree = Entity()
                        tree.addChild(ModelEntity(mesh: trunkMesh, materials: [bark]))
                        let crownLeaves = ModelEntity(mesh: leafMesh, materials: [leaves])
                        crownLeaves.components.set(DynamicLightShadowComponent(castsShadow: false))
                        tree.addChild(crownLeaves)
                        tree.addChild(ModelEntity(mesh: crownMesh, materials: [core]))
                        tree.transform = Transform(matrix: matrix)
                        swaying.addChild(tree)
                        wind.add(tree)
                        clearView.add(tree: tree)
                    }
                    continue
                }
                try addGrove(
                    [(trunkMesh, bark, false), (crownMesh, core, detail == .middle), (leafMesh, leaves, false)], matrices(detail),
                    to: detail == .middle ? root : distant
                )
            }
        }
    }

    private func addGrove(
        _ parts: [(mesh: MeshResource?, material: any RealityKit.Material, castsShadow: Bool)], _ matrices: [float4x4], to parent: Entity
    ) throws {
        guard !matrices.isEmpty else { return }
        clearView.add(try parts.compactMap { part in
            guard let mesh = part.mesh, let copies = try Copies(mesh: mesh, material: part.material, at: matrices) else { return nil }
            if !part.castsShadow { copies.entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
            parent.addChild(copies.entity)
            return copies
        }, at: matrices)
    }

    @discardableResult
    private func addInstances(_ writer: MeshWriter, _ material: any RealityKit.Material, _ transforms: [float4x4], to parent: Entity? = nil, castsShadow: Bool = true) throws -> Copies? {
        guard !transforms.isEmpty, let copies = try Copies(writer, material: material, at: transforms) else { return nil }
        if !castsShadow { copies.entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
        (parent ?? root).addChild(copies.entity)
        return copies
    }

    // Cars in one lane keep their distance, so the whole lane moves as one body and repeats.
    private func addTraffic() throws {
        let lanes: [(isAlongX: Bool, road: Float, side: Float, kind: Bool, tone: Int)] = [
            (true, roads.x, 1, false, 0), (true, roads.x, -1, true, 2), (false, roads.z, 1, false, 1), (false, roads.z, -1, false, 3)
        ]
        for lane in lanes {
            let entity = Entity(), car = StreetModule.detailedCar(isVan: lane.kind), shift = lane.isAlongX ? 0 : Self.gap / 2
            let turn = Self.turn(lane.isAlongX ? (lane.side > 0 ? 0 : .pi) : (lane.side > 0 ? .pi / 2 : -.pi / 2))
            // Crossing lanes meet the junction half a gap apart.
            let crossing = lane.isAlongX ? roads.z : roads.x, along = lane.side > 0 ? Float(1) : -1, forward: Float = lane.isAlongX ? along : -along
            let places = (-2...1).map { index in
                let place = crossing + forward * shift + Float(index) * Self.gap, across = lane.road + lane.side * 2.2
                return Transform(rotation: turn, translation: lane.isAlongX ? Vector(place, 0.02, across) : Vector(across, 0.02, place)).matrix
            }
            try addPaint(car.body, lane.tone, places, to: entity)
            try addParts(car, places, to: entity)
            root.addChild(entity)
            traffic.append((entity, lane.isAlongX ? Vector(forward, 0, 0) : Vector(0, 0, forward)))
        }
    }

    private static let gap: Float = 116
    private static let speed: Double = 8.5

    func advance(_ seconds: Double, eye: Vector) {
        let away = length(eye), strength = 1 - simd_smoothstep(Self.windDistance.lowerBound, Self.windDistance.upperBound, away), isClose = strength > 0
        if swaying.isEnabled != isClose { (swaying.isEnabled, calm.isEnabled) = (isClose, !isClose) }
        clock += min(seconds, 0.1)
        let way = Float((clock * Self.speed).truncatingRemainder(dividingBy: Double(Self.gap)))
        if isClose { wind.advance(clock, strength: strength) }
        for lane in traffic { lane.entity.position = lane.direction * way }
    }

    private static func turn(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: Vector(0, 1, 0)) }

    private static let paints: [(color: UIColor, metal: Float)] = [
        (SceneColors.porcelain, 0), (UIColor(red: 0.52, green: 0.54, blue: 0.56, alpha: 1), 0.7), (UIColor(red: 0.07, green: 0.08, blue: 0.09, alpha: 1), 0.3),
        (UIColor(red: 0.13, green: 0.20, blue: 0.31, alpha: 1), 0.5), (UIColor(red: 0.30, green: 0.31, blue: 0.32, alpha: 1), 0.6)
    ]

    private func addCars(at places: [Transform]) throws {
        for isVan in [false, true] {
            for isNear in [true, false] {
                let car = isNear ? StreetModule.detailedCar(isVan: isVan) : StreetModule.car(isVan: isVan)
                let mine = places.enumerated().filter { ($0.offset % 3 == 2) == isVan && (length($0.element.translation) < 62) == isNear }
                for index in Self.paints.indices {
                    try addPaint(car.body, index, mine.filter { $0.offset * 7 % 11 % Self.paints.count == index }.map(\.element.matrix), to: root)
                }
                try addParts(car, mine.map(\.element.matrix), to: root)
            }
        }
    }

    private func addPaint(_ body: MeshWriter, _ index: Int, _ transforms: [float4x4], to parent: Entity) throws {
        var coat = materials.plain(Self.paints[index].color, roughness: 0.32, metallic: Self.paints[index].metal)
        coat.clearcoat = .init(floatLiteral: 1)
        coat.clearcoatRoughness = .init(floatLiteral: 0.04)
        try addInstances(body, coat, transforms, to: parent)
    }

    // The body alone throws the shadow: wheels and glass are inside its outline.
    private func addParts(_ car: StreetModule.Car, _ transforms: [float4x4], to parent: Entity) throws {
        try addInstances(car.glass, materials.glass(tint: SceneColors.glass.mixed(with: .black, 0.6)), transforms, to: parent, castsShadow: false)
        try addInstances(car.dark, materials.plain(SceneColors.asphalt.mixed(with: .black, 0.7), roughness: 0.7), transforms, to: parent, castsShadow: false)
        try addInstances(car.rim, materials.plain(SceneColors.concrete, roughness: 0.25, metallic: 0.9), transforms, to: parent, castsShadow: false)
        try addLights(car.front, day: SceneColors.porcelain, night: SceneColors.lamp.mixed(with: .white, 0.7), transforms, to: parent)
        try addLights(car.rear, day: SceneColors.safety.mixed(with: .red, 0.7).mixed(with: .black, 0.45), night: SceneColors.safety.mixed(with: .red, 0.7), transforms, to: parent)
    }

    private func addLights(_ writer: MeshWriter, day: UIColor, night: UIColor, _ transforms: [float4x4], to parent: Entity? = nil) throws {
        let material = materials.plain(day, roughness: 0.3), dark = UnlitMaterial(color: night)
        if let copies = try addInstances(writer, material, transforms, to: parent, castsShadow: false) { lamps.append((copies.entity, material, dark)) }
    }

    // Street lamps and cars parked along the kerbs and in the yards.
    private func addStreet(plot: PlotRect) throws {
        let offset = Self.roadWidth / 2 + 0.7
        var poles: [float4x4] = [], parked: [Transform] = []
        for (index, along) in stride(from: Float(-240), through: 240, by: 24).enumerated() {
            let side: Float = index % 2 == 0 ? 1 : -1
            for road in plan.alongX where abs(road) < 170 && !plan.alongZ.contains(where: { abs($0 - along) < 8 }) {
                poles.append(Transform(rotation: Self.turn(side > 0 ? .pi : 0), translation: Vector(along, 0.1, road + side * offset)).matrix)
            }
            for road in plan.alongZ where abs(road) < 170 && !plan.alongX.contains(where: { abs($0 - along) < 8 }) {
                poles.append(Transform(rotation: Self.turn(side > 0 ? -.pi / 2 : .pi / 2), translation: Vector(road + side * offset, 0.1, along)).matrix)
            }
        }
        for place in plan.parking where abs(place.x.lowerBound) < 190 && abs(place.z.lowerBound) < 190 {
            for x in stride(from: place.x.lowerBound + 1.35, to: place.x.upperBound - 1, by: 2.7) where generator.next() > 0.42 {
                parked.append(Transform(rotation: Self.turn(generator.next() > 0.3 ? .pi / 2 : -.pi / 2), translation: Vector(x, 0.02, place.z.lowerBound + 2.6)))
            }
        }
        for road in [roads.y, plan.alongX[2]] {
            for x in stride(from: Float(-130), to: 130, by: 6.4) where generator.next() > 0.5 && !plan.alongZ.contains(where: { abs($0 - x) < 11 }) {
                parked.append(Transform(rotation: Self.turn(.pi), translation: Vector(x, 0.02, road - 3.4)))
            }
        }
        let lamp = StreetModule.lamp()
        try addInstances(lamp.pole, materials.material("MetalGraphite"), poles, castsShadow: false)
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
