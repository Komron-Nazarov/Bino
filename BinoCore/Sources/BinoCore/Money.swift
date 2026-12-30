public struct Money: Hashable, Comparable, Codable, Sendable {
    public var dirams: Int64

    public init(dirams: Int64) { self.dirams = dirams }
    public init(somoni: Int64) { dirams = somoni * 100 }

    public static let zero = Money(dirams: 0)

    // Whole somoni, rounded half away from zero.
    public var somoni: Int64 { (dirams + (dirams < 0 ? -50 : 50)) / 100 }

    public static func < (a: Money, b: Money) -> Bool { a.dirams < b.dirams }
    public static func + (a: Money, b: Money) -> Money { Money(dirams: a.dirams + b.dirams) }
    public static func - (a: Money, b: Money) -> Money { Money(dirams: a.dirams - b.dirams) }
    public static func * (a: Money, n: Int) -> Money { Money(dirams: a.dirams * Int64(n)) }
    public static prefix func - (a: Money) -> Money { Money(dirams: -a.dirams) }
    public static func += (a: inout Money, b: Money) { a = a + b }
    public static func -= (a: inout Money, b: Money) { a = a - b }

    public func scaled(_ numerator: Int64, over denominator: Int64) -> Money {
        let product = dirams * numerator
        let half = product < 0 ? -denominator / 2 : denominator / 2
        return Money(dirams: (product + half) / denominator)
    }

    // The parts always add up to the whole.
    public func split(into count: Int) -> [Money] {
        let n = Int64(count)
        return (0..<n).map { Money(dirams: dirams * ($0 + 1) / n - dirams * $0 / n) }
    }
}
