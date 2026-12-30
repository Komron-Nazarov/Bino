import Testing
@testable import BinoCore

struct CatalogTests {
    @Test(arguments: [
        ("tower", 168), ("sectional", 152), ("slab", 272), ("courtyard", 240), ("cascade", 216), ("corner", 100),
        ("club", 20), ("townhouses", 7), ("villa", 1), ("podium", 144), ("wave", 132), ("arch", 136)
    ])
    func unitCounts(id: String, expected: Int) throws {
        let house = House(config: ProjectConfig(type: try #require(Catalog.type(id))))
        #expect(house.units.count == expected)
        #expect(Set(house.units.map(\.number)) == Set(1...expected))
    }

    @Test func everyTypeIsComplete() {
        #expect(Catalog.all.count == 12)
        #expect(Set(Catalog.all.map(\.id)).count == 12)
        for type in Catalog.all {
            let house = House(config: ProjectConfig(type: type))
            #expect(house.units.allSatisfy { Layouts.layout($0.layoutID) != nil })
            #expect(house.maxFloors == type.arrangement.standardMaxFloors)
        }
    }

    // The cash model uses the catalog area, so the flats on sale should stay close to it.
    @Test(arguments: Catalog.all)
    func flatsMatchCatalogArea(type: HouseType) {
        let areas = House(config: ProjectConfig(type: type)).units.compactMap { Layouts.layout($0.layoutID)?.area }
        let average = areas.reduce(0, +) / Double(areas.count)
        #expect(abs(average - Double(type.area)) / Double(type.area) < 0.05, "\(type.id): \(average)")
    }

    @Test func floorsAndSectionsStayInRange() throws {
        let type = try #require(Catalog.type("sectional"))
        var config = ProjectConfig(type: type)
        config.maxFloors = 99
        config.sections = 99
        let tall = House(config: config)
        #expect(tall.maxFloors == 16)
        #expect(tall.parts.count == 5)
        config.maxFloors = 1
        #expect(House(config: config).parts.allSatisfy { $0.floors == 9 })
    }

    @Test func shopsReplaceGroundFloorFlats() throws {
        var config = ProjectConfig(type: try #require(Catalog.type("sectional")))
        config.look.shops = true
        let house = House(config: config)
        #expect(house.units.count == 140)
        #expect(house.premises?.count == 12)
        #expect(house.units.allSatisfy { $0.floor > 1 })
        #expect(house.budget == Money(somoni: 46_816_000))
    }
}
