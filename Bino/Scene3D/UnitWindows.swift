import BinoCore
import simd

// Which windows of the facade belong to which flat.
struct UnitWindows {
    struct Pane { let face: Face, u: ClosedRange<Float>, v: ClosedRange<Float>, number: Int, bay: Int, bays: Int }

    private let house: House
    private let parts: [Int: HousePart]

    init(house: House) {
        self.house = house
        parts = Dictionary(uniqueKeysWithValues: house.parts.map { ($0.id, $0) })
    }

    // Panes in world coordinates.
    func panes(of unit: BinoCore.Unit) -> [Pane] {
        guard let part = parts[unit.part] else { return [] }
        let outline = HouseAssembly.outline(part), faces = FacadeModule.faces(of: outline)
        let floors = part.isWholeHouse ? Array(0..<part.floors) : [unit.floor - 1]
        return floors.flatMap { floor in
            let module = FacadeModule(key: HouseAssembly.key(part, floor: floor, house: house, isBare: false))
            return bays(of: unit, in: part, faces: faces).map { face, bay in
                let range = module.glassRange(on: faces[face], bay: bay)
                return Pane(face: Self.world(faces[face], part: part, floor: floor), u: range.u, v: range.v, number: face, bay: bay, bays: FacadeModule.bayCount(faces[face]))
            }
        }
    }

    private func bays(of unit: BinoCore.Unit, in part: HousePart, faces: [Face]) -> [(face: Int, bay: Int)] {
        guard part.shape == .octagon else {
            let face = Self.faceIndex(unit.side), count = FacadeModule.bayCount(faces[face])
            let start = Int((part.start(of: unit.side) * Double(count)).rounded(.up)), free = count - start
            let first = start + unit.slot * free / unit.slotCount, end = start + (unit.slot + 1) * free / unit.slotCount
            // A window belongs to the flat that has its middle behind the glass.
            let span = house.span(of: unit)
            func bay(_ share: Double, _ edge: PlanEdge, _ standard: Int) -> Int {
                house.gain(of: unit, at: edge) == 0 ? standard : min(max(Int((share * Double(count)).rounded()), start), count)
            }
            let low = bay(span.lowerBound, .left, first), high = bay(span.upperBound, .right, end)
            return (low..<max(high, low + 1)).map { (face, min($0, count - 1)) }
        }
        // Six flats share the eight sides, going around from the middle of the south one.
        let bays = FacadeModule.bayCount(faces[0]), total = bays * faces.count, share = total / part.sides.count
        let order: Int = switch (unit.side, unit.slot) {
        case (.south, 0): 5
        case (.south, _): 0
        case (.east, _): 1
        case (.north, 0): 2
        case (.north, _): 3
        case (.west, _): 4
        }
        return (0..<share).map { offset in
            let index = (bays / 2 + order * share + offset) % total
            return (index / bays, index % bays)
        }
    }

    static func faceIndex(_ side: Side) -> Int {
        switch side {
        case .south: 0
        case .east: 1
        case .north: 2
        case .west: 3
        }
    }

    static func world(_ face: Face, part: HousePart, floor: Int) -> Face {
        let turn = simd_quatf(angle: Float(part.rotation) * .pi / 180, axis: Vector(0, 1, 0))
        let shift = HouseAssembly.shift(part, floor: floor) + Vector(0, Float(floor) * FacadeModule.height, 0)
        return Face(
            origin: turn.act(face.origin) + shift, right: turn.act(face.right), normal: turn.act(face.normal), width: face.width
        )
    }

    // The flat hit by a ray, nearest wall first.
    func unit(from origin: Vector, along direction: Vector) -> BinoCore.Unit? {
        var best: (distance: Float, unit: BinoCore.Unit)?
        for unit in house.spaces {
            for pane in panes(of: unit) {
                let slope = dot(direction, pane.face.normal)
                guard slope < -1e-4 else { continue }
                let distance = dot(pane.face.origin - origin, pane.face.normal) / slope
                let point = origin + direction * distance - pane.face.origin
                let u = dot(point, pane.face.right)
                guard distance > 0, pane.u.lowerBound - 0.7...pane.u.upperBound + 0.7 ~= u, 0...FacadeModule.height ~= point.y,
                      distance < best?.distance ?? .infinity else { continue }
                best = (distance, unit)
            }
        }
        return best?.unit
    }
}
