// Demo data: none of these numbers come from the specification. Replace them with real price lists here.
public enum DemoRates {
    // Offices cost more per metre than flats, percent of the flat price.
    public static let officePricePercent = 120
    public static let officeFloors = 2

    // Somoni per unit of quantity, material and work together.
    public static func price(_ item: BillItem) -> Int {
        switch item {
        case .floor: 260
        case .floorTile: 340
        case .wallTile: 360
        case .paint: 75
        case .ceiling: 110
        case .skirting: 45
        case .door: 1_900
        case .entranceDoor: 4_800
        case .window: 1_450
        }
    }
}
