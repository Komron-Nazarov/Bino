import BinoCore
import RealityKit
import UIKit

@MainActor
final class SunLight {
    let root = Entity()
    private static let distance: Float = 260

    // Unit vector towards the sun: x is east, z is south.
    static func direction(_ sun: SunPosition) -> Vector {
        let azimuth = Float(sun.azimuth) * .pi / 180, elevation = Float(sun.elevation) * .pi / 180
        return Vector(sin(azimuth) * cos(elevation), sin(elevation), -cos(azimuth) * cos(elevation))
    }

    func update(_ sun: SunPosition, reach: Float, isEvening: Bool, isCloudy: Bool = false, target: Vector = .zero) {
        let warmth = CGFloat(min(max((40 - sun.elevation) / 40, 0), 1))
        let isUp = sun.elevation > 0 && (!isEvening || sun.elevation <= 2)
        root.isEnabled = isUp
        guard isUp else { return }
        root.components.set(DirectionalLightComponent(
            color: UIColor.white.mixed(with: SceneColors.sun, 0.35 + 0.65 * warmth), intensity: (7_600 - 2_400 * Float(warmth)) * min(1, Float(sun.elevation) / 7 + 0.12) * (isCloudy ? 0.22 : 1)
        ))
        root.components.set(DirectionalLightComponent.Shadow(
            shadowProjection: .fixed(zNear: 1, zFar: Self.distance * 2, orthographicScale: reach), depthBias: 1
        ))
        root.look(at: target, from: target + Self.direction(sun) * Self.distance, relativeTo: nil)
    }
}
