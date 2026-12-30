import Testing
import Foundation
@testable import BinoCore

// Every flat needs open air in front of its windows.
@Test(arguments: Catalog.all)
func windowsLookOutside(type: HouseType) throws {
    let house = House(config: ProjectConfig(type: type))
    var covered: [Int] = []
    for unit in house.units {
        let place = try #require(UnitPlace(unit, in: house)), angle = place.azimuth * .pi / 180
        let outside = place.facade + Point(sin(angle), -cos(angle)) * 3
        for part in house.parts where part.id != unit.part && unit.floor <= part.topFloor && unit.floor > part.baseFloor {
            let turn = part.rotation * .pi / 180, offset = outside - Point(part.x, part.z)
            let x = offset.x * cos(turn) - offset.z * sin(turn), z = offset.x * sin(turn) + offset.z * cos(turn)
            if abs(x) < part.width / 2, abs(z) < part.depth / 2 { covered.append(unit.number) }
        }
    }
    #expect(covered.isEmpty)
}
