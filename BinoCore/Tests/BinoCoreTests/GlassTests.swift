import Foundation
import Testing
@testable import BinoCore

struct GlassTests {
    private func config(_ id: String, floors: Int? = nil) throws -> ProjectConfig {
        var config = ProjectConfig(type: try #require(Catalog.type(id)))
        if let floors { config.maxFloors = floors }
        return config
    }

    @Test func newHousesComeBesidesTheOldOnes() {
        #expect(Catalog.glass.map(\.id) == ["skyscraper", "glassHouse", "spiral"])
        #expect(Catalog.glass.allSatisfy(\.isGlass) && !Catalog.all.contains(where: \.isGlass))
        #expect(Set((Catalog.all + Catalog.glass).map(\.id)).count == 15)
    }

    @Test(arguments: [("skyscraper", 584, 160, 100), ("glassHouse", 68, 16, 12), ("spiral", 336, 0, 60)])
    func unitCounts(id: String, flats: Int, offices: Int, floors: Int) throws {
        let house = House(config: try config(id))
        #expect(house.units.count == flats)
        #expect(house.offices.count == offices)
        #expect(house.maxFloors == floors && house.maxFloors == house.type.arrangement.standardMaxFloors)
        #expect(house.units.map(\.number) == Array(1...flats))
        #expect(house.spaces.allSatisfy { Layouts.layout($0.layoutID) != nil })
        let average = house.units.compactMap { Layouts.layout($0.layoutID)?.area }.reduce(0, +) / Double(flats)
        #expect(abs(average - Double(house.type.area)) / Double(house.type.area) < 0.05, "\(average)")
    }

    @Test(arguments: [("skyscraper", 40), ("skyscraper", 70), ("skyscraper", 100), ("spiral", 40), ("spiral", 60), ("spiral", 80), ("glassHouse", 8), ("glassHouse", 30)])
    func everyHeightWorks(id: String, floors: Int) throws {
        let plan = ProjectPlan(config: try config(id, floors: floors), startYear: 2026), house = plan.house, handover = plan.schedule.handoverMonth
        #expect(house.maxFloors == floors)
        // Zones follow each other without gaps, and every one has floors.
        if house.parts[0].shape == .rounded {
            #expect(house.parts[0].baseFloor == 0 && zip(house.parts, house.parts.dropFirst()).allSatisfy { $0.topFloor == $1.baseFloor })
            #expect(zip(house.parts, house.parts.dropFirst()).allSatisfy { abs($0.width * pow($0.taper, Double($0.floors)) - $1.width) < 1e-9 })
            #expect(house.purpose(of: house.parts[0], floor: 1) == .shop)
        }
        #expect(house.parts.allSatisfy { $0.floors > 0 })
        #expect(plan.schedule.spans.allSatisfy { $0.duration > 0 })
        #expect(handover == 3 + 1 + 2 + (floors + 1) / 2 + 1 + 3 + 2 + 1)
        #expect(plan.timeline.lastMonth == handover + Timeline.monthsAfterHandover)
        #expect(plan.cash.months.count == handover + 1)
        #expect(plan.cash.budget > .zero && plan.cash.revenue > .zero)
        #expect(plan.cash.costs == plan.cash.budget)
        #expect(plan.cash.unsold >= 0)
        var built = 0, sold = 0
        for month in 0...plan.timeline.lastMonth {
            let state = plan.state(at: month)
            #expect((0...1).contains(state.readiness) && state.soldUnits >= sold && state.floorsBuilt.reduce(0, +) >= built)
            (built, sold) = (state.floorsBuilt.reduce(0, +), state.soldUnits)
        }
        #expect(built == house.parts.reduce(0) { $0 + $1.floors })
        #expect(plan.units(at: handover).allSatisfy { $0.price > .zero })
        let shown = house.offices.map(\.shownNumber)
        #expect(Set(shown).count == shown.count && zip(house.offices, shown).allSatisfy { $1 / 100 == $0.floor })
    }

    // A loan closes the gaps and every house ends with some profit.
    @Test(arguments: [("skyscraper", 40), ("skyscraper", 70), ("skyscraper", 100), ("spiral", 60), ("glassHouse", 12)])
    func moneyAddsUp(id: String, floors: Int) throws {
        let result = CashModel(house: House(config: try config(id, floors: floors)), financing: .credit).run()
        #expect(!result.hasGap && result.profit > .zero)
    }

    @Test(arguments: [1, 40, 70, 100]) func sunReachesHighFloors(floor: Int) {
        let year = 2026
        let shaded = Insolation.minutes(year: year, month: 12, day: 22, facadeAzimuth: 180, floor: floor), open = Insolation.minutes(year: year, month: 12, day: 22, facadeAzimuth: 180, floor: floor, hasNeighbour: false)
        #expect(shaded >= 0 && shaded <= open && open < 24 * 60)
        #expect(floor == 1 ? shaded < open : shaded == open)
    }

    @Test func turnedFloorsLookWhereTheyTurn() throws {
        let house = House(config: try config("spiral"))
        for unit in house.units {
            let place = try #require(UnitPlace(unit, in: house))
            #expect(Insolation.angle(place.azimuth, unit.facing.azimuth) <= 45 + 1e-6)
            #expect(hypot(place.facade.x, place.facade.z) < 22)
        }
        #expect(Set(house.units.filter { $0.side == .south }.map(\.facing)).count > 1)
        #expect(House(config: try config("skyscraper")).units.allSatisfy { $0.facing == $0.side })
    }

    @Test(arguments: ["skyscraper", "glassHouse", "spiral"]) func floorPlansHoldEveryFlat(id: String) throws {
        let house = House(config: try config(id))
        for part in house.parts where !part.sides.isEmpty {
            for floor in [part.baseFloor + 1, part.topFloor] {
                let plan = FloorPlan(house: house, part: part, floor: floor)
                #expect(plan.spaces.count == part.sides.count)
                if part.shape == .rounded { #expect(plan.lifts == max(2, (house.maxFloors + 9) / 10)) }
                for space in plan.spaces {
                    #expect(abs(space.box.x.lowerBound) <= plan.width / 2 + 1e-6 && abs(space.box.z.lowerBound) <= plan.depth / 2 + 1e-6)
                    #expect(space.box.x.upperBound - space.box.x.lowerBound > 3 && space.box.z.upperBound - space.box.z.lowerBound > 3)
                    for other in plan.spaces where other.id != space.id {
                        let x = min(space.box.x.upperBound, other.box.x.upperBound) - max(space.box.x.lowerBound, other.box.x.lowerBound)
                        let z = min(space.box.z.upperBound, other.box.z.upperBound) - max(space.box.z.lowerBound, other.box.z.lowerBound)
                        #expect(min(x, z) < 1e-6, "\(id) \(space.unit.order) \(other.unit.order)")
                    }
                }
            }
        }
    }

    @Test(arguments: ["skyscraper", "glassHouse", "spiral"]) func commonWallMovesAndKeepsTheFloor(id: String) throws {
        var project = try config(id)
        let before = House(config: project), unit = try #require(before.units.last { before.neighbour(of: $0, at: .right) != nil })
        let other = try #require(before.neighbour(of: unit, at: .right))
        project.setBorder(after: unit, area: 2)
        let after = House(config: project)
        #expect(abs(after.area(of: unit) - before.area(of: unit) - 2) < 1e-9)
        #expect(abs(after.area(of: other) - before.area(of: other) + 2) < 1e-9)
    }

    @Test(arguments: GlassTint.allCases) func tintChangesOnlyTheLook(tint: GlassTint) throws {
        let usual = try config("glassHouse")
        var other = usual
        other.look.glass = tint
        let (a, b) = (House(config: usual), House(config: other))
        #expect(a.units == b.units && a.parts == b.parts && CashModel(house: a).run() == CashModel(house: b).run())
    }

    @Test func projectsSavedBeforeGlassStillOpen() throws {
        let data = try JSONEncoder().encode(try config("tower"))
        #expect(!String(decoding: data, as: UTF8.self).contains("glass"))
        #expect(try JSONDecoder().decode(ProjectConfig.self, from: data) == config("tower"))
    }

    @Test(arguments: Layouts.all) func glazedWindowsFillTheirWalls(layout: Layout) {
        for level in layout.levels {
            let plan = PlanGraph(level: level), glazed = plan.glazed()
            #expect(plan.openings.filter { $0.kind != .window } == glazed.openings.filter { $0.kind != .window })
            for window in glazed.openings where window.kind == .window {
                let length = glazed.segment(glazed.wall(window.wall)!).length
                #expect(window.width < length && window.width > length - 0.4)
            }
        }
    }
}
