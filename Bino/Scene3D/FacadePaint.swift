import BinoCore
import RealityKit
import UIKit

// Status colours, the chosen flat and evening light, drawn as thin sheets in front of the glass.
@MainActor
final class FacadePaint {
    let root = Entity()
    private let windows: UnitWindows
    private let units: [BinoCore.Unit]
    private var applied: (board: BoardPaint?, selected: Int?, lit: Set<Int>, built: Int)?

    private let litRooms: UnlitMaterial

    private let hasRooms: Bool

    init(house: House, materials: SceneMaterials) {
        hasRooms = HouseAssembly.isShowpiece(house)
        litRooms = hasRooms ? materials.brightRooms : materials.litRooms
        windows = UnitWindows(house: house)
        units = house.units
    }

    func update(board: BoardPaint?, selected: Int?, lit: Set<Int>, built level: Double, theme: SceneStatusColors) throws {
        let built = Int(level)
        if let applied, applied.built == built, applied.board == board, applied.selected == selected, applied.lit == lit { return }
        applied = (board, selected, lit, built)
        root.children.removeAll()
        var sold = MeshWriter(), reserved = MeshWriter(), free = MeshWriter(), light = MeshWriter(), mark = MeshWriter()
        for unit in units {
            guard unit.floor <= built else { continue }
            let isSelected = unit.number == selected, isLit = lit.contains(unit.number) || isSelected
            let isShown = board?.shown.contains(unit.number) ?? false && selected == nil
            guard isLit || isShown || isSelected else { continue }
            for pane in windows.panes(of: unit) {
                if isLit, hasRooms {
                    addRoom(pane, unit: unit.number, to: &light)
                } else if isLit {
                    light.panel(pane.face, pane.u, pane.v, depth: Self.depth)
                }
                if isShown, let board {
                    // Different shapes, so the status can be read without colour.
                    if board.sold.contains(unit.number) {
                        sold.panel(pane.face, pane.u, pane.v, depth: Self.front)
                    } else if board.reserved.contains(unit.number) {
                        let middle = (pane.v.lowerBound + pane.v.upperBound) / 2
                        reserved.panel(pane.face, pane.u, pane.v.lowerBound...middle, depth: Self.front)
                    } else {
                        Self.frame(&free, pane, width: 0.16, depth: Self.front)
                    }
                }
                if isSelected { Self.frame(&mark, pane, width: -0.1, depth: 0.1) }
            }
        }
        try add(sold, Self.film(theme.sold))
        try add(reserved, Self.film(theme.reserved))
        try add(free, UnlitMaterial(color: theme.free))
        try add(light, litRooms)
        try add(mark, UnlitMaterial(color: theme.reserved))
    }

    // Slightly inside the dark room of the same window, so it hides it.
    private func addRoom(_ pane: UnitWindows.Pane, unit: Int, to mesh: inout MeshWriter) {
        guard let room = ShowpieceFacade.room(
            pane.face, number: pane.number, index: pane.bay, of: pane.bays, u: pane.u, v: pane.v, front: -0.235, isLobby: false, kind: (unit &* 31 &+ pane.bay &* 5) % 97
        ) else { return }
        WindowRoom(
            face: room.face, u: (room.u.lowerBound + 0.03)...(room.u.upperBound - 0.03), v: (room.v.lowerBound + 0.03)...(room.v.upperBound - 0.03),
            front: room.front, depth: room.depth - 0.06, kind: room.kind, curtain: room.curtain
        ).add(to: &mesh, window: pane.u)
    }

    // The room behind stays visible.
    private static func film(_ color: UIColor) -> UnlitMaterial {
        var material = UnlitMaterial(color: color)
        material.blending = .transparent(opacity: .init(floatLiteral: 0.55))
        return material
    }

    private static let depth: Float = -0.225
    private static let front: Float = 0.02

    private static func frame(_ mesh: inout MeshWriter, _ pane: UnitWindows.Pane, width: Float, depth: Float) {
        let (u0, u1) = (min(pane.u.lowerBound, pane.u.lowerBound + width), max(pane.u.lowerBound, pane.u.lowerBound + width))
        let (u2, u3) = (min(pane.u.upperBound, pane.u.upperBound - width), max(pane.u.upperBound, pane.u.upperBound - width))
        let (v0, v1) = (min(pane.v.lowerBound, pane.v.lowerBound + width), max(pane.v.lowerBound, pane.v.lowerBound + width))
        let (v2, v3) = (min(pane.v.upperBound, pane.v.upperBound - width), max(pane.v.upperBound, pane.v.upperBound - width))
        mesh.panel(pane.face, u0...u1, v0...v3, depth: depth)
        mesh.panel(pane.face, u2...u3, v0...v3, depth: depth)
        mesh.panel(pane.face, u1...u2, v0...v1, depth: depth)
        mesh.panel(pane.face, u1...u2, v2...v3, depth: depth)
    }

    private func add(_ writer: MeshWriter, _ material: UnlitMaterial) throws {
        guard !writer.isEmpty else { return }
        let entity = ModelEntity(mesh: try writer.mesh(), materials: [material])
        entity.components.set(DynamicLightShadowComponent(castsShadow: false))
        root.addChild(entity)
    }
}

struct SceneStatusColors: Equatable {
    var sold = UIColor.brown
    var reserved = UIColor.gray
    var free = UIColor.white
}
