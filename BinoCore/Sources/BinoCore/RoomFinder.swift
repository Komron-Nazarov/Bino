import Foundation

public struct PlanRoom: Equatable, Sendable {
    // Counterclockwise in plan axes, x right and z up.
    public let corners: [Point]
    public let walls: Set<Int>

    public var area: Double { PlanRoom.signedArea(corners) }

    static func signedArea(_ corners: [Point]) -> Double {
        corners.indices.reduce(0) { sum, index in
            let a = corners[index], b = corners[(index + 1) % corners.count]
            return sum + (a.x * b.z - b.x * a.z) / 2
        }
    }

    public func contains(_ point: Point) -> Bool {
        var isInside = false
        for index in corners.indices {
            let a = corners[index], b = corners[(index + 1) % corners.count]
            if (a.z > point.z) != (b.z > point.z), point.x < (b.x - a.x) * (point.z - a.z) / (b.z - a.z) + a.x { isInside.toggle() }
        }
        return isInside
    }

    // A point inside the room, the centre whenever the centre belongs to it.
    public var label: Point {
        let area = area
        guard area > 0 else { return corners.first ?? Point(0, 0) }
        var x = 0.0, z = 0.0
        for index in corners.indices {
            let a = corners[index], b = corners[(index + 1) % corners.count]
            let cross = a.x * b.z - b.x * a.z
            x += (a.x + b.x) * cross
            z += (a.z + b.z) * cross
        }
        let centre = Point(x / (6 * area), z / (6 * area))
        if contains(centre) { return centre }
        let columns = corners.map(\.x), rows = corners.map(\.z), steps = 12
        let stepX = (columns.max()! - columns.min()!) / Double(steps), stepZ = (rows.max()! - rows.min()!) / Double(steps)
        var candidates: [Point] = []
        for column in 1..<steps {
            for row in 1..<steps { candidates.append(Point(columns.min()! + stepX * Double(column), rows.min()! + stepZ * Double(row))) }
        }
        return candidates.filter(contains).max { clearance($0) < clearance($1) } ?? centre
    }

    private func clearance(_ point: Point) -> Double {
        corners.indices.map { WallSegment(start: corners[$0], end: corners[($0 + 1) % corners.count]).distance(to: point) }.min() ?? 0
    }
}

extension PlanGraph {
    // Walks along the walls, always taking the sharpest turn, so each closed loop is one room.
    public func rooms() -> [PlanRoom] {
        struct Step: Hashable { let from: Int, to: Int }
        var neighbours: [Int: [(node: Int, wall: Int, angle: Double)]] = [:]
        for wall in walls {
            for (from, to) in [(wall.start, wall.end), (wall.end, wall.start)] {
                let offset = nodes[to]! - nodes[from]!
                neighbours[from, default: []].append((to, wall.id, atan2(offset.z, offset.x)))
            }
        }
        for key in neighbours.keys { neighbours[key]!.sort { $0.angle < $1.angle } }

        var visited: Set<Step> = []
        var result: [PlanRoom] = []
        for wall in walls {
            for start in [Step(from: wall.start, to: wall.end), Step(from: wall.end, to: wall.start)] where !visited.contains(start) {
                var step = start, corners: [Point] = [], used: [Int] = []
                repeat {
                    visited.insert(step)
                    corners.append(nodes[step.from]!)
                    let around = neighbours[step.to]!
                    let back = around.firstIndex { $0.node == step.from }!
                    used.append(around[back].wall)
                    let next = around[(back + around.count - 1) % around.count]
                    step = Step(from: step.to, to: next.node)
                } while step != start
                let walls = Set(used.filter { id in used.filter { $0 == id }.count == 1 })
                if PlanRoom.signedArea(corners) > Self.tolerance { result.append(PlanRoom(corners: corners, walls: walls)) }
            }
        }
        return result.sorted { ($0.label.z, $0.label.x) < ($1.label.z, $1.label.x) }
    }

    public func windows(of room: PlanRoom) -> [PlanOpening] {
        openings.filter { $0.kind == .window && room.walls.contains($0.wall) }
    }

    public func doors(of room: PlanRoom) -> [PlanOpening] {
        openings.filter { $0.kind != .window && room.walls.contains($0.wall) }
    }

    public func kind(of room: PlanRoom, among rooms: [PlanRoom]) -> RoomKind {
        tags.first { room.contains($0.point) }?.kind ?? guess(room, among: rooms)
    }

    private func guess(_ room: PlanRoom, among rooms: [PlanRoom]) -> RoomKind {
        guard windows(of: room).isEmpty else {
            let lit = rooms.filter { !windows(of: $0).isEmpty }
            let isLargest = lit.allSatisfy { $0.area <= room.area }
            let hasCommonRoom = rooms.contains { other in
                other != room && tags.contains { [.kitchenLiving, .living].contains($0.kind) && other.contains($0.point) }
            }
            if isLargest, !hasCommonRoom { return .kitchenLiving }
            return room.area < 8 ? .kitchen : .bedroom
        }
        let doors = doors(of: room)
        if doors.contains(where: { $0.kind == .entrance }) || doors.count > 2 { return .hall }
        return room.area < 3 || room.area > 8 ? .storage : .bathroom
    }
}

public struct PlanReport: Equatable, Sendable {
    public struct Room: Equatable, Sendable {
        public let shape: PlanRoom
        public let kind: RoomKind
        public let issues: [LayoutIssue]
    }

    public let rooms: [Room]
    public let area: Double
    public let roomCount: Int
    public let flatIssues: [LayoutIssue]

    public init(_ graph: PlanGraph, rules: LayoutRules = .standard) {
        let shapes = graph.rooms()
        let kinds = shapes.map { graph.kind(of: $0, among: shapes) }
        let count = kinds.filter { [.living, .kitchenLiving, .bedroom].contains($0) }.count
        let validator = LayoutValidator(rules: rules)
        let reached = Self.reachable(shapes, graph: graph)
        roomCount = count
        area = shapes.reduce(0) { $0 + $1.area }
        rooms = shapes.enumerated().map { index, shape in
            let glass = graph.windows(of: shape).reduce(0) { $0 + $1.width * $1.height }
            var issues = validator.roomIssues(
                kind: kinds[index], area: shape.area, windowArea: glass, kitchenZone: nil, roomCount: count, room: index
            )
            if !reached.contains(index) { issues.append(.unreachable(level: 0, room: index)) }
            return Room(shape: shape, kind: kinds[index], issues: issues)
        }
        let minimum = rules.minFlatArea(rooms: count)
        flatIssues = area < minimum - PlanGraph.tolerance ? [.flatTooSmall(area: area, minimum: minimum)] : []
    }

    private static func reachable(_ rooms: [PlanRoom], graph: PlanGraph) -> Set<Int> {
        let links = graph.openings.filter { $0.kind != .window }.map { door in
            rooms.indices.filter { rooms[$0].walls.contains(door.wall) }
        }
        let first = graph.openings.firstIndex { $0.kind == .entrance }.flatMap { entrance in
            rooms.firstIndex { $0.walls.contains(graph.openings[entrance].wall) }
        }
        let stairs = rooms.firstIndex { graph.kind(of: $0, among: rooms) == .stairs }
        guard let start = first ?? stairs ?? rooms.indices.first else { return [] }
        var reached: Set<Int> = [start], isGrowing = true
        while isGrowing {
            let next = links.filter { link in link.contains(where: reached.contains) && !link.allSatisfy(reached.contains) }
            isGrowing = !next.isEmpty
            next.forEach { reached.formUnion($0) }
        }
        return reached
    }
}
