import BinoCore
import Foundation
import Observation

enum ApartmentTab: String, CaseIterable { case walk, plan, finish, sun, view }

enum FinishPart: String, CaseIterable, Codable {
    case floor, walls, ceiling, tile, wallTile, accent, fabric

    var path: WritableKeyPath<Finishes, String> {
        switch self {
        case .floor: \.floor
        case .walls: \.walls
        case .ceiling: \.ceiling
        case .tile: \.tile
        case .wallTile: \.wallTile
        case .accent: \.accent
        case .fabric: \.fabric
        }
    }

    var isTile: Bool { [.tile, .wallTile, .accent].contains(self) }

    // What the surface can be made of.
    var materials: [SurfaceMaterial] {
        let ids: [String] = switch self {
        case .floor: ["WoodLightOak", "WoodWalnut", "WoodCharred", "TilePorcelain", "TileTravertine", "TileTerrazzo", "TileMarble"]
        case .walls: ["PlasterMilk", "WoodLightOak", "BrickWhite", "TileTravertine", "TilePorcelain"]
        case .ceiling: ["PlasterMilk", "WoodLightOak"]
        case .tile, .wallTile, .accent: Materials.tiles.map(\.id)
        case .fabric: []
        }
        return ids.map(Materials.material)
    }

    // Eight shades that go well together.
    var shades: [String] {
        switch self {
        case .walls: ["#F2EEE6", "#E4DCCD", "#D3C6B4", "#C9CCC8", "#AEB8AC", "#9FB0BC", "#C7A58F", "#6F6A66"]
        case .ceiling: ["#FAF9F6", "#F2EEE6", "#E9E4DA", "#DDD8CF", "#D5D8D8", "#C9CCC8", "#B9B2A7", "#6F6A66"]
        case .floor: ["#E0C9A6", "#CFAE84", "#B58F66", "#94704E", "#70523A", "#4E3C30", "#C9C3BA", "#8E8880"]
        case .tile, .wallTile, .accent: ["#F1EFEC", "#DDD8CF", "#DCCBB2", "#B7BDB9", "#8FA79B", "#6D8596", "#B9795C", "#5A5854"]
        case .fabric: ["#E4DCCF", "#B9B2A7", "#8E9A8B", "#5B6B7E", "#A9826A", "#3E4148", "#7C4A3E", "#D9B98C"]
        }
    }
}

// Ready sets of tiles: floor, walls and the wall behind the bath.
struct TileSet: Identifiable {
    let title: String
    let floor: String, walls: String, accent: String
    var id: String { title }

    static let all = [
        TileSet(title: "Крупный керамогранит", floor: "TilePorcelain#C9C3B8", walls: "TilePorcelain", accent: "TileTravertine"),
        TileSet(title: "Травертин", floor: "TileTravertine#CDBBA0", walls: "TileTravertine", accent: "TileTravertine#C2A886"),
        TileSet(title: "Терраццо", floor: "TileTerrazzo", walls: "TilePorcelain#E8E4DC", accent: "TileTerrazzo"),
        TileSet(title: "Вертикальный кабанчик", floor: "TileTerrazzo", walls: "TilePorcelain#EAE6DF", accent: "TileGlaze#8FA79B"),
        TileSet(title: "Мозаика в душевой", floor: "TilePorcelain#B9B5AE", walls: "TilePorcelain", accent: "TileMosaic#6D8596"),
        TileSet(title: "Светлый мрамор", floor: "TileMarble#DEDBD6", walls: "TileMarble", accent: "TileNero"),
        TileSet(title: "Тёмный камень", floor: "TileGraphite", walls: "TileGraphite#77736D", accent: "TileNero"),
        TileSet(title: "Терракота", floor: "TilePorcelain#CFC4B4", walls: "TilePorcelain#E8E0D4", accent: "TileGlaze#B9795C")
    ]
}

enum SunDay: String, CaseIterable { case timeline, march, june, december }

enum PlanTool: Equatable { case select, wall }

enum PlanSelection: Equatable { case wall(Int), opening(Int), room(Point), item(Int) }

struct Finishes: Equatable, Codable {
    var floor = "WoodLightOak"
    var walls = "PlasterMilk"
    var ceiling = "PlasterMilk"
    var tile = "TilePorcelain#C9C3B8"
    // Missing in plans saved by earlier versions.
    private var cloth: String?
    private var sides: String?
    private var shower: String?
    var wallTile: String {
        get { sides ?? tile }
        set { sides = newValue }
    }
    var accent: String {
        get { shower ?? wallTile }
        set { shower = newValue }
    }
    var fabric: String {
        get { cloth ?? Materials.fabrics[0].id }
        set { cloth = newValue }
    }

    init(floor: String = "WoodLightOak", walls: String = "PlasterMilk", ceiling: String = "PlasterMilk", tile: String = "TilePorcelain#C9C3B8", wallTile: String = "TilePorcelain", accent: String = "TileTravertine") {
        (self.floor, self.walls, self.ceiling, self.tile, sides, shower) = (floor, walls, ceiling, tile, wallTile, accent)
    }

    static let sets: [(title: String, finishes: Finishes)] = [
        ("Светлый дуб", Finishes()),
        ("Тёплый орех", Finishes(floor: "WoodWalnut", walls: "#E4DCCD", tile: "TileMarble#DEDBD6", wallTile: "TileMarble", accent: "TileNero")),
        ("Шалфей", Finishes(walls: "#AEB8AC", tile: "TileTerrazzo", wallTile: "TilePorcelain#EAE6DF", accent: "TileGlaze#8FA79B")),
        ("Лофт", Finishes(floor: "WoodCharred", walls: "BrickRed", ceiling: "PlasterWarmGray", tile: "TileGraphite", wallTile: "TileGraphite#77736D", accent: "TileNero")),
        ("Камень", Finishes(floor: "TileTravertine", walls: "PlasterLimestone", tile: "TileTravertine#CDBBA0", wallTile: "TileTravertine", accent: "TileTravertine#C2A886"))
    ]
}

// A surface of one room that differs from the rest of the flat. The point lies inside the room.
struct RoomFinish: Equatable, Codable {
    let level: Int
    let point: Point
    let part: FinishPart
    var id: String
}

struct FlatLevel: Equatable, Codable {
    var graph: PlanGraph
    var items: [PlacedItem]
}

extension FlatLevel {
    // Furniture follows the walls: the standard set is placed again, other pieces step aside or leave.
    mutating func settle(after old: FlatLevel, open: Set<PlanEdge>) {
        guard old.items != FlatStager.furnish(old.graph, open: open) else { return items = FlatStager.furnish(graph, open: open) }
        let steps = (1...24).flatMap { [Double($0), -Double($0)] }.map { $0 * PlanGraph.grid }
        for item in items where !graph.placementIssues(item, among: items).isEmpty && old.graph.placementIssues(item, among: old.items).isEmpty {
            guard let index = items.firstIndex(where: { $0.id == item.id }) else { continue }
            let place = steps.lazy.map { item.position + Point($0, 0) }.first { place in
                var moved = item
                moved.position = place
                return graph.placementIssues(moved, among: items).isEmpty
            }
            if let place { items[index].position = place } else { items.remove(at: index) }
        }
    }

    mutating func move(_ id: Int, to target: Point) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].position = Point(
            (target.x / PlanGraph.grid).rounded() * PlanGraph.grid, (target.z / PlanGraph.grid).rounded() * PlanGraph.grid
        )
    }
}

// Square metres won through the side walls, negative when the neighbour took them.
struct FlatSides: Equatable, Codable {
    var left = 0.0
    var right = 0.0

    init() {}

    init(_ unit: BinoCore.Unit, in house: House) { (left, right) = (house.gain(of: unit, at: .left), house.gain(of: unit, at: .right)) }

    subscript(edge: PlanEdge) -> Double {
        get { edge == .left ? left : right }
        set { if edge == .left { left = newValue } else { right = newValue } }
    }
}

enum PlanScope: String, CaseIterable { case house, floor, flat }

struct FlatPlan: Equatable, Codable {
    var levels: [FlatLevel]
    // Missing in plans saved by earlier versions.
    private var given: FlatSides?
    var sides: FlatSides {
        get { given ?? FlatSides() }
        set { given = newValue }
    }
    var finishes = Finishes()
    private var own: [RoomFinish]?
    var roomFinishes: [RoomFinish] {
        get { own ?? [] }
        set { own = newValue.isEmpty ? nil : newValue }
    }

    func finish(_ part: FinishPart, in room: PlanRoom?, level: Int) -> String {
        roomFinishes.last { $0.part == part && $0.level == level && room?.contains($0.point) == true }?.id ?? finishes[keyPath: part.path]
    }

    mutating func setFinish(_ part: FinishPart, _ id: String, in room: PlanRoom?, level: Int) {
        roomFinishes.removeAll { $0.part == part && (room == nil || ($0.level == level && room?.contains($0.point) == true)) }
        if let room, part != .fabric { roomFinishes.append(RoomFinish(level: level, point: room.label, part: part, id: id)) } else { finishes[keyPath: part.path] = id }
    }

    init(layout: Layout, open: Set<PlanEdge> = []) {
        levels = layout.levels.map { level in
            let graph = PlanGraph(level: level)
            return FlatLevel(graph: graph, items: FlatStager.furnish(graph, open: open))
        }
    }

    // Keeps the plan inside the walls that the house gives it.
    mutating func fit(_ layout: Layout, sides new: FlatSides, open: Set<PlanEdge>) {
        for index in levels.indices where layout.levels.indices.contains(index) {
            let old = levels[index], outline = PlanGraph(level: layout.levels[index]), low = outline.bounds.min, high = outline.bounds.max
            let depth = high.z - low.z, width = high.x - low.x + (sides.left + sides.right) / depth, now = old.graph.bounds
            if abs(old.graph.depth - depth) > 0.01 || abs(now.max.x - now.min.x - width) > 0.01 { levels[index].graph.scale(width: width, depth: depth) }
            for edge in PlanEdge.allCases { levels[index].graph.moveSide(edge, by: (new[edge] - sides[edge]) / depth) }
            if levels[index].graph != old.graph { levels[index].settle(after: old, open: open) }
        }
        sides = new
    }

    // Flats saved with the untouched standard set get the new one.
    mutating func restage(open: Set<PlanEdge>) {
        for index in levels.indices {
            let graph = levels[index].graph, items = levels[index].items
            guard items == Furnisher.furnish(graph) || !open.isEmpty && items == FlatStager.furnish(graph) else { continue }
            levels[index].items = FlatStager.furnish(graph, open: open)
        }
    }
}

@MainActor
@Observable
final class ApartmentViewModel {
    var tab: ApartmentTab {
        didSet {
            store.tab = tab
            isChoosingFinish = false
            finishEditing()
        }
    }
    // The whole house, one storey or this flat.
    var scope = PlanScope.flat { didSet { if scope != .flat { finishEditing() } } }
    // Walls and furniture move only between «Изменить» and «Готово».
    private(set) var isEditing = false
    var finishPart = FinishPart.floor
    // Colours opened by a tap on a surface.
    var isChoosingFinish = false { didSet { if isChoosingFinish != oldValue { (beforeFinish, finishPoint) = (isChoosingFinish ? plan : nil, isChoosingFinish ? finishPoint : nil) } } }
    // A point of the room whose surface was touched; nil paints the whole flat.
    private(set) var finishPoint: Point?
    private var beforeFinish: FlatPlan?
    private(set) var ownColors: [String] = []
    var showsRuler = false
    var showsModel = true
    var sunDay = SunDay.timeline
    // Local time in minutes, noon light by default.
    var sunMinutes: Double
    var viewFloor = 1
    var tool = PlanTool.select
    var selection: PlanSelection?
    var level = 0 { didSet { if level != oldValue { selection = nil } } }

    private(set) var unit: BinoCore.Unit?
    private(set) var house: House?
    // Glass side walls of a corner flat.
    var openEdges: Set<PlanEdge> { unit.flatMap { house?.openEdges(of: $0) } ?? [] }
    // The plan with all the glass of the house.
    var shownGraph: PlanGraph { house?.type.isGlass == true ? graph.glazed(openEdges) : graph }
    // Common walls after the last finished step.
    private(set) var sharedSides = FlatSides()
    private(set) var limits: [PlanEdge: BorderLimit] = [:]
    private(set) var stop: BorderLimit.Stop?
    private var chosenEdge = PlanEdge.right
    private(set) var layout = Layouts.two49
    private(set) var plan = FlatPlan(layout: Layouts.two49)
    private(set) var report = PlanReport(PlanGraph(level: Layouts.two49.levels[0]))
    private(set) var canUndo = false
    private(set) var canRedo = false

    func title(of index: Int, in rooms: [PlanRoom]) -> String {
        let all = graph.rooms(), kinds = rooms.map { graph.kind(of: $0, among: all) }, kind = kinds[index]
        // Two bedrooms get numbers.
        return kinds.count { $0 == kind } > 1 ? "\(Strings.room(kind)) \(kinds[...index].count { $0 == kind })" : Strings.room(kind)
    }

    @ObservationIgnored private let undoManager = UndoManager()
    @ObservationIgnored private let archive = PlanArchive()
    @ObservationIgnored private var key = ""
    @ObservationIgnored private var beforeDrag: FlatPlan?
    @ObservationIgnored private var beforeEditing: FlatPlan?

    @ObservationIgnored private let store: ProjectStore
    @ObservationIgnored private var carried: (id: Int, offset: Point)?

    init(store: ProjectStore = ProjectStore()) {
        self.store = store
        tab = store.tab
        sunMinutes = store.sunMinutes
        ownColors = store.ownColors
        undoManager.groupsByEvent = false
    }

    var graph: PlanGraph { plan.levels[level].graph }
    var items: [PlacedItem] { plan.levels[level].items }

    // The place in the house, so flats keep their plans when the numbers shift.
    static func key(_ unit: BinoCore.Unit, typeID: String) -> String {
        "\(typeID)-\(unit.purpose == .office ? "office" : "flat")-\(unit.part).\(unit.floor).\(unit.side.rawValue).\(unit.slot)"
    }

    private func saved(_ unit: BinoCore.Unit, typeID: String) -> FlatPlan? {
        let plan = archive.plan(for: Self.key(unit, typeID: typeID)) ?? (unit.purpose == .flat && house?.offices.isEmpty == true ? archive.plan(for: "\(typeID)-\(unit.number)") : nil)
        guard let plan, plan.levels.count == Layouts.layout(unit.layoutID)?.levels.count else { return nil }
        return plan
    }

    func open(_ unit: BinoCore.Unit?, in house: House) {
        self.house = house
        guard let unit, let layout = Layouts.layout(unit.layoutID) else { return }
        let typeID = house.type.id, key = Self.key(unit, typeID: typeID)
        guard key != self.key else { return }
        finishEditing()
        self.key = key
        self.unit = unit
        shownFloor = nil
        viewFloor = unit.floor
        self.layout = layout
        level = 0
        selection = nil
        tool = .select
        undoManager.removeAllActions()
        plan = saved(unit, typeID: typeID) ?? FlatPlan(layout: layout, open: openEdges)
        plan.restage(open: openEdges)
        plan.fit(layout, sides: FlatSides(unit, in: house), open: openEdges)
        #if DEBUG
        // -scope house|floor opens the plans, -edit YES starts the changes.
        if let wanted = UserDefaults.standard.string(forKey: "scope").flatMap(PlanScope.init) { scope = wanted }
        if UserDefaults.standard.bool(forKey: "edit") { Task { startEditing() } }
        // -tiles N lays one of the tile sets, -brush part opens the colours.
        if UserDefaults.standard.object(forKey: "tiles") != nil { use(TileSet.all[UserDefaults.standard.integer(forKey: "tiles") % TileSet.all.count]) }
        if let part = UserDefaults.standard.string(forKey: "brush").flatMap(FinishPart.init) { (finishPart, isChoosingFinish) = (part, true) }
        #endif
        refresh()
    }

    // MARK: House and storey

    private var shownFloor: (part: Int, floor: Int)?

    func showFloor(_ floor: Int, of part: Int) {
        shownFloor = (part, floor)
        scope = .floor
    }

    // The storey on the screen, by default the one with this flat.
    func place(in house: House) -> (part: HousePart, floor: Int)? {
        let wanted = shownFloor ?? unit.map { ($0.part, $0.floor) }
        guard let wanted, let part = house.parts.first(where: { $0.id == wanted.0 }) else { return nil }
        return (part, min(max(wanted.1, part.baseFloor + 1), part.topFloor))
    }

    var bill: FinishBill { plan.levels.reduce(into: FinishBill()) { $0.add(FinishBill($1.graph, ceiling: layout.ceiling)) } }

    // MARK: Common walls

    var edges: [PlanEdge] { PlanEdge.allCases.filter { neighbour(at: $0) != nil } }
    var edge: PlanEdge? {
        get { edges.contains(chosenEdge) ? chosenEdge : edges.first }
        set { (chosenEdge, stop) = (newValue ?? .right, nil) }
    }

    var isSideChosen: Bool {
        guard case .wall(let id) = selection, let wall = graph.wall(id) else { return false }
        return wall.isOuter
    }

    var roomKinds: [RoomKind] {
        let office: [RoomKind] = [.workspace, .meeting, .reception, .officeKitchen]
        return unit?.purpose == .office ? office + [.bathroom, .storage] : RoomKind.allCases.filter { !office.contains($0) }
    }

    func neighbour(at edge: PlanEdge) -> BinoCore.Unit? { unit.flatMap { house?.neighbour(of: $0, at: edge) } }

    // Plan of any flat as it stands now.
    func plan(of unit: BinoCore.Unit) -> FlatPlan? {
        guard unit.number != self.unit?.number else { return plan }
        guard let house, let layout = Layouts.layout(unit.layoutID) else { return nil }
        let open = house.openEdges(of: unit)
        var plan = saved(unit, typeID: house.type.id) ?? FlatPlan(layout: layout, open: open)
        plan.fit(layout, sides: FlatSides(unit, in: house), open: open)
        return plan
    }

    // The project changed: sections, offices or common walls.
    func adopt(_ house: House) {
        self.house = house
        guard let unit, house.space(unit.number) == unit else { return }
        let sides = FlatSides(unit, in: house)
        if sides != plan.sides { plan.fit(layout, sides: sides, open: openEdges) }
        refresh()
    }

    private func measureLimits() {
        limits = [:]
        guard isEditing, let unit, let house, plan.sides == FlatSides(unit, in: house) else { return }
        for edge in edges {
            guard let other = neighbour(at: edge), let next = plan(of: other)?.levels.first?.graph, let own = plan.levels.first?.graph else { continue }
            limits[edge] = BorderLimit(own: own, edge: edge, neighbour: next)
        }
    }

    var ownArea: Double { plan.levels.reduce(0) { $0 + PlanReport($1.graph).area } }

    // Area of the neighbour with the wall where it is now.
    func neighbourArea(at edge: PlanEdge) -> Double {
        guard let other = neighbour(at: edge), let house else { return 0 }
        return house.area(of: other) + sharedSides[edge] - plan.sides[edge]
    }

    // Moves the wall from where the drag began.
    func dragSide(_ edge: PlanEdge, by area: Double) {
        guard let before = beforeDrag, let limit = limits[edge] else { return }
        let wanted = (area / BorderLimit.step).rounded() * BorderLimit.step, step = min(max(wanted, limit.range.lowerBound), limit.range.upperBound)
        stop = wanted > limit.range.upperBound ? limit.upper : wanted < limit.range.lowerBound ? limit.lower : nil
        var next = before
        next.levels[0].graph.moveSide(edge, by: step / next.levels[0].graph.depth)
        next.sides[edge] += step
        plan = next
        report = PlanReport(graph)
    }

    func commonEdge(of wall: PlanWall) -> PlanEdge? {
        let line = graph.segment(wall), (low, high) = graph.bounds
        func lies(at x: Double) -> Bool { abs(line.start.x - x) < 1e-3 && abs(line.end.x - x) < 1e-3 }
        let edge: PlanEdge? = lies(at: low.x) ? .left : lies(at: high.x) ? .right : nil
        return edge.flatMap { edges.contains($0) ? $0 : nil }
    }

    // MARK: Editing

    func startEditing() {
        guard !isEditing else { return }
        undoManager.removeAllActions()
        (canUndo, canRedo) = (false, false)
        (beforeEditing, selection, isEditing, stop) = (plan, nil, true, nil)
        measureLimits()
    }

    // Every step is already saved, so leaving in any way keeps the work.
    func finishEditing() {
        guard isEditing else { return }
        drop()
        (beforeEditing, selection, tool, isEditing) = (nil, nil, .select, false)
        undoManager.removeAllActions()
        (canUndo, canRedo) = (false, false)
    }

    func cancelEditing() {
        guard let before = beforeEditing else { return }
        (carried, beforeDrag) = (nil, nil)
        plan = before
        level = min(level, before.levels.count - 1)
        refresh()
        finishEditing()
    }

    // MARK: Changes with undo

    func change(_ body: (inout FlatPlan) -> Void) {
        let old = plan
        body(&plan)
        commit(from: old)
    }

    func changeGraph(_ body: (inout PlanGraph) -> Void) {
        change { [level] in body(&$0.levels[level].graph) }
    }

    // A drag is one undo step however many times the finger moves.
    func beginDrag() { if isEditing, beforeDrag == nil { beforeDrag = plan } }

    // A second finger turns the view, so the first one lets everything go back.
    func cancelDrag() {
        carried = nil
        guard let before = beforeDrag else { return }
        (plan, beforeDrag) = (before, nil)
        report = PlanReport(graph)
    }

    func drag(_ body: (inout FlatLevel) -> Void) {
        guard beforeDrag != nil else { return }
        body(&plan.levels[level])
        report = PlanReport(graph)
    }

    func endDrag() {
        guard let old = beforeDrag else { return }
        beforeDrag = nil
        if plan.sides != old.sides { plan.levels[0].settle(after: old.levels[0], open: openEdges) }
        commit(from: old)
    }

    func undo() {
        undoManager.undo()
        refresh()
    }

    func redo() {
        undoManager.redo()
        refresh()
    }

    private func commit(from old: FlatPlan) {
        guard plan != old else { return }
        undoManager.beginUndoGrouping()
        register(old)
        undoManager.endUndoGrouping()
        refresh()
    }

    private func register(_ old: FlatPlan) {
        undoManager.registerUndo(withTarget: self) { target in
            MainActor.assumeIsolated {
                let current = target.plan
                target.plan = old
                target.level = min(target.level, old.levels.count - 1)
                target.register(current)
            }
        }
    }

    private func refresh() {
        report = PlanReport(graph)
        canUndo = undoManager.canUndo
        canRedo = undoManager.canRedo
        if !isSelectionValid { selection = nil }
        archive.save(plan, for: key)
        sharedSides = plan.sides
        measureLimits()
    }

    // MARK: Plan

    private var isSelectionValid: Bool {
        switch selection {
        case .wall(let id): graph.wall(id) != nil
        case .opening(let id): graph.openings.contains { $0.id == id }
        case .item(let id): items.contains { $0.id == id }
        case .room(let point): report.rooms.contains { $0.shape.contains(point) }
        case nil: true
        }
    }

    var selectedRoom: PlanReport.Room? {
        guard case .room(let point) = selection else { return nil }
        return report.rooms.first { $0.shape.contains(point) }
    }

    // Area and rooms of the whole flat, all levels together.
    var total: (area: Double, rooms: Int) {
        plan.levels.indices.reduce((0, 0)) { sum, index in
            let part = index == level ? report : PlanReport(plan.levels[index].graph)
            return (sum.0 + part.area, sum.1 + part.roomCount)
        }
    }

    var issueCount: Int { report.flatIssues.count + report.rooms.reduce(0) { $0 + $1.issues.count } }

    func placementIssues(_ item: PlacedItem) -> Set<PlacementIssue> { graph.placementIssues(item, among: items) }

    func setKind(_ kind: RoomKind) {
        guard let room = selectedRoom else { return }
        changeGraph { $0.setKind(kind, for: room.shape) }
    }

    func addOpening(_ kind: PlanOpening.Kind) {
        let size = kind == .window ? (1.5, 1.5) : (0.9, 2.1)
        let old = plan
        let walls = graph.walls.filter { kind == .window ? $0.isOuter : !$0.isOuter }
        let chosen = if case .wall(let id) = selection { walls.filter { $0.id == id } } else { [PlanWall]() }
        // Free stretch on the chosen wall first, then on the longest ones.
        for wall in chosen + walls.sorted(by: { graph.segment($0).length > graph.segment($1).length }) {
            for share in [0.5, 0.25, 0.75] {
                let point = graph.segment(wall).point(at: share)
                if let id = plan.levels[level].graph.addOpening(kind, near: point, width: size.0, height: size.1) {
                    commit(from: old)
                    selection = .opening(id)
                    return
                }
            }
        }
    }

    func resizeOpening(by step: Double) {
        guard case .opening(let id) = selection, let item = graph.openings.first(where: { $0.id == id }) else { return }
        changeGraph { $0.resizeOpening(id, width: item.width + step) }
    }

    func add(_ kind: FurnitureKind) {
        let room = selectedRoom?.shape ?? report.rooms.max { $0.shape.area < $1.shape.area }?.shape
        guard let room else { return }
        let id = (items.map(\.id).max() ?? 0) + 1
        change { [level] in $0.levels[level].items.append(PlacedItem(id: id, kind: kind, position: room.label)) }
        selection = .item(id)
    }

    func turnSelected() {
        guard case .item(let id) = selection else { return }
        change { [level] plan in
            guard let index = plan.levels[level].items.firstIndex(where: { $0.id == id }) else { return }
            plan.levels[level].items[index].turn()
        }
    }

    var canDelete: Bool {
        switch selection {
        case .wall(let id): graph.wall(id)?.isOuter == false
        case .opening(let id): graph.openings.contains { $0.id == id && $0.kind != .entrance }
        case .item: true
        case .room, nil: false
        }
    }

    func deleteSelected() {
        switch selection {
        case .wall(let id): changeGraph { $0.removeWall(id) }
        case .opening(let id): changeGraph { $0.removeOpening(id) }
        case .item(let id): change { [level] in $0.levels[level].items.removeAll { $0.id == id } }
        case .room, nil: break
        }
    }

    func usePreset(_ layout: Layout) {
        let old = plan
        level = 0
        change { [openEdges] in
            $0 = FlatPlan(layout: layout, open: openEdges)
            for index in $0.levels.indices where old.levels.indices.contains(index) {
                let (low, high) = old.levels[index].graph.bounds
                $0.levels[index].graph.scale(width: high.x - low.x, depth: high.z - low.z)
                $0.levels[index].items = FlatStager.furnish($0.levels[index].graph, open: openEdges)
            }
            ($0.finishes, $0.sides) = (old.finishes, old.sides)
        }
    }

    // Layouts that keep the norms inside the walls of this flat.
    var presets: [Layout] {
        guard unit?.purpose == .flat else { return [] }
        return Layouts.all.filter { layout in
            layout.levels.count == plan.levels.count && layout.levels.indices.allSatisfy { index in
                let (low, high) = plan.levels[index].graph.bounds
                var graph = PlanGraph(level: layout.levels[index])
                graph.scale(width: high.x - low.x, depth: high.z - low.z)
                return graph.sizeIssues().isEmpty
            }
        }
    }

    // MARK: Colours

    var finishRoom: PlanRoom? { finishPoint.flatMap { point in graph.rooms().first { $0.contains(point) } } }
    var finish: String { plan.finish(finishPart, in: finishRoom, level: level) }
    var canRevertFinish: Bool { beforeFinish.map { $0 != plan } ?? false }

    func chooseFinish(_ part: FinishPart, at point: Point?) {
        isChoosingFinish = true
        let rooms = graph.rooms(), room = point.flatMap { point in rooms.first { $0.contains(point) } }
        let isWet = room.map { graph.kind(of: $0, among: rooms) == .bathroom } ?? false
        (finishPart, finishPoint) = (part == .floor && isWet ? .tile : part, point)
    }

    func setFinish(_ id: String) { change { [finishPart, finishRoom, level] in $0.setFinish(finishPart, id, in: finishRoom, level: level) } }
    func spreadFinish() { change { [finishPart, finish, level] in $0.setFinish(finishPart, finish, in: nil, level: level) } }

    func use(_ set: TileSet) {
        change { [finishRoom, level] in
            for (part, id) in [(FinishPart.tile, set.floor), (.wallTile, set.walls), (.accent, set.accent)] { $0.setFinish(part, id, in: finishRoom, level: level) }
        }
    }

    func use(_ finishes: Finishes) {
        change {
            $0.finishes = finishes
            $0.roomFinishes = []
        }
    }

    func revertFinish() {
        guard let before = beforeFinish else { return }
        change { $0 = before }
    }

    func keepColor(_ hex: String) {
        ownColors = Array(([hex] + ownColors.filter { $0 != hex }).prefix(Self.ownColorLimit))
        store.ownColors = ownColors
    }

    private static let ownColorLimit = 12

    // Furniture moved with a finger in the 3D view.
    func grab(_ point: Point) -> Bool {
        guard isEditing, let item = items.last(where: { !$0.kind.isFlat && $0.contains(point) }) ?? items.last(where: { $0.contains(point) }) else { return false }
        carried = (item.id, item.position - point)
        selection = .item(item.id)
        beginDrag()
        return true
    }

    func carry(to point: Point) {
        guard let carried else { return }
        drag { $0.move(carried.id, to: point + carried.offset) }
    }

    func drop() {
        carried = nil
        endDrag()
    }

    func furnish() {
        change { [level, openEdges] in
            let graph = $0.levels[level].graph
            $0.levels[level].items = FlatStager.furnish(graph, open: openEdges)
        }
    }
    func clearFurniture() { change { [level] in $0.levels[level].items = [] } }
    func reset() {
        level = 0
        change { [layout, openEdges] in
            let sides = $0.sides
            $0 = FlatPlan(layout: layout, open: openEdges)
            $0.fit(layout, sides: sides, open: openEdges)
        }
    }
}

// One JSON file with every edited flat.
@MainActor
final class PlanArchive {
    private let url = URL.applicationSupportDirectory.appending(path: "plans.json")
    private lazy var plans: [String: FlatPlan] = (try? JSONDecoder().decode([String: FlatPlan].self, from: Data(contentsOf: url))) ?? [:]

    func plan(for key: String) -> FlatPlan? { plans[key] }

    func save(_ plan: FlatPlan, for key: String) {
        guard !key.isEmpty, plans[key] != plan else { return }
        plans[key] = plan
        guard let data = try? JSONEncoder().encode(plans) else { return }
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
