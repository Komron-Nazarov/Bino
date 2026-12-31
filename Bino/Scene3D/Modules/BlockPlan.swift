import simd

// Lawns between paved yards: every city cell minus roads, houses and the plot.
struct BlockPlan {
    private(set) var lawns: [PlotRect] = []

    init(cells: [PlotRect], houses: [PlotRect], holes: [PlotRect]) {
        for cell in cells {
            var parts = [cell]
            let near = houses.filter { Self.overlap($0, cell) }
            for house in near { parts = parts.flatMap { Self.cut($0, by: Self.grown(house, 4.2)) } }
            for hole in holes { parts = parts.flatMap { Self.cut($0, by: hole) } }
            lawns += parts.flatMap(Self.split).map { Self.grown($0, -1.3) }.filter { Self.width($0) > 3 && Self.depth($0) > 3 }
        }
    }

    static func width(_ rect: PlotRect) -> Float { rect.x.upperBound - rect.x.lowerBound }
    static func depth(_ rect: PlotRect) -> Float { rect.z.upperBound - rect.z.lowerBound }

    static func grown(_ rect: PlotRect, _ by: Float) -> PlotRect {
        let (x, z) = ((rect.x.lowerBound + rect.x.upperBound) / 2, (rect.z.lowerBound + rect.z.upperBound) / 2)
        let half = SIMD2(max(width(rect) / 2 + by, 0), max(depth(rect) / 2 + by, 0))
        return PlotRect(x: (x - half.x)...(x + half.x), z: (z - half.y)...(z + half.y))
    }

    private static func overlap(_ a: PlotRect, _ b: PlotRect) -> Bool {
        a.x.lowerBound < b.x.upperBound + 5 && a.x.upperBound > b.x.lowerBound - 5 && a.z.lowerBound < b.z.upperBound + 5 && a.z.upperBound > b.z.lowerBound - 5
    }

    // What is left of a rectangle around a hole, up to four pieces.
    static func cut(_ rect: PlotRect, by hole: PlotRect) -> [PlotRect] {
        let x0 = max(rect.x.lowerBound, hole.x.lowerBound), x1 = min(rect.x.upperBound, hole.x.upperBound)
        let z0 = max(rect.z.lowerBound, hole.z.lowerBound), z1 = min(rect.z.upperBound, hole.z.upperBound)
        guard x0 < x1, z0 < z1 else { return [rect] }
        var parts: [PlotRect] = []
        if z0 > rect.z.lowerBound { parts.append(PlotRect(x: rect.x, z: rect.z.lowerBound...z0)) }
        if z1 < rect.z.upperBound { parts.append(PlotRect(x: rect.x, z: z1...rect.z.upperBound)) }
        if x0 > rect.x.lowerBound { parts.append(PlotRect(x: rect.x.lowerBound...x0, z: z0...z1)) }
        if x1 < rect.x.upperBound { parts.append(PlotRect(x: x1...rect.x.upperBound, z: z0...z1)) }
        return parts
    }

    // Paths cross long lawns.
    private static func split(_ rect: PlotRect) -> [PlotRect] {
        let columns = max(1, Int((width(rect) / 21).rounded())), rows = max(1, Int((depth(rect) / 21).rounded()))
        guard columns * rows > 1 else { return [rect] }
        return (0..<columns).flatMap { column in
            (0..<rows).map { row in
                let (w, d) = (width(rect) / Float(columns), depth(rect) / Float(rows))
                let x = rect.x.lowerBound + Float(column) * w, z = rect.z.lowerBound + Float(row) * d
                return PlotRect(x: x...(x + w), z: z...(z + d))
            }
        }
    }
}

// Raised beds with kerbs, clipped hedges, paving and parking lines.
struct GardenWriter {
    var grass = MeshWriter(), kerb = MeshWriter(), hedge = MeshWriter(), leaves = MeshWriter(), soil = MeshWriter()

    mutating func lawn(_ rect: PlotRect, y: Float = 0.05) {
        grass.ground(x: rect.x, z: rect.z, y: y)
        border(rect, height: y + 0.05)
    }

    mutating func bed(_ rect: PlotRect, y: Float = 0.07) {
        soil.ground(x: rect.x, z: rect.z, y: y)
        border(rect, height: y + 0.07)
    }

    private mutating func border(_ rect: PlotRect, height: Float) {
        let (x0, x1, z0, z1, w) = (rect.x.lowerBound, rect.x.upperBound, rect.z.lowerBound, rect.z.upperBound, Float(0.14))
        let y = height / 2 - 0.05, h = height + 0.1
        for z in [z0, z1] { kerb.box(centre: Vector((x0 + x1) / 2, y, z), size: Vector(x1 - x0 + w, h, w)) }
        for x in [x0, x1] { kerb.box(centre: Vector(x, y, (z0 + z1) / 2), size: Vector(w, h, z1 - z0 - w)) }
    }

    // Clipped hedge: a solid core with leaf cards that break its outline.
    mutating func hedge(from a: SIMD2<Float>, to b: SIMD2<Float>, height: Float = 0.9, width: Float = 0.6, seed: Int) {
        let along = b - a, distance = length(along)
        guard distance > 0.8 else { return }
        let direction = along / distance, middle = (a + b) / 2, isAlongX = abs(direction.x) > abs(direction.y)
        hedge.soft(centre: Vector(middle.x, height / 2, middle.y), size: isAlongX ? Vector(distance, height, width) : Vector(width, height, distance), bevel: 0.12)
        var random = NoiseGenerator(state: UInt64(bitPattern: Int64(seed)) &* 7_919 &+ 3)
        let side = SIMD2(-direction.y, direction.x)
        for step in stride(from: Float(0.2), to: distance, by: 0.42) {
            for edge in [Float(-1), 0, 1] {
                let place = a + direction * (step + random.next() * 0.2) + side * edge * width * 0.46
                let out = normalize(Vector(side.x * edge, edge == 0 ? 1 : 0.35, side.y * edge) + (Vector(random.next(), random.next(), random.next()) - 0.5) * 0.9)
                let y = edge == 0 ? height : height * (0.35 + random.next() * 0.55)
                let right = normalize(cross(abs(out.y) > 0.9 ? Vector(1, 0, 0) : Vector(0, 1, 0), out)) * 0.3
                leaves.card(centre: Vector(place.x, y, place.y), right: right, up: normalize(cross(out, right)) * 0.3, normal: normalize(out + Vector(0, 0.5, 0)))
            }
        }
    }
}
