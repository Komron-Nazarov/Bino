import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class AppSettings {
    var themeID: ThemeID {
        didSet { defaults.set(themeID.rawValue, forKey: Self.themeKey) }
    }

    var quality: GraphicsQuality {
        didSet { defaults.set(quality.rawValue, forKey: Self.qualityKey) }
    }

    // Drops one level while the phone is hot.
    var coolsDown: Bool {
        didSet { defaults.set(!coolsDown, forKey: Self.steadyKey) }
    }

    // Effects switched off one by one, "reflections,glow".
    var disabled: GraphicsFeatures {
        didSet { defaults.set(disabled.names, forKey: Self.disabledKey) }
    }

    var showsScene: Bool {
        didSet { defaults.set(!showsScene, forKey: Self.flatKey) }
    }

    var looksWithMotion: Bool {
        didSet { defaults.set(looksWithMotion, forKey: Self.motionKey) }
    }

    var usesJoystick: Bool {
        didSet { defaults.set(usesJoystick, forKey: Self.joystickKey) }
    }

    var neighbours: NeighbourMode {
        didSet { defaults.set(neighbours.rawValue, forKey: Self.neighboursKey) }
    }

    var seenHints: Set<AppMode> {
        didSet { defaults.set(seenHints.map(\.rawValue).sorted().joined(separator: ","), forKey: Self.hintsKey) }
    }

    // What the phone is set to; the theme «Как в системе» follows it.
    var systemScheme = ColorScheme(UITraitCollection.current.userInterfaceStyle) ?? .light

    private(set) var isHot = false
    var graphics: GraphicsFeatures { (coolsDown && isHot ? quality.lower : quality).features.subtracting(disabled) }

    @ObservationIgnored private let defaults: UserDefaults
    private static let themeKey = "theme"
    private static let qualityKey = "graphics"
    private static let oldQualityKey = "quality"
    private static let steadyKey = "steadyGraphics"
    private static let disabledKey = "off"
    private static let flatKey = "flat"
    private static let motionKey = "motionLook"
    private static let hintsKey = "hints"
    private static let neighboursKey = "neighbours"
    private static let joystickKey = "joystick"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Earlier versions had automatic, high and economy.
        let old = defaults.string(forKey: Self.oldQualityKey)
        quality = defaults.string(forKey: Self.qualityKey).flatMap(GraphicsQuality.init) ?? (old == "economy" ? .low : .high)
        coolsDown = defaults.object(forKey: Self.steadyKey) == nil ? old != "high" : !defaults.bool(forKey: Self.steadyKey)
        disabled = GraphicsFeatures(names: defaults.string(forKey: Self.disabledKey) ?? "")
        seenHints = Set((defaults.string(forKey: Self.hintsKey) ?? "").split(separator: ",").compactMap { AppMode(rawValue: String($0)) })
        neighbours = defaults.string(forKey: Self.neighboursKey).flatMap(NeighbourMode.init) ?? .auto
        usesJoystick = defaults.bool(forKey: Self.joystickKey)
        looksWithMotion = defaults.bool(forKey: Self.motionKey)
        showsScene = !defaults.bool(forKey: Self.flatKey)
        themeID = ThemeID(saved: defaults.string(forKey: Self.themeKey))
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
