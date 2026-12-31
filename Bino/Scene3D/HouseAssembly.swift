import BinoCore
import RealityKit
import UIKit

// The house is a set of shared storey meshes repeated up the building.
@MainActor
final class HouseAssembly {
    let root = Entity()
    let house: House

    private struct Storey {
        let part: HousePart
        let floor: Int
        let finished: StoreyKey
        let bare: StoreyKey
    }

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
        let palette = Self.palette(house.look, isShowpiece: Self.isShowpiece(house), materials: materials)
        for part in house.parts {
            for floor in part.baseFloor..<part.topFloor {
                storeys.append(Storey(
                    part: part, floor: floor,
                    finished: Self.key(part, floor: floor, house: house, isBare: false),
                    bare: Self.key(part, floor: floor, house: house, isBare: true)
                ))
            }
            let roof = Entity()
            for (surface, writer) in RoofModule(shape: Self.outline(part), style: house.look.roof, isShowpiece: Self.isShowpiece(house)).build() where !writer.isEmpty {
                roof.addChild(ModelEntity(mesh: try writer.mesh(), materials: [palette[surface]!]))
            }
            roof.transform = Self.transform(part, floor: part.topFloor - 1, lift: FacadeModule.height)
            roofs.append((part, roof))
            root.addChild(roof)
            if let copies = try Copies(ScaffoldModule(shape: Self.outline(part)).build(), material: materials.material("MetalSteel")) {
                scaffold[part.id] = copies
                root.addChild(copies.entity)
            }
        }
        for key in Set(storeys.flatMap { [$0.finished, $0.bare] }) {
            shared[key] = try FacadeModule(key: key).build().compactMap { surface, writer in
                let copies = try Copies(writer, material: palette[surface]!)
                if let copies {
                    root.addChild(copies.entity)
                    if [.pane, .frosted, .guardrail].contains(surface) { panes.append(copies.entity) }
                    if surface == .pane, Self.isShowpiece(house) { windows.append(copies.entity) }
                    if surface == .lamp { lamps.append(copies.entity) }
                    if [.pane, .guardrail, .room, .lobby, .shade, .foliage].contains(surface) { copies.entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
                }
                return copies
            }
        }
        for (surface, writer) in HouseExtras(house: house).build() where !writer.isEmpty {
            extras.addChild(ModelEntity(mesh: try writer.mesh(), materials: [palette[surface]!]))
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

    nonisolated static func key(_ part: HousePart, floor: Int, house: House, isBare: Bool) -> StoreyKey {
        let look = house.look
        let isShop = part.sides.isEmpty || (floor == 0 && look.shops && house.type.allowsShops)
        let finish: StoreyKey.Finish = isBare ? .bare : (isShop ? .shop : (floor == 0 ? .ground : (isShowpiece(house) && floor == 1 ? .lower : .typical)))
        return StoreyKey(shape: outline(part), finish: finish, windows: look.windows, balconies: look.balconies, isShowpiece: isShowpiece(house), variant: isShowpiece(house) && !isBare ? floor % 4 : 0)
    }

    private static func palette(_ look: HouseLook, isShowpiece: Bool, materials: SceneMaterials) -> [FacadeSurface: any RealityKit.Material] {
        // Stone and clinker by default, or whatever was picked in the facade settings.
        let isStandard = isShowpiece && look.facade == "PlasterLimestone", isStandardBase = isShowpiece && look.accent == "BrickTerracotta"
        return [
            .wall: isStandard ? materials.surface(.limestone, tint: SceneColors.facadeStone) : materials.material(look.facade),
            .accent: isStandardBase ? materials.surface(.clinker, tint: SceneColors.facadeBrick) : (isShowpiece ? materials.weathered(look.accent) : materials.material(look.accent)),
            .frame: isShowpiece && look.frame == "MetalGraphite" ? materials.plain(SceneColors.anthracite, roughness: 0.45, metallic: 0.2) : materials.material(look.frame),
            .glass: materials.glass(tint: SceneColors.glass),
            .concrete: materials.surface(.concrete, tint: SceneColors.concrete),
            .rail: materials.material("MetalGraphite"),
            .green: materials.surface(.leaves, tint: SceneColors.leaves),
            .water: materials.water(),
            .base: materials.surface(.stone, tint: SceneColors.asphalt.mixed(with: SceneColors.paving, 0.35)),
            .trim: materials.surface(.plaster, tint: SceneColors.porcelain),
            .panel: materials.plain(SceneColors.bronze, roughness: 0.42, metallic: 0.5),
            .guardrail: materials.pane(opacity: 0.2),
            .floor: materials.surface(.wood, tint: SceneColors.trunk.mixed(with: SceneColors.linen, 0.45)),
            .cloth: materials.surface(.linen, tint: SceneColors.linen),
            .foliage: materials.foliage(tint: SceneColors.leaves),
            .lampMetal: materials.plain(SceneColors.lamp.mixed(with: SceneColors.bronze, 0.4), roughness: 0.3, metallic: 0.9),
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
