import simd

struct ScaffoldModule {
    let shape: StoreyKey.Outline

    func build() -> MeshWriter {
        var mesh = MeshWriter()
        let height = FacadeModule.height, near: Float = 0.45, far: Float = 1.45, bar: Float = 0.06
        for face in FacadeModule.faces(of: shape) {
            mesh.block(face, 0...face.width, 0.02...0.08, near...far)
            for rail in [Float(1.0), 2.0] { mesh.block(face, 0...face.width, rail...(rail + bar), (far - bar)...far) }
            let count = max(1, Int((face.width / 2.5).rounded()))
            for index in 0...count {
                let u = min(max(Float(index) / Float(count) * face.width, bar), face.width - bar)
                for depth in [near, far] { mesh.block(face, (u - bar / 2)...(u + bar / 2), 0...height, (depth - bar)...depth) }
            }
        }
        return mesh
    }
}
