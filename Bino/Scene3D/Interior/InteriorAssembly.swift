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
}

// One flat with its walls, doors, furniture and lamps, standing at its real place in the house.
@MainActor
final class InteriorAssembly {
    let root = Entity()
    let place: UnitPlace
    private(set) var bounds = (min: Point(0, 0), max: Point(1, 1))
    private(set) var graph = PlanGraph()
    private(set) var highlight: Point?

    private let materials: SceneMaterials
    private let sky: EnvironmentResource?
    private let days = Entity()
    private let content = Entity(), shell = Entity(), cover = Entity(), tops = Entity(), furniture = Entity(), lights = Entity(), marks = Entity()
    private var lamp: ModelEntity?
    private var glows: [Entity] = []
    private var doors: [(entity: Entity, centre: Point, closed: Float, share: Float)] = []
    private var pieces: [Int: (kind: FurnitureKind, entity: Entity)] = [:]
    private var models: [FurnitureKind: Entity] = [:]
    private var applied: InteriorInput?
    private var isEvening: Bool?

    init(place: UnitPlace, materials: SceneMaterials, sky: EnvironmentResource?) {
        self.sky = sky
        self.place = place
        self.materials = materials
        for part in [shell, cover, tops, furniture, lights, days, marks] { content.addChild(part) }
        root.addChild(content)
        root.orientation = simd_quatf(angle: Float(place.rotation) * .pi / 180, axis: Vector(0, 1, 0))
    }

    func update(_ input: InteriorInput, isEvening isDark: Bool) throws {
        // The model without a ceiling is always lit from inside.
        let evening = isDark || input.view == .plan
        let level = input.plan.levels[min(input.level, input.plan.levels.count - 1)]
        if applied?.level != input.level || graph != level.graph || applied?.plan.finishes != input.plan.finishes {
            graph = level.graph
            bounds = graph.bounds
            try rebuild(input)
            isEvening = nil
        }
        // The ground floor sits a little above the paving.
        let height = max(place.height + Double(input.level) * House.floorHeight, 0.15)
        root.position = Vector(Float(place.facade.x), Float(height), Float(place.facade.z))
        content.position = Vector(-Float(bounds.min.x + bounds.max.x) / 2, 0, -Float(bounds.max.z))
        try placeFurniture(level.items)
        cover.isEnabled = input.view != .plan
        tops.isEnabled = input.view == .plan
        marks.isEnabled = input.view == .walk
        // Without the ceiling the lamps hang higher, so the walls get no bright spots.
        let isModel = input.view == .plan
        for lamp in lights.children {
            lamp.position.y = Float(input.ceiling) + (isModel ? 0.9 : -0.95)
            lamp.components[PointLightComponent.self]?.intensity = isModel ? 120_000 : 48_000
        }
        if isEvening != evening {
            isEvening = evening
            lights.isEnabled = evening
            days.isEnabled = !evening
            for glow in glows { glow.isEnabled = evening }
            if let sky { content.components.set(ImageBasedLightComponent(source: .single(sky), intensityExponent: evening ? -2 : 0.6)) }
            lamp?.model?.materials = [evening ? UnlitMaterial(color: SceneColors.lamp.mixed(with: .white, 0.5)) : materials.plain(SceneColors.porcelain)]
        }
        if input.view == .plan { for index in doors.indices { setDoor(index, to: 1) } }
        applied = input
        for part in [shell, cover, furniture] { receiveLight(part) }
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

    var centre: Vector { world(Point((bounds.min.x + bounds.max.x) / 2, (bounds.min.z + bounds.max.z) / 2), height: 0) }

    // MARK: Doors

    // Doors swing open in front of the walker and close behind.
    func moveDoors(near point: Point, seconds: Float, isInstant: Bool) {
        for index in doors.indices {
            let goal: Float = doors[index].centre.distance(to: point) < 1.25 ? 1 : 0
            let share = doors[index].share
            guard share != goal else { continue }
            let step = isInstant ? 1 : seconds / 0.5
            setDoor(index, to: goal > share ? min(share + step, goal) : max(share - step, goal))
        }
    }

    private func setDoor(_ index: Int, to share: Float) {
        guard doors[index].share != share else { return }
        doors[index].share = share
        let eased = share * share * (3 - 2 * share)
        doors[index].entity.orientation = simd_quatf(angle: doors[index].closed + eased * 1.48, axis: Vector(0, 1, 0))
    }

    // MARK: Building

    private func rebuild(_ input: InteriorInput) throws {
        for part in [shell, cover, tops, lights, days, marks] { part.children.removeAll() }
        glows = []
        doors.removeAll()
        lamp = nil
        let rooms = RoomShell(graph: graph, ceiling: input.ceiling, items: input.plan.levels[min(input.level, input.plan.levels.count - 1)].items)
        highlight = rooms.highlight
        let finishes = input.plan.finishes
        for (parent, meshes) in [(shell, rooms.inner), (cover, rooms.cover)] {
            for (surface, writer) in meshes where !writer.isEmpty {
                let entity = ModelEntity(mesh: try writer.mesh(), materials: [material(surface, finishes)])
                if [.glass, .lamp, .shade, .glow].contains(surface) { entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
                if surface == .lamp { lamp = entity }
                if surface == .glow { glows.append(entity) }
                parent.addChild(entity)
            }
        }
        if !rooms.tops.isEmpty {
            tops.addChild(ModelEntity(mesh: try rooms.tops.mesh(), materials: [materials.plain(SceneColors.screen.mixed(with: SceneColors.fabric, 0.25))]))
        }
        try addDoors()
        var ring = MeshWriter()
        for room in graph.rooms() {
            let centre = Vector(Float(room.label.x), 0.03, Float(room.label.z))
            for index in 0..<28 {
                let (a, b) = (Float(index) / 28 * 2 * .pi, Float(index + 1) / 28 * 2 * .pi)
                let (p, q) = (Vector(sin(a), 0, cos(a)), Vector(sin(b), 0, cos(b)))
                ring.cap([centre + p * 0.15, centre + p * 0.19, centre + q * 0.19, centre + q * 0.15])
            }
        }
        let mark = ModelEntity(mesh: try ring.mesh(), materials: [UnlitMaterial(color: SceneColors.porcelain)])
        mark.components.set(DynamicLightShadowComponent(castsShadow: false))
        marks.addChild(mark)
        let shapes = graph.rooms().sorted { $0.area > $1.area }
        for room in shapes.prefix(4) {
            let light = Entity()
            light.components.set(PointLightComponent(color: SceneColors.lamp.mixed(with: .white, 0.3), intensity: 48_000, attenuationRadius: 9))
            light.position = Vector(Float(room.label.x), Float(input.ceiling) - 0.95, Float(room.label.z))
            lights.addChild(light)
        }
        // Daylight comes in from the windows, so the far end of a room is darker.
        for window in graph.openings.filter({ $0.kind == .window }).prefix(4) {
            guard let wall = graph.wall(window.wall), let centre = graph.centre(of: window) else { continue }
            let line = graph.segment(wall), side = Point(-line.direction.z, line.direction.x)
            let inwards = shapes.contains { $0.contains(centre + side * 0.4) } ? side : side * -1
            let light = Entity(), from = centre + inwards * 0.12
            light.components.set(SpotLightComponent(
                color: SceneColors.duskLight.mixed(with: .white, 0.72), intensity: 42_000 * Float(window.width), innerAngleInDegrees: 60, outerAngleInDegrees: 88, attenuationRadius: 9
            ))
            let start = Vector(Float(from.x), Float(input.ceiling) * 0.62, Float(from.z)), aim = centre + inwards * 3
            light.look(at: Vector(Float(aim.x), 0.7, Float(aim.z)), from: start, relativeTo: nil)
            days.addChild(light)
        }
    }

    private func addDoors() throws {
        for door in graph.openings where door.kind == .door {
            guard let wall = graph.wall(door.wall), let centre = graph.centre(of: door) else { continue }
            let line = graph.segment(wall), hinge = centre - line.direction * (door.width / 2 - 0.015)
            let width = Float(door.width) - 0.03, height = Float(door.height) - 0.02
            var leaf = MeshWriter(), handle = MeshWriter()
            leaf.soft(centre: Vector(width / 2, height / 2 + 0.008, 0), size: Vector(width, height, 0.04), bevel: 0.004)
            for side in [Float(-1), 1] {
                handle.soft(centre: Vector(width - 0.07, 1, side * 0.045), size: Vector(0.02, 0.02, 0.05), bevel: 0.004)
                handle.soft(centre: Vector(width - 0.12, 1, side * 0.068), size: Vector(0.12, 0.018, 0.012), bevel: 0.004)
            }
            let entity = Entity()
            entity.addChild(ModelEntity(mesh: try leaf.mesh(), materials: [material(.leaf, Finishes())]))
            entity.addChild(ModelEntity(mesh: try handle.mesh(), materials: [materials.material("MetalGraphite")]))
            entity.position = Vector(Float(hinge.x), 0, Float(hinge.z))
            let closed = Float(line.rotation) * .pi / 180
            entity.orientation = simd_quatf(angle: closed, axis: Vector(0, 1, 0))
            shell.addChild(entity)
            doors.append((entity, centre, closed, 0))
        }
    }

    private func material(_ surface: RoomSurface, _ finishes: Finishes) -> any RealityKit.Material {
        switch surface {
        case .floor: materials.indoor(floor(finishes.floor), light: 0.85)
        case .tile: materials.indoor(materials.material(finishes.tile), light: 0.85)
        case .walls: materials.indoor(smooth(finishes.walls), light: 0.9)
        case .ceiling: materials.indoor(smooth(finishes.ceiling), light: 1)
        case .trim: materials.indoor(materials.plain(SceneColors.porcelain, roughness: 0.45))
        case .leaf: materials.indoor(materials.surface(.veneer, tint: UIColor(Materials.material("WoodLightOak").color).mixed(with: SceneColors.porcelain, 0.35), roughness: 0.8))
        case .slats: materials.indoor(materials.surface(.veneer, tint: UIColor(Materials.material("WoodWalnut").color).mixed(with: SceneColors.lamp, 0.22), roughness: 0.8))
        case .backing: materials.plain(SceneColors.screen, roughness: 0.9)
        case .shade: materials.roomShade
        case .glow: materials.hiddenLight
        case .curtain: materials.indoor(materials.surface(.linen, tint: SceneColors.linen), light: 0.85)
        case .glass: materials.windowPane()
        case .lamp: materials.plain(SceneColors.porcelain)
        case .outside: materials.plain(SceneColors.concrete)
        }
    }

    private func floor(_ id: String) -> PhysicallyBasedMaterial {
        let entry = Materials.material(id)
        guard entry.group == .wood else { return materials.material(id) }
        return materials.surface(.parquet, tint: UIColor(entry.color).mixed(with: SceneColors.linen, 0.12), roughness: 0.75)
    }

    // Facade plaster is far too coarse for a room; brick and wood keep their relief.
    private func smooth(_ id: String) -> PhysicallyBasedMaterial {
        let entry = Materials.material(id)
        return entry.group == .plaster ? materials.plain(UIColor(entry.color), roughness: 0.95) : materials.material(id)
    }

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
            entity.addChild(ModelEntity(mesh: try writer.mesh(), materials: [material(surface)]))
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

    private func material(_ surface: FurnitureSurface) -> any RealityKit.Material {
        let body: PhysicallyBasedMaterial = switch surface {
        case .fabric: materials.surface(.linen, tint: SceneColors.fabric)
        case .accent: materials.surface(.linen, tint: SceneColors.fabricAccent)
        case .linen: materials.surface(.linen, tint: SceneColors.linen)
        case .wood: materials.surface(.veneer, tint: UIColor(Materials.material("WoodWalnut").color).mixed(with: SceneColors.lamp, 0.12), roughness: 0.7)
        case .white: materials.plain(SceneColors.porcelain, roughness: 0.35)
        case .metal: materials.plain(SceneColors.concrete, roughness: 0.3, metallic: 0.9)
        case .dark: materials.plain(SceneColors.night, roughness: 0.5)
        case .leaf: materials.foliage(tint: SceneColors.leaves)
        case .screen: materials.plain(SceneColors.screen, roughness: 0.12)
        case .lamp: materials.plain(SceneColors.lamp.mixed(with: .white, 0.6), roughness: 1)
        }
        return materials.indoor(body)
    }
}
