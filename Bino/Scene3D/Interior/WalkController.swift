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
    private var sight: WalkSight?
    private var path: [Point] = []
    // Doors that open on this walk, with the one the last walk ended at.
    private var opening: [Point] = []
    // Of these, the ones whose leaf would stand across the way: they swing to the other side.
    private var turned: [Point] = []
    private var isSteered = false
    private var goal: WalkPose? { didSet { if goal == nil { target = nil } } }
    // The room the visitor is walking to.
    private(set) var target: Int?
    // Where the eyes look on the way, one direction for every stretch of the path.
    private var gaze: [Float] = []
    private var travelled = 0.0
    private var speed = 0.0
    private var waiting = 0.0
    // Reduced motion: the tour shows one room after another without the walk between them.
    private var isStepping = false

    private static let fast = 2.1
    private static let calm = 1.15
    // Early enough for a leaf to be out of the way before it fills the picture.
    private static let ahead = 2.6
    // Radians a second.
    private static let turning = 2.4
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
        sight = nil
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
        guard let grid, let plain = grid.way(from: pose.position, to: point) else { return nil }
        let gates = doorways(on: plain)
        let doors = graph.openings.filter { $0.kind == .door }.compactMap { graph.centre(of: $0) }
        let here = doors.filter { $0.distance(to: pose.position) < 0.5 }, there = doors.filter { $0.distance(to: point) < 0.5 }
        opening = opening.suffix(1).filter { $0.distance(to: pose.position) < 1 } + here + gates.map { middle(of: $0) } + there
        isSteered = false
        // A leaf next to the visitor stays as it is.
        turned = turned.filter { here.contains($0) }
        let kept = turned
        let sight = sightLines, leaves = opening.flatMap { sight.leaves(at: $0) }
        guard !gates.isEmpty else { return plain }
        // Straight through the middle of every opening, with a free way between them.
        var result = [pose.position]
        for gate in gates {
            guard let part = grid.way(from: result[result.count - 1], to: gate.from, around: leaves) else { return plain }
            result += part.dropFirst() + [gate.to]
        }
        guard let rest = grid.way(from: result[result.count - 1], to: point, around: leaves) else { return plain }
        let whole = result + rest.dropFirst(), steps = zip(whole, whole.dropFirst()).map { WallSegment(start: $0, end: $1) }
        func isCrossed(_ leaf: WallSegment) -> Bool {
            steps.contains { $0.intersection(with: leaf) != nil || $0.distance(to: leaf.end) < 0.2 || leaf.distance(to: $0.end) < 0.2 }
        }
        turned = kept + opening.filter { door in !here.contains(door) }.filter { door in
            sight.leaves(at: door).contains { isCrossed($0) && !isCrossed(WalkSight.mirrored($0, door: door)) }
        }
        return whole
    }

    private func middle(of gate: (from: Point, to: Point)) -> Point {
        let doors = graph.openings.filter { $0.kind == .door }.compactMap { graph.centre(of: $0) }
        return doors.min { WallSegment(start: gate.from, end: gate.to).distance(to: $0) < WallSegment(start: gate.from, end: gate.to).distance(to: $1) } ?? gate.from
    }

    private var sightLines: WalkSight {
        if let sight { return sight }
        let made = WalkSight(graph)
        sight = made
        return made
    }

    // On a chosen way only its own doors open; whoever steers finds every door near by open.
    func isDoorOpen(_ centre: Point) -> Bool {
        let distance = centre.distance(to: pose.position)
        return distance < 0.5 && path.isEmpty || (isSteered ? distance < 1.25 : distance < Self.ahead && opening.contains { $0.distance(to: centre) < 0.01 })
    }

    // 1 is open, -1 is open to the other side.
    func swing(_ centre: Point) -> Float {
        guard isDoorOpen(centre) else { return 0 }
        return !isSteered && turned.contains { $0.distance(to: centre) < 0.01 } ? -1 : 1
    }

    private func doorways(on way: [Point]) -> [(from: Point, to: Point)] {
        let doors = graph.openings.compactMap { door -> (line: WallSegment, centre: Point, normal: Point)? in
            guard door.kind == .door, let wall = graph.wall(door.wall) else { return nil }
            let line = graph.segment(wall), centre = line.point(at: door.position), half = line.direction * (door.width / 2)
            return (WallSegment(start: centre - half, end: centre + half), centre, Point(-line.direction.z, line.direction.x))
        }
        return zip(way, way.dropFirst()).flatMap { a, b in
            doors.filter { $0.line.intersection(with: WallSegment(start: a, end: b)) != nil }
                .sorted { $0.centre.distance(to: a) < $1.centre.distance(to: a) }
                .map { door in
                    let isAlong = (b.x - a.x) * door.normal.x + (b.z - a.z) * door.normal.z > 0, ahead = door.normal * (isAlong ? 1 : -1)
                    return (side(of: door.centre, ahead * -1, end: way[0]), side(of: door.centre, ahead, end: way[way.count - 1]))
                }
        }
    }

    // As far from the door as its leaf is wide, or as far as the furniture lets.
    private func side(of door: Point, _ out: Point, end: Point) -> Point {
        let along = (end - door).x * out.x + (end - door).z * out.z
        if end.distance(to: door) < 0.95, along > 0 { return end }
        return [0.95, 0.8, 0.65, 0.5].lazy.map { door + out * $0 }.first { self.map.isFree($0) && !self.finder.isTaken($0, gap: 0.16) } ?? door + out * 0.4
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
        planGaze()
    }

    // Comes in through the window and stops at the first view.
    func enter(isInstant: Bool) {
        guard !isInstant, !rooms.isEmpty, let window = graph.windows(of: rooms[0]).first.flatMap({ graph.centre(of: $0) }) else { return }
        let end = view(of: 0), inwards = Point(window.x, window.z - 0.4)
        pose = WalkPose(position: inwards, yaw: .pi, pitch: -0.1)
        path = way(to: end.position).map { Array($0.dropFirst()) } ?? [end.position]
        goal = end
        planGaze()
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
            isSteered = true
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
        if goal != nil, !gaze.isEmpty { return follow(left, seconds) }
        // Soft start and stop.
        speed = path.isEmpty ? 0 : min(speed + 2.4 * seconds, isTouring ? Self.calm : Self.fast, max((2 * 1.7 * left).squareRoot(), 0.12))
        walk(speed * seconds)
    }

    private func follow(_ left: Double, _ seconds: Double) {
        guard let goal else { return }
        // Slower where the eyes have to turn a lot.
        let index = Int(travelled / GazePlan.step), bend = Double(abs(look(at: index + 2) - look(at: index))) / (2 * GazePlan.step)
        let limit = bend > 0.01 ? max(Self.turning / bend, 0.3) : Self.fast
        speed = min(speed + 2.4 * seconds, isTouring ? Self.calm : Self.fast, limit, path.isEmpty ? 1.2 : max((2 * 1.7 * left).squareRoot(), 0.12))
        walk(speed * seconds)
        travelled += speed * seconds
        let isNear = left < 1.5, spot = (travelled + speed * 0.1) / GazePlan.step, first = Int(spot)
        let yaw = look(at: first) + (look(at: first + 1) - look(at: first)) * Float(spot - Double(first))
        turn(to: first + 1 < gaze.count ? yaw : goal.yaw, rate: 9, seconds)
        let share = 1 - exp(-Float(seconds) * 2.4)
        pose.pitch += ((isNear ? goal.pitch : -0.12) - pose.pitch) * share
        pose.lens += ((isNear ? goal.lens : 84) - pose.lens) * share
        guard path.isEmpty, first + 1 >= gaze.count else { return }
        if !isTouring, abs(remainder(goal.yaw - pose.yaw, 2 * .pi)) < 0.004, abs(goal.pitch - pose.pitch) < 0.004 { self.goal = nil }
        guard isTouring else { return }
        waiting += seconds
        // A slow look around keeps the picture alive while standing.
        pose.yaw += Float(sin(waiting / Self.pause * 2 * .pi) * 0.05 * seconds)
        if waiting > Self.pause, let here = room {
            waiting = 0
            if here == rooms.count - 1 { isTouring = false }
            visit((here + 1) % rooms.count, isInstant: false)
        }
    }

    private func look(at index: Int) -> Float { gaze[min(max(index, 0), gaze.count - 1)] }

    private func planGaze() {
        guard let goal else { return }
        let sight = sightLines
        gaze = GazePlan(sight: sight, leaves: sight.leaves.filter { leaf in opening.contains { $0.distance(to: leaf.door) < 0.01 } }.map { leaf in
            (leaf.door, turned.contains { $0.distance(to: leaf.door) < 0.01 } ? WalkSight.mirrored(leaf.line, door: leaf.door) : leaf.line)
        })
            .yaws(along: [pose.position] + path, from: pose.yaw, to: goal.yaw)
        travelled = 0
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

    private func turn(to yaw: Float, rate: Float, _ seconds: Double) {
        pose.yaw += remainder(yaw - pose.yaw, 2 * .pi) * (1 - exp(-Float(seconds) * rate))
    }
}
