import simd

enum NeighbourSurface: Hashable {
    case wall(Int), base, trim, glass, lit, rail, roof, sign
}

// A plain city house with real window reveals, balconies and a roof. All neighbours share a few merged meshes.
struct NeighbourModule {
    let centre: Vector
    let width: Float
    let depth: Float
    let floors: Int
    let tone: Int
    let seed: Int

    private static let floor = FacadeModule.height
    private static let reveal: Float = 0.22

    func build(into meshes: inout [NeighbourSurface: MeshWriter]) {
        var random = NoiseGenerator(state: UInt64(seed) &* 7_919 &+ 13)
        let height = Float(floors) * Self.floor
        let hasShop = random.next() > 0.55, hasGable = floors <= 4 && random.next() > 0.3
        let hasBalconies = floors > 3, isStriped = random.next() > 0.5
        let faces = MeshWriter.boxFaces(centre: centre + Vector(0, height / 2, 0), size: Vector(width, height, depth))
        for (index, face) in faces.enumerated() {
            let isLong = face.width >= min(width, depth) + 0.1
            let bays = max(2, Int((face.width / 3.1).rounded())), bay = face.width / Float(bays)
            let pane: Float = isLong ? 1.6 : 1.3
            let door = isLong && index < 2 ? bays / 2 : -1
            piers(face, bays: bays, bay: bay, pane: pane, height: height, &meshes)
            for level in 0..<floors {
                let bottom = Float(level) * Self.floor
                for column in 0..<bays {
                    let middle = (Float(column) + 0.5) * bay, u = (middle - pane / 2)...(middle + pane / 2)
                    let isShop = level == 0 && hasShop && isLong
                    let isDoor = level == 0 && column == door
                    let hasBalcony = hasBalconies && isLong && level > 0 && (column + seed) % 4 == 1
                    let sill: Float = isDoor ? 0.05 : (isShop ? 0.35 : (hasBalcony ? 0.12 : 0.9))
                    let top: Float = isShop ? 2.6 : 2.45
                    window(face, u, (bottom + sill)...(bottom + top), storey: bottom...(bottom + Self.floor), isLit: random.next() < (isShop ? 0.8 : 0.34), hasSill: !isDoor && !hasBalcony, &meshes)
                    if hasBalcony { balcony(face, middle: middle, y: bottom, &meshes) }
                }
            }
            meshes[.base, default: MeshWriter()].block(face, 0...face.width, 0...0.3, -0.05...0.06)
            if hasShop, isLong { meshes[.sign, default: MeshWriter()].block(face, (bay * 0.2)...(face.width * 0.45), 2.72...3.12, 0...0.12) }
            if isStriped {
                for level in 1..<max(floors, 2) where level < floors {
                    let y = Float(level) * Self.floor
                    meshes[.trim, default: MeshWriter()].block(face, 0...face.width, (y - 0.08)...(y + 0.08), 0...0.05)
                }
            }
            meshes[.trim, default: MeshWriter()].block(face, -0.12...(face.width + 0.12), (height - 0.05)...(height + 0.35), -0.3...0.14)
        }
        if hasGable { gable(height: height + 0.3, &meshes) } else { flatRoof(height: height, &random, &meshes) }
    }

    // Wall strips between the windows run the whole height.
    private func piers(_ face: Face, bays: Int, bay: Float, pane: Float, height: Float, _ meshes: inout [NeighbourSurface: MeshWriter]) {
        for column in 0...bays {
            let start = column == 0 ? 0 : (Float(column) - 0.5) * bay + pane / 2
            let end = column == bays ? face.width : (Float(column) + 0.5) * bay - pane / 2
            meshes[.wall(tone), default: MeshWriter()].panel(face, start...end, 0...height)
        }
    }

    private func window(
        _ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, storey: ClosedRange<Float>, isLit: Bool, hasSill: Bool,
        _ meshes: inout [NeighbourSurface: MeshWriter]
    ) {
        let (u0, u1, v0, v1, back) = (u.lowerBound, u.upperBound, v.lowerBound, v.upperBound, -Self.reveal)
        var wall = MeshWriter()
        wall.panel(face, u, storey.lowerBound...v0)
        wall.panel(face, u, v1...storey.upperBound)
        wall.quad(face.point(u0, v0, 0), face.point(u0, v0, back), face.point(u0, v1, back), face.point(u0, v1, 0))
        wall.quad(face.point(u1, v0, back), face.point(u1, v0, 0), face.point(u1, v1, 0), face.point(u1, v1, back))
        wall.quad(face.point(u0, v1, back), face.point(u1, v1, back), face.point(u1, v1, 0), face.point(u0, v1, 0))
        wall.quad(face.point(u0, v0, 0), face.point(u1, v0, 0), face.point(u1, v0, back), face.point(u0, v0, back))
        meshes[.wall(tone), default: MeshWriter()].append(wall)
        meshes[isLit ? .lit : .glass, default: MeshWriter()].panel(face, u, v, depth: back)
        var trim = MeshWriter()
        let middle = u0 + (u1 - u0) * 0.42, bar: Float = 0.05
        trim.panel(face, (middle - bar)...(middle + bar), v, depth: back + 0.03)
        trim.panel(face, u0...(u0 + bar * 1.4), v, depth: back + 0.03)
        trim.panel(face, (u1 - bar * 1.4)...u1, v, depth: back + 0.03)
        trim.panel(face, u, v0...(v0 + bar * 1.4), depth: back + 0.03)
        trim.panel(face, u, (v1 - bar * 1.4)...v1, depth: back + 0.03)
        if hasSill { trim.block(face, (u0 - 0.08)...(u1 + 0.08), (v0 - 0.06)...v0, 0...0.1) }
        meshes[.trim, default: MeshWriter()].append(trim)
    }

    private func balcony(_ face: Face, middle: Float, y: Float, _ meshes: inout [NeighbourSurface: MeshWriter]) {
        let u = (middle - 1.35)...(middle + 1.35)
        meshes[.base, default: MeshWriter()].block(face, u, (y - 0.08)...(y + 0.1), 0...1.25)
        var rail = MeshWriter()
        rail.block(face, u, (y + 1.08)...(y + 1.14), 1.17...1.23)
        for side in [u.lowerBound + 0.03, u.upperBound - 0.03] {
            rail.block(face, (side - 0.03)...(side + 0.03), (y + 1.08)...(y + 1.14), 0...1.2)
            meshes[.wall(tone), default: MeshWriter()].block(face, (side - 0.02)...(side + 0.02), (y + 0.16)...(y + 0.98), 0...1.18)
        }
        meshes[.rail, default: MeshWriter()].append(rail)
        var apron = MeshWriter()
        let (a, b, low, high) = (u.lowerBound, u.upperBound, y + 0.16, y + 0.98)
        apron.block(face, a...b, low...high, 1.18...1.22)
        apron.quad(face.point(b, low, 1.18), face.point(a, low, 1.18), face.point(a, high, 1.18), face.point(b, high, 1.18))
        meshes[.wall(tone), default: MeshWriter()].append(apron)
    }

    private func flatRoof(height: Float, _ random: inout NoiseGenerator, _ meshes: inout [NeighbourSurface: MeshWriter]) {
        var roof = MeshWriter()
        let half = Vector(width / 2, 0, depth / 2), top = centre + Vector(0, height, 0)
        roof.cap([
            top + Vector(-half.x, 0, half.z), top + Vector(half.x, 0, half.z), top + Vector(half.x, 0, -half.z), top + Vector(-half.x, 0, -half.z)
        ])
        meshes[.base, default: MeshWriter()].append(roof)
        var house = MeshWriter()
        house.box(centre: top + Vector((random.next() - 0.5) * width * 0.5, 1.2, 0), size: Vector(min(width * 0.3, 5), 2.4, min(depth * 0.4, 4)))
        meshes[.wall(tone), default: MeshWriter()].append(house)
        var vents = MeshWriter()
        for _ in 0..<4 {
            vents.box(centre: top + Vector((random.next() - 0.5) * width * 0.85, 0.5, (random.next() - 0.5) * depth * 0.7), size: Vector(0.7, 1, 0.7))
        }
        meshes[.base, default: MeshWriter()].append(vents)
    }

    private func gable(height: Float, _ meshes: inout [NeighbourSurface: MeshWriter]) {
        let isWide = width >= depth, over: Float = 0.5
        let along = (isWide ? width : depth) / 2, across = (isWide ? depth : width) / 2, rise = across * 0.62
        func point(_ a: Float, _ c: Float, _ y: Float) -> Vector {
            centre + (isWide ? Vector(a, height + y, c) : Vector(c, height + y, -a))
        }
        let low = -over * 0.62
        var roof = MeshWriter()
        roof.quad(point(-along - over, across + over, low), point(along + over, across + over, low), point(along + over, 0, rise), point(-along - over, 0, rise))
        roof.quad(point(along + over, -across - over, low), point(-along - over, -across - over, low), point(-along - over, 0, rise), point(along + over, 0, rise))
        meshes[.roof, default: MeshWriter()].append(roof)
        var ends = MeshWriter()
        ends.triangle(point(along, across, 0), point(along, -across, 0), point(along, 0, rise))
        ends.triangle(point(-along, -across, 0), point(-along, across, 0), point(-along, 0, rise))
        meshes[.wall(tone), default: MeshWriter()].append(ends)
        var chimney = MeshWriter()
        let foot = point(along * 0.45, across * 0.3, rise * 0.8)
        chimney.box(centre: foot, size: Vector(0.8, 2.2, 0.8))
        meshes[.base, default: MeshWriter()].append(chimney)
    }
}
