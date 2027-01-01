import Foundation

// A tower with one flat on each side: every flat takes the corner on its left.
extension HousePart {
    public var isWheel: Bool { shape == .rounded && sides.count == 4 && Set(sides).count == 4 }
}

// Flats at the corners of a glass house have a second outer wall, and it is glass too.
extension House {
    public func openEdges(of unit: Unit) -> Set<PlanEdge> {
        guard type.isGlass, let part = parts.first(where: { $0.id == unit.part }), !part.isWholeHouse else { return [] }
        if part.isWheel { return [.left] }
        guard unit.side == .south || unit.side == .north else { return [] }
        var result: Set<PlanEdge> = []
        let isSouth = unit.side == .south
        if unit.slot == 0, isOpen(isSouth ? .west : .east, of: part, floor: unit.floor) { result.insert(.left) }
        if unit.slot == unit.slotCount - 1, isOpen(isSouth ? .east : .west, of: part, floor: unit.floor) { result.insert(.right) }
        return result
    }

    // The next block of a row closes the end wall up to its own roof.
    public func isOpen(_ side: Side, of part: HousePart, floor: Int) -> Bool {
        guard part.shape == .box, side == .east || side == .west, let index = parts.firstIndex(where: { $0.id == part.id }) else { return true }
        let next = index + (side == .east ? 1 : -1)
        return !parts.indices.contains(next) || parts[next].topFloor < floor
    }

    // Directions of all glass walls, clockwise from north, the main one first.
    public func windowAzimuths(of unit: Unit) -> [Double] {
        let main = UnitPlace(unit, in: self)?.azimuth ?? unit.side.azimuth, edges = openEdges(of: unit)
        return [main] + PlanEdge.allCases.filter(edges.contains).map { (main + ($0 == .left ? 90 : 270)).truncatingRemainder(dividingBy: 360) }
    }

    public func windowSides(of unit: Unit) -> [Side] {
        guard !openEdges(of: unit).isEmpty else { return [unit.facing] }
        return [unit.facing] + windowAzimuths(of: unit).dropFirst().compactMap { azimuth in
            Side.allCases.filter { $0 != unit.facing }.min { Insolation.angle($0.azimuth, azimuth) < Insolation.angle($1.azimuth, azimuth) }
        }
    }

    // Share of an end side that belongs to the flat around the corner.
    public func cornerShare(of part: HousePart) -> Double {
        guard part.shape == .rounded else { return 0.5 }
        return (part.depth / 2 - FloorPlan.band(of: self, part: part)) / part.depth
    }
}

extension Insolation {
    // Glass on two sides: a moment counts once even if the sun reaches both.
    public static func minutes(
        year: Int, month: Int, day: Int, azimuths: [Double], floor: Int, hasNeighbour: Bool = true
    ) -> Int {
        stride(from: 0, to: 24 * 60, by: stepMinutes).filter {
            isLit(SunPosition(year: year, month: month, day: day, minutes: Double($0)), azimuths: azimuths, floor: floor, hasNeighbour: hasNeighbour)
        }.count * stepMinutes
    }

    public static func isLit(_ sun: SunPosition, azimuths: [Double], floor: Int, hasNeighbour: Bool = true) -> Bool {
        azimuths.contains { isLit(sun, facadeAzimuth: $0, floor: floor, hasNeighbour: hasNeighbour) }
    }
}
