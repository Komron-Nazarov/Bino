import Foundation

public struct ProjectConfig: Equatable, Codable, Sendable {
    public var typeID: String
    public var maxFloors: Int
    public var sections: Int?
    public var look: HouseLook
    // Missing in projects saved by earlier versions.
    public var officeFloors: Int?
    public var borders: [FlatBorder]?

    public init(type: HouseType) {
        typeID = type.id
        maxFloors = type.arrangement.standardMaxFloors
        sections = type.sections?.standard
        look = type.look
        officeFloors = type.officeFloors > 0 ? type.officeFloors : nil
    }
}

public enum PartShape: Equatable, Sendable { case box, octagon, rounded }

// Another block stands against this side and covers a share of it, counted from the left.
public struct CoveredSide: Equatable, Sendable {
    public let side: Side
    public let share: Double
}

public struct HousePart: Identifiable, Equatable, Sendable {
    public let id: Int
    public let shape: PartShape
    public let x: Double
    public let z: Double
    public let width: Double
    public let depth: Double
    // Degrees around the vertical axis, counterclockwise from above.
    public let rotation: Double
    public let baseFloor: Int
    public let floors: Int
    public let sides: [Side]
    public let mix: [String]
    public let isWholeHouse: Bool
    public let covered: CoveredSide?
    public var turn = 0.0
    public var taper = 1.0
    public var isGlass = false

    public var topFloor: Int { baseFloor + floors }

    // Floors are counted from one; a twisted storey is measured in its middle.
    public func rotation(at floor: Int) -> Double { turn == 0 ? rotation : rotation + turn * (Double(floor - baseFloor) - 0.5) }
    public func scale(at floor: Int) -> Double { taper == 1 ? 1 : pow(taper, Double(floor - baseFloor) - 0.5) }

    public func start(of side: Side) -> Double { covered?.side == side ? covered?.share ?? 0 : 0 }
}

// x points east, z points south, the site centre is the origin.
public struct House: Equatable, Sendable {
    public static let floorHeight = 3.0
    public static let neighbourHeight = 30.0
    public static let neighbourDistance = 40.0

    public let type: HouseType
    public let look: HouseLook
    public let parts: [HousePart]
    public let units: [Unit]
    public let premises: Premises?
    public let offices: [Unit]
    public let borders: [FlatBorder]

    public init(config: ProjectConfig) {
        let type = Catalog.type(config.typeID) ?? Catalog.all[0]
        self.type = type
        look = config.look
        parts = type.arrangement.parts(
            sections: config.sections.map { min(max($0, type.sections?.range.lowerBound ?? 1), type.sections?.range.upperBound ?? $0) },
            maxFloors: config.maxFloors, rule: type.floors
        ).map { part in
            var part = part
            part.isGlass = type.isGlass
            return part
        }
        let hasShops = config.look.shops && type.allowsShops
        borders = config.borders ?? []
        let count = min(max(config.officeFloors ?? 0, 0), type.officeChoices.last ?? 0)
        let all = parts
        let taken = Dictionary(uniqueKeysWithValues: parts.map { ($0.id, Self.officeFloors(of: $0, among: all, count: count, hasShops: hasShops)) })
        units = Unit.number(parts: parts, perEntrance: type.partsPerEntrance) { part, floor in (hasShops && floor == 1) || taken[part.id]??.contains(floor) == true }
        offices = count == 0 ? [] : Unit.offices(parts: parts, perEntrance: type.partsPerEntrance) { part, floor in taken[part.id]??.contains(floor) == true }
        if hasShops {
            let count = parts.filter { $0.baseFloor == 0 }.reduce(0) { $0 + $1.sides.count }
            premises = Premises(count: count, area: type.area, price: type.price)
        } else {
            premises = type.premises
        }
    }

    public var maxFloors: Int { parts.map(\.topFloor).max() ?? 1 }
    // One body whose zones stand on each other.
    public var isTower: Bool { parts.first?.shape == .rounded }
    public var height: Double { Double(maxFloors) * Self.floorHeight }
    public var southEdge: Double { parts.map { $0.z + $0.depth / 2 }.max() ?? 0 }
    public var neighbourNorthEdge: Double { southEdge + Self.neighbourDistance }

    public var budget: Money {
        let area = units.count * type.area + (commerce.reduce(0) { $0 + $1.count * $1.area })
        return Money(somoni: Int64(area * type.cost))
    }
}

public struct Unit: Identifiable, Equatable, Sendable {
    public let number: Int
    public let part: Int
    public let floor: Int
    public let side: Side
    // Position among the flats that share this side of the floor.
    public let slot: Int
    public let slotCount: Int
    public let layoutID: String
    public var purpose = SpacePurpose.flat
    // Place in the house: entrance, then the order on the floor, both from one.
    public var entrance = 1
    public var order = 1
    // Where the windows look when the floor is turned.
    var turned: Side?
    public var facing: Side { turned ?? side }

    public var id: Int { number }

    // Offices have numbers of their own: the floor and the order on it.
    static let officeBase = 1_000_000
    public var shownNumber: Int { purpose == .office ? number - Self.officeBase : number }

    static func offices(parts: [HousePart], perEntrance: Int, where isOffice: (HousePart, Int) -> Bool) -> [Unit] {
        var counts: [Int: Int] = [:]
        return number(parts: parts, perEntrance: perEntrance) { !isOffice($0, $1) }.map { unit in
            counts[unit.floor, default: 0] += 1
            return Unit(
                number: officeBase + unit.floor * 100 + counts[unit.floor]!, part: unit.part, floor: unit.floor, side: unit.side, slot: unit.slot,
                slotCount: unit.slotCount, layoutID: Layouts.officePrefix + unit.layoutID, purpose: .office, entrance: unit.entrance, order: unit.order,
                turned: unit.turned
            )
        }
    }

    static func number(parts: [HousePart], perEntrance: Int = 1, skip: (HousePart, Int) -> Bool) -> [Unit] {
        var result: [Unit] = []
        let isStack = parts.contains { $0.shape == .rounded }
        for (position, part) in parts.filter({ !$0.sides.isEmpty }).enumerated() {
            let floors = part.isWholeHouse ? 1...1 : (part.baseFloor + 1)...part.topFloor
            for floor in floors where !skip(part, floor) {
                for (index, side) in part.sides.enumerated() {
                    result.append(Unit(
                        number: result.count + 1, part: part.id, floor: floor, side: side,
                        slot: part.sides[..<index].filter { $0 == side }.count,
                        slotCount: part.sides.filter { $0 == side }.count,
                        layoutID: part.mix[index % part.mix.count], entrance: isStack ? 1 : position / perEntrance + 1,
                        order: (isStack ? 0 : position % perEntrance * part.sides.count) + index + 1, turned: part.turn == 0 ? nil : side.turned(by: part.rotation(at: floor))
                    ))
                }
            }
        }
        return result
    }
}

extension Arrangement {
    public var standardMaxFloors: Int {
        switch self {
        case .stack(let stack): stack.floors
        case .octagon(_, let floors, _), .houses(_, _, let floors, _): floors
        case .row(_, _, let floors, _, _), .courtyard(_, _, let floors, _), .arc(_, _, _, let floors, _): floors.max() ?? 1
        case .corner(_, _, _, let floors, _, _), .arch(_, _, let floors, _, _, _): floors
        case .podium(_, _, let floors, _, let towerFloors, _): floors + towerFloors
        }
    }

    func parts(sections: Int?, maxFloors: Int, rule: FloorRule) -> [HousePart] {
        func height(_ standard: Int) -> Int {
            guard case .adjustable(let range) = rule else { return standard }
            return min(max(standard + maxFloors - standardMaxFloors, range.lowerBound), range.upperBound)
        }
        func part(
            _ id: Int, _ shape: PartShape = .box, x: Double = 0, z: Double = 0, width: Double, depth: Double,
            rotation: Double = 0, base: Int = 0, floors: Int, sides: [Side], mix: [String], whole: Bool = false,
            covered: Side? = nil
        ) -> HousePart {
            HousePart(
                id: id, shape: shape, x: x, z: z, width: width, depth: depth, rotation: rotation,
                baseFloor: base, floors: floors, sides: sides, mix: mix, isWholeHouse: whole,
                covered: covered.map { CoveredSide(side: $0, share: min(width, depth) / max(width, depth)) }
            )
        }
        let around: [Side] = [.south, .south, .west, .north, .north, .east]

        switch self {
        case .octagon(let size, let floors, let mix):
            return [part(0, .octagon, width: size, depth: size, floors: height(floors), sides: around, mix: mix)]

        case .stack(let stack):
            let total = height(stack.floors), offices = Int((Double(total) * stack.officeShare).rounded(.down))
            let main = total - stack.lobby - offices - stack.topFloors - (offices > 0 ? 2 : 1)
            let zones: [(floors: Int, sides: [Side], mix: [String])] = [
                (stack.lobby, [], []), (offices, stack.sides, stack.mix), (offices > 0 ? 1 : 0, [], []),
                (main, stack.sides, stack.mix), (1, [], []), (stack.topFloors, stack.topSides, stack.topMix)
            ]
            var result: [HousePart] = [], base = 0
            for zone in zones where zone.floors > 0 {
                let size = stack.size * pow(stack.taper, Double(base))
                var next = part(
                    result.count, .rounded, width: size, depth: size, rotation: stack.turn * Double(base), base: base,
                    floors: zone.floors, sides: zone.sides, mix: zone.mix
                )
                (next.turn, next.taper) = (stack.turn, stack.taper)
                result.append(next)
                base += zone.floors
            }
            return result

        case .row(let width, let depth, let floors, let sides, let mix):
            let count = sections ?? floors.count
            return (0..<count).map { index in
                part(
                    index, x: (Double(index) - Double(count - 1) / 2) * width, width: width, depth: depth,
                    floors: height(floors[index % floors.count]), sides: sides, mix: mix
                )
            }

        case .houses(let width, let depth, let floors, let layout):
            let count = sections ?? 1
            return (0..<count).map { index in
                part(
                    index, x: (Double(index) - Double(count - 1) / 2) * width, width: width, depth: depth,
                    floors: floors, sides: [.south], mix: [layout], whole: true
                )
            }

        case .courtyard(let length, let depth, let floors, let mix):
            // Each block starts where the previous one ends, so the corners stay closed.
            let offset = depth / 2
            let ring = length / 2
            // The next block covers a corner of the yard side, so that flat looks out of the free end wall.
            func full(_ side: Side) -> [Side] { Array(repeating: side, count: 4) }
            func yard(_ side: Side, end: Side) -> [Side] { [end, side, side, side] }
            return [
                part(
                    0, x: -offset, z: -ring, width: length, depth: depth,
                    floors: height(floors[0]), sides: yard(.south, end: .west) + full(.north), mix: mix, covered: .south
                ),
                part(
                    1, x: ring, z: -offset, width: depth, depth: length,
                    floors: height(floors[1]), sides: yard(.west, end: .north) + full(.east), mix: mix, covered: .west
                ),
                part(
                    2, x: offset, z: ring, width: length, depth: depth,
                    floors: height(floors[2]), sides: full(.south) + yard(.north, end: .east), mix: mix, covered: .north
                ),
                part(
                    3, x: -ring, z: offset, width: depth, depth: length,
                    floors: height(floors[3]), sides: full(.west) + yard(.east, end: .south), mix: mix, covered: .east
                )
            ]

        case .corner(let front, let wing, let depth, let floors, let frontMix, let wingMix):
            return [
                part(
                    0, x: depth / 2, z: (wing - depth) / 2, width: front, depth: depth, floors: height(floors),
                    sides: [.south, .south, .south, .north, .north, .north], mix: frontMix
                ),
                part(
                    1, x: -front / 2, width: depth, depth: wing, floors: height(floors),
                    sides: [.west, .west, .south, .north], mix: wingMix
                )
            ]

        case .podium(let width, let depth, let floors, let towerSize, let towerFloors, let mix):
            return [
                part(0, width: width, depth: depth, floors: floors, sides: [], mix: []),
                part(
                    1, x: (towerSize - width) / 2 + 4, z: 0, width: towerSize, depth: towerSize, base: floors,
                    floors: towerFloors, sides: around, mix: mix
                )
            ]

        case .arc(let radius, let width, let depth, let floors, let layout):
            let step = 2 * asin(width / 2 / radius)
            return floors.enumerated().map { index, count in
                let angle = (Double(index) - Double(floors.count - 1) / 2) * step
                return part(
                    index, x: radius * sin(angle), z: radius * (1 - cos(angle)), width: width, depth: depth,
                    rotation: -angle * 180 / .pi, floors: count, sides: [.south], mix: [layout]
                )
            }

        case .arch(let size, let gap, let floors, let bridgeFloors, let towerMix, let bridgeMix):
            let x = (gap + size) / 2
            let sides: [Side] = [.south, .south, .north, .north]
            return [
                part(0, x: -x, width: size, depth: size, floors: floors, sides: sides, mix: towerMix),
                part(1, x: x, width: size, depth: size, floors: floors, sides: sides, mix: towerMix),
                part(
                    2, width: gap, depth: size - 3, base: floors - bridgeFloors, floors: bridgeFloors,
                    sides: [.south, .south, .south, .north, .north, .north], mix: bridgeMix
                )
            ]
        }
    }
}
