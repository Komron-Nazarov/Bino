import Foundation

// Side walls of a flat in its own plan, where the windows look down.
public enum PlanEdge: String, CaseIterable, Codable, Sendable {
    case left, right

    public var opposite: PlanEdge { self == .left ? .right : .left }
}

// Square metres that the flat on the left took from its neighbour on the right through their common wall.
public struct FlatBorder: Equatable, Codable, Sendable {
    public let part: Int
    public let floor: Int
    public let side: Side
    public let slot: Int
    public var area: Double
}

extension ProjectConfig {
    public mutating func setBorder(after unit: Unit, area: Double) {
        var list = (borders ?? []).filter { !($0.part == unit.part && $0.floor == unit.floor && $0.side == unit.side && $0.slot == unit.slot) }
        if abs(area) > 1e-6 { list.append(FlatBorder(part: unit.part, floor: unit.floor, side: unit.side, slot: unit.slot, area: area)) }
        borders = list.isEmpty ? nil : list
    }
}

extension House {
    // Flats behind one wall. Outer walls, the corridor and the lifts never move.
    public func neighbour(of unit: Unit, at edge: PlanEdge) -> Unit? {
        guard parts.first(where: { $0.id == unit.part })?.isWholeHouse == false else { return nil }
        let slot = unit.slot + (edge == .left ? -1 : 1)
        if let near = spaces.first(where: { $0.part == unit.part && $0.floor == unit.floor && $0.side == unit.side && $0.slot == slot }) { return near }
        // A curved house is a row of narrow parts with one flat each.
        guard case .arc = type.arrangement else { return nil }
        return spaces.first { $0.part == unit.part + (edge == .left ? -1 : 1) && $0.floor == unit.floor && $0.side == unit.side }
    }

    // Metres of area this flat won through the wall, negative when it lost them.
    public func gain(of unit: Unit, at edge: PlanEdge) -> Double {
        guard !borders.isEmpty, let left = edge == .right ? unit : neighbour(of: unit, at: .left) else { return 0 }
        let area = borders.first { $0.part == left.part && $0.floor == left.floor && $0.side == left.side && $0.slot == left.slot }?.area ?? 0
        return edge == .right ? area : -area
    }

    public func area(of unit: Unit) -> Double {
        (Layouts.layout(unit.layoutID)?.area ?? 0) + gain(of: unit, at: .left) + gain(of: unit, at: .right)
    }

    // Share of the facade side between the walls of the flat.
    public func span(of unit: Unit) -> ClosedRange<Double> {
        guard let part = parts.first(where: { $0.id == unit.part }) else { return 0...1 }
        let start = part.start(of: unit.side), step = (1 - start) / Double(unit.slotCount)
        func shift(_ edge: PlanEdge) -> Double {
            let gain = gain(of: unit, at: edge)
            guard gain != 0, let other = neighbour(of: unit, at: edge), let a = Layouts.layout(unit.layoutID)?.area, let b = Layouts.layout(other.layoutID)?.area else { return 0 }
            return gain * 2 * step / (a + b)
        }
        return (start + Double(unit.slot) * step - shift(.left))...(start + Double(unit.slot + 1) * step + shift(.right))
    }
}

// MARK: The plan of one flat

public enum SizeIssue: Equatable, Hashable, Sendable {
    case flat(minimum: Double)
    case room(RoomKind, minimum: Double)
    case narrow(RoomKind, minimum: Double)
}

extension PlanGraph {
    // Moves a whole side wall outwards. Rooms at this wall grow or shrink, windows keep their share of the wall.
    @discardableResult
    public mutating func moveSide(_ edge: PlanEdge, by distance: Double) -> Double {
        let (low, high) = bounds, x = edge == .left ? low.x : high.x
        let moving = nodes.filter { abs($0.value.x - x) < 1e-3 }.map(\.key)
        guard !moving.isEmpty, abs(distance) > Self.tolerance else { return 0 }
        let inner = nodes.values.map { abs($0.x - x) }.filter { $0 > 1e-3 }.min() ?? 0
        let step = max(distance, min(0, Self.shortestWall - inner)), before = rooms()
        let lengths = Dictionary(uniqueKeysWithValues: walls.map { ($0.id, segment($0).length) })
        for id in moving { nodes[id]!.x += edge == .left ? -step : step }
        for index in openings.indices where openings[index].kind == .window {
            guard let wall = wall(openings[index].wall), let old = lengths[wall.id], old > 0 else { continue }
            openings[index].width *= segment(wall).length / old
        }
        settle(after: before)
        return step
    }

    public var depth: Double { bounds.max.z - bounds.min.z }

    public func sizeIssues(rules: LayoutRules = .standard) -> [SizeIssue] {
        let report = PlanReport(self, rules: rules)
        var result: [SizeIssue] = report.flatIssues.compactMap { if case .flatTooSmall(_, let minimum) = $0 { .flat(minimum: minimum) } else { nil } }
        for room in report.rooms {
            for case .roomTooSmall(_, _, _, let minimum) in room.issues { result.append(.room(room.kind, minimum: minimum)) }
            let x = room.shape.corners.map(\.x), width = (x.max() ?? 0) - (x.min() ?? 0)
            if let minimum = rules.minWidth[room.kind], width < minimum - Self.tolerance { result.append(.narrow(room.kind, minimum: minimum)) }
            if let minimum = rules.minOfficeArea[room.kind], room.shape.area < minimum - Self.tolerance { result.append(.room(room.kind, minimum: minimum)) }
        }
        return result
    }
}

// How far a common wall can go before a room on either side becomes too small.
public struct BorderLimit: Equatable, Sendable {
    public struct Stop: Equatable, Sendable {
        public let isNeighbour: Bool
        public let issue: SizeIssue?
    }

    public static let step = 0.5
    private static let reach = 40.0

    // Change of the area of the first flat, from now.
    public let range: ClosedRange<Double>
    public let lower: Stop
    public let upper: Stop

    public init(own: PlanGraph, edge: PlanEdge, neighbour: PlanGraph, rules: LayoutRules = .standard) {
        func search(_ sign: Double) -> (Double, Stop) {
            let before = (Self.counted(own.sizeIssues(rules: rules)), Self.counted(neighbour.sizeIssues(rules: rules)))
            var area = 0.0
            while area < Self.reach {
                let next = area + Self.step
                var a = own, b = neighbour
                let wanted = (sign * next / own.depth, -sign * next / neighbour.depth)
                let isFree = (abs(a.moveSide(edge, by: wanted.0) - wanted.0) < 1e-6, abs(b.moveSide(edge.opposite, by: wanted.1) - wanted.1) < 1e-6)
                if let issue = Self.new(a.sizeIssues(rules: rules), before.0) { return (area, Stop(isNeighbour: false, issue: issue)) }
                if let issue = Self.new(b.sizeIssues(rules: rules), before.1) { return (area, Stop(isNeighbour: true, issue: issue)) }
                if !isFree.0 || !isFree.1 { return (area, Stop(isNeighbour: isFree.0, issue: nil)) }
                area = next
            }
            return (area, Stop(isNeighbour: sign > 0, issue: nil))
        }
        let down = search(-1), up = search(1)
        range = -down.0...up.0
        (lower, upper) = (down.1, up.1)
    }

    private static func counted(_ issues: [SizeIssue]) -> [SizeIssue: Int] { issues.reduce(into: [:]) { $0[$1, default: 0] += 1 } }

    private static func new(_ issues: [SizeIssue], _ before: [SizeIssue: Int]) -> SizeIssue? {
        counted(issues).first { $0.value > before[$0.key] ?? 0 }?.key
    }
}

// MARK: The plan of a storey

public struct PlanBox: Equatable, Sendable {
    public var x: ClosedRange<Double>
    public var z: ClosedRange<Double>

    public init(x: ClosedRange<Double>, z: ClosedRange<Double>) { (self.x, self.z) = (x, z) }

    public var centre: Point { Point((x.lowerBound + x.upperBound) / 2, (z.lowerBound + z.upperBound) / 2) }
    public func contains(_ point: Point) -> Bool { x.contains(point.x) && z.contains(point.z) }
}

// Scheme of one floor of one part: flats on both sides of a corridor, lifts and stairs in the middle. East is right, south is down.
public struct FloorPlan: Equatable, Sendable {
    public struct Space: Equatable, Sendable, Identifiable {
        public let unit: Unit
        public let box: PlanBox
        public var id: Int { unit.number }
    }

    public let part: HousePart
    public let floor: Int
    public let spaces: [Space]
    public let corridor: PlanBox
    public let core: PlanBox?
    // Size of the whole drawing.
    public let width: Double
    public let depth: Double
    // Degrees, counterclockwise from above.
    public let rotation: Double
    public let lifts: Int

    private static let corridorHalf = 0.9
    private static let coreWidth = 4.2

    public init(house: House, part: HousePart, floor: Int) {
        let here = house.spaces.filter { $0.part == part.id && $0.floor == floor }
        // Flats of a curved house share the staircase with the next part and are drawn in a straight line.
        var isArc = false
        if case .arc = house.type.arrangement { isArc = true }
        let units = isArc ? house.spaces.filter { $0.entrance == here.first?.entrance && $0.floor == floor } : here
        func on(_ sides: Side...) -> [Unit] { units.filter { sides.contains($0.side) } }
        let isTurned = on(.west, .east).count > on(.south, .north).count
        let length = isTurned ? part.depth : part.width * Double(max(isArc ? units.count : 1, 1)), across = isTurned ? part.width : part.depth
        func box(_ a: ClosedRange<Double>, _ b: ClosedRange<Double>) -> PlanBox { isTurned ? PlanBox(x: b, z: a) : PlanBox(x: a, z: b) }
        // Sides whose flats follow each other along the growing axis go first.
        let forward = isTurned ? Side.west : .south, back = isTurned ? Side.east : .north
        let ends = isTurned ? on(.south, .north) : on(.west, .east)
        var near = on(forward).sorted { ($0.part, $0.slot) < ($1.part, $1.slot) }, far = on(back).sorted { $0.slot < $1.slot }
        let isRing = ends.count == 2 && near.count > 1 && far.count > 1 && part.covered == nil
        if !isRing {
            for end in ends {
                if part.covered?.side == forward { near.insert(end, at: 0) } else if part.covered?.side == back { far.insert(end, at: 0) }
                else if far.isEmpty || !far.contains(where: { $0.side == back }) { far.append(end) } else { near.append(end) }
            }
            if !far.contains(where: { $0.side == back }) { far.sort { Self.order($0.side) < Self.order($1.side) } }
        }
        let isSingle = far.isEmpty && !isRing, core = Self.core(of: house, part: part), band = isRing || part.isWheel ? core.half + 1.5 : Self.corridorHalf
        // The south row lies at positive z, the west row at negative x.
        let sign: Double = isTurned ? -1 : 1
        func depthRange(_ isNear: Bool) -> ClosedRange<Double> {
            let from = isSingle ? -across / 2 + 2 * Self.corridorHalf : band, side = isNear ? sign : -sign
            return side > 0 || isSingle ? from...(across / 2) : (-across / 2)...(-from)
        }
        var found: [Space] = []
        func lay(_ row: [Unit], isNear: Bool) {
            guard !row.isEmpty else { return }
            let gap = isNear || isSingle || isRing ? 0 : Self.coreWidth, sizes = row.map { unit -> (width: Double, depth: Double) in
                let layout = Layouts.layout(unit.layoutID), depth = layout.flatMap { $0.levels.first }.map(Self.depth) ?? 6
                return ((layout?.area ?? 36) / Double(layout?.levels.count ?? 1) / depth, depth)
            }
            let scale = (length - gap) / sizes.reduce(0) { $0 + $1.width }, isForward = isNear || !row.contains { $0.side == back }
            var place = 0.0, edges: [(Double, Double)] = []
            for (index, size) in sizes.enumerated() {
                if gap > 0, index == row.count / 2 { place += gap }
                let gain = (house.gain(of: row[index], at: .left), house.gain(of: row[index], at: .right))
                edges.append((place - gain.0 / size.depth * scale, place + size.width * scale + gain.1 / size.depth * scale))
                place += size.width * scale
            }
            for (unit, edge) in zip(row, edges) {
                let a = isForward ? (edge.0 - length / 2)...(edge.1 - length / 2) : (length / 2 - edge.1)...(length / 2 - edge.0)
                found.append(Space(unit: unit, box: box(a, depthRange(isNear))))
            }
        }
        if part.isWheel {
            let half = across / 2
            found = here.map { unit in
                switch unit.side {
                case .south: Space(unit: unit, box: PlanBox(x: -half...band, z: band...half))
                case .east: Space(unit: unit, box: PlanBox(x: band...half, z: -band...half))
                case .north: Space(unit: unit, box: PlanBox(x: -band...half, z: -half...(-band)))
                case .west: Space(unit: unit, box: PlanBox(x: -half...(-band), z: -half...band))
                }
            }
        } else {
            lay(near, isNear: true)
            if !isSingle { lay(far, isNear: false) }
        }
        if isRing {
            for end in ends {
                let isLow = end.side == .west || end.side == .north
                found.append(Space(unit: end, box: box(isLow ? (-length / 2)...(-band - 0.6) : (band + 0.6)...(length / 2), -band...band)))
            }
        }
        (self.part, self.floor, spaces) = (part, floor, found)
        (width, depth) = isTurned ? (part.width, part.depth) : (length, part.depth)
        (rotation, lifts) = (part.turn == 0 ? 0 : part.rotation(at: floor), core.lifts)
        if part.isWheel {
            corridor = PlanBox(x: -band...band, z: -band...band)
            self.core = PlanBox(x: -core.half...core.half, z: -core.half...core.half)
        } else if isRing {
            corridor = box((-band - 0.6)...(band + 0.6), -band...band)
            self.core = box((-core.half - 0.6)...(core.half + 0.6), -core.half...core.half)
        } else if isSingle {
            corridor = box((-length / 2)...(length / 2), (-across / 2)...(-across / 2 + 2 * Self.corridorHalf))
            self.core = nil
        } else {
            corridor = box((-length / 2)...(length / 2), -Self.corridorHalf...Self.corridorHalf)
            let middle = Self.gapMiddle(found, far: far, isTurned: isTurned), half = Self.coreWidth / 2
            self.core = box((middle - half)...(middle + half), depthRange(false))
        }
    }

    // From the middle of a tower to its rows of flats.
    static func band(of house: House, part: HousePart) -> Double { core(of: house, part: part).half + 1.5 }

    // Taller houses need more lifts and a wider core. Demo rule: a lift for every ten floors, two at least.
    private static func core(of house: House, part: HousePart) -> (half: Double, lifts: Int) {
        guard part.shape == .rounded else { return (2.5, 2) }
        let lifts = max(2, Int((Double(house.maxFloors) / 10).rounded(.up)))
        return (min(2.5 + Double(lifts - 2) * 0.3, part.width / 2 - 8.5), lifts)
    }

    private static func order(_ side: Side) -> Int { side == .north || side == .west ? 0 : 1 }

    private static func depth(_ level: LayoutLevel) -> Double {
        (level.rooms.map(\.z.upperBound).max() ?? 0) - (level.rooms.map(\.z.lowerBound).min() ?? 0)
    }

    private static func gapMiddle(_ spaces: [Space], far: [Unit], isTurned: Bool) -> Double {
        let ranges = spaces.filter { space in far.contains { $0.number == space.unit.number } }.map { isTurned ? $0.box.z : $0.box.x }.sorted { $0.lowerBound < $1.lowerBound }
        for (a, b) in zip(ranges, ranges.dropFirst()) where b.lowerBound - a.upperBound > 1 { return (a.upperBound + b.lowerBound) / 2 }
        return (ranges.last?.upperBound ?? 0) + coreWidth / 2
    }
}
