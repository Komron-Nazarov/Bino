import ImageIO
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
        var occlusion: TextureResource?
    }

    private var textures: [SurfaceKind: Textures] = [:]
    private var tileMaps: [String: TextureResource] = [:]
    private(set) lazy var litRooms = NightPainter.rooms()
    private(set) lazy var darkRooms = RoomPainter.material(isLit: false)
    private(set) lazy var brightRooms = RoomPainter.material(isLit: true)
    private(set) lazy var softShade = NightPainter.shade()
    private(set) lazy var roomShade = NightPainter.shade(0.34)
    private(set) lazy var spotShade = NightPainter.spot()
    private(set) lazy var hiddenLight = NightPainter.strip()
    private(set) lazy var lightPool = NightPainter.pool()
    // Thin curtain, seen from both sides.
    private(set) lazy var sheer: PhysicallyBasedMaterial = {
        var material = surface(.linen, tint: SceneColors.porcelain)
        material.faceCulling = .none
        material.blending = .transparent(opacity: 0.55)
        material.writesDepth = false
        return material
    }()
    private(set) lazy var art: PhysicallyBasedMaterial = {
        var material = plain(.white, roughness: 0.6)
        if let texture = ArtPainter.texture() { material.baseColor = .init(texture: .init(texture)) }
        return material
    }()
    private var leafColor: TextureResource?
    private var leafMask: TextureResource?
    private var occlusions: [CGFloat: TextureResource] = [:]

    func load() async {
        async let color = Self.leafTexture(isMask: false)
        async let mask = Self.leafTexture(isMask: true)
        (leafColor, leafMask) = await (color, mask)
        await withTaskGroup(of: (SurfaceKind, Textures?).self) { group in
            for kind in SurfaceKind.allCases {
                group.addTask {
                    if kind.isPhoto, let photo = await Self.photo(kind) { return (kind, photo) }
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

    // Tiles are large pictures, so only the chosen ones are read.
    func tiles(_ pattern: String, tint: UIColor) -> PhysicallyBasedMaterial {
        func file(_ map: String, _ semantic: TextureResource.Semantic) -> TextureResource? {
            let name = "tile_\(pattern)_\(map)"
            if let known = tileMaps[name] { return known }
            guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"), let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
            tileMaps[name] = try? TextureResource(image: image, options: .init(semantic: semantic))
            return tileMaps[name]
        }
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: tint, texture: file("color", .color).map { sampled($0) })
        material.roughness = .init(scale: 1, texture: file("roughness", .scalar).map { sampled($0) })
        if let normal = file("normal", .normal) { material.normal = .init(texture: sampled(normal)) }
        material.metallic = 0.0
        material.textureCoordinateTransform = .init(scale: SIMD2(1 / 2.4, 1 / 1.2))
        return material
    }

    private nonisolated static func photo(_ kind: SurfaceKind) async -> Textures? {
        func file(_ map: String, _ semantic: TextureResource.Semantic) async throws -> TextureResource {
            guard let url = Bundle.main.url(forResource: "\(kind.rawValue)_\(map)", withExtension: "jpg") else { throw CocoaError(.fileNoSuchFile) }
            return try await TextureResource(contentsOf: url, options: .init(semantic: semantic))
        }
        async let color = file("color", .color)
        async let normal = file("normal", .normal)
        async let roughness = file("roughness", .scalar)
        async let occlusion = file("occlusion", .scalar)
        return try? await Textures(color: color, normal: normal, roughness: roughness, occlusion: occlusion)
    }

    func surface(_ kind: SurfaceKind, tint: UIColor, roughness: Float = 1, metallic: Float = 0) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: tint, texture: textures[kind].map { sampled($0.color) })
        material.roughness = .init(scale: roughness, texture: textures[kind].map { sampled($0.roughness) })
        if let normal = textures[kind]?.normal { material.normal = .init(texture: sampled(normal)) }
        if let map = textures[kind]?.occlusion { material.ambientOcclusion = .init(texture: sampled(map)) }
        material.metallic = .init(floatLiteral: metallic)
        // Dull surfaces turn white under a low sun otherwise.
        switch kind {
        case .grass, .soil, .asphalt, .flagstone, .stone: material.specular = 0.0
        case .plaster, .brick, .concrete: material.specular = 0.2
        default: break
        }
        material.textureCoordinateTransform = .init(scale: SIMD2(repeating: 1 / kind.tile))
        return material
    }

    private nonisolated static func leafTexture(isMask: Bool) async -> TextureResource? {
        guard let image = LeafPainter.paint(isMask: isMask) else { return nil }
        return try? await TextureResource(image: image, options: .init(semantic: isMask ? .scalar : .color))
    }

    // Leaf cards: the mask cuts out the outline, both sides are visible.
    func foliage(tint: UIColor) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: tint, texture: leafColor.map { .init($0) })
        material.roughness = 0.75
        material.specular = 0.25
        material.faceCulling = .none
        if let leafMask {
            material.blending = .transparent(opacity: .init(scale: 1, texture: .init(leafMask)))
            material.opacityThreshold = 0.4
        }
        return material
    }

    func material(_ id: String) -> PhysicallyBasedMaterial {
        let entry = Materials.material(id)
        if id.hasPrefix("Glass") { return glass(tint: UIColor(entry.color)) }
        return surface(entry.surface, tint: UIColor(entry.color), roughness: min(entry.roughness * 1.1, 1), metallic: entry.metallic)
    }

    // The same entry, a little less saturated, as real brick and paint outdoors.
    func weathered(_ id: String) -> PhysicallyBasedMaterial {
        let entry = Materials.material(id), color = UIColor(entry.color), tone = color.channels
        let grey = UIColor(white: CGFloat(tone.x * 0.3 + tone.y * 0.59 + tone.z * 0.11), alpha: 1)
        return surface(entry.surface, tint: color.mixed(with: grey, 0.38), roughness: min(entry.roughness * 1.1, 1), metallic: entry.metallic)
    }

    func glass(tint: UIColor) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: tint)
        material.roughness = 0.06
        material.metallic = 0.55
        material.specular = 1.0
        return material
    }

    // Clear glass that still mirrors the sky; the room stays visible behind it.
    func pane(opacity: Float) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: SceneColors.glass)
        material.roughness = 0.03
        material.metallic = 0.0
        material.specular = 1.0
        material.clearcoat = 1.0
        material.clearcoatRoughness = 0.02
        material.blending = .transparent(opacity: .init(floatLiteral: opacity))
        return material
    }

    // Coated glass by day: a clear sheet of sky over a room that still shows through.
    func mirrorPane(opacity: Float) -> PhysicallyBasedMaterial {
        var material = pane(opacity: opacity)
        material.baseColor = .init(tint: UIColor(red: 0.80, green: 0.89, blue: 0.96, alpha: 1))
        material.metallic = 1.0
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
        // The effects need the distance to the street, not to the glass.
        material.writesDepth = false
        return material
    }

    func plain(_ color: UIColor, roughness: Float = 0.8, metallic: Float = 0) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.roughness = .init(floatLiteral: roughness)
        material.metallic = .init(floatLiteral: metallic)
        return material
    }

    // What is left of a neighbour that stood in the way.
    lazy var ghost: UnlitMaterial = Self.pale(0.16)
    lazy var ghostEdge: UnlitMaterial = Self.pale(0.62)

    private static func pale(_ opacity: Float) -> UnlitMaterial {
        var material = UnlitMaterial(color: SceneColors.porcelain)
        material.blending = .transparent(opacity: .init(floatLiteral: opacity))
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
