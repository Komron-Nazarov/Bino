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
    mutating func move(_ id: Int, to target: Point) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].position = Point(
            (target.x / PlanGraph.grid).rounded() * PlanGraph.grid, (target.z / PlanGraph.grid).rounded() * PlanGraph.grid
        )
    }
}

struct FlatPlan: Equatable, Codable {
    var levels: [FlatLevel]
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

    init(layout: Layout) {
        levels = layout.levels.map { level in
            let graph = PlanGraph(level: level)
            return FlatLevel(graph: graph, items: FlatStager.furnish(graph))
        }
    }

    // Flats saved with the untouched standard set get the new one.
    mutating func restage() {
        for index in levels.indices where levels[index].items == Furnisher.furnish(levels[index].graph) {
            levels[index].items = FlatStager.furnish(levels[index].graph)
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

    func open(_ unit: BinoCore.Unit?, typeID: String) {
        guard let unit, let layout = Layouts.layout(unit.layoutID) else { return }
        let key = "\(typeID)-\(unit.number)"
        guard key != self.key else { return }
        finishEditing()
        self.key = key
        self.unit = unit
        viewFloor = unit.floor
        self.layout = layout
        level = 0
        selection = nil
        tool = .select
        undoManager.removeAllActions()
        plan = archive.plan(for: key).flatMap { $0.levels.isEmpty ? nil : $0 } ?? FlatPlan(layout: layout)
        plan.restage()
        #if DEBUG
        // -tiles N lays one of the tile sets, -brush part opens the colours.
        if UserDefaults.standard.object(forKey: "tiles") != nil { use(TileSet.all[UserDefaults.standard.integer(forKey: "tiles") % TileSet.all.count]) }
        if let part = UserDefaults.standard.string(forKey: "brush").flatMap(FinishPart.init) { (finishPart, isChoosingFinish) = (part, true) }
        #endif
        refresh()
    }

    // MARK: Editing

    func startEditing() {
        guard !isEditing else { return }
        undoManager.removeAllActions()
        (canUndo, canRedo) = (false, false)
        (beforeEditing, selection, isEditing) = (plan, nil, true)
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
        let finishes = plan.finishes
        level = 0
        change {
            $0 = FlatPlan(layout: layout)
            $0.finishes = finishes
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
        change { [level] in
            let graph = $0.levels[level].graph
            $0.levels[level].items = FlatStager.furnish(graph)
        }
    }
    func clearFurniture() { change { [level] in $0.levels[level].items = [] } }
    func reset() {
        level = 0
        change { [layout] in $0 = FlatPlan(layout: layout) }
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
