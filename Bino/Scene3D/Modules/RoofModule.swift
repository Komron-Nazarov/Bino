import BinoCore
import simd

struct RoofModule {
    let shape: StoreyKey.Outline
    let style: RoofStyle

    // Local coordinates, zero is the top of the last storey.
    func build() -> FacadeMeshes {
        var meshes: FacadeMeshes = [:]
        if style == .pitched, !shape.isOctagon {
            addGable(to: &meshes)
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
        let x = min(shape.width * 0.16, 3.2), z = min(shape.depth * 0.2, 2.4)
        meshes[.accent, default: MeshWriter()].box(centre: Vector(0, 1.4, 0), size: Vector(2 * x, 2.8, 2 * z))
        addGarden(to: &meshes)
        return meshes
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

    // Parapet with a coping, a set back lift house, ventilation, cooling units and masts.
    private func addTechnicalRoof(to meshes: inout FacadeMeshes) {
        meshes[.base, default: MeshWriter()].cap(FacadeModule.outline(of: shape, y: 0.04))
        for face in FacadeModule.faces(of: shape) {
            meshes[.wall, default: MeshWriter()].block(face, -0.34...(face.width + 0.34), -0.28...1.05, -0.3...0.34)
            meshes[.wall, default: MeshWriter()].quad(face.point(face.width, 0, -0.3), face.point(0, 0, -0.3), face.point(0, 1.05, -0.3), face.point(face.width, 1.05, -0.3))
            meshes[.panel, default: MeshWriter()].block(face, -0.4...(face.width + 0.4), 1.05...1.11, -0.36...0.4)
        }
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

    private func addGarden(to meshes: inout FacadeMeshes) {
        var x = -shape.width / 2 + 2, index = 0
        while x < shape.width / 2 - 1.6 {
            for side in [Float(-1), 1] {
                let z = side * (shape.depth / 2 - 1.8 - Float(index % 3) * 0.5)
                let radius = 0.7 + Float((index * 7) % 5) * 0.13
                meshes[.green, default: MeshWriter()].blob(
                    centre: Vector(x, radius * 0.7, z), radius: Vector(radius, radius * 0.9, radius), seed: index, rings: 4, segments: 7
                )
            }
            x += 2.3
            index += 1
        }
        meshes[.accent, default: MeshWriter()].box(
            centre: Vector(shape.width * 0.3, 0.12, 0), size: Vector(shape.width * 0.22, 0.2, shape.depth * 0.4)
        )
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
