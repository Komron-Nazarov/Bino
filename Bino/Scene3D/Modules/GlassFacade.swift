import BinoCore
import simd

// A storey of solid glass: flush panels from slab to slab, joints of a finger's width and an opaque band of the same tone over the slab.
struct GlassFacade {
    let key: StoreyKey

    static let head: Float = 2.68, floor: Float = 0.05
    private static let bay: Float = 3, bend: Float = 2.2
    private static let roomFront: Float = -0.09
    static let roomDepth: Float = 4.4

    // Corners of the flat panels on each of the four sides: south, east, north, west, counterclockwise from above.
    static func sides(of shape: StoreyKey.Outline, grow: Float = 0) -> [[Vector]] {
        let radius = shape.radius ?? 0, full = radius > 0 ? max(radius + grow, 0.1) : 0
        // Half of a rounded corner belongs to each of its sides.
        let bends = radius > 0 ? max(1, Int((radius * .pi / 4 / bend).rounded())) : 0
        return (0..<4).map { side in
            let isAcross = side % 2 == 1
            let half = SIMD2(isAcross ? shape.depth : shape.width, isAcross ? shape.width : shape.depth) / 2 + grow
            let flat = half.x - full, count = max(1, Int(((isAcross ? shape.depth : shape.width) - 2 * radius) / bay + 0.5))
            func arc(_ middle: Float, _ angle: Float) -> SIMD2<Float> { SIMD2(middle + sin(angle) * full, half.y - full + cos(angle) * full) }
            var line = (0..<bends).map { arc(-flat, -.pi / 4 * (1 - Float($0) / Float(bends))) }
            line += (0...count).map { SIMD2(-flat + 2 * flat * Float($0) / Float(count), half.y) }
            line += (0..<bends).map { arc(flat, .pi / 4 * Float($0 + 1) / Float(bends)) }
            return line.map { point in
                switch side {
                case 0: Vector(point.x, 0, point.y)
                case 1: Vector(point.y, 0, -point.x)
                case 2: Vector(-point.x, 0, -point.y)
                default: Vector(-point.y, 0, point.x)
                }
            }
        }
    }

    static func outline(of shape: StoreyKey.Outline, y: Float, grow: Float = 0) -> [Vector] {
        sides(of: shape, grow: grow).flatMap { $0.dropLast() }.map { $0 + Vector(0, y, 0) }
    }

    static func face(_ a: Vector, _ b: Vector) -> Face {
        let right = normalize(b - a)
        return Face(origin: a, right: right, normal: cross(right, Vector(0, 1, 0)), width: length(b - a))
    }

    // The glass of one flat as a line of panel corners. Flats at the corners go round them.
    static func strip(sides: [[Vector]], flats: [Int], corner: Float, side: Int, slot: Int, range: Range<Int>? = nil) -> [Vector] {
        let line = sides[side], panels = line.count - 1, count = max(flats[side], 1)
        let next = (side + 1) % 4, last = (side + 3) % 4
        // One flat on each side: every one takes the corner on its left. Otherwise the rows in front and behind take all four.
        let isWheel = flats.allSatisfy { $0 == 1 }
        func cut(_ side: Int) -> Int {
            let panels = sides[side].count - 1
            return flats[side] == 0 ? panels / 2 : min(max(Int((Float(panels) * corner).rounded()), 1), (panels - 1) / 2)
        }
        func gives(_ side: Int) -> Bool { flats[side] == 0 || flats[side] > 0 && (isWheel || side % 2 == 1) }
        var own = range ?? (slot * panels / count)..<((slot + 1) * panels / count)
        if gives(side) { own = (isWheel ? 0 : cut(side))..<(panels - cut(side)) }
        var result = Array(line[own.lowerBound...own.upperBound])
        guard isWheel || side % 2 == 0 else { return result }
        if slot == count - 1, !isWheel, gives(next) { result += sides[next][1...cut(next)] }
        if slot == 0, gives(last) {
            let end = sides[last].count - 1
            result = sides[last][(flats[last] == 0 ? end / 2 : end - cut(last))..<end] + result
        }
        return result
    }

    static func rooms(along strip: [Vector], seed: Int, isOffice: Bool) -> [GlassRoom] {
        var rooms: [GlassRoom] = [], start = 0
        while start < strip.count - 1 {
            let left = strip.count - 1 - start, size = left == 1 ? 1 : (left == 2 || (rooms.count + seed) % 2 == 0 ? 2 : 1)
            let number = seed &* 5 &+ rooms.count &* 3
            rooms.append(GlassRoom(
                line: Array(strip[start...(start + size)]), kind: isOffice ? [2, 5, 4, 5][number % 4] : number % RoomPainter.kinds,
                curtain: isOffice ? 0 : [0, 0.16, 0, 0.1, 0, 0.34, 0, 0.12, 0, 0.08][number % 10]
            ))
            start += size
        }
        return rooms
    }

    func build() -> FacadeMeshes {
        var meshes: FacadeMeshes = [:]
        let sides = Self.sides(of: key.shape)
        for (side, line) in sides.enumerated() {
            for index in 0..<(line.count - 1) { addPanel(Self.face(line[index], line[index + 1]), number: side * 40 + index, to: &meshes) }
        }
        switch key.finish {
        case .shop: if key.variant == 0 { addLobby(sides, to: &meshes) }
        case .lower: break
        default:
            for (side, count) in key.flats.enumerated() where count > 0 {
                for slot in 0..<count {
                    for room in Self.rooms(along: Self.strip(sides: sides, flats: key.flats, corner: key.corner, side: side, slot: slot), seed: side * 7 + slot * 3 + key.variant * 5, isOffice: key.isOffice) {
                        room.add(to: &meshes[.room, default: MeshWriter()], isFlat: !key.isNear)
                    }
                }
            }
            if key.finish == .ground { addDoors(sides, to: &meshes) }
        }
        return key.shape.isStraight ? meshes : meshes.mapValues { $0.warped(turn: key.shape.turn, taper: key.shape.taper) }
    }

    private func addPanel(_ face: Face, number: Int, to meshes: inout FacadeMeshes) {
        let high = FacadeModule.height, count = face.width > 2.5 ? 2 : 1, width = face.width / Float(count)
        for part in 0..<count {
            let seed = number * 2 + part, u = (Float(part) * width)...(Float(part + 1) * width)
            Self.addGlass(face, u, 0...high, seed: seed + key.variant * 131, to: &meshes)
            guard key.isNear else { continue }
            var joints = meshes[.frame] ?? MeshWriter()
            joints.panel(face, u.lowerBound...(u.lowerBound + 0.045), 0...high, depth: 0.035)
            // A few panels open; they stay in the plane of the wall.
            if key.finish == .typical, (seed * 7 + key.variant * 3) % 9 == 0 {
                let (a, b) = (u.lowerBound + 0.09, u.upperBound - 0.06), low: Float = 1.1, line: Float = 0.022
                for v in [low, Self.head - 0.1] { joints.panel(face, a...b, v...(v + line), depth: 0.035) }
                for x in [a, b - line] { joints.panel(face, x...(x + line), low...(Self.head - 0.1), depth: 0.035) }
            }
            meshes[.frame] = joints
        }
        if key.isNear { for v in [0...Float(0.035), Self.head...(Self.head + 0.03)] where key.finish != .shop || v.lowerBound == 0 { meshes[.frame, default: MeshWriter()].panel(face, 0...face.width, v, depth: 0.035) } }
        switch key.finish {
        case .lower: meshes[.panel, default: MeshWriter()].panel(face, 0...face.width, 0...high, depth: -0.07)
        case .shop where key.variant < key.tone - 1: break
        default: meshes[.panel, default: MeshWriter()].panel(face, 0...face.width, Self.head...high, depth: -0.07)
        }
    }

    // Seen from above, real glass shows mostly the haze over the city; a small lean brings the sky back into it.
    private static let lean: Float = 0.045

    // No two panels stand exactly alike, so each catches another piece of the sky.
    static func addGlass(_ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, seed: Int, top: Float? = nil, to meshes: inout FacadeMeshes) {
        func noise(_ salt: Int) -> Float { Float((seed &* 7_919 &+ salt &* 104_729) & 0x3FF) / 1_023 - 0.5 }
        let tilt = normalize(face.normal + face.right * noise(1) * 0.026 + Vector(0, 1, 0) * (lean + noise(2) * 0.024))
        let cell = ((seed &* 31) ^ (seed >> 2)) & 15
        meshes[.pane, default: MeshWriter()].pane(
            [face.point(u.lowerBound, v.lowerBound), face.point(u.upperBound, v.lowerBound), face.point(u.upperBound, top ?? v.upperBound), face.point(u.lowerBound, v.upperBound)],
            normal: tilt, cell: SIMD2(Float(cell % 4), Float(cell / 4))
        )
    }

    // An open hall as high as several storeys: a bright core, slender columns, a stone floor.
    private func addLobby(_ sides: [[Vector]], to meshes: inout FacadeMeshes) {
        let top = Float(max(key.tone, 1)) * FacadeModule.height - (FacadeModule.height - Self.head), inset = -min(key.shape.width * 0.2, 7)
        meshes[.base, default: MeshWriter()].cap(Self.outline(of: key.shape, y: Self.floor, grow: -0.1))
        meshes[.reveal, default: MeshWriter()].cap(Self.outline(of: key.shape, y: top, grow: -0.1), facingUp: false)
        for (side, line) in Self.sides(of: key.shape, grow: inset).enumerated() {
            for index in 0..<(line.count - 1) {
                let wall = Self.face(line[index], line[index + 1])
                GlassRoom.plain(wall, 0...wall.width, Self.floor...top, kind: 2, to: &meshes[.lobby, default: MeshWriter()])
                if (index + side) % 2 == 0 { meshes[.floor, default: MeshWriter()].block(wall, (wall.width * 0.1)...(wall.width * 0.9), 0.4...(top - 0.6), 0...0.12) }
            }
        }
        for line in Self.sides(of: key.shape, grow: -2.2) {
            for index in stride(from: 0, to: line.count - 1, by: 2) { meshes[.trim, default: MeshWriter()].cylinder(base: line[index] + Vector(0, Self.floor, 0), radius: 0.32, height: top - Self.floor, sides: 14) }
        }
        for line in Self.sides(of: key.shape, grow: -4) {
            for (index, point) in line.enumerated().dropLast() where index % 2 == 1 {
                let drop = top - 1.4 - Float(index % 3) * 0.8
                meshes[.lamp, default: MeshWriter()].cylinder(base: point + Vector(0, drop, 0), radius: 0.16, height: 0.5, sides: 10)
            }
        }
        addDoors(sides, to: &meshes)
    }

    // Glass doors under a thin canopy in the middle of the street side.
    private func addDoors(_ sides: [[Vector]], to meshes: inout FacadeMeshes) {
        for side in [0, 2] {
            let line = sides[side], middle = (line[(line.count - 1) / 2] + line[line.count / 2]) / 2
            let face = Self.face(line[(line.count - 1) / 2], line[(line.count - 1) / 2 + 1]), u = dot(middle - face.origin, face.right)
            meshes[.frame, default: MeshWriter()].block(face, (u - 2.9)...(u + 2.9), 2.9...3.02, 0.01...2.3)
            meshes[.lamp, default: MeshWriter()].block(face, (u - 2.6)...(u + 2.6), 2.87...2.9, 1.9...2)
            for x in [u - 1.9, u - 0.95, u, u + 0.95, u + 1.9] { meshes[.frame, default: MeshWriter()].panel(face, (x - 0.03)...(x + 0.03), 0.02...2.6, depth: 0.045) }
            meshes[.frame, default: MeshWriter()].panel(face, (u - 1.93)...(u + 1.93), 2.56...2.62, depth: 0.045)
            for x in [u - 0.12, u + 0.08] { meshes[.trim, default: MeshWriter()].block(face, x...(x + 0.04), 0.7...1.9, 0.03...0.07) }
        }
    }
}

// A room behind a line of panels, which may go round a corner.
struct GlassRoom {
    let line: [Vector]
    let kind: Int
    let curtain: Float

    private static func corners(_ kind: Int, _ row: Int) -> (x: ClosedRange<Float>, y: ClosedRange<Float>) {
        let width = 1 / Float(RoomPainter.kinds), height = 1 / Float(RoomPainter.rows), inset: Float = 0.004
        let left = Float(kind % RoomPainter.kinds) * width, top = 1 - Float(row) * height
        return ((left + inset)...(left + width - inset), (top - height + inset)...(top - inset))
    }

    static func plain(_ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, kind: Int, to mesh: inout MeshWriter) {
        let (x, y) = corners(kind, 2)
        mesh.picture(
            face.point(u.lowerBound, v.lowerBound), face.point(u.upperBound, v.lowerBound), face.point(u.upperBound, v.upperBound), face.point(u.lowerBound, v.upperBound),
            uv: [SIMD2(x.lowerBound, y.lowerBound), SIMD2(x.upperBound, y.lowerBound), SIMD2(x.upperBound, y.upperBound), SIMD2(x.lowerBound, y.upperBound)]
        )
    }

    // The line moved into the house; both walls keep their distance at a corner.
    private func moved(_ depth: Float) -> [Vector] {
        let normals = line.indices.dropLast().map { GlassFacade.face(line[$0], line[$0 + 1]).normal }
        return line.indices.map { index in
            let a = normals[max(index - 1, 0)], b = normals[min(index, normals.count - 1)]
            return line[index] - (a + b) / (1 + dot(a, b)) * depth
        }
    }

    // Far away one picture close to the glass does the same as a whole room.
    func add(to mesh: inout MeshWriter, isFlat: Bool, inset: Float = 0) {
        let front = moved(0.1 - inset * 0.5), back = moved(isFlat ? 0.5 - inset : GlassFacade.roomDepth - inset), low = GlassFacade.floor + inset, high = GlassFacade.head + 0.06 - inset
        var lengths: [Float] = [0]
        for index in 1..<line.count { lengths.append(lengths[index - 1] + distance(line[index - 1], line[index])) }
        let whole = lengths[lengths.count - 1]
        func at(_ point: Vector, _ y: Float) -> Vector { point + Vector(0, y, 0) }
        func quad(_ row: Int, _ points: [Vector], _ x: (Float, Float), isMirrored: Bool = false) {
            let (u, v) = Self.corners(kind, row)
            func share(_ value: Float) -> Float { u.lowerBound + (u.upperBound - u.lowerBound) * value }
            let (a, b) = isMirrored ? (share(x.1), share(x.0)) : (share(x.0), share(x.1))
            mesh.picture(points[0], points[1], points[2], points[3], uv: [SIMD2(a, v.lowerBound), SIMD2(b, v.lowerBound), SIMD2(b, v.upperBound), SIMD2(a, v.upperBound)])
        }
        for index in 0..<(line.count - 1) {
            let x = (lengths[index] / whole, lengths[index + 1] / whole), (a, b, c, d) = (back[index], back[index + 1], front[index], front[index + 1])
            quad(0, [at(a, low), at(b, low), at(b, high), at(a, high)], x)
            guard !isFlat else { continue }
            quad(2, [at(a, high), at(b, high), at(d, high), at(c, high)], x)
            quad(3, [at(c, low), at(d, low), at(b, low), at(a, low)], x)
        }
        if !isFlat {
            let last = line.count - 1
            quad(1, [at(front[0], low), at(back[0], low), at(back[0], high), at(front[0], high)], (0, 1))
            quad(1, [at(back[last], low), at(front[last], low), at(front[last], high), at(back[last], high)], (0, 1), isMirrored: true)
        }
        guard curtain > 0 else { return }
        let hang = moved(0.2 - inset * 0.5)
        func hung(_ from: Int, _ to: Int) {
            let side = hang[to] - hang[from], end = hang[from] + normalize(side) * min(length(side), whole * curtain)
            let points = from < to ? [hang[from], end] : [end, hang[from]]
            quad(4, [at(points[0], low), at(points[1], low), at(points[1], high), at(points[0], high)], (0, min(1, length(points[1] - points[0]) / 1.4)))
        }
        hung(0, 1)
        if curtain > 0.1 { hung(line.count - 1, line.count - 2) }
    }
}

extension MeshWriter {
    mutating func pane(_ corners: [Vector], normal: Vector, cell: SIMD2<Float>) {
        let (low, high) = ((cell + 0.03) / 4, (cell + 0.97) / 4)
        picture(corners[0], corners[1], corners[2], corners[3], uv: [low, SIMD2(high.x, low.y), high, SIMD2(low.x, high.y)], normal: normal)
    }

    // Every height turns and shrinks a little more, so storeys meet without a step.
    func warped(turn: Float, taper: Float) -> MeshWriter {
        func spin(_ y: Float) -> simd_quatf { simd_quatf(angle: turn * .pi / 180 * y / FacadeModule.height, axis: Vector(0, 1, 0)) }
        return mapped { point in
            let size = pow(taper, point.y / FacadeModule.height)
            return spin(point.y).act(Vector(point.x * size, point.y, point.z * size))
        } normal: { spin($0.y).act($1) }
    }

    func placed(at matrix: float4x4) -> MeshWriter {
        let turn = float3x3(normalize(matrix.columns.0.xyz), normalize(matrix.columns.1.xyz), normalize(matrix.columns.2.xyz))
        return mapped { (matrix * SIMD4($0, 1)).xyz } normal: { turn * $1 }
    }
}

private extension SIMD4<Float> { var xyz: Vector { Vector(x, y, z) } }
