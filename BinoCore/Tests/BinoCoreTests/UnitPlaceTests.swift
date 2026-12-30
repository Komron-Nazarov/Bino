import Foundation
import Testing
@testable import BinoCore

struct UnitPlaceTests {
    @Test func windowsStandOnTheFacade() throws {
        let house = House(config: ProjectConfig(type: try #require(Catalog.type("sectional"))))
        for unit in house.units {
            let place = try #require(UnitPlace(unit, in: house))
            let part = house.parts[unit.part]
            #expect(abs(abs(place.facade.z - part.z) - part.depth / 2) < 1e-9)
            #expect(abs(place.facade.x - part.x) < part.width / 2)
            #expect(abs(place.azimuth - unit.side.azimuth) < 1e-9)
        }
    }

    @Test func planTurnsWithTheSide() throws {
        let house = House(config: ProjectConfig(type: try #require(Catalog.type("courtyard"))))
        let bounds = (min: Point(0, 0), max: Point(8, 6))
        for unit in house.units {
            let place = try #require(UnitPlace(unit, in: house))
            let inside = place.world(Point(4, 0), bounds: bounds)
            #expect(place.world(Point(4, 6), bounds: bounds).distance(to: place.facade) < 1e-9)
            // The entrance side is deeper in the house than the window side.
            let part = house.parts[unit.part]
            let isAcross = unit.side == .east || unit.side == .west
            let depth = isAcross ? abs(inside.x - part.x) : abs(inside.z - part.z)
            #expect(depth < (isAcross ? part.width : part.depth) / 2)
        }
    }

    @Test func turnedPartsTurnTheirFlats() throws {
        let house = House(config: ProjectConfig(type: try #require(Catalog.type("wave"))))
        let azimuths = house.units.compactMap { UnitPlace($0, in: house)?.azimuth }
        #expect(azimuths.min()! < 175 && azimuths.max()! > 185)
    }

    @Test(arguments: Layouts.all) func tourVisitsEveryRoom(layout: Layout) throws {
        for level in layout.levels {
            let map = WalkMap(PlanGraph(level: level))
            let start = try #require(map.rooms.first).label
            let tour = map.tour(from: start)
            #expect(map.rooms.allSatisfy { room in tour.contains { $0.distance(to: room.label) < 1e-6 } })
        }
    }
}
