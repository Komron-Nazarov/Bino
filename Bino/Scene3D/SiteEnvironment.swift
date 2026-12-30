import BinoCore
import RealityKit
import UIKit

// Everything around the house: ground, roads, neighbours, trees, cars and hills.
@MainActor
final class SiteEnvironment {
    let root = Entity()
    private let materials: SceneMaterials
    private var generator = NoiseGenerator(state: 77)

    private var facades: [ModelEntity] = []
    private let distant = Entity()
    private var ridges: [(entity: ModelEntity, day: UIColor)] = []

    private static let roadWidth: Float = 9
    private static let walkWidth: Float = 3

    init(house: House, area: PlotArea, materials: SceneMaterials) throws {
        self.materials = materials
        let halfX = area.halfWidth, south = Float(house.southEdge), plot = area.plot
        let southRoad = south + 13 + Self.walkWidth + Self.roadWidth / 2
        let eastRoad = plot.x.upperBound + Self.walkWidth + Self.roadWidth / 2

        root.addChild(distant)
        try addGround(plot: plot)
        try addRoads(alongX: [southRoad, plot.z.lowerBound - 12], alongZ: [eastRoad, plot.x.lowerBound - 12], plot: plot)
        let blocks = try addNeighbours(house: house, plot: plot)
        try addTrees(plot: plot, southRoad: southRoad, eastRoad: eastRoad, blocks: blocks)
        try addCars(southRoad: southRoad, eastRoad: eastRoad, halfX: halfX)
        try addHills()
    }

    // The opening shot looks from the south-east; nothing tall may stand in front of it.
    private static func blocksView(_ x: Float, _ z: Float) -> Bool {
        x > 0 && z > 0 && abs(atan2(x, z) - CameraRig.openingYaw) < 0.42 && length(SIMD2(x, z)) < 230
    }

    private static func haze(at distance: Float) -> CGFloat { CGFloat(min(max((distance - 120) / 900, 0), 0.8)) }

    private func add(_ writer: MeshWriter, _ material: any RealityKit.Material, castsShadow: Bool = true) throws {
        guard !writer.isEmpty else { return }
        let entity = ModelEntity(mesh: try writer.mesh(), materials: [material])
        if !castsShadow { entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
        root.addChild(entity)
    }

    private func addGround(plot: PlotRect) throws {
        // The plot itself is left open, the pit goes below the ground.
        let reach: Float = 190
        var near = MeshWriter()
        near.ground(x: -reach...reach, z: -reach...plot.z.lowerBound, y: -0.05)
        near.ground(x: -reach...reach, z: plot.z.upperBound...reach, y: -0.05)
        near.ground(x: -reach...plot.x.lowerBound, z: plot.z, y: -0.05)
        near.ground(x: plot.x.upperBound...reach, z: plot.z, y: -0.05)
        try add(near, materials.surface(.grass, tint: SceneColors.grass), castsShadow: false)
        // Wider rings fade into the haze.
        let radii: [Float] = [reach, 300, 430, 600, 850, 1_400]
        for (index, inner) in radii.dropLast().enumerated() {
            var grass = MeshWriter()
            grass.ring(inner: inner - 1, outer: radii[index + 1], y: -0.09)
            let tint = SceneColors.grass.mixed(with: SceneColors.hills, Self.haze(at: inner))
            try add(grass, materials.surface(.grass, tint: tint), castsShadow: false)
        }
    }

    private func addRoads(alongX: [Float], alongZ: [Float], plot: PlotRect) throws {
        var asphalt = MeshWriter(), walk = MeshWriter(), marking = MeshWriter()
        let reach: Float = 700, half = Self.roadWidth / 2
        for z in alongX {
            asphalt.ground(x: -reach...reach, z: (z - half)...(z + half), y: 0)
            for side in [z - half - Self.walkWidth, z + half] { walk.ground(x: -reach...reach, z: side...(side + Self.walkWidth), y: -0.01) }
            for x in stride(from: Float(-240), to: 240, by: 9) where !alongZ.contains(where: { abs($0 - x) < half + 5 }) {
                marking.ground(x: x...(x + 4), z: (z - 0.09)...(z + 0.09), y: 0.03)
            }
        }
        for x in alongZ {
            asphalt.ground(x: (x - half)...(x + half), z: -reach...reach, y: 0.005)
            for side in [x - half - Self.walkWidth, x + half] { walk.ground(x: side...(side + Self.walkWidth), z: -reach...reach, y: -0.015) }
            for z in stride(from: Float(-240), to: 240, by: 9) where !alongX.contains(where: { abs($0 - z) < half + 5 }) {
                marking.ground(x: (x - 0.09)...(x + 0.09), z: z...(z + 4), y: 0.03)
            }
            for z in alongX {
                for stripe in stride(from: -half + 0.6, to: half - 0.4, by: 1.1) {
                    marking.ground(x: (x + stripe)...(x + stripe + 0.55), z: (z - half - 3.4)...(z - half - 0.6), y: 0.03)
                    marking.ground(x: (x - half - 3.4)...(x - half - 0.6), z: (z + stripe)...(z + stripe + 0.55), y: 0.03)
                }
            }
        }
        try add(asphalt, materials.surface(.asphalt, tint: SceneColors.asphalt), castsShadow: false)
        try add(walk, materials.surface(.concrete, tint: SceneColors.paving), castsShadow: false)
        try add(marking, materials.plain(SceneColors.marking), castsShadow: false)
    }

    private func addNeighbours(house: House, plot: PlotRect) throws -> [PlotRect] {
        var areas: [PlotRect] = []
        var walls: [SIMD2<Int>: MeshWriter] = [:]
        var roofs = MeshWriter()
        func block(x: Float, z: Float, width: Float, depth: Float, floors: Int, tone: Int) {
            let height = Float(floors) * FacadeModule.height
            let ring = Int(max(abs(x), abs(z)) / 140)
            for face in MeshWriter.boxFaces(centre: Vector(x, height / 2, z), size: Vector(width, height, depth)) {
                walls[SIMD2(tone, ring), default: MeshWriter()].panel(face, 0...face.width, 0...height)
            }
            roofs.cap([
                Vector(x - width / 2, height, z + depth / 2), Vector(x + width / 2, height, z + depth / 2),
                Vector(x + width / 2, height, z - depth / 2), Vector(x - width / 2, height, z - depth / 2)
            ])
            roofs.box(centre: Vector(x, height + 0.9, z), size: Vector(min(width * 0.3, 6), 1.8, min(depth * 0.3, 4)))
            areas.append(PlotRect(x: (x - width / 2)...(x + width / 2), z: (z - depth / 2)...(z + depth / 2)))
        }
        // The same neighbour that shades southern windows in the sun calculation.
        let neighbourFloors = Int(House.neighbourHeight / House.floorHeight)
        block(x: 0, z: Float(house.neighbourNorthEdge) + 7, width: 54, depth: 14, floors: neighbourFloors, tone: 0)

        let spacing: Float = 62
        for row in -6...6 {
            for column in -6...6 {
                let x = Float(column) * spacing + (generator.next() - 0.5) * 12
                let z = Float(row) * spacing + (generator.next() - 0.5) * 12
                let width = 20 + generator.next() * 24, depth = 12 + generator.next() * 5
                let isTurned = generator.next() > 0.55
                let size = isTurned ? SIMD2(depth, width) : SIMD2(width, depth)
                let isClear = !plot.contains(SIMD2(x, z), margin: 26 + max(size.x, size.y) / 2)
                    && abs(z - Float(house.neighbourNorthEdge) - 7) > 24 + size.y / 2
                guard isClear, !Self.blocksView(x, z), generator.next() > 0.18 else { continue }
                block(x: x, z: z, width: size.x, depth: size.y, floors: 3 + Int(generator.next() * 7), tone: Int(generator.next() * 3.99))
            }
        }
        let tints = ["PlasterMilk", "PlasterSandstone", "PlasterWarmGray", "PlasterLimestone"]
        let lit = try litWindows()
        for (key, writer) in walls {
            let facade = ModelEntity(mesh: try writer.mesh(), materials: [
                try simpleFacade(tint: tints[key.x], haze: Self.haze(at: Float(key.y) * 140), lit: lit)
            ])
            facades.append(facade)
            root.addChild(facade)
        }
        try add(roofs, materials.surface(.concrete, tint: SceneColors.concrete))
        return areas
    }

    // Windows of distant houses are painted, not modelled. One tile holds four by four windows.
    private static let tile = 4

    private func drawWindows(wall: UIColor, frame: UIColor, glass: (Int) -> UIColor) -> CGImage? {
        let cell = 128
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: cell * Self.tile, height: cell * Self.tile)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            wall.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for index in 0..<Self.tile * Self.tile {
                let x = CGFloat(index % Self.tile * cell), y = CGFloat(index / Self.tile * cell)
                let window = CGRect(x: x + 33, y: y + 24, width: 62, height: 64)
                frame.setFill()
                context.fill(window.insetBy(dx: -4, dy: -4))
                glass(index).setFill()
                context.fill(window)
                frame.setFill()
                context.fill(CGRect(x: x + 68, y: y + 24, width: 4, height: 64))
                wall.mixed(with: .black, 0.12).setFill()
                context.fill(CGRect(x: x, y: y + 123, width: CGFloat(cell), height: 5))
            }
        }.cgImage
    }

    private func litWindows() throws -> TextureResource? {
        let map = drawWindows(wall: .black, frame: .black) { [2, 3, 9, 12].contains($0) ? SceneColors.lamp : .black }
        return try map.map { try TextureResource(image: $0, options: .init(semantic: .color)) }
    }

    private func simpleFacade(tint: String, haze: CGFloat, lit: TextureResource?) throws -> PhysicallyBasedMaterial {
        let wall = (Materials.all.first { $0.id == tint }.map { UIColor($0.color) } ?? .lightGray)
            .mixed(with: SceneColors.hills.mixed(with: .white, 0.3), haze)
        var material = materials.plain(.white, roughness: 1)
        let glass = SceneColors.glass.mixed(with: SceneColors.haze, 0.12 + haze)
        if let color = drawWindows(wall: wall, frame: wall.mixed(with: .white, 0.5), glass: { _ in glass }) {
            material.baseColor = .init(texture: .init(try TextureResource(image: color, options: .init(semantic: .color))))
        }
        if let map = drawWindows(wall: .init(white: 0.9, alpha: 1), frame: .init(white: 0.7, alpha: 1), glass: { _ in .init(white: 0.15, alpha: 1) }) {
            material.roughness = .init(texture: .init(try TextureResource(image: map, options: .init(semantic: .scalar))))
        }
        if let lit { material.emissiveColor = .init(texture: .init(lit)) }
        material.emissiveIntensity = 0
        material.textureCoordinateTransform = .init(scale: SIMD2(repeating: 1 / (FacadeModule.height * Float(Self.tile))))
        return material
    }

    func update(isEvening: Bool, isEconomy: Bool) {
        distant.isEnabled = !isEconomy
        for (entity, day) in ridges {
            var material = UnlitMaterial(color: isEvening ? day.mixed(with: SceneColors.night, 0.72) : day)
            material.faceCulling = .none
            entity.model?.materials = [material]
        }
        for facade in facades {
            guard var material = facade.model?.materials.first as? PhysicallyBasedMaterial else { continue }
            let intensity: Float = isEvening ? 0.5 : 0
            guard material.emissiveIntensity != intensity else { continue }
            material.emissiveIntensity = intensity
            facade.model?.materials = [material]
        }
    }

    private func addTrees(plot: PlotRect, southRoad: Float, eastRoad: Float, blocks: [PlotRect]) throws {
        var places: [(position: Vector, size: Float)] = []
        func plant(_ x: Float, _ z: Float, _ size: Float) {
            places.append((Vector(x, 0, z), size * (0.8 + generator.next() * 0.45)))
        }
        let offset = Self.roadWidth / 2 + Self.walkWidth + 1.4
        for position in stride(from: Float(-170), to: 170, by: 9.5) {
            if abs(position - eastRoad) > 10 {
                plant(position, southRoad + offset, 1)
                if !plot.contains(SIMD2(position, plot.z.upperBound - 1), margin: 2) { plant(position, southRoad - offset, 0.8) }
            }
            if abs(position - southRoad) > 10 { plant(eastRoad + offset, position, 1) }
        }
        for _ in 0..<520 {
            let point = SIMD2((generator.next() - 0.5) * 560, (generator.next() - 0.5) * 560)
            let isOnRoad = abs(point.y - southRoad) < 9 || abs(point.x - eastRoad) < 9
                || abs(point.y - plot.z.lowerBound + 12) < 9 || abs(point.x - plot.x.lowerBound + 12) < 9
            guard !isOnRoad, !Self.blocksView(point.x, point.y), !plot.contains(point, margin: 1), !blocks.contains(where: { $0.contains(point, margin: 4) }) else { continue }
            plant(point.x, point.y, 1.05)
        }
        for variant in 0..<3 {
            var trunk = MeshWriter(), crown = MeshWriter()
            TreeModule(variant: variant).build(trunk: &trunk, crown: &crown)
            let mine = places.enumerated().filter { $0.offset % 3 == variant }
            func matrices(isNear: Bool) -> [float4x4] {
                mine.filter { (length($0.element.position) < 120) == isNear }.map { item in
                    Transform(
                        scale: Vector(repeating: item.element.size * 1.05),
                        rotation: simd_quatf(angle: Float(item.offset) * 1.7, axis: Vector(0, 1, 0)), translation: item.element.position
                    ).matrix
                }
            }
            let bark = materials.surface(.wood, tint: SceneColors.trunk)
            let leaves = materials.surface(.leaves, tint: SceneColors.leaves.mixed(with: SceneColors.leavesLight, CGFloat(variant) * 0.5))
            for isNear in [true, false] {
                try addInstances(trunk, bark, matrices(isNear: isNear), to: isNear ? root : distant)
                try addInstances(crown, leaves, matrices(isNear: isNear), to: isNear ? root : distant)
            }
        }
    }

    private func addInstances(_ writer: MeshWriter, _ material: any RealityKit.Material, _ transforms: [float4x4], to parent: Entity? = nil) throws {
        guard let copies = try Copies(writer, material: material, at: transforms) else { return }
        (parent ?? root).addChild(copies.entity)
    }

    private func addCars(southRoad: Float, eastRoad: Float, halfX: Float) throws {
        var body = MeshWriter(), cabin = MeshWriter(), wheels = MeshWriter()
        body.box(centre: Vector(0, 0.62, 0), size: Vector(4.3, 0.62, 1.78))
        body.box(centre: Vector(-0.2, 1.38, 0), size: Vector(2.1, 0.06, 1.5))
        cabin.box(centre: Vector(-0.2, 1.13, 0), size: Vector(2.3, 0.46, 1.6))
        for x in [Float(-1.35), 1.35] {
            wheels.box(centre: Vector(x, 0.32, 0), size: Vector(0.62, 0.62, 1.84))
        }
        let quarter = simd_quatf(angle: .pi / 2, axis: Vector(0, 1, 0)), straight = simd_quatf(angle: 0, axis: Vector(0, 1, 0))
        var places: [Transform] = []
        for index in 0..<16 {
            let along = Float(index) * 23 - 170 + generator.next() * 9
            let lane: Float = index % 2 == 0 ? 2.2 : -2.2
            places.append(Transform(rotation: straight, translation: Vector(along, 0, southRoad + lane)))
            if index % 2 == 0 { places.append(Transform(rotation: quarter, translation: Vector(eastRoad + lane, 0, along))) }
        }
        let paints = ["PlasterMilk", "MetalSteel", "BrickDarkClinker", "MetalGraphite"]
        for (index, paint) in paints.enumerated() {
            let mine = places.enumerated().filter { $0.offset % paints.count == index }.map(\.element.matrix)
            let color = Materials.all.first { $0.id == paint }.map { UIColor($0.color) } ?? .gray
            try addInstances(body, materials.plain(color, roughness: 0.3, metallic: 0.2), mine)
        }
        try addInstances(cabin, materials.glass(tint: SceneColors.glass), places.map(\.matrix))
        try addInstances(wheels, materials.plain(SceneColors.asphalt.mixed(with: .black, 0.6)), places.map(\.matrix))
    }

    private func addHills() throws {
        for (layer, radius) in [Float(1_000), 1_250].enumerated() {
            var hills = MeshWriter()
            let steps = 160
            func top(_ index: Int) -> Vector {
                let angle = Float(index % steps) / Float(steps) * 2 * .pi
                let wave = 0.5 + 0.22 * sin(angle * 5 + Float(layer)) + 0.16 * sin(angle * 13 + 2) + 0.09 * sin(angle * 31) + 0.05 * sin(angle * 67)
                let northern = 0.55 + 0.45 * cos(angle)
                let height = (60 + Float(layer) * 90) * wave * (0.35 + northern)
                return Vector(sin(angle) * radius, height, -cos(angle) * radius)
            }
            for index in 0..<steps {
                let a = top(index), b = top(index + 1)
                hills.quad(Vector(a.x, -20, a.z), Vector(b.x, -20, b.z), b, a)
            }
            let ridge = ModelEntity(mesh: try hills.mesh(), materials: [])
            ridge.components.set(DynamicLightShadowComponent(castsShadow: false))
            ridges.append((ridge, SceneColors.hills.mixed(with: SceneColors.skyTop, 0.25 + 0.4 * CGFloat(layer))))
            root.addChild(ridge)
        }
    }
}
