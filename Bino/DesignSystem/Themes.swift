import SwiftUI

// White glass with ink by day, deep ink blue with ivory in the evening.
enum ThemeID: String, CaseIterable, Identifiable {
    case system, day, evening

    var id: Self { self }
    var assetFolder: String { self == .evening ? "Evening" : "Day" }

    // Earlier versions had eight themes; the dark ones become the evening.
    init(saved: String?) {
        self = switch saved {
        case "graphite", "night": .evening
        default: saved.flatMap(ThemeID.init) ?? .system
        }
    }

    func resolved(for scheme: ColorScheme) -> ThemeID {
        self == .system ? (scheme == .dark ? .evening : .day) : self
    }

    var forcedScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .day: .light
        case .evening: .dark
        }
    }
}
