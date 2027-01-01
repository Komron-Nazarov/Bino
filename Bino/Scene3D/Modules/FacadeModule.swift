import BinoCore
import simd

enum FacadeSurface: CaseIterable {
    case wall, accent, frame, glass, concrete, rail, green, water
    case base, trim, panel, reveal, pane, frosted, room, lobby, lamp, shade, inner
    case guardrail, floor, cloth, foliage, lampMetal
}

typealias FacadeMeshes = [FacadeSurface: MeshWriter]

// What one storey looks like. Storeys with the same key share a single set of meshes.
struct StoreyKey: Hashable {
    enum Finish: Hashable { case ground, shop, lower, typical, bare }

    let shape: Outline
    let finish: Finish
    let windows: WindowStyle
    let balconies: BalconyStyle
    var style = FacadeStyle.grid
    // Neighbouring blocks of one house may have walls of their own.
    var tone = 0
    // Four storeys alternate, so rooms and balconies differ.
    var variant = 0
    // Glass houses only: flats on each side and whether the storey is close enough to show its rooms.
    // A side without flats is divided between its neighbours; a closed one counts as minus one.
    var flats: [Int] = []
    var corner: Float = 0.5
    var isOffice = false
    var isNear = true

    struct Outline: Hashable {
        let isOctagon: Bool
        let width: Float
        let depth: Float
        // Rounded corners; any value, zero included, means a wall of flat glass panels.
        var radius: Float?
        var turn: Float = 0
        var taper: Float = 1

        var isStraight: Bool { turn == 0 && taper == 1 }
    }
}

struct FacadeModule {
    static let height = Float(House.floorHeight)
    private static let bay: Float = 3.3

    let key: StoreyKey

    static func faces(of outline: StoreyKey.Outline) -> [Face] {
        if outline.radius != nil {
            return GlassFacade.sides(of: outline).flatMap { line in zip(line, line.dropFirst()).map { GlassFacade.face($0, $1) } }
        }
        guard outline.isOctagon else {
            return MeshWriter.boxFaces(
                centre: Vector(0, height / 2, 0), size: Vector(outline.width, height, outline.depth)
            )
        }
        let corners = octagon(size: outline.width)
        return corners.indices.map { index in
            let start = corners[index], end = corners[(index + 1) % corners.count]
            let right = normalize(end - start)
            return Face(origin: start, right: right, normal: cross(right, Vector(0, 1, 0)), width: length(end - start))
        }
    }

    // Counterclockwise from above; the first side looks south.
    static func octagon(size: Float, y: Float = 0) -> [Vector] {
        let half = size / 2, cut = size * 0.2929
        let inner = half - cut
        return [
            Vector(-inner, y, half), Vector(inner, y, half), Vector(half, y, inner), Vector(half, y, -inner),
            Vector(inner, y, -half), Vector(-inner, y, -half), Vector(-half, y, -inner), Vector(-half, y, inner)
        ]
    }

    static func outline(of shape: StoreyKey.Outline, y: Float, grow: Float = 0) -> [Vector] {
        if shape.radius != nil { return GlassFacade.outline(of: shape, y: y, grow: grow) }
        if shape.isOctagon { return octagon(size: shape.width + 2 * grow, y: y) }
        let x = shape.width / 2 + grow, z = shape.depth / 2 + grow
        return [Vector(-x, y, z), Vector(x, y, z), Vector(x, y, -z), Vector(-x, y, -z)]
    }

    static func bayCount(_ face: Face) -> Int { max(1, Int((face.width / bay).rounded())) }

    // Glass rectangle of one bay, used for status colours and evening light.
    func glassRange(on face: Face, bay index: Int) -> (u: ClosedRange<Float>, v: ClosedRange<Float>) {
        key.style == .curtain ? (0...face.width, GlassFacade.floor...GlassFacade.head) : ShowpieceFacade.opening(on: face, bay: index, key: key)
    }

    func build() -> FacadeMeshes {
        guard key.finish == .bare else { return key.style == .curtain ? GlassFacade(key: key).build() : ShowpieceFacade(key: key).build() }
        var meshes: FacadeMeshes = [:]
        addSkeleton(to: &meshes)
        return meshes
    }

    // Slab and columns, before the facade goes on.
    private func addSkeleton(to meshes: inout FacadeMeshes) {
        var mesh = MeshWriter()
        let thickness: Float = 0.24
        for (number, face) in Self.faces(of: key.shape).enumerated() {
            mesh.panel(face, 0...face.width, (Self.height - thickness)...Self.height)
            if key.shape.radius != nil {
                if number % 3 == 0 { mesh.block(face, 0.1...0.6, 0...(Self.height - thickness), -1.1 ... -0.6) }
                continue
            }
            let bays = max(1, Int((face.width / 5).rounded()))
            for index in 0...bays {
                let centre = min(max(Float(index) / Float(bays) * face.width, 0.3), face.width - 0.3)
                mesh.block(face, (centre - 0.2)...(centre + 0.2), 0...(Self.height - thickness), -0.75 ... -0.3)
            }
        }
        // Floors lie in deep shade; block walls stand between them.
        var inner = MeshWriter()
        inner.cap(Self.outline(of: key.shape, y: Self.height))
        inner.cap(Self.outline(of: key.shape, y: Self.height - thickness), facingUp: false)
        let halfWidth = key.shape.width / 2, count = max(2, Int(key.shape.width / 6.5))
        let isPlain = !key.shape.isOctagon && key.shape.radius == nil
        for index in 1..<count where isPlain {
            let x = -halfWidth + Float(index) / Float(count) * key.shape.width
            inner.box(centre: Vector(x, (Self.height - thickness) / 2, index % 2 == 0 ? 1 : -1), size: Vector(0.2, Self.height - thickness, key.shape.depth * 0.62))
        }
        if isPlain { inner.box(centre: Vector(0, (Self.height - thickness) / 2, 0.8), size: Vector(key.shape.width * 0.86, Self.height - thickness, 0.2)) }
        let limit: Float = key.shape.turn == 0 && key.shape.taper == 1 ? 5 : 16
        let core = Vector(min(key.shape.width * 0.3, limit + 1), Self.height - thickness, min(key.shape.depth * 0.35, limit))
        mesh.box(centre: Vector(0, core.y / 2, 0), size: core)
        meshes[.concrete] = mesh
        meshes[.inner] = inner
        if !key.shape.isStraight { meshes = meshes.mapValues { $0.warped(turn: key.shape.turn, taper: key.shape.taper) } }
    }
}
