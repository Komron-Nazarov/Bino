enum Role: String, CaseIterable, Identifiable {
    case developer, buyer

    var id: Self { self }
}

enum AppMode: String, CaseIterable, Identifiable {
    case project, construction, sales, apartment

    var id: Self { self }

    var symbol: String {
        switch self {
        case .project: "building.2"
        case .construction: "hammer"
        case .sales: "square.grid.3x3"
        case .apartment: "door.left.hand.open"
        }
    }
}
