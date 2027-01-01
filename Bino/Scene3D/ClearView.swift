import BinoCore
import RealityKit
import simd
import UIKit

enum NeighbourMode: String, CaseIterable { case auto, all, hidden }

// Keeps the line between the camera and our house free: houses on it turn into low pale outlines, trees sink away.
@MainActor
final class ClearView {
    struct Box {
        var low: Vector
        var high: Vector

        func meets(_ start: Vector, _ end: Vector, margin: Float) -> Bool {
            let way = end - start, safe = Vector(way.x == 0 ? 1e-5 : way.x, way.y == 0 ? 1e-5 : way.y, way.z == 0 ? 1e-5 : way.z)
            let a = (low - margin - start) / safe, b = (high + margin - start) / safe
            return max(simd_reduce_max(simd_min(a, b)), 0) < min(simd_reduce_min(simd_max(a, b)), 1)
        }
    }

    private struct Body {
        let box: Box
        let entity: Entity
        let ghost: Entity
        var goal: Float = 1
        var share: Float = 1
    }

    // Trees of one kind share their meshes and are moved one by one.
    private struct Grove {
        let boxes: [Box]
        let matrices: [float4x4]
        let copies: [Copies]
        var goals: [Float]
        var shares: [Float]
    }

    private struct Tree {
        let box: Box
        let entity: Entity
        let size: Vector
        var goal: Float = 1
        var share: Float = 1
    }

    private var bodies: [Body] = []
    private var groves: [Grove] = []
    private var trees: [Tree] = []
    private let marks: [Vector]
    private var seen: (eye: Vector?, mode: NeighbourMode)?
    private var isMoving = false
    private var wait = 0.0

    private static let duration: Float = 0.45
    static let ghostHeight: Float = 2.6

    init(house: House) {
        var marks: [Vector] = []
        for part in house.parts {
            let place = HouseAssembly.transform(part, floor: 0), corners = FacadeModule.outline(of: HouseAssembly.outline(part), y: 0).map { place.rotation.act($0) + place.translation }
            let low = Float(part.baseFloor) * FacadeModule.height, high = Float(part.topFloor) * FacadeModule.height
            for index in corners.indices {
                let a = corners[index], b = corners[(index + 1) % corners.count], count = max(1, Int(distance(a, b) / 5))
                for step in 0..<count {
                    let point = simd_mix(a, b, Vector(repeating: Float(step) / Float(count)))
                    marks += [low + 2.2, (low + high) / 2, high].map { Vector(point.x, $0, point.z) }
                }
            }
        }
        self.marks = marks
    }

    func add(_ entity: Entity, ghost: Entity, area: PlotRect, height: Float) {
        ghost.isEnabled = false
        bodies.append(Body(box: Box(low: Vector(area.x.lowerBound, 0, area.z.lowerBound), high: Vector(area.x.upperBound, height, area.z.upperBound)), entity: entity, ghost: ghost))
    }

    func add(_ copies: [Copies], at matrices: [float4x4]) {
        guard !copies.isEmpty, !matrices.isEmpty else { return }
        let full = [Float](repeating: 1, count: matrices.count)
        groves.append(Grove(boxes: matrices.map(Self.crown), matrices: matrices, copies: copies, goals: full, shares: full))
    }

    func add(tree: Entity) { trees.append(Tree(box: Self.crown(tree.transform.matrix), entity: tree, size: tree.scale)) }

    private static func crown(_ matrix: float4x4) -> Box {
        let place = matrix.columns.3, size = length(matrix.columns.1)
        return Box(low: Vector(place.x - 1.7 * size, 0, place.z - 1.7 * size), high: Vector(place.x + 1.7 * size, 7.6 * size, place.z + 1.7 * size))
    }

    // No eye: the camera is inside a flat and the city is whole again.
    func update(eye: Vector?, mode: NeighbourMode, seconds: Double, isInstant: Bool) {
        wait -= seconds
        let isFirst = seen == nil
        if isFirst || seen?.mode != mode || (seen?.eye == nil) != (eye == nil) || (wait <= 0 && eye.map { distance($0, seen?.eye ?? $0) > 0.6 } ?? false) {
            (seen, wait, isMoving) = ((eye, mode), 0.12, true)
            judge(eye, mode)
        }
        guard isMoving else { return }
        move(isInstant || isFirst || eye == nil ? 1 : Float(min(seconds, 0.05)) / Self.duration)
    }

    func isHidden(at place: Vector) -> Bool {
        bodies.contains { $0.share == 0 && $0.box.low.x < place.x && $0.box.high.x > place.x && $0.box.low.z < place.z && $0.box.high.z > place.z }
    }

    private func judge(_ eye: Vector?, _ mode: NeighbourMode) {
        let isFree = mode == .all || eye == nil, eye = eye ?? .zero
        // What has gone comes back only with some room to spare, so nothing flickers at the edge.
        func goal(_ box: Box, now: Float) -> Float {
            if isFree { return 1 }
            let margin: Float = now < 1 ? 2.5 : 0
            return marks.contains { box.meets(eye, $0, margin: margin) } ? 0 : 1
        }
        for index in bodies.indices { bodies[index].goal = mode == .hidden && !isFree ? 0 : goal(bodies[index].box, now: bodies[index].goal) }
        for index in trees.indices { trees[index].goal = goal(trees[index].box, now: trees[index].goal) }
        for index in groves.indices {
            for tree in groves[index].boxes.indices { groves[index].goals[tree] = goal(groves[index].boxes[tree], now: groves[index].goals[tree]) }
        }
    }

    private func move(_ step: Float) {
        func next(_ share: Float, _ goal: Float) -> Float { goal > share ? min(share + step, goal) : max(share - step, goal) }
        isMoving = false
        for index in bodies.indices where bodies[index].share != bodies[index].goal {
            isMoving = true
            bodies[index].share = next(bodies[index].share, bodies[index].goal)
            let body = bodies[index]
            Self.fade(body.entity, body.share)
            Self.fade(body.ghost, 1 - body.share)
        }
        for index in trees.indices where trees[index].share != trees[index].goal {
            isMoving = true
            trees[index].share = next(trees[index].share, trees[index].goal)
            trees[index].entity.isEnabled = trees[index].share > 0
            trees[index].entity.scale = trees[index].size * max(trees[index].share, 0.01)
        }
        for index in groves.indices where groves[index].shares != groves[index].goals {
            isMoving = true
            for tree in groves[index].shares.indices { groves[index].shares[tree] = next(groves[index].shares[tree], groves[index].goals[tree]) }
            let grove = groves[index]
            let matrices = zip(grove.matrices, grove.shares).filter { $0.1 > 0 }.map { $0.0 * float4x4(diagonal: SIMD4($0.1, $0.1, $0.1, 1)) }
            for copies in grove.copies { try? copies.place(at: matrices) }
        }
    }

    private static func fade(_ entity: Entity, _ share: Float) {
        entity.isEnabled = share > 0
        if share < 1 { entity.components.set(OpacityComponent(opacity: share)) } else { entity.components.remove(OpacityComponent.self) }
    }
}
