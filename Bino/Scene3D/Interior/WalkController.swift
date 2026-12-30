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

    private static let speed = 1.7
    private static let glide = 3.2
    private static let tourSpeed = 1.0

    init(_ graph: PlanGraph) {
        map = WalkMap(graph)
        let kinds = map.rooms.map { graph.kind(of: $0, among: map.rooms) }
        let index = kinds.firstIndex(of: .kitchenLiving) ?? kinds.firstIndex(of: .living) ?? kinds.firstIndex(of: .bedroom) ?? 0
        guard map.rooms.indices.contains(index) else { return }
        let room = map.rooms[index]
        // Start in the doorway of the main room, facing the window.
        let start = map.entry(of: room).flatMap { map.isFree($0) ? $0 : nil } ?? room.label
        let window = graph.windows(of: room).first.flatMap { graph.centre(of: $0) } ?? room.label
        let offset = window - start
        pose = WalkPose(position: start, yaw: Float(atan2(offset.x, offset.z)), pitch: -0.12)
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
        tour = false
        pose.yaw += yaw
        pose.pitch = min(max(pose.pitch + pitch, -1.3), 1.2)
    }

    func go(to point: Point, isInstant: Bool) {
        guard map.isFree(point), let route = map.route(from: pose.position, to: point) else { return }
        tour = false
        if isInstant { pose.position = point } else { path = Array(route.dropFirst()) }
    }

    func room(at point: Point) -> PlanRoom? { map.rooms.first { $0.label.distance(to: point) < 0.45 } }

    func startTour() {
        path = Array(map.tour(from: pose.position).dropFirst())
        tour = !path.isEmpty
    }

    func stopTour() { (tour, path) = (false, []) }

    func advance(_ seconds: Double) {
        if length(stick) > 0.05 {
            stopTour()
            let forward = Point(Double(sin(pose.yaw)), Double(cos(pose.yaw))), right = Point(-forward.z, forward.x)
            let offset = (forward * Double(stick.y) + right * Double(stick.x)) * (Self.speed * seconds)
            pose.position = map.move(from: pose.position, by: offset)
            return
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
        pose.pitch += (-0.12 - pose.pitch) * min(1, seconds * 2)
    }
}
