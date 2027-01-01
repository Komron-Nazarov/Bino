import BinoCore
import simd

// One idea for every house of the catalogue.
enum FacadeStyle: Hashable {
    // Stone frames two storeys high, balcony rings, deep gallery floors, brick walls with cut windows, green ledges, wooden screens.
    case grid, rings, galleries, brick, planted, screens
    // Metal fins from bottom to top, a white frame around the upper floor, a narrow town house, a smooth curved ribbon.
    case fins, portal, gable, ribbon
    // Nothing but glass.
    case curtain

    init(house: House) {
        self = switch house.type.id {
        case "tower": .rings
        case "slab": .galleries
        case "courtyard": .brick
        case "cascade": .planted
        case "club": .screens
        case "podium", "arch": .fins
        case "villa": .portal
        case "townhouses": .gable
        case "wave": .ribbon
        default: house.type.isGlass ? .curtain : .grid
        }
    }

    var isBanded: Bool { [.rings, .galleries, .planted, .screens, .portal, .ribbon].contains(self) }
    // Long floors of their own take the place of single balconies.
    var hasFloors: Bool { [.galleries, .planted, .screens].contains(self) }
    var hasBalconies: Bool { [.grid, .brick].contains(self) }
    // Glass takes the whole bay unless narrow windows are picked.
    var isGlazed: Bool { [.galleries, .screens, .portal, .ribbon].contains(self) }
}

extension ShowpieceFacade {
    func addStyle(_ face: Face, bays: Int, to meshes: inout FacadeMeshes) {
        let isFront = abs(face.normal.z) > 0.5
        switch key.style {
        case .galleries where isFront && key.balconies != .none: addGallery(face, bays: bays, to: &meshes)
        case .planted where isFront && key.balconies != .none: addLedge(face, bays: bays, to: &meshes)
        case .screens where isFront && key.balconies != .none: addTerraces(face, bays: bays, to: &meshes)
        case .brick: addCourses(face, bays: bays, to: &meshes)
        case .fins: addFins(face, bays: bays, to: &meshes)
        case .portal: addPortal(face, to: &meshes)
        case .gable: addTownhouse(face, bays: bays, to: &meshes)
        default: break
        }
    }

    // A floor that runs along the whole house with a pale parapet, glass above it and walls between the flats.
    private func addGallery(_ face: Face, bays: Int, to meshes: inout FacadeMeshes) {
        let depth: Float = 1.7, whole = -Self.pier...(face.width + Self.pier), width = face.width / Float(bays)
        meshes[.wall, default: MeshWriter()].block(face, whole, -0.3...0.14, 0...depth)
        meshes[.wall, default: MeshWriter()].block(face, whole, 0.14...0.5, (depth - 0.12)...depth)
        deck(face, 0...face.width, depth: depth - 0.12, to: &meshes)
        meshes[.guardrail, default: MeshWriter()].panel(face, whole, 0.5...1.08, depth: depth - 0.06)
        meshes[.frame, default: MeshWriter()].block(face, whole, 1.08...1.13, (depth - 0.09)...(depth - 0.03))
        for index in stride(from: 0, through: bays, by: 2) {
            let u = min(max(Float(index) * width, 0.06), face.width - 0.06)
            meshes[.wall, default: MeshWriter()].block(face, (u - 0.07)...(u + 0.07), 0.14...(FacadeModule.height - 0.3), 0...(depth - 0.14))
        }
        for index in 0..<bays where (index + key.variant) % 3 == 0 {
            furnish(face, (Float(index) * width + 0.3)...(Float(index + 1) * width - 0.3), depth: depth, seed: index + key.variant * 3, to: &meshes)
        }
        shade(face, 0...face.width, dark: -0.3, clear: -1.5, depth: 0.075, to: &meshes)
        strip(face, 0.3...(face.width - 0.3), at: -0.305, depth: 0.2...0.25, to: &meshes)
    }

    // Planters along the edge of every floor.
    private func addLedge(_ face: Face, bays: Int, to meshes: inout FacadeMeshes) {
        let depth: Float = 1.35, width = face.width / Float(bays)
        meshes[.wall, default: MeshWriter()].block(face, 0...face.width, -0.22...0.14, 0...depth)
        deck(face, 0...face.width, depth: depth - 0.45, to: &meshes)
        for index in 0..<bays {
            let u = (Float(index) * width + 0.05)...(Float(index + 1) * width - 0.05), isRail = (index + key.variant) % 3 == 0
            guard !isRail else {
                meshes[.guardrail, default: MeshWriter()].panel(face, u, 0.14...1.08, depth: depth - 0.06)
                meshes[.frame, default: MeshWriter()].block(face, u, 1.08...1.12, (depth - 0.09)...(depth - 0.03))
                continue
            }
            meshes[.panel, default: MeshWriter()].block(face, u, 0.14...0.72, (depth - 0.42)...(depth + 0.04))
            meshes[.panel, default: MeshWriter()].quad(face.point(u.upperBound, 0.14, depth - 0.42), face.point(u.lowerBound, 0.14, depth - 0.42), face.point(u.lowerBound, 0.72, depth - 0.42), face.point(u.upperBound, 0.72, depth - 0.42))
            meshes[.green, default: MeshWriter()].block(face, (u.lowerBound + 0.03)...(u.upperBound - 0.03), 0.7...0.76, (depth - 0.4)...depth)
            for part in 0..<3 {
                let centre = face.point(u.lowerBound + (Float(part) + 0.5) / 3 * (u.upperBound - u.lowerBound), 0.88, depth - 0.12)
                TreeModule.cover(centre: centre, radius: Vector(0.45, 0.32, 0.34), middle: centre - Vector(0, 0.5, 0), count: 9, size: 0.56, seed: part + index * 3 + key.variant * 17, into: &meshes[.foliage, default: MeshWriter()])
            }
        }
        for index in stride(from: 0, through: bays, by: 2) {
            let u = min(max(Float(index) * width, 0.06), face.width - 0.06)
            meshes[.panel, default: MeshWriter()].block(face, (u - 0.05)...(u + 0.05), 0.14...(FacadeModule.height - 0.22), 0...(depth - 0.44))
        }
        shade(face, 0...face.width, dark: -0.22, clear: -1.2, depth: 0.075, to: &meshes)
    }

    // Deep terraces that change sides from floor to floor, half of them behind sliding wooden screens.
    private func addTerraces(_ face: Face, bays: Int, to meshes: inout FacadeMeshes) {
        let width = face.width / Float(bays), depth: Float = 2.1, isEven = key.variant % 2 == 0
        meshes[.wall, default: MeshWriter()].block(face, -0.4...(face.width + 0.4), -0.26...0.14, 0...depth)
        meshes[.panel, default: MeshWriter()].quad(face.point(0, -0.265, 0), face.point(face.width, -0.265, 0), face.point(face.width, -0.265, depth - 0.1), face.point(0, -0.265, depth - 0.1))
        deck(face, 0...face.width, depth: depth - 0.05, to: &meshes)
        meshes[.guardrail, default: MeshWriter()].panel(face, 0...face.width, 0.14...1.08, depth: depth - 0.1)
        meshes[.frame, default: MeshWriter()].block(face, 0...face.width, 1.08...1.12, (depth - 0.13)...(depth - 0.07))
        for index in 0..<bays {
            let u = Float(index) * width
            if (index + (isEven ? 0 : 1) + index / 3) % 2 == 0 {
                let from = u + (isEven ? 0.1 : 0.7)
                for x in stride(from: from, to: min(from + width * 0.72, face.width - 0.1), by: 0.17) {
                    meshes[.panel, default: MeshWriter()].block(face, x...(x + 0.07), 0.14...(FacadeModule.height - 0.26), (depth - 0.22)...(depth - 0.14))
                }
            } else if index % 2 == 1 {
                furnish(face, (u + 0.3)...(u + width - 0.3), depth: depth, seed: index + key.variant * 3, to: &meshes)
            }
        }
        let middle = face.width / 2
        meshes[.wall, default: MeshWriter()].block(face, (middle - 0.1)...(middle + 0.1), 0.14...(FacadeModule.height - 0.26), 0...(depth - 0.1))
        shade(face, 0...face.width, dark: -0.26, clear: -1.5, depth: 0.075, to: &meshes)
        strip(face, 0.4...(face.width - 0.4), at: -0.27, depth: 0.25...0.3, to: &meshes)
    }

    // Brick relief: a raised course under every window and a pale frame around some of them.
    private func addCourses(_ face: Face, bays: Int, to meshes: inout FacadeMeshes) {
        meshes[.wall, default: MeshWriter()].block(face, 0...face.width, -0.1...0.1, 0...0.09)
        for index in 0..<bays where Self.kind(of: index, bays: bays, key: key) == .window {
            let (u, v) = Self.opening(on: face, bay: index, key: key)
            let isWide = (index + key.variant) % 3 == 0, w: Float = isWide ? 0.16 : 0.07, out: Float = isWide ? 0.24 : 0.05
            let surface: FacadeSurface = isWide ? .accent : .frame
            meshes[surface, default: MeshWriter()].block(face, (u.lowerBound - w)...u.lowerBound, (v.lowerBound - w)...(v.upperBound + w), 0...out)
            meshes[surface, default: MeshWriter()].block(face, u.upperBound...(u.upperBound + w), (v.lowerBound - w)...(v.upperBound + w), 0...out)
            meshes[surface, default: MeshWriter()].block(face, u, v.upperBound...(v.upperBound + w), 0...out)
            meshes[surface, default: MeshWriter()].block(face, u, (v.lowerBound - w)...v.lowerBound, 0...out)
        }
    }

    // Nothing but verticals: a fin at every bay, thinner ones between them.
    private func addFins(_ face: Face, bays: Int, to meshes: inout FacadeMeshes) {
        let width = face.width / Float(bays)
        for index in 0...bays {
            let middle = Float(index) * width
            meshes[.wall, default: MeshWriter()].block(face, (middle - 0.11)...(middle + 0.11), 0...FacadeModule.height, 0...0.55)
            guard index < bays else { continue }
            let (u, _) = Self.opening(on: face, bay: index, key: key), edge = index % 2 == 0 ? u.upperBound : u.lowerBound
            meshes[.wall, default: MeshWriter()].block(face, (edge - 0.05)...(edge + 0.05), 0...FacadeModule.height, 0...0.3)
        }
        meshes[.panel, default: MeshWriter()].block(face, 0...face.width, -0.24...0.12, 0...0.06)
    }

    // The upper floor of the villa sits in one white frame.
    private func addPortal(_ face: Face, to meshes: inout FacadeMeshes) {
        let isFront = abs(face.normal.z) > 0.5, out: Float = isFront ? 1.15 : 0.2, height = FacadeModule.height
        for v in [Float(-0.34)...0.14, (height - 0.1)...(height + 0.3)] { meshes[.wall, default: MeshWriter()].block(face, -0.2...(face.width + 0.2), v, 0...out) }
        guard isFront else { return }
        for u in [Float(-0.2)...0.16, (face.width - 0.16)...(face.width + 0.2)] {
            meshes[.wall, default: MeshWriter()].block(face, u, 0.14...(height - 0.1), 0...out)
            meshes[.wall, default: MeshWriter()].quad(face.point(u.upperBound, 0.14, out), face.point(u.upperBound, 0.14, 0), face.point(u.upperBound, height - 0.1, 0), face.point(u.upperBound, height - 0.1, out))
        }
        deck(face, 0.16...(face.width - 0.16), depth: out - 0.05, to: &meshes)
        meshes[.guardrail, default: MeshWriter()].panel(face, 0.16...(face.width - 0.16), 0.14...1.05, depth: out - 0.08)
        strip(face, 0.3...(face.width - 0.3), at: height - 0.1, depth: 0.5...0.56, to: &meshes)
        strip(face, 0.3...(face.width - 0.3), at: -0.34, depth: 0.5...0.56, to: &meshes)
    }

    // Metal on the party walls, oak between the windows.
    private func addTownhouse(_ face: Face, bays: Int, to meshes: inout FacadeMeshes) {
        guard abs(face.normal.z) > 0.5 else { return }
        for u in [Float(0)...0.2, (face.width - 0.2)...face.width] { meshes[.accent, default: MeshWriter()].block(face, u, 0...FacadeModule.height, 0...0.42) }
        meshes[.accent, default: MeshWriter()].block(face, 0...face.width, -0.12...0.1, 0...0.16)
        guard key.variant == 1 else { return }
        // A box window of the living room.
        let u = (face.width * 0.5 + 0.1)...(face.width - 0.35)
        meshes[.accent, default: MeshWriter()].block(face, (u.lowerBound - 0.1)...(u.upperBound + 0.1), 2.72...2.86, 0...0.75)
        meshes[.accent, default: MeshWriter()].block(face, (u.lowerBound - 0.1)...(u.upperBound + 0.1), -0.04...0.12, 0...0.75)
        for side in [(u.lowerBound - 0.1)...u.lowerBound, u.upperBound...(u.upperBound + 0.1)] { meshes[.accent, default: MeshWriter()].block(face, side, 0.12...2.72, 0...0.75) }
        meshes[.guardrail, default: MeshWriter()].panel(face, u, 0.12...2.72, depth: 0.68)
    }

    private func deck(_ face: Face, _ u: ClosedRange<Float>, depth: Float, to meshes: inout FacadeMeshes) {
        meshes[.floor, default: MeshWriter()].quad(face.point(u.lowerBound, 0.145, depth), face.point(u.upperBound, 0.145, depth), face.point(u.upperBound, 0.145, 0), face.point(u.lowerBound, 0.145, 0))
    }
}
