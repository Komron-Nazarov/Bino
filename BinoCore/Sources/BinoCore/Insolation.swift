import Foundation

public enum Insolation {
    public static let stepMinutes = 5

    public static func windowHeight(floor: Int) -> Double { House.floorHeight * Double(floor - 1) + 1.5 }

    // Minutes of direct sun per day. The neighbour stands south of the house, so it shades only southern windows.
    public static func minutes(
        year: Int, month: Int, day: Int, facadeAzimuth: Double, floor: Int, hasNeighbour: Bool = true
    ) -> Int {
        stride(from: 0, to: 24 * 60, by: stepMinutes).filter {
            isLit(
                SunPosition(year: year, month: month, day: day, minutes: Double($0)),
                facadeAzimuth: facadeAzimuth, floor: floor, hasNeighbour: hasNeighbour
            )
        }.count * stepMinutes
    }

    public static func isLit(_ sun: SunPosition, facadeAzimuth: Double, floor: Int, hasNeighbour: Bool = true) -> Bool {
        guard sun.elevation > 0, angle(sun.azimuth, facadeAzimuth) < 90 else { return false }
        guard hasNeighbour, angle(facadeAzimuth, 180) < 45 else { return true }
        let obstacle = atan((House.neighbourHeight - windowHeight(floor: floor)) / House.neighbourDistance) * 180 / .pi
        return !(angle(sun.azimuth, 180) < 60 && sun.elevation < obstacle)
    }

    static func angle(_ a: Double, _ b: Double) -> Double {
        let difference = abs(a - b).truncatingRemainder(dividingBy: 360)
        return min(difference, 360 - difference)
    }
}
