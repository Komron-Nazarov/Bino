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
    // Office floors in the catalogue version.
    var officeFloors = 0

    // Glass from the ground to the top on every side.
    public var isGlass: Bool { look.glass != nil }

    public var officeChoices: [Int] {
        guard allowsOffices else { return [] }
        return officeFloors > DemoRates.officeFloors ? Array(stride(from: 0, through: officeFloors, by: 5)) : Array(0...DemoRates.officeFloors)
    }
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

public enum GlassTint: String, CaseIterable, Codable, Sendable { case clear, blue, smoked, bronze }

public struct HouseLook: Equatable, Codable, Sendable {
    public var facade: String
    public var accent: String
    public var frame: String
    public var windows: WindowStyle
    public var roof: RoofStyle
    public var balconies: BalconyStyle
    public var shops: Bool
    // Only for houses of glass.
    public var glass: GlassTint?

    public init(
        facade: String, accent: String, frame: String = "MetalGraphite", windows: WindowStyle = .wide,
        roof: RoofStyle = .flat, balconies: BalconyStyle = .balcony, shops: Bool = false, glass: GlassTint? = nil
    ) {
        self.facade = facade
        self.accent = accent
        self.frame = frame
        self.windows = windows
        self.roof = roof
        self.balconies = balconies
        self.shops = shops
        self.glass = glass
    }
}

// One tall body: lobby, offices, flats and penthouses above each other with technical floors between them.
public struct Stack: Equatable, Sendable {
    public var size: Double
    public var floors: Int
    public var lobby: Int
    // Part of the floors right above the lobby that offices may take.
    public var officeShare = 0.0
    public var sides: [Side]
    public var mix: [String]
    public var topFloors: Int
    public var topSides: [Side]
    public var topMix: [String]
    // Every floor turns by this many degrees and is a little smaller than the one below.
    public var turn = 0.0
    public var taper = 1.0
}

// Metres. A type picks one arrangement; the numbers and layout mixes are data.
public enum Arrangement: Equatable, Sendable {
    case octagon(size: Double, floors: Int, mix: [String])
    case stack(Stack)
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

    // The side that is nearest to this one after a turn, counterclockwise from above.
    func turned(by degrees: Double) -> Side {
        let order: [Side] = [.south, .east, .north, .west], steps = Int((degrees / 90).rounded())
        return order[((order.firstIndex(of: self)! + steps) % 4 + 4) % 4]
    }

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
