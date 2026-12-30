public struct LayoutRules: Equatable, Sendable {
    // SP 54.13330.2022, table 5.1
    public var minFlatArea = [1: 28.0, 2: 44, 3: 56]
    // SP 54.13330.2016, 5.7
    public var minCommonRoomInOneRoomFlat = 14.0
    public var minCommonRoom = 16.0
    public var minSingleBedroom = 8.0
    public var minDoubleBedroom = 10.0
    public var minKitchen = 8.0
    public var minKitchenInOneRoomFlat = 5.0
    public var minKitchenZone = 6.0
    // 5.8
    public var minCeiling = 2.7
    // SP 54.13330.2022, 7.13: window area to floor area
    public var windowShare = (1 / 8.0)...(1 / 5.5)

    public static let standard = LayoutRules()

    public func minFlatArea(rooms: Int) -> Double {
        minFlatArea[rooms] ?? (rooms > 3 ? minFlatArea[3] ?? 0 : 0)
    }
}
