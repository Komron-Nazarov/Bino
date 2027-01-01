import Foundation

public struct PlanWall: Identifiable, Equatable, Codable, Sendable {
    public let id: Int
    public var start: Int
    public var end: Int
    public var isOuter: Bool

    public var thickness: Double { isOuter ? 0.3 : 0.12 }
}

public struct PlanOpening: Identifiable, Equatable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable { case window, door, entrance }

    public let id: Int
    public let kind: Kind
    public var wall: Int
    // Centre of the opening along its wall, from 0 to 1.
    public var position: Double
    public var width: Double
    public var height: Double

    public var sill: Double { kind == .window ? 0.9 : 0 }
}

public struct RoomTag: Equatable, Codable, Sendable {
    public var point: Point
    public var kind: RoomKind
}

// Walls are edges between shared nodes, so moving a node keeps everything connected. Metres, wall axes.
public struct PlanGraph: Equatable, Codable, Sendable {
    public static let grid = 0.05
    public static let shortestWall = 0.5
    static let jamb = 0.1
    static let tolerance = 1e-6

    public internal(set) var nodes: [Int: Point] = [:]
    public internal(set) var walls: [PlanWall] = []
    public internal(set) var openings: [PlanOpening] = []
    public internal(set) var tags: [RoomTag] = []
    private var nextID = 0

    public init() {}

    public init(level: LayoutLevel) {
        let corners = level.rooms.flatMap { room in
            [room.x.lowerBound, room.x.upperBound].flatMap { x in
                [room.z.lowerBound, room.z.upperBound].map { Point(x, $0) }
            }
        }
        for room in level.rooms {
            let (left, right, back, front) = (room.x.lowerBound, room.x.upperBound, room.z.lowerBound, room.z.upperBound)
            for (from, to) in [
                (Point(left, back), Point(right, back)), (Point(right, back), Point(right, front)),
                (Point(left, front), Point(right, front)), (Point(left, back), Point(left, front))
            ] {
                let stops = corners.filter { Self.isOnSegment($0, from, to) }.sorted { from.distance(to: $0) < from.distance(to: $1) }
                for (a, b) in zip(stops, stops.dropFirst()) where a.distance(to: b) > Self.tolerance {
                    connect(node(at: a), node(at: b))
                }
            }
            tags.append(RoomTag(point: Point((left + right) / 2, (back + front) / 2), kind: room.kind))
        }
        markOuterWalls()
        for room in level.rooms {
            guard let window = room.window else { continue }
            let middle = Point((room.x.lowerBound + room.x.upperBound) / 2, room.z.upperBound)
            addOpening(.window, near: middle, width: window.width, height: window.height)
        }
        for door in level.doors {
            guard let wall = level.rooms[door.from].sharedWall(with: level.rooms[door.to]) else { continue }
            let middle = Point((wall.start.x + wall.end.x) / 2, (wall.start.z + wall.end.z) / 2)
            let isNarrow = [door.from, door.to].contains { [.bathroom, .storage].contains(level.rooms[$0].kind) }
            addOpening(.door, near: middle, width: isNarrow ? 0.8 : 0.9, height: 2.1)
        }
        if let entrance = level.entrance {
            let room = level.rooms[entrance]
            addOpening(
                .entrance, near: Point((room.x.lowerBound + room.x.upperBound) / 2, room.z.lowerBound), width: 0.95, height: 2.1
            )
        }
    }

    // MARK: Lookup

    public func wall(_ id: Int) -> PlanWall? { walls.first { $0.id == id } }

    public func segment(_ wall: PlanWall) -> WallSegment { WallSegment(start: nodes[wall.start]!, end: nodes[wall.end]!) }

    public func centre(of opening: PlanOpening) -> Point? {
        wall(opening.wall).map { segment($0).point(at: opening.position) }
    }

    public var bounds: (min: Point, max: Point) {
        let x = nodes.values.map(\.x), z = nodes.values.map(\.z)
        return (Point(x.min() ?? 0, z.min() ?? 0), Point(x.max() ?? 0, z.max() ?? 0))
    }

    public func nearestWall(to point: Point, within reach: Double) -> PlanWall? {
        walls.map { ($0, segment($0).distance(to: point)) }.filter { $0.1 <= reach }.min { $0.1 < $1.1 }?.0
    }

    public func nearestOpening(to point: Point, within reach: Double) -> PlanOpening? {
        openings.compactMap { item in centre(of: item).map { (item, $0.distance(to: point)) } }
            .filter { $0.1 <= max(reach, $0.0.width / 2) }.min { $0.1 < $1.1 }?.0
    }

    // The same plan behind a glass facade: every window takes the whole wall of its room.
    // At the open edges, the second outer walls of a corner flat, every wall gets one.
    public func glazed(_ edges: Set<PlanEdge> = []) -> PlanGraph {
        var result = self, seen: Set<Int> = []
        result.openings = openings.compactMap { item in
            guard item.kind == .window, let wall = wall(item.wall) else { return item }
            guard seen.insert(item.wall).inserted else { return nil }
            var wide = item
            (wide.position, wide.width) = (0.5, max(segment(wall).length - Self.glazingEdge, item.width))
            return wide
        }
        let (low, high) = bounds
        for edge in PlanEdge.allCases where edges.contains(edge) {
            let x = edge == .left ? low.x : high.x
            for wall in walls where wall.isOuter && !seen.contains(wall.id) && !openings.contains(where: { $0.wall == wall.id }) {
                let line = segment(wall)
                guard abs(line.start.x - x) < 1e-3, abs(line.end.x - x) < 1e-3, line.length > Self.shortestWall + Self.glazingEdge else { continue }
                result.nextID += 1
                result.openings.append(PlanOpening(
                    id: result.nextID, kind: .window, wall: wall.id, position: 0.5, width: line.length - Self.glazingEdge, height: 1.5
                ))
            }
        }
        return result
    }

    private static let glazingEdge = 0.36

    // MARK: Editing

    // Moves the whole straight run the wall belongs to; walls that meet it stretch or shrink.
    // Returns the distance that was really applied.
    @discardableResult
    public mutating func moveWall(_ id: Int, by distance: Double) -> Double {
        guard let wall = wall(id) else { return 0 }
        let run = straightRun(from: wall)
        let moving = Set(run.flatMap { [$0.start, $0.end] })
        let direction = segment(wall).direction
        let normal = Point(-direction.z, direction.x)
        var step = Self.snapped(distance)
        for other in walls where moving.contains(other.start) != moving.contains(other.end) {
            let inner = moving.contains(other.start) ? other.start : other.end
            let outer = inner == other.start ? other.end : other.start
            let away = nodes[outer]! - nodes[inner]!
            let along = away.x * normal.x + away.z * normal.z
            if along > Self.tolerance { step = min(step, max(0, along - Self.shortestWall)) }
            if along < -Self.tolerance { step = max(step, min(0, along + Self.shortestWall)) }
        }
        guard abs(step) > Self.tolerance else { return 0 }
        let before = rooms()
        for node in moving { nodes[node] = nodes[node]! + normal * step }
        settle(after: before)
        return step
    }

    public mutating func scale(width: Double, depth: Double) {
        let (low, high) = bounds
        guard high.x > low.x, high.z > low.z, width > 0, depth > 0 else { return }
        let before = rooms()
        let x = width / (high.x - low.x), z = depth / (high.z - low.z)
        nodes = nodes.mapValues { Point(low.x + ($0.x - low.x) * x, low.z + ($0.z - low.z) * z) }
        settle(after: before)
    }

    public mutating func scale(toArea area: Double) {
        let current = rooms().reduce(0) { $0 + $1.area }
        guard current > 0, area > 0 else { return }
        let factor = (area / current).squareRoot(), (low, high) = bounds
        scale(width: (high.x - low.x) * factor, depth: (high.z - low.z) * factor)
    }

    // Snaps the end to 45 degree steps and to the walls nearby, then splits every wall it touches or crosses.
    @discardableResult
    public mutating func addWall(from start: Point, to end: Point) -> Bool {
        let a = attached(start), b = attached(Self.angleSnapped(end, from: a))
        guard a.distance(to: b) >= Self.shortestWall else { return false }
        let line = WallSegment(start: a, end: b)
        var stops = [a, b]
        for wall in walls {
            if let hit = segment(wall).intersection(with: line) { stops.append(hit) }
        }
        let ids = stops.sorted { a.distance(to: $0) < a.distance(to: $1) }.map { split(at: $0) }
        var isNew = false
        for (from, to) in zip(ids, ids.dropFirst()) where from != to && !isConnected(from, to) {
            connect(from, to)
            isNew = true
        }
        return isNew
    }

    public mutating func removeWall(_ id: Int) {
        guard let wall = wall(id), !wall.isOuter else { return }
        walls.removeAll { $0.id == id }
        openings.removeAll { $0.wall == id }
        for node in [wall.start, wall.end] { mergeStraight(at: node) }
    }

    @discardableResult
    public mutating func addOpening(_ kind: PlanOpening.Kind, near point: Point, width: Double, height: Double) -> Int? {
        let suitable = walls.filter { kind == .door ? !$0.isOuter : $0.isOuter }
        guard let wall = suitable.min(by: { segment($0).distance(to: point) < segment($1).distance(to: point) }) else { return nil }
        let line = segment(wall)
        guard line.length >= Self.shortestWall + 2 * Self.jamb else { return nil }
        let fitted = min(width, line.length - 2 * Self.jamb)
        let position = Self.fitted(line.position(of: point), width: fitted, length: line.length)
        let isFree = !openings.contains {
            $0.wall == wall.id && abs($0.position - position) * line.length < ($0.width + fitted) / 2
        }
        guard isFree else { return nil }
        nextID += 1
        openings.append(PlanOpening(id: nextID, kind: kind, wall: wall.id, position: position, width: fitted, height: height))
        return nextID
    }

    public mutating func moveOpening(_ id: Int, to point: Point) {
        guard let index = openings.firstIndex(where: { $0.id == id }), let wall = wall(openings[index].wall) else { return }
        let line = segment(wall), item = openings[index]
        let position = Self.fitted(line.position(of: point), width: item.width, length: line.length)
        let isFree = !openings.contains {
            $0.wall == wall.id && $0.id != id && abs($0.position - position) * line.length < ($0.width + item.width) / 2
        }
        if isFree { openings[index].position = position }
    }

    public mutating func resizeOpening(_ id: Int, width: Double) {
        guard let index = openings.firstIndex(where: { $0.id == id }), let wall = wall(openings[index].wall) else { return }
        let length = segment(wall).length
        openings[index].width = min(max(width, 0.6), length - 2 * Self.jamb)
        openings[index].position = Self.fitted(openings[index].position, width: openings[index].width, length: length)
    }

    public mutating func removeOpening(_ id: Int) { openings.removeAll { $0.id == id && $0.kind != .entrance } }

    public mutating func setKind(_ kind: RoomKind, for room: PlanRoom) {
        tags.removeAll { room.contains($0.point) }
        tags.append(RoomTag(point: room.label, kind: kind))
    }

    // MARK: Helpers

    static func snapped(_ value: Double) -> Double { (value / grid).rounded() * grid }

    private static func angleSnapped(_ point: Point, from origin: Point) -> Point {
        let offset = point - origin
        let length = origin.distance(to: point)
        guard length > tolerance else { return point }
        let step = Double.pi / 4
        let angle = (atan2(offset.z, offset.x) / step).rounded() * step
        let size = snapped(length * abs(cos(atan2(offset.z, offset.x) - angle)))
        return origin + Point(cos(angle), sin(angle)) * size
    }

    private static func fitted(_ position: Double, width: Double, length: Double) -> Double {
        let margin = min((width / 2 + jamb) / length, 0.5)
        return min(max(position, margin), 1 - margin)
    }

    private static func isOnSegment(_ point: Point, _ a: Point, _ b: Point) -> Bool {
        WallSegment(start: a, end: b).distance(to: point) < tolerance
    }

    private func attached(_ point: Point) -> Point {
        if let node = nodes.values.filter({ $0.distance(to: point) < 0.25 }).min(by: { $0.distance(to: point) < $1.distance(to: point) }) {
            return node
        }
        guard let wall = nearestWall(to: point, within: 0.25) else { return Point(Self.snapped(point.x), Self.snapped(point.z)) }
        let line = segment(wall)
        let share = Self.snapped(line.position(of: point) * line.length) / line.length
        return line.point(at: min(max(share, 0), 1))
    }

    private func isConnected(_ a: Int, _ b: Int) -> Bool {
        walls.contains { ($0.start == a && $0.end == b) || ($0.start == b && $0.end == a) }
    }

    private mutating func node(at point: Point) -> Int {
        if let known = nodes.first(where: { $0.value.distance(to: point) < Self.tolerance })?.key { return known }
        nextID += 1
        nodes[nextID] = point
        return nextID
    }

    private mutating func connect(_ a: Int, _ b: Int, isOuter: Bool = false) {
        guard a != b, !isConnected(a, b) else { return }
        nextID += 1
        walls.append(PlanWall(id: nextID, start: a, end: b, isOuter: isOuter))
    }

    private mutating func split(at point: Point) -> Int {
        let id = node(at: point)
        guard let index = walls.firstIndex(where: {
            $0.start != id && $0.end != id && segment($0).distance(to: point) < Self.tolerance * 100
        }) else { return id }
        let old = walls[index], line = segment(old), share = line.position(of: point)
        nextID += 1
        let tail = PlanWall(id: nextID, start: id, end: old.end, isOuter: old.isOuter)
        walls[index].end = id
        walls.append(tail)
        for item in openings.indices where openings[item].wall == old.id {
            let isHead = openings[item].position <= share
            let length = line.length * (isHead ? share : 1 - share)
            let local = isHead ? openings[item].position / share : (openings[item].position - share) / (1 - share)
            openings[item].wall = isHead ? old.id : tail.id
            openings[item].width = min(openings[item].width, max(length - 2 * Self.jamb, 0.3))
            openings[item].position = Self.fitted(local, width: openings[item].width, length: length)
        }
        return id
    }

    // A node left with two walls in one line is not a corner any more.
    private mutating func mergeStraight(at node: Int) {
        let touching = walls.filter { $0.start == node || $0.end == node }
        if touching.isEmpty { nodes[node] = nil }
        guard touching.count == 2, let point = nodes[node] else { return }
        let ends = touching.map { $0.start == node ? $0.end : $0.start }
        let merged = WallSegment(start: nodes[ends[0]]!, end: nodes[ends[1]]!)
        guard merged.distance(to: point) < Self.tolerance, touching[0].isOuter == touching[1].isOuter else { return }
        let moved = openings.compactMap { item in
            touching.contains { $0.id == item.wall } ? (item.id, merged.position(of: centre(of: item)!)) : nil
        }
        walls.removeAll { $0.id == touching[1].id }
        if let index = walls.firstIndex(where: { $0.id == touching[0].id }) {
            walls[index].start = ends[0]
            walls[index].end = ends[1]
        }
        for (id, position) in moved {
            guard let index = openings.firstIndex(where: { $0.id == id }) else { continue }
            openings[index].wall = touching[0].id
            openings[index].position = position
        }
        nodes[node] = nil
    }

    private func straightRun(from wall: PlanWall) -> [PlanWall] {
        let line = segment(wall).direction
        var run = [wall], isGrowing = true
        while isGrowing {
            let ends = Set(run.flatMap { [$0.start, $0.end] })
            let next = walls.filter { other in
                let direction = segment(other).direction
                return !run.contains { $0.id == other.id } && (ends.contains(other.start) || ends.contains(other.end))
                    && abs(direction.x * line.z - direction.z * line.x) < 1e-4
            }
            run += next
            isGrowing = !next.isEmpty
        }
        return run
    }

    mutating func settle(after before: [PlanRoom]) {
        for index in openings.indices {
            guard let wall = wall(openings[index].wall) else { continue }
            let length = segment(wall).length
            openings[index].width = min(openings[index].width, max(length - 2 * Self.jamb, 0.3))
            openings[index].position = Self.fitted(openings[index].position, width: openings[index].width, length: length)
        }
        let now = rooms()
        for old in before {
            guard let tag = tags.firstIndex(where: { old.contains($0.point) }),
                  let room = now.first(where: { $0.walls == old.walls }) else { continue }
            tags[tag].point = room.label
        }
    }

    private mutating func markOuterWalls() {
        let found = rooms()
        for index in walls.indices { walls[index].isOuter = found.filter { $0.walls.contains(walls[index].id) }.count < 2 }
    }
}
