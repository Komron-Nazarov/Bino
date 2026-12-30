import Foundation

// Flat collision map for the walk: walls with door gaps and a round person.
public struct WalkMap: Sendable {
    public static let radius = 0.25
    public static let eyeHeight = 1.65

    private let solids: [(line: WallSegment, half: Double)]
    private let graph: PlanGraph
    public let rooms: [PlanRoom]

    public init(_ graph: PlanGraph) {
        self.graph = graph
        rooms = graph.rooms()
        solids = graph.walls.flatMap { wall -> [(line: WallSegment, half: Double)] in
            let line = graph.segment(wall)
            var from = 0.0, pieces: [(line: WallSegment, half: Double)] = []
            let doors = graph.openings.filter { $0.wall == wall.id && $0.kind == .door }.sorted { $0.position < $1.position }
            for door in doors {
                let half = door.width / 2 / line.length
                pieces.append((WallSegment(start: line.point(at: from), end: line.point(at: door.position - half)), wall.thickness / 2))
                from = door.position + half
            }
            pieces.append((WallSegment(start: line.point(at: from), end: line.point(at: 1)), wall.thickness / 2))
            return pieces.filter { $0.line.length > 0.01 }
        }
    }

    public func isFree(_ point: Point) -> Bool {
        rooms.contains { $0.contains(point) } && solids.allSatisfy { $0.line.distance(to: point) >= $0.half + Self.radius - 1e-6 }
    }

    // Small steps with sliding, so nobody gets through a wall however long the frame was.
    public func move(from start: Point, by offset: Point) -> Point {
        let distance = Point(0, 0).distance(to: offset)
        let count = max(1, Int((distance / 0.05).rounded(.up)))
        var point = start
        for _ in 0..<count {
            var next = point + offset * (1 / Double(count))
            for _ in 0..<3 {
                for solid in solids {
                    let nearest = solid.line.point(at: min(max(solid.line.position(of: next), 0), 1))
                    let gap = nearest.distance(to: next), wanted = solid.half + Self.radius
                    if gap < wanted, gap > 1e-9 { next = nearest + (next - nearest) * (wanted / gap) }
                }
            }
            guard isFree(next) || !isFree(point) else { return point }
            point = next
        }
        return point
    }

    // Way through the doors between two rooms, as points to walk along.
    public func route(from start: Point, to end: Point) -> [Point]? {
        guard let first = rooms.firstIndex(where: { $0.contains(start) }), let last = rooms.firstIndex(where: { $0.contains(end) })
        else { return nil }
        var previous: [Int: (room: Int, door: PlanOpening)] = [:], queue = [first], seen: Set<Int> = [first]
        while !queue.isEmpty, !seen.contains(last) {
            let room = queue.removeFirst()
            for door in graph.openings where door.kind == .door && rooms[room].walls.contains(door.wall) {
                guard let next = rooms.indices.first(where: { $0 != room && rooms[$0].walls.contains(door.wall) }), !seen.contains(next)
                else { continue }
                seen.insert(next)
                previous[next] = (room, door)
                queue.append(next)
            }
        }
        guard seen.contains(last) else { return nil }
        var points = [end], room = last
        while let step = previous[room] {
            points += [approach(step.door, in: rooms[room]), approach(step.door, in: rooms[step.room])]
            room = step.room
        }
        return [start] + points.reversed()
    }

    // Just inside the first door of a room.
    public func entry(of room: PlanRoom) -> Point? {
        graph.doors(of: room).first.map { approach($0, in: room) }
    }

    // One walk through every room that can be reached, for the cinema mode.
    public func tour(from start: Point) -> [Point] {
        var points = [start], left = rooms.map(\.label)
        while let here = points.last {
            let ways = left.compactMap { goal in route(from: here, to: goal).map { (goal, $0) } }
            guard let next = ways.min(by: { $0.1.count < $1.1.count }) else { break }
            left.removeAll { $0 == next.0 }
            points += next.1.dropFirst()
        }
        return points
    }

    private func approach(_ door: PlanOpening, in room: PlanRoom) -> Point {
        let wall = graph.wall(door.wall)!, line = graph.segment(wall), centre = line.point(at: door.position)
        let normal = Point(-line.direction.z, line.direction.x) * (wall.thickness / 2 + Self.radius + 0.05)
        return room.contains(centre + normal) ? centre + normal : centre - normal
    }
}
