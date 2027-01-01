import Foundation

public enum SpacePurpose: String, CaseIterable, Codable, Sendable { case shop, office, flat, technical }

extension HouseType {
    // A curved house is cut into narrow parts with one flat each; two of them share a staircase.
    var partsPerEntrance: Int { if case .arc = arrangement { 2 } else { 1 } }

    // Houses for one family have no floors to share.
    public var allowsOffices: Bool {
        if case .houses = arrangement { return false }
        return true
    }
}

extension House {
    // The lowest floors that have flats; a bridge or an upper block keeps its flats.
    static func officeFloors(of part: HousePart, among parts: [HousePart], count: Int, hasShops: Bool) -> ClosedRange<Int>? {
        let lowest = parts.filter { !$0.sides.isEmpty }.map(\.baseFloor).min() ?? 0
        guard count > 0, !part.sides.isEmpty, !part.isWholeHouse, part.baseFloor == lowest else { return nil }
        let first = part.baseFloor + (hasShops && part.baseFloor == 0 ? 2 : 1), last = min(first + count - 1, part.shape == .rounded && parts.last?.id != part.id ? part.topFloor : part.topFloor - 1)
        return first <= last ? first...last : nil
    }

    public var officePremises: Premises? {
        offices.isEmpty ? nil : Premises(count: offices.count, area: type.area, price: type.price * DemoRates.officePricePercent / 100)
    }

    // Everything besides flats, in the order it is sold.
    var commerce: [Premises] { [premises, officePremises].compactMap(\.self) }

    public var spaces: [Unit] { units + offices }

    public func space(_ number: Int) -> Unit? { spaces.first { $0.number == number } }

    // Floors are counted from one.
    public func purpose(of part: HousePart, floor: Int) -> SpacePurpose {
        if part.sides.isEmpty && part.baseFloor > 0 { return .technical }
        if part.sides.isEmpty || (floor == 1 && look.shops && type.allowsShops && part.baseFloor == 0) { return .shop }
        return offices.contains { $0.part == part.id && $0.floor == floor } ? .office : .flat
    }
}

extension Layouts {
    static let officePrefix = "office-"

    // An office takes the outline of the flat it replaces: workspace and meeting room at the windows, the rest at the corridor.
    static func office(_ flat: Layout) -> Layout? {
        guard let level = flat.levels.first, flat.levels.count == 1 else { return nil }
        let x = (level.rooms.map(\.x.lowerBound).min() ?? 0)...(level.rooms.map(\.x.upperBound).max() ?? 0)
        let z = (level.rooms.map(\.z.lowerBound).min() ?? 0)...(level.rooms.map(\.z.upperBound).max() ?? 0)
        func grid(_ value: Double) -> Double { (value * 10).rounded() / 10 }
        let width = x.upperBound - x.lowerBound, middle = grid(z.lowerBound + min((z.upperBound - z.lowerBound) * 0.38, 2.6))
        let meeting = grid(x.upperBound - max(width * 0.34, 2.6)), kitchen = grid(x.lowerBound + max(width * 0.3, 2.2)), bath = grid(x.upperBound - max(width * 0.24, 2))
        func glass(_ room: ClosedRange<Double>) -> RoomWindow { RoomWindow(grid((room.upperBound - room.lowerBound) * 0.6), 1.5) }
        return Layout(id: officePrefix + flat.id, title: "Офис \(Int(flat.area.rounded()))", roomCount: 0, ceiling: flat.ceiling, levels: [
            LayoutLevel(
                rooms: [
                    LayoutRoom(.workspace, x: x.lowerBound...meeting, z: middle...z.upperBound, window: glass(x.lowerBound...meeting)),
                    LayoutRoom(.meeting, x: meeting...x.upperBound, z: middle...z.upperBound, window: glass(meeting...x.upperBound)),
                    LayoutRoom(.officeKitchen, x: x.lowerBound...kitchen, z: z.lowerBound...middle),
                    LayoutRoom(.reception, x: kitchen...bath, z: z.lowerBound...middle),
                    LayoutRoom(.bathroom, x: bath...x.upperBound, z: z.lowerBound...middle)
                ],
                doors: [LayoutDoor(3, 0), LayoutDoor(0, 1), LayoutDoor(3, 2), LayoutDoor(3, 4)], entrance: 3
            )
        ])
    }
}
