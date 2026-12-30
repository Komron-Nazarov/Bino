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

    var looksWithMotion: Bool {
        didSet { defaults.set(looksWithMotion, forKey: Self.motionKey) }
    }

    private(set) var isHot = false
    var isEconomy: Bool { quality == .economy || (quality == .auto && isHot) }

    @ObservationIgnored private let defaults: UserDefaults
    private static let themeKey = "theme"
    private static let qualityKey = "quality"
    private static let flatKey = "flat"
    private static let motionKey = "motionLook"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        quality = defaults.string(forKey: Self.qualityKey).flatMap(SceneQuality.init) ?? .auto
        looksWithMotion = defaults.bool(forKey: Self.motionKey)
        showsScene = !defaults.bool(forKey: Self.flatKey)
        themeID = defaults.string(forKey: Self.themeKey).flatMap(ThemeID.init) ?? .limestone
    }

    func watchTemperature() async {
        isHot = Self.isDeviceHot
        for await _ in NotificationCenter.default.notifications(named: ProcessInfo.thermalStateDidChangeNotification).map({ _ in () }) {
            isHot = Self.isDeviceHot
        }
    }

    private static var isDeviceHot: Bool {
        [.serious, .critical].contains(ProcessInfo.processInfo.thermalState)
    }
}
