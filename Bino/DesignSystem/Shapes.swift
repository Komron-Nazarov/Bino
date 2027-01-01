import SwiftUI

enum Shapes {
    static let panel = rounded(Metrics.Radius.panel)
    static let card = rounded(Metrics.Radius.card)
    static let cell = rounded(Metrics.cellRadius)
    static let icon = rounded(Metrics.Radius.icon)
    static let button = rounded(Metrics.Radius.button)
    static let iconButton = rounded(Metrics.Radius.iconButton)
    static let track = rounded(Metrics.Radius.track)
    static let thumb = rounded(Metrics.Radius.thumb)
    static let tag = rounded(Metrics.Radius.tag)
    static let round = Circle()

    private static func rounded(_ radius: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }
}
