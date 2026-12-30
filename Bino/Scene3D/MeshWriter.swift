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

    var isEmpty: Bool { indices.isEmpty }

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

    @MainActor
    func mesh() throws -> MeshResource {
        var descriptor = MeshDescriptor()
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(uvs)
        descriptor.primitives = .triangles(indices)
        return try MeshResource.generate(from: [descriptor])
    }
}
