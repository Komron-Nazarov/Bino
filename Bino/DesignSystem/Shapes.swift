import SwiftUI

enum Shapes {
    static let panel = rounded(Metrics.Radius.panel)
    static let card = rounded(Metrics.Radius.control)
    static let cell = rounded(Metrics.cellRadius)
    static let icon = rounded(Metrics.Radius.icon)
    static let button = Capsule()
    static let tag = Capsule()
    static let round = Circle()

    private static func rounded(_ radius: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }
}
