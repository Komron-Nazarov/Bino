import RealityKit
import simd

typealias Vector = SIMD3<Float>

// A flat plane that wall pieces are placed on. Right, up and normal form a right-handed set.
struct Face {
    let origin: Vector
    let right: Vector
    let normal: Vector
    let width: Float

    func point(_ u: Float, _ v: Float, _ d: Float = 0) -> Vector {
        origin + right * u + Vector(0, v, 0) + normal * d
    }

    func moved(up height: Float) -> Face {
        Face(origin: origin + Vector(0, height, 0), right: right, normal: normal, width: width)
    }
}

struct MeshWriter {
    private(set) var positions: [Vector] = []
    private var normals: [Vector] = []
    private var uvs: [SIMD2<Float>] = []
    private var indices: [UInt32] = []

    init() {}

    init(positions: [Vector], normals: [Vector], uvs: [SIMD2<Float>], indices: [UInt32]) {
        (self.positions, self.normals, self.uvs, self.indices) = (positions, normals, uvs, indices)
    }

    var isEmpty: Bool { indices.isEmpty }

    mutating func append(_ other: MeshWriter) {
        let base = UInt32(positions.count)
        positions += other.positions
        normals += other.normals
        uvs += other.uvs
        indices += other.indices.map { $0 + base }
    }

    func mapped(_ place: (Vector) -> Vector, normal: (Vector, Vector) -> Vector) -> MeshWriter {
        MeshWriter(positions: positions.map(place), normals: zip(positions, normals).map(normal), uvs: uvs, indices: indices)
    }

    // Flat picture whose light follows a normal of its own.
    mutating func card(centre: Vector, right: Vector, up: Vector, normal: Vector) {
        let base = UInt32(positions.count)
        positions += [centre - right - up, centre + right - up, centre + right + up, centre - right + up]
        normals += [normal, normal, normal, normal]
        uvs += [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)]
        indices += [base, base + 1, base + 2, base, base + 2, base + 3]
    }

    // Smooth surface over a grid of points; rows go away from the viewer when columns go right.
    mutating func grid(columns: Int, rows: Int, tile: Float = 1, _ point: (Int, Int) -> Vector) {
        let base = UInt32(positions.count), stride = columns + 1
        var points: [Vector] = []
        points.reserveCapacity(stride * (rows + 1))
        for row in 0...rows { for column in 0...columns { points.append(point(column, row)) } }
        for row in 0...rows {
            for column in 0...columns {
                let here = row * stride + column
                let dx = points[row * stride + min(column + 1, columns)] - points[row * stride + max(column - 1, 0)]
                let dz = points[min(row + 1, rows) * stride + column] - points[max(row - 1, 0) * stride + column]
                normals.append(normalize(cross(dx, dz)))
                uvs.append(SIMD2(points[here].x, -points[here].z) * tile)
            }
        }
        positions += points
        for row in 0..<UInt32(rows) {
            for column in 0..<UInt32(columns) {
                let a = base + row * UInt32(stride) + column, b = a + 1, c = b + UInt32(stride), d = a + UInt32(stride)
                indices += [a, b, c, a, c, d]
            }
        }
    }

    // Corners go counterclockwise when seen from the front. Texture coordinates are in metres.
    mutating func quad(_ a: Vector, _ b: Vector, _ c: Vector, _ d: Vector, uv: SIMD2<Float> = .zero) {
        let normal = normalize(cross(b - a, d - a))
        let width = length(b - a), height = length(d - a)
        let base = UInt32(positions.count)
        positions += [a, b, c, d]
        normals += [normal, normal, normal, normal]
        uvs += [uv, uv + SIMD2(width, 0), uv + SIMD2(width, height), uv + SIMD2(0, height)]
        indices += [base, base + 1, base + 2, base, base + 2, base + 3]
    }

    // Four corners with texture coordinates of their own.
    mutating func picture(_ a: Vector, _ b: Vector, _ c: Vector, _ d: Vector, uv: [SIMD2<Float>], normal: Vector? = nil) {
        let normal = normal ?? normalize(cross(b - a, d - a)), base = UInt32(positions.count)
        positions += [a, b, c, d]
        normals += [normal, normal, normal, normal]
        uvs += uv
        indices += [base, base + 1, base + 2, base, base + 2, base + 3]
    }

    mutating func triangle(_ a: Vector, _ b: Vector, _ c: Vector, normals custom: (Vector, Vector, Vector)? = nil, uv: [SIMD2<Float>]? = nil) {
        let normal = normalize(cross(b - a, c - a))
        let base = UInt32(positions.count)
        positions += [a, b, c]
        normals += custom.map { [$0.0, $0.1, $0.2] } ?? [normal, normal, normal]
        uvs += uv ?? [a, b, c].map { SIMD2($0.x + $0.z, $0.y) }
        indices += [base, base + 1, base + 2]
    }

    mutating func panel(_ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, depth: Float = 0) {
        guard u.upperBound > u.lowerBound, v.upperBound > v.lowerBound else { return }
        quad(
            face.point(u.lowerBound, v.lowerBound, depth), face.point(u.upperBound, v.lowerBound, depth),
            face.point(u.upperBound, v.upperBound, depth), face.point(u.lowerBound, v.upperBound, depth),
            uv: SIMD2(u.lowerBound, v.lowerBound)
        )
    }

    // A block standing on a face; the back side is left open.
    mutating func block(_ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, _ d: ClosedRange<Float>) {
        let (u0, u1, v0, v1, d0, d1) = (u.lowerBound, u.upperBound, v.lowerBound, v.upperBound, d.lowerBound, d.upperBound)
        panel(face, u, v, depth: d1)
        quad(face.point(u0, v1, d1), face.point(u1, v1, d1), face.point(u1, v1, d0), face.point(u0, v1, d0))
        quad(face.point(u0, v0, d0), face.point(u1, v0, d0), face.point(u1, v0, d1), face.point(u0, v0, d1))
        quad(face.point(u0, v0, d0), face.point(u0, v0, d1), face.point(u0, v1, d1), face.point(u0, v1, d0))
        quad(face.point(u1, v0, d1), face.point(u1, v0, d0), face.point(u1, v1, d0), face.point(u1, v1, d1))
    }

    mutating func box(centre: Vector, size: Vector) {
        for face in Self.boxFaces(centre: centre, size: size) { panel(face, 0...face.width, 0...size.y) }
        let h = size / 2, c = centre
        quad(c + Vector(-h.x, h.y, h.z), c + Vector(h.x, h.y, h.z), c + Vector(h.x, h.y, -h.z), c + Vector(-h.x, h.y, -h.z))
        quad(c + Vector(-h.x, -h.y, -h.z), c + Vector(h.x, -h.y, -h.z), c + Vector(h.x, -h.y, h.z), c + Vector(-h.x, -h.y, h.z))
    }

    // South, east, north, west.
    static func boxFaces(centre c: Vector, size: Vector) -> [Face] {
        let h = size / 2
        return [
            Face(origin: c + Vector(-h.x, -h.y, h.z), right: Vector(1, 0, 0), normal: Vector(0, 0, 1), width: size.x),
            Face(origin: c + Vector(h.x, -h.y, h.z), right: Vector(0, 0, -1), normal: Vector(1, 0, 0), width: size.z),
            Face(origin: c + Vector(h.x, -h.y, -h.z), right: Vector(-1, 0, 0), normal: Vector(0, 0, -1), width: size.x),
            Face(origin: c + Vector(-h.x, -h.y, -h.z), right: Vector(0, 0, 1), normal: Vector(-1, 0, 0), width: size.z)
        ]
    }

    // Convex outline, counterclockwise seen from above.
    mutating func cap(_ outline: [Vector], facingUp: Bool = true) {
        guard outline.count > 2 else { return }
        let base = UInt32(positions.count)
        positions += outline
        normals += Array(repeating: Vector(0, facingUp ? 1 : -1, 0), count: outline.count)
        uvs += outline.map { SIMD2($0.x, -$0.z) }
        for index in 1..<UInt32(outline.count - 1) {
            indices += facingUp ? [base, base + index, base + index + 1] : [base, base + index + 1, base + index]
        }
    }

    mutating func ground(x: ClosedRange<Float>, z: ClosedRange<Float>, y: Float) {
        cap([
            Vector(x.lowerBound, y, z.upperBound), Vector(x.upperBound, y, z.upperBound),
            Vector(x.upperBound, y, z.lowerBound), Vector(x.lowerBound, y, z.lowerBound)
        ])
    }

    mutating func ring(inner: Float, outer: Float, y: Float, segments: Int = 48) {
        func point(_ index: Int, _ radius: Float) -> Vector {
            let angle = Float(index) / Float(segments) * 2 * .pi
            return Vector(sin(angle) * radius, y, cos(angle) * radius)
        }
        for index in 0..<segments {
            cap([point(index, inner), point(index, outer), point(index + 1, outer), point(index + 1, inner)])
        }
    }

    mutating func cylinder(base: Vector, radius: Float, top: Float? = nil, height: Float, sides: Int = 8) {
        let upper = top ?? radius
        let ring = (0...sides).map { index -> Vector in
            let angle = Float(index) / Float(sides) * 2 * .pi
            return Vector(sin(angle), 0, cos(angle))
        }
        for (a, b) in zip(ring, ring.dropFirst()) {
            let start = UInt32(positions.count)
            positions += [base + a * radius, base + b * radius, base + b * upper + Vector(0, height, 0), base + a * upper + Vector(0, height, 0)]
            normals += [a, b, b, a]
            uvs += [SIMD2(0, 0), SIMD2(0.2, 0), SIMD2(0.2, height), SIMD2(0, height)]
            indices += [start, start + 1, start + 2, start, start + 2, start + 3]
        }
        cap(ring.dropLast().map { base + $0 * upper + Vector(0, height, 0) })
    }

    // Rough ball for tree crowns: smooth normals, uneven radius.
    mutating func blob(centre: Vector, radius: Vector, seed: Int, rings: Int = 6, segments: Int = 9) {
        func vertex(_ ring: Int, _ segment: Int) -> (Vector, Vector) {
            let polar = Float(ring) / Float(rings) * .pi
            let angle = Float(segment % segments) / Float(segments) * 2 * .pi
            let direction = Vector(sin(polar) * sin(angle), cos(polar), sin(polar) * cos(angle))
            let wobble = 1 + 0.13 * sin(direction.x * 5 + Float(seed)) * cos(direction.z * 6 - Float(seed)) + 0.08 * sin(direction.y * 9 + Float(seed))
            return (centre + direction * radius * wobble, normalize(direction / radius))
        }
        let step = SIMD2(2 * .pi * radius.x / Float(segments), .pi * radius.y / Float(rings))
        for ring in 0..<rings {
            for segment in 0..<segments {
                let a = vertex(ring, segment), b = vertex(ring + 1, segment)
                let c = vertex(ring + 1, segment + 1), d = vertex(ring, segment + 1)
                let u = Float(segment) * step.x, v = Float(ring) * step.y
                let (ua, ub, uc, ud) = (SIMD2(u, v), SIMD2(u, v + step.y), SIMD2(u + step.x, v + step.y), SIMD2(u + step.x, v))
                if ring < rings - 1 { triangle(a.0, b.0, c.0, normals: (a.1, b.1, c.1), uv: [ua, ub, uc]) }
                if ring > 0 { triangle(a.0, c.0, d.0, normals: (a.1, c.1, d.1), uv: [ua, uc, ud]) }
            }
        }
    }

    // Box with bevelled edges that catch the light.
    mutating func soft(centre: Vector, size: Vector, bevel: Float = 0.02) {
        let h = size / 2, b = min(bevel, h.min() * 0.9)
        func corner(_ sign: Vector, _ axis: Int) -> (Vector, Vector) {
            var point = (h - b) * sign, normal = Vector.zero
            point[axis] = h[axis] * sign[axis]
            normal[axis] = sign[axis]
            return (centre + point, normal)
        }
        for axis in 0..<3 {
            let (u, v) = ((axis + 1) % 3, (axis + 2) % 3)
            for side in [Float(-1), 1] {
                func sign(_ a: Float, _ b: Float) -> Vector {
                    var result = Vector.zero
                    (result[axis], result[u], result[v]) = (side, a, b)
                    return result
                }
                smooth([corner(sign(-1, -1), axis), corner(sign(1, -1), axis), corner(sign(1, 1), axis), corner(sign(-1, 1), axis)])
                func edge(_ a: Float, _ b: Float) -> Vector {
                    var result = Vector.zero
                    (result[axis], result[u], result[v]) = (b, side, a)
                    return result
                }
                for other in [Float(-1), 1] {
                    let (first, second) = (edge(other, -1), edge(other, 1))
                    smooth([corner(first, u), corner(second, u), corner(second, v), corner(first, v)])
                }
            }
        }
        for x in [Float(-1), 1] { for y in [Float(-1), 1] { for z in [Float(-1), 1] {
            smooth((0..<3).map { corner(Vector(x, y, z), $0) })
        } } }
    }

    // Upholstery: a box with round edges and slightly swollen sides.
    mutating func cushion(centre: Vector, size: Vector, radius: Float, puff: Float) {
        let h = size / 2, r = min(radius, h.min() * 0.92), inner = h - r
        let bend: [Float] = [0, 0.268, 0.577, 1]
        let steps = (0..<3).map { axis -> [Float] in
            let round = bend.map { inner[axis] + r * $0 }
            return round.reversed().map { -$0 } + [-0.5, 0, 0.5].map { $0 * inner[axis] } + round
        }
        for axis in 0..<3 {
            let (u, v) = ((axis + 1) % 3, (axis + 2) % 3), count = UInt32(steps[v].count)
            for side in [Float(-1), 1] {
                let base = UInt32(positions.count)
                for a in steps[u] {
                    for b in steps[v] {
                        var point = Vector.zero
                        (point[axis], point[u], point[v]) = (side * h[axis], a, b)
                        let core = simd_clamp(point, -inner, inner), normal = normalize(point - core)
                        let (x, y) = (min(abs(a) / max(inner[u], 0.01), 1), min(abs(b) / max(inner[v], 0.01), 1))
                        var place = core + normal * r
                        place[axis] += side * puff * (1 - x * x) * (1 - y * y)
                        var tilt = normal
                        if x < 1, y < 1 {
                            tilt[u] += 2 * puff * a / max(inner[u] * inner[u], 0.01) * (1 - y * y)
                            tilt[v] += 2 * puff * b / max(inner[v] * inner[v], 0.01) * (1 - x * x)
                        }
                        positions.append(centre + place)
                        normals.append(normalize(tilt))
                        uvs.append(axis == 1 ? SIMD2(place.x, -place.z) : (axis == 0 ? SIMD2(place.z, place.y) : SIMD2(place.x, place.y)))
                    }
                }
                for column in 0..<UInt32(steps[u].count - 1) {
                    for row in 0..<count - 1 {
                        let a = base + column * count + row, b = a + count
                        indices += side > 0 ? [a, b, b + 1, a, b + 1, a + 1] : [a, b + 1, b, a, a + 1, b + 1]
                    }
                }
            }
        }
    }

    // Convex polygon with its own normals; the winding follows them.
    private mutating func smooth(_ points: [(position: Vector, normal: Vector)]) {
        let facing = points.reduce(Vector.zero) { $0 + $1.normal }
        let flat = cross(points[1].position - points[0].position, points[2].position - points[0].position)
        let ordered = dot(flat, facing) >= 0 ? points : points.reversed()
        let base = UInt32(positions.count), size = abs(facing)
        positions += ordered.map(\.position)
        normals += ordered.map(\.normal)
        uvs += ordered.map { item in
            let p = item.position
            return size.y >= max(size.x, size.z) ? SIMD2(p.x, -p.z) : (size.x > size.z ? SIMD2(p.z, p.y) : SIMD2(p.x, p.y))
        }
        for index in 1..<UInt32(ordered.count - 1) { indices += [base, base + index, base + index + 1] }
    }

    // Any simple outline, cut into triangles ear by ear.
    mutating func polygon(_ outline: [Vector], facingUp: Bool = true) {
        var rest = outline
        func turn(_ a: Vector, _ b: Vector, _ c: Vector) -> Float { (b.z - a.z) * (c.x - a.x) - (b.x - a.x) * (c.z - a.z) }
        while rest.count > 3 {
            let ear = rest.indices.first { index in
                let a = rest[(index + rest.count - 1) % rest.count], b = rest[index], c = rest[(index + 1) % rest.count]
                guard turn(a, b, c) > 1e-6 else { return false }
                return !rest.contains { p in
                    p != a && p != b && p != c && turn(a, b, p) >= 0 && turn(b, c, p) >= 0 && turn(c, a, p) >= 0
                }
            }
            guard let ear else { break }
            cap([rest[(ear + rest.count - 1) % rest.count], rest[ear], rest[(ear + 1) % rest.count]], facingUp: facingUp)
            rest.remove(at: ear)
        }
        if rest.count == 3 { cap(rest, facingUp: facingUp) }
    }

    @MainActor
    // Everything under a height; what crosses it is cut off straight.
    func cut(at height: Float) -> MeshWriter {
        var result = MeshWriter()
        typealias Corner = (position: Vector, normal: Vector, uv: SIMD2<Float>)
        for start in stride(from: 0, to: indices.count, by: 3) {
            let corners = (0..<3).map { offset -> Corner in
                let index = Int(indices[start + offset])
                return (positions[index], normals[index], uvs[index])
            }
            var kept: [Corner] = []
            for index in 0..<3 {
                let a = corners[index], b = corners[(index + 1) % 3]
                if a.position.y <= height { kept.append(a) }
                guard (a.position.y <= height) != (b.position.y <= height) else { continue }
                let share = (height - a.position.y) / (b.position.y - a.position.y)
                kept.append((a.position + (b.position - a.position) * share, a.normal + (b.normal - a.normal) * share, a.uv + (b.uv - a.uv) * share))
            }
            guard kept.count > 2 else { continue }
            let base = UInt32(result.positions.count)
            for corner in kept {
                result.positions.append(corner.position)
                result.normals.append(corner.normal)
                result.uvs.append(corner.uv)
            }
            for index in 1..<UInt32(kept.count - 1) { result.indices += [base, base + index, base + index + 1] }
        }
        return result
    }

    @MainActor func mesh() throws -> MeshResource {
        var descriptor = MeshDescriptor()
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(uvs)
        descriptor.primitives = .triangles(indices)
        return try MeshResource.generate(from: [descriptor])
    }
}
