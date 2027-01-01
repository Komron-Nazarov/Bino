import BinoCore
import simd

enum RoomSurface: Hashable {
    // One surface of one room, so that each can have its own colour.
    case paint(FinishPart, Int)
    case trim, glass, leaf, curtain, lamp, outside, slats, backing, shade, glow, frame, sheer, picture
}

// Walls, floors and ceilings of one level in plan coordinates, y starts at the floor.
struct RoomShell {
    static let slab: Float = 0.28
    // Walls of the model seen from above.
    static let modelHeight: Float = 1.2

    let graph: PlanGraph
    let ceiling: Float
    private let items: [PlacedItem]
    private let isGlass: Bool

    // Parts that would hide the rooms from above are kept apart.
    private(set) var inner: [RoomSurface: MeshWriter] = [:]
    private(set) var cover: [RoomSurface: MeshWriter] = [:]
    private(set) var tops = MeshWriter()

    init(graph: PlanGraph, isGlass: Bool = false, ceiling: Double, items: [PlacedItem] = []) {
        self.items = items
        self.isGlass = isGlass
        self.graph = graph
        self.ceiling = Float(ceiling)
        let rooms = graph.rooms()
        for (index, room) in rooms.enumerated() { add(room, index: index, kind: graph.kind(of: room, among: rooms)) }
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
        opening.kind == .window ? (isGlass ? 0.03 : 0.1) : 0
    }

    private func head(_ opening: PlanOpening) -> Float {
        opening.kind == .window ? ceiling - (isGlass ? 0.05 : 0.14) : min(sill(opening) + Float(opening.height), ceiling - 0.05)
    }

    // Where a sofa or a bed stands with its back to the wall.
    private func anchor(_ face: Face) -> Float? {
        items.lazy.compactMap { item -> Float? in
            guard [.sofa, .doubleBed].contains(item.kind) else { return nil }
            let offset = Self.vector(item.position) - face.origin, angle = Float(item.rotation) * .pi / 180
            let u = dot(offset, face.right), away = dot(offset, face.normal), front = Vector(sin(angle), 0, cos(angle))
            return dot(front, face.normal) > 0.9 && away > 0 && away < 1.3 && u > 0 && u < face.width ? u : nil
        }.first
    }

    // The wall behind the bath or the shower gets tiles of its own.
    static func accentEdge(_ room: PlanRoom, items: [PlacedItem]) -> Int? {
        guard let item = items.first(where: { [.bathtub, .shower].contains($0.kind) && room.contains($0.position) }) else { return nil }
        let angle = item.rotation * .pi / 180, back = item.position - Point(sin(angle), cos(angle)) * (item.kind.size.depth / 2 + 0.1)
        return nearestEdge(room, to: back)
    }

    static func nearestEdge(_ room: PlanRoom, to point: Point) -> Int? {
        let count = room.corners.count
        return room.corners.indices.min { a, b in
            WallSegment(start: room.corners[a], end: room.corners[(a + 1) % count]).distance(to: point) < WallSegment(start: room.corners[b], end: room.corners[(b + 1) % count]).distance(to: point)
        }
    }

    private mutating func add(_ room: PlanRoom, index number: Int, kind: RoomKind) {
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
        let accent = isWet ? Self.accentEdge(room, items: items) : nil
        inner[.paint(isWet ? .tile : .floor, number), default: MeshWriter()].polygon(outline)
        cover[.paint(.ceiling, number), default: MeshWriter()].polygon(outline.map { $0 + Vector(0, ceiling, 0) }, facingUp: false)
        let isMain = kind == .kitchenLiving || kind == .living
        var clear: (face: Face, u: ClosedRange<Float>)?, isAnchored = false
        for index in corners.indices {
            guard let wall = edges[index].wall else { continue }
            let start = inside[index], end = inside[(index + 1) % count]
            let face = Face(origin: start, right: edges[index].direction, normal: edges[index].normal, width: dot(end - start, edges[index].direction))
            guard face.width > 0.02 else { continue }
            let spans = addWall(wall, face: face, isWet: isWet, as: .paint(isWet ? (index == accent ? .accent : .wallTile) : .walls, number))
            addSoftEdges(face)
            if !isWet, let u = anchor(face), let span = spans.first(where: { $0.contains(u) }), span.upperBound - span.lowerBound > 1.4, isClear(face, span) {
                let half = min(u - span.lowerBound, span.upperBound - u)
                clear = (face, (u - half)...(u + half))
                isAnchored = true
            }
            for span in spans where !isWet && !isAnchored && span.upperBound - span.lowerBound > (clear.map { $0.u.upperBound - $0.u.lowerBound } ?? 1.1) && isClear(face, span) {
                clear = (face, span)
            }
        }
        if let clear { if isMain { addSlats(clear.face, clear.u) } else if kind != .storage, kind != .stairs { addPictures(clear.face, clear.u) } }
        if count == 4, !isWet, kind != .storage, kind != .stairs, room.area > 7, addFloatingCeiling(inside, number) { return }
        let label = Self.vector(room.label, ceiling - 0.05)
        if kind != .storage { cover[.lamp, default: MeshWriter()].cylinder(base: label - Vector(0, 0.05, 0), radius: 0.17, height: 0.08, sides: 20) }
        if kind == .stairs { addStairs(inside) }
    }

    // Returns the stretches without doors and windows.
    private mutating func addWall(_ wall: PlanWall, face: Face, isWet: Bool, as surface: RoomSurface) -> [ClosedRange<Float>] {
        let openings = graph.openings.filter { $0.wall == wall.id }.compactMap { item -> (item: PlanOpening, u: ClosedRange<Float>)? in
            guard let centre = graph.centre(of: item) else { return nil }
            let u = dot(Self.vector(centre) - face.origin, face.right), half = Float(item.width) / 2
            guard u - half < face.width, u + half > 0 else { return nil }
            return (item, max(u - half, 0.01)...min(u + half, face.width - 0.01))
        }.sorted { $0.u.lowerBound < $1.u.lowerBound }

        let half = Float(wall.thickness) / 2
        var from: Float = 0, spans: [ClosedRange<Float>] = []
        for (item, u) in openings {
            spans.append(from...max(from, u.lowerBound))
            let v = sill(item)...head(item)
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
        spans.append(from...max(from, face.width))
        for (item, u) in openings where item.kind != .window {
            shade(face.point(u.upperBound, ceiling, 0.004), face.point(u.lowerBound, ceiling, 0.004), Vector(0, -0.4, 0))
        }
        for span in spans where span.upperBound - span.lowerBound > 0.05 {
            shade(face.point(span.lowerBound, 0, 0.014), face.point(span.upperBound, 0, 0.014), Vector(0, 0.45, 0))
            shade(face.point(span.upperBound, ceiling, 0.004), face.point(span.lowerBound, ceiling, 0.004), Vector(0, -0.4, 0))
            if span.lowerBound == 0 { shade(face.point(0, ceiling, 0.005), face.point(0, 0, 0.005), face.right * min(0.45, span.upperBound)) }
            if span.upperBound == face.width { shade(face.point(face.width, 0, 0.005), face.point(face.width, ceiling, 0.005), face.right * -min(0.45, face.width - span.lowerBound)) }
        }
        return spans
    }

    // Soft shadow between two points, fading along `out`.
    private mutating func shade(_ a: Vector, _ b: Vector, _ out: Vector, as surface: RoomSurface = .shade) {
        inner[surface, default: MeshWriter()].picture(a, b, b + out, a + out, uv: [SIMD2(0, 0.02), SIMD2(1, 0.02), SIMD2(1, 0.98), SIMD2(0, 0.98)])
    }

    private mutating func addSoftEdges(_ face: Face) {
        let reach: Float = min(0.6, face.width / 2)
        for (y, isFloor) in [(Float(0.004), true), (ceiling - 0.004, false)] {
            let a = face.point(isFloor ? 0 : face.width, y), b = face.point(isFloor ? face.width : 0, y), inwards = face.normal * reach, along = normalize(b - a) * reach
            let corners = [a, b, b + inwards - along, a + inwards + along], uv = [SIMD2<Float>(0, 0.02), SIMD2(1, 0.02), SIMD2(1, 0.98), SIMD2(0, 0.98)]
            if isFloor { inner[.shade, default: MeshWriter()].picture(corners[0], corners[1], corners[2], corners[3], uv: uv) } else { cover[.shade, default: MeshWriter()].picture(corners[0], corners[1], corners[2], corners[3], uv: uv) }
        }
    }

    // Tall furniture must not stand in front of the stretch.
    private func isClear(_ face: Face, _ span: ClosedRange<Float>) -> Bool {
        !items.contains { item in
            guard ![.floorLamp, .plant].contains(item.kind) else { return false }
            let offset = Self.vector(item.position) - face.origin, away = dot(offset, face.normal), u = dot(offset, face.right)
            return away > -0.1 && away < 0.75 && u > span.lowerBound - 0.3 && u < span.upperBound + 0.3 && item.kind.size.height > 1.3
        }
    }

    // Vertical oak slats on a dark board with a light line on each side.
    private mutating func addSlats(_ face: Face, _ span: ClosedRange<Float>) {
        let middle = (span.lowerBound + span.upperBound) / 2, half = min((span.upperBound - span.lowerBound) / 2 - 0.12, 1.5), high = ceiling - 0.14
        guard half > 0.4 else { return }
        inner[.backing, default: MeshWriter()].block(face, (middle - half)...(middle + half), 0.07...high, 0...0.012)
        for u in stride(from: middle - half, through: middle + half - 0.035, by: 0.066) {
            inner[.slats, default: MeshWriter()].block(face, u...(u + 0.036), 0.07...high, 0.012...0.042)
        }
        shade(face.point(middle - half, high, 0.006), face.point(middle - half, 0.07, 0.006), face.right * -0.5, as: .glow)
        shade(face.point(middle + half, 0.07, 0.006), face.point(middle + half, high, 0.006), face.right * 0.5, as: .glow)
    }

    private mutating func addPictures(_ face: Face, _ span: ClosedRange<Float>) {
        let middle = (span.lowerBound + span.upperBound) / 2, seed = Int(abs(face.origin.x * 3 + face.origin.z)) % 4
        for (index, offset) in [Float(-0.37), 0.37].enumerated() {
            let u = (middle + offset - 0.3)...(middle + offset + 0.3), v: ClosedRange<Float> = 1.32...2.02
            inner[.frame, default: MeshWriter()].block(face, u, v, 0...0.028)
            let (u0, u1, v0, v1) = (u.lowerBound + 0.014, u.upperBound - 0.014, v.lowerBound + 0.014, v.upperBound - 0.014)
            let part = (seed + index * 3) % 4, x = Float(part % 2) / 2, y = Float(part / 2) / 2
            inner[.picture, default: MeshWriter()].picture(
                face.point(u0, v0, 0.0285), face.point(u1, v0, 0.0285), face.point(u1, v1, 0.0285), face.point(u0, v1, 0.0285),
                uv: [SIMD2(x + 0.03, y), SIMD2(x + 0.47, y), SIMD2(x + 0.47, y + 0.5), SIMD2(x + 0.03, y + 0.5)]
            )
        }
    }

    // Lowered panel with a hidden light around it and small spots.
    private mutating func addFloatingCeiling(_ inside: [Vector], _ number: Int) -> Bool {
        let x = inside.map(\.x), z = inside.map(\.z), gap: Float = 0.42
        guard let west = x.min(), let east = x.max(), let north = z.min(), let south = z.max(), east - west > 2, south - north > 2 else { return false }
        let centre = Vector((west + east) / 2, ceiling - 0.085, (north + south) / 2), size = Vector(east - west - 2 * gap, 0.09, south - north - 2 * gap)
        cover[.paint(.ceiling, number), default: MeshWriter()].box(centre: centre, size: size)
        let h = size / 2, y = ceiling - 0.006, corners = [Vector(-h.x, 0, -h.z), Vector(h.x, 0, -h.z), Vector(h.x, 0, h.z), Vector(-h.x, 0, h.z)].map { Vector(centre.x, y, centre.z) + $0 }
        for index in corners.indices {
            let a = corners[index], b = corners[(index + 1) % 4], along = normalize(b - a), out = Vector(along.z, 0, -along.x) * gap
            cover[.glow, default: MeshWriter()].picture(b, a, a + out - along * gap, b + out + along * gap, uv: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)])
        }
        let columns = max(2, Int((size.x / 1.3).rounded())), rows = max(2, Int((size.z / 1.3).rounded()))
        for column in 0..<columns {
            for row in 0..<rows {
                let place = Vector((Float(column) + 0.5) / Float(columns) - 0.5, 0, (Float(row) + 0.5) / Float(rows) - 0.5) * size
                let spot = centre + place - Vector(0, 0.049, 0)
                cover[.frame, default: MeshWriter()].cylinder(base: spot - Vector(0, 0.03, 0), radius: 0.043, height: 0.036, sides: 20)
                cover[.lamp, default: MeshWriter()].cap((0..<16).map { spot + Vector(sin(-Float($0) / 8 * .pi) * 0.034, -0.032, cos(Float($0) / 8 * .pi) * 0.034) }, facingUp: false)
            }
        }
        return true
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
        let bar: Float = 0.045, front = (-depth * 0.62)...(-depth * 0.62 + 0.06), width = u.upperBound - u.lowerBound
        inner[.glass, default: MeshWriter()].panel(face, u, v, depth: front.lowerBound + 0.02)
        var frame = inner[.frame] ?? MeshWriter()
        if isGlass {
            // The same panels as on the facade: joints of two fingers and nothing else.
            let count = max(1, Int((width / 1.5).rounded())), thin: Float = 0.03
            for index in 0...count {
                let u = min(max(u.lowerBound + Float(index) / Float(count) * width - thin / 2, u.lowerBound), u.upperBound - thin)
                frame.block(face, u...(u + thin), v, front)
            }
            for low in [v.lowerBound, v.upperBound - thin] { frame.block(face, u, low...(low + thin), front) }
            inner[.frame] = frame
            return curtain(face, (u.upperBound - min(width * 0.18, 0.7))...(u.upperBound - 0.02), folds: 7, depth: 0.03, .sheer)
        }
        let split = u.lowerBound + width * (width > 1.8 ? 0.36 : 0.5)
        for left in [u.lowerBound, split - bar / 2, u.upperBound - bar] { frame.block(face, left...(left + bar), v, front) }
        for low in [v.lowerBound, v.upperBound - bar] { frame.block(face, u, low...(low + bar), front) }
        frame.block(face, (split + bar)...(split + bar + 0.016), (v.lowerBound + 0.88)...(v.lowerBound + 1.02), front.upperBound...(front.upperBound + 0.035))
        // Glass rail outside.
        let out = -depth - 0.03
        inner[.glass, default: MeshWriter()].panel(face, u, 0.1...1.08, depth: out)
        frame.block(face, u, 1.08...1.11, (out - 0.015)...(out + 0.015))
        inner[.frame] = frame
        // Floor-length curtains hang from the ceiling on both sides, a sheer one covers a part of the glass.
        let room = SIMD2(min(u.lowerBound - 0.03, 0.42), min(face.width - u.upperBound - 0.03, 0.42)), over: Float = 0.12
        if room.x > 0.1 { curtain(face, (u.lowerBound - room.x)...(u.lowerBound + over), folds: 6, depth: 0.05, .curtain) }
        if room.y > 0.1 { curtain(face, (u.upperBound - over)...(u.upperBound + room.y), folds: 6, depth: 0.05, .curtain) }
        curtain(face, (u.upperBound - width * 0.3)...(u.upperBound - 0.02), folds: 9, depth: 0.022, .sheer)
    }

    private mutating func curtain(_ face: Face, _ u: ClosedRange<Float>, folds: Int, depth: Float, _ surface: RoomSurface) {
        let steps = folds * 12, away: Float = surface == .sheer ? 0.05 : 0.13, width = u.upperBound - u.lowerBound
        inner[surface, default: MeshWriter()].grid(columns: steps, rows: 6) { column, row in
            let share = Float(column) / Float(steps), down = 1 - Float(row) / 6
            // Folds are tight at the top and fall apart towards the floor.
            let phase = share * Float(folds) * 2 * .pi + 0.5 * sin(share * 9) + 0.25 * down * sin(share * 23), wave = sin(phase) + 0.18 * sin(phase * 2)
            let size = depth * (0.62 + 0.38 * down) * (0.8 + 0.2 * sin(share * 31))
            return face.point(u.lowerBound + share * width + 0.008 * cos(phase) * down, 0.012 + (1 - down) * (ceiling - 0.03), away + size * wave)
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
        let line = graph.segment(wall), half = Float(wall.thickness) / 2, start = Self.vector(line.start, Self.modelHeight)
        let along = normalize(Self.vector(line.end, Self.modelHeight) - start), side = Vector(-along.z, 0, along.x) * half, length = Float(line.length)
        var gaps = graph.openings.filter { $0.wall == wall.id }.compactMap { item -> ClosedRange<Float>? in
            guard let centre = graph.centre(of: item) else { return nil }
            let middle = dot(Self.vector(centre, Self.modelHeight) - start, along), wide = Float(item.width) / 2
            return (middle - wide)...(middle + wide)
        }
        gaps.sort { $0.lowerBound < $1.lowerBound }
        gaps.append((length + half)...(length + half))
        var from = -half
        for gap in gaps {
            let a = start + along * from, b = start + along * gap.lowerBound
            if gap.lowerBound > from { tops.quad(a + side, b + side, b - side, a - side) }
            from = gap.upperBound
        }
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
            let low = sill(item), high = head(item)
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
