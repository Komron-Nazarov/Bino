import CoreGraphics

enum Metrics {
    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let panel: CGFloat = 28
        static let control: CGFloat = 14
        static let icon: CGFloat = 27
    }

    static let touchTarget: CGFloat = 44
    static let hairline: CGFloat = 1
    static let splashIcon: CGFloat = 120
    static let swatch: CGFloat = 20
    static let panelMaxWidth: CGFloat = 560
    static let glassTint = 0.8
}
