import Testing
@testable import BinoCore

struct SunTests {
    @Test(arguments: [(6, 455), (3, 720), (12, 560)])
    func openSouthFacade(month: Int, expected: Int) {
        let minutes = Insolation.minutes(year: 2026, month: month, day: 21, facadeAzimuth: 180, floor: 1, hasNeighbour: false)
        #expect(abs(minutes - expected) <= 5, "\(minutes)")
    }

    @Test(arguments: [(3, 0), (6, 300), (9, 480), (12, 560)])
    func neighbourInWinter(floor: Int, expected: Int) {
        let minutes = Insolation.minutes(year: 2026, month: 12, day: 21, facadeAzimuth: 180, floor: floor)
        #expect(abs(minutes - expected) <= 5, "\(minutes)")
    }

    @Test func northFacadeInWinter() {
        #expect(Insolation.minutes(year: 2026, month: 12, day: 21, facadeAzimuth: 0, floor: 9) == 0)
    }

    @Test func noonSunIsInTheSouth() {
        let sun = SunPosition(year: 2026, month: 6, day: 21, minutes: 12 * 60 + 27)
        #expect(abs(sun.azimuth - 180) < 3)
        #expect(abs(sun.elevation - 74.9) < 0.3)
    }
}
