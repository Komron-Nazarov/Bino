import Testing
@testable import BinoCore

struct CashModelTests {
    private func run(_ id: String, _ financing: Financing = .ownFunds, _ risks: Set<Risk> = []) throws -> CashResult {
        CashModel(house: House(config: ProjectConfig(type: try #require(Catalog.type(id)))), financing: financing, risks: risks).run()
    }

    private func expect(_ value: Money, _ somoni: Int64, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(value.dirams - somoni * 100) <= 100, "\(value.somoni) != \(somoni)", sourceLocation: sourceLocation)
    }

    @Test(arguments: [
        ("sectional", 20, 46_816_000, -6_408_435, 10, 136, 9_732_800),
        ("club", 15, 24_200_000, -441_846, 9, 20, 7_986_000),
        ("tower", 27, 85_747_200, -9_449_049, 8, 144, 16_690_080)
    ] as [(String, Int, Int64, Int64, Int, Int, Int64)])
    func ownFunds(id: String, handover: Int, budget: Int64, lowest: Int64, month: Int, sold: Int, profit: Int64) throws {
        let result = try run(id)
        #expect(result.months.count == handover + 1)
        #expect(result.last.soldUnits == sold)
        #expect(result.lowestCashMonth == month)
        expect(result.budget, budget)
        expect(result.lowestCash, lowest)
        expect(result.profit, profit)
    }

    @Test(arguments: [
        ("sectional", 6_957_455, 1_210_116, 8_522_684),
        ("club", 445_567, 10_404, 7_975_596),
        ("tower", 10_078_249, 1_759_630, 14_930_450)
    ] as [(String, Int64, Int64, Int64)])
    func credit(id: String, peak: Int64, interest: Int64, profit: Int64) throws {
        let result = try run(id, .credit)
        expect(result.peakDebt, peak)
        expect(result.interest, interest)
        expect(result.profit, profit)
        #expect(!result.hasGap)
    }

    @Test func sectionalWithAllRisks() throws {
        let result = try run("sectional", .credit, Set(Risk.allCases))
        #expect(result.last.month == 22)
        #expect(result.last.soldUnits == 112)
        #expect(result.peakDebtMonth == 19)
        expect(result.costs, 51_197_978)
        expect(result.peakDebt, 14_868_920)
        expect(result.last.debt, 5_001_533)
        expect(result.profit, -7_001_533)
    }

    @Test func clubWithAllRisks() throws {
        let result = try run("club", .credit, Set(Risk.allCases))
        #expect(result.last.month == 17)
        #expect(result.last.soldUnits == 18)
        expect(result.peakDebt, 4_484_467)
        expect(result.profit, 2_444_692)
    }

    @Test func towerWithAllRisks() throws {
        let result = try run("tower", .credit, Set(Risk.allCases))
        #expect(result.last.month == 29)
        #expect(result.last.soldUnits == 126)
        #expect(result.peakDebtMonth == 15)
        expect(result.peakDebt, 15_902_101)
        expect(result.last.debt, 1_742_632)
        expect(result.profit, -7_742_632)
    }

    @Test func sectionalRevenue() throws {
        expect(try run("sectional").revenue, 56_548_800)
    }

    @Test(arguments: Catalog.all)
    func totalsAddUp(type: HouseType) {
        let model = CashModel(house: House(config: ProjectConfig(type: type)), financing: .credit)
        let result = model.run()
        #expect(result.costs == result.budget)
        #expect(result.profit == result.revenue - result.costs - result.interest)
        #expect(result.months.allSatisfy { $0.debt <= result.creditLimit && $0.debt >= .zero })
    }

    @Test func splitKeepsTheTotal() {
        let parts = Money(dirams: 1_000_003).split(into: 7)
        #expect(parts.reduce(.zero, +) == Money(dirams: 1_000_003))
    }
}
