import BinoCore
import simd

// Detailed storey of the showpiece house: deep windows with rooms, glazed loggias, glass balconies, brick base, lobby.
struct ShowpieceFacade {
    let key: StoreyKey
    private let height = FacadeModule.height
    private static let reveal: Float = 0.22

    enum Bay { case window, loggia, balcony, entrance, shop }

    static func kind(of index: Int, bays: Int, key: StoreyKey) -> Bay {
        let isLong = bays >= 5
        if key.finish == .shop, isLong { return .shop }
        if key.finish == .ground { return isLong && index == bays / 2 ? .entrance : .window }
        guard isLong, index == 1 || index == bays - 2 else { return .window }
        return switch key.balconies {
        case .none, .ring: .window
        case .loggia: .loggia
        case .balcony: index == 1 ? .loggia : .balcony
        }
    }

    static func opening(_ kind: Bay, windows: WindowStyle) -> (width: Float, bottom: Float, top: Float) {
        switch kind {
        case .shop: return (2.9, 0.35, 2.65)
        case .entrance: return (2.5, 0.12, 2.5)
        case .loggia, .balcony: return (2.4, 0.14, 2.55)
        case .window: break
        }
        return switch windows {
        case .narrow: (1.3, 0.75, 2.6)
        case .wide: (2.0, 0.5, 2.6)
        case .panoramic: (2.75, 0.16, 2.65)
        }
    }

    func build() -> FacadeMeshes {
        var meshes: FacadeMeshes = [:]
        for (number, face) in FacadeModule.faces(of: key.shape).enumerated() {
            let bays = FacadeModule.bayCount(face), width = face.width / Float(bays)
            for index in 0..<bays { addBay(face, number: number, index: index, of: bays, width: width, to: &meshes) }
            addBands(face, to: &meshes)
        }
        return meshes
    }

    private var wall: FacadeSurface { key.finish == .typical ? .wall : .accent }

    private func addBands(_ face: Face, to meshes: inout FacadeMeshes) {
        let whole: ClosedRange<Float> = 0...face.width
        switch key.finish {
        case .ground, .shop:
            meshes[.base, default: MeshWriter()].block(face, whole, -0.05...0.42, 0...0.09)
            shade(face, whole, dark: 0.42, clear: 1.1, depth: 0.012, to: &meshes)
        case .lower:
            meshes[.trim, default: MeshWriter()].block(face, whole, (height - 0.16)...(height + 0.06), 0...0.16)
            shade(face, whole, dark: height - 0.16, clear: height - 0.75, depth: 0.012, to: &meshes)
        default:
            // Slab edge between the storeys.
            meshes[.trim, default: MeshWriter()].block(face, whole, -0.06...0.1, 0...0.035)
            shade(face, whole, dark: height - 0.06, clear: height - 0.36, depth: 0.012, to: &meshes)
        }
        guard key.finish != .ground, key.finish != .shop, face.width > 16 else { return }
        meshes[.frame, default: MeshWriter()].cylinder(base: face.point(0.16, 0, 0.1), radius: 0.055, height: height, sides: 8)
    }

    private func addBay(_ face: Face, number: Int, index: Int, of bays: Int, width: Float, to meshes: inout FacadeMeshes) {
        let kind = Self.kind(of: index, bays: bays, key: key), size = Self.opening(kind, windows: key.windows)
        let left = Float(index) * width, right = left + width, centre = left + width / 2, half = min(size.width, width - 0.4) / 2
        let u = (centre - half)...(centre + half), v = size.bottom...size.top
        let depth = kind == .entrance ? -1.3 : -Self.reveal
        var solid = meshes[wall] ?? MeshWriter()
        solid.panel(face, left...u.lowerBound, 0...height)
        solid.panel(face, u.upperBound...right, 0...height)
        solid.panel(face, u, 0...v.lowerBound)
        solid.panel(face, u, v.upperBound...height)
        meshes[wall] = solid
        addReveal(face, u, v, depth, surface: kind == .entrance ? .base : .reveal, to: &meshes)
        addRoom(face, number: number, index: index, of: bays, width: width, u: u, v: v, depth: depth, kind: kind, to: &meshes)
        meshes[.pane, default: MeshWriter()].panel(face, u, v, depth: depth)
        addFrame(face, u, v, depth: depth, kind: kind, to: &meshes)

        switch kind {
        case .window:
            // A strip of darker cladding beside the window makes the pair read as one large opening.
            if key.finish == .typical, bays >= 5 {
                let side = index < bays / 2 ? u.upperBound...(u.upperBound + 0.42) : (u.lowerBound - 0.42)...u.lowerBound
                meshes[.panel, default: MeshWriter()].block(face, side, (v.lowerBound - 0.04)...(v.upperBound + 0.04), 0...0.03)
            }
            meshes[.frame, default: MeshWriter()].block(face, (u.lowerBound - 0.05)...(u.upperBound + 0.05), (v.lowerBound - 0.045)...v.lowerBound, -0.02...0.07)
            shade(face, (u.lowerBound - 0.03)...(u.upperBound + 0.03), dark: v.lowerBound - 0.045, clear: v.lowerBound - 0.4, depth: 0.014, to: &meshes)
        case .loggia: addLoggia(face, left...right, to: &meshes)
        case .balcony: addBalcony(face, (left - 0.1)...(right + 0.1), to: &meshes)
        case .entrance: addEntrance(face, u, v, to: &meshes)
        case .shop: meshes[.panel, default: MeshWriter()].block(face, (left + 0.1)...(right - 0.1), 2.66...2.92, 0...0.12)
        }
    }

    private func addRoom(
        _ face: Face, number: Int, index: Int, of bays: Int, width: Float, u: ClosedRange<Float>, v: ClosedRange<Float>, depth: Float, kind: Bay,
        to meshes: inout FacadeMeshes
    ) {
        let isLobby = kind == .entrance || kind == .shop
        guard let room = Self.room(face, number: number, index: index, of: bays, u: u, v: v, front: depth - 0.02, isLobby: isLobby, kind: isLobby ? 2 : index * 3 + number * 5 + (kind == .loggia ? 2 : 0)) else { return }
        room.add(to: &meshes[isLobby ? .lobby : .room, default: MeshWriter()], window: u)
    }

    // Rooms at a corner share the space, so the short side gets drawn curtains instead of a deep room.
    static func room(
        _ face: Face, number: Int, index: Int, of bays: Int, u: ClosedRange<Float>, v: ClosedRange<Float>, front: Float, isLobby: Bool, kind: Int
    ) -> WindowRoom? {
        let isShort = bays < 5, isEdge = index == 0 || index == bays - 1
        let inside = isShort ? 0.16 : Float(isEdge ? 0.1 : 0.55)
        let curtains: [Float] = [0.16, 0.24, 0, 0.34, 0.12, 0.2, 0.28, 0.08]
        return WindowRoom(
            face: face, u: (u.lowerBound - inside)...(u.upperBound + inside), v: 0.06...2.72, front: front, depth: isShort && isEdge ? 0.4 : (isLobby ? 5 : 3.6),
            kind: kind, curtain: isLobby ? 0 : (isShort && isEdge ? 0.52 : curtains[kind % curtains.count])
        )
    }

    private func addFrame(_ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, depth: Float, kind: Bay, to meshes: inout FacadeMeshes) {
        var mesh = meshes[.frame] ?? MeshWriter()
        let f: Float = 0.055, front = (depth - 0.02)...(depth + 0.05)
        mesh.block(face, u.lowerBound...(u.lowerBound + f), v, front)
        mesh.block(face, (u.upperBound - f)...u.upperBound, v, front)
        mesh.block(face, u, v.lowerBound...(v.lowerBound + f), front)
        mesh.block(face, u, (v.upperBound - f)...v.upperBound, front)
        let width = u.upperBound - u.lowerBound
        let splits: [Float] = switch kind {
        case .window: key.windows == .narrow ? [0.5] : (key.windows == .panoramic ? [0.33, 0.66] : [0.36])
        case .entrance: [0.25, 0.5, 0.75]
        case .shop: [0.5]
        default: [0.34, 0.67]
        }
        for split in splits.map({ u.lowerBound + width * $0 }) { mesh.block(face, (split - f * 0.45)...(split + f * 0.45), v, front) }
        if kind == .window, let first = splits.first {
            // Opening sash with a frame of its own.
            let sash = (u.lowerBound + f)...(u.lowerBound + width * first), inner = (depth + 0.03)...(depth + 0.075)
            mesh.block(face, sash.lowerBound...(sash.lowerBound + 0.04), v, inner)
            mesh.block(face, (sash.upperBound - 0.04)...sash.upperBound, v, inner)
            mesh.block(face, sash, (v.lowerBound + f)...(v.lowerBound + f + 0.04), inner)
            mesh.block(face, sash, (v.upperBound - f - 0.04)...(v.upperBound - f), inner)
        }
        meshes[.frame] = mesh
    }

    private func addReveal(_ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, _ d: Float, surface: FacadeSurface, to meshes: inout FacadeMeshes) {
        let (u0, u1, v0, v1) = (u.lowerBound, u.upperBound, v.lowerBound, v.upperBound)
        var mesh = meshes[surface] ?? MeshWriter()
        mesh.quad(face.point(u0, v0, 0), face.point(u0, v0, d), face.point(u0, v1, d), face.point(u0, v1, 0))
        mesh.quad(face.point(u1, v0, d), face.point(u1, v0, 0), face.point(u1, v1, 0), face.point(u1, v1, d))
        mesh.quad(face.point(u0, v0, 0), face.point(u1, v0, 0), face.point(u1, v0, d), face.point(u0, v0, d))
        mesh.quad(face.point(u0, v1, d), face.point(u1, v1, d), face.point(u1, v1, 0), face.point(u0, v1, 0))
        meshes[surface] = mesh
    }

    private func addLoggia(_ face: Face, _ u: ClosedRange<Float>, to meshes: inout FacadeMeshes) {
        let depth: Float = 1.25, f: Float = 0.05
        slab(face, u, depth: depth + 0.06, to: &meshes)
        var frame = meshes[.frame] ?? MeshWriter(), glass = meshes[.pane] ?? MeshWriter()
        let top = height - 0.1, rail: Float = 1.05, front = (depth - f)...depth
        glass.panel(face, u, 0.12...top, depth: depth - 0.025)
        let sides = [
            Face(origin: face.point(u.lowerBound + 0.02, 0, 0), right: face.normal, normal: -face.right, width: depth),
            Face(origin: face.point(u.upperBound - 0.02, 0, depth), right: -face.normal, normal: face.right, width: depth)
        ]
        for side in sides {
            glass.panel(side, 0...side.width, 0.12...top)
            frame.block(side, 0...side.width, 0.12...0.18, -0.04...0.01)
            frame.block(side, 0...side.width, (rail - 0.03)...(rail + 0.03), -0.04...0.01)
        }
        for level in [Float(0.12), rail - 0.03, top - 0.06] { frame.block(face, u, level...(level + 0.06), front) }
        for step in 0...4 {
            let x = u.lowerBound + (u.upperBound - u.lowerBound - f) * Float(step) / 4
            frame.block(face, x...(x + f), 0.12...top, front)
        }
        // Lower lights are frosted, so the things kept on a loggia stay hidden.
        meshes[.frosted, default: MeshWriter()].panel(face, u, 0.18...(rail - 0.03), depth: depth - 0.045)
        (meshes[.frame], meshes[.pane]) = (frame, glass)
    }

    private func addBalcony(_ face: Face, _ u: ClosedRange<Float>, to meshes: inout FacadeMeshes) {
        let depth: Float = 1.4
        slab(face, u, depth: depth, to: &meshes)
        var frame = meshes[.frame] ?? MeshWriter()
        let top: ClosedRange<Float> = 1.08...1.13
        frame.block(face, u, top, (depth - 0.08)...(depth - 0.02))
        meshes[.frosted, default: MeshWriter()].panel(face, (u.lowerBound + 0.03)...(u.upperBound - 0.03), 0.16...1.08, depth: depth - 0.05)
        for edge in [u.lowerBound + 0.02, u.upperBound - 0.07] { frame.block(face, edge...(edge + 0.05), top, 0...(depth - 0.02)) }
        let sides = [
            Face(origin: face.point(u.lowerBound + 0.04, 0, 0), right: face.normal, normal: -face.right, width: depth - 0.05),
            Face(origin: face.point(u.upperBound - 0.04, 0, depth - 0.05), right: -face.normal, normal: face.right, width: depth - 0.05)
        ]
        for side in sides { meshes[.frosted, default: MeshWriter()].panel(side, 0...side.width, 0.16...1.08) }
        for x in [u.lowerBound + 0.03, (u.lowerBound + u.upperBound) / 2 - 0.02, u.upperBound - 0.07] {
            frame.block(face, x...(x + 0.04), 0.1...1.1, (depth - 0.075)...(depth - 0.03))
        }
        meshes[.frame] = frame
    }

    private func slab(_ face: Face, _ u: ClosedRange<Float>, depth: Float, to meshes: inout FacadeMeshes) {
        meshes[.trim, default: MeshWriter()].block(face, u, -0.1...0.12, 0...depth)
        shade(face, u, dark: -0.1, clear: -1.1, depth: 0.016, to: &meshes)
    }

    private func addEntrance(_ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, to meshes: inout FacadeMeshes) {
        let canopy = (u.lowerBound - 0.9)...(u.upperBound + 0.9)
        meshes[.panel, default: MeshWriter()].block(face, canopy, 2.62...2.9, 0...2.1)
        meshes[.lamp, default: MeshWriter()].quad(
            face.point(canopy.lowerBound + 0.3, 2.612, 1.5), face.point(canopy.lowerBound + 0.3, 2.612, 1.62),
            face.point(canopy.upperBound - 0.3, 2.612, 1.62), face.point(canopy.upperBound - 0.3, 2.612, 1.5)
        )
        for x in [canopy.lowerBound + 0.12, canopy.upperBound - 0.24] { meshes[.frame, default: MeshWriter()].block(face, x...(x + 0.12), 0...2.62, 1.8...1.92) }
        meshes[.panel, default: MeshWriter()].block(face, (u.lowerBound - 0.7)...u.lowerBound, 0...2.62, 0...0.05)
        meshes[.panel, default: MeshWriter()].block(face, u.upperBound...(u.upperBound + 0.7), 0...2.62, 0...0.05)
        meshes[.base, default: MeshWriter()].block(face, canopy, -0.05...0.12, 0...2)
        // House number plate and planters.
        meshes[.lamp, default: MeshWriter()].block(face, (u.upperBound + 0.18)...(u.upperBound + 0.5), 1.75...2.05, 0.05...0.075)
        for x in [canopy.lowerBound - 1.5, canopy.upperBound + 0.2] {
            meshes[.base, default: MeshWriter()].block(face, x...(x + 1.3), 0...0.55, 0.3...0.85)
            meshes[.green, default: MeshWriter()].blob(centre: face.point(x + 0.65, 0.7, 0.58), radius: Vector(0.62, 0.4, 0.32), seed: Int(x), rings: 5, segments: 9)
        }
    }

    // Soft shadow on a wall, darkest at one edge. Stands in for ambient occlusion baked into textures.
    private func shade(_ face: Face, _ u: ClosedRange<Float>, dark: Float, clear: Float, depth: Float, to meshes: inout FacadeMeshes) {
        let (low, high) = (min(dark, clear), max(dark, clear)), up: Float = dark < clear ? 0 : 1
        meshes[.shade, default: MeshWriter()].picture(
            face.point(u.lowerBound, low, depth), face.point(u.upperBound, low, depth), face.point(u.upperBound, high, depth), face.point(u.lowerBound, high, depth),
            uv: [SIMD2(0, up), SIMD2(1, up), SIMD2(1, 1 - up), SIMD2(0, 1 - up)]
        )
    }
}
