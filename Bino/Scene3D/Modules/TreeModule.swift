import simd

struct TreeModule {
    let variant: Int

    // A dark core keeps the crown dense, leaf cards around it make the outline.
    func build(trunk: inout MeshWriter, crown: inout MeshWriter, leaves: inout MeshWriter, isFar: Bool = false) {
        trunk.cylinder(base: .zero, radius: 0.19, top: 0.11, height: 2.7, sides: 7)
        let isTall = variant == 1
        let lumps: [(Vector, Float)] = [
            (Vector(0, 4.4, 0), 1.75), (Vector(1.05, 3.7, 0.5), 1.25), (Vector(-0.95, 3.85, 0.6), 1.2),
            (Vector(0.1, 3.6, -1.1), 1.25), (Vector(-0.3, 5.3, -0.2), 1.1)
        ]
        let middle = Vector(0, isTall ? 4.6 : 4.1, 0)
        for (index, lump) in lumps.enumerated() {
            let centre = lump.0 * Vector(1, isTall ? 1.12 : 1, 1), radius = Vector(lump.1, lump.1 * (isTall ? 1.3 : 0.92), lump.1)
            crown.blob(centre: centre, radius: radius * (isFar ? 0.88 : 0.74), seed: index + variant * 7, rings: 4, segments: 6)
            Self.cover(centre: centre, radius: radius * 0.86, middle: middle, count: isFar ? 8 : (index == 0 ? 26 : 17), size: isFar ? 1.7 : 1.25, seed: index + variant * 11, into: &leaves)
        }
    }

    static func cover(centre: Vector, radius: Vector, middle: Vector, count: Int, size: Float, seed: Int, into leaves: inout MeshWriter) {
        var random = NoiseGenerator(state: UInt64(seed) &* 104_729 &+ 7)
        for index in 0..<count {
            // Even spread over a ball.
            let y = 1 - 2 * (Float(index) + 0.5) / Float(count), angle = Float(index) * 2.399_963, ring = (1 - y * y).squareRoot()
            let out = normalize(Vector(cos(angle) * ring, y, sin(angle) * ring) + (Vector(random.next(), random.next(), random.next()) - 0.5) * 0.5)
            let point = centre + out * radius
            let facing = normalize(out + (Vector(random.next(), random.next(), random.next()) - 0.5) * 1.3)
            let side = normalize(cross(abs(facing.y) > 0.9 ? Vector(1, 0, 0) : Vector(0, 1, 0), facing)), up = cross(facing, side)
            let turn = random.next() * 2 * .pi, half = size * (0.75 + random.next() * 0.5) / 2
            let right = (side * cos(turn) + up * sin(turn)) * half, top = (up * cos(turn) - side * sin(turn)) * half
            leaves.card(centre: point, right: right, up: top, normal: normalize(point - middle + Vector(0, 0.6, 0)))
        }
    }
}
