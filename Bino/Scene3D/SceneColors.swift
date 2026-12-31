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
