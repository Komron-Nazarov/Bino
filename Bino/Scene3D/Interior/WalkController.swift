import BinoCore
import simd

struct WalkPose: Equatable {
    var position = Point(0, 0)
    // Radians in plan axes; zero looks at the window wall.
    var yaw: Float = 0
    var pitch: Float = 0
    // Vertical angle of view in degrees, wider in small rooms.
    var lens: Float = 84
}

// First-person movement in plan coordinates.
@MainActor
final class WalkController {
    private(set) var pose = WalkPose()
    private(set) var map: WalkMap
    var stick = SIMD2<Float>.zero
    private(set) var isTouring = false
    // Rooms in the order of a visit, the main one first.
    private(set) var rooms: [PlanRoom] = []

    private var views: [Int: WalkPose] = [:]
    private var graph: PlanGraph
    private var items: [PlacedItem]
    private var grid: WalkGrid?
    private var path: [Point] = []
    private var goal: WalkPose? { didSet { if goal == nil { target = nil } } }
    // The room the visitor is walking to.
    private(set) var target: Int?
    private var speed = 0.0
    private var waiting = 0.0
    // Reduced motion: the tour shows one room after another without the walk between them.
    private var isStepping = false

    private static let fast = 2.1
    private static let calm = 1.15
    // How long the tour stands still in a room.
    private static let pause = 2.6

    init(_ graph: PlanGraph, items: [PlacedItem]) {
        (self.graph, self.items) = (graph, items)
        map = WalkMap(graph)
        sortRooms()
        if !rooms.isEmpty { pose = view(of: 0) }
    }

    private func sortRooms() {
        let all = map.rooms, kinds = all.map { graph.kind(of: $0, among: all) }
        let order: [RoomKind] = [.workspace, .meeting, .reception, .officeKitchen, .kitchenLiving, .living, .kitchen, .bedroom, .bathroom, .hall, .stairs, .storage]
        rooms = all.indices.sorted { a, b in
            let (x, y) = (order.firstIndex(of: kinds[a]) ?? order.count, order.firstIndex(of: kinds[b]) ?? order.count)
            return x == y ? all[a].area > all[b].area : x < y
        }.map { all[$0] }
        views = [:]
        grid = nil
    }

    private var finder: RoomView { RoomView(map: map, graph: graph, items: items) }

    private func view(of index: Int) -> WalkPose {
        if let known = views[index] { return known }
        let made = finder.pose(in: rooms[index])
        views[index] = made
        return made
    }

    private func way(to point: Point) -> [Point]? {
        if grid == nil { grid = WalkGrid(map: map, view: finder, bounds: graph.bounds) }
        return grid?.way(from: pose.position, to: point)
    }

    // A doorway belongs to the room the visitor looks into.
    var room: Int? {
        if let index = views.first(where: { $0.value.position.distance(to: pose.position) < 0.05 })?.key { return index }
        return rooms.firstIndex { $0.contains(pose.position) }
    }

    // MARK: Going somewhere

    func visit(_ index: Int, isInstant: Bool) {
        guard rooms.indices.contains(index) else { return }
        go(to: view(of: index), isInstant: isInstant)
        target = goal == nil ? nil : index
    }

    private func go(to goal: WalkPose, isInstant: Bool) {
        guard !isInstant, let way = way(to: goal.position) else {
            (path, self.goal, pose) = ([], nil, goal)
            return
        }
        path = Array(way.dropFirst())
        self.goal = goal
    }

    // Comes in through the window and stops at the first view.
    func enter(isInstant: Bool) {
        guard !isInstant, !rooms.isEmpty, let window = graph.windows(of: rooms[0]).first.flatMap({ graph.centre(of: $0) }) else { return }
        let end = view(of: 0), inwards = Point(window.x, window.z - 0.4)
        pose = WalkPose(position: inwards, yaw: .pi, pitch: -0.1)
        path = way(to: end.position).map { Array($0.dropFirst()) } ?? [end.position]
        goal = end
    }

    // Turns to the surface that is being chosen.
    func show(_ part: FinishPart, isInstant: Bool) {
        let wanted = rooms.firstIndex { room in
            let kind = graph.kind(of: room, among: map.rooms)
            return part.isTile ? kind == .bathroom : kind != .bathroom && kind != .storage
        }
        // Anything but tiles can be judged from the room the visitor is in.
        let isHere = room.map { graph.kind(of: rooms[$0], among: map.rooms) == .bathroom } == part.isTile
        guard let index = isHere ? room : wanted else { return }
        var goal = isHere ? pose : view(of: index)
        switch part {
        case .floor, .tile: goal.pitch = -0.5
        case .ceiling: goal.pitch = 0.42
        default: goal.pitch = -0.15
        }
        isTouring = false
        go(to: goal, isInstant: isInstant)
    }

    // Walls or furniture can move while somebody stands in the flat.
    func replace(_ graph: PlanGraph, items: [PlacedItem]) {
        guard graph != self.graph || items != self.items else { return }
        (self.graph, self.items) = (graph, items)
        map = WalkMap(graph)
        sortRooms()
        (path, goal, isTouring) = ([], nil, false)
        if !map.isFree(pose.position), let room = map.rooms.min(by: { $0.label.distance(to: pose.position) < $1.label.distance(to: pose.position) }) {
            pose.position = room.label
        }
    }

    func look(yaw: Float, pitch: Float) {
        (isTouring, goal) = (false, nil)
        pose.yaw += yaw
        pose.pitch = min(max(pose.pitch + pitch, -1.3), 1.2)
    }

    func go(to point: Point, isInstant: Bool) {
        guard let point = free(near: point) else { return }
        (isTouring, goal) = (false, nil)
        if isInstant { pose.position = point } else { path = way(to: point).map { Array($0.dropFirst()) } ?? [] }
    }

    // A tap on a sofa or close to a wall leads to the free floor in front of it.
    private func free(near point: Point) -> Point? {
        let way = point - pose.position, length = pose.position.distance(to: point), finder = finder
        guard length > 0.05 else { return nil }
        let step = way * (1 / length)
        return stride(from: length, to: 0, by: -0.1).lazy.map { self.pose.position + step * $0 }.first { spot in
            self.map.isFree(spot) && !finder.isTaken(spot) && self.map.isFree(spot + step * 0.4)
        }
    }

    func startTour(isInstant: Bool) {
        guard !rooms.isEmpty else { return }
        (isTouring, waiting, isStepping) = (true, 0, isInstant)
        visit(((room ?? -1) + 1) % rooms.count, isInstant: isInstant)
    }

    func stopTour() { (isTouring, path, goal) = (false, [], nil) }

    // MARK: Every frame

    func advance(_ seconds: Double) {
        if length(stick) > 0.05 {
            stopTour()
            let forward = Point(Double(sin(pose.yaw)), Double(cos(pose.yaw))), right = Point(-forward.z, forward.x)
            pose.position = map.move(from: pose.position, by: (forward * Double(stick.y) + right * Double(stick.x)) * (1.7 * seconds))
            return
        }
        if isTouring, isStepping {
            waiting += seconds
            guard waiting > Self.pause, let here = room else { return }
            waiting = 0
            if here == rooms.count - 1 { isTouring = false }
            return visit((here + 1) % rooms.count, isInstant: true)
        }
        let left = remaining
        // Soft start and stop.
        speed = path.isEmpty ? 0 : min(speed + 2.4 * seconds, isTouring ? Self.calm : Self.fast, max((2 * 1.7 * left).squareRoot(), 0.12))
        walk(speed * seconds)
        if let goal {
            // On the way the eyes follow the path, close to the place they turn to the view.
            if left > 1.5 { turn(to: heading, pitch: -0.12, lens: 84, rate: 2.6, seconds) } else { turn(to: goal.yaw, pitch: goal.pitch, lens: goal.lens, rate: 2.3, seconds) }
            let isThere = path.isEmpty && abs(remainder(goal.yaw - pose.yaw, 2 * .pi)) < 0.004 && abs(goal.pitch - pose.pitch) < 0.004
            if isThere, !isTouring { self.goal = nil }
            guard isTouring, path.isEmpty else { return }
            waiting += seconds
            // A slow look around keeps the picture alive while standing.
            pose.yaw += Float(sin(waiting / Self.pause * 2 * .pi) * 0.05 * seconds)
            if waiting > Self.pause, let here = room {
                waiting = 0
                if here == rooms.count - 1 { isTouring = false }
                visit((here + 1) % rooms.count, isInstant: false)
            }
        }
    }

    private var remaining: Double {
        zip([pose.position] + path, path).reduce(0) { $0 + $1.0.distance(to: $1.1) }
    }

    private func walk(_ length: Double) {
        var left = length
        while left > 0, let next = path.first {
            let distance = pose.position.distance(to: next)
            if distance > left {
                pose.position = pose.position + (next - pose.position) * (left / distance)
                return
            }
            pose.position = next
            path.removeFirst()
            left -= distance
        }
    }

    // Looks a little further along the path than the next step, which keeps the turns soft.
    private var heading: Float {
        var left = 1.1, from = pose.position
        for point in path {
            let distance = from.distance(to: point)
            if distance >= left {
                from = from + (point - from) * (left / distance)
                break
            }
            left -= distance
            from = point
        }
        let offset = from - pose.position
        return pose.position.distance(to: from) > 0.15 ? Float(atan2(offset.x, offset.z)) : pose.yaw
    }

    private func turn(to yaw: Float, pitch: Float, lens: Float, rate: Float, _ seconds: Double) {
        let share = 1 - exp(-Float(seconds) * rate)
        pose.yaw += remainder(yaw - pose.yaw, 2 * .pi) * share
        pose.pitch += (pitch - pose.pitch) * share
        pose.lens += (lens - pose.lens) * share
    }
}
