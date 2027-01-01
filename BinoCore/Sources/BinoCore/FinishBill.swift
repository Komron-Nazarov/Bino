import Foundation

public enum BillItem: String, CaseIterable, Sendable {
    case floor, floorTile, wallTile, paint, ceiling, skirting, door, entranceDoor, window

    public enum Measure: Sendable { case squareMetres, metres, pieces }

    public var measure: Measure {
        switch self {
        case .skirting: .metres
        case .door, .entranceDoor: .pieces
        default: .squareMetres
        }
    }
}

public struct BillLine: Equatable, Identifiable, Sendable {
    public let item: BillItem
    public let quantity: Double

    public var id: BillItem { item }
    public var cost: Money { Money(dirams: Int64((quantity * 100).rounded()) * Int64(DemoRates.price(item))) }
}

// What the finishing of a flat or of a whole house takes, counted from the geometry of the rooms.
public struct FinishBill: Equatable, Sendable {
    public private(set) var amounts: [BillItem: Double] = [:]

    public init() {}

    public init(_ graph: PlanGraph, ceiling: Double) {
        let rooms = graph.rooms()
        for room in rooms {
            let isWet = graph.kind(of: room, among: rooms) == .bathroom
            var net = room.area, walls = 0.0, skirting = 0.0
            for id in room.walls {
                guard let wall = graph.wall(id) else { continue }
                let length = max(graph.segment(wall).length - wall.thickness, 0), openings = graph.openings.filter { $0.wall == id }
                net -= graph.segment(wall).length * wall.thickness / 2
                walls += length * ceiling - openings.reduce(0) { $0 + $1.width * $1.height }
                skirting += length - openings.filter { $0.kind != .window }.reduce(0) { $0 + $1.width }
            }
            net = max(net, 0)
            amounts[isWet ? .floorTile : .floor, default: 0] += net
            amounts[isWet ? .wallTile : .paint, default: 0] += max(walls, 0)
            amounts[.ceiling, default: 0] += net
            if !isWet { amounts[.skirting, default: 0] += max(skirting, 0) }
        }
        for opening in graph.openings {
            switch opening.kind {
            case .door: amounts[.door, default: 0] += 1
            case .entrance: amounts[.entranceDoor, default: 0] += 1
            case .window: amounts[.window, default: 0] += opening.width * opening.height
            }
        }
    }

    // Flats with a moved wall are counted with their own plan.
    public init(house: House) {
        var known: [String: FinishBill] = [:]
        for unit in house.spaces {
            guard let layout = Layouts.layout(unit.layoutID) else { continue }
            let gains = (house.gain(of: unit, at: .left), house.gain(of: unit, at: .right))
            if gains == (0, 0) {
                let bill = known[layout.id] ?? layout.levels.reduce(into: FinishBill()) { $0.add(FinishBill(PlanGraph(level: $1), ceiling: layout.ceiling)) }
                known[layout.id] = bill
                add(bill)
            } else if let level = layout.levels.first {
                var graph = PlanGraph(level: level)
                graph.moveSide(.left, by: gains.0 / graph.depth)
                graph.moveSide(.right, by: gains.1 / graph.depth)
                add(FinishBill(graph, ceiling: layout.ceiling))
            }
        }
    }

    public mutating func add(_ other: FinishBill) { amounts.merge(other.amounts, uniquingKeysWith: +) }

    public var lines: [BillLine] { BillItem.allCases.compactMap { item in amounts[item].map { BillLine(item: item, quantity: $0) } } }
    public var total: Money { lines.reduce(.zero) { $0 + $1.cost } }
}
