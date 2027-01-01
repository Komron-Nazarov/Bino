import BinoCore
import simd

struct DoorLeaf {
    let hinge: Point
    let tip: Point
    // Radians from closed to open.
    let turn: Double
}

extension PlanGraph {
    // Small rooms keep their floor free: the leaf swings out of them.
    func leaf(_ door: PlanOpening, among rooms: [PlanRoom]) -> DoorLeaf? {
        guard let wall = wall(door.wall), let centre = centre(of: door) else { return nil }
        let line = segment(wall), hinge = centre - line.direction * (door.width / 2 - 0.015), width = door.width - 0.03
        func tip(_ turn: Double, _ length: Double) -> Point {
            let angle = line.rotation * .pi / 180 + turn
            return hinge + Point(cos(angle), -sin(angle)) * length
        }
        let side = tip(1.48, width * 0.6) - hinge
        let into = rooms.first { $0.contains(hinge + side) }, other = rooms.first { $0.contains(hinge - side) }
        let turn = into.map(\.area) ?? 0 < other.map(\.area) ?? 0 ? -1.48 : 1.48
        return DoorLeaf(hinge: hinge, tip: tip(turn, width), turn: turn)
    }
}

// Finds the best place in a room for a tall phone screen: much furniture, the window and some depth in one look.
struct RoomView {
    let map: WalkMap
    let graph: PlanGraph
    let items: [PlacedItem]

    func pose(in room: PlanRoom) -> WalkPose {
        let x = room.corners.map(\.x), z = room.corners.map(\.z)
        let mine = items.filter { room.contains($0.position) }, windows = graph.windows(of: room).compactMap { graph.centre(of: $0) }
        // Doors swing open next to a visitor and would fill the picture.
        let doors = graph.openings.filter { $0.kind != .window }.compactMap { graph.centre(of: $0) }
        let rooms = graph.rooms(), leaves = graph.openings.filter { $0.kind == .door }.compactMap { graph.leaf($0, among: rooms) }
        var best = WalkPose(position: room.label, yaw: 0, pitch: Self.pitch), top = -Double.infinity
        let isSmall = room.area < 7
        var spots: [(place: Point, inward: Point)] = []
        if isSmall {
            // A small room is seen best from its doorway.
            for door in graph.openings where door.kind == .door {
                guard let wall = graph.wall(door.wall), let centre = graph.centre(of: door) else { continue }
                let line = graph.segment(wall), side = Point(-line.direction.z, line.direction.x)
                spots += [side, side * -1].filter { room.contains(centre + $0 * 0.3) }.map { (centre + $0 * 0.12, $0) }
            }
        }
        for (spot, inward) in spots {
            for step in 0..<72 {
                let yaw = Double(step) / 72 * 2 * .pi
                // Looking along the wall would show the door frame.
                guard sin(yaw) * inward.x + cos(yaw) * inward.z > 0.72 else { continue }
                let score = score(spot, yaw, room, mine, windows) - hidden(spot, yaw, leaves) + 4
                if score > top { (top, best) = (score, WalkPose(position: spot, yaw: Float(yaw), pitch: -0.2, lens: 100)) }
            }
        }
        for px in stride(from: x.min() ?? 0, through: x.max() ?? 0, by: 0.2) {
            for pz in stride(from: z.min() ?? 0, through: z.max() ?? 0, by: 0.2) {
                let spot = Point(px, pz)
                guard room.contains(spot), map.isFree(spot), !isTaken(spot) else { continue }
                let near = doors.map { max(0, (room.area > 10 ? 0.8 : 1.3) - $0.distance(to: spot)) * 6 }.max() ?? 0
                for step in 0..<36 {
                    let yaw = Double(step) / 36 * 2 * .pi, score = score(spot, yaw, room, mine, windows) - near - hidden(spot, yaw, leaves)
                    if score > top { (top, best) = (score, WalkPose(position: spot, yaw: Float(yaw), pitch: Self.pitch, lens: isSmall ? 100 : 84)) }
                }
            }
        }
        return best
    }

    private static let pitch: Float = -0.15
    // Half of the width of the picture on a phone.
    private static let half = 0.39

    private static func weight(_ kind: FurnitureKind) -> Double {
        switch kind {
        case .doubleBed: 4
        case .sofa, .cornerSofa: 3.4
        case .kitchenIsland, .kitchenRun: 2.6
        case .sink: 3.4
        case .bathtub, .shower: 2
        case .diningTable, .roundTable: 1.8
        case .coffeeTable, .armchair, .tvStand, .singleBed, .desk, .coatRack: 1.4
        case .washer: -1.5
        case .toilet, .rug: 0.3
        default: 0.8
        }
    }

    private func score(_ spot: Point, _ yaw: Double, _ room: PlanRoom, _ mine: [PlacedItem], _ windows: [Point]) -> Double {
        func turn(_ point: Point) -> Double { abs(remainder(atan2(point.x - spot.x, point.z - spot.z) - yaw, 2 * .pi)) }
        var sum = 0.0
        for item in mine {
            let away = spot.distance(to: item.position), off = turn(item.position)
            let isTall = item.kind.size.height > 1.3
            if isTall, away < 1.3, off < 0.7 { sum -= 2 }
            // Furniture right under the nose spoils the picture.
            if !item.kind.isFlat, off < 0.9 { sum -= max(0, reach(item) + (item.kind == .kitchenIsland ? 1.3 : 0.75) - away) * 5 }
            guard off < Self.half * 1.25 else { continue }
            let centred = 1 - 0.6 * off / (Self.half * 1.25)
            sum += Self.weight(item.kind) * centred * min(away / 2.8, 1) * (item.kind.isFlat || isFacing(item, spot) ? 1 : 0.55)
        }
        for window in windows where turn(window) < Self.half * 1.2 { sum += 2.2 * min(spot.distance(to: window) / 2, 1) }
        // Depth of the room along the look.
        var depth = 0.0
        while depth < 6, room.contains(spot + Point(sin(yaw), cos(yaw)) * depth) { depth += 0.2 }
        return sum + min(depth, 5) * 0.75
    }

    // Share of the picture behind open doors that stand close.
    private func hidden(_ spot: Point, _ yaw: Double, _ leaves: [DoorLeaf]) -> Double {
        var count = 0.0
        for step in -4...4 {
            let angle = yaw + Double(step) / 4 * Self.half * 1.15, way = Point(sin(angle), cos(angle))
            let isHit = leaves.contains { leaf in
                let edge = leaf.tip - leaf.hinge, from = leaf.hinge - spot, cross = way.x * edge.z - way.z * edge.x
                guard abs(cross) > 1e-6 else { return false }
                let away = (from.x * edge.z - from.z * edge.x) / cross, share = (from.x * way.z - from.z * way.x) / cross
                return away > 0 && away < 2.2 && share > -0.05 && share < 1.05
            }
            if isHit { count += 1 }
        }
        return count / 9 * 14
    }

    private func reach(_ item: PlacedItem) -> Double { max(item.kind.size.width, item.kind.size.depth) / 2 }

    private func isFacing(_ item: PlacedItem, _ spot: Point) -> Bool {
        let angle = item.rotation * .pi / 180, way = spot - item.position
        return way.x * sin(angle) + way.z * cos(angle) > 0
    }

    // Standing inside or right against a piece of furniture.
    func isTaken(_ spot: Point, gap: Double? = nil) -> Bool {
        items.contains { item in
            guard item.kind != .rug else { return false }
            let angle = item.rotation * .pi / 180, offset = spot - item.position
            let x = abs(offset.x * cos(angle) - offset.z * sin(angle)), z = abs(offset.x * sin(angle) + offset.z * cos(angle))
            let gap = gap ?? (item.kind.size.height > 1.3 ? 0.42 : 0.25)
            return x < item.kind.size.width / 2 + gap && z < item.kind.size.depth / 2 + gap
        }
    }
}

// Ways around furniture and through doors on a fine grid.
struct WalkGrid {
    private static let step = 0.12
    private let origin: Point
    private let columns: Int
    private let rows: Int
    private var isOpen: [Bool] = []

    init(map: WalkMap, view: RoomView, bounds: (min: Point, max: Point)) {
        origin = bounds.min
        columns = Int((bounds.max.x - bounds.min.x) / Self.step) + 1
        rows = Int((bounds.max.z - bounds.min.z) / Self.step) + 1
        for row in 0..<rows {
            for column in 0..<columns {
                let point = Point(origin.x + Double(column) * Self.step, origin.z + Double(row) * Self.step)
                isOpen.append(map.isFree(point) && !view.isTaken(point, gap: 0.16))
            }
        }
    }

    private func cell(_ point: Point) -> Int {
        let column = min(max(Int(((point.x - origin.x) / Self.step).rounded()), 0), columns - 1), row = min(max(Int(((point.z - origin.z) / Self.step).rounded()), 0), rows - 1)
        return row * columns + column
    }

    private func point(_ cell: Int) -> Point { Point(origin.x + Double(cell % columns) * Self.step, origin.z + Double(cell / columns) * Self.step) }

    private func nearest(_ target: Point) -> Int? {
        isOpen.indices.lazy.filter { isOpen[$0] }.min { point($0).distance(to: target) < point($1).distance(to: target) }
    }

    // Spreads out from the goal and walks down the distances.
    func way(from start: Point, to end: Point, around leaves: [WallSegment] = []) -> [Point]? {
        guard let first = nearest(start), let last = nearest(end) else { return nil }
        var cost = [Double](repeating: .infinity, count: isOpen.count), buckets: [Int: [Int]] = [0: [last]], level = 0
        cost[last] = 0
        // Passing an open leaf closely is possible but dear.
        let tight = Set(leaves.isEmpty ? [] : isOpen.indices.filter { cell in isOpen[cell] && leaves.contains { $0.distance(to: point(cell)) < 0.3 } })
        func price(_ cell: Int, _ length: Double) -> Double { tight.contains(cell) ? length * 6 : length }
        while level < 4_000, !buckets.isEmpty, cost[first] == .infinity {
            for here in buckets.removeValue(forKey: level) ?? [] {
                for (next, length) in neighbours(here) where cost[here] + price(here, length) < cost[next] - 1e-9 {
                    cost[next] = cost[here] + price(here, length)
                    buckets[Int(cost[next] * 2), default: []].append(next)
                }
            }
            if buckets[level] == nil { level += 1 }
        }
        guard cost[first] < .infinity else { return nil }
        var cells = [first]
        while let here = cells.last, here != last {
            guard let next = neighbours(here).min(by: { cost[$0.0] + price($0.0, $0.1) < cost[$1.0] + price($1.0, $1.1) })?.0, cost[next] < cost[here] else { return nil }
            cells.append(next)
        }
        // Straight stretches wherever nothing is in the way.
        var points = [start], index = 0
        while index < cells.count - 1 {
            var far = cells.count - 1
            while far > index + 1, !isClear(points[points.count - 1], point(cells[far]), tight) { far -= 1 }
            index = far
            points.append(point(cells[far]))
        }
        points[points.count - 1] = points.count > 1 ? end : points[points.count - 1]
        return points
    }

    private func neighbours(_ cell: Int) -> [(Int, Double)] {
        let (column, row) = (cell % columns, cell / columns)
        var result: [(Int, Double)] = []
        for dz in -1...1 {
            for dx in -1...1 where dx != 0 || dz != 0 {
                let (x, z) = (column + dx, row + dz)
                guard x >= 0, z >= 0, x < columns, z < rows, isOpen[z * columns + x], isOpen[row * columns + x], isOpen[z * columns + column] else { continue }
                result.append((z * columns + x, dx == 0 || dz == 0 ? 1 : 1.414))
            }
        }
        return result
    }

    private func isClear(_ a: Point, _ b: Point, _ tight: Set<Int>) -> Bool {
        let count = max(1, Int(a.distance(to: b) / 0.06))
        return (0...count).allSatisfy {
            let here = cell(a + (b - a) * (Double($0) / Double(count)))
            return isOpen[here] && !tight.contains(here)
        }
    }
}

// What stands close to the eyes: faces of walls with their openings left out, and door leaves swung open.
struct WalkSight {
    private var walls: [WallSegment] = []
    private(set) var leaves: [(door: Point, line: WallSegment)] = []
    private static let near = 0.85

    init(_ graph: PlanGraph) {
        let rooms = graph.rooms()
        for wall in graph.walls {
            let line = graph.segment(wall), out = Point(-line.direction.z, line.direction.x) * (wall.thickness / 2)
            var start = 0.0
            func add(to end: Double) {
                guard end > start else { return }
                for side in [out, out * -1] { walls.append(WallSegment(start: line.point(at: start) + side, end: line.point(at: end) + side)) }
            }
            for door in graph.openings.filter({ $0.wall == wall.id && $0.kind != .window }).sorted(by: { $0.position < $1.position }) {
                let half = door.width / 2 / line.length
                add(to: door.position - half)
                start = door.position + half
            }
            add(to: 1)
        }
        for door in graph.openings where door.kind == .door {
            guard let centre = graph.centre(of: door), let leaf = graph.leaf(door, among: rooms) else { continue }
            leaves.append((centre, WallSegment(start: leaf.hinge, end: leaf.tip)))
        }
    }

    static func mirrored(_ leaf: WallSegment, door: Point) -> WallSegment {
        let axis = (door - leaf.start) * (1 / door.distance(to: leaf.start)), way = leaf.end - leaf.start
        return WallSegment(start: leaf.start, end: leaf.start + axis * (2 * (way.x * axis.x + way.z * axis.z)) - way)
    }

    func leaves(at door: Point) -> [WallSegment] { leaves.filter { $0.door.distance(to: door) < 0.01 }.map(\.line) }

    func lines(near eye: Point, leaves: [(door: Point, line: WallSegment)]) -> [WallSegment] {
        (walls + leaves.filter { $0.door.distance(to: eye) < 1.25 }.map(\.line)).filter { $0.distance(to: eye) < Self.near }
    }

    // Share of the picture's width with something right in front of the eyes.
    static func cover(from eye: Point, yaw: Float, lines: [WallSegment]) -> Float {
        guard !lines.isEmpty else { return 0 }
        let rays = 3, half = 0.4
        let count = (-rays...rays).count { ray in
            let angle = Double(yaw) + half * Double(ray) / Double(rays), look = WallSegment(start: eye, end: eye + Point(sin(angle), cos(angle)) * near)
            return lines.contains { $0.intersection(with: look) != nil }
        }
        return Float(count) / Float(2 * rays + 1)
    }
}

// Chooses where to look along a path: ahead and softly, never at a jamb or an open leaf right next to the eyes.
struct GazePlan {
    static let step = 0.1
    let sight: WalkSight
    let leaves: [(door: Point, line: WallSegment)]

    private static let count = 72, reach = 4, rest = 12
    private static let bin = 2 * Float.pi / Float(count)

    func yaws(along path: [Point], from start: Float, to end: Float) -> [Float] {
        let length = zip(path, path.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }, steps = Int(length / Self.step)
        // After the last step the eyes may still turn on the spot.
        let spots = (0...steps + Self.rest).map { point(on: path, at: min(Double($0) * Self.step, length)) }
        let count = Self.count
        func cost(_ index: Int) -> [Float] {
            let eye = spots[index], left = length - Double(index) * Self.step, ahead = point(on: path, at: min(Double(index) * Self.step + 1.1, length)) - eye
            let wanted = left < 1.5 ? end : Float(atan2(ahead.x, ahead.z)), lines = sight.lines(near: eye, leaves: leaves)
            return (0..<count).map { bin in
                let yaw = start + Float(bin) * Self.bin, off = remainder(wanted - yaw, 2 * .pi), cover = WalkSight.cover(from: eye, yaw: yaw, lines: lines)
                return 0.15 * off * off + (cover > 0.5 ? 6 * cover : cover * 0.5)
            }
        }
        var total = [Float](repeating: .infinity, count: count), moves: [[Int]] = []
        total[0] = 0
        for index in 1..<spots.count {
            let price = cost(index)
            var next = [Float](repeating: .infinity, count: count), from = [Int](repeating: 0, count: count)
            for bin in 0..<count {
                for move in -Self.reach...Self.reach {
                    let sum = total[(bin - move + count) % count] + 3 * Float(move * move) * Self.bin * Self.bin
                    if sum < next[bin] { (next[bin], from[bin]) = (sum, move) }
                }
                next[bin] += price[bin]
            }
            total = next
            moves.append(from)
        }
        func miss(_ bin: Int) -> Float { abs(remainder(end - start - Float(bin) * Self.bin, 2 * .pi)) }
        var bin = (0..<count).min { total[$0] + miss($0) * 8 < total[$1] + miss($1) * 8 } ?? 0, turns: [Int] = []
        for from in moves.reversed() {
            turns.append(from[bin])
            bin = (bin - from[bin] + count) % count
        }
        var yaws = [start]
        for turn in turns.reversed() { yaws.append(yaws[yaws.count - 1] + Float(turn) * Self.bin) }
        return yaws.indices.map { index in
            let near = yaws[max(index - 1, 0)...min(index + 1, yaws.count - 1)]
            return near.reduce(0, +) / Float(near.count)
        }
    }

    private func point(on path: [Point], at distance: Double) -> Point {
        var left = distance
        for (a, b) in zip(path, path.dropFirst()) {
            let length = a.distance(to: b)
            if left <= length, length > 0 { return a + (b - a) * (left / length) }
            left -= length
        }
        return path[path.count - 1]
    }
}
