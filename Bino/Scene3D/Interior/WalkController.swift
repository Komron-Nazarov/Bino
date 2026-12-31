import BinoCore
import simd

struct WalkPose: Equatable {
    var position = Point(0, 0)
    // Radians in plan axes; zero looks at the window wall.
    var yaw: Float = 0
    var pitch: Float = 0
}

// First-person movement in plan coordinates.
@MainActor
final class WalkController {
    private(set) var pose = WalkPose()
    private(set) var map: WalkMap
    var stick = SIMD2<Float>.zero
    var isTouring: Bool { tour }

    private var path: [Point] = []
    private var tour = false
    private let items: [PlacedItem]
    private let highlight: Point?
    private var glance: (yaw: Float, pitch: Float)?

    private static let speed = 1.7
    private static let glide = 3.2
    private static let tourSpeed = 1.0

    init(_ graph: PlanGraph, items: [PlacedItem], highlight: Point?) {
        (self.items, self.highlight) = (items, highlight)
        map = WalkMap(graph)
        let kinds = map.rooms.map { graph.kind(of: $0, among: map.rooms) }
        let index = kinds.firstIndex(of: .kitchenLiving) ?? kinds.firstIndex(of: .living) ?? kinds.firstIndex(of: .bedroom) ?? 0
        guard map.rooms.indices.contains(index) else { return }
        let room = map.rooms[index]
        pose = opening(of: room, graph)
    }

    // The free corner farthest from the window, looking across the room.
    private func opening(of room: PlanRoom, _ graph: PlanGraph) -> WalkPose {
        let window = graph.windows(of: room).first.flatMap { graph.centre(of: $0) } ?? map.entry(of: room) ?? room.label
        let spots = room.corners.compactMap { corner -> Point? in
            let offset = room.label - corner, size = max(offset.distance(to: Point(0, 0)), 0.1)
            return stride(from: 0.5, through: min(2, size), by: 0.15).lazy.map { corner + offset * ($0 / size) }.first { self.map.isFree($0) && !self.isTaken($0) }
        }
        let farthest = spots.map { $0.distance(to: window) }.max() ?? 0
        let good = spots.filter { $0.distance(to: window) > farthest * 0.75 }
        // The kitchen stays behind the visitor.
        let kitchen = items.first { $0.kind == .kitchenRun && room.contains($0.position) }?.position
        let start = good.min { a, b in
            kitchen.map { a.distance(to: $0) < b.distance(to: $0) } ?? (a.distance(to: window) > b.distance(to: window))
        } ?? room.label
        // Window and slats share the picture when the room allows it.
        let accent = highlight.flatMap { room.contains($0 + (room.label - $0) * 0.1) ? $0 : nil } ?? room.label
        let offset = window + (accent - window) * 0.4 - start
        return WalkPose(position: start, yaw: Float(atan2(offset.x, offset.z)), pitch: -0.13)
    }

    // Standing inside or right against a piece of furniture.
    private func isTaken(_ spot: Point) -> Bool {
        items.contains { item in
            guard item.kind != .rug else { return false }
            let angle = item.rotation * .pi / 180, offset = spot - item.position
            let x = abs(offset.x * cos(angle) - offset.z * sin(angle)), z = abs(offset.x * sin(angle) + offset.z * cos(angle))
            let gap = item.kind.size.height > 1.3 ? 0.5 : 0.25
            return x < item.kind.size.width / 2 + gap && z < item.kind.size.depth / 2 + gap
        }
    }

    // Turns to the surface that is being chosen.
    func show(_ part: FinishPart, in graph: PlanGraph, isInstant: Bool) {
        let kinds = map.rooms.map { graph.kind(of: $0, among: map.rooms) }
        let main = kinds.firstIndex(of: .kitchenLiving) ?? kinds.firstIndex(of: .living) ?? kinds.firstIndex(of: .bedroom)
        guard let index = part == .tile ? kinds.firstIndex(of: .bathroom) : main else { return }
        let room = map.rooms[index]
        var goal = opening(of: room, graph)
        let middle = room.label - goal.position
        switch part {
        case .floor: (goal.yaw, goal.pitch) = (Float(atan2(middle.x, middle.z)), -0.62)
        case .walls: goal.pitch = -0.02
        case .ceiling: (goal.yaw, goal.pitch) = (Float(atan2(middle.x, middle.z)), 0.45)
        case .tile: (goal.yaw, goal.pitch) = (Float(atan2(middle.x, middle.z)), -0.3)
        }
        stopTour()
        guard !isInstant, let route = map.route(from: pose.position, to: goal.position) else { return pose = goal }
        path = Array(route.dropFirst())
        glance = (goal.yaw, goal.pitch)
    }

    // Walls can move while somebody stands in the flat.
    func replace(_ graph: PlanGraph) {
        map = WalkMap(graph)
        path = []
        tour = false
        if !map.isFree(pose.position), let room = map.rooms.min(by: { $0.label.distance(to: pose.position) < $1.label.distance(to: pose.position) }) {
            pose.position = room.label
        }
    }

    func look(yaw: Float, pitch: Float) {
        (tour, glance) = (false, nil)
        pose.yaw += yaw
        pose.pitch = min(max(pose.pitch + pitch, -1.3), 1.2)
    }

    func go(to point: Point, isInstant: Bool) {
        guard let point = free(near: point), let route = map.route(from: pose.position, to: point) else { return }
        (tour, glance) = (false, nil)
        if isInstant { pose.position = point } else { path = Array(route.dropFirst()) }
    }

    // A tap on a sofa or close to a wall leads to the free floor in front of it.
    private func free(near point: Point) -> Point? {
        let way = point - pose.position, length = pose.position.distance(to: point)
        guard length > 0.05 else { return nil }
        let step = way * (1 / length)
        return stride(from: length, to: 0, by: -0.1).lazy.map { self.pose.position + step * $0 }.first { spot in
            self.map.isFree(spot) && !self.isTaken(spot) && self.map.isFree(spot + step * 0.5)
        }
    }

    func startTour() {
        glance = nil
        path = Array(map.tour(from: pose.position).dropFirst())
        tour = !path.isEmpty
    }

    func stopTour() { (tour, path, glance) = (false, [], nil) }

    func advance(_ seconds: Double) {
        if length(stick) > 0.05 {
            stopTour()
            let forward = Point(Double(sin(pose.yaw)), Double(cos(pose.yaw))), right = Point(-forward.z, forward.x)
            let offset = (forward * Double(stick.y) + right * Double(stick.x)) * (Self.speed * seconds)
            pose.position = map.move(from: pose.position, by: offset)
            return
        }
        if let glance {
            let share = 1 - exp(-Float(seconds) * 3.2), left = remainder(glance.yaw - pose.yaw, 2 * .pi)
            pose.yaw += left * share
            pose.pitch += (glance.pitch - pose.pitch) * share
            if path.isEmpty, abs(left) < 0.004, abs(glance.pitch - pose.pitch) < 0.004 { self.glance = nil }
        }
        guard let next = path.first else { return tour = false }
        let distance = pose.position.distance(to: next), step = (tour ? Self.tourSpeed : Self.glide) * seconds
        if tour { turn(towards: aim, seconds: Float(seconds)) }
        if distance <= step {
            pose.position = next
            path.removeFirst()
        } else {
            pose.position = pose.position + (next - pose.position) * (step / distance)
        }
    }

    // Looks a little further along the path than the next step, which keeps the turns soft.
    private var aim: Point {
        var left = 1.4, from = pose.position
        for point in path {
            let distance = from.distance(to: point)
            if distance >= left { return from + (point - from) * (left / distance) }
            left -= distance
            from = point
        }
        return from
    }

    private func turn(towards point: Point, seconds: Float) {
        let offset = point - pose.position
        guard pose.position.distance(to: point) > 0.2 else { return }
        let difference = remainder(Float(atan2(offset.x, offset.z)) - pose.yaw, 2 * .pi)
        pose.yaw += difference * min(1, seconds * 2.2)
        pose.pitch += (-0.2 - pose.pitch) * min(1, seconds * 2)
    }
}
