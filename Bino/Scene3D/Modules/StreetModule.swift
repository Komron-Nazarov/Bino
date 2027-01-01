import simd

// Small things along the street, each one mesh that is repeated.
enum StreetModule {
    static func lamp() -> (pole: MeshWriter, head: MeshWriter) {
        var pole = MeshWriter(), head = MeshWriter()
        pole.cylinder(base: .zero, radius: 0.14, height: 0.5)
        pole.cylinder(base: Vector(0, 0.5, 0), radius: 0.08, top: 0.05, height: 6.3)
        pole.box(centre: Vector(0, 6.8, 0.75), size: Vector(0.07, 0.07, 1.6))
        pole.box(centre: Vector(0, 6.84, 1.5), size: Vector(0.26, 0.09, 0.62))
        head.box(centre: Vector(0, 6.74, 1.5), size: Vector(0.3, 0.14, 0.6))
        return (pole, head)
    }

    // One section of a low fence, 2.4 m along x.
    static func fence() -> MeshWriter {
        var mesh = MeshWriter()
        mesh.box(centre: Vector(-1.2, 0.55, 0), size: Vector(0.08, 1.1, 0.08))
        for y in [Float(0.22), 0.95] { mesh.box(centre: Vector(0, y, 0), size: Vector(2.4, 0.05, 0.05)) }
        for index in 0..<11 { mesh.box(centre: Vector(-1.0 + Float(index) * 0.2, 0.58, 0), size: Vector(0.03, 0.74, 0.03)) }
        return mesh
    }

    static func bush() -> (core: MeshWriter, leaves: MeshWriter) {
        var mesh = MeshWriter(), leaves = MeshWriter()
        for (index, x) in [Float(-0.6), 0, 0.65].enumerated() {
            let centre = Vector(x, 0.4, index == 1 ? 0.15 : -0.05), radius = Vector(0.6, 0.52, 0.5)
            mesh.blob(centre: centre, radius: radius * 0.8, seed: index + 3, rings: 4, segments: 6)
            TreeModule.cover(centre: centre, radius: radius * 0.85, middle: Vector(0, 0, 0), count: 13, size: 0.6, seed: index, into: &leaves)
        }
        return (mesh, leaves)
    }

    struct Car {
        var body = MeshWriter(), glass = MeshWriter(), dark = MeshWriter(), front = MeshWriter(), rear = MeshWriter(), rim = MeshWriter()
    }

    // Smooth body for the cars close to the house.
    private static let suv = ModelFile.parts("suv"), sedan = ModelFile.parts("sedan")

    static func detailedCar(isVan: Bool) -> Car {
        let parts = isVan ? suv : sedan
        guard let body = parts["body"], let glass = parts["glass"], let dark = parts["dark"], let front = parts["front"], let rear = parts["rear"], let rim = parts["rim"] else {
            return car(isVan: isVan)
        }
        return Car(body: body, glass: glass, dark: dark, front: front, rear: rear, rim: rim)
    }

    // The side profile is stretched across the width; the cabin leans inwards.
    static func car(isVan: Bool) -> Car {
        var car = Car()
        let half: Float = 0.88
        let lower: [(Float, Float)] = [(-2.12, 0.3), (2.1, 0.3), (2.18, 0.55), (2.1, 0.78), (1.05, 0.95), (-1.85, 0.98), (-2.16, 0.82)]
        let cabin: [(Float, Float)] = isVan
            ? [(-2.0, 0.96), (1.25, 0.94), (0.72, 1.72), (-1.95, 1.78)]
            : [(-1.75, 0.97), (1.02, 0.95), (0.32, 1.42), (-0.98, 1.44)]
        extrude(lower, half: half, top: half, into: &car.body)
        extrude(cabin, half: half * 0.95, top: half * 0.74, into: &car.glass)
        let (a, b) = (cabin[2], cabin[3])
        car.body.box(centre: Vector((a.0 + b.0) / 2, (a.1 + b.1) / 2 + 0.03, 0), size: Vector(a.0 - b.0 + 0.06, 0.06, half * 1.5))
        for x in [Float(-1.32), 1.34] { for side in [Float(-1), 1] { wheel(at: Vector(x, 0.33, side * (half - 0.08)), side: side, into: &car.dark) } }
        car.dark.box(centre: Vector(0, 0.27, 0), size: Vector(4.1, 0.12, 1.6))
        for z in [Float(-0.62), 0.62] {
            car.front.box(centre: Vector(2.13, 0.64, z), size: Vector(0.08, 0.13, 0.36))
            car.rear.box(centre: Vector(-2.13, 0.72, z), size: Vector(0.06, 0.13, 0.32))
        }
        return car
    }

    private static func extrude(_ profile: [(Float, Float)], half: Float, top: Float, into mesh: inout MeshWriter) {
        let low = profile.map(\.1).min() ?? 0, high = profile.map(\.1).max() ?? 1
        func point(_ index: Int, _ side: Float) -> Vector {
            let (x, y) = profile[index % profile.count], share = (y - low) / max(high - low, 0.01)
            return Vector(x, y, side * (half + (top - half) * share))
        }
        for index in profile.indices {
            mesh.quad(point(index, 1), point(index, -1), point(index + 1, -1), point(index + 1, 1))
        }
        for index in 1..<(profile.count - 1) {
            mesh.triangle(point(0, 1), point(index, 1), point(index + 1, 1))
            mesh.triangle(point(0, -1), point(index + 1, -1), point(index, -1))
        }
    }

    private static func wheel(at centre: Vector, side: Float, into mesh: inout MeshWriter) {
        let count = 14, radius: Float = 0.33, half: Float = 0.11
        func point(_ index: Int, _ z: Float) -> Vector {
            let angle = Float(index) / Float(count) * 2 * .pi
            return centre + Vector(cos(angle) * radius, sin(angle) * radius, z)
        }
        for index in 0..<count {
            mesh.quad(point(index, half), point(index, -half), point(index + 1, -half), point(index + 1, half))
            let rim = centre + Vector(0, 0, side * half)
            if side > 0 { mesh.triangle(rim, point(index, half), point(index + 1, half)) } else { mesh.triangle(rim, point(index + 1, -half), point(index, -half)) }
        }
    }
}
