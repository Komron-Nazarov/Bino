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

    static func environment(sun: Vector, isCloudy: Bool) async throws -> EnvironmentResource? {
        guard let image = await painter?.paint(sun: sun, ground: SceneColors.grass.linear * 0.7, clouds: isCloudy ? 1.6 : 0.3) else { return nil }
        return try await EnvironmentResource(equirectangular: image)
    }

    // Light bounced around a room: pale from everywhere, a little warmer from the floor.
    static func roomLight() async throws -> EnvironmentResource? {
        let size = CGSize(width: 64, height: 32), format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            for row in 0..<32 {
                let share = CGFloat(row) / 31
                SceneColors.porcelain.mixed(with: SceneColors.fabric, share * 0.75).setFill()
                context.fill(CGRect(x: 0, y: CGFloat(row), width: size.width, height: 1))
            }
        }
        guard let map = image.cgImage else { return nil }
        return try await EnvironmentResource(equirectangular: map)
    }
}
