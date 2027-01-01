import BinoCore

// Furniture for the show flats: a kitchen with an island, a sofa on the opposite wall, a bed across the room.
// Every piece is checked against the plan rules; rooms without a good place keep the standard set.
struct FlatStager {
    private enum Side { case west, east, north, south }

    private let graph: PlanGraph
    // Glass side walls of a corner flat; tall things stand away from them.
    private let open: Set<PlanEdge>
    private var items: [PlacedItem] = []

    static func furnish(_ graph: PlanGraph, open: Set<PlanEdge> = []) -> [PlacedItem] {
        var stager = FlatStager(graph: graph, open: open)
        stager.fill()
        return stager.items
    }

    private init(graph: PlanGraph, open: Set<PlanEdge>) { (self.graph, self.open) = (graph, open) }

    private mutating func fill() {
        let rooms = graph.rooms(), standard = Furnisher.furnish(graph)
        let isOffice = rooms.contains { graph.kind(of: $0, among: rooms) == .workspace }
        for room in rooms {
            let before = items, isDone = switch graph.kind(of: room, among: rooms) {
            case .kitchenLiving: kitchenLiving(room)
            case .living: living(room)
            case .kitchen: kitchen(room)
            case .bedroom: bedroom(room)
            case .bathroom: isOffice ? washroom(room) : bathroom(room)
            case .workspace: workspace(room)
            case .meeting: meeting(room)
            case .reception: reception(room)
            case .officeKitchen: officeKitchen(room)
            case .storage: storage(room)
            default: false
            }
            if !isDone {
                items = before
                for item in standard where room.contains(item.position) { add(item.kind, item.position, item.rotation) }
            }
        }
    }

    private mutating func kitchenLiving(_ room: PlanRoom) -> Bool {
        let middle = centre(room), wall = solid(.west, room), front: Double = wall == .west ? 1 : -1
        guard let run = stand(.kitchenRun, wall, at: middle.z, room) else { return false }
        let island = Point(run.position.x + front * 1.62, run.position.z)
        guard add(.kitchenIsland, island, front * 90) else { return false }
        for shift in [-0.38, 0.38] { add(.barStool, island + Point(front * 0.62, shift), front * -90) }
        guard let sofa = stand(.sofa, other(wall), at: middle.z + 0.25, room) else { return false }
        lounge(before: sofa, gap: 0.3, room)
        corner(.plant, other(wall), room)
        return true
    }

    private mutating func living(_ room: PlanRoom) -> Bool {
        let middle = centre(room), wall = solid(.west, room)
        guard let sofa = stand(.sofa, other(wall), at: middle.z + 0.25, room), stand(.tvStand, wall, at: sofa.position.z, room) != nil else { return false }
        lounge(before: sofa, gap: 0.4, room)
        corner(.plant, wall, room)
        corner(.floorLamp, other(wall), room)
        stand(.bookcase, .north, at: middle.x - 1, room)
        return true
    }

    private mutating func kitchen(_ room: PlanRoom) -> Bool {
        let middle = centre(room), wall = solid(.east, room)
        guard stand(.kitchenRun, wall, at: middle.z, room) != nil else { return false }
        let table = Point(wall == .east ? box(room).x.lowerBound + 0.75 : box(room).x.upperBound - 0.75, middle.z + 0.55)
        if add(.roundTable, table, 0) {
            add(.chair, table + Point(0, 0.74), 180)
            add(.chair, table + Point(0, -0.74), 0)
        }
        return true
    }

    private mutating func bedroom(_ room: PlanRoom) -> Bool {
        let middle = centre(room)
        let wall = solid(.west, room)
        for side in [wall, other(wall)] {
            let before = items
            if let bed = stand(.doubleBed, side, at: middle.z + 0.3, room) {
                let front: Double = side == .west ? 1 : -1, back = bed.position.x - front * 0.83
                let tables = [-1.115, 1.115].filter { add(.nightstand, Point(back, bed.position.z + $0), bed.rotation) }
                if !tables.isEmpty {
                    add(.rug, bed.position + Point(front * 0.45, 0), 90)
                    if stand(.wardrobe, .north, at: middle.x + front * 0.8, room) == nil { stand(.wardrobe, side == .west ? .east : .west, at: middle.z - 0.8, room) }
                    stand(.dresser, side == .west ? .east : .west, at: middle.z + 0.4, room)
                    corner(.plant, side == .west ? .east : .west, room)
                    return true
                }
            }
            items = before
        }
        return false
    }

    // The basin and the bath face the door, the toilet stands aside.
    private mutating func bathroom(_ room: PlanRoom) -> Bool {
        let box = box(room), middle = centre(room), door = door(of: room) ?? middle
        guard box.x.upperBound - box.x.lowerBound > 2, door.x < box.x.lowerBound + 0.3 || door.x > box.x.upperBound - 0.3 else { return false }
        let isWest = door.x < middle.x, far = isWest ? box.x.upperBound : box.x.lowerBound, back: Double = isWest ? -1 : 1
        guard stand(.bathtub, isWest ? .east : .west, at: middle.z, room) != nil else { return false }
        let isLow = door.z > middle.z
        return stand(.sink, isLow ? .north : .south, at: far + back * 1.25, room) != nil && stand(.toilet, isLow ? .south : .north, at: far + back * 1.2, room) != nil
    }

    // MARK: Offices

    // Benches of desks back to back, side to the light, with a walkway around.
    private mutating func workspace(_ room: PlanRoom) -> Bool {
        let box = box(room), width = box.x.upperBound - box.x.lowerBound, depth = box.z.upperBound - box.z.lowerBound
        let benches = max(Int((width - 0.6) / 2.7), 1), rows = depth > 3.4 ? [-1.25, -0.05] : [-0.05]
        var desks = 0
        for bench in 0..<benches {
            let x = box.x.lowerBound + width * (Double(bench) + 0.5) / Double(benches)
            for row in rows {
                for side in [-1.0, 1] {
                    let desk = Point(x + side * 0.31, box.z.upperBound - 1 + row)
                    guard add(.desk, desk, side * 90) else { continue }
                    add(.officeChair, desk + Point(side * 0.63, 0), side * -90)
                    desks += 1
                }
            }
        }
        corner(.plant, .west, room)
        stand(.bookcase, .north, at: box.x.lowerBound + 0.7, room)
        return desks > 1
    }

    private mutating func meeting(_ room: PlanRoom) -> Bool {
        let box = box(room), middle = centre(room), isLong = box.z.upperBound - box.z.lowerBound > 3.9
        let tables = isLong ? [-0.7, 0.7] : [0]
        for shift in tables { guard add(.diningTable, middle + Point(0, shift), 90) else { return false } }
        for z in isLong ? [-1.05, -0.35, 0.35, 1.05] : [-0.35, 0.35] {
            for side in [-1.0, 1] { add(.chair, middle + Point(side * 0.68, z), side * -90) }
        }
        if stand(.tvStand, solid(.east, room), at: middle.z, room) == nil { stand(.tvStand, .north, at: middle.x, room) }
        corner(.plant, .east, room)
        return true
    }

    private mutating func reception(_ room: PlanRoom) -> Bool {
        let box = box(room), middle = centre(room)
        let wall = solid(.west, room)
        for side in [wall, other(wall)] where stand(.coatRack, side, at: middle.z, room) != nil { break }
        for x in [box.x.upperBound - 0.6, box.x.lowerBound + 0.6] where stand(.armchair, .south, at: x, room) != nil { break }
        stand(.plant, .north, at: box.x.upperBound - 0.4, room)
        return true
    }

    private mutating func officeKitchen(_ room: PlanRoom) -> Bool {
        let box = box(room), middle = centre(room)
        // A small kitchen takes single pieces instead of the long run.
        if stand(.kitchenRun, solid(.west, room), at: middle.z, room) == nil, stand(.kitchenRun, .north, at: middle.x, room) == nil {
            for (kind, x) in [(FurnitureKind.fridge, 0.45), (.stove, 1.1), (.sink, 1.75)] { stand(kind, .north, at: box.x.lowerBound + x, room) }
        }
        let table = Point(box.x.upperBound - 0.75, box.z.upperBound - 0.75)
        if add(.roundTable, table, 0) { add(.chair, table + Point(-0.74, 0), 90) }
        return true
    }

    private mutating func washroom(_ room: PlanRoom) -> Bool {
        let middle = centre(room)
        return stand(.toilet, .east, at: middle.z - 0.5, room) != nil && stand(.sink, .north, at: middle.x, room) != nil
    }

    private mutating func storage(_ room: PlanRoom) -> Bool {
        let box = box(room), middle = centre(room), door = door(of: room) ?? middle
        let isWest = door.x < middle.x, far = isWest ? Side.east : .west
        if far != solid(far, room) { return stand(.bookcase, .north, at: middle.x, room) != nil }
        guard door.x < box.x.lowerBound + 0.3 || door.x > box.x.upperBound - 0.3, stand(.bookcase, far, at: door.z, room) != nil else { return false }
        stand(.washer, .north, at: middle.x, room)
        stand(.dresser, .south, at: middle.x, room)
        return true
    }

    private func door(of room: PlanRoom) -> Point? {
        let box = box(room)
        return graph.openings.lazy.filter { $0.kind == .door }.compactMap { graph.centre(of: $0) }.first {
            $0.x > box.x.lowerBound - 0.3 && $0.x < box.x.upperBound + 0.3 && $0.z > box.z.lowerBound - 0.3 && $0.z < box.z.upperBound + 0.3
        }
    }

    private mutating func lounge(before sofa: PlacedItem, gap: Double, _ room: PlanRoom) {
        let front: Double = sofa.rotation == 90 ? 1 : -1
        add(.rug, sofa.position + Point(front * 0.85, 0), 90)
        add(.coffeeTable, sofa.position + Point(front * (0.45 + gap + 0.275), 0), sofa.rotation)
    }

    // MARK: Places

    private func box(_ room: PlanRoom) -> (x: ClosedRange<Double>, z: ClosedRange<Double>) {
        let x = room.corners.map(\.x), z = room.corners.map(\.z)
        return ((x.min() ?? 0)...(x.max() ?? 0), (z.min() ?? 0)...(z.max() ?? 0))
    }

    // The wanted side wall, or the opposite one when the wanted is glass.
    private func solid(_ side: Side, _ room: PlanRoom) -> Side {
        let x = box(room).x, all = graph.bounds
        let isGlass = side == .west ? open.contains(.left) && x.lowerBound < all.min.x + 0.01 : open.contains(.right) && x.upperBound > all.max.x - 0.01
        return isGlass ? other(side) : side
    }

    private func other(_ side: Side) -> Side { side == .west ? .east : .west }

    private func centre(_ room: PlanRoom) -> Point {
        let box = box(room)
        return Point((box.x.lowerBound + box.x.upperBound) / 2, (box.z.lowerBound + box.z.upperBound) / 2)
    }

    // Back to the wall, as close to the wanted place as the rules allow.
    @discardableResult
    private mutating func stand(_ kind: FurnitureKind, _ side: Side, at wanted: Double, _ room: PlanRoom) -> PlacedItem? {
        let box = box(room), away = kind.size.depth / 2
        for gap in [0.1, 0.19] {
            for step in 0..<36 {
                let along = wanted + Double(step / 2 + step % 2) * 0.1 * (step % 2 == 0 ? 1 : -1)
                let place: (Point, Double) = switch side {
                case .west: (Point(box.x.lowerBound + gap + away, along), 90)
                case .east: (Point(box.x.upperBound - gap - away, along), -90)
                case .north: (Point(along, box.z.lowerBound + gap + away), 0)
                case .south: (Point(along, box.z.upperBound - gap - away), 180)
                }
                if room.contains(place.0), add(kind, place.0, place.1) { return items.last }
            }
        }
        return nil
    }

    // Beside the window.
    private mutating func corner(_ kind: FurnitureKind, _ side: Side, _ room: PlanRoom) {
        let box = box(room)
        for shift in stride(from: 0.45, through: 1.3, by: 0.1) {
            let x = side == .east ? box.x.upperBound - shift : box.x.lowerBound + shift
            if add(kind, Point(x, box.z.upperBound - 0.48), 0) { return }
        }
    }

    @discardableResult
    private mutating func add(_ kind: FurnitureKind, _ point: Point, _ rotation: Double) -> Bool {
        let item = PlacedItem(id: (items.map(\.id).max() ?? 0) + 1, kind: kind, position: point, rotation: rotation)
        guard graph.placementIssues(item, among: items).isEmpty else { return false }
        items.append(item)
        return true
    }
}
