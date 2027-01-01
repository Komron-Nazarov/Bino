import RealityKit
import simd

// Light wind: trees lean a little and come back, each in its own rhythm.
@MainActor
struct Wind {
    private var trees: [(entity: Entity, rest: simd_quatf, phase: Double)] = []

    mutating func add(_ tree: Entity) {
        let place = tree.position
        // Gusts travel across the street, so neighbours do not move together.
        trees.append((tree, tree.orientation, Double(place.x * 0.11 + place.z * 0.07) + Double(trees.count % 7) * 0.4))
    }

    func advance(_ time: Double, strength: Float = 1) {
        for tree in trees {
            let gust = 0.6 + 0.4 * sin(time * 0.31 + tree.phase * 0.5)
            let lean = Float((sin(time * 1.25 + tree.phase) + 0.45 * sin(time * 2.9 + tree.phase * 2.3)) * gust) * 0.011 * strength
            tree.entity.orientation = simd_quatf(angle: lean, axis: Vector(0.45, 0, -0.9)) * tree.rest
        }
    }
}
