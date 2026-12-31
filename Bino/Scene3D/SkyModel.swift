import BinoCore
import CoreGraphics
import RealityKit
import UIKit

@MainActor
enum SkyModel {
    private static let painter = SkyPainter()

    // Light lamps before sunset still need a dark sky, so an evening by day gets a sun just below the horizon.
    static func sunDirection(_ sun: SunPosition, isEvening: Bool) -> Vector {
        guard isEvening, sun.elevation > 2 else { return SunLight.direction(sun) }
        return normalize(Vector(-0.86, -0.045, 0.5))
    }

    static func environment(sun: Vector, weather: Weather, hasCity: Bool = false) async throws -> EnvironmentResource? {
        guard let image = await painter?.paint(sun: sun, ground: SceneColors.paving.mixed(with: SceneColors.grass, 0.4).linear * 0.6, clouds: weather.clouds, hasCity: hasCity) else { return nil }
        return try await EnvironmentResource(equirectangular: image)
    }

    // Colours of the air for the haze, close to the horizon that SkyPainter draws. Values are as seen on screen.
    static func air(sun: Vector, weather: Weather, isInside: Bool) -> (haze: SIMD4<Float>, sun: SIMD4<Float>) {
        func ramp(_ low: Float, _ high: Float) -> Float { simd_smoothstep(low, high, sun.y) }
        let day = ramp(-0.1, 0.22), dusk = exp(-pow((sun.y + 0.01) / 0.17, 2))
        var far = simd_mix(SIMD3(0.13, 0.14, 0.20), SIMD3<Float>(0.76, 0.83, 0.89), SIMD3(repeating: day))
        far = simd_mix(far, SIMD3(0.25, 0.35, 0.53), SIMD3(repeating: dusk * 0.85))
        let isCloudy = weather != .clear
        if isCloudy {
            let grey = SIMD3<Float>(0.98, 1, 1.03) * (far.x + far.y + far.z) / 3
            far = simd_mix(far, grey * (weather == .snow || weather == .fog ? 1 : 0.86), SIMD3(repeating: 0.8))
        }
        let near = simd_mix(SIMD3<Float>(1, 0.62, 0.34), SIMD3(1, 0.93, 0.80), SIMD3(repeating: ramp(0.05, 0.5)))
        let rays: Float = isCloudy || sun.y < 0.01 ? 0 : 1.0 - 0.45 * ramp(0.2, 0.7)
        return (SIMD4(far, weather.haze), SIMD4(isCloudy ? far : near, isInside ? rays * 0.6 : rays))
    }

    // Light bounced around a room: pale from everywhere, a little warmer from the floor.
    static func roomLight() async throws -> EnvironmentResource? {
        let size = CGSize(width: 64, height: 32), format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            for row in 0..<32 {
                let share = CGFloat(row) / 31
                UIColor(red: 0.90, green: 0.93, blue: 0.97, alpha: 1).mixed(with: SceneColors.fabric, share * 0.6).setFill()
                context.fill(CGRect(x: 0, y: CGFloat(row), width: size.width, height: 1))
            }
        }
        guard let map = image.cgImage else { return nil }
        return try await EnvironmentResource(equirectangular: map)
    }
}
