import BinoCore
import Foundation
import Observation

enum MainSheet: String, Identifiable {
    case more, settings, catalog, facade, filters, materials, share, compare

    var id: Self { self }
}

enum BoardStyle: CaseIterable { case house, grid }

@MainActor
@Observable
final class MainViewModel {
    var role: Role { didSet { store.role = role } }
    var mode: AppMode {
        didSet {
            store.mode = mode
            if mode != .construction { stopSimulation() }
            if mode == .apartment, selectedNumber == nil { selectFirstFree() }
        }
    }
    var sheet: MainSheet?
    var boardStyle = BoardStyle.house
    var filter = UnitFilter()
    var light: LightOptions { didSet { store.light = light } }
    var selectedNumber: Int? { didSet { store.unit = selectedNumber } }

    var config: ProjectConfig {
        didSet {
            guard config != oldValue else { return }
            store.config = config
            if config.building != oldValue.building { compared = [] }
            if config.typeID != oldValue.typeID { (selectedNumber, filter) = (nil, UnitFilter()) }
            replan()
        }
    }
    var financing: Financing {
        didSet {
            store.financing = financing
            replan()
        }
    }
    var risks: Set<Risk> {
        didSet {
            store.risks = risks
            replan()
        }
    }

    private(set) var plan: ProjectPlan
    // Months with a fraction, so the simulation can move smoothly.
    private(set) var position: Double
    private(set) var isSimulating = false

    @ObservationIgnored private let startYear: Int
    @ObservationIgnored private let store: ProjectStore
    @ObservationIgnored private var simulation: Task<Void, Never>?

    init(store: ProjectStore = ProjectStore(), now: Date = .now) {
        self.store = store
        startYear = Timeline.calendar.component(.year, from: now)
        let plan = ProjectPlan(config: store.config, financing: store.financing, risks: store.risks, startYear: startYear)
        self.plan = plan
        config = store.config
        financing = store.financing
        risks = store.risks
        role = store.role
        light = store.light
        mode = store.mode
        position = Double(plan.timeline.clamped(store.month ?? plan.schedule.handoverMonth))
        selectedNumber = store.unit.flatMap { number in plan.house.space(number) != nil ? number : nil }
        if mode == .apartment, selectedNumber == nil { selectFirstFree() }
        #if DEBUG
        sheet = UserDefaults.standard.string(forKey: "sheet").flatMap(MainSheet.init)
        compared = (UserDefaults.standard.string(forKey: "compared") ?? "").split(separator: ",").compactMap { Int($0) }
        #endif
    }

    // MARK: Timeline

    var month: Int { plan.timeline.clamped(Int(position.rounded(.down))) }
    var timeline: Timeline { plan.timeline }
    var state: TimelineState { plan.state(at: month) }

    var sliderValue: Double {
        get { position }
        set {
            stopSimulation()
            show(month: Int(newValue.rounded()))
        }
    }

    var monthText: String { Strings.TimelineBar.month(month) }
    var dateText: String { Strings.TimelineBar.date(timeline.date(at: month)) }
    var phaseText: String { Strings.TimelineBar.phase(timeline.phase(at: month)) }

    func moveMonth(by offset: Int) {
        stopSimulation()
        show(month: month + offset)
    }

    // The show moves the months by itself and leaves the saved month alone.
    func present(position: Double) { self.position = min(max(position, 0), Double(timeline.lastMonth)) }

    private func show(month: Int) {
        position = Double(timeline.clamped(month))
        store.month = self.month
    }

    // MARK: Project

    var type: HouseType { plan.house.type }

    var floors: Int {
        get { plan.house.maxFloors }
        set { config.maxFloors = newValue }
    }

    var floorRange: ClosedRange<Int>? {
        guard case .adjustable(let range) = type.floors else { return nil }
        return range
    }

    func choose(_ type: HouseType) {
        guard type.id != config.typeID else { return }
        let isFinished = month >= plan.schedule.handoverMonth
        config = ProjectConfig(type: type)
        if isFinished { show(month: plan.schedule.handoverMonth) }
    }

    var glass: GlassTint {
        get { config.look.glass ?? type.look.glass ?? .clear }
        set { config.look.glass = newValue }
    }

    // Common walls on the floors that change their purpose go back to the middle.
    var officeFloors: Int {
        get { config.officeFloors ?? 0 }
        set {
            var new = config
            new.officeFloors = newValue == 0 ? nil : newValue
            let low = max(1 + DemoRates.officeFloors, plan.house.offices.map(\.floor).max() ?? 0)
            new.borders = new.borders.map { $0.filter { $0.floor > low } }.flatMap { $0.isEmpty ? nil : $0 }
            config = new
        }
    }

    // The flat and its neighbours get the new common walls.
    func share(_ unit: BinoCore.Unit, sides: FlatSides) {
        let house = plan.house
        var new = config
        if abs(house.gain(of: unit, at: .right) - sides.right) > 1e-6 { new.setBorder(after: unit, area: sides.right) }
        if abs(house.gain(of: unit, at: .left) - sides.left) > 1e-6, let left = house.neighbour(of: unit, at: .left) { new.setBorder(after: left, area: -sides.left) }
        config = new
    }

    func resetLook() { config = ProjectConfig(type: type) }

    private func replan() {
        plan = ProjectPlan(config: config, financing: financing, risks: risks, startYear: startYear)
        position = min(position, Double(timeline.lastMonth))
        if let number = selectedNumber, plan.house.space(number) == nil { selectedNumber = nil }
    }

    // MARK: Construction

    // From an empty plot to the finished house.
    func build(reduceMotion: Bool) {
        mode = .construction
        show(month: 0)
        if !isSimulating { toggleSimulation(reduceMotion: reduceMotion) }
    }

    func toggle(_ risk: Risk) { risks.formSymmetricDifference([risk]) }

    func toggleSimulation(reduceMotion: Bool) {
        if isSimulating { return stopSimulation() }
        isSimulating = true
        if month >= plan.schedule.handoverMonth { position = 0 }
        simulation = Task { [weak self] in
            let clock = ContinuousClock()
            var last = clock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: reduceMotion ? Motion.simulationMonth : Motion.simulationFrame)
                guard let self, !Task.isCancelled else { return }
                let now = clock.now
                let months = reduceMotion ? 1 : (now - last) / Motion.simulationMonth
                last = now
                let end = Double(self.plan.schedule.handoverMonth)
                self.position = min(self.position + months, end)
                if self.position >= end { return self.stopSimulation() }
            }
        }
    }

    func stopSimulation() {
        guard isSimulating else { return }
        simulation?.cancel()
        simulation = nil
        isSimulating = false
        show(month: month)
    }

    // MARK: Sales

    var units: [BoardUnit] { plan.units(at: month) }
    var offices: [BoardUnit] { plan.offices(at: month) }
    var spaces: [BoardUnit] { units + offices }
    var selectedUnit: BoardUnit? { spaces.first { $0.unit.number == selectedNumber } }

    // Nothing is chosen on the first launch: a free flat above the neighbours has the best view.
    // In a glass house the corners show two sides at once.
    func selectFirstFree() {
        let height = Double(plan.house.maxFloors) * 0.64, free = units.filter { $0.status == .free }
        let choice = free.isEmpty ? units : free, corners = type.isGlass ? choice.filter { !plan.house.openEdges(of: $0.unit).isEmpty } : []
        selectedNumber = (corners.isEmpty ? choice : corners).min { abs(Double($0.unit.floor) - height) < abs(Double($1.unit.floor) - height) }?.unit.number
    }

    // MARK: Comparing

    static let compareLimit = 3
    private(set) var compared: [Int] = []
    var comparedUnits: [BoardUnit] { compared.compactMap { number in spaces.first { $0.unit.number == number } } }

    func toggleCompared(_ number: Int) {
        if compared.contains(number) { compared.removeAll { $0 == number } } else { compared = Array((compared + [number]).suffix(Self.compareLimit)) }
    }

    func compare(_ number: Int) {
        if !compared.contains(number) { toggleCompared(number) }
        sheet = .compare
    }

    // Free flats of about the same size first.
    var suggestedUnits: [BoardUnit] {
        let size = comparedUnits.last?.area ?? selectedUnit?.area ?? 60
        let free = units.filter { $0.status == .free && !compared.contains($0.unit.number) }.sorted { (abs($0.area - size), $0.price) < (abs($1.area - size), $1.price) }
        return Array((free.isEmpty ? units.filter { !compared.contains($0.unit.number) } : free).prefix(4))
    }

    func winterSun(_ unit: BinoCore.Unit) -> Int {
        let date = date(.december)
        return Insolation.minutes(year: date.year, month: date.month, day: date.day, azimuths: plan.house.windowAzimuths(of: unit), floor: unit.floor)
    }

    var apartmentKey: String { selectedNumber.flatMap(plan.house.space).map { ApartmentViewModel.key($0, typeID: config.typeID) } ?? "" }

    // MARK: Scene

    func sceneInput(graphics: GraphicsFeatures, neighbours: NeighbourMode, apartment: ApartmentViewModel) -> SceneInput {
        let units = spaces, isInside = mode == .apartment
        let sun = isInside ? sun(apartment) : outsideSun
        var light = light
        if isInside { light.isEvening = sun.elevation <= 2 } else if sun.elevation <= 2 { light.isEvening = true }
        return SceneInput(
            config: config, progress: BuildProgress(month: position, schedule: plan.schedule), treeAge: state.treeAge, sun: sun,
            season: date(.timeline).month, light: light, board: mode == .sales ? paint(units) : nil, selected: isInside || mode == .sales ? selectedNumber : nil,
            sold: Set(units.lazy.filter { $0.status == .sold }.map(\.unit.number)), focus: focus, graphics: graphics, neighbours: neighbours,
            interior: isInside ? interior(apartment) : nil
        )
    }

    private func interior(_ apartment: ApartmentViewModel) -> InteriorInput? {
        guard let number = selectedNumber, apartment.unit?.number == number else { return nil }
        let view: InteriorInput.View = switch apartment.tab {
        case .walk, .sun, .finish: apartment.isChoosingFinish ? .finish(apartment.finishPart) : .walk
        case .plan: .plan
        case .view: .window(floor: apartment.viewFloor)
        }
        return InteriorInput(unit: number, plan: apartment.plan, level: apartment.level, ceiling: apartment.layout.ceiling, view: view, isGlass: type.isGlass, openEdges: apartment.openEdges)
    }

    // MARK: Sun in the flat

    private func date(_ day: SunDay) -> (year: Int, month: Int, day: Int) {
        let now = Timeline.calendar.dateComponents([.year, .month], from: timeline.date(at: month)), year = now.year ?? startYear
        return switch day {
        case .timeline: (year, now.month ?? 3, 15)
        case .march: (year, 3, 21)
        case .june: (year, 6, 21)
        case .december: (year, 12, 21)
        }
    }

    private var outsideSun: SunPosition { sun(minutes: light.minutes) }

    // Lamps are on after sunset and whenever the evening is switched on by hand.
    var isEvening: Bool { light.isEvening || (mode != .apartment && outsideSun.elevation <= 2) }

    static let lateHour = 1_230.0

    func toggleEvening() {
        let isOn = isEvening
        light.isEvening = !isOn
        if isOn, outsideSun.elevation <= 2 { light.minutes = LightOptions().minutes }
    }

    private func sun(minutes: Double, day: SunDay = .timeline) -> SunPosition {
        let date = date(day)
        return SunPosition(year: date.year, month: date.month, day: date.day, minutes: minutes)
    }

    private func sun(_ apartment: ApartmentViewModel) -> SunPosition { sun(minutes: apartment.sunMinutes, day: apartment.sunDay) }

    func isDark(_ apartment: ApartmentViewModel) -> Bool { sun(apartment).elevation <= 2 }

    func isSunInWindow(_ apartment: ApartmentViewModel) -> Bool {
        guard let unit = apartment.unit else { return false }
        return Insolation.isLit(sun(apartment), azimuths: plan.house.windowAzimuths(of: unit), floor: unit.floor + apartment.level)
    }

    func sunMinutes(_ apartment: ApartmentViewModel) -> Int {
        guard let unit = apartment.unit else { return 0 }
        let date = date(apartment.sunDay)
        return Insolation.minutes(
            year: date.year, month: date.month, day: date.day, azimuths: plan.house.windowAzimuths(of: unit), floor: unit.floor + apartment.level
        )
    }

    // Direct sun on the shortest day for the chosen floor, with the reason.
    func winterSunReason(_ apartment: ApartmentViewModel) -> String {
        guard let unit = apartment.unit else { return "" }
        let date = date(.december)
        func minutes(hasNeighbour: Bool) -> Int {
            Insolation.minutes(
                year: date.year, month: date.month, day: date.day, azimuths: plan.house.windowAzimuths(of: unit), floor: apartment.viewFloor, hasNeighbour: hasNeighbour
            )
        }
        return Strings.Apartment.winterSun(minutes(hasNeighbour: true), open: minutes(hasNeighbour: false))
    }

    // The interior is shown even while the floor is still being built.
    var isFlatBuilt: Bool { month >= plan.schedule.handoverMonth }

    private func paint(_ units: [BoardUnit]) -> BoardPaint {
        BoardPaint(
            sold: Set(units.lazy.filter { $0.status == .sold }.map(\.unit.number)),
            reserved: Set(units.lazy.filter { $0.status == .reserved }.map(\.unit.number)),
            shown: Set(units.lazy.filter(filter.matches).map(\.unit.number))
        )
    }

    private var focus: SceneFocus {
        switch mode {
        case .project: .house
        case .construction: .construction
        case .sales: selectedNumber.map(SceneFocus.unit) ?? .sales
        case .apartment: selectedNumber.map(SceneFocus.unit) ?? .house
        }
    }
}
