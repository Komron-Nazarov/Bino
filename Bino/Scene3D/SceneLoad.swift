#if DEBUG
import BinoCore
import Foundation
import RealityKit

// What one scene costs: written to the log file by -load YES, one line for every house.
struct SceneLoad {
    var entities = 0, draws = 0, copies = 0, triangles = 0, casters = 0, shadowTriangles = 0
    // Only what the camera sees.
    var seenDraws = 0, seenTriangles = 0
    var heaviest: [(triangles: Int, draws: Int, name: String)] = []

    @MainActor
    init(of root: Entity, seen isSeen: (BoundingBox) -> Bool) {
        var known: [ObjectIdentifier: (draws: Int, copies: Int, triangles: Int)] = [:], kept: [MeshResource] = []
        func visit(_ entity: Entity, castsShadow: Bool) {
            guard entity.isEnabled else { return }
            entities += 1
            let casts = entity.components[DynamicLightShadowComponent.self]?.castsShadow ?? castsShadow
            if let model = entity.components[ModelComponent.self] {
                let cost = known[ObjectIdentifier(model.mesh)] ?? Self.cost(model.mesh)
                known[ObjectIdentifier(model.mesh)] = cost
                kept.append(model.mesh)
                (draws, copies, triangles) = (draws + cost.draws, copies + cost.copies, triangles + cost.triangles)
                if isSeen(entity.visualBounds(recursive: false, relativeTo: nil)) { (seenDraws, seenTriangles) = (seenDraws + cost.draws, seenTriangles + cost.triangles) }
                let box = entity.visualBounds(recursive: false, relativeTo: nil)
                heaviest.append((cost.triangles, cost.copies, "\(entity.parent?.children.count ?? 0) kin, at \(Int(box.center.x)) \(Int(box.center.y)) \(Int(box.center.z)), size \(Int(box.extents.x)) \(Int(box.extents.y)) \(Int(box.extents.z))"))
                if casts { (casters, shadowTriangles) = (casters + cost.draws, shadowTriangles + cost.triangles) }
            }
            for child in entity.children { visit(child, castsShadow: castsShadow) }
        }
        visit(root, castsShadow: true)
    }

    @MainActor
    private static func cost(_ mesh: MeshResource) -> (draws: Int, copies: Int, triangles: Int) {
        let contents = mesh.contents
        var parts: [String: (count: Int, triangles: Int)] = [:], result = (draws: 0, copies: 0, triangles: 0)
        for model in contents.models {
            parts[model.id] = (model.parts.count, model.parts.reduce(0) { $0 + ($1.triangleIndices?.count ?? 0) / 3 })
            result.draws += model.parts.count
        }
        for instance in contents.instances {
            guard let part = parts[instance.model] else { continue }
            result.copies += part.count
            result.triangles += part.triangles
        }
        return result
    }

    static func heading() -> String { "scene\tentities\tdraws\tcopies\ttriangles\tcasters\tseenDraws\tseenTri\tshadowTriangles\twhole ms\tbuild ms\tstill ms\tturn ms\tturn max\tMB" }

    func line(_ name: String, build: Double, whole: Double, still: Double, turn: Double, worst: Double) -> String {
        let times = [whole, build, still, turn, worst].map { String(format: "%.2f", $0) }.joined(separator: "\t")
        return "\(name)\t\(entities)\t\(draws)\t\(copies)\t\(triangles)\t\(casters)\t\(seenDraws)\t\(seenTriangles)\t\(shadowTriangles)\t\(times)\t\(Self.memory)"
    }

    static var memory: Int {
        var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let isRead = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return isRead == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : 0
    }

    static func milliseconds(_ work: () -> Void) -> Double {
        let time = ContinuousClock().measure(work)
        return Double(time.components.seconds) * 1_000 + Double(time.components.attoseconds) / 1e15
    }
}
#endif
