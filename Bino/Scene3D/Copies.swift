import RealityKit
import simd

// One mesh repeated at many places. MeshInstancesComponent is cheaper to refill, but its copies cast broken shadows.
@MainActor
final class Copies {
    let entity: ModelEntity
    private var contents: MeshResource.Contents
    private let modelID: String
    private let original: MeshResource
    private let material: any RealityKit.Material

    convenience init?(_ writer: MeshWriter, material: any RealityKit.Material, at transforms: [float4x4] = []) throws {
        guard !writer.isEmpty else { return nil }
        try self.init(mesh: try writer.mesh(), material: material, at: transforms)
    }

    init?(mesh: MeshResource, material: any RealityKit.Material, at transforms: [float4x4]) throws {
        original = mesh
        self.material = material
        contents = mesh.contents
        guard let model = contents.models.first(where: { _ in true }) else { return nil }
        modelID = model.id
        if !transforms.isEmpty { contents.instances = Self.instances(of: model.id, at: transforms) }
        entity = ModelEntity(mesh: try MeshResource.generate(from: contents), materials: [material])
        entity.isEnabled = !transforms.isEmpty
    }

    // One free-standing copy that can be moved without touching the others.
    func single() -> ModelEntity { ModelEntity(mesh: original, materials: [material]) }

    private static func instances(of model: String, at transforms: [float4x4]) -> MeshInstanceCollection {
        MeshInstanceCollection(transforms.enumerated().map { index, matrix in MeshResource.Instance(id: "copy\(index)", model: model, at: matrix) })
    }

    func place(at transforms: [float4x4]) throws {
        entity.isEnabled = !transforms.isEmpty
        guard !transforms.isEmpty else { return }
        contents.instances = Self.instances(of: modelID, at: transforms)
        try entity.model?.mesh.replace(with: contents)
    }
}
