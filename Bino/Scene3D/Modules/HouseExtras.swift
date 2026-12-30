import BinoCore
import simd

// Pieces that belong to one kind of house: the pool, small gardens, the corner cafe.
struct HouseExtras {
    static let overhang: Float = 3.2
    let house: House

    // Ground taken by these pieces, no trees here.
    var footprint: PlotRect? {
        guard let first = house.parts.first, let last = house.parts.last else { return nil }
        let south = Float(house.southEdge)
        switch house.type.arrangement {
        case .houses:
            return PlotRect(x: Float(first.x - first.width / 2)...Float(last.x + last.width / 2), z: south...(south + 8))
        case .corner:
            let east = Float(first.x + first.width / 2)
            return PlotRect(x: (east - 3)...(east + 7), z: (south - 7)...(south + 4))
        default: return nil
        }
    }

    func build() -> FacadeMeshes {
        var meshes: FacadeMeshes = [:]
        switch house.type.arrangement {
        case .houses where house.units.count == 1: addPool(to: &meshes)
        case .houses: addGardens(to: &meshes)
        case .corner: addCafe(to: &meshes)
        default: break
        }
        return meshes
    }

    private func addPool(to meshes: inout FacadeMeshes) {
        guard let part = house.parts.first else { return }
        let south = Float(part.z + part.depth / 2), x = Float(part.width) * 0.18
        meshes[.water, default: MeshWriter()].ground(x: (x - 6)...(x + 6), z: (south + 1.2)...(south + 6.2), y: 0.07)
        for (rangeX, rangeZ) in [
            ((x - 6.6)...(x + 6.6), (south + 0.6)...(south + 1.2)), ((x - 6.6)...(x + 6.6), (south + 6.2)...(south + 6.8)),
            ((x - 6.6)...(x - 6), (south + 1.2)...(south + 6.2)), ((x + 6)...(x + 6.6), (south + 1.2)...(south + 6.2))
        ] {
            let centre = Vector((rangeX.lowerBound + rangeX.upperBound) / 2, 0.06, (rangeZ.lowerBound + rangeZ.upperBound) / 2)
            meshes[.concrete, default: MeshWriter()].box(
                centre: centre, size: Vector(rangeX.upperBound - rangeX.lowerBound, 0.12, rangeZ.upperBound - rangeZ.lowerBound)
            )
        }
        for side in [Float(-1), 1] {
            meshes[.accent, default: MeshWriter()].box(
                centre: Vector(side * Float(part.width / 2 - 0.4), FacadeModule.height / 2, south + Self.overhang - 0.4),
                size: Vector(0.35, FacadeModule.height, 0.35)
            )
        }
    }

    private func addGardens(to meshes: inout FacadeMeshes) {
        for part in house.parts {
            let left = Float(part.x - part.width / 2), south = Float(part.z + part.depth / 2), end = south + 7.5
            for x in part.id == house.parts.count - 1 ? [left, left + Float(part.width)] : [left] {
                meshes[.green, default: MeshWriter()].box(centre: Vector(x, 0.5, (south + 1.5 + end) / 2), size: Vector(0.5, 1, end - south - 1.5))
            }
            for u in [Float(0.3), 0.75] {
                meshes[.green, default: MeshWriter()].box(
                    centre: Vector(left + Float(part.width) * u, 0.45, end), size: Vector(Float(part.width) * 0.32, 0.9, 0.5)
                )
            }
        }
    }

    private func addCafe(to meshes: inout FacadeMeshes) {
        guard let front = house.parts.first else { return }
        let height: Float = 3.4, size: Float = 9
        let x = Float(front.x + front.width / 2) + size / 2 - 2.5, z = Float(front.z + front.depth / 2) - size / 2 + 3
        let centre = Vector(x, height / 2, z)
        for face in MeshWriter.boxFaces(centre: centre, size: Vector(size, height, size)) {
            meshes[.glass, default: MeshWriter()].panel(face, 0...face.width, 0.2...height)
            for u in stride(from: Float(0), through: face.width - 0.12, by: (face.width - 0.12) / 5) {
                meshes[.frame, default: MeshWriter()].block(face, u...(u + 0.12), 0...height, 0...0.08)
            }
        }
        meshes[.accent, default: MeshWriter()].box(centre: Vector(x, height + 0.18, z), size: Vector(size + 1.4, 0.36, size + 1.4))
    }
}
