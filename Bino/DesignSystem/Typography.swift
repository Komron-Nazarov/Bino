import SwiftUI

enum Typography {
    // Headings are set in New York, everything else in San Francisco.
    static let display = Font.system(.largeTitle, design: .serif, weight: .medium)
    static let title = Font.system(.title2, design: .serif, weight: .medium)
    static let number = Font.system(.title3, design: .serif, weight: .medium)
    static let body = Font.body
    static let control = Font.subheadline.weight(.semibold)
    static let detail = Font.footnote.monospacedDigit()
    static let caption = Font.caption.weight(.medium)
    static let planLabel = Font.caption2.weight(.medium).monospacedDigit()

    static let minimumScale = 0.8
    static let tightScale = 0.7

    // Bars keep one line of labels; larger sizes use the long-press viewer.
    static let barLimit = DynamicTypeSize.xxxLarge
}
