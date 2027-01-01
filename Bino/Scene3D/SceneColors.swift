import BinoCore
import UIKit

@MainActor
enum SceneColors {
    static let glass = color("Glass")
    static let concrete = color("Concrete")
    static let leaves = color("Leaves")
    static let leavesLight = color("LeavesLight")
    static let trunk = color("Trunk")
    static let grass = color("Grass")
    static let asphalt = color("Asphalt")
    static let marking = color("Marking")
    static let paving = color("Paving")
    static let haze = color("DayHorizon")
    static let hills = color("Hills")
    static let skyTop = color("DaySkyTop")
    static let eveningTop = color("EveningSkyTop")
    static let eveningHorizon = color("EveningHorizon")
    static let sun = color("Sun")
    static let water = color("Water")
    static let lamp = color("Lamp")
    static let soil = color("Soil")
    static let safety = color("Safety")
    static let night = color("Night")
    static let fabric = color("Fabric")
    static let fabricAccent = color("FabricAccent")
    static let linen = color("Linen")
    static let porcelain = color("Porcelain")
    static let screen = color("Screen")

    static let bronze = UIColor(red: 0.26, green: 0.23, blue: 0.21, alpha: 1)
    static let anthracite = UIColor(red: 0.12, green: 0.13, blue: 0.14, alpha: 1)
    static let pavers = UIColor(red: 0.62, green: 0.61, blue: 0.59, alpha: 1)
    static let cityGlass = UIColor(red: 0.45, green: 0.50, blue: 0.54, alpha: 1)
    static let facadeStone = UIColor(red: 0.93, green: 0.91, blue: 0.87, alpha: 1)
    static let facadeBrick = UIColor(red: 0.36, green: 0.33, blue: 0.31, alpha: 1)
    static let townBrick = UIColor(red: 0.55, green: 0.37, blue: 0.30, alpha: 1)
    static let duskLight = UIColor(red: 0.52, green: 0.71, blue: 1, alpha: 1)
    static let duskSky = UIColor(red: 0.20, green: 0.32, blue: 0.54, alpha: 1)
    static let lawn = grass.mixed(with: leaves, 0.62).mixed(with: .black, 0.12)
    static func glass(_ tint: GlassTint) -> UIColor {
        switch tint {
        case .clear: UIColor(red: 0.95, green: 0.97, blue: 0.96, alpha: 1)
        case .blue: UIColor(red: 0.80, green: 0.88, blue: 0.93, alpha: 1)
        case .smoked: UIColor(red: 0.60, green: 0.60, blue: 0.60, alpha: 1)
        case .bronze: UIColor(red: 0.86, green: 0.77, blue: 0.68, alpha: 1)
        }
    }

    // Air on the horizon, the same tones as in SkyPainter.
    static let dayHaze = UIColor(red: 0.80, green: 0.86, blue: 0.91, alpha: 1)
    static let eveningHaze = UIColor(red: 0.25, green: 0.35, blue: 0.53, alpha: 1)

    private static func color(_ name: String) -> UIColor { UIColor(named: "Scene/\(name)") ?? .gray }
}

extension UIColor {
    func mixed(with other: UIColor, _ share: CGFloat) -> UIColor {
        var a = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0)), b = a
        getRed(&a.0, green: &a.1, blue: &a.2, alpha: &a.3)
        other.getRed(&b.0, green: &b.1, blue: &b.2, alpha: &b.3)
        return UIColor(
            red: a.0 + (b.0 - a.0) * share, green: a.1 + (b.1 - a.1) * share, blue: a.2 + (b.2 - a.2) * share, alpha: 1
        )
    }

    var channels: SIMD3<Float> {
        var (r, g, b, a) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return SIMD3(Float(r), Float(g), Float(b))
    }

    // Channels as light amounts, for shaders.
    var linear: SIMD3<Float> {
        let channels = channels
        return SIMD3((0..<3).map { channels[$0] <= 0.04045 ? channels[$0] / 12.92 : pow((channels[$0] + 0.055) / 1.055, 2.4) })
    }
}
