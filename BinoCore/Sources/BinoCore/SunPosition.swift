import Foundation

public struct SunPosition: Equatable, Sendable {
    // Degrees; azimuth is clockwise from north.
    public let azimuth: Double
    public let elevation: Double

    public struct Place: Equatable, Sendable {
        public let latitude: Double
        public let longitude: Double
        public let utcOffset: Double

        public static let dushanbe = Place(latitude: 38.56, longitude: 68.78, utcOffset: 5)
    }

    // NOAA solar calculator, without refraction.
    public init(year: Int, month: Int, day: Int, minutes: Double, place: Place = .dushanbe) {
        let julian = Self.julianDay(year: year, month: month, day: day) + (minutes / 60 - place.utcOffset) / 24
        let t = (julian - 2_451_545) / 36_525
        let meanLongitude = (280.46646 + t * (36_000.76983 + t * 0.0003032)).truncatingRemainder(dividingBy: 360)
        let anomaly = 357.52911 + t * (35_999.05029 - 0.0001537 * t)
        let eccentricity = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
        let centre = Self.sine(anomaly) * (1.914602 - t * (0.004817 + 0.000014 * t))
            + Self.sine(2 * anomaly) * (0.019993 - 0.000101 * t) + Self.sine(3 * anomaly) * 0.000289
        let node = 125.04 - 1_934.136 * t
        let longitude = meanLongitude + centre - 0.00569 - 0.00478 * Self.sine(node)
        let obliquity = 23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
            + 0.00256 * Self.cosine(node)
        let declination = asin(Self.sine(obliquity) * Self.sine(longitude))
        let y = pow(tan(obliquity / 2 * .pi / 180), 2)
        let equation = 4 * 180 / .pi * (
            y * Self.sine(2 * meanLongitude) - 2 * eccentricity * Self.sine(anomaly)
                + 4 * eccentricity * y * Self.sine(anomaly) * Self.cosine(2 * meanLongitude)
                - y * y / 2 * Self.sine(4 * meanLongitude) - 1.25 * eccentricity * eccentricity * Self.sine(2 * anomaly)
        )
        let hourAngle = (minutes + equation + 4 * place.longitude - 60 * place.utcOffset) / 4 - 180
        let latitude = place.latitude * .pi / 180
        let sineOfElevation = sin(latitude) * sin(declination) + cos(latitude) * cos(declination) * Self.cosine(hourAngle)
        elevation = asin(sineOfElevation) * 180 / .pi
        let angle = atan2(Self.sine(hourAngle), Self.cosine(hourAngle) * sin(latitude) - tan(declination) * cos(latitude))
        azimuth = (angle * 180 / .pi + 180 + 360).truncatingRemainder(dividingBy: 360)
    }

    private static func sine(_ degrees: Double) -> Double { sin(degrees * .pi / 180) }
    private static func cosine(_ degrees: Double) -> Double { cos(degrees * .pi / 180) }

    private static func julianDay(year: Int, month: Int, day: Int) -> Double {
        let shift = month <= 2 ? 1 : 0
        let y = Double(year - shift), m = Double(month + 12 * shift)
        let century = floor(y / 100)
        return floor(365.25 * (y + 4_716)) + floor(30.6001 * (m + 1)) + Double(day) + 2 - century + floor(century / 4) - 1_524.5
    }
}
