public enum LayoutIssue: Equatable, Hashable, Sendable {
    case flatTooSmall(area: Double, minimum: Double)
    case roomTooSmall(level: Int, room: Int, area: Double, minimum: Double)
    case kitchenZoneTooSmall(level: Int, room: Int, area: Double, minimum: Double)
    case ceilingTooLow(height: Double, minimum: Double)
    case noWindow(level: Int, room: Int)
    case windowTooSmall(level: Int, room: Int)
    case windowTooLarge(level: Int, room: Int)
    case unreachable(level: Int, room: Int)
    case doorWithoutWall(level: Int, door: Int)
    case roomsOverlap(level: Int, first: Int, second: Int)
    case bathroomAboveRoom(level: Int, room: Int)

    public var room: Int? {
        switch self {
        case .flatTooSmall, .ceilingTooLow, .doorWithoutWall: nil
        case .roomTooSmall(_, let room, _, _), .kitchenZoneTooSmall(_, let room, _, _), .noWindow(_, let room),
             .windowTooSmall(_, let room), .windowTooLarge(_, let room), .unreachable(_, let room),
             .bathroomAboveRoom(_, let room): room
        case .roomsOverlap(_, let first, _): first
        }
    }
}

public struct LayoutValidator: Sendable {
    public static let doorClearance = 0.8
    private static let tolerance = 1e-6
    public let rules: LayoutRules

    public init(rules: LayoutRules = .standard) { self.rules = rules }

    public func issues(in layout: Layout) -> [LayoutIssue] {
        var result: [LayoutIssue] = []
        let minimum = rules.minFlatArea(rooms: layout.roomCount)
        if layout.area < minimum - Self.tolerance { result.append(.flatTooSmall(area: layout.area, minimum: minimum)) }
        if layout.ceiling < rules.minCeiling - Self.tolerance {
            result.append(.ceilingTooLow(height: layout.ceiling, minimum: rules.minCeiling))
        }
        for (index, level) in layout.levels.enumerated() {
            result += roomIssues(level, index: index, roomCount: layout.roomCount)
            result += connectionIssues(level, index: index)
        }
        return result
    }

    // Risers of neighbours must line up: no bathroom over a room or a kitchen of the flat below.
    public func stackIssues(upper: Layout, lower: Layout) -> [LayoutIssue] {
        guard let top = upper.levels.first, let bottom = lower.levels.last else { return [] }
        return top.rooms.enumerated().compactMap { index, room in
            guard room.kind == .bathroom, bottom.rooms.contains(where: { $0.kind.isHabitable && overlaps($0, room) }) else { return nil }
            return .bathroomAboveRoom(level: 0, room: index)
        }
    }

    public func roomIssues(
        kind: RoomKind, area: Double, windowArea: Double, kitchenZone: Double?, roomCount: Int, level: Int = 0, room: Int
    ) -> [LayoutIssue] {
        guard kind.isHabitable else { return [] }
        var result: [LayoutIssue] = []
        let minimum = minArea(of: kind, roomCount: roomCount)
        if area < minimum - Self.tolerance {
            result.append(.roomTooSmall(level: level, room: room, area: area, minimum: minimum))
        }
        if kind == .kitchenLiving, let zone = kitchenZone, zone < rules.minKitchenZone - Self.tolerance {
            result.append(.kitchenZoneTooSmall(level: level, room: room, area: zone, minimum: rules.minKitchenZone))
        }
        let share = area > 0 ? windowArea / area : 0
        if windowArea == 0 {
            result.append(.noWindow(level: level, room: room))
        } else if share < rules.windowShare.lowerBound - Self.tolerance {
            result.append(.windowTooSmall(level: level, room: room))
        } else if share > rules.windowShare.upperBound + Self.tolerance {
            result.append(.windowTooLarge(level: level, room: room))
        }
        return result
    }

    private func minArea(of kind: RoomKind, roomCount: Int) -> Double {
        switch kind {
        case .living, .kitchenLiving: roomCount == 1 ? rules.minCommonRoomInOneRoomFlat : rules.minCommonRoom
        case .bedroom: rules.minSingleBedroom
        case .kitchen: roomCount == 1 ? rules.minKitchenInOneRoomFlat : rules.minKitchen
        case .bathroom, .hall, .storage, .stairs: 0
        }
    }

    private func roomIssues(_ level: LayoutLevel, index: Int, roomCount: Int) -> [LayoutIssue] {
        var result: [LayoutIssue] = []
        for (number, room) in level.rooms.enumerated() {
            result += roomIssues(
                kind: room.kind, area: room.area, windowArea: room.window?.area ?? 0, kitchenZone: room.kitchenZone,
                roomCount: roomCount, level: index, room: number
            )
            for other in level.rooms.indices where other > number && overlaps(room, level.rooms[other]) {
                result.append(.roomsOverlap(level: index, first: number, second: other))
            }
        }
        return result
    }

    private func connectionIssues(_ level: LayoutLevel, index: Int) -> [LayoutIssue] {
        var result: [LayoutIssue] = []
        for (number, door) in level.doors.enumerated() {
            let wall = level.rooms[door.from].sharedWall(with: level.rooms[door.to])
            if wall.map({ $0.length < Self.doorClearance - Self.tolerance }) ?? true {
                result.append(.doorWithoutWall(level: index, door: number))
            }
        }
        var reached: Set<Int> = [level.entrance ?? level.rooms.firstIndex { $0.kind == .stairs } ?? 0]
        var isGrowing = true
        while isGrowing {
            let next = level.doors.filter { reached.contains($0.from) != reached.contains($0.to) }
            isGrowing = !next.isEmpty
            next.forEach { reached.formUnion([$0.from, $0.to]) }
        }
        return result + level.rooms.indices.filter { !reached.contains($0) }.map { .unreachable(level: index, room: $0) }
    }

    private func overlaps(_ a: LayoutRoom, _ b: LayoutRoom) -> Bool {
        min(a.x.upperBound, b.x.upperBound) - max(a.x.lowerBound, b.x.lowerBound) > Self.tolerance
            && min(a.z.upperBound, b.z.upperBound) - max(a.z.lowerBound, b.z.lowerBound) > Self.tolerance
    }
}

public struct WallSegment: Equatable, Sendable {
    public let start: Point
    public let end: Point
    public var length: Double { start.distance(to: end) }
}

extension LayoutRoom {
    public func sharedWall(with other: LayoutRoom) -> WallSegment? {
        let tolerance = 1e-6
        let left = max(x.lowerBound, other.x.lowerBound), right = min(x.upperBound, other.x.upperBound)
        let back = max(z.lowerBound, other.z.lowerBound), front = min(z.upperBound, other.z.upperBound)
        if right - left > tolerance, abs(front - back) < tolerance {
            return WallSegment(start: Point(left, front), end: Point(right, front))
        }
        if front - back > tolerance, abs(right - left) < tolerance {
            return WallSegment(start: Point(right, back), end: Point(right, front))
        }
        return nil
    }
}
