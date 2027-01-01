import SwiftUI

enum Motion {
    static let splashLead = Duration.seconds(0.5)
    static let splashHold = Duration.seconds(1.1)
    static let splashLimit = Duration.seconds(6)
    static let splashCheck = Duration.seconds(0.1)
    static let interfaceDuration = 0.3
    static let sceneDuration = 1.5
    static let openingDuration = 3.2
    static let flightDuration = 26.0
    static let photoLimit = Duration.seconds(2)
    static let entryDuration = 2.0
    static let crossing = Animation.easeInOut(duration: 0.28)
    static let simulationMonth = Duration.seconds(0.55)
    static let simulationFrame = Duration.milliseconds(33)

    static func interface(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : curve(interfaceDuration)
    }

    static func scene(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : curve(sceneDuration)
    }

    private static func curve(_ duration: Double) -> Animation {
        .timingCurve(0.65, 0, 0.35, 1, duration: duration)
    }
}
