public enum Risk: String, CaseIterable, Codable, Sendable {
    case permitDelay, materials, slowSales

    static let delayMonths = 2
    static let materialsPercent: Int64 = 112
    static let slowMonths = 4...9

    static func slowed(_ pace: Int) -> Int { max(1, pace * 6 / 10) }
}
