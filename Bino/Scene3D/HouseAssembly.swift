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
        // The same storey with its rooms, for a camera close to it.
        var near: StoreyKey?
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
    // All storeys of the finished house in one mesh for every material.
    private let whole = Entity(), pieces = Entity()
    private var panes: [Entity] = []
    private var lamps: [ModelEntity] = []

    private var windows: [ModelEntity] = [], halls: [ModelEntity] = [], crowns: [ModelEntity] = []
    private let hallLight: (day: UnlitMaterial, night: UnlitMaterial)
    private var progress: BuildProgress?
    private var lit: (isEvening: Bool, weather: Weather)?
    private var nearBlocks: Set<Int> = []
    private static let block = 5
    private static let nearDistance: Float = 90
    // Storeys that show whole rooms; other houses always do.
    private(set) var detailed: Set<Int>?

    private let dayPane: PhysicallyBasedMaterial, nightPane: PhysicallyBasedMaterial
    private let coat: GlassTint?, materials: SceneMaterials

    private nonisolated static func meshes(of keys: Set<StoreyKey>) async -> [StoreyKey: FacadeMeshes] {
        await withTaskGroup(of: (StoreyKey, FacadeMeshes).self) { group in
            for key in keys { group.addTask { (key, FacadeModule(key: key).build()) } }
            return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
    }

    init(house: House, materials: SceneMaterials) async throws {
        self.house = house
        let tint = house.type.isGlass ? house.look.glass ?? house.type.look.glass : nil
        (dayPane, nightPane) = (materials.mirrorPane(opacity: 0.46), materials.pane(opacity: 0.16))
        detailed = tint == nil ? nil : []
        (coat, self.materials) = (tint, materials)
        hallLight = (materials.darkRooms, materials.brightRooms)
        daylightLamp = materials.plain(SceneColors.porcelain, roughness: 0.4)
        let palette = Self.palette(house, materials: materials)
        let pace = Pace()
        for part in house.parts {
            for floor in part.baseFloor..<part.topFloor {
                let full = Self.key(part, floor: floor, house: house, isBare: false)
                var plain = full
                plain.isNear = tint == nil
                storeys.append(Storey(part: part, floor: floor, finished: plain, bare: Self.key(part, floor: floor, house: house, isBare: true), near: tint == nil ? nil : full))
            }
            // Zones of one tower carry each other.
            if part.shape == .rounded, part.id != house.parts.last?.id { continue }
            let roof = Entity()
            let wall = Self.wall(tone: Self.tone(part, house), house, materials: materials)
            for (surface, writer) in RoofModule(shape: Self.outline(part), style: house.look.roof, facade: FacadeStyle(house: house), index: part.id).build() where !writer.isEmpty {
                let entity = ModelEntity(mesh: try writer.mesh(), materials: [surface == .wall ? wall ?? palette[surface]! : palette[surface]!])
                if surface == .lamp { lamps.append(entity) }
                if surface == .cloth, tint != nil { crowns.append(entity) }
                if surface == .pane { (panes, windows) = (panes + [entity], windows + [entity]) }
                roof.addChild(entity)
            }
            roof.transform = part.shape == .rounded ? Self.transform(part, floor: part.topFloor) : Self.transform(part, floor: part.topFloor - 1, lift: FacadeModule.height)
            roofs.append((part, roof))
            root.addChild(roof)
            if tint == nil, let copies = try Copies(ScaffoldModule(shape: Self.outline(part)).build(), material: materials.material("MetalSteel")) {
                scaffold[part.id] = copies
                root.addChild(copies.entity)
            }
        }
        let tones = (0..<4).map { Self.wall(tone: $0, house, materials: materials) }
        root.addChild(pieces)
        let meshes = await Self.meshes(of: Set(storeys.flatMap { [$0.finished, $0.bare] + [$0.near].compactMap(\.self) }))
        for (key, writers) in meshes {
            try await pace.rest()
            shared[key] = try writers.compactMap { surface, writer in
                let copies = try Copies(writer, material: surface == .wall ? tones[key.tone] ?? palette[surface]! : palette[surface]!)
                if let copies {
                    pieces.addChild(copies.entity)
                    register(copies.entity, surface)
                }
                return copies
            }
        }
        if tint == nil {
            let places = storeys.map { ($0.finished, Self.transform($0.part, floor: $0.floor).matrix) }
            for (piece, writer) in await Self.joined(meshes, at: places) where !writer.isEmpty {
                try await pace.rest()
                let entity = ModelEntity(mesh: try writer.mesh(), materials: [piece.surface == .wall ? tones[piece.tone] ?? palette[.wall]! : palette[piece.surface]!])
                whole.addChild(entity)
                register(entity, piece.surface)
            }
        }
        whole.isEnabled = false
        root.addChild(whole)
        try await pace.rest()
        for (surface, writer) in HouseExtras(house: house).build() where !writer.isEmpty {
            let entity = ModelEntity(mesh: try writer.mesh(), materials: [palette[surface]!])
            if surface == .lamp { lamps.append(entity) }
            if surface == .pane || surface == .guardrail { panes.append(entity) }
            if Self.shadowless.contains(surface) { entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
            extras.addChild(entity)
        }
        root.addChild(extras)
    }

    private struct Piece: Hashable { let surface: FacadeSurface, tone: Int }

    private nonisolated static func joined(_ meshes: [StoreyKey: FacadeMeshes], at places: [(key: StoreyKey, matrix: float4x4)]) async -> [Piece: MeshWriter] {
        var all: [Piece: MeshWriter] = [:]
        for (key, matrix) in places {
            for (surface, writer) in meshes[key] ?? [:] {
                all[Piece(surface: surface, tone: surface == .wall ? key.tone : 0), default: MeshWriter()].append(writer.placed(at: matrix))
            }
        }
        return all
    }

    private func register(_ entity: ModelEntity, _ surface: FacadeSurface) {
        if [.pane, .frosted, .guardrail].contains(surface) { panes.append(entity) }
        if surface == .pane { windows.append(entity) }
        if surface == .lobby, coat != nil { halls.append(entity) }
        if surface == .lamp { lamps.append(entity) }
        if Self.shadowless.contains(surface) { entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
    }

    // Glass takes its reflections from a light of its own.
    func mirrors(_ light: Entity) {
        for entity in panes { entity.components.set(ImageBasedLightReceiverComponent(imageBasedLight: light)) }
    }

    // Light lines are pale plastic by day.
    func light(isEvening: Bool, weather: Weather) {
        guard lit?.isEvening != isEvening || lit?.weather != weather else { return }
        lit = (isEvening, weather)
        let pane = coat.map { materials.curtain($0, isEvening: isEvening, weather: weather) } ?? (isEvening ? nightPane : dayPane)
        for window in windows { window.model?.materials = [pane] }
        // The screen behind the crown glows softly, so the top is seen from the whole city.
        for crown in crowns { crown.model?.materials = [isEvening ? UnlitMaterial(color: SceneColors.lamp.mixed(with: SceneColors.bronze, 0.35)) : materials.spandrel(coat ?? .clear)] }
        for hall in halls { hall.model?.materials = [isEvening ? hallLight.night : hallLight.day] }
        for lamp in lamps { lamp.model?.materials = [isEvening ? UnlitMaterial(color: SceneColors.lamp.mixed(with: .white, 0.45)) : daylightLamp] }
    }

    // Only storeys close to the camera need rooms with depth, and only glass houses are tall enough to care.
    func update(eye: Vector) throws {
        guard detailed != nil, let progress else { return }
        var blocks: Set<Int> = []
        for block in 0...(house.maxFloors / Self.block) {
            let y = (Float(block) + 0.5) * Float(Self.block) * FacadeModule.height
            let away = length(Vector(eye.x, eye.y - y, eye.z)) - Float(house.parts[0].width) / 2
            // A little slack keeps storeys from switching back and forth.
            if !house.isTower || away < Self.nearDistance + (nearBlocks.contains(block) ? 8 : 0) { blocks.insert(block) }
        }
        guard blocks != nearBlocks else { return }
        nearBlocks = blocks
        detailed = Set(storeys.map(\.floor).filter { blocks.contains($0 / Self.block) })
        try update(progress)
    }

    func update(_ progress: BuildProgress) throws {
        self.progress = progress
        let frameLevel = progress.frameLevel(maxFloors: house.maxFloors)
        let facadeLevel = progress[.facade] * Double(house.maxFloors)
        let roof = progress[.roof]
        let isWhole = coat == nil && frameLevel >= Double(house.maxFloors) - 0.001 && facadeLevel >= Double(house.maxFloors) - 0.001
        (whole.isEnabled, pieces.isEnabled) = (isWhole, !isWhole)
        var transforms: [StoreyKey: [float4x4]] = [:], stillRising: Set<Int> = []
        for storey in storeys {
            let share = frameLevel - Double(storey.floor)
            guard share > 0.001 else { continue }
            guard share < 1 else {
                let key = facadeLevel >= Double(storey.floor + 1) - 0.001 ? (detailed?.contains(storey.floor) == true ? storey.near ?? storey.finished : storey.finished) : storey.bare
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
        // All zones of a tower share the meshes of its lowest storey.
        let size = Float(part.width / pow(part.taper, Double(part.baseFloor)))
        if part.shape == .rounded { return StoreyKey.Outline(isOctagon: false, width: size, depth: size, radius: size * (part.turn == 0 ? 0.27 : 0.17), turn: Float(part.turn), taper: Float(part.taper)) }
        return StoreyKey.Outline(isOctagon: part.shape == .octagon, width: Float(part.width), depth: Float(part.depth), radius: part.isGlass ? 0 : nil)
    }

    // Place of a storey, or of a level inside it when a share is given.
    nonisolated static func transform(_ part: HousePart, floor: Int, share: Float) -> Transform {
        var result = transform(part, floor: floor)
        guard part.shape == .rounded else { return result }
        let size = pow(Float(part.taper), Float(floor) + share)
        result.scale = Vector(size, 1, size)
        result.rotation = simd_quatf(angle: Float(part.turn) * (Float(floor) + share) * .pi / 180, axis: Vector(0, 1, 0))
        return result
    }

    nonisolated static func transform(_ part: HousePart, floor: Int, lift: Float = 0) -> Transform {
        if part.shape == .rounded {
            let size = pow(Float(part.taper), Float(floor))
            return Transform(
                scale: Vector(size, 1, size), rotation: simd_quatf(angle: Float(part.turn) * Float(floor) * .pi / 180, axis: Vector(0, 1, 0)),
                translation: Vector(Float(part.x), Float(floor) * FacadeModule.height + lift, Float(part.z))
            )
        }
        return Transform(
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
        if house.type.isGlass { return glassKey(part, floor: floor, house: house, isBare: isBare) }
        let look = house.look
        let isShop = part.sides.isEmpty || (floor == 0 && look.shops && house.type.allowsShops)
        let finish: StoreyKey.Finish = isBare ? .bare : (isShop ? .shop : (floor == 0 ? .ground : (floor == 1 && !part.isWholeHouse && house.look.balconies != .ring ? .lower : .typical)))
        // Offices have glass from wall to wall and no balconies.
        let isOffice = !isBare && !isShop && house.purpose(of: part, floor: part.baseFloor + floor + 1) == .office
        return StoreyKey(shape: outline(part), finish: finish, windows: isOffice ? .panoramic : look.windows, balconies: isOffice ? .none : look.balconies, style: isOffice ? .grid : FacadeStyle(house: house), tone: isBare ? 0 : tone(part, house), variant: isBare ? 0 : floor % 4)
    }

    nonisolated static func variant(_ floor: Int) -> Int { (floor &* 5 &+ floor / 7) % 6 }

    private nonisolated static func glassKey(_ part: HousePart, floor: Int, house: House, isBare: Bool) -> StoreyKey {
        let purpose = house.purpose(of: part, floor: floor + 1), isHall = purpose == .shop
        let finish: StoreyKey.Finish = isBare ? .bare : (isHall ? .shop : (purpose == .technical ? .lower : (floor == 0 ? .ground : .typical)))
        var key = StoreyKey(shape: outline(part), finish: finish, windows: .panoramic, balconies: .none, style: .curtain)
        guard !isBare else { return key }
        // The hall is as high as all its floors together.
        (key.tone, key.variant) = isHall ? (part.sides.isEmpty ? part.floors : 1, floor - part.baseFloor) : (0, purpose == .technical ? 0 : variant(floor))
        (key.flats, key.isOffice) = (isHall || purpose == .technical ? [] : UnitWindows.flats(part, floor: floor + 1, house: house), purpose == .office)
        key.corner = Float(house.cornerShare(of: part))
        return key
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
            .panel: house.type.isGlass ? materials.spandrel(house.look.glass ?? .clear) : panel,
            .guardrail: materials.pane(opacity: 0.2),
            .floor: materials.surface(.wood, tint: SceneColors.trunk.mixed(with: SceneColors.linen, 0.45)),
            .cloth: materials.surface(.linen, tint: SceneColors.linen),
            .foliage: materials.foliage(tint: SceneColors.leaves),
            .lampMetal: house.type.id == "arch" ? copper(materials) : materials.plain(SceneColors.lamp.mixed(with: SceneColors.bronze, 0.4), roughness: 0.3, metallic: 0.9),
            .reveal: materials.surface(.plaster, tint: SceneColors.porcelain.mixed(with: SceneColors.concrete, 0.45)),
            .pane: materials.pane(opacity: 0.16),
            .frosted: materials.pane(opacity: 0.45),
            .room: house.type.isGlass ? materials.airyRooms : materials.darkRooms,
            .lobby: materials.brightRooms,
            .lamp: UnlitMaterial(color: SceneColors.lamp.mixed(with: .white, 0.45)),
            .shade: materials.softShade,
            .inner: materials.indoor(materials.surface(.concrete, tint: SceneColors.concrete.mixed(with: SceneColors.soil, 0.45)), light: 0.75)
        ]
    }
}
