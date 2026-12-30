import RealityKit
import simd

// One mesh repeated at many places. MeshInstancesComponent is cheaper to refill, but its copies cast broken shadows.
@MainActor
final class Copies {
    let entity: ModelEntity
    private var contents: MeshResource.Contents
    private let modelID: String

    init?(_ writer: MeshWriter, material: any RealityKit.Material, at transforms: [float4x4] = []) throws {
        guard !writer.isEmpty else { return nil }
        let mesh = try writer.mesh()
        contents = mesh.contents
        guard let model = contents.models.first(where: { _ in true }) else { return nil }
        modelID = model.id
        entity = ModelEntity(mesh: mesh, materials: [material])
        try place(at: transforms)
    }

    func place(at transforms: [float4x4]) throws {
        entity.isEnabled = !transforms.isEmpty
        guard !transforms.isEmpty else { return }
        contents.instances = MeshInstanceCollection(transforms.enumerated().map { index, matrix in
            MeshResource.Instance(id: "copy\(index)", model: modelID, at: matrix)
        })
        try entity.model?.mesh.replace(with: contents)
    }
}
