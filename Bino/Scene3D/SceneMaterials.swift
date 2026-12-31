import RealityKit
import SwiftUI
import UIKit

// Loads each surface once and builds tinted materials from it.
@MainActor
final class SceneMaterials {
    private struct Textures: Sendable {
        let color: TextureResource
        let normal: TextureResource
        let roughness: TextureResource
    }

    private var textures: [SurfaceKind: Textures] = [:]
    private var occlusions: [CGFloat: TextureResource] = [:]

    func load() async {
        await withTaskGroup(of: (SurfaceKind, Textures?).self) { group in
            for kind in SurfaceKind.allCases {
                group.addTask {
                    guard let images = SurfacePainter(size: kind.pixels).paint(kind) else { return (kind, nil) }
                    async let color = TextureResource(image: images.color, options: .init(semantic: .color))
                    async let normal = TextureResource(image: images.normal, options: .init(semantic: .normal))
                    async let roughness = TextureResource(image: images.roughness, options: .init(semantic: .scalar))
                    return (kind, try? await Textures(color: color, normal: normal, roughness: roughness))
                }
            }
            for await (kind, made) in group { textures[kind] = made }
        }
    }

    func surface(_ kind: SurfaceKind, tint: UIColor, roughness: Float = 1, metallic: Float = 0) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: tint, texture: textures[kind].map { sampled($0.color) })
        material.roughness = .init(scale: roughness, texture: textures[kind].map { sampled($0.roughness) })
        if let normal = textures[kind]?.normal { material.normal = .init(texture: sampled(normal)) }
        material.metallic = .init(floatLiteral: metallic)
        material.textureCoordinateTransform = .init(scale: SIMD2(repeating: 1 / kind.tile))
        return material
    }

    func material(_ id: String) -> PhysicallyBasedMaterial {
        let entry = Materials.material(id)
        if id.hasPrefix("Glass") { return glass(tint: UIColor(entry.color)) }
        return surface(entry.surface, tint: UIColor(entry.color), roughness: min(entry.roughness * 1.1, 1), metallic: entry.metallic)
    }

    func glass(tint: UIColor) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: tint)
        material.roughness = 0.06
        material.metallic = 0.55
        material.specular = 1.0
        return material
    }

    func water() -> PhysicallyBasedMaterial {
        var material = glass(tint: SceneColors.water)
        material.metallic = 0.2
        return material
    }

    // The sky lights everything evenly, so rooms get their dimness from a constant occlusion map.
    func indoor(_ material: PhysicallyBasedMaterial, light: CGFloat = 0.85) -> PhysicallyBasedMaterial {
        var result = material
        if let map = occlusion(light) { result.ambientOcclusion = .init(texture: .init(map)) }
        return result
    }

    private func occlusion(_ light: CGFloat) -> TextureResource? {
        if let known = occlusions[light] { return known }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4), format: format).image { context in
            UIColor(white: light, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
        occlusions[light] = image.cgImage.flatMap { try? TextureResource(image: $0, options: .init(semantic: .scalar)) }
        return occlusions[light]
    }

    func windowPane() -> PhysicallyBasedMaterial {
        var material = glass(tint: SceneColors.linen)
        material.metallic = 0.0
        material.specular = 0.3
        material.blending = .transparent(opacity: 0.03)
        return material
    }

    func plain(_ color: UIColor, roughness: Float = 0.8, metallic: Float = 0) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.roughness = .init(floatLiteral: roughness)
        material.metallic = .init(floatLiteral: metallic)
        return material
    }

    private func sampled(_ texture: TextureResource) -> MaterialParameters.Texture {
        let descriptor = MTLSamplerDescriptor()
        descriptor.sAddressMode = .repeat
        descriptor.tAddressMode = .repeat
        descriptor.minFilter = .linear
        descriptor.magFilter = .linear
        descriptor.mipFilter = .linear
        descriptor.maxAnisotropy = 8
        return MaterialParameters.Texture(texture, sampler: .init(descriptor))
    }
}

extension SurfaceMaterial {
    var surface: SurfaceKind {
        switch group {
        case .plaster: .plaster
        case .brick: id.hasPrefix("Ceramic") ? .ceramic : .brick
        case .stone: .stone
        case .metalAndGlass: .metal
        case .wood: .wood
        }
    }
}
