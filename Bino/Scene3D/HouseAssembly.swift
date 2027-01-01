import BinoCore
import RealityKit
import UIKit

// The house is a set of shared storey meshes repeated up the building.
@MainActor
final class HouseAssembly {
    let root = Entity()
    // Common walls move without changing the building.
    var house: House

    private struct Storey {
        let part: HousePart
        let floor: Int
        let finished: StoreyKey
        let bare: StoreyKey
    }

    // Too small or too deep to throw a shadow anybody would notice.
    private static let shadowless: Set<FacadeSurface> = [.pane, .guardrail, .room, .lobby, .shade, .foliage, .frame, .cloth, .floor, .lamp, .lampMetal, .rail]

    private let daylightLamp: PhysicallyBasedMaterial
    private var storeys: [Storey] = []
    private var shared: [StoreyKey: [Copies]] = [:]
    private var placed: [StoreyKey: [float4x4]] = [:]
    private var rising: [Int: (key: StoreyKey, entity: Entity)] = [:]
    private var roofs: [(part: HousePart, entity: Entity)] = []
    private var scaffold: [Int: Copies] = [:]
    private var scaffoldPlaced: [Int: Int] = [:]
    private let extras = Entity()
    private var panes: [Entity] = []
    private var lamps: [ModelEntity] = []

    private var windows: [ModelEntity] = []
    private let dayPane: PhysicallyBasedMaterial, nightPane: PhysicallyBasedMaterial

    init(house: House, materials: SceneMaterials) throws {
        self.house = house
        (dayPane, nightPane) = (materials.mirrorPane(opacity: 0.46), materials.pane(opacity: 0.16))
        daylightLamp = materials.plain(SceneColors.porcelain, roughness: 0.4)
        let palette = Self.palette(house, materials: materials)
        for part in house.parts {
            for floor in part.baseFloor..<part.topFloor {
                storeys.append(Storey(
                    part: part, floor: floor,
                    finished: Self.key(part, floor: floor, house: house, isBare: false),
                    bare: Self.key(part, floor: floor, house: house, isBare: true)
                ))
            }
            let roof = Entity()
            let wall = Self.wall(tone: Self.tone(part, house), house, materials: materials)
            for (surface, writer) in RoofModule(shape: Self.outline(part), style: house.look.roof, facade: FacadeStyle(house: house), index: part.id).build() where !writer.isEmpty {
                let entity = ModelEntity(mesh: try writer.mesh(), materials: [surface == .wall ? wall ?? palette[surface]! : palette[surface]!])
                if surface == .lamp { lamps.append(entity) }
                roof.addChild(entity)
            }
            roof.transform = Self.transform(part, floor: part.topFloor - 1, lift: FacadeModule.height)
            roofs.append((part, roof))
            root.addChild(roof)
            if let copies = try Copies(ScaffoldModule(shape: Self.outline(part)).build(), material: materials.material("MetalSteel")) {
                scaffold[part.id] = copies
                root.addChild(copies.entity)
            }
        }
        let tones = (0..<4).map { Self.wall(tone: $0, house, materials: materials) }
        for key in Set(storeys.flatMap { [$0.finished, $0.bare] }) {
            shared[key] = try FacadeModule(key: key).build().compactMap { surface, writer in
                let copies = try Copies(writer, material: surface == .wall ? tones[key.tone] ?? palette[surface]! : palette[surface]!)
                if let copies {
                    root.addChild(copies.entity)
                    if [.pane, .frosted, .guardrail].contains(surface) { panes.append(copies.entity) }
                    if surface == .pane { windows.append(copies.entity) }
                    if surface == .lamp { lamps.append(copies.entity) }
                    if Self.shadowless.contains(surface) { copies.entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
                }
                return copies
            }
        }
        for (surface, writer) in HouseExtras(house: house).build() where !writer.isEmpty {
            let entity = ModelEntity(mesh: try writer.mesh(), materials: [palette[surface]!])
            if surface == .lamp { lamps.append(entity) }
            if surface == .pane || surface == .guardrail { panes.append(entity) }
            if Self.shadowless.contains(surface) { entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
            extras.addChild(entity)
        }
        root.addChild(extras)
    }

    // Glass takes its reflections from a light of its own.
    func mirrors(_ light: Entity) {
        for entity in panes { entity.components.set(ImageBasedLightReceiverComponent(imageBasedLight: light)) }
    }

    // Light lines are pale plastic by day.
    func light(isEvening: Bool) {
        for window in windows { window.model?.materials = [isEvening ? nightPane : dayPane] }
        for lamp in lamps { lamp.model?.materials = [isEvening ? UnlitMaterial(color: SceneColors.lamp.mixed(with: .white, 0.45)) : daylightLamp] }
    }

    func update(_ progress: BuildProgress) throws {
        let frameLevel = progress.frameLevel(maxFloors: house.maxFloors)
        let facadeLevel = progress[.facade] * Double(house.maxFloors)
        let roof = progress[.roof]
        var transforms: [StoreyKey: [float4x4]] = [:], stillRising: Set<Int> = []
        for storey in storeys {
            let share = frameLevel - Double(storey.floor)
            guard share > 0.001 else { continue }
            guard share < 1 else {
                let key = facadeLevel >= Double(storey.floor + 1) - 0.001 ? storey.finished : storey.bare
                transforms[key, default: []].append(Self.transform(storey.part, floor: storey.floor).matrix)
                continue
            }
            stillRising.insert(storey.part.id)
            let entity = try risingEntity(for: storey)
            let remaining = Float(1 - share)
            entity.transform = Self.transform(storey.part, floor: storey.floor, lift: remaining * remaining * 9)
        }
        for (id, item) in rising where !stillRising.contains(id) { item.entity.isEnabled = false }
        for (key, items) in shared where placed[key] ?? [] != transforms[key] ?? [] {
            placed[key] = transforms[key] ?? []
            for item in items { try item.place(at: transforms[key] ?? []) }
        }
        for (part, entity) in roofs {
            entity.isEnabled = roof > 0 && frameLevel >= Double(part.topFloor)
            entity.position.y = Float(part.topFloor) * FacadeModule.height + Float(1 - roof) * 6
        }
        try updateScaffold(facadeLevel: facadeLevel, isActive: progress[.facade] > 0 && progress[.facade] < 1)
        extras.isEnabled = progress[.facade] == 1
    }

    private func risingEntity(for storey: Storey) throws -> Entity {
        if let known = rising[storey.part.id], known.key == storey.bare {
            known.entity.isEnabled = true
            return known.entity
        }
        rising[storey.part.id]?.entity.removeFromParent()
        let entity = Entity()
        for copies in shared[storey.bare] ?? [] { entity.addChild(copies.single()) }
        root.addChild(entity)
        rising[storey.part.id] = (storey.bare, entity)
        return entity
    }

    private func updateScaffold(facadeLevel: Double, isActive: Bool) throws {
        for part in house.parts {
            let first = isActive ? max(part.baseFloor, Int(facadeLevel.rounded(.down))) : part.topFloor
            guard scaffoldPlaced[part.id] != first else { continue }
            scaffoldPlaced[part.id] = first
            let floors = first < part.topFloor ? Array(first..<part.topFloor) : []
            try scaffold[part.id]?.place(at: floors.map { Self.transform(part, floor: $0).matrix })
        }
    }

    nonisolated static func outline(_ part: HousePart) -> StoreyKey.Outline {
        StoreyKey.Outline(isOctagon: part.shape == .octagon, width: Float(part.width), depth: Float(part.depth))
    }

    nonisolated static func transform(_ part: HousePart, floor: Int, lift: Float = 0) -> Transform {
        Transform(
            rotation: simd_quatf(angle: Float(part.rotation) * .pi / 180, axis: Vector(0, 1, 0)),
            translation: shift(part, floor: floor) + Vector(0, Float(floor) * FacadeModule.height + lift, 0)
        )
    }

    // The upper floor of a two-storey house hangs over the pool.
    nonisolated static func shift(_ part: HousePart, floor: Int) -> Vector {
        let overhang: Float = part.isWholeHouse && part.floors == 2 && floor == 1 ? HouseExtras.overhang : 0
        return Vector(Float(part.x), 0, Float(part.z) + overhang)
    }

    nonisolated static func isShowpiece(_ house: House) -> Bool { house.type.id == "sectional" }

    // Blocks of the courtyard differ in brick, sections in stone, and the bridge of the arch is copper.
    private nonisolated static func tone(_ part: HousePart, _ house: House) -> Int {
        switch house.type.id {
        case "courtyard": part.id % 4
        case "sectional": part.id % 2
        case "arch": part.baseFloor > 0 ? 1 : 0
        default: 0
        }
    }

    nonisolated static func key(_ part: HousePart, floor: Int, house: House, isBare: Bool) -> StoreyKey {
        let look = house.look
        let isShop = part.sides.isEmpty || (floor == 0 && look.shops && house.type.allowsShops)
        let finish: StoreyKey.Finish = isBare ? .bare : (isShop ? .shop : (floor == 0 ? .ground : (floor == 1 && !part.isWholeHouse && house.look.balconies != .ring ? .lower : .typical)))
        // Offices have glass from wall to wall and no balconies.
        let isOffice = !isBare && !isShop && house.purpose(of: part, floor: part.baseFloor + floor + 1) == .office
        return StoreyKey(shape: outline(part), finish: finish, windows: isOffice ? .panoramic : look.windows, balconies: isOffice ? .none : look.balconies, style: isOffice ? .grid : FacadeStyle(house: house), tone: isBare ? 0 : tone(part, house), variant: isBare ? 0 : floor % 4)
    }

    // Wall and base of each house, used until something else is picked in the facade settings.
    private static func standard(_ id: String, _ materials: SceneMaterials) -> (wall: PhysicallyBasedMaterial, base: PhysicallyBasedMaterial)? {
        let stone = SceneColors.facadeStone, brick = SceneColors.facadeBrick, graphite = SceneColors.anthracite
        return switch id {
        case "sectional": (materials.surface(.limestone, tint: stone), materials.surface(.clinker, tint: brick))
        case "tower": (materials.plain(SceneColors.porcelain, roughness: 0.42, metallic: 0.1), materials.surface(.stone, tint: graphite.mixed(with: .white, 0.18)))
        case "slab": (materials.surface(.plaster, tint: SceneColors.porcelain), materials.surface(.clinker, tint: brick.mixed(with: .white, 0.12)))
        case "courtyard": (materials.surface(.clinker, tint: SceneColors.townBrick), materials.surface(.limestone, tint: stone.mixed(with: SceneColors.concrete, 0.4)))
        case "cascade": (materials.surface(.limestone, tint: stone.mixed(with: SceneColors.linen, 0.6)), materials.surface(.stone, tint: brick))
        case "corner": (materials.surface(.clinker, tint: SceneColors.linen.mixed(with: SceneColors.concrete, 0.35)), materials.surface(.clinker, tint: graphite.mixed(with: .white, 0.12)))
        case "club": (materials.surface(.limestone, tint: stone.mixed(with: SceneColors.linen, 0.3)), materials.surface(.limestone, tint: stone.mixed(with: .black, 0.45)))
        case "podium": (materials.plain(SceneColors.bronze.mixed(with: SceneColors.linen, 0.3), roughness: 0.4, metallic: 0.5), materials.surface(.limestone, tint: stone.mixed(with: SceneColors.concrete, 0.3)))
        case "wave": (materials.surface(.plaster, tint: SceneColors.porcelain), materials.surface(.limestone, tint: stone.mixed(with: .black, 0.3)))
        case "arch": (materials.surface(.limestone, tint: stone.mixed(with: SceneColors.porcelain, 0.55)), materials.surface(.clinker, tint: graphite.mixed(with: .white, 0.16)))
        case "villa": (materials.surface(.plaster, tint: SceneColors.porcelain), materials.surface(.limestone, tint: stone.mixed(with: SceneColors.concrete, 0.5)))
        case "townhouses": (materials.surface(.clinker, tint: SceneColors.linen.mixed(with: SceneColors.concrete, 0.5)), materials.plain(graphite.mixed(with: .white, 0.05), roughness: 0.5, metallic: 0.6))
        default: nil
        }
    }

    private static func copper(_ materials: SceneMaterials) -> PhysicallyBasedMaterial {
        materials.plain(UIColor(red: 0.76, green: 0.47, blue: 0.33, alpha: 1), roughness: 0.42, metallic: 0.55)
    }

    private static func wall(tone: Int, _ house: House, materials: SceneMaterials) -> PhysicallyBasedMaterial? {
        guard tone > 0, house.look.facade == house.type.look.facade else { return nil }
        let stone = SceneColors.facadeStone, brick = SceneColors.townBrick
        return switch (house.type.id, tone) {
        case ("courtyard", 1): materials.surface(.clinker, tint: SceneColors.linen.mixed(with: SceneColors.concrete, 0.2))
        case ("courtyard", 2): materials.surface(.clinker, tint: SceneColors.anthracite.mixed(with: .white, 0.22))
        case ("courtyard", 3): materials.surface(.clinker, tint: brick.mixed(with: SceneColors.linen, 0.5))
        case ("sectional", _): materials.surface(.limestone, tint: stone.mixed(with: SceneColors.bronze, 0.45))
        case ("arch", _): copper(materials)
        default: nil
        }
    }

    private static func palette(_ house: House, materials: SceneMaterials) -> [FacadeSurface: any RealityKit.Material] {
        let look = house.look, usual = house.type.look, standard = standard(house.type.id, materials)
        let wall = look.facade == usual.facade ? standard?.wall : nil, base = look.accent == usual.accent ? standard?.base : nil
        // Wood on small blocks, bronze or graphite on the others.
        let panel: any RealityKit.Material = switch house.type.id {
        case "club", "cascade", "wave", "villa", "townhouses": materials.surface(.veneer, tint: SceneColors.trunk.mixed(with: SceneColors.linen, 0.3))
        case "tower", "corner", "arch": materials.plain(SceneColors.anthracite.mixed(with: .white, 0.08), roughness: 0.42, metallic: 0.5)
        default: materials.plain(SceneColors.bronze, roughness: 0.42, metallic: 0.5)
        }
        return [
            .wall: wall ?? materials.material(look.facade),
            .accent: base ?? materials.weathered(look.accent),
            .frame: look.frame == "MetalGraphite" ? materials.plain(SceneColors.anthracite, roughness: 0.45, metallic: 0.2) : materials.material(look.frame),
            .glass: materials.glass(tint: SceneColors.glass),
            .concrete: materials.surface(.concrete, tint: SceneColors.concrete),
            .rail: materials.material("MetalGraphite"),
            .green: materials.surface(.leaves, tint: SceneColors.leaves),
            .water: materials.water(),
            .base: materials.surface(.stone, tint: SceneColors.asphalt.mixed(with: SceneColors.paving, 0.35)),
            .trim: materials.surface(.plaster, tint: SceneColors.porcelain),
            .panel: panel,
            .guardrail: materials.pane(opacity: 0.2),
            .floor: materials.surface(.wood, tint: SceneColors.trunk.mixed(with: SceneColors.linen, 0.45)),
            .cloth: materials.surface(.linen, tint: SceneColors.linen),
            .foliage: materials.foliage(tint: SceneColors.leaves),
            .lampMetal: house.type.id == "arch" ? copper(materials) : materials.plain(SceneColors.lamp.mixed(with: SceneColors.bronze, 0.4), roughness: 0.3, metallic: 0.9),
            .reveal: materials.surface(.plaster, tint: SceneColors.porcelain.mixed(with: SceneColors.concrete, 0.45)),
            .pane: materials.pane(opacity: 0.16),
            .frosted: materials.pane(opacity: 0.45),
            .room: materials.darkRooms,
            .lobby: materials.brightRooms,
            .lamp: UnlitMaterial(color: SceneColors.lamp.mixed(with: .white, 0.45)),
            .shade: materials.softShade,
            .inner: materials.indoor(materials.surface(.concrete, tint: SceneColors.concrete.mixed(with: SceneColors.soil, 0.45)), light: 0.75)
        ]
    }
}
