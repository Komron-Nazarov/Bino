import SwiftUI

enum ThemeID: String, CaseIterable, Identifiable {
    case limestone, concrete, sand, sage, terracotta, olive, graphite, night

    var id: Self { self }
    var assetFolder: String { rawValue.capitalized }
    var isDark: Bool { self == .graphite || self == .night }

    var darkPair: ThemeID? {
        switch self {
        case .limestone: .graphite
        case .concrete: .night
        default: nil
        }
    }

    func resolved(for scheme: ColorScheme) -> ThemeID {
        scheme == .dark ? darkPair ?? self : self
    }

    // Paired themes return nil so the view keeps receiving the system scheme.
    var forcedScheme: ColorScheme? {
        if darkPair != nil { return nil }
        return isDark ? .dark : .light
    }
}
