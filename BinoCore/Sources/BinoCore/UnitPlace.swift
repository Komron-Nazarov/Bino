import Foundation

// Where a flat sits in the world: the middle of its window wall and the way it looks.
public struct UnitPlace: Equatable, Sendable {
    public let facade: Point
    // Degrees, counterclockwise seen from above; zero looks south.
    public let rotation: Double
    public let floor: Int

    public init?(_ unit: Unit, in house: House) {
        guard let part = house.parts.first(where: { $0.id == unit.part }) else { return nil }
        let turn: Double = switch unit.side {
        case .south: 0
        case .east: 90
        case .north: 180
        case .west: 270
        }
        let isAcross = unit.side == .east || unit.side == .west
        let scale = part.scale(at: unit.floor), spin = part.rotation(at: unit.floor)
        let length = (isAcross ? part.depth : part.width) * scale, reach = (isAcross ? part.width : part.depth) / 2 * scale
        let span = house.span(of: unit)
        let along = ((span.lowerBound + span.upperBound) / 2 - 0.5) * length
        rotation = turn + spin
        floor = unit.floor
        facade = Point(part.x, part.z) + Self.turned(Self.turned(Point(along, reach), by: turn), by: spin)
    }

    // Clockwise from north, like the sun.
    public var azimuth: Double { (180 - rotation + 720).truncatingRemainder(dividingBy: 360) }
    public var height: Double { Double(floor - 1) * House.floorHeight }

    // The plan touches the facade with its window side, the largest z.
    public func world(_ point: Point, bounds: (min: Point, max: Point)) -> Point {
        facade + Self.turned(Point(point.x - (bounds.min.x + bounds.max.x) / 2, point.z - bounds.max.z), by: rotation)
    }

    static func turned(_ point: Point, by degrees: Double) -> Point {
        let angle = degrees * .pi / 180
        return Point(point.x * cos(angle) + point.z * sin(angle), point.z * cos(angle) - point.x * sin(angle))
    }
}
