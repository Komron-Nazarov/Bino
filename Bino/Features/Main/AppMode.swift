enum Role: String, CaseIterable, Identifiable {
    case developer, buyer

    var id: Self { self }
}

enum AppMode: String, CaseIterable, Identifiable {
    case project, construction, sales, apartment

    var id: Self { self }

    var symbol: String {
        switch self {
        case .project: Symbols.building
        case .construction: Symbols.construction
        case .sales: Symbols.grid
        case .apartment: Symbols.door
        }
    }
}
