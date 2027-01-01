public enum RoomKind: String, CaseIterable, Codable, Sendable {
    case kitchenLiving, living, kitchen, bedroom, bathroom, hall, storage, stairs
    case workspace, meeting, reception, officeKitchen

    public var isHabitable: Bool {
        switch self {
        case .kitchenLiving, .living, .kitchen, .bedroom: true
        case .bathroom, .hall, .storage, .stairs, .workspace, .meeting, .reception, .officeKitchen: false
        }
    }
}

public struct RoomWindow: Equatable, Codable, Sendable {
    public let width: Double
    public let height: Double
    public var area: Double { width * height }

    public init(_ width: Double, _ height: Double) {
        self.width = width
        self.height = height
    }
}

// Metres. Windows look towards positive z, the entrance is on the opposite side.
public struct LayoutRoom: Equatable, Codable, Sendable {
    public let kind: RoomKind
    public let x: ClosedRange<Double>
    public let z: ClosedRange<Double>
    public let window: RoomWindow?
    public let kitchenZone: Double?

    public init(
        _ kind: RoomKind, x: ClosedRange<Double>, z: ClosedRange<Double>,
        window: RoomWindow? = nil, kitchenZone: Double? = nil
    ) {
        self.kind = kind
        self.x = x
        self.z = z
        self.window = window
        self.kitchenZone = kitchenZone
    }

    public var width: Double { x.upperBound - x.lowerBound }
    public var depth: Double { z.upperBound - z.lowerBound }
    public var area: Double { width * depth }
}

public struct LayoutDoor: Equatable, Codable, Sendable {
    public let from: Int
    public let to: Int

    public init(_ from: Int, _ to: Int) {
        self.from = from
        self.to = to
    }
}

public struct LayoutLevel: Equatable, Codable, Sendable {
    public let rooms: [LayoutRoom]
    public let doors: [LayoutDoor]
    // Room that opens to the stairwell or the street, nil on upper levels.
    public let entrance: Int?

    public init(rooms: [LayoutRoom], doors: [LayoutDoor], entrance: Int? = nil) {
        self.rooms = rooms
        self.doors = doors
        self.entrance = entrance
    }

    public var area: Double { rooms.reduce(0) { $0 + $1.area } }
}

public struct Layout: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let roomCount: Int
    public let ceiling: Double
    public let levels: [LayoutLevel]

    public init(id: String, title: String, roomCount: Int, ceiling: Double = 2.7, levels: [LayoutLevel]) {
        self.id = id
        self.title = title
        self.roomCount = roomCount
        self.ceiling = ceiling
        self.levels = levels
    }

    public var area: Double { levels.reduce(0) { $0 + $1.area } }
}

public enum Layouts {
    public static let all: [Layout] = [one36, two49, two55, three72, four110, house150, villa320]

    private static let offices = Dictionary(uniqueKeysWithValues: all.compactMap(office).map { ($0.id, $0) })

    public static func layout(_ id: String) -> Layout? { all.first { $0.id == id } ?? offices[id] }

    public static let one36 = Layout(id: "1k-36", title: "1к-36", roomCount: 1, levels: [
        LayoutLevel(
            rooms: [
                LayoutRoom(.living, x: 0...3.9, z: 2.4...6.0, window: RoomWindow(1.6, 1.5)),
                LayoutRoom(.kitchen, x: 3.9...6.6, z: 2.4...6.0, window: RoomWindow(1.1, 1.5)),
                LayoutRoom(.bathroom, x: 0...2.4, z: 0.6...2.4),
                LayoutRoom(.hall, x: 2.4...6.6, z: 0.6...2.4)
            ],
            doors: [LayoutDoor(3, 0), LayoutDoor(3, 1), LayoutDoor(3, 2)], entrance: 3
        )
    ])

    public static let two49 = Layout(id: "2k-49", title: "2к-49", roomCount: 2, levels: [
        LayoutLevel(
            rooms: [
                LayoutRoom(.kitchenLiving, x: 0...4.8, z: 3.0...6.6, window: RoomWindow(2.0, 1.5), kitchenZone: 6),
                LayoutRoom(.bedroom, x: 4.8...8.4, z: 3.0...6.6, window: RoomWindow(1.5, 1.5)),
                LayoutRoom(.bathroom, x: 6.0...8.4, z: 0.8...3.0),
                LayoutRoom(.hall, x: 2.0...6.0, z: 0.8...3.0),
                LayoutRoom(.storage, x: 0...2.0, z: 0.8...3.0)
            ],
            doors: [LayoutDoor(3, 0), LayoutDoor(3, 1), LayoutDoor(3, 2), LayoutDoor(3, 4)], entrance: 3
        )
    ])

    public static let two55 = Layout(id: "2k-55", title: "2к-55", roomCount: 2, levels: [
        LayoutLevel(
            rooms: [
                LayoutRoom(.kitchenLiving, x: 0...5.2, z: 3.0...6.8, window: RoomWindow(2.3, 1.5), kitchenZone: 7),
                LayoutRoom(.bedroom, x: 5.2...9.0, z: 3.0...6.8, window: RoomWindow(1.7, 1.5)),
                LayoutRoom(.bathroom, x: 6.6...9.0, z: 0.7...3.0),
                LayoutRoom(.hall, x: 2.2...6.6, z: 0.7...3.0),
                LayoutRoom(.storage, x: 0...2.2, z: 0.7...3.0)
            ],
            doors: [LayoutDoor(3, 0), LayoutDoor(3, 1), LayoutDoor(3, 2), LayoutDoor(3, 4)], entrance: 3
        )
    ])

    public static let three72 = Layout(id: "3k-72", title: "3к-72", roomCount: 3, levels: [
        LayoutLevel(
            rooms: [
                LayoutRoom(.kitchenLiving, x: 0...5.0, z: 3.2...6.8, window: RoomWindow(2.1, 1.5), kitchenZone: 6.5),
                LayoutRoom(.bedroom, x: 5.0...8.5, z: 3.2...6.8, window: RoomWindow(1.5, 1.5)),
                LayoutRoom(.bedroom, x: 8.5...11.6, z: 3.2...6.8, window: RoomWindow(1.3, 1.5)),
                LayoutRoom(.bathroom, x: 9.5...11.6, z: 0.6...3.2),
                LayoutRoom(.hall, x: 3.9...9.5, z: 0.6...3.2),
                LayoutRoom(.bathroom, x: 2.4...3.9, z: 0.6...3.2),
                LayoutRoom(.storage, x: 0...2.4, z: 0.6...3.2)
            ],
            doors: [
                LayoutDoor(4, 0), LayoutDoor(4, 1), LayoutDoor(4, 2), LayoutDoor(4, 3), LayoutDoor(4, 5), LayoutDoor(0, 6)
            ],
            entrance: 4
        )
    ])

    public static let four110 = Layout(id: "4k-110", title: "4к-110", roomCount: 4, ceiling: 3.0, levels: [
        LayoutLevel(
            rooms: [
                LayoutRoom(.kitchenLiving, x: 0...5.6, z: 3.4...7.8, window: RoomWindow(2.9, 1.5), kitchenZone: 9),
                LayoutRoom(.bedroom, x: 5.6...8.4, z: 3.4...7.8, window: RoomWindow(1.4, 1.5)),
                LayoutRoom(.bedroom, x: 8.4...11.2, z: 3.4...7.8, window: RoomWindow(1.4, 1.5)),
                LayoutRoom(.bedroom, x: 11.2...14.0, z: 3.4...7.8, window: RoomWindow(1.4, 1.5)),
                LayoutRoom(.storage, x: 0...2.4, z: 0...3.4),
                LayoutRoom(.storage, x: 2.4...4.0, z: 0...3.4),
                LayoutRoom(.hall, x: 4.0...7.0, z: 0...2.0),
                LayoutRoom(.hall, x: 4.0...12.2, z: 2.0...3.4),
                LayoutRoom(.bathroom, x: 7.0...9.6, z: 0...2.0),
                LayoutRoom(.bathroom, x: 9.6...12.2, z: 0...2.0),
                LayoutRoom(.storage, x: 12.2...14.0, z: 0...3.4)
            ],
            doors: [
                LayoutDoor(6, 7), LayoutDoor(7, 0), LayoutDoor(7, 1), LayoutDoor(7, 2), LayoutDoor(7, 3),
                LayoutDoor(0, 4), LayoutDoor(6, 5), LayoutDoor(7, 8), LayoutDoor(7, 9), LayoutDoor(3, 10)
            ],
            entrance: 6
        )
    ])

    public static let house150 = Layout(id: "house-150", title: "Дом 150", roomCount: 5, levels: [
        LayoutLevel(
            rooms: [
                LayoutRoom(.kitchenLiving, x: 0...6.0, z: 3.8...8.4, window: RoomWindow(3.2, 1.5), kitchenZone: 9),
                LayoutRoom(.stairs, x: 0...2.2, z: 0...3.8),
                LayoutRoom(.hall, x: 2.2...4.2, z: 0...3.8),
                LayoutRoom(.bathroom, x: 4.2...6.0, z: 0...3.8)
            ],
            doors: [LayoutDoor(2, 0), LayoutDoor(2, 1), LayoutDoor(2, 3)], entrance: 2
        ),
        house150Bedrooms,
        house150Bedrooms
    ])

    private static let house150Bedrooms = LayoutLevel(
        rooms: [
            LayoutRoom(.bedroom, x: 0...3.2, z: 3.8...8.4, window: RoomWindow(1.7, 1.5)),
            LayoutRoom(.bedroom, x: 3.2...6.0, z: 3.8...8.4, window: RoomWindow(1.5, 1.5)),
            LayoutRoom(.stairs, x: 0...2.2, z: 0...3.8),
            LayoutRoom(.hall, x: 2.2...4.2, z: 0...3.8),
            LayoutRoom(.bathroom, x: 4.2...6.0, z: 0...3.8)
        ],
        doors: [LayoutDoor(3, 0), LayoutDoor(3, 1), LayoutDoor(3, 2), LayoutDoor(3, 4)]
    )

    public static let villa320 = Layout(id: "villa-320", title: "Вилла 320", roomCount: 5, ceiling: 3.0, levels: [
        LayoutLevel(
            rooms: [
                LayoutRoom(.kitchenLiving, x: 0...9.6, z: 5.0...10.0, window: RoomWindow(3.5, 2.4), kitchenZone: 14),
                LayoutRoom(.bedroom, x: 9.6...16.0, z: 5.0...10.0, window: RoomWindow(2.3, 2.4)),
                LayoutRoom(.storage, x: 0...3.0, z: 0...5.0),
                LayoutRoom(.stairs, x: 3.0...6.0, z: 0...3.6),
                LayoutRoom(.hall, x: 3.0...6.0, z: 3.6...5.0),
                LayoutRoom(.hall, x: 6.0...11.0, z: 0...5.0),
                LayoutRoom(.bathroom, x: 11.0...13.5, z: 0...5.0),
                LayoutRoom(.storage, x: 13.5...16.0, z: 0...5.0)
            ],
            doors: [
                LayoutDoor(5, 0), LayoutDoor(5, 1), LayoutDoor(0, 2), LayoutDoor(4, 3), LayoutDoor(5, 4),
                LayoutDoor(5, 6), LayoutDoor(1, 7)
            ],
            entrance: 5
        ),
        LayoutLevel(
            rooms: [
                LayoutRoom(.bedroom, x: 0...5.0, z: 5.0...10.0, window: RoomWindow(1.8, 2.4)),
                LayoutRoom(.bedroom, x: 5.0...10.5, z: 5.0...10.0, window: RoomWindow(2.0, 2.4)),
                LayoutRoom(.bedroom, x: 10.5...16.0, z: 5.0...10.0, window: RoomWindow(2.0, 2.4)),
                LayoutRoom(.bathroom, x: 0...3.0, z: 0...5.0),
                LayoutRoom(.stairs, x: 3.0...6.0, z: 0...3.6),
                LayoutRoom(.hall, x: 3.0...12.0, z: 3.6...5.0),
                LayoutRoom(.bathroom, x: 6.0...9.0, z: 0...3.6),
                LayoutRoom(.storage, x: 9.0...12.0, z: 0...3.6),
                LayoutRoom(.bathroom, x: 12.0...16.0, z: 0...5.0)
            ],
            doors: [
                LayoutDoor(5, 0), LayoutDoor(5, 1), LayoutDoor(5, 2), LayoutDoor(0, 3), LayoutDoor(5, 4),
                LayoutDoor(5, 6), LayoutDoor(5, 7), LayoutDoor(2, 8)
            ]
        )
    ])
}
