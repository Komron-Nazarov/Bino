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
    var isShowpiece = false
    // The showpiece alternates four storeys, so rooms and balconies differ.
    var variant = 0

    struct Outline: Hashable {
        let isOctagon: Bool
        let width: Float
        let depth: Float
    }
}

struct FacadeModule {
    static let height = Float(House.floorHeight)
    private static let bay: Float = 3.3
    private static let reveal: Float = 0.24
    private static let frame: Float = 0.07

    let key: StoreyKey

    static func faces(of outline: StoreyKey.Outline) -> [Face] {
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
        if shape.isOctagon { return octagon(size: shape.width + 2 * grow, y: y) }
        let x = shape.width / 2 + grow, z = shape.depth / 2 + grow
        return [Vector(-x, y, z), Vector(x, y, z), Vector(x, y, -z), Vector(-x, y, -z)]
    }

    static func bayCount(_ face: Face) -> Int { max(1, Int((face.width / bay).rounded())) }

    func opening() -> (width: Float, bottom: Float, top: Float) {
        if key.finish == .shop { return (2.9, 0.15, 2.75) }
        return switch key.windows {
        case .narrow: (1.2, 0.85, 2.5)
        case .wide: (1.9, 0.75, 2.5)
        case .panoramic: (2.75, 0.2, 2.65)
        }
    }

    // Glass rectangle of one bay, used for status colours and evening light.
    func glassRange(on face: Face, bay index: Int) -> (u: ClosedRange<Float>, v: ClosedRange<Float>) {
        if key.isShowpiece { return ShowpieceFacade.opening(on: face, bay: index, key: key) }
        let width = face.width / Float(Self.bayCount(face)), size = opening()
        let half = min(size.width, width - 0.4) / 2
        let centre = (Float(index) + 0.5) * width
        return ((centre - half)...(centre + half), size.bottom...size.top)
    }

    func build() -> FacadeMeshes {
        var meshes: FacadeMeshes = [:]
        if key.finish == .bare {
            addSkeleton(to: &meshes)
            return meshes
        }
        if key.isShowpiece { return ShowpieceFacade(key: key).build() }
        let faces = Self.faces(of: key.shape)
        for (number, face) in faces.enumerated() {
            let isMain = key.shape.isOctagon || number % 2 == 0
            let bays = Self.bayCount(face)
            for index in 0..<bays {
                let isDoor = key.finish == .ground && isMain && index % 6 == bays % 6 / 2
                addBay(face, index: index, of: bays, isDoor: isDoor, to: &meshes)
                if key.finish == .typical, isMain, hasBalcony(index, of: bays) {
                    addBalcony(face, index: index, of: bays, to: &meshes)
                }
            }
            if key.finish == .shop {
                meshes[.accent, default: MeshWriter()].block(face, 0.3...(face.width - 0.3), 2.78...2.95, 0...1.1)
            }
            let band: ClosedRange<Float> = key.finish == .ground ? 0...0.45 : 0...0.18
            meshes[.accent, default: MeshWriter()].block(face, 0...face.width, band, 0...0.06)
        }
        if key.balconies == .ring, key.finish == .typical { addRing(to: &meshes) }
        return meshes
    }

    private func hasBalcony(_ index: Int, of bays: Int) -> Bool {
        switch key.balconies {
        case .none, .ring: false
        case .loggia: index % 4 != 3
        case .balcony: bays < 3 || index % 3 == 1
        }
    }

    private func addBay(_ face: Face, index: Int, of bays: Int, isDoor: Bool, to meshes: inout FacadeMeshes) {
        let width = face.width / Float(bays), left = Float(index) * width, right = left + width
        var (u, v) = glassRange(on: face, bay: index)
        if isDoor { v = 0.1...2.5 }
        let depth = -Self.reveal

        meshes[.wall, default: MeshWriter()].panel(face, left...u.lowerBound, 0...Self.height)
        meshes[.wall, default: MeshWriter()].panel(face, u.upperBound...right, 0...Self.height)
        meshes[.wall, default: MeshWriter()].panel(face, u, 0...v.lowerBound)
        meshes[.wall, default: MeshWriter()].panel(face, u, v.upperBound...Self.height)
        addReveal(face, u, v, depth, to: &meshes[.wall, default: MeshWriter()])

        meshes[.glass, default: MeshWriter()].panel(face, u, v, depth: depth)
        let f = Self.frame, front = depth...(depth + 0.05)
        meshes[.frame, default: MeshWriter()].block(face, u.lowerBound...(u.lowerBound + f), v, front)
        meshes[.frame, default: MeshWriter()].block(face, (u.upperBound - f)...u.upperBound, v, front)
        meshes[.frame, default: MeshWriter()].block(face, u, v.lowerBound...(v.lowerBound + f), front)
        meshes[.frame, default: MeshWriter()].block(face, u, (v.upperBound - f)...v.upperBound, front)
        let split = u.lowerBound + (u.upperBound - u.lowerBound) * (key.windows == .narrow ? 0.5 : 0.62)
        meshes[.frame, default: MeshWriter()].block(face, (split - f / 2)...(split + f / 2), v, front)
        if v.lowerBound > 0.5 {
            meshes[.frame, default: MeshWriter()].block(
                face, (u.lowerBound - 0.06)...(u.upperBound + 0.06), (v.lowerBound - 0.05)...v.lowerBound, 0...0.09
            )
        }
        if isDoor {
            meshes[.accent, default: MeshWriter()].block(face, (u.lowerBound - 0.5)...(u.upperBound + 0.5), 2.6...2.78, 0...1.6)
        }
    }

    private func addReveal(
        _ face: Face, _ u: ClosedRange<Float>, _ v: ClosedRange<Float>, _ d: Float, to mesh: inout MeshWriter
    ) {
        let (u0, u1, v0, v1) = (u.lowerBound, u.upperBound, v.lowerBound, v.upperBound)
        mesh.quad(face.point(u0, v0, 0), face.point(u0, v0, d), face.point(u0, v1, d), face.point(u0, v1, 0))
        mesh.quad(face.point(u1, v0, d), face.point(u1, v0, 0), face.point(u1, v1, 0), face.point(u1, v1, d))
        mesh.quad(face.point(u0, v0, 0), face.point(u1, v0, 0), face.point(u1, v0, d), face.point(u0, v0, d))
        mesh.quad(face.point(u0, v1, d), face.point(u1, v1, d), face.point(u1, v1, 0), face.point(u0, v1, 0))
    }

    private func addBalcony(_ face: Face, index: Int, of bays: Int, to meshes: inout FacadeMeshes) {
        let width = face.width / Float(bays), left = Float(index) * width
        let isLoggia = key.balconies == .loggia
        let depth: Float = isLoggia ? 1.05 : 1.35
        let u = isLoggia ? left...(left + width) : (left - 0.35)...(left + width + 0.35)
        meshes[.concrete, default: MeshWriter()].block(face, u, -0.08...0.12, 0...depth)
        if isLoggia {
            meshes[.accent, default: MeshWriter()].block(face, u, 0.12...1.1, (depth - 0.08)...depth)
            for edge in [u.lowerBound, u.upperBound - 0.12] {
                meshes[.wall, default: MeshWriter()].block(face, edge...(edge + 0.12), 0...Self.height, 0...depth)
            }
        } else {
            addRailing(face, u, depth: depth, to: &meshes)
        }
    }

    private func addRailing(_ face: Face, _ u: ClosedRange<Float>, depth: Float, to meshes: inout FacadeMeshes) {
        var mesh = meshes[.rail] ?? MeshWriter()
        let bar: Float = 0.03, top: ClosedRange<Float> = 1.08...1.14
        mesh.block(face, u, top, (depth - 0.06)...depth)
        for edge in [u.lowerBound, u.upperBound - 0.05] { mesh.block(face, edge...(edge + 0.05), top, 0...depth) }
        for position in stride(from: u.lowerBound, through: u.upperBound - bar, by: 0.22) {
            mesh.block(face, position...(position + bar), 0.12...1.08, (depth - 0.045)...(depth - 0.015))
        }
        for position in stride(from: Float(0.2), to: depth, by: 0.24) {
            for edge in [u.lowerBound, u.upperBound - bar] {
                mesh.block(face, edge...(edge + bar), 0.12...1.08, position...(position + bar))
            }
        }
        meshes[.rail] = mesh
    }

    private func addRing(to meshes: inout FacadeMeshes) {
        let depth: Float = 1.5
        let inner = Self.outline(of: key.shape, y: 0), outer = Self.outline(of: key.shape, y: 0, grow: depth)
        for index in outer.indices {
            let next = (index + 1) % outer.count
            let a = outer[index], b = outer[next]
            let right = normalize(b - a)
            let edge = Face(origin: a, right: right, normal: cross(right, Vector(0, 1, 0)), width: length(b - a))
            let up = Vector(0, 0.1, 0), down = Vector(0, -0.12, 0)
            meshes[.wall, default: MeshWriter()].panel(edge, 0...edge.width, -0.12...0.1)
            meshes[.wall, default: MeshWriter()].quad(a + up, b + up, inner[next] + up, inner[index] + up)
            meshes[.wall, default: MeshWriter()].quad(inner[index] + down, inner[next] + down, b + down, a + down)
            meshes[.rail, default: MeshWriter()].block(edge, 0...edge.width, 1.08...1.14, -0.06...0)
            for position in stride(from: Float(0), to: edge.width, by: 0.3) {
                meshes[.rail, default: MeshWriter()].block(edge, position...(position + 0.03), 0.1...1.08, -0.045 ... -0.015)
            }
        }
    }

    // Slab and columns, before the facade goes on.
    private func addSkeleton(to meshes: inout FacadeMeshes) {
        var mesh = MeshWriter()
        let thickness: Float = 0.24
        for face in Self.faces(of: key.shape) {
            mesh.panel(face, 0...face.width, (Self.height - thickness)...Self.height)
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
        for index in 1..<count where !key.shape.isOctagon {
            let x = -halfWidth + Float(index) / Float(count) * key.shape.width
            inner.box(centre: Vector(x, (Self.height - thickness) / 2, index % 2 == 0 ? 1 : -1), size: Vector(0.2, Self.height - thickness, key.shape.depth * 0.62))
        }
        if !key.shape.isOctagon { inner.box(centre: Vector(0, (Self.height - thickness) / 2, 0.8), size: Vector(key.shape.width * 0.86, Self.height - thickness, 0.2)) }
        let core = Vector(min(key.shape.width * 0.3, 6), Self.height - thickness, min(key.shape.depth * 0.35, 5))
        mesh.box(centre: Vector(0, core.y / 2, 0), size: core)
        meshes[.concrete] = mesh
        meshes[.inner] = inner
    }
}
