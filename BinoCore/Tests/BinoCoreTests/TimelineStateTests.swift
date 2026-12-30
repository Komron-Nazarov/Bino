import Testing
@testable import BinoCore

struct TimelineStateTests {
    @Test(arguments: Catalog.all)
    func progressNeverGoesBack(type: HouseType) {
        let plan = ProjectPlan(config: ProjectConfig(type: type), startYear: 2026)
        let states = (0...plan.timeline.lastMonth).map(plan.state)
        for (current, next) in zip(states, states.dropFirst()) {
            #expect(next.readiness >= current.readiness)
            #expect(zip(current.floorsBuilt, next.floorsBuilt).allSatisfy { $0 <= $1 })
            #expect(next.soldUnits >= current.soldUnits)
            #expect(next.treeAge >= current.treeAge)
        }
        #expect(states[0].readiness == 0)
        #expect(states[0].floorsBuilt.allSatisfy { $0 == 0 })
        for state in states[plan.schedule.handoverMonth...] {
            #expect(state.readiness == 1)
            #expect(state.floorsBuilt == plan.house.parts.map(\.floors))
            #expect(state.isFacadeReady && state.isYardReady)
        }
        #expect(states.last?.treeAge == 5)
    }

    @Test func boardFollowsSales() throws {
        let plan = ProjectPlan(config: ProjectConfig(type: try #require(Catalog.type("sectional"))), startYear: 2026)
        #expect(plan.units(at: 0).allSatisfy { $0.status != .sold })
        for month in [4, 10, 20, 60] {
            let units = plan.units(at: month)
            #expect(units.filter { $0.status == .sold }.count == plan.state(at: month).soldUnits)
        }
        let early = Set(plan.units(at: 8).filter { $0.status == .sold }.map(\.id))
        let late = Set(plan.units(at: 12).filter { $0.status == .sold }.map(\.id))
        #expect(early.isSubset(of: late))
        #expect(plan.units(at: 8) == plan.units(at: 8))
    }

    @Test func filters() throws {
        let plan = ProjectPlan(config: ProjectConfig(type: try #require(Catalog.type("sectional"))), startYear: 2026)
        var filter = UnitFilter()
        filter.rooms = [2]
        filter.sides = [.south]
        filter.floors = 3...6
        filter.onlyFree = true
        let found = plan.units(at: 6).filter(filter.matches)
        #expect(!found.isEmpty)
        #expect(found.allSatisfy {
            $0.rooms == 2 && $0.unit.side == .south && (3...6).contains($0.unit.floor) && $0.status == .free
        })
    }
}
