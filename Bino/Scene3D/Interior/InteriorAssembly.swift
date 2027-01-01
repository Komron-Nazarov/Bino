import BinoCore
import RealityKit
import UIKit

struct InteriorInput: Equatable {
    enum View: Equatable {
        case walk, finish(FinishPart), plan, window(floor: Int)

        var isWalk: Bool {
            switch self {
            case .walk, .finish: true
            case .plan, .window: false
            }
        }
    }

    var unit: Int
    var plan: FlatPlan
    var level: Int
    var ceiling: Double
    var view: View
    // Behind a glass facade every outer wall is a window.
    var isGlass = false
    var openEdges: Set<PlanEdge> = []

    func shown(_ graph: PlanGraph) -> PlanGraph { isGlass ? graph.glazed(openEdges) : graph }
}

// One flat with its walls, doors, furniture and lamps, standing at its real place in the house.
@MainActor
final class InteriorAssembly {
    let root = Entity()
    var place: UnitPlace
    private(set) var bounds = (min: Point(0, 0), max: Point(1, 1))
    private(set) var graph = PlanGraph()

    private let materials: SceneMaterials
    private let sky: EnvironmentResource?
    private let days = Entity()
    private let content = Entity(), shell = Entity(), cover = Entity(), tops = Entity(), low = Entity(), furniture = Entity(), lights = Entity()
    private var lamp: ModelEntity?
    private var glows: [Entity] = []
    private var doors: [(entity: Entity, centre: Point, closed: Float, swing: Float, share: Float)] = []
    private var pieces: [Int: (kind: FurnitureKind, entity: Entity)] = [:]
    private var models: [FurnitureKind: Entity] = [:]
    private var applied: InteriorInput?
    // Surfaces that change their colour in place.
    private var painted: [(entity: ModelEntity, part: FinishPart, room: PlanRoom)] = []
    private var isEvening: Bool?

    private var fabric = ""
    private let mirrors = Entity()
    private var mirrorKey: MirrorKey?
    private var panes: [(pane: Entity, world: Entity)] = []
    private var twins: [(light: Entity, twin: Entity)] = []

    init(place: UnitPlace, materials: SceneMaterials, sky: EnvironmentResource?) {
        self.sky = sky
        self.place = place
        self.materials = materials
        for part in [shell, cover, tops, low, furniture, lights, days, mirrors] { content.addChild(part) }
        root.addChild(content)
        root.orientation = simd_quatf(angle: Float(place.rotation) * .pi / 180, axis: Vector(0, 1, 0))
    }

    func update(_ input: InteriorInput, isEvening evening: Bool, daylight: Float = 1, hasMirrors: Bool = false) throws {
        let level = input.plan.levels[min(input.level, input.plan.levels.count - 1)]
        let wanted = input.shown(level.graph)
        if applied?.level != input.level || graph != wanted || baths(applied?.plan) != baths(input.plan) {
            graph = wanted
            bounds = graph.bounds
            try rebuild(input)
            isEvening = nil
        } else if applied?.plan.finishes != input.plan.finishes || applied?.plan.roomFinishes != input.plan.roomFinishes {
            for (entity, part, room) in painted { entity.model?.materials = [paint(part, input.plan.finish(part, in: room, level: input.level))] }
        }
        // The ground floor sits a little above the paving.
        let height = max(place.height + Double(input.level) * House.floorHeight, 0.15)
        root.position = Vector(Float(place.facade.x), Float(height), Float(place.facade.z))
        content.position = Vector(-Float(bounds.min.x + bounds.max.x) / 2, 0, -Float(bounds.max.z))
        if fabric != input.plan.finishes.fabric {
            fabric = input.plan.finishes.fabric
            for entity in Array(models.values) + pieces.values.map(\.entity) { dress(entity) }
        }
        try placeFurniture(level.items)
        cover.isEnabled = input.view != .plan
        shell.isEnabled = input.view != .plan
        for part in [tops, low] { part.isEnabled = input.view == .plan }
        // Without the ceiling the lamps hang higher, so the walls get no bright spots.
        let isModel = input.view == .plan
        for lamp in lights.children {
            lamp.position.y = Float(input.ceiling) + (isModel ? 0.9 : -1.15)
            lamp.components[PointLightComponent.self]?.intensity = isModel ? 48_000 : Float(lamp.name) ?? 16_000
        }
        for case let light in days.children {
            guard var beam = light.components[SpotLightComponent.self] else { continue }
            beam.intensity = (Float(light.name) ?? 0) * (0.25 + 0.75 * daylight)
            light.components.set(beam)
        }
        if isEvening != evening || (applied?.view == .plan) != isModel {
            isEvening = evening
            lights.isEnabled = evening
            days.isEnabled = !evening
            for glow in glows { glow.isEnabled = evening }
            if let sky { content.components.set(ImageBasedLightComponent(source: .single(sky), intensityExponent: evening ? (isModel ? -0.8 : -1.55) : 1.15)) }
            lamp?.model?.materials = [evening ? UnlitMaterial(color: SceneColors.lamp.mixed(with: .white, 0.5)) : materials.plain(SceneColors.porcelain)]
        }
        applied = input
        for part in [shell, cover, low, tops, furniture] { receiveLight(part) }
        try showMirrors(hasMirrors && input.view.isWalk ? level.items : [], input: input, isEvening: evening)
    }

    private func baths(_ plan: FlatPlan?) -> [PlacedItem] { plan?.levels.flatMap { $0.items.filter { [.bathtub, .shower].contains($0.kind) } } ?? [] }

    // MARK: Mirrors

    private struct MirrorKey: Equatable { let plan: FlatPlan, level: Int, isEvening: Bool, isOn: Bool }

    // Behind the glass stands the same flat turned inside out, seen only through the mirror.
    private func showMirrors(_ items: [PlacedItem], input: InteriorInput, isEvening: Bool) throws {
        let key = MirrorKey(plan: input.plan, level: input.level, isEvening: isEvening, isOn: !items.isEmpty)
        if key != mirrorKey {
            mirrorKey = key
            mirrors.children.removeAll()
            (twins, panes) = ([], [])
            for item in items where item.kind == .sink { try addMirror(item) }
        }
        for (light, twin) in twins {
            if let beam = light.components[SpotLightComponent.self] { twin.components.set(beam) }
        }
    }

    // The second flat is drawn only for somebody who stands in front of the glass and not far away.
    func watchMirrors(from eye: Vector) {
        for (pane, world) in panes {
            let local = pane.convert(position: eye, from: nil), isSeen = local.z > 0 && length(local) < Self.mirrorReach
            if pane.isEnabled != isSeen { (pane.isEnabled, world.isEnabled) = (isSeen, isSeen) }
        }
    }

    private static let mirrorReach: Float = 7

    private func addMirror(_ item: PlacedItem) throws {
        let turn = simd_quatf(angle: Float(item.rotation) * .pi / 180, axis: Vector(0, 1, 0)), normal = turn.act(Vector(0, 0, 1))
        let centre = Vector(Float(item.position.x), 1.55, Float(item.position.z)) + normal * (0.034 - Float(item.kind.size.depth) / 2)
        let world = Entity(), room = Entity(), light = Entity()
        world.components.set(WorldComponent())
        for part in [shell, cover, furniture, lights, days] {
            let copy = part.clone(recursive: true)
            room.addChild(copy)
            if part === days || part === lights { twins += zip(part.children, copy.children).map { ($0, $1) } }
        }
        if let source = content.components[ImageBasedLightComponent.self] { light.components.set(source) }
        world.addChild(light)
        reflect(room, light: light)
        let mirrored = matrix_identity_float4x4 - simd_float4x4(rows: [
            SIMD4(normal * normal.x, 0), SIMD4(normal * normal.y, 0), SIMD4(normal * normal.z, 0), .zero
        ]) * 2
        var place = mirrored
        place.columns.3 = SIMD4(normal * 2 * dot(normal, centre), 1)
        room.transform.matrix = place
        world.addChild(room)
        mirrors.addChild(world)

        var glass = MeshWriter()
        let size = SIMD2(Float(item.kind.size.width) - 0.06, 0.8) / 2
        glass.card(centre: .zero, right: Vector(size.x, 0, 0), up: Vector(0, size.y, 0), normal: Vector(0, 0, 1))
        let pane = ModelEntity(mesh: try glass.mesh(), materials: [PortalMaterial()])
        pane.components.set(PortalComponent(target: world, clippingPlane: .init(position: .zero, normal: Vector(0, 0, -1))))
        panes.append((pane, world))
        pane.position = centre
        pane.orientation = turn
        mirrors.addChild(pane)
    }

    private func reflect(_ entity: Entity, light: Entity) {
        if var model = entity.components[ModelComponent.self] {
            entity.components.set(ImageBasedLightReceiverComponent(imageBasedLight: light))
            model.materials = model.materials.map { material in
                guard var body = material as? PhysicallyBasedMaterial else { return material }
                body.faceCulling = .none
                return body
            }
            entity.components.set(model)
        }
        for child in entity.children { reflect(child, light: light) }
    }

    private func receiveLight(_ entity: Entity) {
        if entity.components.has(ModelComponent.self), !entity.components.has(ImageBasedLightReceiverComponent.self) {
            entity.components.set(ImageBasedLightReceiverComponent(imageBasedLight: content))
        }
        for child in entity.children { receiveLight(child) }
    }

    // MARK: Coordinates

    func world(_ point: Point, height: Float) -> Vector {
        let ground = place.world(point, bounds: bounds)
        return Vector(Float(ground.x), root.position.y + height, Float(ground.z))
    }

    func worldDirection(_ direction: Vector) -> Vector { root.orientation.act(direction) }

    // Point of the floor under a ray, in plan coordinates.
    func floorPoint(from origin: Vector, along direction: Vector) -> Point? {
        guard direction.y < -0.02 else { return nil }
        let hit = origin + direction * ((root.position.y - origin.y) / direction.y)
        let local = root.orientation.inverse.act(hit - root.position) - content.position
        return Point(Double(local.x), Double(local.z))
    }

    // Follows a ray through the flat until it meets furniture, the floor, a wall or the ceiling.
    func touched(from origin: Vector, along direction: Vector, items: [PlacedItem], ceiling: Float) -> SceneController.Touched? {
        let turn = root.orientation.inverse, start = turn.act(origin - root.position) - content.position, way = turn.act(direction)
        let rooms = graph.rooms()
        var last = rooms.first { $0.contains(Point(Double(start.x), Double(start.z))) }
        for step in 1..<700 {
            let here = start + way * (Float(step) * 0.02), point = Point(Double(here.x), Double(here.z))
            let isWet = last.map { graph.kind(of: $0, among: rooms) == .bathroom } ?? false
            if here.y <= 0 { return .floor(point) }
            if here.y >= ceiling - 0.1 { return .part(.ceiling, last?.label) }
            if let item = items.last(where: { !$0.kind.isFlat && here.y < Float($0.kind.size.height) && $0.contains(point) }) {
                return [.sofa, .cornerSofa, .armchair, .doubleBed, .singleBed, .chair, .barStool, .officeChair].contains(item.kind) ? .part(.fabric, nil) : nil
            }
            let isWall = graph.walls.contains { graph.segment($0).distance(to: point) < $0.thickness / 2 }
            if isWall {
                let isOpening = graph.openings.contains { opening in graph.centre(of: opening).map { $0.distance(to: point) < opening.width / 2 } ?? false && here.y < Float(opening.height) + (opening.kind == .window ? 0.5 : 0) }
                if !isOpening {
                    guard let last, isWet else { return .part(.walls, last?.label) }
                    let edge = RoomShell.nearestEdge(last, to: point)
                    return .part(edge == RoomShell.accentEdge(last, items: items) ? .accent : .wallTile, last.label)
                }
            } else {
                last = rooms.first { $0.contains(point) } ?? nil
                if last == nil { return nil }
            }
        }
        return nil
    }

    var centre: Vector { world(Point((bounds.min.x + bounds.max.x) / 2, (bounds.min.z + bounds.max.z) / 2), height: 0) }

    // MARK: Doors

    // Doors swing open in front of the walker and close behind.
    func moveDoors(seconds: Float, isInstant: Bool, swing: (Point) -> Float) {
        for index in doors.indices {
            let goal = swing(doors[index].centre)
            let share = doors[index].share
            guard share != goal else { continue }
            let step = isInstant ? 1 : seconds / 0.5
            setDoor(index, to: goal > share ? min(share + step, goal) : max(share - step, goal))
        }
    }

    private func setDoor(_ index: Int, to share: Float) {
        guard doors[index].share != share else { return }
        doors[index].share = share
        let eased = share * abs(share) * (3 - 2 * abs(share))
        doors[index].entity.orientation = simd_quatf(angle: doors[index].closed + eased * doors[index].swing, axis: Vector(0, 1, 0))
    }

    // MARK: Building

    private func rebuild(_ input: InteriorInput) throws {
        for part in [shell, cover, tops, low, lights, days] { part.children.removeAll() }
        glows = []
        painted = []
        doors.removeAll()
        lamp = nil
        let rooms = RoomShell(graph: graph, isGlass: input.isGlass, ceiling: input.ceiling, items: input.plan.levels[min(input.level, input.plan.levels.count - 1)].items)
        let shapes = graph.rooms()
        func body(_ mesh: MeshResource, _ surface: RoomSurface) -> ModelEntity {
            guard case .paint(let part, let number) = surface else { return ModelEntity(mesh: mesh, materials: [material(surface)]) }
            let entity = ModelEntity(mesh: mesh, materials: [paint(part, input.plan.finish(part, in: shapes[number], level: input.level))])
            painted.append((entity, part, shapes[number]))
            return entity
        }
        for (parent, meshes) in [(shell, rooms.inner), (cover, rooms.cover)] {
            for (surface, writer) in meshes where !writer.isEmpty {
                let entity = body(try writer.mesh(), surface)
                if [.glass, .lamp, .shade, .glow, .sheer, .picture].contains(surface) { entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
                if surface == .lamp { lamp = entity }
                if surface == .glow { glows.append(entity) }
                parent.addChild(entity)
            }
        }
        // The model: the same walls up to the chest, with their outer side and the edge of the slab.
        for (surface, writer) in rooms.inner.merging([.outside: rooms.cover[.outside] ?? MeshWriter()], uniquingKeysWith: { first, _ in first }) where ![.glow, .picture].contains(surface) {
            let short = writer.cut(at: RoomShell.modelHeight)
            guard !short.isEmpty else { continue }
            let entity = body(try short.mesh(), surface)
            if surface == .outside { entity.model?.materials = [materials.indoor(materials.plain(SceneColors.porcelain, roughness: 0.9))] }
            if [.glass, .shade, .sheer].contains(surface) { entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
            low.addChild(entity)
        }
        if !rooms.tops.isEmpty {
            tops.addChild(ModelEntity(mesh: try rooms.tops.mesh(), materials: [materials.plain(SceneColors.screen.mixed(with: SceneColors.fabric, 0.25))]))
        }
        try addDoors()
        let largest = shapes.sorted { $0.area > $1.area }
        for room in largest.prefix(4) {
            let light = Entity()
            light.components.set(PointLightComponent(color: SceneColors.lamp.mixed(with: .white, 0.4), intensity: 16_000, attenuationRadius: 9))
            // A bathroom has pale tiles close to the lamp.
            light.name = "\(min(16_000, 1_800 * Float(room.area)))"
            light.position = Vector(Float(room.label.x), Float(input.ceiling) - 0.95, Float(room.label.z))
            lights.addChild(light)
        }
        // Daylight comes in from the windows, so the far end of a room is darker.
        for window in graph.openings.filter({ $0.kind == .window }).prefix(input.isGlass ? 5 : 4) {
            guard let wall = graph.wall(window.wall), let centre = graph.centre(of: window) else { continue }
            let line = graph.segment(wall), side = Point(-line.direction.z, line.direction.x)
            let inwards = shapes.contains { $0.contains(centre + side * 0.4) } ? side : side * -1
            let light = Entity(), from = centre + inwards * 0.12, power = 42_000 * Float(input.isGlass ? min(window.width, 1.7) : window.width)
            light.components.set(SpotLightComponent(
                color: SceneColors.duskLight.mixed(with: .white, 0.72), intensity: power, innerAngleInDegrees: 60, outerAngleInDegrees: 88, attenuationRadius: 9
            ))
            light.name = "\(power)"
            let start = Vector(Float(from.x), Float(input.ceiling) * 0.62, Float(from.z)), aim = centre + inwards * 3
            light.look(at: Vector(Float(aim.x), 0.7, Float(aim.z)), from: start, relativeTo: nil)
            days.addChild(light)
        }
    }

    private func addDoors() throws {
        let rooms = graph.rooms()
        for door in graph.openings where door.kind == .door {
            guard let wall = graph.wall(door.wall), let centre = graph.centre(of: door), let turn = graph.leaf(door, among: rooms)?.turn else { continue }
            let line = graph.segment(wall), hinge = centre - line.direction * (door.width / 2 - 0.015)
            let width = Float(door.width) - 0.03, height = Float(door.height) - 0.02
            var leaf = MeshWriter(), handle = MeshWriter()
            leaf.soft(centre: Vector(width / 2, height / 2 + 0.008, 0), size: Vector(width, height, 0.04), bevel: 0.004)
            for side in [Float(-1), 1] {
                handle.soft(centre: Vector(width - 0.07, 1, side * 0.045), size: Vector(0.02, 0.02, 0.05), bevel: 0.004)
                handle.soft(centre: Vector(width - 0.12, 1, side * 0.068), size: Vector(0.12, 0.018, 0.012), bevel: 0.004)
            }
            let entity = Entity()
            entity.addChild(ModelEntity(mesh: try leaf.mesh(), materials: [material(RoomSurface.leaf)]))
            entity.addChild(ModelEntity(mesh: try handle.mesh(), materials: [materials.material("MetalGraphite")]))
            entity.position = Vector(Float(hinge.x), 0, Float(hinge.z))
            let closed = Float(line.rotation) * .pi / 180
            entity.orientation = simd_quatf(angle: closed, axis: Vector(0, 1, 0))
            shell.addChild(entity)
            doors.append((entity, centre, closed, Float(turn), 0))
        }
    }

    private func paint(_ part: FinishPart, _ id: String) -> PhysicallyBasedMaterial {
        switch part {
        case .floor: materials.indoor(floor(id), light: 0.85)
        case .ceiling: materials.indoor(smooth(id), light: 1)
        case .walls, .fabric: materials.indoor(smooth(id), light: 0.9)
        case .tile, .wallTile, .accent: materials.indoor(slabs(id), light: 0.85)
        }
    }

    private func material(_ surface: RoomSurface) -> any RealityKit.Material {
        switch surface {
        case .paint(let part, _): paint(part, Finishes()[keyPath: part.path])
        case .trim: materials.indoor(materials.plain(SceneColors.porcelain, roughness: 0.45))
        case .leaf: materials.indoor(materials.plain(SceneColors.porcelain, roughness: 0.4))
        case .slats: materials.indoor(materials.surface(.veneer, tint: Self.oak, roughness: 0.8))
        case .backing: materials.plain(SceneColors.screen, roughness: 0.9)
        case .shade: materials.roomShade
        case .glow: materials.hiddenLight
        case .curtain: materials.indoor(materials.surface(.linen, tint: SceneColors.linen), light: 0.85)
        case .glass: materials.windowPane()
        case .lamp: materials.plain(SceneColors.porcelain)
        case .frame: materials.plain(SceneColors.anthracite, roughness: 0.45)
        case .sheer: materials.sheer
        case .picture: materials.indoor(materials.art)
        case .outside: materials.plain(SceneColors.concrete)
        }
    }

    private func floor(_ id: String) -> PhysicallyBasedMaterial {
        let entry = Materials.material(id)
        guard entry.group == .wood else { return slabs(id) }
        return materials.surface(.herringbone, tint: UIColor(entry.color).mixed(with: SceneColors.linen, 0.12), roughness: 0.75)
    }

    // Facade plaster is far too coarse for a room; brick and wood keep their relief.
    private func smooth(_ id: String) -> PhysicallyBasedMaterial {
        let entry = Materials.material(id)
        return switch entry.group {
        case .plaster: materials.plain(UIColor(entry.color), roughness: 0.95)
        case .wood: materials.surface(.parquet, tint: UIColor(entry.color).mixed(with: SceneColors.linen, 0.12), roughness: 0.8)
        case .stone: slabs(id)
        default: materials.material(id)
        }
    }

    private func slabs(_ id: String) -> PhysicallyBasedMaterial {
        let entry = Materials.material(id)
        if let pattern = entry.pattern { return materials.tiles(pattern, tint: UIColor(entry.color)) }
        guard entry.group == .stone else { return materials.material(id) }
        return materials.surface(.limestone, tint: UIColor(entry.color).mixed(with: SceneColors.porcelain, 0.3), roughness: 0.85)
    }

    // One smoked oak for all furniture.
    private static let oak = UIColor(red: 0.62, green: 0.47, blue: 0.35, alpha: 1)

    // MARK: Furniture

    private func placeFurniture(_ items: [PlacedItem]) throws {
        let ids = Set(items.map(\.id))
        for (id, piece) in pieces where !ids.contains(id) {
            piece.entity.removeFromParent()
            pieces[id] = nil
        }
        for item in items {
            let entity: Entity
            if let known = pieces[item.id], known.kind == item.kind {
                entity = known.entity
            } else {
                pieces[item.id]?.entity.removeFromParent()
                entity = try model(item.kind).clone(recursive: true)
                furniture.addChild(entity)
                pieces[item.id] = (item.kind, entity)
            }
            entity.position = Vector(Float(item.position.x), 0, Float(item.position.z))
            entity.orientation = simd_quatf(angle: Float(item.rotation) * .pi / 180, axis: Vector(0, 1, 0))
        }
    }

    private func model(_ kind: FurnitureKind) throws -> Entity {
        if let known = models[kind] { return known }
        let entity = Entity()
        for (surface, writer) in FurnitureModel(kind).meshes {
            let part = ModelEntity(mesh: try writer.mesh(), materials: [material(surface)])
            part.name = "\(surface)"
            entity.addChild(part)
        }
        if kind != .rug, kind != .coatRack {
            var shadow = MeshWriter()
            let half = SIMD2(Float(kind.size.width), Float(kind.size.depth)) / 2 + 0.13
            shadow.card(centre: Vector(0, 0.019, 0), right: Vector(half.x, 0, 0), up: Vector(0, 0, -half.y), normal: Vector(0, 1, 0))
            let spot = ModelEntity(mesh: try shadow.mesh(), materials: [materials.spotShade])
            spot.components.set(DynamicLightShadowComponent(castsShadow: false))
            entity.addChild(spot)
        }
        models[kind] = entity
        return entity
    }

    // Upholstery changes in place, without rebuilding a mesh.
    private func dress(_ entity: Entity) {
        for case let part as ModelEntity in entity.children where part.name == "\(FurnitureSurface.fabric)" { part.model?.materials = [material(.fabric)] }
    }

    private func material(_ surface: FurnitureSurface) -> any RealityKit.Material {
        let body: PhysicallyBasedMaterial = switch surface {
        case .fabric: materials.surface(.linen, tint: fabric.isEmpty ? SceneColors.fabric : UIColor(Materials.material(fabric).color))
        case .accent: materials.surface(.linen, tint: UIColor(red: 0.29, green: 0.35, blue: 0.43, alpha: 1))
        case .linen: materials.surface(.linen, tint: SceneColors.linen)
        case .wood: materials.surface(.veneer, tint: Self.oak, roughness: 0.7)
        case .white: materials.plain(SceneColors.porcelain, roughness: 0.35)
        case .metal: materials.plain(SceneColors.concrete, roughness: 0.3, metallic: 0.9)
        case .dark: materials.plain(SceneColors.night, roughness: 0.5)
        case .leaf: materials.foliage(tint: SceneColors.leaves)
        case .screen: materials.plain(SceneColors.screen, roughness: 0.12)
        case .lamp: materials.plain(SceneColors.lamp.mixed(with: .white, 0.7), roughness: 1)
        case .green: materials.plain(UIColor(red: 0.20, green: 0.33, blue: 0.17, alpha: 1), roughness: 0.42)
        case .pot: materials.plain(UIColor(red: 0.83, green: 0.80, blue: 0.75, alpha: 1), roughness: 0.75)
        case .front: materials.plain(UIColor(red: 0.80, green: 0.77, blue: 0.72, alpha: 1), roughness: 0.5)
        case .stone: materials.surface(.limestone, tint: UIColor(red: 0.90, green: 0.88, blue: 0.85, alpha: 1), roughness: 0.45)
        case .rug: materials.surface(.linen, tint: UIColor(red: 0.86, green: 0.82, blue: 0.75, alpha: 1))
        case .glass: materials.pane(opacity: 0.12)
        case .mirror: materials.plain(UIColor(white: 0.86, alpha: 1), roughness: 0.03, metallic: 1)
        }
        return materials.indoor(body)
    }
}
