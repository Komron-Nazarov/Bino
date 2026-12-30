public struct HouseType: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let summary: String
    public let floors: FloorRule
    public let sections: SectionRule?
    public let arrangement: Arrangement
    public let area: Int
    public let price: Int
    public let cost: Int
    public let ownFunds: Money
    public let salesPace: Int
    public let premises: Premises?
    public let look: HouseLook
    public let allowsShops: Bool
}

public enum FloorRule: Equatable, Sendable {
    case fixed
    case adjustable(ClosedRange<Int>)
}

public struct SectionRule: Equatable, Sendable {
    public let standard: Int
    public let range: ClosedRange<Int>
}

public struct Premises: Equatable, Sendable {
    public let count: Int
    public let area: Int
    public let price: Int
}

public enum WindowStyle: String, CaseIterable, Codable, Sendable { case narrow, wide, panoramic }
public enum RoofStyle: String, CaseIterable, Codable, Sendable { case flat, garden, pitched }
public enum BalconyStyle: String, CaseIterable, Codable, Sendable { case none, balcony, loggia, ring }

public struct HouseLook: Equatable, Codable, Sendable {
    public var facade: String
    public var accent: String
    public var frame: String
    public var windows: WindowStyle
    public var roof: RoofStyle
    public var balconies: BalconyStyle
    public var shops: Bool

    public init(
        facade: String, accent: String, frame: String = "MetalGraphite", windows: WindowStyle = .wide,
        roof: RoofStyle = .flat, balconies: BalconyStyle = .balcony, shops: Bool = false
    ) {
        self.facade = facade
        self.accent = accent
        self.frame = frame
        self.windows = windows
        self.roof = roof
        self.balconies = balconies
        self.shops = shops
    }
}

// Metres. A type picks one arrangement; the numbers and layout mixes are data.
public enum Arrangement: Equatable, Sendable {
    case octagon(size: Double, floors: Int, mix: [String])
    case row(width: Double, depth: Double, floors: [Int], sides: [Side], mix: [String])
    case houses(width: Double, depth: Double, floors: Int, layout: String)
    case courtyard(length: Double, depth: Double, floors: [Int], mix: [String])
    case corner(front: Double, wing: Double, depth: Double, floors: Int, frontMix: [String], wingMix: [String])
    case podium(width: Double, depth: Double, floors: Int, towerSize: Double, towerFloors: Int, mix: [String])
    case arc(radius: Double, width: Double, depth: Double, floors: [Int], layout: String)
    case arch(towerSize: Double, gap: Double, floors: Int, bridgeFloors: Int, towerMix: [String], bridgeMix: [String])
}

public enum Side: String, CaseIterable, Codable, Sendable {
    case south, west, north, east

    // Degrees clockwise from north.
    public var azimuth: Double {
        switch self {
        case .north: 0
        case .east: 90
        case .south: 180
        case .west: 270
        }
    }
}
