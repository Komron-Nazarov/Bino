import BinoCore
import simd

// Detailed storey of a block of flats: a stone grid two storeys high or bands on every floor, floor-to-ceiling glass set deep in it,
// metal ribs, glazed loggias, open balconies and a transparent ground floor.
struct ShowpieceFacade {
    let key: StoreyKey
    let height = FacadeModule.height

    static let glass: Float = -0.16
    static let pier: Float = 0.34
    private static let pierHalf: Float = 0.27
    private static let sill: Float = 0.12, head: Float = 2.72

    enum Bay { case window, loggia, balcony, entrance, shop }

    static func kind(of index: Int, bays: Int, key: StoreyKey) -> Bay {
        let isLong = bays >= 5
        if key.finish == .shop || key.finish == .ground {
            guard key.finish == .ground || key.variant == 0 else { return .window }
            let isDoor = bays > 8 ? index % 6 == 3 && index < bays - 1 : index == bays / 2
            let isTownhouse = bays == 2 && key.shape.width < 7
            return (isLong || key.shape.isOctagon || isTownhouse) && isDoor ? .entrance : .shop
        }
        guard key.style.hasBalconies else { return .window }
        let place = bays > 8 ? index % 6 : (index == bays - 2 ? 4 : index)
        guard isLong, key.finish == .typical, index < bays - 1, place == 1 || place == 4 else { return .window }
        return switch key.balconies {
        case .none, .ring: .window
        case .loggia: .loggia
        case .balcony: place == 1 ? .loggia : .balcony
        }
    }

    // The glass sits beside a strip of ribs; neighbours mirror each other.
    static func opening(on face: Face, bay index: Int, key: StoreyKey) -> (u: ClosedRange<Float>, v: ClosedRange<Float>) {
        let bays = FacadeModule.bayCount(face), width = face.width / Float(bays), kind = kind(of: index, bays: bays, key: key)
        let left = Float(index) * width + pierHalf, right = Float(index + 1) * width - pierHalf
        guard kind == .window, key.finish == .typical else {
            return (left...right, (kind == .entrance ? 0.06 : sill)...(kind == .entrance ? 2.6 : head))
        }
        if key.style == .gable { return (index == 0 ? left...(left + 1.5) : left...right, sill...head) }
        let glass: Float = switch key.windows {
        case .narrow: 1.35
        case .wide: key.style.isGlazed ? right - left : 2.05
        case .panoramic: right - left
        }
        let size = min(glass, right - left)
        if key.style == .brick {
            let middle = (left + right) / 2, half = min(size, 1.9) / 2
            return ((middle - half)...(middle + half), 0.3...2.55)
        }
        return (index % 2 == 0 ? left...(left + size) : (right - size)...right, sill...head)
    }

    func build() -> FacadeMeshes {
        var meshes: FacadeMeshes = [:]
        for (number, face) in FacadeModule.faces(of: key.shape).enumerated() {
            let bays = FacadeModule.bayCount(face), width = face.width / Float(bays)
            for index in 0..<bays { addBay(face, number: number, index: index, of: bays, width: width, to: &meshes) }
            if isPodium {
                addGrid(face, bays: bays, to: &meshes)
            } else if key.style.isBanded {
                addBands(face, bays: bays, to: &meshes)
            } else if key.style == .grid {
                addGrid(face, bays: bays, to: &meshes)
            } else {
                addCorners(face, to: &meshes)
            }
            if !isPodium { addStyle(face, bays: bays, to: &meshes) }
        }
        if key.balconies == .ring, key.finish == .typical { addRing(to: &meshes) }
        return meshes
    }

    private var isPodium: Bool { key.finish != .typical }
    private var isTopOfPair: Bool { key.variant % 2 == 1 }

    private func addCorners(_ face: Face, to meshes: inout FacadeMeshes) {
        for u in [0...Self.pierHalf, (face.width - Self.pierHalf)...face.width] { meshes[.wall, default: MeshWriter()].panel(face, u, 0...height, depth: 0.01) }
    }

    // Pale floor bands with dark metal between the windows.
    private func addBands(_ face: Face, bays: Int, to meshes: inout FacadeMeshes) {
        let width = face.width / Float(bays), d = Self.pier
        for index in 0...bays {
            let middle = Float(index) * width
            let u = index == 0 ? 0...Self.pierHalf : (index == bays ? (face.width - Self.pierHalf)...face.width : (middle - Self.pierHalf)...(middle + Self.pierHalf))
            meshes[index == 0 || index == bays ? .wall : .panel, default: MeshWriter()].block(face, u, 0...height, 0...0.07)
        }
        guard key.balconies != .ring, key.style != .portal, key.style != .ribbon, !key.style.hasFloors || abs(face.normal.z) < 0.5 || key.balconies == .none else { return }
        meshes[.wall, default: MeshWriter()].block(face, -d...(face.width + d), -0.3...0.14, 0...d)
        shade(face, 0...face.width, dark: -0.3, clear: -0.9, depth: 0.075, to: &meshes)
    }

    // Balconies all around: a thick pale slab, clear glass and a wooden deck.
    private func addRing(to meshes: inout FacadeMeshes) {
        let depth: Float = 1.5
        let inner = FacadeModule.outline(of: key.shape, y: 0), outer = FacadeModule.outline(of: key.shape, y: 0, grow: depth)
        let faces = FacadeModule.faces(of: key.shape)
        for index in outer.indices {
            let next = (index + 1) % outer.count, a = outer[index], b = outer[next], right = normalize(b - a)
            let edge = Face(origin: a, right: right, normal: cross(right, Vector(0, 1, 0)), width: length(b - a))
            let up = Vector(0, 0.12, 0), down = Vector(0, -0.22, 0)
            meshes[.wall, default: MeshWriter()].panel(edge, 0...edge.width, -0.22...0.16)
            meshes[.floor, default: MeshWriter()].quad(a + up, b + up, inner[next] + up, inner[index] + up)
            meshes[.wall, default: MeshWriter()].quad(inner[index] + down, inner[next] + down, b + down, a + down)
            meshes[.guardrail, default: MeshWriter()].panel(edge, 0...edge.width, 0.16...1.08, depth: -0.06)
            meshes[.frame, default: MeshWriter()].block(edge, 0...edge.width, 1.08...1.13, -0.09 ... -0.04)
            // Light lines: one along every slab and one down each corner.
            meshes[.lamp, default: MeshWriter()].block(edge, 0...edge.width, -0.15 ... -0.05, 0...0.03)
            meshes[.lamp, default: MeshWriter()].block(faces[index], 0...0.16, 0...height, 0.07...0.11)
            let face = faces[index], middle = face.width / 2
            shade(face, 0...face.width, dark: -0.22, clear: -1.2, depth: 0.075, to: &meshes)
            strip(face, (middle - 1.2)...(middle + 1.2), at: -0.225, depth: 0.5...0.56, to: &meshes)
            // Every other side has a wall between two flats and somebody's furniture.
            if (index + key.variant) % 2 == 0 {
                furnish(face, (face.width * 0.08)...(face.width * 0.42), depth: depth, seed: index + key.variant * 3, to: &meshes)
                meshes[.guardrail, default: MeshWriter()].panel(Face(origin: face.point(middle, 0, 0), right: face.normal, normal: -face.right, width: depth), 0...(depth - 0.1), 0.14...(height - 0.24))
            }
        }
    }

    private func addGrid(_ face: Face, bays: Int, to meshes: inout FacadeMeshes) {
        let width = face.width / Float(bays), d = Self.pier, surface: FacadeSurface = isPodium ? .accent : .wall
        var stone = meshes[surface] ?? MeshWriter()
        for index in 0...bays {
            let middle = Float(index) * width
            let u = index == 0 ? -d...Self.pierHalf : (index == bays ? (face.width - Self.pierHalf)...(face.width + d) : (middle - Self.pierHalf)...(middle + Self.pierHalf))
            stone.block(face, u, 0...height, 0...d)
        }
        meshes[surface] = stone
        let whole = -d...(face.width + d)
        switch key.finish {
        case .shop where key.variant > 0:
            meshes[.accent, default: MeshWriter()].block(face, whole, -0.3...0.12, 0...(d + 0.02))
        case .ground, .shop:
            meshes[.base, default: MeshWriter()].block(face, whole, -0.05...0.1, 0...(d + 0.03))
            // One thin canopy ties the glazed fronts together.
            meshes[.panel, default: MeshWriter()].block(face, whole, 2.74...2.98, 0...0.62)
            if bays >= 5 { strip(face, 0.2...(face.width - 0.2), at: 2.735, depth: 0.42...0.48, to: &meshes) }
        case .lower:
            meshes[.panel, default: MeshWriter()].block(face, whole, -0.12...0.12, 0...0.1)
        default:
            if isTopOfPair {
                meshes[.panel, default: MeshWriter()].block(face, 0...face.width, -0.2...0.12, 0...0.1)
            } else {
                meshes[.wall, default: MeshWriter()].block(face, -d - 0.02...(face.width + d + 0.02), -0.28...0.12, 0...(d + 0.02))
                shade(face, 0...face.width, dark: -0.28, clear: -0.85, depth: 0.012, to: &meshes)
            }
        }
    }

    private func addBay(_ face: Face, number: Int, index: Int, of bays: Int, width: Float, to meshes: inout FacadeMeshes) {
        let kind = Self.kind(of: index, bays: bays, key: key), (u, v) = Self.opening(on: face, bay: index, key: key)
        let left = Float(index) * width + Self.pierHalf, right = Float(index + 1) * width - Self.pierHalf
        let depth = kind == .entrance ? -1.3 : Self.glass
        // Brick houses have walls where the others have metal.
        let wall: FacadeSurface = key.style == .brick && !isPodium ? .wall : .panel
        var metal = meshes[wall] ?? MeshWriter()
        metal.panel(face, left...right, 0...v.lowerBound)
        metal.panel(face, left...right, v.upperBound...height)
        for side in [left...u.lowerBound, u.upperBound...right] where side.upperBound - side.lowerBound > 0.1 {
            metal.panel(face, side, v)
            if key.style.isBanded || key.style == .brick { continue }
            for x in stride(from: side.lowerBound + 0.05, to: side.upperBound - 0.04, by: 0.135) { metal.block(face, x...(x + 0.055), 0.12...(height - 0.2), 0...0.15) }
        }
        meshes[wall] = metal
        addReveal(face, u, v, depth, to: &meshes)
        addRoom(face, number: number, index: index, of: bays, u: u, v: v, depth: depth, kind: kind, to: &meshes)
        meshes[.pane, default: MeshWriter()].panel(face, u, v, depth: depth)
        addFrame(face, u, v, depth: depth, kind: kind, to: &meshes)
        let wide = left...right
        switch kind {
        case .window: if isPodium || (key.balconies != .ring && key.style != .portal && !(key.style.hasFloors && key.balconies != .none && abs(face.normal.z) > 0.5)) { addRailing(face, u, depth: 0.06, to: &meshes) }
        case .loggia: addLoggia(face, wide, seed: index + number * 3, to: &meshes)
        case .balcony: addBalcony(face, wide, seed: index + number * 3, to: &meshes)
        case .entrance: addEntrance(face, u, to: &meshes)
        case .shop: break
        }
    }

    private func addRoom(
        _ face: Face, number: Int, index: Int, of bays: Int, u: ClosedRange<Float>, v: ClosedRange<Float>, depth: Float, kind: Bay, to meshes: inout FacadeMeshes
    ) {
        let isLobby = kind == .entrance || (kind == .shop && key.finish == .shop)
        guard let room = Self.room(face, number: number, index: index, of: bays, u: u, v: v, front: depth - 0.03, isLobby: isLobby, kind: isLobby ? 2 : index * 3 + number * 5 + key.variant * 7) else { return }
        room.add(to: &meshes[isLobby ? .lobby : .room, default: MeshWriter()], window: u)
    }

    // Rooms at a corner share the space, so the short side gets drawn curtains instead of a deep room.
    static func room(
        _ face: Face, number: Int, index: Int, of bays: Int, u: ClosedRange<Float>, v: ClosedRange<Float>, front: Float, isLobby: Bool, kind: Int
    ) -> WindowRoom? {
        let isShort = bays < 5, isEdge = index == 0 || index == bays - 1
        let inside = isShort ? 0.16 : Float(isEdge ? 0.1 : 0.4)
        let curtains: [Float] = [0.16, 0.24, 0.1, 0.34, 0.12, 0.2, 0.52, 0.14, 0.3, 0.18, 0.12]
        return WindowRoom(
            face: face, u: (u.lowerBound - inside)...(u.upperBound + inside), v: 0.04...2.78, front: front, depth: isShort && isEdge ? 0.4 : (isLobby ? 5 : 3.6),
            kind: kind, curtain: isLobby ? 0 : (isShort && isEdge ? 0.52 : curtains[kind % curtains.count])
        )
    }

    private func addFrame(_ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, depth: Float, kind: Bay, to meshes: inout FacadeMeshes) {
        var mesh = meshes[.frame] ?? MeshWriter()
        let f: Float = 0.05, front = (depth - 0.02)...(depth + 0.06)
        mesh.block(face, u.lowerBound...(u.lowerBound + f), v, front)
        mesh.block(face, (u.upperBound - f)...u.upperBound, v, front)
        mesh.block(face, u, v.lowerBound...(v.lowerBound + f), front)
        mesh.block(face, u, (v.upperBound - f)...v.upperBound, front)
        let width = u.upperBound - u.lowerBound
        let splits: [Float] = switch kind {
        case .window: width > 2.4 ? [0.33, 0.67] : (width > 1.6 ? [0.62] : [])
        case .entrance: [0.25, 0.5, 0.75]
        case .shop: [0.5]
        default: [0.5]
        }
        for split in splits.map({ u.lowerBound + width * $0 }) { mesh.block(face, (split - f * 0.5)...(split + f * 0.5), v, front) }
        meshes[.frame] = mesh
    }

    private func addReveal(_ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, _ d: Float, to meshes: inout FacadeMeshes) {
        let (u0, u1, v0, v1) = (u.lowerBound, u.upperBound, v.lowerBound, v.upperBound)
        var mesh = meshes[.panel] ?? MeshWriter()
        mesh.quad(face.point(u0, v0, 0), face.point(u0, v0, d), face.point(u0, v1, d), face.point(u0, v1, 0))
        mesh.quad(face.point(u1, v0, d), face.point(u1, v0, 0), face.point(u1, v1, 0), face.point(u1, v1, d))
        mesh.quad(face.point(u0, v0, 0), face.point(u1, v0, 0), face.point(u1, v0, d), face.point(u0, v0, d))
        mesh.quad(face.point(u0, v1, d), face.point(u1, v1, d), face.point(u1, v1, 0), face.point(u0, v1, 0))
        meshes[.panel] = mesh
    }

    // Clear glass with one rail on top.
    private func addRailing(_ face: Face, _ u: ClosedRange<Float>, depth: Float, to meshes: inout FacadeMeshes) {
        meshes[.guardrail, default: MeshWriter()].panel(face, u, 0.14...1.06, depth: depth)
        meshes[.frame, default: MeshWriter()].block(face, u, 1.06...1.11, (depth - 0.025)...(depth + 0.025))
    }

    private func sides(_ face: Face, _ u: ClosedRange<Float>, depth: Float) -> [Face] {
        [
            Face(origin: face.point(u.lowerBound + 0.02, 0, 0), right: face.normal, normal: -face.right, width: depth),
            Face(origin: face.point(u.upperBound - 0.02, 0, depth), right: -face.normal, normal: face.right, width: depth)
        ]
    }

    private func addLoggia(_ face: Face, _ u: ClosedRange<Float>, seed: Int, to meshes: inout FacadeMeshes) {
        let depth: Float = 1.45, f: Float = 0.05, top = height - 0.12
        slab(face, u, depth: depth + 0.06, to: &meshes)
        furnish(face, u, depth: depth, seed: seed + key.variant, to: &meshes)
        var frame = meshes[.frame] ?? MeshWriter(), glass = meshes[.guardrail] ?? MeshWriter()
        glass.panel(face, u, 0.12...top, depth: depth - 0.025)
        for side in sides(face, u, depth: depth) {
            glass.panel(side, 0...side.width, 0.12...top)
            frame.block(side, 0...side.width, 1.05...1.1, -0.04...0.01)
        }
        for level in [Float(0.12), 1.05, top - 0.06] { frame.block(face, u, level...(level + 0.05), (depth - f)...depth) }
        for share in [Float(0), 0.5, 1] {
            let x = u.lowerBound + (u.upperBound - u.lowerBound - f) * share
            frame.block(face, x...(x + f), 0.12...top, (depth - f)...depth)
        }
        (meshes[.frame], meshes[.guardrail]) = (frame, glass)
    }

    private func addBalcony(_ face: Face, _ u: ClosedRange<Float>, seed: Int, to meshes: inout FacadeMeshes) {
        let depth: Float = 1.6
        slab(face, u, depth: depth, to: &meshes)
        furnish(face, u, depth: depth, seed: seed + key.variant * 3 + 1, to: &meshes)
        addRailing(face, u, depth: depth - 0.06, to: &meshes)
        for (index, side) in sides(face, u, depth: depth - 0.06).enumerated() {
            // One side is a wind screen of full height.
            let top: Float = index == key.variant / 2 ? height - 0.12 : 1.06
            meshes[.guardrail, default: MeshWriter()].panel(side, 0...side.width, 0.14...top)
            meshes[.frame, default: MeshWriter()].block(side, 0...side.width, 1.06...1.11, -0.04...0.01)
        }
    }

    private func slab(_ face: Face, _ u: ClosedRange<Float>, depth: Float, to meshes: inout FacadeMeshes) {
        meshes[.wall, default: MeshWriter()].block(face, u, -0.12...0.12, 0...depth)
        meshes[.floor, default: MeshWriter()].quad(face.point(u.lowerBound, 0.125, depth - 0.1), face.point(u.upperBound, 0.125, depth - 0.1), face.point(u.upperBound, 0.125, 0), face.point(u.lowerBound, 0.125, 0))
        shade(face, u, dark: -0.12, clear: -1.1, depth: 0.016, to: &meshes)
        let middle = (u.lowerBound + u.upperBound) / 2
        strip(face, (middle - 0.5)...(middle + 0.5), at: -0.125, depth: 0.3...0.36, to: &meshes)
    }

    // A chair with cushions, a low table and a plant; every floor keeps them a little differently.
    func furnish(_ face: Face, _ u: ClosedRange<Float>, depth: Float, seed: Int, to meshes: inout FacadeMeshes) {
        let floor: Float = 0.125, width = u.upperBound - u.lowerBound, isMirrored = seed % 2 == 0
        func x(_ share: Float) -> Float { u.lowerBound + width * (isMirrored ? 1 - share : share) }
        func soft(_ surface: FacadeSurface, _ share: Float, _ y: Float, _ d: Float, _ size: Vector) {
            let along = abs(face.right.x) > 0.5
            meshes[surface, default: MeshWriter()].soft(centre: face.point(x(share), floor + y, d), size: along ? size : Vector(size.z, size.y, size.x), bevel: 0.03)
        }
        switch seed % 4 {
        case 0, 1:
            soft(.cloth, 0.3, 0.3, 0.55, Vector(0.75, 0.2, 0.7))
            soft(.cloth, 0.3, 0.6, 0.24, Vector(0.75, 0.5, 0.16))
            soft(.panel, 0.3, 0.1, 0.55, Vector(0.6, 0.2, 0.55))
            soft(.panel, 0.58, 0.35, 0.6, Vector(0.45, 0.05, 0.45))
            soft(.panel, 0.58, 0.17, 0.6, Vector(0.08, 0.32, 0.08))
        case 2:
            soft(.cloth, 0.45, 0.28, 0.5, Vector(1.5, 0.2, 0.7))
            soft(.cloth, 0.45, 0.55, 0.22, Vector(1.5, 0.45, 0.16))
            soft(.panel, 0.45, 0.09, 0.5, Vector(1.4, 0.18, 0.6))
        default:
            soft(.panel, 0.4, 0.7, 0.6, Vector(0.8, 0.04, 0.6))
            soft(.panel, 0.4, 0.35, 0.6, Vector(0.06, 0.68, 0.06))
            for share in [Float(0.16), 0.64] { soft(.cloth, share, 0.45, 0.6, Vector(0.42, 0.06, 0.42)); soft(.panel, share, 0.22, 0.6, Vector(0.3, 0.42, 0.3)) }
        }
        soft(.base, 0.88, 0.22, 0.34, Vector(0.38, 0.44, 0.38))
        let plant = face.point(x(0.88), floor + 0.85, 0.34)
        TreeModule.cover(centre: plant, radius: Vector(0.26, 0.42, 0.26), middle: plant - Vector(0, 0.4, 0), count: 12, size: 0.42, seed: seed, into: &meshes[.foliage, default: MeshWriter()])
    }

    private func addEntrance(_ face: Face, _ u: ClosedRange<Float>, to meshes: inout FacadeMeshes) {
        let canopy = (u.lowerBound - 0.6)...(u.upperBound + 0.6)
        meshes[.panel, default: MeshWriter()].block(face, canopy, 2.72...3.0, 0.5...2.9)
        for d in [Float(1), 1.7, 2.4] { strip(face, (canopy.lowerBound + 0.35)...(canopy.upperBound - 0.35), at: 2.715, depth: d...(d + 0.05), to: &meshes) }
        for x in [canopy.lowerBound + 0.1, canopy.upperBound - 0.18] { meshes[.frame, default: MeshWriter()].block(face, x...(x + 0.08), 0...2.72, 2.6...2.68) }
        meshes[.base, default: MeshWriter()].block(face, canopy, -0.05...0.06, 0...3)
        // Door handles and planters.
        for x in [Float(-0.09), 0.06] {
            let middle = (u.lowerBound + u.upperBound) / 2
            meshes[.lampMetal, default: MeshWriter()].block(face, (middle + x)...(middle + x + 0.03), 0.7...1.7, -1.24...(-1.18))
        }
        for x in [canopy.lowerBound - 1.55, canopy.upperBound + 0.25] {
            meshes[.panel, default: MeshWriter()].block(face, x...(x + 1.3), 0...0.55, 0.75...1.3)
            for part in 0..<3 {
                let centre = face.point(x + 0.25 + Float(part) * 0.4, 0.8, 1.02)
                TreeModule.cover(centre: centre, radius: Vector(0.26, 0.3, 0.26), middle: centre - Vector(0, 0.4, 0), count: 14, size: 0.4, seed: part + Int(x), into: &meshes[.foliage, default: MeshWriter()])
            }
        }
    }

    // A thin light line that looks down.
    func strip(_ face: Face, _ u: ClosedRange<Float>, at y: Float, depth d: ClosedRange<Float>, to meshes: inout FacadeMeshes) {
        meshes[.lamp, default: MeshWriter()].block(face, u, (y - 0.02)...y, d)
    }

    // Soft shadow on a wall, darkest at one edge. Stands in for ambient occlusion baked into textures.
    func shade(_ face: Face, _ u: ClosedRange<Float>, dark: Float, clear: Float, depth: Float, to meshes: inout FacadeMeshes) {
        let (low, high) = (min(dark, clear), max(dark, clear)), up: Float = dark < clear ? 0 : 1
        meshes[.shade, default: MeshWriter()].picture(
            face.point(u.lowerBound, low, depth), face.point(u.upperBound, low, depth), face.point(u.upperBound, high, depth), face.point(u.lowerBound, high, depth),
            uv: [SIMD2(0, up), SIMD2(1, up), SIMD2(1, 1 - up), SIMD2(0, 1 - up)]
        )
    }
}
