import BinoCore
import simd

enum FurnitureSurface: CaseIterable { case fabric, accent, linen, wood, white, metal, dark, leaf, screen, lamp, green, pot, front, stone, rug, glass, mirror }

// Simple bevelled shapes. The back is at negative z, the floor at zero.
struct FurnitureModel {
    private(set) var meshes: [FurnitureSurface: MeshWriter] = [:]
    private let width: Float
    private let depth: Float
    private let height: Float

    init(_ kind: FurnitureKind) {
        (width, depth, height) = (Float(kind.size.width), Float(kind.size.depth), Float(kind.size.height))
        if !load(kind) { build(kind) }
    }

    private mutating func load(_ kind: FurnitureKind) -> Bool {
        let names: [FurnitureKind: String] = [.sofa: "sofa", .armchair: "armchair", .chair: "chair", .doubleBed: "bed", .plant: "plant"]
        guard let name = names[kind] else { return false }
        let titles: [String: FurnitureSurface] = ["fabric": .fabric, "accent": .accent, "linen": .linen, "wood": .wood, "white": .white, "dark": .dark, "green": .green, "pot": .pot]
        for (title, mesh) in ModelFile.parts(name) { if let surface = titles[title] { meshes[surface] = mesh } }
        return !meshes.isEmpty
    }

    private mutating func box(_ surface: FurnitureSurface, _ x: Float, _ y: Float, _ z: Float, _ size: Vector, bevel: Float = 0.015) {
        if bevel >= 0.03, [.fabric, .accent, .linen, .white].contains(surface) {
            let puff = surface == .white ? 0 : size.min() * 0.09
            return meshes[surface, default: MeshWriter()].cushion(centre: Vector(x, y, z), size: size, radius: bevel, puff: puff)
        }
        meshes[surface, default: MeshWriter()].soft(centre: Vector(x, y, z), size: size, bevel: bevel)
    }

    private mutating func rod(_ surface: FurnitureSurface, _ x: Float, _ y: Float, _ z: Float, radius: Float, height: Float, top: Float? = nil, sides: Int = 14) {
        meshes[surface, default: MeshWriter()].cylinder(base: Vector(x, y, z), radius: radius, top: top, height: height, sides: sides)
    }

    private mutating func legs(_ surface: FurnitureSurface, height: Float, inset: Float = 0.06, thickness: Float = 0.04) {
        for x in [-width / 2 + inset, width / 2 - inset] {
            for z in [-depth / 2 + inset, depth / 2 - inset] { box(surface, x, height / 2, z, Vector(thickness, height, thickness), bevel: 0.006) }
        }
    }

    // Cabinet with a row of fronts, split by thin gaps.
    private mutating func fronts(_ surface: FurnitureSurface, columns: Int, rows: Int, from low: Float, to high: Float) {
        let w = width / Float(columns), h = (high - low) / Float(rows)
        for column in 0..<columns {
            for row in 0..<rows {
                let x = -width / 2 + (Float(column) + 0.5) * w, y = low + (Float(row) + 0.5) * h
                box(surface, x, y, depth / 2 - 0.01, Vector(w - 0.008, h - 0.008, 0.02), bevel: 0.004)
                let side: Float = column % 2 == 0 ? 1 : -1
                if columns > 1, rows == 1 {
                    box(.metal, x + side * (w / 2 - 0.05), min(y, 1.05), depth / 2 + 0.012, Vector(0.012, 0.18, 0.012), bevel: 0.003)
                } else {
                    box(.metal, x, y + h / 2 - 0.05, depth / 2 + 0.012, Vector(0.14, 0.012, 0.012), bevel: 0.003)
                }
            }
        }
    }

    private mutating func build(_ kind: FurnitureKind) {
        let (w, d, h) = (width, depth, height)
        switch kind {
        case .sofa: sofa(width: w, offset: 0)
        case .cornerSofa:
            sofa(width: w, offset: -d / 2 + 0.45)
            box(.fabric, w / 2 - 0.45, 0.27, 0.42, Vector(0.88, 0.3, d - 0.9), bevel: 0.04)
            box(.fabric, w / 2 - 0.45, 0.47, 0.42, Vector(0.84, 0.13, d - 0.92), bevel: 0.05)
        case .armchair:
            box(.accent, 0, 0.3, 0.02, Vector(w - 0.26, 0.26, d - 0.18), bevel: 0.05)
            box(.accent, 0, 0.6, -d / 2 + 0.12, Vector(w - 0.1, 0.5, 0.2), bevel: 0.07)
            for x in [-w / 2 + 0.08, w / 2 - 0.08] { box(.accent, x, 0.38, 0, Vector(0.15, 0.42, d - 0.06), bevel: 0.05) }
            legs(.wood, height: 0.17)
        case .coffeeTable:
            box(.wood, 0, h - 0.02, 0, Vector(w, 0.04, d))
            box(.wood, 0, 0.14, 0, Vector(w - 0.14, 0.02, d - 0.12))
            legs(.dark, height: h - 0.04)
            box(.linen, -w * 0.18, h + 0.012, 0.03, Vector(0.26, 0.024, 0.19), bevel: 0.004)
            box(.accent, -w * 0.17, h + 0.034, 0.035, Vector(0.22, 0.02, 0.16), bevel: 0.004)
            rod(.white, w * 0.22, h, -0.02, radius: 0.05, height: 0.17, top: 0.035, sides: 18)
            TreeModule.cover(centre: Vector(w * 0.22, h + 0.27, -0.02), radius: Vector(0.08, 0.1, 0.08), middle: Vector(w * 0.22, h, -0.02), count: 8, size: 0.15, seed: 9, into: &meshes[.leaf, default: MeshWriter()])
        case .tvStand:
            box(.wood, 0, 0.27, 0, Vector(w, 0.34, d))
            for x in [-w / 3, 0, w / 3] { box(.white, x, 0.27, d / 2, Vector(w / 3 - 0.02, 0.29, 0.02), bevel: 0.005) }
            box(.dark, 0, 0.88, -d / 2 + 0.055, Vector(w * 0.86, 0.79, 0.03), bevel: 0.006)
            box(.screen, 0, 0.88, -d / 2 + 0.072, Vector(w * 0.86 - 0.02, 0.77, 0.004), bevel: 0.001)
            box(.dark, 0, 0.47, -d / 2 + 0.08, Vector(0.3, 0.06, 0.14))
        case .bookcase:
            for x in [-w / 2 + 0.015, w / 2 - 0.015] { box(.wood, x, h / 2, 0, Vector(0.03, h, d), bevel: 0.004) }
            box(.wood, 0, h / 2, -d / 2 + 0.01, Vector(w, h, 0.02), bevel: 0.004)
            for shelf in 0...5 {
                let y = 0.03 + Float(shelf) / 5 * (h - 0.06)
                box(.wood, 0, y, 0, Vector(w - 0.04, 0.025, d), bevel: 0.004)
                guard shelf < 5 else { continue }
                var x = -w / 2 + 0.06, index = shelf * 3
                while x < w / 2 - 0.12 - Float(shelf % 3) * 0.16 {
                    let thick = 0.025 + Float(index % 4) * 0.008, tall = 0.2 + Float((index * 5) % 4) * 0.025
                    box([.linen, .accent, .fabric, .dark][index % 4], x + thick / 2, y + 0.013 + tall / 2, -0.02, Vector(thick - 0.003, tall, 0.19), bevel: 0.003)
                    x += thick
                    index += 1
                }
            }
        case .rug:
            box(.rug, 0, 0.009, 0, Vector(w, 0.018, d), bevel: 0.007)
            for x in stride(from: -d / 2 + 0.02, through: d / 2 - 0.02, by: 0.032) {
                for side in [Float(-1), 1] { box(.linen, side * (w / 2 + 0.03), 0.004, x, Vector(0.06, 0.006, 0.01), bevel: 0.002) }
            }
        case .floorLamp:
            rod(.dark, 0, 0, 0, radius: 0.14, height: 0.025, sides: 24)
            rod(.dark, 0, 0.02, 0, radius: 0.012, height: 1.3)
            rod(.lamp, 0, 1.28, 0, radius: 0.2, height: 0.3, top: 0.15, sides: 24)
        case .plant:
            rod(.linen, 0, 0, 0, radius: 0.13, height: 0.32, top: 0.17, sides: 20)
            rod(.wood, 0, 0.3, 0, radius: 0.015, height: 0.4)
            for (index, spot) in [Vector(0, 1.02, 0), Vector(0.12, 0.8, 0.06), Vector(-0.11, 0.76, 0.05), Vector(0.02, 0.7, -0.13)].enumerated() {
                TreeModule.cover(centre: spot, radius: Vector(0.14, 0.2, 0.14), middle: Vector(0, 0.7, 0), count: 14, size: 0.3, seed: index + 40, into: &meshes[.leaf, default: MeshWriter()])
            }
        case .doubleBed, .singleBed: bed(pillows: kind == .doubleBed ? 2 : 1)
        case .crib:
            box(.white, 0, 0.32, 0, Vector(w - 0.06, 0.1, d - 0.06), bevel: 0.03)
            for x in [-w / 2 + 0.02, w / 2 - 0.02] {
                for y in [Float(0.2), h - 0.03] { box(.wood, x, y, 0, Vector(0.035, 0.04, d)) }
                for step in 0..<11 { box(.wood, x, h / 2 + 0.08, (Float(step) / 10 - 0.5) * (d - 0.1), Vector(0.018, h - 0.25, 0.018), bevel: 0.004) }
            }
            for z in [-d / 2 + 0.02, d / 2 - 0.02] { box(.wood, 0, h / 2 + 0.08, z, Vector(w, h - 0.18, 0.03)) }
            legs(.wood, height: 0.4, inset: 0.03)
        case .nightstand:
            box(.wood, 0, h / 2 + 0.06, 0, Vector(w, h - 0.12, d - 0.02))
            for y in [Float(0.21), 0.38] { box(.wood, 0, y, d / 2 - 0.01, Vector(w - 0.012, 0.16, 0.018), bevel: 0.003) }
            legs(.dark, height: 0.12)
            rod(.pot, 0.05, h, -0.03, radius: 0.055, height: 0.13, top: 0.035, sides: 22)
            rod(.metal, 0.05, h + 0.13, -0.03, radius: 0.007, height: 0.08)
            rod(.lamp, 0.05, h + 0.2, -0.03, radius: 0.13, height: 0.17, top: 0.1, sides: 28)
            box(.accent, -0.12, h + 0.011, 0.07, Vector(0.13, 0.02, 0.18), bevel: 0.003)
        case .wardrobe:
            box(.front, 0, h / 2, -0.01, Vector(w, h, d - 0.02))
            box(.dark, 0, 0.03, 0.01, Vector(w - 0.02, 0.06, d - 0.06), bevel: 0.004)
            for index in 0..<3 {
                let x = (Float(index) - 1) * w / 3
                box(index == 1 ? .wood : .front, x, h / 2 + 0.03, d / 2 - 0.01, Vector(w / 3 - 0.006, h - 0.09, 0.02), bevel: 0.003)
            }
            for x in [-w / 6, w / 6] { box(.metal, x, 1.1, d / 2 + 0.004, Vector(0.014, 1.5, 0.012), bevel: 0.003) }
        case .dresser:
            box(.wood, 0, h / 2 + 0.05, 0, Vector(w, h - 0.1, d - 0.02))
            for column in [Float(-0.25), 0.25] { for row in 0..<3 {
                box(.wood, column * w, 0.23 + Float(row) * 0.24, d / 2 - 0.01, Vector(w / 2 - 0.01, 0.232, 0.018), bevel: 0.003)
            } }
            legs(.dark, height: 0.1)
            rod(.pot, w * 0.3, h, 0, radius: 0.06, height: 0.2, top: 0.03, sides: 22)
            for index in 0..<5 { rod(.wood, w * 0.3 + Float(index - 2) * 0.012, h + 0.18, Float(index % 2) * 0.012, radius: 0.0025, height: 0.3 + Float(index % 3) * 0.05, sides: 5) }
            for (index, thick) in [Float(0.03), 0.024, 0.02].enumerated() {
                box([.linen, .accent, .white][index], -w * 0.28, h + 0.015 + Float(index) * 0.027, 0, Vector(0.24 - Float(index) * 0.02, thick, 0.17), bevel: 0.003)
            }
        case .desk:
            box(.wood, 0, h - 0.015, 0, Vector(w, 0.03, d))
            legs(.dark, height: h - 0.03, inset: 0.04)
            box(.screen, 0, h + 0.24, -d / 2 + 0.14, Vector(0.56, 0.33, 0.02), bevel: 0.006)
            box(.dark, 0, h + 0.04, -d / 2 + 0.15, Vector(0.05, 0.1, 0.03))
            box(.white, 0, h + 0.006, 0.06, Vector(0.42, 0.012, 0.13), bevel: 0.004)
        case .officeChair:
            for turn in 0..<5 {
                let angle = Float(turn) / 5 * 2 * .pi
                rod(.dark, sin(angle) * 0.24, 0, cos(angle) * 0.24, radius: 0.03, height: 0.06)
                box(.dark, sin(angle) * 0.12, 0.08, cos(angle) * 0.12, Vector(0.04 + 0.2 * abs(sin(angle)), 0.03, 0.04 + 0.2 * abs(cos(angle))))
            }
            rod(.metal, 0, 0.08, 0, radius: 0.025, height: 0.34)
            box(.fabric, 0, 0.46, 0.02, Vector(0.48, 0.09, 0.46), bevel: 0.04)
            box(.fabric, 0, 0.74, -0.22, Vector(0.44, 0.42, 0.07), bevel: 0.03)
        case .kitchenRun: kitchenRun()
        case .kitchenIsland:
            island()
        case .fridge:
            box(.metal, 0, h / 2, -0.02, Vector(w, h, d - 0.04), bevel: 0.02)
            for (y, tall) in [(Float(0.38), Float(0.68)), (1.31, 1.14)] {
                box(.metal, 0, y, d / 2 - 0.03, Vector(w - 0.01, tall, 0.05), bevel: 0.015)
                box(.dark, -w / 2 + 0.06, y, d / 2 + 0.01, Vector(0.02, tall * 0.5, 0.02), bevel: 0.006)
            }
        case .stove:
            box(.white, 0, h / 2 - 0.01, 0, Vector(w, h - 0.02, d))
            box(.screen, 0, h, 0, Vector(w, 0.012, d), bevel: 0.004)
            box(.screen, 0, 0.42, d / 2, Vector(w - 0.1, 0.4, 0.02), bevel: 0.006)
            box(.metal, 0, 0.68, d / 2 + 0.03, Vector(w - 0.16, 0.02, 0.02), bevel: 0.006)
        case .diningTable:
            box(.wood, 0, h - 0.02, 0, Vector(w, 0.04, d))
            legs(.wood, height: h - 0.04, thickness: 0.06)
        case .roundTable:
            rod(.wood, 0, h - 0.035, 0, radius: w / 2, height: 0.035, sides: 36)
            rod(.dark, 0, 0.02, 0, radius: 0.035, height: h - 0.05)
            rod(.dark, 0, 0, 0, radius: 0.26, height: 0.025, sides: 28)
        case .chair:
            box(.fabric, 0, 0.45, 0.01, Vector(w - 0.02, 0.06, d - 0.06), bevel: 0.025)
            box(.fabric, 0, 0.7, -d / 2 + 0.04, Vector(w - 0.04, 0.3, 0.05), bevel: 0.022)
            legs(.wood, height: 0.43, inset: 0.045, thickness: 0.032)
            for x in [-w / 2 + 0.06, w / 2 - 0.06] { box(.wood, x, 0.55, -d / 2 + 0.03, Vector(0.03, 0.3, 0.03), bevel: 0.006) }
        case .barStool:
            box(.fabric, 0, h - 0.09, 0.02, Vector(w - 0.02, 0.09, w - 0.04), bevel: 0.042)
            box(.fabric, 0, h + 0.09, -d / 2 + 0.045, Vector(w - 0.04, 0.24, 0.05), bevel: 0.024)
            legs(.dark, height: h - 0.12, inset: 0.055, thickness: 0.018)
            for x in [-w / 2 + 0.055, w / 2 - 0.055] { box(.dark, x, 0.24, 0, Vector(0.014, 0.014, d - 0.12), bevel: 0.004) }
            for z in [-d / 2 + 0.055, d / 2 - 0.055] { box(.dark, 0, 0.24, z, Vector(w - 0.12, 0.014, 0.014), bevel: 0.004) }
        case .bathtub:
            box(.white, 0, h / 2, d / 2 - 0.02, Vector(w, h, 0.04), bevel: 0.012)
            box(.white, 0, h / 2, -d / 2 + 0.02, Vector(w, h, 0.04), bevel: 0.012)
            for x in [-w / 2 + 0.03, w / 2 - 0.03] { box(.white, x, h / 2, 0, Vector(0.06, h, d), bevel: 0.012) }
            for z in [-d / 2 + 0.04, d / 2 - 0.04] { box(.white, 0, h - 0.015, z, Vector(w, 0.03, 0.08), bevel: 0.012) }
            box(.white, 0, 0.16, 0, Vector(w - 0.1, 0.08, d - 0.06), bevel: 0.03)
            box(.metal, -w / 2 + 0.12, 1.05, -d / 2 + 0.02, Vector(0.2, 0.05, 0.03), bevel: 0.01)
            rod(.metal, -w / 2 + 0.12, 1.05, -d / 2 + 0.05, radius: 0.009, height: 1.05)
            rod(.metal, -w / 2 + 0.12, 2.08, -d / 2 + 0.2, radius: 0.11, height: 0.014, sides: 24)
            box(.metal, -w / 2 + 0.12, 2.1, -d / 2 + 0.12, Vector(0.018, 0.018, 0.16), bevel: 0.004)
            box(.linen, w / 2 - 0.32, h - 0.05, d / 2 - 0.01, Vector(0.34, 0.34, 0.05), bevel: 0.022)
        case .shower:
            box(.white, 0, 0.025, 0, Vector(w, 0.05, d), bevel: 0.01)
            box(.dark, 0, 0.052, -d / 2 + 0.1, Vector(w - 0.2, 0.004, 0.05), bevel: 0.001)
            box(.glass, 0.18, 1.03, d / 2 - 0.02, Vector(w - 0.36, 1.95, 0.008), bevel: 0.001)
            box(.dark, 0, 2.02, d / 2 - 0.02, Vector(w, 0.025, 0.025), bevel: 0.004)
            box(.dark, -w / 2 + 0.36, 1.03, d / 2 - 0.02, Vector(0.018, 1.95, 0.018), bevel: 0.004)
            rod(.dark, 0, 1, -d / 2 + 0.05, radius: 0.01, height: 1.1)
            rod(.dark, 0, 2.08, -d / 2 + 0.24, radius: 0.13, height: 0.014, sides: 28)
            box(.dark, 0, 2.1, -d / 2 + 0.14, Vector(0.018, 0.018, 0.2), bevel: 0.004)
            box(.dark, 0, 1.05, -d / 2 + 0.03, Vector(0.22, 0.05, 0.04), bevel: 0.01)
        case .toilet:
            // Hung on a boxed-in frame.
            box(.stone, 0, 0.58, -d / 2 + 0.07, Vector(w + 0.1, 1.16, 0.14), bevel: 0.004)
            box(.metal, 0, 0.98, -d / 2 + 0.145, Vector(0.22, 0.14, 0.012), bevel: 0.004)
            box(.white, 0, 0.29, 0.06, Vector(w - 0.05, 0.26, d - 0.24), bevel: 0.11)
            box(.white, 0, 0.425, 0.06, Vector(w - 0.03, 0.035, d - 0.22), bevel: 0.016)
        case .sink:
            box(.wood, 0, 0.55, 0, Vector(w, 0.42, d - 0.02), bevel: 0.004)
            box(.dark, 0, 0.555, d / 2 - 0.004, Vector(w - 0.01, 0.006, 0.012), bevel: 0.001)
            box(.stone, 0, 0.775, 0, Vector(w, 0.03, d), bevel: 0.004)
            rod(.white, 0, 0.79, 0.02, radius: 0.14, height: 0.11, top: 0.19, sides: 36)
            rod(.pot, 0, 0.9, 0.02, radius: 0.165, height: 0.002, sides: 36)
            rod(.metal, 0, 0.902, 0.02, radius: 0.022, height: 0.002, sides: 20)
            rod(.metal, 0, 0.79, -d / 2 + 0.06, radius: 0.012, height: 0.28)
            box(.metal, 0, 1.065, -d / 2 + 0.13, Vector(0.02, 0.02, 0.15), bevel: 0.006)
            box(.lamp, 0, 1.55, -d / 2 + 0.012, Vector(w - 0.02, 0.84, 0.012), bevel: 0.004)
            box(.mirror, 0, 1.55, -d / 2 + 0.024, Vector(w - 0.06, 0.8, 0.012), bevel: 0.004)
            rod(.pot, w * 0.38, 0.79, -0.1, radius: 0.025, height: 0.13, sides: 16)
        case .washer:
            box(.white, 0, h / 2, 0, Vector(w, h, d), bevel: 0.02)
            for index in 0..<20 {
                let angle = Float(index) / 20 * 2 * .pi
                box(.metal, sin(angle) * 0.17, 0.42 + cos(angle) * 0.17, d / 2 + 0.01, Vector(0.06, 0.06, 0.025), bevel: 0.01)
            }
            box(.screen, 0, 0.42, d / 2 + 0.005, Vector(0.24, 0.24, 0.02), bevel: 0.008)
            box(.dark, 0.14, h - 0.08, d / 2 + 0.003, Vector(0.2, 0.05, 0.01), bevel: 0.004)
        case .shoeRack:
            for y in [Float(0.12), 0.3, h - 0.02] { box(.wood, 0, y, 0, Vector(w, 0.025, d)) }
            legs(.dark, height: h - 0.03, inset: 0.02, thickness: 0.025)
            for (index, x) in [Float(-0.26), -0.12, 0.1, 0.24].enumerated() {
                box(index < 2 ? .dark : .accent, x, 0.18, 0.02, Vector(0.09, 0.09, 0.26), bevel: 0.03)
            }
        case .coatRack:
            // Slatted panel with hooks, a shelf, a hat and a scarf.
            box(.dark, 0, h / 2 + 0.05, -d / 2 + 0.008, Vector(w, h - 0.1, 0.014), bevel: 0.002)
            for x in stride(from: -w / 2 + 0.02, through: w / 2 - 0.02, by: 0.055) { box(.wood, x, h / 2 + 0.05, -d / 2 + 0.03, Vector(0.034, h - 0.1, 0.028), bevel: 0.004) }
            box(.wood, 0, h - 0.02, -0.02, Vector(w, 0.03, d - 0.04), bevel: 0.004)
            box(.lamp, 0, h - 0.04, -d / 2 + 0.07, Vector(w - 0.06, 0.008, 0.016), bevel: 0.002)
            for index in 0..<5 { box(.metal, (Float(index) / 4 - 0.5) * (w - 0.2), 1.6, -d / 2 + 0.07, Vector(0.016, 0.03, 0.07), bevel: 0.005) }
            rod(.accent, -0.22, h - 0.005, -0.02, radius: 0.15, height: 0.012, sides: 32)
            rod(.accent, -0.22, h, -0.02, radius: 0.095, height: 0.1, top: 0.085, sides: 28)
            for (index, x) in [Float(0.165), 0.245].enumerated() { box(.linen, x, 1.22 - Float(index) * 0.07, -d / 2 + 0.085, Vector(0.085, 0.8, 0.022), bevel: 0.01) }
            box(.fabric, -0.18, 1.32, -d / 2 + 0.09, Vector(0.3, 0.34, 0.07), bevel: 0.03)
            for x in [Float(-0.25), -0.11] { box(.fabric, x, 1.53, -d / 2 + 0.09, Vector(0.014, 0.12, 0.012), bevel: 0.004) }
        }
    }

    private mutating func sofa(width w: Float, offset z: Float) {
        box(.fabric, 0, 0.27, z + 0.03, Vector(w - 0.1, 0.28, 0.8), bevel: 0.04)
        box(.fabric, 0, 0.58, z - 0.34, Vector(w - 0.06, 0.44, 0.2), bevel: 0.07)
        for x in [-w / 2 + 0.1, w / 2 - 0.1] { box(.fabric, x, 0.36, z, Vector(0.19, 0.46, 0.88), bevel: 0.06) }
        let seat = (w - 0.42) / 2
        for side in [Float(-1), 1] {
            box(.fabric, side * seat / 2, 0.47, z + 0.09, Vector(seat - 0.01, 0.15, 0.64), bevel: 0.05)
            box(.fabric, side * seat / 2, 0.66, z - 0.2, Vector(seat - 0.03, 0.34, 0.16), bevel: 0.07)
        }
        box(.accent, -w / 2 + 0.42, 0.67, z - 0.06, Vector(0.38, 0.36, 0.12), bevel: 0.055)
        for x in [-w / 2 + 0.12, w / 2 - 0.12] {
            for leg in [z - 0.34, z + 0.34] { box(.wood, x, 0.065, leg, Vector(0.04, 0.13, 0.04), bevel: 0.006) }
        }
    }

    private mutating func bed(pillows: Int) {
        let (w, d) = (width, depth)
        box(.wood, 0, 0.2, 0.03, Vector(w, 0.22, d - 0.06), bevel: 0.02)
        box(.fabric, 0, 0.5, -d / 2 + 0.05, Vector(w, 0.98, 0.09), bevel: 0.035)
        box(.white, 0, 0.4, 0.04, Vector(w - 0.06, 0.22, d - 0.12), bevel: 0.05)
        box(.linen, 0, 0.47, 0.28, Vector(w + 0.02, 0.16, d - 0.62), bevel: 0.06)
        box(.accent, 0, 0.53, d / 2 - 0.42, Vector(w + 0.03, 0.07, 0.5), bevel: 0.03)
        for index in 0..<pillows {
            let x = pillows == 1 ? 0 : (Float(index) - 0.5) * w * 0.48
            box(.white, x, 0.57, -d / 2 + 0.33, Vector(min(w * 0.44, 0.66), 0.15, 0.42), bevel: 0.07)
        }
        for x in [-w / 2 + 0.08, w / 2 - 0.08] { for z in [-d / 2 + 0.1, d / 2 - 0.1] { box(.dark, x, 0.05, z, Vector(0.05, 0.1, 0.05), bevel: 0.006) } }
    }

    // Wall units without handles: a tall block with fridge and ovens, a worktop with sink and hob, lit from above.
    private mutating func kitchenRun() {
        let (w, d) = (width, depth), left = -w / 2, tall: Float = 1.2, step = (w - tall) / 2, top: Float = 2.3
        box(.dark, 0, 0.05, -0.03, Vector(w, 0.1, d - 0.08), bevel: 0.004)
        box(.front, left + tall / 2, top / 2 + 0.05, -0.012, Vector(tall, top - 0.1, d - 0.03), bevel: 0.004)
        for (y, high) in [(Float(0.46), Float(0.71)), (1.56, 1.47)] { box(.front, left + 0.3, y, d / 2 - 0.012, Vector(0.594, high, 0.02), bevel: 0.003) }
        // Oven, microwave and drawers.
        box(.front, left + 0.9, 0.33, d / 2 - 0.012, Vector(0.594, 0.45, 0.02), bevel: 0.003)
        box(.front, left + 0.9, 1.95, d / 2 - 0.012, Vector(0.594, 0.69, 0.02), bevel: 0.003)
        for (y, high) in [(Float(0.86), Float(0.59)), (1.375, 0.43)] {
            box(.screen, left + 0.9, y, d / 2 - 0.008, Vector(0.594, high, 0.026), bevel: 0.004)
            box(.metal, left + 0.9, y + high / 2 - 0.07, d / 2 + 0.026, Vector(0.46, 0.014, 0.014), bevel: 0.005)
        }
        let middle = left + tall + step
        box(.front, middle, 0.47, -0.03, Vector(w - tall, 0.76, d - 0.07), bevel: 0.004)
        for index in 0..<2 {
            let x = left + tall + (Float(index) + 0.5) * step
            for (y, high) in [(Float(0.29), Float(0.37)), (0.655, 0.35)] { box(.front, x, y, d / 2 - 0.02, Vector(step - 0.006, high, 0.02), bevel: 0.003) }
            box(.wood, x, 1.93, -d / 2 + 0.345, Vector(step - 0.006, 0.73, 0.02), bevel: 0.003)
        }
        box(.wood, middle, 1.93, -d / 2 + 0.17, Vector(w - tall, 0.74, 0.33), bevel: 0.004)
        box(.lamp, middle, 1.552, -d / 2 + 0.3, Vector(w - tall - 0.06, 0.01, 0.02), bevel: 0.002)
        box(.stone, middle, 0.885, 0.004, Vector(w - tall, 0.03, d), bevel: 0.005)
        box(.stone, middle, 1.22, -d / 2 + 0.012, Vector(w - tall, 0.65, 0.02), bevel: 0.002)
        box(.screen, middle + step / 2, 0.902, 0.02, Vector(0.54, 0.008, 0.46), bevel: 0.003)
        box(.dark, middle - step / 2, 0.9, 0.03, Vector(0.44, 0.006, 0.36), bevel: 0.002)
        rod(.metal, middle - step / 2, 0.9, -0.2, radius: 0.013, height: 0.3)
        box(.metal, middle - step / 2, 1.195, -0.11, Vector(0.022, 0.022, 0.2), bevel: 0.008)
        // A board, oil and a bowl.
        box(.wood, middle - 0.08, 1.07, -d / 2 + 0.05, Vector(0.26, 0.36, 0.018), bevel: 0.008)
        rod(.dark, middle + 0.1, 0.9, -0.2, radius: 0.028, height: 0.2, top: 0.012, sides: 14)
        rod(.pot, middle + 0.19, 0.9, -0.2, radius: 0.035, height: 0.12, sides: 16)
    }

    // Stone waterfall on both ends, wood inside, two lamps above.
    private mutating func island() {
        let (w, d, h) = (width, depth, height)
        box(.stone, 0, h - 0.02, 0, Vector(w, 0.04, d), bevel: 0.005)
        for x in [-w / 2 + 0.02, w / 2 - 0.02] { box(.stone, x, (h - 0.04) / 2, 0, Vector(0.04, h - 0.04, d), bevel: 0.005) }
        box(.wood, 0, 0.47, -0.12, Vector(w - 0.08, 0.78, d - 0.26), bevel: 0.003)
        box(.dark, 0, 0.04, -0.12, Vector(w - 0.1, 0.08, d - 0.32), bevel: 0.003)
        for x in stride(from: -w / 2 + 0.06, through: w / 2 - 0.08, by: 0.045) { box(.wood, x, 0.47, d / 2 - 0.235, Vector(0.026, 0.78, 0.02), bevel: 0.004) }
        for x in [-w * 0.24, w * 0.24] {
            rod(.dark, x, 1.86, 0, radius: 0.004, height: 0.84, sides: 6)
            rod(.dark, x, 1.68, 0, radius: 0.1, height: 0.2, top: 0.03, sides: 32)
            rod(.lamp, x, 1.674, 0, radius: 0.088, height: 0.01, sides: 28)
        }
        rod(.pot, w * 0.22, h, -0.06, radius: 0.07, height: 0.06, top: 0.14, sides: 28)
        for index in 0..<5 {
            let angle = Float(index) * 1.257
meshes[.green, default: MeshWriter()].cushion(centre: Vector(w * 0.22 + sin(angle) * 0.055, h + 0.085, -0.06 + cos(angle) * 0.055), size: Vector(repeating: 0.07), radius: 0.034, puff: 0)
        }
    }
}
