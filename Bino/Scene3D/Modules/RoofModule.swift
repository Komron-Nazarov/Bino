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
        let top: Float = 0.02
        meshes[style == .garden ? .green : .concrete, default: MeshWriter()]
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
        if style == .garden { addGarden(to: &meshes) } else { addEquipment(to: &meshes) }
        return meshes
    }

    private func addEquipment(to meshes: inout FacadeMeshes) {
        let step: Float = 3.4
        for (index, x) in stride(from: -shape.width / 2 + 2.6, through: shape.width / 2 - 2.6, by: step).enumerated()
        where abs(x) > shape.width * 0.2 {
            let z = shape.depth * (index % 2 == 0 ? -0.2 : 0.18)
            meshes[.rail, default: MeshWriter()].box(centre: Vector(x, 0.5, z), size: Vector(1.5, 0.9, 1.1))
        }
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
