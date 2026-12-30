import BinoCore
import simd

enum RoomSurface: Hashable {
    case floor, tile, walls, ceiling, trim, glass, leaf, curtain, lamp, outside
}

// Walls, floors and ceilings of one level in plan coordinates, y starts at the floor.
struct RoomShell {
    static let slab: Float = 0.28

    let graph: PlanGraph
    let ceiling: Float

    // Parts that would hide the rooms from above are kept apart.
    private(set) var inner: [RoomSurface: MeshWriter] = [:]
    private(set) var cover: [RoomSurface: MeshWriter] = [:]
    private(set) var tops = MeshWriter()

    init(graph: PlanGraph, ceiling: Double) {
        self.graph = graph
        self.ceiling = Float(ceiling)
        let rooms = graph.rooms()
        for room in rooms { add(room, kind: graph.kind(of: room, among: rooms)) }
        for wall in graph.walls { addTop(wall) }
        for wall in graph.walls where wall.isOuter { addOutside(wall, rooms: rooms) }
        addRoof()
    }

    private static func vector(_ point: Point, _ y: Float = 0) -> Vector { Vector(Float(point.x), y, Float(point.z)) }

    private func wall(from a: Point, to b: Point) -> PlanWall? {
        graph.walls.first { wall in
            let line = graph.segment(wall)
            return (line.start == a && line.end == b) || (line.start == b && line.end == a)
        }
    }

    private func sill(_ opening: PlanOpening) -> Float {
        opening.kind == .window ? max(0.05, min(Float(opening.sill), ceiling - Float(opening.height) - 0.12)) : 0
    }

    private mutating func add(_ room: PlanRoom, kind: RoomKind) {
        let corners = room.corners, count = corners.count
        let edges = corners.indices.map { index -> (wall: PlanWall?, direction: Vector, normal: Vector, half: Float) in
            let a = corners[index], b = corners[(index + 1) % count]
            let direction = normalize(Self.vector(b) - Self.vector(a))
            let wall = wall(from: a, to: b)
            return (wall, direction, Vector(-direction.z, 0, direction.x), Float(wall?.thickness ?? 0) / 2)
        }
        let inside = corners.indices.map { index -> Vector in
            let before = edges[(index + count - 1) % count], after = edges[index], corner = Self.vector(corners[index])
            let sine = before.direction.x * after.direction.z - before.direction.z * after.direction.x
            guard abs(sine) > 1e-3 else { return corner + after.normal * max(before.half, after.half) }
            // Both walls keep their distance from the corner.
            let along = (after.half - before.half * dot(before.normal, after.normal)) / dot(before.direction, after.normal)
            return corner + before.normal * before.half + before.direction * along
        }
        let isWet = kind == .bathroom
        let outline = Array(corners.map { Self.vector($0) }.reversed())
        inner[isWet ? .tile : .floor, default: MeshWriter()].polygon(outline)
        cover[.ceiling, default: MeshWriter()].polygon(outline.map { $0 + Vector(0, ceiling, 0) }, facingUp: false)
        for index in corners.indices {
            guard let wall = edges[index].wall else { continue }
            let start = inside[index], end = inside[(index + 1) % count]
            let face = Face(origin: start, right: edges[index].direction, normal: edges[index].normal, width: dot(end - start, edges[index].direction))
            guard face.width > 0.02 else { continue }
            addWall(wall, face: face, isWet: isWet)
        }
        let label = Self.vector(room.label, ceiling - 0.05)
        if kind != .storage { cover[.lamp, default: MeshWriter()].cylinder(base: label - Vector(0, 0.05, 0), radius: 0.17, height: 0.08, sides: 20) }
        if kind == .stairs { addStairs(inside) }
    }

    private mutating func addWall(_ wall: PlanWall, face: Face, isWet: Bool) {
        let surface: RoomSurface = isWet ? .tile : .walls
        let openings = graph.openings.filter { $0.wall == wall.id }.compactMap { item -> (item: PlanOpening, u: ClosedRange<Float>)? in
            guard let centre = graph.centre(of: item) else { return nil }
            let u = dot(Self.vector(centre) - face.origin, face.right), half = Float(item.width) / 2
            guard u - half < face.width, u + half > 0 else { return nil }
            return (item, max(u - half, 0.01)...min(u + half, face.width - 0.01))
        }.sorted { $0.u.lowerBound < $1.u.lowerBound }

        let half = Float(wall.thickness) / 2
        var from: Float = 0
        for (item, u) in openings {
            let v = sill(item)...min(sill(item) + Float(item.height), ceiling - 0.05)
            inner[surface, default: MeshWriter()].panel(face, from...max(from, u.lowerBound), 0...ceiling)
            inner[surface, default: MeshWriter()].panel(face, u, 0...v.lowerBound)
            inner[surface, default: MeshWriter()].panel(face, u, v.upperBound...ceiling)
            if item.kind != .window { addSkirting(face, from...max(from, u.lowerBound), isWet: isWet) }
            switch item.kind {
            case .window: addWindow(face, u, v, depth: 2 * half)
            case .door: addDoorway(face, u, v, depth: half)
            case .entrance:
                addDoorway(face, u, v, depth: half)
                inner[.leaf, default: MeshWriter()].panel(face, u, v, depth: -half)
                inner[.trim, default: MeshWriter()].block(face, (u.upperBound - 0.12)...(u.upperBound - 0.09), 0.95...1.1, (-half)...(-half + 0.05))
            }
            if item.kind == .window { addSkirting(face, from...u.upperBound, isWet: isWet) }
            from = u.upperBound
        }
        inner[surface, default: MeshWriter()].panel(face, from...max(from, face.width), 0...ceiling)
        addSkirting(face, from...max(from, face.width), isWet: isWet)
    }

    private mutating func addSkirting(_ face: Face, _ u: ClosedRange<Float>, isWet: Bool) {
        guard !isWet, u.upperBound - u.lowerBound > 0.03 else { return }
        inner[.trim, default: MeshWriter()].block(face, u, 0...0.07, 0...0.012)
    }

    private mutating func addReveal(_ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, depth: Float) {
        let (u0, u1, v0, v1, d) = (u.lowerBound, u.upperBound, v.lowerBound, v.upperBound, -depth)
        var mesh = inner[.trim] ?? MeshWriter()
        mesh.quad(face.point(u0, v0, 0), face.point(u0, v0, d), face.point(u0, v1, d), face.point(u0, v1, 0))
        mesh.quad(face.point(u1, v0, d), face.point(u1, v0, 0), face.point(u1, v1, 0), face.point(u1, v1, d))
        mesh.quad(face.point(u0, v1, d), face.point(u1, v1, d), face.point(u1, v1, 0), face.point(u0, v1, 0))
        if v0 > 0 { mesh.quad(face.point(u0, v0, 0), face.point(u1, v0, 0), face.point(u1, v0, d), face.point(u0, v0, d)) }
        inner[.trim] = mesh
    }

    private mutating func addDoorway(_ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, depth: Float) {
        addReveal(face, u, v, depth: depth)
        let w: Float = 0.07
        inner[.trim, default: MeshWriter()].block(face, (u.lowerBound - w)...u.lowerBound, 0...(v.upperBound + w), 0...0.015)
        inner[.trim, default: MeshWriter()].block(face, u.upperBound...(u.upperBound + w), 0...(v.upperBound + w), 0...0.015)
        inner[.trim, default: MeshWriter()].block(face, u, v.upperBound...(v.upperBound + w), 0...0.015)
    }

    private mutating func addWindow(_ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, depth: Float) {
        addReveal(face, u, v, depth: depth)
        let bar: Float = 0.06, front = (-depth * 0.62)...(-depth * 0.62 + 0.06)
        inner[.glass, default: MeshWriter()].panel(face, u, v, depth: front.lowerBound + 0.02)
        var frame = inner[.trim] ?? MeshWriter()
        let split = u.lowerBound + (u.upperBound - u.lowerBound) * (u.upperBound - u.lowerBound > 1.8 ? 0.36 : 0.5)
        for left in [u.lowerBound, split - bar / 2, u.upperBound - bar] { frame.block(face, left...(left + bar), v, front) }
        for low in [v.lowerBound, v.upperBound - bar] { frame.block(face, u, low...(low + bar), front) }
        frame.block(face, (split + bar)...(split + bar + 0.02), (v.lowerBound + 0.6)...(v.lowerBound + 0.74), front.upperBound...(front.upperBound + 0.04))
        frame.block(face, (u.lowerBound - 0.04)...(u.upperBound + 0.04), (v.lowerBound - 0.035)...v.lowerBound, 0...0.13)
        frame.block(face, max(u.lowerBound - 0.3, 0.02)...min(u.upperBound + 0.3, face.width - 0.02), (ceiling - 0.09)...(ceiling - 0.05), 0.03...0.17)
        inner[.trim] = frame
        // Gathered curtains on both sides when the wall leaves room for them.
        for (edge, isFree) in [(u.lowerBound - 0.26, u.lowerBound > 0.3), (u.upperBound + 0.02, face.width - u.upperBound > 0.3)] where isFree {
            for fold in 0..<6 {
                let left = edge + Float(fold) * 0.04
                inner[.curtain, default: MeshWriter()].block(face, left...(left + 0.04), 0.03...(ceiling - 0.09), 0.05...(fold % 2 == 0 ? 0.14 : 0.1))
            }
        }
    }

    // Straight flight along the longer side of the stair room.
    private mutating func addStairs(_ inside: [Vector]) {
        let x = inside.map(\.x), z = inside.map(\.z)
        guard let west = x.min(), let east = x.max(), let north = z.min(), let south = z.max() else { return }
        let steps = 15, width: Float = min(0.95, (east - west) / 2), length = south - north - 0.9
        for index in 0..<steps {
            let height = Float(index + 1) / Float(steps) * ceiling, depth = length / Float(steps)
            let middle = Vector(west + width / 2, height / 2, south - 0.9 - (Float(index) + 0.5) * depth)
            inner[.trim, default: MeshWriter()].box(centre: middle - Vector(0, 0.02, 0), size: Vector(width, height - 0.04, depth))
            inner[.leaf, default: MeshWriter()].box(centre: Vector(middle.x, height - 0.02, middle.z + 0.01), size: Vector(width, 0.04, depth + 0.02))
        }
    }

    private mutating func addTop(_ wall: PlanWall) {
        let line = graph.segment(wall), half = Float(wall.thickness) / 2
        let a = Self.vector(line.start, ceiling), b = Self.vector(line.end, ceiling)
        let along = normalize(b - a), side = Vector(-along.z, 0, along.x) * half, tail = along * half
        tops.quad(a - tail + side, b + tail + side, b + tail - side, a - tail - side)
    }

    // Outer skin and roof slab: nobody looks at them, they keep the sun out.
    private mutating func addOutside(_ wall: PlanWall, rooms: [PlanRoom]) {
        let line = graph.segment(wall), half = Float(wall.thickness) / 2
        var a = Self.vector(line.start), b = Self.vector(line.end)
        let middle = line.point(at: 0.5), left = Point(-line.direction.z, line.direction.x) * 0.3
        // Rooms must be on the back side of the face.
        if rooms.contains(where: { $0.contains(middle + left) }) { swap(&a, &b) }
        let along = normalize(b - a), normal = Vector(-along.z, 0, along.x)
        let face = Face(origin: a - along * half + normal * half, right: along, normal: normal, width: length(b - a) + 2 * half)
        var from: Float = 0, mesh = cover[.outside] ?? MeshWriter()
        let top = ceiling + Self.slab
        let openings = graph.openings.filter { $0.wall == wall.id && $0.kind == .window }.compactMap { item in
            graph.centre(of: item).map { (item, dot(Self.vector($0) - face.origin, along)) }
        }.sorted { $0.1 < $1.1 }
        for (item, centre) in openings {
            let u = (centre - Float(item.width) / 2)...(centre + Float(item.width) / 2)
            let low = sill(item), high = min(low + Float(item.height), ceiling - 0.05)
            mesh.panel(face, from...max(from, u.lowerBound), (-Self.slab)...top)
            mesh.panel(face, u, (-Self.slab)...low)
            mesh.panel(face, u, high...top)
            from = u.upperBound
        }
        mesh.panel(face, from...max(from, face.width), (-Self.slab)...top)
        cover[.outside] = mesh
    }

    private mutating func addRoof() {
        let (low, high) = graph.bounds, edge: Float = 0.15
        cover[.outside, default: MeshWriter()].ground(
            x: (Float(low.x) - edge)...(Float(high.x) + edge), z: (Float(low.z) - edge)...(Float(high.z) + edge), y: ceiling + Self.slab
        )
    }
}
