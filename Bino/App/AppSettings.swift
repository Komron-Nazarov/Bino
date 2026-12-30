import Foundation
import Observation

@MainActor
@Observable
final class AppSettings {
    var themeID: ThemeID {
        didSet { defaults.set(themeID.rawValue, forKey: Self.themeKey) }
    }

    @ObservationIgnored private let defaults: UserDefaults
    private static let themeKey = "theme"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        themeID = defaults.string(forKey: Self.themeKey).flatMap(ThemeID.init) ?? .limestone
    }
}
