import simd

enum NeighbourSurface: Hashable {
    case wall(Int), base, trim, frame, glass, lit, railing, metal, roof, sign, green
}

// City houses of six kinds. All of them share a few merged meshes.
struct NeighbourModule {
    enum Style: Int, CaseIterable { case loft, office, ribbon, tower, shifted, terraced }

    let centre: Vector
    let width: Float
    let depth: Float
    let floors: Int
    let style: Style
    let seed: Int

    private static let floor = FacadeModule.height
    private typealias Meshes = [NeighbourSurface: MeshWriter]

    // Wall material of each kind, see SiteEnvironment.tones.
    private var tone: Int { style.rawValue }

    func build(into meshes: inout [NeighbourSurface: MeshWriter]) {
        var random = NoiseGenerator(state: UInt64(seed) &* 7_919 &+ 13)
        guard style == .terraced, floors > 5, min(width, depth) > 11 else {
            body(centre: centre, width: width, depth: depth, floors: floors, from: 0, &random, &meshes)
            return flatRoof(centre: centre, width: width, depth: depth, height: Float(floors) * Self.floor, &random, &meshes)
        }
        // The last storeys step back and leave a green terrace.
        let low = floors - 2, isWide = width > depth, size = isWide ? SIMD2(width * 0.62, depth - 3) : SIMD2(width - 3, depth * 0.62)
        body(centre: centre, width: width, depth: depth, floors: low, from: 0, &random, &meshes)
        flatRoof(centre: centre, width: width, depth: depth, height: Float(low) * Self.floor, isTerrace: true, &random, &meshes)
        body(centre: centre, width: size.x, depth: size.y, floors: floors, from: low, &random, &meshes)
        flatRoof(centre: centre, width: size.x, depth: size.y, height: Float(floors) * Self.floor, &random, &meshes)
    }

    private func body(centre: Vector, width: Float, depth: Float, floors: Int, from first: Int, _ random: inout NoiseGenerator, _ meshes: inout Meshes) {
        let bottom = Float(first) * Self.floor, height = Float(floors) * Self.floor
        let faces = MeshWriter.boxFaces(centre: centre + Vector(0, (bottom + height) / 2, 0), size: Vector(width, height - bottom, depth))
        for face in faces {
            let bayWidth: Float = switch style {
            case .loft: 3.7
            case .office: 3
            case .ribbon: 4.2
            case .tower: 2.7
            case .shifted: 3.3
            case .terraced: 3.5
            }
            let bays = max(2, Int((face.width / bayWidth).rounded())), bay = face.width / Float(bays), isLong = face.width >= min(width, depth) + 0.1
            for level in 0..<(floors - first) {
                let y = Float(level) * Self.floor, isGround = first == 0 && level == 0
                var isHomeLit = false, left = 0
                for column in 0..<bays {
                    if left == 0 { (isHomeLit, left) = (random.next() < (isGround ? 0.7 : 0.27), style == .office ? 5 : 2 + Int(random.next() * 1.99)) }
                    left -= 1
                    let start = Float(column) * bay, isLit = isHomeLit && (isGround || random.next() > 0.12)
                    opening(face, start...(start + bay), y: y, level: level + first, column: column, bays: bays, isGround: isGround, isLong: isLong, isLit: isLit, &meshes)
                }
                bands(face, y: y, level: level, isGround: isGround, isLong: isLong, &meshes)
            }
            verticals(face, bays: bays, bay: bay, height: height - bottom, hasGround: first == 0, &meshes)
        }
    }

    private func opening(
        _ face: Face, _ span: ClosedRange<Float>, y: Float, level: Int, column: Int, bays: Int, isGround: Bool, isLong: Bool, isLit: Bool, _ meshes: inout Meshes
    ) {
        let bay = span.upperBound - span.lowerBound, middle = span.lowerBound + bay / 2
        var half: Float, low: Float, high: Float, shift: Float = 0, reveal: Float = 0.28, hasBalcony = false
        switch style {
        case .loft: (half, low, high) = (bay * 0.36, 0.55, 2.65)
        case .office: (half, low, high, reveal) = (bay * 0.5, 0.35, 2.95, 0.06)
        case .ribbon: (half, low, high, reveal) = (bay * 0.5, 0.15, 2.65, 0.5)
        case .tower: (half, low, high) = (bay * 0.33, 0.3, 2.75)
        case .shifted:
            (half, low, high) = (bay * ((column + level) % 3 == 0 ? 0.4 : 0.24), 0.2, 2.7)
            shift = (level % 2 == 0 ? -1 : 1) * bay * 0.07
        case .terraced:
            (half, low, high) = (bay * 0.38, 0.15, 2.65)
            hasBalcony = isLong && (column + seed) % 3 == 1
        }
        if style == .loft, isLong, (column + seed) % 5 == 2 { (low, hasBalcony) = (0.15, true) }
        if isGround { (half, low, high, shift, hasBalcony, reveal) = (bay * 0.42, 0.12, 2.6, 0, false, 0.2) }
        let u = max(middle + shift - half, span.lowerBound)...min(middle + shift + half, span.upperBound), v = (y + low)...(y + high), back = -reveal
        var wall = MeshWriter()
        wall.panel(face, span.lowerBound...u.lowerBound, y...(y + Self.floor))
        wall.panel(face, u.upperBound...span.upperBound, y...(y + Self.floor))
        wall.panel(face, u, y...v.lowerBound)
        wall.panel(face, u, v.upperBound...(y + Self.floor))
        let (u0, u1, v0, v1) = (u.lowerBound, u.upperBound, v.lowerBound, v.upperBound)
        if style != .ribbon || isGround {
            wall.quad(face.point(u0, v0, 0), face.point(u0, v0, back), face.point(u0, v1, back), face.point(u0, v1, 0))
            wall.quad(face.point(u1, v0, back), face.point(u1, v0, 0), face.point(u1, v1, 0), face.point(u1, v1, back))
        }
        wall.quad(face.point(u0, v1, back), face.point(u1, v1, back), face.point(u1, v1, 0), face.point(u0, v1, 0))
        wall.quad(face.point(u0, v0, 0), face.point(u1, v0, 0), face.point(u1, v0, back), face.point(u0, v0, back))
        meshes[isGround ? .base : .wall(tone), default: MeshWriter()].append(wall)
        meshes[isLit ? .lit : .glass, default: MeshWriter()].panel(face, u, v, depth: back)
        var frame = MeshWriter()
        let bar: Float = 0.045, count = max(1, Int((u1 - u0) / 1.3))
        for step in 0...count {
            let x = min(max(u0 + (u1 - u0) * Float(step) / Float(count), u0 + bar), u1 - bar)
            frame.panel(face, (x - bar)...(x + bar), v, depth: back + 0.04)
        }
        frame.panel(face, u, v0...(v0 + bar * 1.6), depth: back + 0.045)
        frame.panel(face, u, (v1 - bar * 1.6)...v1, depth: back + 0.045)
        meshes[.frame, default: MeshWriter()].append(frame)
        if hasBalcony { balcony(face, (u0 - 0.35)...(u1 + 0.35), y: y, &meshes) }
        if isGround, isLong, column % 2 == seed % 2, column < bays - 1 {
            meshes[.sign, default: MeshWriter()].block(face, (u0 + 0.2)...(u0 + min(1.9, u1 - u0 - 0.2)), (y + 2.68)...(y + 2.9), 0...0.08)
        }
    }

    private func bands(_ face: Face, y: Float, level: Int, isGround: Bool, isLong: Bool, _ meshes: inout Meshes) {
        let whole = 0...face.width
        if isGround {
            meshes[.metal, default: MeshWriter()].block(face, whole, (y + 2.9)...(y + 3.05), 0...(isLong ? 0.9 : 0.15))
            return
        }
        switch style {
        case .ribbon:
            // White slabs wrap the house and carry glass railings.
            let reach: Float = isLong ? 1.3 : 0.25
            meshes[.trim, default: MeshWriter()].block(face, -reach * 0.2...(face.width + reach * 0.2), (y - 0.18)...(y + 0.14), 0...reach)
            guard isLong else { return }
            meshes[.railing, default: MeshWriter()].panel(face, whole, (y + 0.14)...(y + 1.08), depth: reach - 0.05)
            meshes[.frame, default: MeshWriter()].block(face, whole, (y + 1.08)...(y + 1.13), (reach - 0.08)...(reach - 0.03))
        case .office: meshes[.metal, default: MeshWriter()].block(face, whole, (y - 0.05)...(y + 0.35), 0...0.05)
        case .loft where level % 2 == 1: meshes[.trim, default: MeshWriter()].block(face, whole, (y - 0.1)...(y + 0.06), 0...0.08)
        case .shifted: meshes[.metal, default: MeshWriter()].block(face, whole, (y - 0.06)...(y + 0.02), 0...0.03)
        case .terraced: meshes[.trim, default: MeshWriter()].block(face, whole, (y - 0.14)...(y + 0.06), 0...0.12)
        default: break
        }
    }

    private func verticals(_ face: Face, bays: Int, bay: Float, height: Float, hasGround: Bool, _ meshes: inout Meshes) {
        let low: Float = hasGround ? 3.05 : 0
        switch style {
        case .office:
            for x in stride(from: Float(0), through: face.width + 0.01, by: bay / 2) { meshes[.metal, default: MeshWriter()].block(face, (x - 0.04)...(x + 0.04), low...height, 0...0.22) }
        case .tower:
            for index in 0...bays {
                let x = Float(index) * bay
                meshes[.trim, default: MeshWriter()].block(face, (x - 0.24)...(x + 0.24), low...(height + 1.2), 0...0.4)
            }
        case .loft:
            for index in 0...bays { meshes[.wall(tone), default: MeshWriter()].block(face, (Float(index) * bay - 0.2)...(Float(index) * bay + 0.2), low...height, 0...0.12) }
        default: break
        }
    }

    private func balcony(_ face: Face, _ u: ClosedRange<Float>, y: Float, _ meshes: inout Meshes) {
        meshes[.trim, default: MeshWriter()].block(face, u, (y - 0.12)...(y + 0.1), 0...1.35)
        meshes[.railing, default: MeshWriter()].panel(face, u, (y + 0.12)...(y + 1.06), depth: 1.3)
        meshes[.railing, default: MeshWriter()].quad(face.point(u.upperBound, y + 0.12, 1.3), face.point(u.upperBound, y + 0.12, 0), face.point(u.upperBound, y + 1.06, 0), face.point(u.upperBound, y + 1.06, 1.3))
        meshes[.railing, default: MeshWriter()].quad(face.point(u.lowerBound, y + 0.12, 0), face.point(u.lowerBound, y + 0.12, 1.3), face.point(u.lowerBound, y + 1.06, 1.3), face.point(u.lowerBound, y + 1.06, 0))
        meshes[.frame, default: MeshWriter()].block(face, u, (y + 1.06)...(y + 1.11), 1.27...1.32)
    }

    private func flatRoof(centre: Vector, width: Float, depth: Float, height: Float, isTerrace: Bool = false, _ random: inout NoiseGenerator, _ meshes: inout Meshes) {
        var roof = MeshWriter()
        let half = Vector(width / 2, 0, depth / 2), top = centre + Vector(0, height, 0)
        roof.cap([top + Vector(-half.x, 0, half.z), top + Vector(half.x, 0, half.z), top + Vector(half.x, 0, -half.z), top + Vector(-half.x, 0, -half.z)])
        meshes[.roof, default: MeshWriter()].append(roof)
        for face in MeshWriter.boxFaces(centre: top + Vector(0, 0.45, 0), size: Vector(width, 0.9, depth)) {
            let surface: NeighbourSurface = style == .ribbon || style == .tower ? .trim : .wall(tone)
            meshes[surface, default: MeshWriter()].block(face, -0.05...(face.width + 0.05), 0...0.9, -0.25...0.05)
            meshes[surface, default: MeshWriter()].quad(face.point(face.width, 0, -0.25), face.point(0, 0, -0.25), face.point(0, 0.9, -0.25), face.point(face.width, 0.9, -0.25))
            meshes[.metal, default: MeshWriter()].block(face, -0.08...(face.width + 0.08), 0.9...0.96, -0.3...0.1)
        }
        if isTerrace {
            for step in 0..<Int((width + depth) / 5) {
                let isAlongX = step % 2 == 0, share = random.next() - 0.5
                let place = top + (isAlongX ? Vector(share * (width - 2), 0.45, half.z - 0.9) : Vector(half.x - 0.9, 0.45, share * (depth - 2)))
                meshes[.green, default: MeshWriter()].blob(centre: place, radius: Vector(0.8, 0.7, 0.6), seed: step, rings: 4, segments: 6)
            }
            return
        }
        let house = Vector(min(width * 0.34, 7), 2.7, min(depth * 0.45, 5))
        meshes[.metal, default: MeshWriter()].box(centre: top + Vector((random.next() - 0.5) * width * 0.35, 1.35, 0), size: house)
        for _ in 0..<5 {
            meshes[.trim, default: MeshWriter()].box(centre: top + Vector((random.next() - 0.5) * width * 0.8, 0.5, (random.next() - 0.5) * depth * 0.6), size: Vector(1.4, 1, 1))
        }
    }
}
