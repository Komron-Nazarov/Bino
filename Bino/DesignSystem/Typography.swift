import SwiftUI

enum Typography {
    static let title = Font.title2.weight(.semibold)
    static let number = Font.title3.weight(.semibold).monospacedDigit()
    static let body = Font.body
    static let control = Font.subheadline.weight(.semibold)
    static let detail = Font.footnote.monospacedDigit()
    static let caption = Font.caption.weight(.medium)
    static let planLabel = Font.caption2.weight(.medium).monospacedDigit()

    static let minimumScale = 0.8

    // Bars keep one line of labels; larger sizes use the long-press viewer.
    static let barLimit = DynamicTypeSize.xxxLarge
}
