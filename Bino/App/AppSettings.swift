import Foundation
import Observation

enum SceneQuality: String, CaseIterable { case auto, high, economy }

@MainActor
@Observable
final class AppSettings {
    var themeID: ThemeID {
        didSet { defaults.set(themeID.rawValue, forKey: Self.themeKey) }
    }

    var quality: SceneQuality {
        didSet { defaults.set(quality.rawValue, forKey: Self.qualityKey) }
    }
    var showsScene: Bool {
        didSet { defaults.set(!showsScene, forKey: Self.flatKey) }
    }

    @ObservationIgnored private let defaults: UserDefaults
    private static let themeKey = "theme"
    private static let qualityKey = "quality"
    private static let flatKey = "flat"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        quality = defaults.string(forKey: Self.qualityKey).flatMap(SceneQuality.init) ?? .auto
        showsScene = !defaults.bool(forKey: Self.flatKey)
        themeID = defaults.string(forKey: Self.themeKey).flatMap(ThemeID.init) ?? .limestone
    }
}
