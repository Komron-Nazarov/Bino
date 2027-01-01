import Foundation

public enum FurnitureKind: String, CaseIterable, Codable, Sendable {
    case sofa, cornerSofa, armchair, coffeeTable, tvStand, bookcase, rug, floorLamp, plant
    case doubleBed, singleBed, nightstand, wardrobe, dresser, desk, officeChair, crib
    case kitchenRun, kitchenIsland, fridge, stove, diningTable, roundTable, chair, barStool
    case bathtub, shower, toilet, sink, washer, shoeRack, coatRack

    public enum Group: String, CaseIterable, Sendable { case living, bedroom, kitchen, bathroom, hall }

    public var group: Group {
        switch self {
        case .sofa, .cornerSofa, .armchair, .coffeeTable, .tvStand, .bookcase, .rug, .floorLamp, .plant: .living
        case .doubleBed, .singleBed, .nightstand, .wardrobe, .dresser, .desk, .officeChair, .crib: .bedroom
        case .kitchenRun, .kitchenIsland, .fridge, .stove, .diningTable, .roundTable, .chair, .barStool: .kitchen
        case .bathtub, .shower, .toilet, .sink, .washer: .bathroom
        case .shoeRack, .coatRack: .hall
        }
    }

    // Width, depth and height in metres. The back is at negative z.
    public var size: (width: Double, depth: Double, height: Double) {
        switch self {
        case .sofa: (2.1, 0.9, 0.8)
        case .cornerSofa: (2.6, 1.7, 0.8)
        case .armchair: (0.85, 0.85, 0.85)
        case .coffeeTable: (1.0, 0.55, 0.4)
        case .tvStand: (1.6, 0.4, 1.25)
        case .bookcase: (0.9, 0.35, 2.0)
        case .rug: (2.2, 1.5, 0.02)
        case .floorLamp: (0.4, 0.4, 1.6)
        case .plant: (0.45, 0.45, 1.2)
        case .doubleBed: (1.7, 2.1, 1.0)
        case .singleBed: (0.95, 2.05, 0.9)
        case .nightstand: (0.45, 0.4, 0.5)
        case .wardrobe: (1.6, 0.6, 2.3)
        case .dresser: (1.0, 0.45, 0.85)
        case .desk: (1.2, 0.6, 0.75)
        case .officeChair: (0.6, 0.6, 0.95)
        case .crib: (0.7, 1.25, 0.95)
        case .kitchenRun: (2.4, 0.6, 2.2)
        case .kitchenIsland: (1.5, 0.75, 0.9)
        case .fridge: (0.6, 0.65, 1.9)
        case .stove: (0.6, 0.6, 0.9)
        case .diningTable: (1.4, 0.8, 0.75)
        case .roundTable: (0.9, 0.9, 0.75)
        case .chair: (0.45, 0.5, 0.85)
        case .barStool: (0.4, 0.4, 0.75)
        case .bathtub: (1.6, 0.7, 0.6)
        case .shower: (0.9, 0.9, 2.0)
        case .toilet: (0.4, 0.65, 0.8)
        case .sink: (0.6, 0.45, 0.85)
        case .washer: (0.6, 0.55, 0.85)
        case .shoeRack: (0.8, 0.35, 0.5)
        case .coatRack: (0.9, 0.3, 1.9)
        }
    }

    public var isFlat: Bool { self == .rug }
}

public struct PlacedItem: Identifiable, Equatable, Codable, Sendable {
    public static let rotationStep = 15.0

    public let id: Int
    public let kind: FurnitureKind
    public var position: Point
    // Degrees, counterclockwise seen from above; zero faces positive z.
    public var rotation: Double

    public init(id: Int, kind: FurnitureKind, position: Point, rotation: Double = 0) {
        self.id = id
        self.kind = kind
        self.position = position
        self.rotation = rotation
    }

    public mutating func turn() { rotation = (rotation + Self.rotationStep).truncatingRemainder(dividingBy: 360) }

    public func contains(_ point: Point) -> Bool {
        footprint.overlaps(Footprint(centre: point, width: 0.1, depth: 0.1, rotation: 0), margin: 0)
    }

    public var footprint: Footprint {
        Footprint(centre: position, width: kind.size.width, depth: kind.size.depth, rotation: rotation)
    }
}

public struct Footprint: Equatable, Sendable {
    public let corners: [Point]
    public let centre: Point

    public init(centre: Point, width: Double, depth: Double, rotation: Double) {
        self.centre = centre
        let angle = rotation * .pi / 180
        let right = Point(cos(angle), -sin(angle)), front = Point(sin(angle), cos(angle))
        corners = [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)].map { u, v in
            centre + right * (u * width / 2) + front * (v * depth / 2)
        }
    }

    // Separating axis test; touching edges do not count.
    public func overlaps(_ other: Footprint, margin: Double = 0.01) -> Bool {
        for shape in [self, other] {
            for index in 0..<2 {
                let edge = shape.corners[index + 1] - shape.corners[index]
                let length = Point(0, 0).distance(to: edge)
                let axis = Point(-edge.z / length, edge.x / length)
                let a = corners.map { $0.x * axis.x + $0.z * axis.z }, b = other.corners.map { $0.x * axis.x + $0.z * axis.z }
                if min(a.max()!, b.max()!) - max(a.min()!, b.min()!) <= margin { return false }
            }
        }
        return true
    }
}

public enum PlacementIssue: String, CaseIterable, Sendable { case crossesWall, blocksDoor, outside, overlapsItem }

extension PlanGraph {
    static let doorClearance = 0.6

    public func placementIssues(_ item: PlacedItem, among items: [PlacedItem] = []) -> Set<PlacementIssue> {
        let isInside = rooms().contains { $0.contains(item.position) }
        return standingIssues(item, among: items).union(isInside ? [] : [.outside])
    }

    func standingIssues(_ item: PlacedItem, among items: [PlacedItem]) -> Set<PlacementIssue> {
        var result: Set<PlacementIssue> = []
        let shape = item.footprint
        if !item.kind.isFlat, items.contains(where: { $0.id != item.id && !$0.kind.isFlat && $0.footprint.overlaps(shape) }) {
            result.insert(.overlapsItem)
        }
        for wall in walls where footprint(of: wall).overlaps(shape) { result.insert(.crossesWall) }
        guard !item.kind.isFlat else { return result }
        for door in openings where door.kind != .window {
            guard let wall = wall(door.wall) else { continue }
            let line = segment(wall)
            let zone = Footprint(
                centre: line.point(at: door.position), width: door.width, depth: wall.thickness + 2 * Self.doorClearance,
                rotation: line.rotation
            )
            if zone.overlaps(shape) { result.insert(.blocksDoor) }
        }
        return result
    }

    func footprint(of wall: PlanWall) -> Footprint {
        let line = segment(wall)
        return Footprint(centre: line.point(at: 0.5), width: line.length, depth: wall.thickness, rotation: line.rotation)
    }
}

// Ready-made furniture: every piece is tried along the walls until it stands freely.
public struct Furnisher: Sendable {
    private let graph: PlanGraph
    private let rooms: [PlanRoom]
    public private(set) var items: [PlacedItem]

    public init(_ graph: PlanGraph, items: [PlacedItem] = []) {
        self.graph = graph
        self.items = items
        rooms = graph.rooms()
    }

    public static func furnish(_ graph: PlanGraph) -> [PlacedItem] {
        var furnisher = Furnisher(graph)
        for room in furnisher.rooms { furnisher.fill(room) }
        return furnisher.items
    }

    private mutating func fill(_ room: PlanRoom) {
        switch graph.kind(of: room, among: rooms) {
        case .kitchenLiving:
            place(.kitchenRun, in: room, avoidsWindows: true)
            place(.fridge, in: room, avoidsWindows: true)
            if let sofa = place(.sofa, in: room) { put(.coffeeTable, before: sofa, gap: 0.45, in: room) }
            if room.area > 24, let table = placeFree(.diningTable, in: room) { seat(at: table, in: room) }
            else if let table = placeFree(.roundTable, in: room) { seat(at: table, in: room) }
            place(.tvStand, in: room, avoidsWindows: true)
            place(.plant, in: room)
        case .living:
            if let sofa = place(.sofa, in: room) { put(.coffeeTable, before: sofa, gap: 0.4, in: room) }
            place(.tvStand, in: room, avoidsWindows: true)
            place(.bookcase, in: room, avoidsWindows: true)
            place(.plant, in: room)
        case .kitchen:
            place(.kitchenRun, in: room, avoidsWindows: true)
            place(.fridge, in: room, avoidsWindows: true)
            if let table = placeFree(.roundTable, in: room) { seat(at: table, in: room) }
        case .bedroom:
            if let bed = place(.doubleBed, in: room, avoidsWindows: true) { putBeside(bed, .nightstand, in: room) }
            place(.wardrobe, in: room, avoidsWindows: true)
            place(.dresser, in: room)
        case .bathroom:
            if place(.bathtub, in: room) == nil { place(.shower, in: room) }
            place(.toilet, in: room)
            place(.sink, in: room)
            if room.area > 4.5 { place(.washer, in: room) }
        case .hall:
            place(.coatRack, in: room)
            place(.shoeRack, in: room)
        case .storage:
            place(.wardrobe, in: room)
            place(.bookcase, in: room)
        case .workspace:
            let desks = max(1, min(Int(room.area / 4.5), 6))
            for _ in 0..<desks { if let desk = place(.desk, in: room) { put(.officeChair, before: desk, gap: -0.1, in: room) } }
            place(.bookcase, in: room, avoidsWindows: true)
            place(.plant, in: room)
        case .meeting:
            if let table = placeFree(.diningTable, in: room) ?? placeFree(.roundTable, in: room) { seat(at: table, in: room) }
            place(.tvStand, in: room, avoidsWindows: true)
            place(.plant, in: room)
        case .reception:
            place(.coatRack, in: room)
            place(.armchair, in: room)
            place(.plant, in: room)
        case .officeKitchen:
            place(.kitchenRun, in: room)
            place(.fridge, in: room)
            if let table = placeFree(.roundTable, in: room) { seat(at: table, in: room) }
        case .stairs:
            break
        }
    }

    @discardableResult
    private mutating func place(_ kind: FurnitureKind, in room: PlanRoom, avoidsWindows: Bool = false) -> PlacedItem? {
        let size = kind.size
        let sides = room.corners.indices.map { WallSegment(start: room.corners[$0], end: room.corners[($0 + 1) % room.corners.count]) }
        for side in sides.sorted(by: { $0.length > $1.length }) where side.length > size.width {
            guard let wall = graph.walls.first(where: { graph.segment($0).distance(to: side.point(at: 0.5)) < 0.01 }) else { continue }
            let inward = Point(-side.direction.z, side.direction.x)
            let offset = wall.thickness / 2 + size.depth / 2 + 0.03
            let rotation = atan2(inward.x, inward.z) * 180 / .pi
            var along = size.width / 2 + 0.2
            while along <= side.length - size.width / 2 - 0.15 {
                let base = side.point(at: along / side.length)
                if !avoidsWindows || !isAtWindow(base, half: size.width / 2),
                   let item = add(kind, at: base + inward * offset, rotation: rotation, in: room) { return item }
                along += 0.1
            }
        }
        return nil
    }

    private mutating func placeFree(_ kind: FurnitureKind, in room: PlanRoom) -> PlacedItem? {
        let x = room.corners.map(\.x), z = room.corners.map(\.z)
        let centre = room.label
        let candidates = stride(from: x.min()!, through: x.max()!, by: 0.2).flatMap { x in
            stride(from: z.min()!, through: z.max()!, by: 0.2).map { Point(x, $0) }
        }.sorted { $0.distance(to: centre) < $1.distance(to: centre) }
        for point in candidates {
            // Space for chairs and for walking past.
            let probe = Footprint(centre: point, width: kind.size.width + 1.2, depth: kind.size.depth + 1.2, rotation: 0)
            let isFree = !items.contains { !$0.kind.isFlat && $0.footprint.overlaps(probe) }
                && !graph.walls.contains { graph.footprint(of: $0).overlaps(probe) }
            if isFree, let item = add(kind, at: point, rotation: 0, in: room) { return item }
        }
        return nil
    }

    private mutating func seat(at table: PlacedItem, in room: PlanRoom) {
        let reach = table.kind.size.depth / 2 + 0.3
        for side in [1.0, -1.0] {
            add(.chair, at: table.position + Point(0, side * reach), rotation: side > 0 ? 180 : 0, in: room)
        }
    }

    private mutating func put(_ kind: FurnitureKind, before item: PlacedItem, gap: Double, in room: PlanRoom) {
        let angle = item.rotation * .pi / 180
        let distance = item.kind.size.depth / 2 + gap + kind.size.depth / 2
        add(kind, at: item.position + Point(sin(angle), cos(angle)) * distance, rotation: item.rotation, in: room)
    }

    private mutating func putBeside(_ item: PlacedItem, _ kind: FurnitureKind, in room: PlanRoom) {
        let angle = item.rotation * .pi / 180
        let right = Point(cos(angle), -sin(angle)), front = Point(sin(angle), cos(angle))
        let back = front * ((kind.size.depth - item.kind.size.depth) / 2)
        for side in [1.0, -1.0] {
            let shift = right * (side * (item.kind.size.width + kind.size.width + 0.08) / 2)
            add(kind, at: item.position + shift + back, rotation: item.rotation, in: room)
        }
    }

    @discardableResult
    private mutating func add(_ kind: FurnitureKind, at point: Point, rotation: Double, in room: PlanRoom) -> PlacedItem? {
        let item = PlacedItem(id: (items.map(\.id).max() ?? 0) + 1, kind: kind, position: point, rotation: rotation)
        guard room.contains(point), graph.standingIssues(item, among: items).isEmpty else { return nil }
        items.append(item)
        return item
    }

    private func isAtWindow(_ point: Point, half: Double) -> Bool {
        graph.openings.contains { window in
            guard window.kind == .window, let wall = graph.wall(window.wall), let centre = graph.centre(of: window) else { return false }
            return graph.segment(wall).distance(to: point) < 0.05 && centre.distance(to: point) < half + window.width / 2
        }
    }
}
