import simd

// Streets and blocks around the plot. Every block has its own arrangement: a courtyard, a pair of slabs, towers, a mixed row or a park.
struct CityPlan {
    struct Building {
        let x: Float, z: Float, width: Float, depth: Float, floors: Int
        let style: NeighbourModule.Style
        var area: PlotRect { PlotRect(x: (x - width / 2)...(x + width / 2), z: (z - depth / 2)...(z + depth / 2)) }
    }

    let alongX: [Float], alongZ: [Float]
    private(set) var buildings: [Building] = []
    private(set) var lawns: [PlotRect] = []
    private(set) var parking: [PlotRect] = []
    private(set) var parks: [PlotRect] = []
    // Squares away from the opening view, each with a house of glass in its middle.
    private(set) var glass: [Building] = []

    static let step: Float = 96
    static let margin: Float = 7.6

    // Roads next to the plot come first; the city repeats them outwards.
    init(roads: SIMD4<Float>, neighbour: PlotRect, neighbourFloors: Int, isView: (Float, Float) -> Bool) {
        let rings = 3
        alongX = ((1...rings).map { roads.y - Float($0) * Self.step }.reversed() + [roads.y, roads.x]) + (1...rings).map { roads.x + Float($0) * Self.step }
        alongZ = ((1...rings).map { roads.w - Float($0) * Self.step }.reversed() + [roads.w, roads.z]) + (1...rings).map { roads.z + Float($0) * Self.step }
        var random = NoiseGenerator(state: 4_211)
        for (row, pairZ) in zip(alongX, alongX.dropFirst()).enumerated() {
            for (column, pairX) in zip(alongZ, alongZ.dropFirst()).enumerated() {
                guard row != rings || column != rings else { continue }
                let cell = PlotRect(x: (pairX.0 + Self.margin)...(pairX.1 - Self.margin), z: (pairZ.0 + Self.margin)...(pairZ.1 - Self.margin))
                let middle = SIMD2((cell.x.lowerBound + cell.x.upperBound) / 2, (cell.z.lowerBound + cell.z.upperBound) / 2)
                if row == rings + 1, column == rings {
                    fixed(cell, neighbour, floors: neighbourFloors)
                } else if isView(middle.x, middle.y) || (row * 7 + column * 3) % 17 == 5 {
                    parks.append(cell)
                    guard !isView(middle.x, middle.y), glass.count < 3 else { continue }
                    glass.append(Building(x: middle.x, z: middle.y, width: 26, depth: 26, floors: [34, 23, 28][glass.count], style: .tower))
                } else {
                    fill(cell, kind: (row * 3 + column * 5) % 4, far: max(abs(row - rings), abs(column - rings)), &random)
                }
            }
        }
    }

    // The house that shades southern windows in the sun calculation stands where the calculation puts it.
    private mutating func fixed(_ cell: PlotRect, _ house: PlotRect, floors: Int) {
        buildings.append(Building(
            x: (house.x.lowerBound + house.x.upperBound) / 2, z: (house.z.lowerBound + house.z.upperBound) / 2,
            width: house.x.upperBound - house.x.lowerBound, depth: house.z.upperBound - house.z.lowerBound, floors: floors, style: .terraced
        ))
        lawns.append(PlotRect(x: (house.x.lowerBound + 3)...(house.x.upperBound - 3), z: (cell.z.lowerBound + 2.5)...(house.z.lowerBound - 6)))
        // Small squares at both ends of the house.
        for side in [(cell.x.lowerBound + 3)...max(house.x.lowerBound - 5, cell.x.lowerBound + 3), min(house.x.upperBound + 5, cell.x.upperBound - 3)...(cell.x.upperBound - 3)] {
            let half = (cell.z.upperBound - cell.z.lowerBound - 11) / 2
            for low in [cell.z.lowerBound + 3, cell.z.lowerBound + 8 + half] { lawns.append(PlotRect(x: side, z: low...(low + half))) }
        }
        let back = house.z.upperBound + 7
        guard cell.z.upperBound - back > 12 else { return }
        lawns.append(PlotRect(x: (house.x.lowerBound - 2)...(house.x.upperBound + 2), z: (back + 7)...(cell.z.upperBound - 3)))
        parking.append(PlotRect(x: house.x, z: back...(back + 5)))
    }

    private mutating func fill(_ cell: PlotRect, kind: Int, far: Int, _ random: inout NoiseGenerator) {
        let (x0, x1, z0, z1) = (cell.x.lowerBound + 3, cell.x.upperBound - 3, cell.z.lowerBound + 3, cell.z.upperBound - 3)
        let (w, d) = (x1 - x0, z1 - z0), (cx, cz) = ((x0 + x1) / 2, (z0 + z1) / 2)
        func any() -> NeighbourModule.Style { NeighbourModule.Style(rawValue: Int(random.next() * 5.99)) ?? .loft }
        func floors(_ low: Int, _ high: Int) -> Int { low + Int(random.next() * Float(high - low) + 0.5) + max(far - 1, 0) }
        func add(_ x: Float, _ z: Float, _ width: Float, _ depth: Float, _ floors: Int, _ style: NeighbourModule.Style) {
            buildings.append(Building(x: x, z: z, width: width, depth: depth, floors: floors, style: style))
        }
        switch kind {
        case 0:
            // Courtyard closed on three sides.
            let style = any()
            add(cx, z0 + 7, w, 14, floors(6, 8), style)
            add(x0 + 7, cz + 8.5, 14, d - 17, floors(5, 7), any())
            add(x1 - 7, cz + 8.5, 14, d - 17, floors(7, 9), style == .loft ? .terraced : .loft)
            lawns.append(PlotRect(x: (x0 + 20)...(x1 - 20), z: (z0 + 24)...(z1 - 2)))
        case 1:
            // Two slabs with a green court between them.
            add(cx - w * 0.06, z0 + 7.5, w * 0.86, 15, floors(8, 11), .ribbon)
            add(cx + w * 0.06, z1 - 7, w * 0.82, 14, floors(5, 7), any())
            lawns.append(PlotRect(x: (x0 + 4)...(x1 - 4), z: (z0 + 22)...max(z1 - 27, z0 + 26)))
            parking.append(PlotRect(x: (x0 + 6)...(x1 - 6), z: (z1 - 21)...(z1 - 16)))
        case 2:
            // Towers on a square.
            add(x0 + 12, z0 + 12, 22, 22, floors(15, 21), .tower)
            add(x1 - 12, z1 - 12, 22, 22, floors(11, 16), .shifted)
            add(x1 - 15, z0 + 8, 30, 14, floors(4, 5), .office)
            lawns.append(PlotRect(x: (x0 + 2)...(x1 - 28), z: (z0 + 30)...(z1 - 3)))
            lawns.append(PlotRect(x: (x1 - 25)...(x1 - 1), z: (z0 + 19)...max(z1 - 27, z0 + 21)))
        default:
            // Row of different houses along the street and an office behind.
            let share = w / 3
            for index in 0..<3 { add(x0 + (Float(index) + 0.5) * share, z1 - 7.5, share - 0.2, 15, floors(5, 9), NeighbourModule.Style(rawValue: [0, 4, 5][(index + far) % 3]) ?? .loft) }
            add(cx - w * 0.2, z0 + 10, w * 0.5, 18, floors(9, 13), .office)
            lawns.append(PlotRect(x: (cx + w * 0.12)...(x1 - 2), z: (z0 + 2)...(z1 - 21)))
            parking.append(PlotRect(x: (x0 + 2)...(cx + w * 0.04), z: (z1 - 21)...(z1 - 16)))
        }
    }

    func isRoad(_ x: Float, _ z: Float, margin: Float) -> Bool {
        alongX.contains { abs($0 - z) < margin } || alongZ.contains { abs($0 - x) < margin }
    }
}
