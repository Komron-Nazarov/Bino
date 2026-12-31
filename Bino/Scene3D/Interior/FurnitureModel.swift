import BinoCore
import simd

enum FurnitureSurface: CaseIterable { case fabric, accent, linen, wood, white, metal, dark, leaf, screen, lamp }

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
        let names: [FurnitureKind: String] = [.sofa: "sofa", .armchair: "armchair", .chair: "chair"]
        guard let name = names[kind] else { return false }
        let titles: [String: FurnitureSurface] = ["fabric": .fabric, "accent": .accent, "linen": .linen, "wood": .wood]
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
            box(.screen, 0, 0.88, -d / 2 + 0.06, Vector(w * 0.82, 0.74, 0.035), bevel: 0.01)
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
            box(.linen, 0, 0.008, 0, Vector(w, 0.016, d), bevel: 0.006)
            box(.fabric, 0, 0.012, 0, Vector(w - 0.24, 0.016, d - 0.24), bevel: 0.004)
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
            fronts(.wood, columns: 1, rows: 2, from: 0.13, to: h - 0.02)
            legs(.dark, height: 0.12)
        case .wardrobe:
            box(.white, 0, h / 2, -0.01, Vector(w, h, d - 0.02))
            fronts(.white, columns: 3, rows: 1, from: 0.08, to: h - 0.02)
        case .dresser:
            box(.wood, 0, h / 2 + 0.05, 0, Vector(w, h - 0.1, d - 0.02))
            fronts(.wood, columns: 2, rows: 3, from: 0.11, to: h - 0.03)
            legs(.dark, height: 0.1)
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
            box(.wood, 0, 0.44, 0, Vector(w - 0.1, 0.84, d - 0.14))
            box(.white, 0, h - 0.02, 0, Vector(w, 0.04, d))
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
            rod(.wood, 0, h - 0.05, 0, radius: w / 2 - 0.02, height: 0.05, sides: 24)
            legs(.dark, height: h - 0.04, inset: 0.07, thickness: 0.024)
        case .bathtub:
            for x in [-w / 2 + 0.04, w / 2 - 0.04] { box(.white, x, h / 2, 0, Vector(0.08, h, d), bevel: 0.03) }
            for z in [-d / 2 + 0.04, d / 2 - 0.04] { box(.white, 0, h / 2, z, Vector(w, h, 0.08), bevel: 0.03) }
            box(.white, 0, 0.12, 0, Vector(w - 0.1, 0.16, d - 0.1))
            rod(.metal, -w / 2 + 0.04, h, 0, radius: 0.015, height: 0.16)
            box(.metal, -w / 2 + 0.1, h + 0.16, 0, Vector(0.14, 0.02, 0.025), bevel: 0.006)
        case .shower:
            box(.white, 0, 0.04, 0, Vector(w, 0.08, d), bevel: 0.02)
            for x in [-w / 2 + 0.015, w / 2 - 0.015] { box(.metal, x, h / 2, d / 2 - 0.015, Vector(0.03, h, 0.03), bevel: 0.006) }
            box(.metal, 0, h - 0.015, d / 2 - 0.015, Vector(w, 0.03, 0.03), bevel: 0.006)
            rod(.metal, 0, 0.9, -d / 2 + 0.05, radius: 0.012, height: 1.05)
            rod(.metal, 0, 1.93, -d / 2 + 0.2, radius: 0.12, height: 0.015, sides: 20)
            box(.metal, 0, 1.95, -d / 2 + 0.12, Vector(0.02, 0.02, 0.16), bevel: 0.004)
        case .toilet:
            box(.white, 0, 0.6, -d / 2 + 0.09, Vector(w - 0.04, 0.4, 0.17), bevel: 0.03)
            box(.white, 0, 0.21, 0.02, Vector(w - 0.14, 0.4, d - 0.26), bevel: 0.07)
            box(.white, 0, 0.42, 0.06, Vector(w - 0.03, 0.05, d - 0.2), bevel: 0.024)
        case .sink:
            box(.wood, 0, 0.42, 0, Vector(w - 0.04, 0.5, d - 0.04))
            box(.white, 0, h - 0.07, 0, Vector(w, 0.13, d), bevel: 0.03)
            rod(.metal, 0, h, -d / 2 + 0.07, radius: 0.014, height: 0.17)
            box(.metal, 0, h + 0.16, -d / 2 + 0.13, Vector(0.025, 0.02, 0.14), bevel: 0.006)
            box(.screen, 0, 1.55, -d / 2 + 0.02, Vector(w - 0.06, 0.75, 0.02), bevel: 0.006)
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
            box(.wood, 0, 1.68, -d / 2 + 0.015, Vector(w, 0.16, 0.03))
            box(.wood, 0, h - 0.02, -0.02, Vector(w, 0.025, d - 0.04))
            for index in 0..<5 { box(.dark, (Float(index) / 4 - 0.5) * (w - 0.16), 1.66, -d / 2 + 0.06, Vector(0.02, 0.05, 0.07), bevel: 0.005) }
            box(.accent, -0.2, 1.2, -0.04, Vector(0.36, 0.85, 0.12), bevel: 0.05)
            box(.fabric, 0.19, 1.28, -0.04, Vector(0.34, 0.7, 0.1), bevel: 0.045)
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

    private mutating func kitchenRun() {
        let (w, d) = (width, depth)
        box(.dark, 0, 0.05, -0.03, Vector(w, 0.1, d - 0.08), bevel: 0.004)
        box(.white, 0, 0.47, -0.02, Vector(w, 0.76, d - 0.06), bevel: 0.006)
        let columns = 4, step = w / Float(columns)
        for index in 0..<columns {
            let x = -w / 2 + (Float(index) + 0.5) * step
            box(.wood, x, 0.47, d / 2 - 0.04, Vector(step - 0.008, 0.74, 0.02), bevel: 0.004)
            box(.metal, x, 0.79, d / 2 - 0.02, Vector(step * 0.5, 0.012, 0.014), bevel: 0.003)
            box(.white, x, 1.8, -d / 2 + 0.33, Vector(step - 0.008, 0.68, 0.02), bevel: 0.004)
        }
        box(.white, 0, 1.8, -d / 2 + 0.16, Vector(w, 0.7, 0.32), bevel: 0.006)
        box(.linen, 0, 0.88, 0, Vector(w, 0.04, d), bevel: 0.008)
        box(.linen, 0, 1.17, -d / 2 + 0.01, Vector(w, 0.54, 0.02), bevel: 0.004)
        box(.screen, step * 1.5, 0.902, 0.02, Vector(0.52, 0.01, 0.48), bevel: 0.004)
        box(.metal, -step * 0.5, 0.898, 0.02, Vector(0.5, 0.012, 0.4), bevel: 0.004)
        box(.dark, -step * 0.5, 0.902, 0.02, Vector(0.42, 0.01, 0.32), bevel: 0.003)
        rod(.metal, -step * 0.5, 0.9, -0.2, radius: 0.014, height: 0.28)
        box(.metal, -step * 0.5, 1.17, -0.12, Vector(0.022, 0.022, 0.18), bevel: 0.006)
    }
}
