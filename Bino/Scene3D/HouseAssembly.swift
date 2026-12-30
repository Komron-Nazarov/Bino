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

    private var storeys: [Storey] = []
    private var shared: [StoreyKey: [Copies]] = [:]
    private var roofs: [(part: HousePart, entity: Entity)] = []

    init(house: House, materials: SceneMaterials) throws {
        self.house = house
        let palette = Self.palette(house.look, materials: materials)
        for part in house.parts {
            for floor in 0..<part.floors {
                storeys.append(Storey(
                    part: part, floor: part.baseFloor + floor,
                    finished: Self.key(part, floor: part.baseFloor + floor, look: house.look, type: house.type, isBare: false),
                    bare: Self.key(part, floor: part.baseFloor + floor, look: house.look, type: house.type, isBare: true)
                ))
            }
            let roof = Entity()
            for (surface, writer) in RoofModule(shape: Self.outline(part), style: house.look.roof).build() where !writer.isEmpty {
                roof.addChild(ModelEntity(mesh: try writer.mesh(), materials: [palette[surface]!]))
            }
            roof.transform = Self.transform(part, height: Float(part.topFloor) * FacadeModule.height)
            roofs.append((part, roof))
            root.addChild(roof)
        }
        for key in Set(storeys.flatMap { [$0.finished, $0.bare] }) {
            shared[key] = try FacadeModule(key: key).build().compactMap { surface, writer in
                let copies = try Copies(writer, material: palette[surface]!)
                if let copies { root.addChild(copies.entity) }
                return copies
            }
        }
    }

    // Levels are counted in storeys and may be fractional while a storey is being raised.
    func update(frameLevel: Double, facadeLevel: Double, roof: Double) throws {
        var transforms: [StoreyKey: [float4x4]] = [:]
        for storey in storeys {
            let share = frameLevel - Double(storey.floor)
            guard share > 0 else { continue }
            let lift = Float(max(0, 1 - share)) * 5
            let key = facadeLevel >= Double(storey.floor + 1) ? storey.finished : storey.bare
            let height = Float(storey.floor) * FacadeModule.height + lift
            transforms[key, default: []].append(Self.transform(storey.part, height: height).matrix)
        }
        for (key, items) in shared {
            for item in items { try item.place(at: transforms[key] ?? []) }
        }
        for (part, entity) in roofs {
            entity.isEnabled = roof > 0 && frameLevel >= Double(part.topFloor)
            entity.position.y = Float(part.topFloor) * FacadeModule.height + Float(1 - roof) * 4
        }
    }

    static func outline(_ part: HousePart) -> StoreyKey.Outline {
        StoreyKey.Outline(isOctagon: part.shape == .octagon, width: Float(part.width), depth: Float(part.depth))
    }

    static func transform(_ part: HousePart, height: Float) -> Transform {
        Transform(
            rotation: simd_quatf(angle: Float(part.rotation) * .pi / 180, axis: Vector(0, 1, 0)),
            translation: Vector(Float(part.x), height, Float(part.z))
        )
    }

    private static func key(_ part: HousePart, floor: Int, look: HouseLook, type: HouseType, isBare: Bool) -> StoreyKey {
        let isShop = part.sides.isEmpty || (floor == 0 && look.shops && type.allowsShops)
        let finish: StoreyKey.Finish = isBare ? .bare : (isShop ? .shop : (floor == 0 ? .ground : .typical))
        return StoreyKey(shape: outline(part), finish: finish, windows: look.windows, balconies: look.balconies)
    }

    private static func palette(_ look: HouseLook, materials: SceneMaterials) -> [FacadeSurface: any RealityKit.Material] {
        [
            .wall: materials.material(look.facade),
            .accent: materials.material(look.accent),
            .frame: materials.material(look.frame),
            .glass: materials.glass(tint: SceneColors.glass),
            .concrete: materials.surface(.concrete, tint: SceneColors.concrete),
            .rail: materials.material("MetalGraphite"),
            .green: materials.surface(.leaves, tint: SceneColors.leaves)
        ]
    }
}
