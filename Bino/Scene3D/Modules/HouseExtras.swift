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
            return PlotRect(x: (east - 3)...(east + 4), z: (south - 4)...(south + 4))
        default: return nil
        }
    }

    func build() -> FacadeMeshes {
        var meshes: FacadeMeshes = [:]
        switch house.type.arrangement {
        case .houses where house.units.count == 1: addPool(to: &meshes)
        case .houses: addGardens(to: &meshes)
        case .corner: addCafe(to: &meshes)
        case .arc: addRibbons(to: &meshes)
        case .arch: addBridge(to: &meshes)
        case .podium: addShopfronts(to: &meshes)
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

    // A round glass corner from the cafe up to the roof.
    private func addCafe(to meshes: inout FacadeMeshes) {
        guard let front = house.parts.first else { return }
        let radius: Float = 5.2, top = Float(front.topFloor), centre = Vector(Float(front.x + front.width / 2) - radius * 0.62, 0, Float(front.z + front.depth / 2) - radius * 0.62)
        let from: Float = -0.55, to: Float = .pi / 2 + 0.55, steps = 22
        func point(_ index: Int, _ r: Float, _ y: Float) -> Vector {
            let angle = from + (to - from) * Float(index) / Float(steps)
            return centre + Vector(sin(.pi / 2 - angle) * r, y, cos(.pi / 2 - angle) * r)
        }
        func wall(_ surface: FacadeSurface, _ r: Float, _ low: Float, _ high: Float) {
            for index in 0..<steps { meshes[surface, default: MeshWriter()].quad(point(index + 1, r, low), point(index, r, low), point(index, r, high), point(index + 1, r, high)) }
        }
        func ring(_ surface: FacadeSurface, _ inner: Float, _ outer: Float, _ y: Float, isUp: Bool) {
            for index in 0..<steps {
                let (a, b, c, d) = (point(index, outer, y), point(index + 1, outer, y), point(index + 1, inner, y), point(index, inner, y))
                if isUp { meshes[surface, default: MeshWriter()].quad(b, a, d, c) } else { meshes[surface, default: MeshWriter()].quad(a, b, c, d) }
            }
        }
        for floor in 0...Int(top) {
            let y = Float(floor) * FacadeModule.height, out: Float = floor == 1 ? 1.5 : 0.32
            wall(.trim, radius + out, y - 0.28, y + 0.14)
            ring(.trim, 0, radius + out, y + 0.14, isUp: true)
            ring(.trim, 0, radius + out, y - 0.28, isUp: false)
            if floor > 0 { wall(.lamp, radius + out + 0.02, y - 0.1, y - 0.06) }
            guard floor < Int(top) else { continue }
            wall(.pane, radius, y + 0.14, y + FacadeModule.height - 0.28)
            for index in stride(from: 0, to: steps - 1, by: 2) {
                let a = point(index + 2, radius - 0.06, y), b = point(index, radius - 0.06, y), right = normalize(b - a)
                let face = Face(origin: a, right: right, normal: cross(right, Vector(0, 1, 0)), width: length(b - a))
                WindowRoom(
                    face: face, u: 0...face.width, v: 0.14...2.72, front: -0.04, depth: floor == 0 ? 3 : 2.4, kind: floor == 0 ? 2 : index / 6 + floor * 7, curtain: floor > 0 && (index + floor * 2) % 6 == 0 ? 0.5 : 0
                ).add(to: &meshes[floor == 0 ? .lobby : .room, default: MeshWriter()], window: 0...face.width)
            }
            for index in stride(from: 0, through: steps, by: 2) {
                let a = point(index, radius + 0.05, 0), b = point(index, radius - 0.08, 0), side = normalize(cross(a - b, Vector(0, 1, 0))) * 0.035
                let (low, high) = (Vector(0, y + 0.14, 0), Vector(0, y + FacadeModule.height - 0.28, 0))
                meshes[.frame, default: MeshWriter()].quad(a - side + low, a + side + low, a + side + high, a - side + high)
                meshes[.frame, default: MeshWriter()].quad(b - side + low, a - side + low, a - side + high, b - side + high)
                meshes[.frame, default: MeshWriter()].quad(a + side + low, b + side + low, b + side + high, a + side + high)
            }
        }
    }

    // One balcony along the whole curve; its edge swings out and back and moves on from floor to floor.
    private func addRibbons(to meshes: inout FacadeMeshes) {
        let parts = house.parts, steps = 5
        for floor in 1..<house.maxFloors {
            guard let first = parts.firstIndex(where: { $0.topFloor > floor }), let last = parts.lastIndex(where: { $0.topFloor > floor }) else { continue }
            var inner: [Vector] = [], outer: [Vector] = []
            for index in first...last {
                let part = parts[index], place = HouseAssembly.transform(part, floor: floor), half = Float(part.width) / 2, front = Float(part.depth) / 2
                for step in (index == first ? 0 : 1)...steps {
                    let share = Float(step) / Float(steps), along = Float(index) + share
                    let ends = min(simd_smoothstep(0, 0.9, along - Float(first)), simd_smoothstep(0, 0.9, Float(last) + 1 - along))
                    let out = 0.5 + ends * (1.5 + 1.25 * sin(along * 1.05 + Float(floor) * 0.5))
                    inner.append(place.translation + place.rotation.act(Vector(-half + share * 2 * half, 0, front - 0.1)))
                    outer.append(place.translation + place.rotation.act(Vector(-half + share * 2 * half, 0, front + out)))
                }
            }
            let up = Vector(0, 0.15, 0), down = Vector(0, -0.3, 0), glass = Vector(0, 1.08, 0), rail = Vector(0, 1.14, 0)
            for index in inner.indices.dropLast() {
                let (a, b, c, d) = (outer[index], outer[index + 1], inner[index + 1], inner[index])
                meshes[.wall, default: MeshWriter()].quad(a + down, b + down, b + up, a + up)
                meshes[.floor, default: MeshWriter()].quad(a + up, b + up, c + up, d + up)
                meshes[.wall, default: MeshWriter()].quad(d + down, c + down, b + down, a + down)
                let inwards = normalize(d - a) * 0.07
                meshes[.guardrail, default: MeshWriter()].quad(a + up + inwards, b + up + inwards, b + glass + inwards, a + glass + inwards)
                meshes[.frame, default: MeshWriter()].quad(a + glass + inwards, b + glass + inwards, b + rail + inwards, a + rail + inwards)
                meshes[.frame, default: MeshWriter()].quad(a + rail + inwards, b + rail + inwards, b + rail + inwards * 2, a + rail + inwards * 2)
                let line = normalize(a - d) * 0.015
                meshes[.lamp, default: MeshWriter()].quad(a + Vector(0, -0.1, 0) + line, b + Vector(0, -0.1, 0) + line, b + Vector(0, -0.05, 0) + line, a + Vector(0, -0.05, 0) + line)
            }
            // Walls between two flats.
            for index in stride(from: steps, to: inner.count - 1, by: steps) {
                let (a, d) = (simd_mix(inner[index], outer[index], Vector(repeating: 0.86)), inner[index]), side = normalize(cross(a - d, Vector(0, 1, 0))) * 0.06, high = Vector(0, FacadeModule.height - 0.3, 0)
                for s in [side, -side] { let (p, q) = s == side ? (d, a) : (a, d); meshes[.panel, default: MeshWriter()].quad(p + s + up, q + s + up, q + s + high, p + s + high) }
                meshes[.panel, default: MeshWriter()].quad(a + side + up, a - side + up, a - side + high, a + side + high)
            }
        }
    }

    // Slanting struts and a bright underside turn the bridge into the main thing.
    private func addBridge(to meshes: inout FacadeMeshes) {
        guard let bridge = house.parts.last, bridge.baseFloor > 0 else { return }
        let low = Float(bridge.baseFloor) * FacadeModule.height, high = Float(bridge.topFloor) * FacadeModule.height, half = Float(bridge.width) / 2, depth = Float(bridge.depth) / 2
        meshes[.lampMetal, default: MeshWriter()].box(centre: Vector(0, low - 0.35, 0), size: Vector(2 * half, 0.5, 2 * depth + 1.2))
        for x in stride(from: -half + 1.5, through: half - 1.5, by: 2.7) { meshes[.lamp, default: MeshWriter()].box(centre: Vector(x, low - 0.62, 0), size: Vector(0.12, 0.05, 2 * depth)) }
        let count = 4, step = 2 * half / Float(count)
        for side in [Float(-1), 1] {
            let z = side * (depth + 0.75)
            for index in 0..<count {
                let x = -half + Float(index) * step, isUp = index % 2 == 0
                beam(Vector(x, isUp ? low : high, z), Vector(x + step, isUp ? high : low, z), to: &meshes)
            }
            for y in [low - 0.2, high + 0.2] { beam(Vector(-half, y, z), Vector(half, y, z), to: &meshes) }
        }
        // Light follows the edge of the passage.
        for side in [Float(-1), 1] {
            for edge in [Float(-1), 1] { meshes[.lamp, default: MeshWriter()].box(centre: Vector(side * (half - 0.06), low / 2, edge * (depth + 0.3)), size: Vector(0.07, low - 1, 0.07)) }
        }
    }

    private func beam(_ a: Vector, _ b: Vector, to meshes: inout FacadeMeshes) {
        let along = normalize(b - a), side = normalize(cross(along, Vector(0, 0, 1))) * 0.24, out = Vector(0, 0, 0.2)
        let ring = [-side - out, side - out, side + out, -side + out]
        for index in 0..<4 {
            let (p, q) = (ring[index], ring[(index + 1) % 4])
            meshes[.lampMetal, default: MeshWriter()].quad(a + q, a + p, b + p, b + q)
        }
    }

    // Shop signs over the glass of the podium and awnings below them.
    private func addShopfronts(to meshes: inout FacadeMeshes) {
        guard let podium = house.parts.first else { return }
        let size = Vector(Float(podium.width), FacadeModule.height, Float(podium.depth))
        for face in MeshWriter.boxFaces(centre: Vector(Float(podium.x), size.y / 2, Float(podium.z)), size: size) {
            let count = max(2, Int(face.width / 9.6)), width = face.width / Float(count)
            for index in 0..<count {
                let u = Float(index) * width + 1.2, to = Float(index + 1) * width - 1.2, y: Float = 3.05
                meshes[.frame, default: MeshWriter()].block(face, u...to, y...(y + 0.75), 0.4...0.52)
                for letter in 0..<(5 + index % 3) { meshes[.lamp, default: MeshWriter()].block(face, (u + 0.5 + Float(letter) * 0.62)...(u + 0.5 + Float(letter) * 0.62 + (letter % 3 == 1 ? 0.22 : 0.42)), (y + 0.2)...(y + 0.55), 0.52...0.55) }
                let a = face.point(u, 2.75, 0.6), b = face.point(to, 2.75, 0.6), drop = face.normal * 1.3 - Vector(0, 0.45, 0)
                let cloth: FacadeSurface = index % 2 == 0 ? .accent : .panel
                meshes[cloth, default: MeshWriter()].quad(a + drop, b + drop, b, a)
                meshes[cloth, default: MeshWriter()].quad(b + drop, a + drop, a, b)
            }
        }
    }
}
