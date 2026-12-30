public struct Point: Hashable, Codable, Sendable {
    public var x: Double
    public var z: Double

    public init(_ x: Double, _ z: Double) {
        self.x = x
        self.z = z
    }

    public func distance(to other: Point) -> Double {
        ((x - other.x) * (x - other.x) + (z - other.z) * (z - other.z)).squareRoot()
    }

    public static func + (a: Point, b: Point) -> Point { Point(a.x + b.x, a.z + b.z) }
    public static func - (a: Point, b: Point) -> Point { Point(a.x - b.x, a.z - b.z) }
    public static func * (a: Point, k: Double) -> Point { Point(a.x * k, a.z * k) }
}
