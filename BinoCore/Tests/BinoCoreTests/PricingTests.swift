import Testing
@testable import BinoCore

struct PricingTests {
    @Test(arguments: [(4, 365_000), (14, 401_000), (40, 423_000)])
    func referenceFlat(month: Int, expected: Int64) {
        let price = Pricing.price(
            area: Layouts.two49.area, perMetre: 7_000, floor: 6, side: .south, month: month, salesStart: 4, handover: 20
        )
        #expect(price == Money(somoni: expected))
    }

    @Test(arguments: [(1, Side.north, 97), (2, .south, 101), (3, .north, 100), (4, .north, 101), (6, .south, 107)])
    func coefficients(floor: Int, side: Side, expected: Int) {
        #expect(Pricing.coefficient(floor: floor, side: side) == expected)
    }
}
