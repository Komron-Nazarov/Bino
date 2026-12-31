import simd

struct TreeModule {
    let variant: Int

    // Three habits: broad, tall and airy. Close to the house they are only branches and leaves, far ones have a solid core.
    enum Detail { case near, middle, far }

    func build(trunk: inout MeshWriter, crown: inout MeshWriter, leaves: inout MeshWriter, detail: Detail = .near) {
        let habits: [(count: Int, spread: Float, height: Float, low: Float)] = [(9, 1.75, 3, 3.1), (8, 1.05, 4.6, 2.7), (10, 1.5, 3.6, 2.9)]
        let habit = habits[variant % habits.count], middle = Vector(0, habit.low + habit.height * 0.45, 0)
        var random = NoiseGenerator(state: UInt64(variant) &* 7_907 &+ 31)
        trunk.cylinder(base: .zero, radius: 0.17, top: 0.1, height: habit.low + 0.3, sides: 8)
        for index in 0..<habit.count {
            let share = (Float(index) + 0.5) / Float(habit.count), angle = Float(index) * 2.4 + random.next()
            let reach = habit.spread * sin(.pi * (0.16 + share * 0.76)) * (0.55 + 0.5 * random.next())
            let centre = Vector(cos(angle) * reach, habit.low + 0.35 + share * habit.height, sin(angle) * reach)
            let size = (1.25 - share * 0.45) * (0.8 + 0.4 * random.next()), radius = Vector(size, size * 0.85, size)
            if detail == .far {
                guard index % 2 == 0 else { continue }
                crown.blob(centre: centre, radius: radius * 1.15, seed: index + variant * 7, rings: 3, segments: 5)
                Self.cover(centre: centre, radius: radius * 1.1, middle: middle, count: 7, size: 1.6, seed: index + variant * 11, into: &leaves)
                continue
            }
            // Dark inside of the crown. It throws the shadow, because leaves are too many for that.
            crown.blob(centre: centre, radius: radius * 0.68, seed: index + variant * 7, rings: 3, segments: 6)
            if detail == .middle {
                Self.cover(centre: centre, radius: radius, middle: middle, count: 15, size: 0.98, seed: index + variant * 11, into: &leaves)
                Self.cover(centre: centre, radius: radius * 0.5, middle: middle, count: 5, size: 1, seed: index + variant * 13, into: &leaves)
                continue
            }
            limb(from: Vector(0, habit.low * (0.72 + 0.3 * share), 0), to: centre, thickness: 0.055, into: &trunk)
            for (share, count, size) in [(Float(1), 46, Float(0.6)), (0.74, 26, 0.64), (0.42, 10, 0.7)] {
                Self.cover(centre: centre, radius: radius * share, middle: middle, count: count, size: size, seed: index + variant * 11 + count, into: &leaves)
            }
        }
    }

    private func limb(from start: Vector, to end: Vector, thickness: Float, into mesh: inout MeshWriter) {
        let along = normalize(end - start), side = normalize(cross(along, Vector(0.1, 0, 1))) * thickness, other = normalize(cross(along, side)) * thickness
        let ring = [side, other, -side, -other]
        for index in 0..<4 {
            let (a, b) = (ring[index], ring[(index + 1) % 4])
            mesh.quad(start + a, start + b, end + b * 0.4, end + a * 0.4)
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
