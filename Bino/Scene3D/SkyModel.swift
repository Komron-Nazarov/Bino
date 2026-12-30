import BinoCore
import CoreGraphics
import RealityKit
import UIKit

@MainActor
enum SkyModel {
    // Panorama with a warm horizon; it also lights the scene.
    static func environment(isEvening: Bool, sun: SunPosition) async throws -> EnvironmentResource? {
        let top = isEvening ? SceneColors.eveningTop : SceneColors.skyTop
        let horizon = isEvening ? SceneColors.eveningHorizon : SceneColors.haze
        guard let image = panorama(top: top, horizon: horizon, ground: SceneColors.grass, sun: isEvening ? nil : sun) else { return nil }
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

    private static func panorama(top: UIColor, horizon: UIColor, ground: UIColor, sun: SunPosition?) -> CGImage? {
        let size = CGSize(width: 1024, height: 512)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let space = CGColorSpaceCreateDeviceRGB()
            let stops: [(UIColor, CGFloat)] = [
                (top.mixed(with: .black, 0.06), 0), (top, 0.22), (top.mixed(with: horizon, 0.55), 0.4), (horizon, 0.49),
                (horizon, 0.505), (ground.mixed(with: horizon, 0.4), 0.52), (ground.mixed(with: .black, 0.25), 1)
            ]
            guard let gradient = CGGradient(
                colorsSpace: space, colors: stops.map { $0.0.cgColor } as CFArray, locations: stops.map(\.1)
            ) else { return }
            context.cgContext.drawLinearGradient(
                gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: []
            )
            guard let sun, sun.elevation > 0 else { return }
            let centre = CGPoint(
                x: size.width * (sun.azimuth / 360), y: size.height * (0.5 - sun.elevation / 180)
            )
            guard let glow = CGGradient(
                colorsSpace: space,
                colors: [UIColor.white.cgColor, SceneColors.sun.withAlphaComponent(0.55).cgColor, SceneColors.sun.withAlphaComponent(0).cgColor] as CFArray,
                locations: [0, 0.12, 1]
            ) else { return }
            for shift in [-size.width, 0, size.width] {
                let point = CGPoint(x: centre.x + shift, y: centre.y)
                context.cgContext.drawRadialGradient(
                    glow, startCenter: point, startRadius: 0, endCenter: point, endRadius: 130, options: []
                )
            }
        }.cgImage
    }
}
