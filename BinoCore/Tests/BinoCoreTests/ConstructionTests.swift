import Testing
@testable import BinoCore

struct ConstructionTests {
    @Test(arguments: [(14, 0, 20), (14, 2, 22), (5, 0, 15), (28, 0, 27), (28, 2, 29), (3, 0, 12), (2, 0, 11)])
    func handoverMonth(maxFloors: Int, permitDelay: Int, expected: Int) {
        let schedule = ConstructionSchedule(maxFloors: maxFloors, permitDelay: permitDelay)
        #expect(schedule.handoverMonth == expected)
    }

    @Test(arguments: 1...34)
    func stagesFollowEachOther(maxFloors: Int) {
        let spans = ConstructionSchedule(maxFloors: maxFloors).spans
        #expect(spans.map(\.stage) == ConstructionStage.allCases)
        #expect(spans.first?.firstMonth == 1)
        for (current, next) in zip(spans, spans.dropFirst()) {
            #expect(next.firstMonth == current.lastMonth + 1)
        }
    }

    @Test func estimateAddsUpToTheBudget() {
        let budget = Money(somoni: 46_816_000)
        let lines = ConstructionSchedule(maxFloors: 14).estimate(budget: budget)
        #expect(lines.reduce(0) { $0 + $1.percent } == 100)
        #expect(lines.reduce(.zero) { $0 + $1.amount } == budget)
    }
}
