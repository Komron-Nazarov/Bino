import BinoCore
import RealityKit
import UIKit

// Everything that comes and goes on the plot: fence, pit, foundation, crane, then the yard.
@MainActor
final class ConstructionStages {
    let root = Entity()
    private let house: House
    private let materials: SceneMaterials
    private let area: PlotArea

    private let lawn = Entity(), soil = Entity(), lid = Entity(), soilLid = Entity()
    private let fence = Entity(), marking = Entity(), pit = Entity(), heaps = Entity(), slab = Entity(), rebar = Entity()
    private let crane = Entity(), jib = Entity(), yard = Entity(), saplings = Entity(), entranceLights = Entity()
    private var mast: Copies?
    private var mastCount = -1
    private var trees: [Entity] = []

    private static let depth: Float = 3.6
    private static let mastStep: Float = 3

    init(house: House, area: PlotArea, materials: SceneMaterials) throws {
        self.house = house
        self.area = area
        self.materials = materials
        try buildGround()
        try buildFence()
        try buildPit()
        try buildCrane()
        try buildYard()
        for entity in [lawn, soil, lid, soilLid, fence, marking, pit, heaps, slab, rebar, crane, yard, saplings, entranceLights] {
            root.addChild(entity)
        }
    }

    func update(_ progress: BuildProgress, treeAge: Double, isEvening: Bool) throws {
        let started = progress.month > 0, finished = progress[.handover]
        let excavation = Float(progress[.excavation]), foundation = Float(progress[.foundation])
        let isPitOpen = excavation > 0 && foundation < 1
        let isSoil = started && finished < 0.5
        lawn.isEnabled = !isSoil
        soil.isEnabled = isSoil
        lid.isEnabled = !isSoil && !isPitOpen
        soilLid.isEnabled = isSoil && !isPitOpen
        fence.isEnabled = started && finished < 1
        marking.isEnabled = started && excavation == 0

        pit.isEnabled = isPitOpen
        pit.scale.y = max(excavation, 0.02)
        heaps.isEnabled = excavation > 0 && foundation < 1
        heaps.scale = Vector(repeating: 1) * Vector(1, max(0.05, excavation * (1 - foundation * 0.8)), 1)
        slab.isEnabled = foundation > 0 && progress[.frame] < 1
        slab.position.y = -Self.depth + min(foundation * 1.3, 1) * (Self.depth - 0.02)
        rebar.isEnabled = foundation > 0 && progress[.frame] == 0
        rebar.position.y = slab.position.y

        try updateCrane(progress)
        yard.isEnabled = finished > 0.5
        saplings.isEnabled = finished == 1
        entranceLights.isEnabled = isEvening && progress[.finishing] > 0
        let growth = 0.45 + 0.55 * Float(treeAge / ProjectPlan.treeGrowthYears)
        for tree in trees { tree.scale = Vector(repeating: growth) }
    }

    // MARK: Crane

    private func updateCrane(_ progress: BuildProgress) throws {
        let isWorking = progress[.foundation] > 0 && progress[.roof] < 1
        crane.isEnabled = isWorking
        guard isWorking else { return }
        let level = Float(progress.frameLevel(maxFloors: house.maxFloors)) * FacadeModule.height
        let height = max(level + 14, 21), count = Int((height / Self.mastStep).rounded(.up))
        if count != mastCount {
            mastCount = count
            try mast?.place(at: (0..<count).map { Transform(translation: Vector(0, Float($0) * Self.mastStep, 0)).matrix })
        }
        jib.position.y = Float(count) * Self.mastStep
        jib.orientation = simd_quatf(angle: Float(progress.month) * 1.9, axis: Vector(0, 1, 0))
    }

    private func buildCrane() throws {
        let yellow = materials.surface(.rust, tint: SceneColors.safety, roughness: 0.9, metallic: 0.2)
        let step = Self.mastStep, half: Float = 0.8, bar: Float = 0.14
        var segment = MeshWriter()
        for x in [-half, half] {
            for z in [-half, half] { segment.box(centre: Vector(x, step / 2, z), size: Vector(bar, step, bar)) }
        }
        for y in [Float(0), step / 2] {
            for side in [-half, half] {
                segment.box(centre: Vector(0, y, side), size: Vector(half * 2, bar, bar))
                segment.box(centre: Vector(side, y, 0), size: Vector(bar, bar, half * 2))
            }
        }
        mast = try Copies(segment, material: yellow)
        if let mast { crane.addChild(mast.entity) }

        let reach = min(area.halfWidth + 14, 46)
        var arm = MeshWriter()
        arm.box(centre: Vector(0, 1, 0), size: Vector(2, 2, 2))
        for (y, z) in [(Float(0.4), Float(-0.5)), (0.4, 0.5), (1.5, 0)] {
            arm.box(centre: Vector((reach - 12) / 2, y, z), size: Vector(reach + 12, bar, bar))
        }
        for x in stride(from: Float(-12), through: reach, by: 2) { arm.box(centre: Vector(x, 0.9, 0), size: Vector(bar, 1.1, 1)) }
        arm.box(centre: Vector(0, 4.5, 0), size: Vector(0.4, 6, 0.4))
        jib.addChild(ModelEntity(mesh: try arm.mesh(), materials: [yellow]))
        var weight = MeshWriter(), rope = MeshWriter()
        weight.box(centre: Vector(-10.5, -0.6, 0), size: Vector(2.6, 2, 1.4))
        rope.box(centre: Vector(reach * 0.72, -3.5, 0), size: Vector(0.06, 7, 0.06))
        rope.box(centre: Vector(reach * 0.72, -7.2, 0), size: Vector(2.4, 0.25, 1.2))
        jib.addChild(ModelEntity(mesh: try weight.mesh(), materials: [materials.surface(.concrete, tint: SceneColors.concrete)]))
        jib.addChild(ModelEntity(mesh: try rope.mesh(), materials: [materials.material("MetalGraphite")]))
        crane.addChild(jib)
        crane.position = Vector(area.halfWidth * 0.35, 0, area.house.north - 5)
    }

    // MARK: Ground and pit

    private func buildGround() throws {
        let plot = area.plot, hole = area.pit
        var ground = MeshWriter()
        ground.ground(x: plot.x, z: plot.z.lowerBound...hole.z.lowerBound, y: -0.03)
        ground.ground(x: plot.x, z: hole.z.upperBound...plot.z.upperBound, y: -0.03)
        ground.ground(x: plot.x.lowerBound...hole.x.lowerBound, z: hole.z, y: -0.03)
        ground.ground(x: hole.x.upperBound...plot.x.upperBound, z: hole.z, y: -0.03)
        var cover = MeshWriter()
        cover.ground(x: hole.x, z: hole.z, y: -0.03)
        let grass = materials.surface(.grass, tint: SceneColors.grass), earth = materials.surface(.soil, tint: SceneColors.soil)
        for (entity, writer, material) in [(lawn, ground, grass), (soil, ground, earth), (lid, cover, grass), (soilLid, cover, earth)] {
            entity.addChild(flat(try writer.mesh(), material))
        }
    }

    private func buildPit() throws {
        let hole = area.pit, slope: Float = 2.2, y = -Self.depth
        let inner = PlotRect(
            x: (hole.x.lowerBound + slope)...(hole.x.upperBound - slope), z: (hole.z.lowerBound + slope)...(hole.z.upperBound - slope)
        )
        var walls = MeshWriter()
        let top = hole.corners(y: -0.03), bottom = inner.corners(y: y)
        for index in top.indices {
            let next = (index + 1) % top.count
            walls.quad(top[index], top[next], bottom[next], bottom[index])
        }
        walls.ground(x: inner.x, z: inner.z, y: y)
        pit.addChild(ModelEntity(mesh: try walls.mesh(), materials: [materials.surface(.soil, tint: SceneColors.soil)]))

        var heap = MeshWriter()
        for (index, share) in [Float(0.15), 0.4, 0.62, 0.88].enumerated() {
            let x = area.plot.x.lowerBound + share * (area.plot.x.upperBound - area.plot.x.lowerBound)
            heap.blob(centre: Vector(x, 0, area.plot.z.lowerBound + 5), radius: Vector(5.5, 3, 3.4), seed: index, rings: 6, segments: 12)
        }
        heaps.addChild(ModelEntity(mesh: try heap.mesh(), materials: [materials.surface(.soil, tint: SceneColors.soil)]))

        var concrete = MeshWriter(), rods = MeshWriter()
        for part in house.parts where part.baseFloor == 0 {
            let turn = simd_quatf(angle: Float(part.rotation) * .pi / 180, axis: Vector(0, 1, 0))
            let shift = Vector(Float(part.x), 0, Float(part.z))
            let outline = FacadeModule.outline(of: HouseAssembly.outline(part), y: 0, grow: 0.4).map { turn.act($0) + shift }
            concrete.cap(outline)
            for index in outline.indices {
                let a = outline[index], b = outline[(index + 1) % outline.count], down = Vector(0, -0.7, 0)
                concrete.quad(a + down, b + down, b, a)
            }
            for x in stride(from: -part.width / 2 + 1, through: part.width / 2 - 1, by: 2.4) {
                for z in stride(from: -part.depth / 2 + 1, through: part.depth / 2 - 1, by: 2.4) {
                    let point = turn.act(Vector(Float(x), 0, Float(z))) + shift
                    guard part.shape == .box || abs(x) + abs(z) < part.width * 0.68 else { continue }
                    rods.box(centre: point + Vector(0, 0.55, 0), size: Vector(0.05, 1.1, 0.05))
                }
            }
        }
        slab.addChild(ModelEntity(mesh: try concrete.mesh(), materials: [materials.surface(.concrete, tint: SceneColors.concrete)]))
        rebar.addChild(ModelEntity(mesh: try rods.mesh(), materials: [materials.surface(.rust, tint: SceneColors.trunk, metallic: 0.3)]))
    }

    private func buildFence() throws {
        let plot = area.plot
        var panels = MeshWriter(), posts = MeshWriter(), stakes = MeshWriter(), cabins = MeshWriter()
        let height: Float = 2.1
        let centre = Vector((plot.x.lowerBound + plot.x.upperBound) / 2, height / 2, (plot.z.lowerBound + plot.z.upperBound) / 2)
        let size = Vector(plot.x.upperBound - plot.x.lowerBound - 1, height, plot.z.upperBound - plot.z.lowerBound - 1)
        for (index, face) in MeshWriter.boxFaces(centre: centre, size: size).enumerated() {
            // Gate in the middle of the south side.
            let spans = index == 0 ? [0...(face.width / 2 - 4), (face.width / 2 + 4)...face.width] : [0...face.width]
            for span in spans {
                panels.block(face, span, 0.15...height, -0.03...0.03)
                panels.panel(Face(
                    origin: face.point(face.width, 0), right: -face.right, normal: -face.normal, width: face.width
                ), (face.width - span.upperBound)...(face.width - span.lowerBound), 0.15...height, depth: 0.03)
                for u in stride(from: span.lowerBound, through: span.upperBound, by: 3) {
                    posts.block(face, u...(u + 0.1), 0...(height + 0.15), -0.08...0.08)
                }
            }
        }
        for corner in area.pit.corners(y: 0) + [Vector(0, 0, area.pit.z.lowerBound), Vector(0, 0, area.pit.z.upperBound)] {
            stakes.box(centre: corner + Vector(0, 0.6, 0), size: Vector(0.14, 1.2, 0.14))
        }
        let corners = area.pit.corners(y: 0)
        for index in corners.indices {
            let a = corners[index], b = corners[(index + 1) % corners.count]
            stakes.box(centre: (a + b) / 2 + Vector(0, 0.9, 0), size: abs(b - a) + Vector(0.05, 0.05, 0.05))
        }
        for index in 0..<2 {
            cabins.box(centre: Vector(plot.x.lowerBound + 4, 1.4, plot.z.upperBound - 5 - Float(index) * 7), size: Vector(2.6, 2.7, 6))
        }
        fence.addChild(ModelEntity(mesh: try panels.mesh(), materials: [materials.plain(SceneColors.paving, roughness: 0.7)]))
        fence.addChild(ModelEntity(mesh: try posts.mesh(), materials: [materials.material("MetalGraphite")]))
        fence.addChild(ModelEntity(mesh: try cabins.mesh(), materials: [materials.surface(.rust, tint: SceneColors.safety, metallic: 0.2)]))
        marking.addChild(ModelEntity(mesh: try stakes.mesh(), materials: [materials.plain(SceneColors.safety)]))
    }

    // MARK: Yard

    private func buildYard() throws {
        if HouseAssembly.isShowpiece(house) {
            yard.addChild(try ShowpieceYard(house: house, area: area, materials: materials).build())
            return try plantTrees()
        }
        var paving = MeshWriter(), wood = MeshWriter(), metal = MeshWriter(), lamps = MeshWriter(), sand = MeshWriter()
        for part in house.parts where part.baseFloor == 0 {
            let turn = simd_quatf(angle: Float(part.rotation) * .pi / 180, axis: Vector(0, 1, 0))
            let outline = FacadeModule.outline(of: HouseAssembly.outline(part), y: 0.02 + Float(part.id) * 0.001, grow: 3.4)
            paving.cap(outline.map { turn.act($0) + Vector(Float(part.x), 0, Float(part.z)) })
        }
        let plot = area.plot, south = Float(house.southEdge)
        paving.ground(x: -2...2, z: south...plot.z.upperBound, y: 0.016)
        paving.ground(x: plot.x, z: (plot.z.upperBound - 4)...(plot.z.upperBound - 1.8), y: 0.013)
        paving.ground(x: plot.x, z: (plot.z.lowerBound + 8)...(plot.z.lowerBound + 10), y: 0.013)
        for x in stride(from: plot.x.lowerBound + 6, through: plot.x.upperBound - 6, by: 12) {
            for z in [plot.z.upperBound - 5, plot.z.lowerBound + 7] {
                metal.cylinder(base: Vector(x, 0, z), radius: 0.07, height: 3.6, sides: 6)
                lamps.blob(centre: Vector(x, 3.75, z), radius: Vector(0.24, 0.2, 0.24), seed: 0, rings: 4, segments: 8)
                wood.box(centre: Vector(x + 3, 0.45, z), size: Vector(1.8, 0.09, 0.5))
                metal.box(centre: Vector(x + 3, 0.2, z), size: Vector(1.5, 0.4, 0.1))
            }
        }
        let play = Vector(plot.x.lowerBound + 9, 0, plot.z.lowerBound + 4)
        sand.ground(x: (play.x - 5)...(play.x + 5), z: (play.z - 3)...(play.z + 3), y: 0.02)
        wood.box(centre: play + Vector(-2.5, 1.2, 0), size: Vector(1.6, 0.12, 1.6))
        for x in [Float(-3.2), -1.8] { for z in [Float(-0.7), 0.7] {
            metal.box(centre: play + Vector(x, 1.2, z), size: Vector(0.1, 2.4, 0.1))
        } }
        metal.box(centre: play + Vector(2.4, 2.2, 0), size: Vector(3.4, 0.1, 0.1))
        for x in [Float(0.8), 4] { metal.box(centre: play + Vector(x, 1.1, 0), size: Vector(0.1, 2.2, 0.1)) }
        for x in [Float(1.8), 3] {
            metal.box(centre: play + Vector(x, 1.35, 0), size: Vector(0.04, 1.7, 0.04))
            wood.box(centre: play + Vector(x, 0.5, 0), size: Vector(0.5, 0.06, 0.3))
        }
        yard.addChild(flat(try paving.mesh(), materials.surface(.flagstone, tint: SceneColors.paving)))
        yard.addChild(flat(try sand.mesh(), materials.surface(.soil, tint: SceneColors.safety.mixed(with: SceneColors.paving, 0.6))))
        yard.addChild(ModelEntity(mesh: try wood.mesh(), materials: [materials.material("WoodLarch")]))
        yard.addChild(ModelEntity(mesh: try metal.mesh(), materials: [materials.material("MetalGraphite")]))
        yard.addChild(ModelEntity(mesh: try lamps.mesh(), materials: [UnlitMaterial(color: SceneColors.lamp.mixed(with: .white, 0.3))]))
        try plantTrees()

        var glow = MeshWriter()
        for part in house.parts where part.baseFloor == 0 && !part.sides.isEmpty && !HouseAssembly.isShowpiece(house) {
            let face = UnitWindows.world(FacadeModule.faces(of: HouseAssembly.outline(part))[0], part: part, floor: 0)
            let bays = FacadeModule.bayCount(face), width = face.width / Float(bays)
            for bay in 0..<bays where bay % 6 == bays % 6 / 2 {
                let centre = (Float(bay) + 0.5) * width
                glow.panel(face, (centre - 0.6)...(centre + 0.6), 0.1...2.45, depth: -0.22)
            }
        }
        if !glow.isEmpty { entranceLights.addChild(ModelEntity(mesh: try glow.mesh(), materials: [UnlitMaterial(color: SceneColors.lamp)])) }
    }

    // Young trees are separate entities because each one grows around its own trunk.
    private func plantTrees() throws {
        let plot = area.plot
        var trunk = MeshWriter(), crown = MeshWriter(), cards = MeshWriter()
        TreeModule(variant: 0).build(trunk: &trunk, crown: &crown, leaves: &cards)
        let trunkMesh = try trunk.mesh(), crownMesh = try crown.mesh(), leafMesh = try cards.mesh()
        let bark = materials.surface(.wood, tint: SceneColors.trunk), core = materials.surface(.leaves, tint: SceneColors.leavesLight.mixed(with: .black, 0.35)), leaves = materials.foliage(tint: SceneColors.leavesLight)
        let taken = HouseExtras(house: house).footprint
        let doors = HouseAssembly.isShowpiece(house) ? ShowpieceYard.entrances(house) : []
        let count = max(4, Int((plot.x.upperBound - plot.x.lowerBound) / 9))
        for index in 0..<count {
            let x = plot.x.lowerBound + 3 + (Float(index) + 0.5) / Float(count) * (plot.x.upperBound - plot.x.lowerBound - 6)
            for z in [plot.z.lowerBound + 12, plot.z.upperBound - 7] where (abs(x) > 4 || z < 0 || !doors.isEmpty) && taken?.contains(SIMD2(x, z), margin: 1.5) != true && !doors.contains(where: { abs($0 - x) < 2.8 }) {
                let tree = Entity()
                tree.addChild(ModelEntity(mesh: trunkMesh, materials: [bark]))
                tree.addChild(ModelEntity(mesh: crownMesh, materials: [core]))
                tree.addChild(ModelEntity(mesh: leafMesh, materials: [leaves]))
                tree.position = Vector(x, 0, z)
                tree.orientation = simd_quatf(angle: Float(index) * 1.3, axis: Vector(0, 1, 0))
                trees.append(tree)
                saplings.addChild(tree)
            }
        }
    }

    private func flat(_ mesh: MeshResource, _ material: any RealityKit.Material) -> ModelEntity {
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.components.set(DynamicLightShadowComponent(castsShadow: false))
        return entity
    }
}

struct PlotRect {
    let x: ClosedRange<Float>
    let z: ClosedRange<Float>

    func contains(_ point: SIMD2<Float>, margin: Float = 0) -> Bool {
        point.x > x.lowerBound - margin && point.x < x.upperBound + margin
            && point.y > z.lowerBound - margin && point.y < z.upperBound + margin
    }

    // Counterclockwise from above, starting in the south-west.
    func corners(y: Float) -> [Vector] {
        [
            Vector(x.lowerBound, y, z.upperBound), Vector(x.upperBound, y, z.upperBound),
            Vector(x.upperBound, y, z.lowerBound), Vector(x.lowerBound, y, z.lowerBound)
        ]
    }
}

struct PlotArea {
    let house: (west: Float, east: Float, north: Float, south: Float)
    let plot: PlotRect
    let pit: PlotRect
    let halfWidth: Float

    init(house model: House) {
        // Turned parts are measured by their corners.
        var west: Float = .infinity, east: Float = -.infinity, north: Float = .infinity, south: Float = -.infinity
        for part in model.parts {
            let turn = simd_quatf(angle: Float(part.rotation) * .pi / 180, axis: Vector(0, 1, 0))
            for corner in FacadeModule.outline(of: HouseAssembly.outline(part), y: 0) {
                let point = turn.act(corner) + Vector(Float(part.x), 0, Float(part.z))
                (west, east) = (min(west, point.x), max(east, point.x))
                (north, south) = (min(north, point.z), max(south, point.z))
            }
        }
        house = (west, east, north, south)
        halfWidth = max(-west, east)
        plot = PlotRect(x: (-halfWidth - 13)...(halfWidth + 13), z: (north - 20)...(Float(model.southEdge) + 13))
        pit = PlotRect(x: (west - 3)...(east + 3), z: (north - 3)...(south + 3))
    }
}
