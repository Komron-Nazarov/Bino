import BinoCore
import RealityKit
import UIKit

// Status colours, the chosen flat and evening light, drawn as thin sheets in front of the glass.
@MainActor
final class FacadePaint {
    let root = Entity()
    private let windows: UnitWindows
    private let units: [BinoCore.Unit]
    private var applied: (board: BoardPaint?, selected: Int?, lit: Set<Int>, built: Int, detailed: Set<Int>?)?

    private let litRooms: UnlitMaterial

    private static let groups = 16
    private var homes: [Entity] = []
    private var clock = 0.0, turn = 0

    init(house: House, materials: SceneMaterials) {
        litRooms = materials.brightRooms
        windows = UnitWindows(house: house)
        units = house.spaces
    }

    func update(board: BoardPaint?, selected: Int?, lit: Set<Int>, built level: Double, detailed: Set<Int>? = nil, theme: SceneStatusColors) throws {
        let built = Int(level)
        if let applied, applied.built == built, applied.board == board, applied.selected == selected, applied.lit == lit, applied.detailed == detailed { return }
        applied = (board, selected, lit, built, detailed)
        root.children.removeAll()
        var sold = MeshWriter(), reserved = MeshWriter(), free = MeshWriter(), light = [MeshWriter](repeating: MeshWriter(), count: Self.groups + 1), mark = MeshWriter()
        for unit in units {
            guard unit.floor <= built else { continue }
            let isSelected = unit.number == selected, isLit = lit.contains(unit.number) || isSelected
            let isShown = board?.shown.contains(unit.number) ?? false && selected == nil
            guard isLit || isShown || isSelected else { continue }
            let group = isSelected ? Self.groups : unit.number % Self.groups
            if let strip = windows.strip(of: unit) {
                func write(_ target: inout MeshWriter, _ draw: (inout MeshWriter) -> Void) {
                    var local = MeshWriter()
                    draw(&local)
                    let shape = HouseAssembly.outline(strip.part)
                    target.append((shape.isStraight ? local : local.warped(turn: shape.turn, taper: shape.taper)).placed(at: HouseAssembly.transform(strip.part, floor: unit.floor - 1).matrix))
                }
                if isLit {
                    let isFlat = detailed?.contains(unit.floor - 1) == false && !isSelected
                    write(&light[group]) { mesh in
                        for room in GlassFacade.rooms(along: strip.line, seed: UnitWindows.seed(unit), isOffice: unit.purpose == .office) { room.add(to: &mesh, isFlat: isFlat, inset: 0.03) }
                    }
                }
                if isShown, let board {
                    if board.sold.contains(unit.number) {
                        write(&sold) { Self.sheet(&$0, strip.line, 0.05...2.95) }
                    } else if board.reserved.contains(unit.number) {
                        write(&reserved) { Self.sheet(&$0, strip.line, 0.05...1.4) }
                    } else {
                        write(&free) { Self.edge(&$0, strip.line, width: 0.16, depth: Self.front) }
                    }
                }
                if isSelected { write(&mark) { Self.edge(&$0, strip.line, width: 0.14, depth: 0.05) } }
                continue
            }
            for pane in windows.panes(of: unit) {
                if isLit {
                    addRoom(pane, unit: unit.number, to: &light[group])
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
        homes = try light.prefix(Self.groups).compactMap { try add($0, litRooms) }
        try add(light[Self.groups], litRooms)
        try add(mark, UnlitMaterial(color: theme.mark))
    }

    // Slightly inside the dark room of the same window, so it hides it.
    private func addRoom(_ pane: UnitWindows.Pane, unit: Int, to mesh: inout MeshWriter) {
        guard let room = ShowpieceFacade.room(
            pane.face, number: pane.number, index: pane.bay, of: pane.bays, u: pane.u, v: pane.v, front: ShowpieceFacade.glass - 0.02, isLobby: false, kind: (unit &* 31 &+ pane.bay &* 5) % 97
        ) else { return }
        WindowRoom(
            face: room.face, u: (room.u.lowerBound + 0.03)...(room.u.upperBound - 0.03), v: (room.v.lowerBound + 0.03)...(room.v.upperBound - 0.03),
            front: room.front, depth: room.depth - 0.06, kind: room.kind, curtain: room.curtain
        ).add(to: &mesh, window: pane.u)
    }

    private static func sheet(_ mesh: inout MeshWriter, _ line: [Vector], _ v: ClosedRange<Float>, depth: Float = front) {
        for (a, b) in zip(line, line.dropFirst()) {
            let face = GlassFacade.face(a, b)
            mesh.panel(face, 0...face.width, v, depth: depth)
        }
    }

    // One line around all the glass of a flat.
    private static func edge(_ mesh: inout MeshWriter, _ line: [Vector], width: Float, depth: Float) {
        for v in [0.04...(0.04 + width), (2.96 - width)...Float(2.96)] { sheet(&mesh, line, v, depth: depth) }
        let first = GlassFacade.face(line[0], line[1]), last = GlassFacade.face(line[line.count - 2], line[line.count - 1])
        mesh.panel(first, 0.03...(0.03 + width), 0.04...2.96, depth: depth)
        mesh.panel(last, (last.width - width - 0.03)...(last.width - 0.03), 0.04...2.96, depth: depth)
    }

    // The room behind stays visible.
    private static func film(_ color: UIColor) -> UnlitMaterial {
        var material = UnlitMaterial(color: color)
        material.blending = .transparent(opacity: .init(floatLiteral: 0.42))
        return material
    }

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

    @discardableResult
    private func add(_ writer: MeshWriter, _ material: UnlitMaterial) throws -> Entity? {
        guard !writer.isEmpty else { return nil }
        let entity = ModelEntity(mesh: try writer.mesh(), materials: [material])
        entity.components.set(DynamicLightShadowComponent(castsShadow: false))
        root.addChild(entity)
        return entity
    }

    // In the evening people come and go: every few seconds the light changes in a handful of flats.
    func advance(_ seconds: Double) {
        guard homes.count > 3 else { return }
        clock += seconds
        guard clock > 4 else { return }
        clock = 0
        turn = (turn + 5) % homes.count
        if let dark = homes.first(where: { !$0.isEnabled }), homes.count(where: { !$0.isEnabled }) > 2 { dark.isEnabled = true } else { homes[turn].isEnabled = false }
    }
}

struct SceneStatusColors: Equatable {
    var sold = UIColor.brown
    var reserved = UIColor.gray
    var free = UIColor.white
    var mark = UIColor.yellow
}
