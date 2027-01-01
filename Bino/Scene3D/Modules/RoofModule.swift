import BinoCore
import simd

struct RoofModule {
    static let crown: Float = 4.6
    static let glassCrown: Float = 13
    let shape: StoreyKey.Outline
    let style: RoofStyle
    var facade = FacadeStyle.grid
    // Place in a row of blocks.
    var index = 0

    // Local coordinates, zero is the top of the last storey.
    func build() -> FacadeMeshes {
        var meshes: FacadeMeshes = [:]
        if facade == .curtain {
            addGlassTop(to: &meshes)
            return shape.isStraight ? meshes : meshes.mapValues { $0.warped(turn: shape.turn, taper: shape.taper) }
        }
        if style == .pitched, !shape.isOctagon {
            if facade == .gable { addFrontGable(to: &meshes) } else { addGable(to: &meshes) }
            return meshes
        }
        if style == .flat {
            shape.depth < 12 ? addTerraceRoof(to: &meshes) : addTechnicalRoof(to: &meshes)
            return meshes
        }
        let top: Float = 0.02
        meshes[.green, default: MeshWriter()]
            .cap(FacadeModule.outline(of: shape, y: top))
        for face in FacadeModule.faces(of: shape) {
            meshes[.wall, default: MeshWriter()].block(face, 0...face.width, 0...0.95, -0.28...0.02)
            meshes[.wall, default: MeshWriter()].quad(
                face.point(face.width, 0, -0.28), face.point(0, 0, -0.28), face.point(0, 0.95, -0.28), face.point(face.width, 0.95, -0.28)
            )
            meshes[.frame, default: MeshWriter()].block(face, 0...face.width, 0.95...1.0, -0.32...0.06)
        }
        addGarden(to: &meshes)
        return meshes
    }

    // The glass goes on past the roof and hides everything that stands on it. Towers end in a slanting crown with light inside.
    private func addGlassTop(to meshes: inout FacadeMeshes) {
        let isTower = (shape.radius ?? 0) > 0, half = shape.width / 2
        func rim(_ point: Vector) -> Float { isTower ? 9 + 4.5 * (point.x * 0.8 - point.z * 0.6) / half : 2.1 }
        meshes[style == .garden ? .green : .base, default: MeshWriter()].cap(FacadeModule.outline(of: shape, y: 0.05))
        for (side, line) in GlassFacade.sides(of: shape).enumerated() {
            for index in 0..<(line.count - 1) {
                let face = GlassFacade.face(line[index], line[index + 1]), a = rim(line[index]), b = rim(line[index + 1])
                GlassFacade.addGlass(face, 0...face.width, 0...a, seed: side * 31 + index + 900, top: b, to: &meshes)
                // The same sheet from behind.
                let inner = Face(origin: face.point(face.width, 0, -0.05), right: -face.right, normal: -face.normal, width: face.width)
                GlassFacade.addGlass(inner, 0...face.width, 0...b, seed: side * 17 + index, top: a, to: &meshes)
                let out = face.normal * 0.02, back = face.normal * -0.07, left = line[index] + Vector(0, a, 0), right = line[index + 1] + Vector(0, b, 0), up = Vector(0, 0.06, 0)
                meshes[.frame, default: MeshWriter()].quad(left + out, right + out, right + out + up, left + out + up)
                meshes[.frame, default: MeshWriter()].quad(left + out + up, right + out + up, right + back + up, left + back + up)
                meshes[.frame, default: MeshWriter()].quad(right + back, left + back, left + back + up, right + back + up)
                guard isTower else { continue }
                let screen = [line[index], line[index + 1], line[index + 1] + Vector(0, b - 0.5, 0), line[index] + Vector(0, a - 0.5, 0)].map { $0 - face.normal * 0.9 }
                meshes[.cloth, default: MeshWriter()].quad(screen[0], screen[1], screen[2], screen[3])
                meshes[.cloth, default: MeshWriter()].quad(screen[1], screen[0], screen[3], screen[2])
                // Slender bars of light follow the slant.
                for share in face.width > 2.5 ? [Float(0.25), 0.75] : [0.5] {
                    let u = face.width * share, top = a + (b - a) * share - 0.7
                    meshes[.lamp, default: MeshWriter()].block(face, (u - 0.07)...(u + 0.07), 0.3...top, -0.6 ... -0.5)
                    meshes[.lamp, default: MeshWriter()].block(inner, (face.width - u - 0.07)...(face.width - u + 0.07), 0.3...top, 1...1.1)
                }
            }
        }
        if style == .garden { return addGarden(to: &meshes) }
        let size = Vector(shape.width * 0.42, isTower ? 5.5 : 1.8, shape.depth * 0.42), centre = Vector(0, size.y / 2, 0)
        meshes[.reveal, default: MeshWriter()].box(centre: centre, size: size)
        for x in [-size.x * 0.25, size.x * 0.25] { meshes[.frame, default: MeshWriter()].cylinder(base: Vector(x, size.y, 0), radius: min(1.2, size.x * 0.12), height: 0.15, sides: 18) }
        if isTower { meshes[.frame, default: MeshWriter()].cylinder(base: Vector(0, size.y, 0), radius: 0.35, top: 0.06, height: shape.turn == 0 ? 26 : 15, sides: 10) }
    }

    // A private house: gravel, a low parapet and two skylights.
    private func addTerraceRoof(to meshes: inout FacadeMeshes) {
        meshes[.base, default: MeshWriter()].cap(FacadeModule.outline(of: shape, y: 0.04))
        for face in FacadeModule.faces(of: shape) {
            meshes[.wall, default: MeshWriter()].block(face, -0.34...(face.width + 0.34), -0.28...0.5, -0.3...0.34)
            meshes[.wall, default: MeshWriter()].quad(face.point(face.width, 0, -0.3), face.point(0, 0, -0.3), face.point(0, 0.5, -0.3), face.point(face.width, 0.5, -0.3))
            meshes[.frame, default: MeshWriter()].block(face, -0.38...(face.width + 0.38), 0.5...0.55, -0.34...0.38)
        }
        for x in [-shape.width * 0.22, shape.width * 0.2] {
            meshes[.trim, default: MeshWriter()].box(centre: Vector(x, 0.16, -0.6), size: Vector(2.6, 0.3, 1.5))
            meshes[.glass, default: MeshWriter()].box(centre: Vector(x, 0.33, -0.6), size: Vector(2.4, 0.06, 1.3))
        }
    }

    // The tower ends in a light crown of fins.
    private func addCrown(to meshes: inout FacadeMeshes) {
        for face in FacadeModule.faces(of: shape) {
            for u in stride(from: Float(0.2), to: face.width, by: 0.55) { meshes[.wall, default: MeshWriter()].block(face, u...(u + 0.12), 0.9...4.3, 0...0.34) }
            meshes[.wall, default: MeshWriter()].block(face, -0.2...(face.width + 0.2), 4.3...Self.crown, -0.1...0.44)
            meshes[.lamp, default: MeshWriter()].block(face, 0...face.width, 1.12...1.17, 0.02...0.08)
        }
    }

    // Parapet with a coping, a set back lift house, ventilation, cooling units and masts.
    private func addTechnicalRoof(to meshes: inout FacadeMeshes) {
        meshes[.base, default: MeshWriter()].cap(FacadeModule.outline(of: shape, y: 0.04))
        for face in FacadeModule.faces(of: shape) {
            meshes[.wall, default: MeshWriter()].block(face, -0.34...(face.width + 0.34), -0.28...1.05, -0.3...0.34)
            meshes[.wall, default: MeshWriter()].quad(face.point(face.width, 0, -0.3), face.point(0, 0, -0.3), face.point(0, 1.05, -0.3), face.point(face.width, 1.05, -0.3))
            meshes[.panel, default: MeshWriter()].block(face, -0.4...(face.width + 0.4), 1.05...1.11, -0.36...0.4)
        }
        if facade == .rings { addCrown(to: &meshes) }
        // A curved house keeps its roof clean: two lift houses for the whole row.
        if facade == .ribbon, index != 4, index != 9 { return }
        let size = Vector(min(shape.width * 0.34, 7), 3, min(shape.depth * 0.36, 5)), centre = Vector(shape.width * 0.05, 1.5, 0)
        meshes[.reveal, default: MeshWriter()].box(centre: centre, size: size)
        meshes[.panel, default: MeshWriter()].box(centre: centre + Vector(0, 1.56, 0), size: Vector(size.x + 0.7, 0.14, size.z + 0.7))
        for face in MeshWriter.boxFaces(centre: centre, size: size) where face.width > 4 {
            for level in stride(from: Float(0.5), to: 2.4, by: 0.16) { meshes[.frame, default: MeshWriter()].block(face, (face.width * 0.55)...(face.width - 0.4), level...(level + 0.08), 0...0.05) }
        }
        var random = NoiseGenerator(state: UInt64(shape.width * 10) + 5)
        for side in [Float(-1), 1] {
            let x = side * shape.width * 0.34
            for z in stride(from: -shape.depth * 0.3, through: shape.depth * 0.3, by: 2.1) where random.next() > 0.25 {
                meshes[.trim, default: MeshWriter()].box(centre: Vector(x, 0.65, z), size: Vector(1.5, 1, 1.1))
                meshes[.frame, default: MeshWriter()].cylinder(base: Vector(x, 1.15, z), radius: 0.4, height: 0.06, sides: 14)
            }
            meshes[.reveal, default: MeshWriter()].cylinder(base: Vector(x * 0.62, 0, side * shape.depth * 0.28), radius: 0.28, height: 1.5, sides: 12)
            meshes[.frame, default: MeshWriter()].cylinder(base: Vector(x * 0.62, 1.6, side * shape.depth * 0.28), radius: 0.4, top: 0.1, height: 0.25, sides: 12)
        }
        meshes[.frame, default: MeshWriter()].cylinder(base: centre + Vector(size.x * 0.35, 1.5, 0), radius: 0.05, top: 0.02, height: 3.6, sides: 6)
    }

    // Lawn with planting along the edge, a wooden deck, a pergola and loungers.
    private func addGarden(to meshes: inout FacadeMeshes) {
        let w = shape.width / 2, d = shape.depth / 2
        var seed = index * 11
        func plant(_ x: Float, _ z: Float, _ size: Float) {
            seed += 1
            let centre = Vector(x, size * 0.75, z)
            meshes[.green, default: MeshWriter()].blob(centre: centre - Vector(0, size * 0.1, 0), radius: Vector(size, size * 0.8, size) * 0.72, seed: seed, rings: 3, segments: 6)
            TreeModule.cover(centre: centre, radius: Vector(size, size * 0.8, size), middle: centre - Vector(0, size, 0), count: 22, size: size * 0.95, seed: seed, into: &meshes[.foliage, default: MeshWriter()])
        }
        var x = -w + 1.3
        while x < w - 1 {
            for side in [Float(-1), 1] { plant(x, side * (d - 1.15), 0.55 + Float((seed * 7) % 5) * 0.11) }
            x += 1.75
        }
        for z in stride(from: -d + 2.6, to: d - 2.2, by: 2.2) { for side in [Float(-1), 1] { plant(side * (w - 1.15), z, 0.6) } }
        let deck = Vector(-w * 0.25, 0.1, 0), size = Vector(min(w * 0.95, 11), 0.16, min(d * 0.95, 7))
        meshes[.floor, default: MeshWriter()].box(centre: deck, size: size)
        for side in [Float(-1), 1] {
            for end in [Float(-1), 1] { meshes[.panel, default: MeshWriter()].box(centre: deck + Vector(side * (size.x / 2 - 0.2), 1.35, end * (size.z / 2 - 0.2)), size: Vector(0.14, 2.6, 0.14)) }
        }
        for z in [-size.z / 2 + 0.2, size.z / 2 - 0.2] { meshes[.panel, default: MeshWriter()].box(centre: deck + Vector(0, 2.7, z), size: Vector(size.x, 0.18, 0.12)) }
        for along in stride(from: -size.x / 2 + 0.1, through: size.x / 2 - 0.1, by: 0.42) { meshes[.panel, default: MeshWriter()].box(centre: deck + Vector(along, 2.84, 0), size: Vector(0.07, 0.14, size.z)) }
        for along in [Float(-0.3), 0.05] {
            let seat = deck + Vector(size.x * along, 0.34, 0.2)
            meshes[.cloth, default: MeshWriter()].soft(centre: seat, size: Vector(0.75, 0.2, 1.9), bevel: 0.05)
            meshes[.panel, default: MeshWriter()].box(centre: seat - Vector(0, 0.17, 0), size: Vector(0.7, 0.16, 1.8))
        }
        // The lift house hides behind slats.
        let box = Vector(w * 0.55, 1.3, 0), body = Vector(min(w * 0.5, 4.5), 2.6, min(d * 0.7, 4))
        meshes[.reveal, default: MeshWriter()].box(centre: box, size: body)
        for face in MeshWriter.boxFaces(centre: box, size: body) {
            for u in stride(from: Float(0.02), to: face.width - 0.05, by: 0.16) { meshes[.panel, default: MeshWriter()].block(face, u...(u + 0.08), 0...2.65, 0...0.07) }
        }
    }

    // The ridge runs from the street to the garden: metal on top and around the gable, glass and oak inside it.
    private func addFrontGable(to meshes: inout FacadeMeshes) {
        let w = shape.width / 2, d = shape.depth / 2, height: Float = 3.3, out: Float = 0.42, t: Float = 0.24
        for side in [Float(-1), 1] {
            let low = Vector(side * w, 0, 0), top = Vector(0, height, 0), front = Vector(0, 0, d + out), back = Vector(0, 0, -d - out), up = Vector(0, t * 1.3, 0)
            var metal = meshes[.accent] ?? MeshWriter()
            func quad(_ a: Vector, _ b: Vector, _ c: Vector, _ e: Vector) { if side > 0 { metal.quad(a, b, c, e) } else { metal.quad(b, a, e, c) } }
            quad(low + front + up, low + back + up, top + back + up, top + front + up)
            quad(low + back, low + front, top + front, top + back)
            quad(low + front, low + front + up, top + front + up, top + front)
            quad(low + back + up, low + back, top + back, top + back + up)
            // Standing seams.
            for z in stride(from: -d, through: d, by: 0.62) {
                let a = low + up + Vector(0, 0, z), b = top + up + Vector(0, 0, z), n = Vector(0, 0.06, 0), s = Vector(0, 0, 0.03)
                quad(a + s, a - s, b - s, b + s)
                quad(a + s + n, a - s + n, b - s + n, b + s + n)
                quad(a + s, a + s + n, b + s + n, b + s)
            }
            meshes[.accent] = metal
        }
        for end in [Float(-1), 1] {
            let z = end * (d - 0.02)
            func flat(_ surface: FacadeSurface, _ points: [Vector]) {
                let p = end > 0 ? points : [points[0], points[2], points[1]]
                meshes[surface, default: MeshWriter()].triangle(p[0], p[1], p[2])
            }
            flat(.panel, [Vector(-w, 0, z), Vector(w, 0, z), Vector(0, height, z)])
            let g = z + end * 0.06
            flat(.glass, [Vector(-w * 0.55, 0.32, g), Vector(w * 0.55, 0.32, g), Vector(0, height * 0.72, g)])
            meshes[.frame, default: MeshWriter()].box(centre: Vector(0, height * 0.33, g + end * 0.03), size: Vector(0.06, height * 0.62, 0.06))
            meshes[.frame, default: MeshWriter()].box(centre: Vector(0, 0.3, g + end * 0.03), size: Vector(w * 1.12, 0.07, 0.06))
        }
    }

    private func addGable(to meshes: inout FacadeMeshes) {
        let x = shape.width / 2, z = shape.depth / 2, height = z * 0.75, overhang: Float = 0.45
        let drop = height / z * overhang
        let ridgeLeft = Vector(-x, height, 0), ridgeRight = Vector(x, height, 0)
        var roof = meshes[.accent] ?? MeshWriter()
        let front = (Vector(-x, -drop, z + overhang), Vector(x, -drop, z + overhang))
        let back = (Vector(x, -drop, -z - overhang), Vector(-x, -drop, -z - overhang))
        let up = Vector(0, 0.16, 0)
        roof.quad(front.0 + up, front.1 + up, ridgeRight + up, ridgeLeft + up)
        roof.quad(back.0 + up, back.1 + up, ridgeLeft + up, ridgeRight + up)
        roof.quad(front.0, front.1, front.1 + up, front.0 + up)
        roof.quad(back.0, back.1, back.1 + up, back.0 + up)
        roof.quad(front.1, front.0, ridgeLeft, ridgeRight)
        roof.quad(back.1, back.0, ridgeRight, ridgeLeft)
        roof.quad(front.1, ridgeRight, ridgeRight + up, front.1 + up)
        roof.quad(ridgeRight, back.0, back.0 + up, ridgeRight + up)
        roof.quad(ridgeLeft, front.0, front.0 + up, ridgeLeft + up)
        roof.quad(back.1, ridgeLeft, ridgeLeft + up, back.1 + up)
        roof.box(centre: Vector(x * 0.45, height * 0.95, -z * 0.35), size: Vector(0.7, 1.8, 0.7))
        meshes[.accent] = roof
        meshes[.wall, default: MeshWriter()].triangle(Vector(x, 0, z), Vector(x, 0, -z), ridgeRight)
        meshes[.wall, default: MeshWriter()].triangle(Vector(-x, 0, -z), Vector(-x, 0, z), ridgeLeft)
    }
}
