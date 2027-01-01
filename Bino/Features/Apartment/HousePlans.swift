import BinoCore
import SwiftUI

// «Дом», «Этаж», «Квартира»: one plan seen from three distances.
struct ScopeMenu: View {
    @Bindable var apartment: ApartmentViewModel

    var body: some View {
        ChoiceBar(options: PlanScope.allCases, selection: $apartment.scope, title: Strings.Plan.scope)
            .glassPanel()
    }
}

extension SpacePurpose {
    func fill(_ theme: Theme) -> Color {
        switch self {
        case .flat: theme.surface
        case .office: theme.accent.opacity(Metrics.roomTint)
        case .shop: theme.gold.opacity(Metrics.roomTint)
        case .technical: theme.muted
        }
    }

    var symbol: String {
        switch self {
        case .flat: "bed.double"
        case .office: "briefcase"
        case .shop: "bag"
        case .technical: "gearshape"
        }
    }
}

// Section of the house: every storey with its purpose.
struct HousePlanView: View {
    @Environment(\.theme) private var theme
    let model: MainViewModel
    let apartment: ApartmentViewModel

    var body: some View {
        let house = model.plan.house, spaces = Dictionary(grouping: house.spaces) { Key(part: $0.part, floor: $0.floor) }
        FloorJumps(floors: house.maxFloors, start: model.selectedUnit?.unit.floor) {
            HStack(alignment: .bottom, spacing: Metrics.Space.xs) {
                VStack(alignment: .trailing, spacing: Metrics.Space.xs) {
                    ForEach((1...house.maxFloors).reversed(), id: \.self) { floor in
                        Text("\(floor)").font(Typography.detail).foregroundStyle(theme.textSecondary).frame(height: Metrics.storey).id(FloorMark(floor: floor))
                    }
                }
                .accessibilityHidden(true)
                if house.isTower {
                    VStack(spacing: Metrics.Space.xs) {
                        ForEach((1...house.maxFloors).reversed(), id: \.self) { floor in
                            if let part = house.parts.first(where: { $0.topFloor >= floor }) { row(part, floor, spaces[Key(part: part.id, floor: floor)] ?? [], in: house) }
                        }
                    }
                    .frame(width: Metrics.houseColumn)
                }
                ForEach(house.isTower ? [] : house.parts) { part in
                    VStack(spacing: Metrics.Space.xs) {
                        ForEach((1...part.topFloor).reversed(), id: \.self) { floor in
                            if floor > part.baseFloor {
                                row(part, floor, spaces[Key(part: part.id, floor: floor)] ?? [], in: house)
                            } else {
                                Color.clear.frame(height: Metrics.storey)
                            }
                        }
                    }
                    .frame(width: max(Metrics.touchTarget, min(Metrics.houseColumn, part.width * 5)))
                }
            }
            .padding(Metrics.Space.m)
        }
        .planCard()
    }

    private struct Key: Hashable { let part: Int, floor: Int }

    private func row(_ part: HousePart, _ floor: Int, _ units: [BinoCore.Unit], in house: House) -> some View {
        let purpose = house.purpose(of: part, floor: floor), isHere = units.contains { $0.number == model.selectedNumber }
        let shape = RoundedRectangle(cornerRadius: Metrics.cellRadius, style: .continuous)
        return Button {
            apartment.showFloor(floor, of: part.id)
        } label: {
            HStack(spacing: Metrics.Space.xs) {
                Image(systemName: purpose.symbol)
                if !units.isEmpty { Text("\(units.count)") }
            }
            .font(Typography.caption)
            .frame(maxWidth: .infinity, minHeight: Metrics.storey, maxHeight: Metrics.storey)
            .background(purpose.fill(theme), in: shape)
            .overlay { shape.strokeBorder(isHere ? theme.accentText : theme.line, lineWidth: isHere ? Metrics.selectionLine : Metrics.hairline) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(Strings.Plan.floor(floor)), \(Strings.Plan.purpose(purpose)) \(units.isEmpty ? "" : "\(units.count)")")
    }
}

// One storey from above: flats, offices, corridor and lifts. North is up.
struct FloorPlanView: View {
    @Environment(\.theme) private var theme
    let model: MainViewModel
    let apartment: ApartmentViewModel

    var body: some View {
        if let place = apartment.place(in: model.plan.house) {
            let plan = FloorPlan(house: model.plan.house, part: place.part, floor: place.floor)
            let items = Dictionary(uniqueKeysWithValues: model.spaces.filter { $0.unit.floor == place.floor }.map { ($0.id, $0) })
            GeometryReader { frame in
                let map = Map(plan: plan, size: frame.size)
                ZStack {
                    Canvas { context, _ in draw(plan, items, map, context) }
                        .accessibilityHidden(true)
                    ForEach(plan.spaces) { space in
                        let box = map.rect(space.box)
                        Button { open(space.unit) } label: { caption(items[space.id], in: box.size) }
                            .buttonStyle(.plain)
                            .position(x: box.midX, y: box.midY)
                    }
                    if plan.spaces.isEmpty {
                        let purpose = model.plan.house.purpose(of: place.part, floor: place.floor)
                        Label(Strings.Plan.purpose(purpose), systemImage: purpose.symbol).font(Typography.control)
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                Label { Text(Strings.Plan.north) } icon: { Image(systemName: "arrow.up").rotationEffect(.degrees(plan.rotation)) }.font(Typography.caption).foregroundStyle(theme.textSecondary)
            }
            .padding(Metrics.Space.m)
            .planCard()
        }
    }

    private func open(_ unit: BinoCore.Unit) {
        model.selectedNumber = unit.number
        apartment.scope = .flat
    }

    private struct Map {
        let scale: Double
        let centre: CGPoint

        init(plan: FloorPlan, size: CGSize) {
            scale = max(min((size.width - Metrics.Space.l) / plan.width, (size.height - Metrics.Space.l) / plan.depth), 1)
            centre = CGPoint(x: size.width / 2, y: size.height / 2)
        }

        func rect(_ box: PlanBox) -> CGRect {
            let low = point(Point(box.x.lowerBound, box.z.lowerBound)), high = point(Point(box.x.upperBound, box.z.upperBound))
            return CGRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)
        }

        func point(_ point: Point) -> CGPoint { CGPoint(x: centre.x + point.x * scale, y: centre.y + point.z * scale) }
    }

    @ViewBuilder
    private func caption(_ item: BoardUnit?, in size: CGSize) -> some View {
        if let item {
            VStack(spacing: 0) {
                HStack(spacing: Metrics.Space.xs) {
                    Text(verbatim: "\(item.unit.shownNumber)").font(Typography.control)
                    Image(systemName: item.status.symbol).font(Typography.planLabel)
                }
                Text(Formats.area(item.area)).font(Typography.planLabel)
            }
            .minimumScaleFactor(Typography.tightScale)
            .lineLimit(1)
            .padding(.horizontal, Metrics.Space.xs)
            .background(theme.surface.opacity(Metrics.furnitureOpacity), in: RoundedRectangle(cornerRadius: Metrics.cellRadius, style: .continuous))
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Strings.Sales.spoken(item))
        }
    }

    private func draw(_ plan: FloorPlan, _ items: [Int: BoardUnit], _ map: Map, _ context: GraphicsContext) {
        let whole = map.rect(PlanBox(x: (-plan.width / 2)...(plan.width / 2), z: (-plan.depth / 2)...(plan.depth / 2)))
        guard !plan.spaces.isEmpty else {
            context.fill(Path(whole), with: .color(SpacePurpose.shop.fill(theme)))
            return context.stroke(Path(whole), with: .color(theme.text), lineWidth: Metrics.selectionLine)
        }
        context.fill(Path(whole), with: .color(theme.muted))
        for space in plan.spaces {
            let path = Path(map.rect(space.box)), isHere = space.unit.number == model.selectedNumber
            context.fill(path, with: .color(items[space.id]?.status == .free ? theme.surface : theme.muted))
            if space.unit.purpose == .office { context.fill(path, with: .color(SpacePurpose.office.fill(theme))) }
            if isHere { context.fill(path, with: .color(theme.accent.opacity(Metrics.warningOpacity))) }
            drawRooms(space, map, context)
        }
        for space in plan.spaces { context.stroke(Path(map.rect(space.box)), with: .color(theme.text), lineWidth: Metrics.chartLine) }
        if let core = plan.core {
            let box = map.rect(core)
            context.fill(Path(box), with: .color(theme.line))
            context.stroke(Path(box), with: .color(theme.text), lineWidth: Metrics.hairline)
            guard plan.lifts > 2 else {
                context.draw(Text(Image(systemName: "arrow.up.arrow.down")).font(Typography.caption).foregroundStyle(theme.text), at: CGPoint(x: box.midX, y: box.midY))
                context.stroke(Path(whole), with: .color(theme.text), lineWidth: Metrics.selectionLine)
                return
            }
            drawLifts(plan.lifts, in: box, context)
        }
        context.stroke(Path(whole), with: .color(theme.text), lineWidth: Metrics.selectionLine)
    }

    // Two rows of shafts with a hall between them.
    private func drawLifts(_ count: Int, in box: CGRect, _ context: GraphicsContext) {
        let columns = (count + 1) / 2, side = min(box.width / CGFloat(columns + 1), box.height / 3)
        for index in 0..<count {
            let isLow = index >= columns, x = box.midX + (CGFloat(index % columns) - CGFloat(columns - 1) / 2) * side, y = isLow ? box.maxY - side : box.minY
            let shaft = CGRect(x: x - side / 2, y: y, width: side, height: side)
            var cross = Path()
            cross.addLines([shaft.origin, CGPoint(x: shaft.maxX, y: shaft.maxY)])
            cross.addLines([CGPoint(x: shaft.maxX, y: shaft.minY), CGPoint(x: shaft.minX, y: shaft.maxY)])
            context.fill(Path(shaft), with: .color(theme.surface))
            context.stroke(Path(shaft), with: .color(theme.text), lineWidth: Metrics.hairline)
            context.stroke(cross, with: .color(theme.textSecondary), lineWidth: Metrics.hairline)
        }
    }

    // Inner walls and windows, turned to the side the flat looks at.
    private func drawRooms(_ space: FloorPlan.Space, _ map: Map, _ context: GraphicsContext) {
        guard let graph = apartment.plan(of: space.unit)?.levels.first.map({ model.type.isGlass ? $0.graph.glazed(model.plan.house.openEdges(of: space.unit)) : $0.graph }) else { return }
        let (low, high) = graph.bounds, size = (x: high.x - low.x, z: high.z - low.z), box = space.box
        let across = space.unit.side == .west || space.unit.side == .east
        let room = (x: box.x.upperBound - box.x.lowerBound, z: box.z.upperBound - box.z.lowerBound)
        let ratio = across ? (room.z / size.x) / (room.x / size.z) : (room.x / size.x) / (room.z / size.z)
        guard (0.3...3.4).contains(ratio) else { return }
        func place(_ point: Point) -> CGPoint {
            let x = (point.x - low.x) / size.x - 0.5, z = (point.z - low.z) / size.z - 0.5
            let turned = switch space.unit.side {
            case .south: Point(x, z)
            case .north: Point(-x, -z)
            case .west: Point(-z, x)
            case .east: Point(z, -x)
            }
            return map.point(box.centre + Point(turned.x * room.x, turned.z * room.z))
        }
        func line(_ a: Point, _ b: Point) -> Path {
            var path = Path()
            path.addLines([place(a), place(b)])
            return path
        }
        for wall in graph.walls where !wall.isOuter {
            let segment = graph.segment(wall)
            context.stroke(line(segment.start, segment.end), with: .color(theme.textSecondary), lineWidth: Metrics.hairline)
        }
        for opening in graph.openings {
            guard let wall = graph.wall(opening.wall) else { continue }
            let segment = graph.segment(wall), half = opening.width / 2 / segment.length
            let path = line(segment.point(at: opening.position - half), segment.point(at: opening.position + half))
            context.stroke(path, with: .color(opening.kind == .window ? theme.accentText : theme.surface), lineWidth: opening.kind == .window ? Metrics.selectionLine * 1.6 : Metrics.chartLine)
        }
    }
}

// Title, floor and entrance under the plans of the house and of a storey.
struct ScopePanel: View {
    @Environment(\.theme) private var theme
    let model: MainViewModel
    let apartment: ApartmentViewModel

    var body: some View {
        let house = model.plan.house
        if apartment.scope == .house {
            HStack(spacing: Metrics.Space.s) {
                PanelTitle(title: model.type.name, detail: Strings.Plan.houseHint)
                Button(Strings.Bill.short) { model.sheet = .materials }.buttonStyle(.pill)
            }
            HStack(spacing: Metrics.Space.m) {
                ForEach(areas(house), id: \.purpose) { item in
                    Label("\(Formats.number(item.area)) м²", systemImage: item.purpose.symbol)
                        .accessibilityLabel("\(Strings.Plan.purpose(item.purpose)), \(Formats.number(item.area)) м²")
                        .padding(.horizontal, Metrics.Space.s)
                        .padding(.vertical, Metrics.Space.xs)
                        .background(item.purpose == .flat ? theme.muted : item.purpose.fill(theme), in: Capsule())
                }
                Spacer(minLength: 0)
            }
            .font(Typography.caption)
            .lineLimit(1)
        } else if let place = apartment.place(in: house) {
            let units = FloorPlan(house: house, part: place.part, floor: place.floor).spaces.map(\.unit)
            PanelTitle(
                title: Strings.Plan.floor(place.floor) + (house.parts.count > 1 && !house.isTower ? units.first.map { ", \(Strings.Sales.block($0, in: house).lowercased())" } ?? "" : ""),
                detail: units.isEmpty ? Strings.Plan.purpose(house.purpose(of: place.part, floor: place.floor)) : "\(Strings.Plan.purpose(house.purpose(of: place.part, floor: place.floor))) \(units.count) · \(Formats.area(units.reduce(0) { $0 + house.area(of: $1) }))"
            )
            HStack(spacing: Metrics.Space.s) {
                StepPill(
                    title: Strings.Plan.scope(.floor),
                    value: Binding { place.floor } set: { floor in apartment.showFloor(floor, of: house.isTower ? house.parts.first { $0.topFloor >= floor }?.id ?? 0 : place.part.id) },
                    range: house.isTower ? 1...house.maxFloors : (place.part.baseFloor + 1)...place.part.topFloor
                )
                if house.parts.count > 1, !house.isTower {
                    StepPill(title: Strings.Sales.section, value: Binding { place.part.id + 1 } set: { apartment.showFloor(place.floor, of: $0 - 1) }, range: 1...house.parts.count)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func areas(_ house: House) -> [(purpose: SpacePurpose, area: Int)] {
        let total = { (list: [BinoCore.Unit]) in Int(list.reduce(0) { $0 + house.area(of: $1) }.rounded()) }
        return [(.flat, total(house.units)), (.office, total(house.offices)), (.shop, house.premises.map { $0.count * $0.area } ?? 0)].filter { $0.1 > 0 }
    }
}

// The common wall: what this flat wins, the neighbour loses.
struct AreaTools: View {
    @Environment(\.theme) private var theme
    let apartment: ApartmentViewModel

    var body: some View {
        if let edge = apartment.edge, let other = apartment.neighbour(at: edge) {
            VStack(alignment: .leading, spacing: Metrics.Space.xs) {
                HStack(spacing: Metrics.Space.s) {
                    Text(Formats.area(apartment.ownArea)).font(Typography.number).contentTransition(.numericText())
                    Spacer(minLength: 0)
                    if apartment.edges.count > 1 {
                        ChoiceBar(options: apartment.edges, selection: Binding { edge } set: { apartment.edge = $0 }) { side in
                            apartment.neighbour(at: side).map { Strings.Plan.side(side, $0) } ?? ""
                        }
                        .background(theme.muted, in: Capsule())
                    } else {
                        Text(Strings.Plan.side(edge, other)).font(Typography.control)
                    }
                }
                AreaSlider(apartment: apartment, edge: edge)
                Label(caption(edge, other), systemImage: apartment.stop == nil ? "arrow.left.and.right" : "exclamationmark.triangle.fill")
                    .font(Typography.detail)
                    .foregroundStyle(apartment.stop == nil ? theme.textSecondary : theme.text)
                    .lineLimit(2, reservesSpace: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Label(Strings.Plan.noNeighbour, systemImage: "lock")
                .font(Typography.detail)
                .foregroundStyle(theme.textSecondary)
        }
    }

    private func caption(_ edge: PlanEdge, _ other: BinoCore.Unit) -> String {
        if let stop = apartment.stop { return Strings.Plan.stop(stop, neighbour: other) }
        let now = apartment.neighbourArea(at: edge), before = now + apartment.plan.sides[edge]
        return abs(now - before) < 0.01 ? Strings.Plan.still(other, now) : Strings.Plan.change(other, from: before, to: now)
    }
}

private struct AreaSlider: View {
    let apartment: ApartmentViewModel
    let edge: PlanEdge
    // The scale stands still while the finger is down.
    @State private var start: (sides: Double, range: ClosedRange<Double>)?

    var body: some View {
        let now = apartment.plan.sides[edge], range = start?.range ?? scale(now)
        Slider(value: Binding { now } set: { move(to: $0, from: now) }, in: range, step: BorderLimit.step) {
            Text(Strings.Plan.area)
        } onEditingChanged: { isDown in
            if isDown {
                start = (now, scale(now))
                apartment.beginDrag()
            } else {
                apartment.endDrag()
                start = nil
            }
        }
        .accessibilityValue(Formats.area(apartment.ownArea))
    }

    // A step past the limits, so the reason to stop can be felt and read.
    private func scale(_ now: Double) -> ClosedRange<Double> {
        let range = apartment.limits[edge]?.range ?? -1...1
        return (now + range.lowerBound - 2 * BorderLimit.step)...(now + range.upperBound + 2 * BorderLimit.step)
    }

    private func move(to value: Double, from now: Double) {
        guard abs(value - now) > 0.01 else { return }
        if let start { return apartment.dragSide(edge, by: value - start.sides) }
        apartment.beginDrag()
        apartment.dragSide(edge, by: value - now)
        apartment.endDrag()
    }
}

struct MaterialsSheet: View {
    @Environment(\.theme) private var theme
    let model: MainViewModel
    let apartment: ApartmentViewModel
    @State private var isHouse: Bool?

    var body: some View {
        let hasFlat = model.mode == .apartment && apartment.unit != nil
        let showsHouse = isHouse ?? !(hasFlat && apartment.scope == .flat)
        let bill = showsHouse ? FinishBill(house: model.plan.house) : apartment.bill
        let area = showsHouse ? model.plan.house.spaces.reduce(0) { $0 + model.plan.house.area(of: $1) } : apartment.ownArea
        SheetFrame(title: Strings.Bill.title) {
            if hasFlat {
                Section {
                    Picker(Strings.Bill.title, selection: Binding { showsHouse } set: { isHouse = $0 }) {
                        Text(apartment.unit.map(Strings.Sales.title) ?? "").tag(false)
                        Text(Strings.Plan.scope(.house)).tag(true)
                    }
                    .pickerStyle(.segmented)
                }
            }
            Section {
                ForEach(bill.lines) { line in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(Strings.Bill.item(line.item))
                            Text(detail(line.item, isHouse: showsHouse)).font(Typography.detail).foregroundStyle(theme.textSecondary)
                        }
                        Spacer(minLength: Metrics.Space.s)
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(Strings.Bill.quantity(line))
                            Text(Formats.shortMoney(line.cost)).font(Typography.detail).foregroundStyle(theme.textSecondary)
                        }
                        .monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Section {
                InfoRow(title: Strings.Bill.total, value: Formats.shortMoney(bill.total))
                if area > 0 { InfoRow(title: Strings.Bill.perMetre, value: Formats.money(Money(somoni: Int64(Double(bill.total.somoni) / area)))) }
            } footer: {
                SectionHeader(text: Strings.Bill.note)
            }
        }
        .presentationDetents([.medium, .large])
    }

    // In a flat the line names what was chosen for this surface.
    private func detail(_ item: BillItem, isHouse: Bool) -> String {
        let rate = Strings.Bill.rate(item)
        guard !isHouse else { return rate }
        let finishes = apartment.plan.finishes
        let id: String? = switch item {
        case .floor: finishes.floor
        case .floorTile: finishes.tile
        case .wallTile: finishes.wallTile
        case .paint: finishes.walls
        case .ceiling: finishes.ceiling
        default: nil
        }
        return id.map { "\(Materials.material($0).title) · \(rate)" } ?? rate
    }
}

private extension View {
    func planCard() -> some View {
        glassPanel(in: RoundedRectangle(cornerRadius: Metrics.Radius.panel, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: Metrics.Radius.panel, style: .continuous))
            .dynamicTypeSize(...Typography.barLimit)
    }
}
