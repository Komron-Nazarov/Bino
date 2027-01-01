public enum UnitStatus: String, CaseIterable, Codable, Sendable { case free, reserved, sold }

public struct BoardUnit: Identifiable, Equatable, Sendable {
    public let unit: Unit
    public let layout: Layout
    public let price: Money
    public let status: UnitStatus
    public let area: Double

    public var id: Int { unit.number }
    public var rooms: Int { layout.roomCount }
}

public struct UnitFilter: Equatable, Sendable {
    public var rooms: Set<Int> = []
    public var sides: Set<Side> = []
    public var floors: ClosedRange<Int>?
    public var maxPrice: Money?
    public var onlyFree = false

    public init() {}

    public func matches(_ item: BoardUnit) -> Bool {
        (rooms.isEmpty || rooms.contains(item.rooms))
            && (sides.isEmpty || sides.contains(item.unit.facing))
            && (floors?.contains(item.unit.floor) ?? true)
            && (maxPrice.map { item.price <= $0 } ?? true)
            && (!onlyFree || item.status == .free)
    }
}

public struct Chessboard: Sendable {
    private static let seed: UInt64 = 0xB1_40
    private static let reservedPercent = 5

    public let house: House
    // Flat numbers in the order they are sold.
    private let order: [Int]

    public init(house: House) {
        self.house = house
        var generator = SeededGenerator(state: Self.seed)
        order = house.units.map(\.number).shuffled(using: &generator)
    }

    public func statuses(sold: Int) -> [Int: UnitStatus] {
        let free = max(0, order.count - sold)
        let reserved = (free * Self.reservedPercent + 50) / 100
        var result: [Int: UnitStatus] = [:]
        for (index, number) in order.enumerated() {
            result[number] = index < sold ? .sold : (index < sold + reserved ? .reserved : .free)
        }
        return result
    }

    public func units(month: Int, sold: Int, schedule: ConstructionSchedule) -> [BoardUnit] {
        let statuses = statuses(sold: sold)
        return house.units.compactMap { unit in
            item(unit, perMetre: house.type.price, status: statuses[unit.number] ?? .free, month: month, schedule: schedule)
        }
    }

    // Offices are sold after the flats and the shops, floor by floor.
    public func offices(month: Int, soldPremises: Int, schedule: ConstructionSchedule) -> [BoardUnit] {
        let sold = soldPremises - (house.premises?.count ?? 0)
        return house.offices.enumerated().compactMap { index, unit in
            item(unit, perMetre: house.officePremises?.price ?? house.type.price, status: index < sold ? .sold : .free, month: month, schedule: schedule)
        }
    }

    private func item(_ unit: Unit, perMetre: Int, status: UnitStatus, month: Int, schedule: ConstructionSchedule) -> BoardUnit? {
        guard let layout = Layouts.layout(unit.layoutID) else { return nil }
        let area = house.area(of: unit)
        return BoardUnit(
            unit: unit, layout: layout,
            price: Pricing.price(
                area: area, perMetre: perMetre, floor: unit.floor, side: unit.facing, month: month,
                salesStart: schedule.salesStart, handover: schedule.handoverMonth
            ),
            status: status, area: area
        )
    }
}

// SplitMix64: the same order on every launch.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(state: UInt64) { self.state = state }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
