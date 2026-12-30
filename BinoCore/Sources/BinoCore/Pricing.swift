public enum Pricing {
    public static let step = Money(somoni: 1_000)

    // Hundredths, so prices stay in whole numbers.
    public static func coefficient(floor: Int, side: Side) -> Int {
        let floorPart = floor <= 2 ? -3 : max(0, floor - 3)
        return 100 + floorPart + (side == .south ? 4 : 0)
    }

    public static func growth(month: Int, salesStart: Int, handover: Int) -> Int {
        100 + max(0, min(month, handover) - salesStart)
    }

    public static func price(
        area: Double, perMetre: Int, floor: Int, side: Side, month: Int, salesStart: Int, handover: Int
    ) -> Money {
        let hundredths = Int64((area * 100).rounded())
        let raw = Money(dirams: hundredths * Int64(perMetre))
        let factor = Int64(coefficient(floor: floor, side: side) * growth(month: month, salesStart: salesStart, handover: handover))
        let exact = raw.scaled(factor, over: 10_000)
        return Money(dirams: (exact.dirams + step.dirams / 2) / step.dirams * step.dirams)
    }
}
