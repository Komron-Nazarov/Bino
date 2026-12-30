import simd

struct TreeModule {
    let variant: Int

    func build(trunk: inout MeshWriter, crown: inout MeshWriter) {
        trunk.cylinder(base: .zero, radius: 0.17, top: 0.1, height: 2.6, sides: 6)
        let offsets: [(Vector, Float)] = [
            (Vector(0, 4.3, 0), 1.9), (Vector(1.0, 3.7, 0.5), 1.35), (Vector(-0.9, 3.8, 0.6), 1.3), (Vector(0.1, 3.6, -1.1), 1.35)
        ]
        let isTall = variant == 1
        for (index, item) in offsets.enumerated() {
            crown.blob(
                centre: item.0 * Vector(1, isTall ? 1.1 : 1, 1), radius: Vector(item.1, item.1 * (isTall ? 1.35 : 0.95), item.1),
                seed: index + variant * 7
            )
        }
    }
}
