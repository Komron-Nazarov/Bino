import Foundation

public struct WallSegment: Equatable, Sendable {
    public let start: Point
    public let end: Point

    public init(start: Point, end: Point) {
        self.start = start
        self.end = end
    }

    public var length: Double { start.distance(to: end) }
    public var direction: Point { length > 0 ? (end - start) * (1 / length) : Point(1, 0) }

    // Degrees, counterclockwise seen from above.
    public var rotation: Double { atan2(-direction.z, direction.x) * 180 / .pi }

    public func point(at share: Double) -> Point { start + (end - start) * share }

    // Where the point projects onto the line, 0 at the start and 1 at the end.
    public func position(of point: Point) -> Double {
        let span = end - start, offset = point - start
        let square = span.x * span.x + span.z * span.z
        return square > 0 ? (offset.x * span.x + offset.z * span.z) / square : 0
    }

    public func distance(to point: Point) -> Double {
        self.point(at: min(max(position(of: point), 0), 1)).distance(to: point)
    }

    public func intersection(with other: WallSegment) -> Point? {
        let a = end - start, b = other.end - other.start, offset = other.start - start
        let cross = a.x * b.z - a.z * b.x
        guard abs(cross) > 1e-9 else { return nil }
        let t = (offset.x * b.z - offset.z * b.x) / cross, u = (offset.x * a.z - offset.z * a.x) / cross
        guard (-1e-9...1 + 1e-9).contains(t), (-1e-9...1 + 1e-9).contains(u) else { return nil }
        return point(at: t)
    }
}
