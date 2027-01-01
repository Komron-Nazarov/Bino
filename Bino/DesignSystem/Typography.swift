import SwiftUI
import UIKit

// Headings and figures are set in Spectral, everything else in Onest. All sizes follow Dynamic Type.
enum Typography {
    static let display = spectral(30, .largeTitle)
    static let price = spectral(30, .title).monospacedDigit()
    static let stamp = spectral(24, .title2).monospacedDigit()
    static let title = spectral(20, .title3)
    static let number = spectral(20, .title3)
    static let body = onest("Regular", 16, .body)
    static let control = onest("SemiBold", 15, .subheadline)
    static let detail = onest("Regular", 13, .footnote).monospacedDigit()
    static let caption = onest("Medium", 13, .footnote)
    static let captionStrong = onest("SemiBold", 13, .footnote)
    static let cell = onest("Medium", 12, .caption).monospacedDigit()
    static let planLabel = onest("Medium", 11, .caption2).monospacedDigit()

    static let minimumScale = 0.8
    static let tightScale = 0.7

    // Bars keep one line of labels; larger sizes use the long-press viewer.
    static let barLimit = DynamicTypeSize.xxxLarge

    private static func spectral(_ size: CGFloat, _ style: Font.TextStyle) -> Font { .custom("Spectral-SemiBold", size: size, relativeTo: style) }
    private static func onest(_ weight: String, _ size: CGFloat, _ style: Font.TextStyle) -> Font { .custom("Onest-\(weight)", size: size, relativeTo: style) }

    // Titles of sheets are drawn by UIKit.
    @MainActor static func styleSystemBars() {
        let size = UIFontMetrics(forTextStyle: .title3).scaledValue(for: 20), limit: CGFloat = 26
        guard let font = UIFont(name: "Spectral-SemiBold", size: min(size, limit)) else { return }
        UINavigationBar.appearance().titleTextAttributes = [.font: font, .foregroundColor: UIColor(Theme(id: .day).text)]
    }
}
