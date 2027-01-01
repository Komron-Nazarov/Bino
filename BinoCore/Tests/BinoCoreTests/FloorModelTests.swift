import Testing
@testable import BinoCore

struct FloorModelTests {
    private func config(_ id: String, offices: Int? = nil) throws -> ProjectConfig {
        var config = ProjectConfig(type: try #require(Catalog.type(id)))
        config.officeFloors = offices
        return config
    }

    @Test(arguments: Catalog.all) func untouchedHouseKeepsItsNumbers(type: HouseType) throws {
        let house = House(config: ProjectConfig(type: type))
        #expect(house.offices.isEmpty)
        for unit in house.units {
            #expect(house.area(of: unit) == Layouts.layout(unit.layoutID)?.area)
            #expect(unit.entrance >= 1 && unit.order >= 1)
        }
    }

    @Test(arguments: ["sectional", "slab", "tower", "courtyard", "wave"]) func movedWallKeepsTheFloorArea(id: String) throws {
        var config = try config(id)
        let old = House(config: config)
        let unit = try #require(old.units.first { $0.floor == 3 && old.neighbour(of: $0, at: .right) != nil })
        let other = try #require(old.neighbour(of: unit, at: .right))
        config.setBorder(after: unit, area: 3.5)
        let new = House(config: config)
        #expect(abs(new.area(of: unit) - old.area(of: unit) - 3.5) < 1e-9)
        #expect(abs(new.area(of: other) - old.area(of: other) + 3.5) < 1e-9)
        func sum(_ house: House) -> Double { house.units.filter { $0.floor == 3 }.reduce(0) { $0 + house.area(of: $1) } }
        #expect(abs(sum(new) - sum(old)) < 1e-9)
        #expect(abs(new.span(of: unit).upperBound - (id == "wave" ? 1 + new.span(of: other).lowerBound : new.span(of: other).lowerBound)) < 1e-9)
        // Back to where it was.
        config.setBorder(after: unit, area: 0)
        #expect(House(config: config) == old)
    }

    @Test func plansFollowTheWall() throws {
        var own = PlanGraph(level: Layouts.two49.levels[0]), other = PlanGraph(level: Layouts.three72.levels[0])
        let before = (PlanReport(own).area, PlanReport(other).area), start = (own, other)
        own.moveSide(.right, by: 3 / own.depth)
        other.moveSide(.left, by: -3 / other.depth)
        #expect(abs(PlanReport(own).area - before.0 - 3) < 1e-6)
        #expect(abs(PlanReport(other).area - before.1 + 3) < 1e-6)
        #expect(own.walls.count == start.0.walls.count && own.openings.count == start.0.openings.count)
        own.moveSide(.right, by: -3 / own.depth)
        #expect(abs(PlanReport(own).area - before.0) < 1e-6)
        #expect(abs(own.bounds.max.x - start.0.bounds.max.x) < 1e-9)
    }

    @Test func wallStopsAtTheSmallestRoom() throws {
        let own = PlanGraph(level: Layouts.two49.levels[0]), other = PlanGraph(level: Layouts.three72.levels[0])
        let limit = BorderLimit(own: own, edge: .right, neighbour: other)
        #expect(limit.range.lowerBound <= -2 && limit.range.upperBound >= 1)
        #expect(limit.lower.issue != nil && limit.upper.issue != nil)
        #expect(!limit.lower.isNeighbour && limit.upper.isNeighbour)
        for area in [limit.range.lowerBound, limit.range.upperBound] {
            var a = own, b = other
            a.moveSide(.right, by: area / a.depth)
            b.moveSide(.left, by: -area / b.depth)
            #expect(a.sizeIssues().isEmpty && b.sizeIssues().isEmpty)
        }
    }

    @Test func priceFollowsTheArea() throws {
        var config = try config("sectional")
        let old = ProjectPlan(config: config, startYear: 2026), unit = try #require(old.house.units.first { $0.floor == 5 && $0.slot == 0 })
        config.setBorder(after: unit, area: 2)
        let new = ProjectPlan(config: config, startYear: 2026)
        let prices = try [old, new].map { plan in try #require(plan.units(at: 10).first { $0.id == unit.number }) }
        #expect(prices[1].price > prices[0].price)
        #expect(abs(prices[1].area - prices[0].area - 2) < 1e-9)
        // The floor sells the same number of metres, so the money plan stays.
        #expect(new.cash == old.cash)
    }

    @Test(arguments: ["sectional", "podium", "arch", "cascade"]) func officesTakeTheLowestFloors(id: String) throws {
        let flats = House(config: try config(id)), house = House(config: try config(id, offices: 2))
        #expect(!house.offices.isEmpty)
        #expect(house.units.count + house.offices.count == flats.units.count)
        #expect(house.units.map(\.number) == Array(1...house.units.count))
        #expect(Set(house.spaces.map(\.number)).count == house.spaces.count)
        #expect(Set(house.offices.map(\.shownNumber)).count == house.offices.count)
        #expect(house.offices.allSatisfy { office in Layouts.layout(office.layoutID) != nil && office.shownNumber / 100 == office.floor })
        #expect(house.budget == flats.budget)
        let plan = ProjectPlan(config: try config(id, offices: 2), startYear: 2026), old = ProjectPlan(config: try config(id), startYear: 2026)
        // The pace of sales stays, so the same number of spaces finds a buyer and offices bring more for each.
        #expect(plan.cash.unsold == old.cash.unsold)
        let end = plan.schedule.handoverMonth, sold = plan.offices(at: end).count { $0.status == .sold }
        #expect(sold == max(0, plan.state(at: end).soldPremises - (house.premises?.count ?? 0)))
        #expect(sold == 0 ? plan.cash.revenue == old.cash.revenue : plan.cash.revenue > old.cash.revenue)
    }

    @Test func homesForOneFamilyHaveNoOffices() throws {
        #expect(House(config: try config("villa", offices: 2)).offices.isEmpty)
        #expect(House(config: try config("townhouses", offices: 2)).offices.isEmpty)
    }

    @Test(arguments: Layouts.all.filter { $0.levels.count == 1 }) func officeFitsTheFlatItReplaces(flat: Layout) throws {
        let office = try #require(Layouts.layout("office-" + flat.id)), graph = PlanGraph(level: office.levels[0])
        #expect(abs(office.area - flat.area) < 1e-9)
        #expect(LayoutValidator().issues(in: office).isEmpty)
        #expect(graph.sizeIssues().isEmpty, "\(graph.sizeIssues())")
        let items = Furnisher.furnish(graph)
        #expect(items.contains { $0.kind == .desk } && items.contains { $0.kind == .toilet } && items.contains { [.diningTable, .roundTable].contains($0.kind) })
        #expect(items.allSatisfy { graph.placementIssues($0, among: items).isEmpty })
    }

    @Test(arguments: Catalog.all) func floorPlanHoldsEveryFlat(type: HouseType) throws {
        let house = House(config: ProjectConfig(type: type))
        for part in house.parts where !part.sides.isEmpty {
            let floor = part.baseFloor + 1, plan = FloorPlan(house: house, part: part, floor: floor)
            #expect(plan.spaces.count == (part.isWholeHouse ? 1 : part.sides.count) || type.id == "wave")
            #expect(plan.spaces.contains { $0.unit.part == part.id })
            for space in plan.spaces {
                #expect(abs(space.box.centre.x) < plan.width / 2 && abs(space.box.centre.z) < plan.depth / 2)
                for other in plan.spaces where other.id != space.id {
                    let x = min(space.box.x.upperBound, other.box.x.upperBound) - max(space.box.x.lowerBound, other.box.x.lowerBound)
                    let z = min(space.box.z.upperBound, other.box.z.upperBound) - max(space.box.z.lowerBound, other.box.z.lowerBound)
                    #expect(min(x, z) < 1e-6, "\(type.id) \(space.unit.order) \(other.unit.order)")
                }
            }
        }
    }

    @Test func billCountsTheRooms() throws {
        let graph = PlanGraph(level: Layouts.two49.levels[0]), bill = FinishBill(graph, ceiling: 2.7)
        let floor = bill.amounts[.floor, default: 0] + bill.amounts[.floorTile, default: 0]
        #expect(floor < Layouts.two49.area && floor > Layouts.two49.area * 0.85)
        #expect(bill.amounts[.door] == 4 && bill.amounts[.entranceDoor] == 1)
        #expect(abs(bill.amounts[.window]! - 5.25) < 1e-9)
        #expect(bill.lines.allSatisfy { $0.quantity > 0 && $0.cost > .zero })
        var config = try config("sectional")
        let old = FinishBill(house: House(config: config))
        config.setBorder(after: try #require(House(config: config).units.first { $0.slot == 0 }), area: 2)
        #expect(FinishBill(house: House(config: config)) != old)
    }
}
