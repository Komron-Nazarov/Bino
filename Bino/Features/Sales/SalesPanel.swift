import BinoCore
import SwiftUI

struct SalesPanel: View {
    @Environment(\.theme) private var theme
    @Bindable var model: MainViewModel
    let isOpen: Bool
    let onEnter: () -> Void

    var body: some View {
        if let unit = model.selectedUnit {
            UnitCard(item: unit, model: model, isOpen: isOpen, onEnter: onEnter)
        } else {
            overview
        }
    }

    private var overview: some View {
        VStack(spacing: Metrics.Space.m) {
            HStack(spacing: Metrics.Space.s) {
                PanelTitle(title: Strings.Sales.sold(model.state.soldUnits, of: model.plan.house.units.count), detail: isOpen ? message : short)
                Button(Strings.Sales.showFree) { model.selectFirstFree() }
                    .buttonStyle(.mainPill)
            }
            if isOpen {
                if message == nil { Stamp(cells: cells) }
                HStack(spacing: Metrics.Space.s) {
                    ChoiceBar(options: BoardStyle.allCases, selection: $model.boardStyle) {
                        $0 == .house ? Strings.Sales.onHouse : Strings.Sales.grid
                    }
                    .background(theme.muted, in: Shapes.track)
                    Button(Strings.Sales.filters) { model.sheet = .filters }
                        .buttonStyle(.pill)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var short: String { model.boardStyle == .house && model.state.floorsBuilt.contains { $0 > 0 } && model.filter == UnitFilter() ? Strings.Sales.hint : message ?? cells.map { "\($0.name.capitalizedFirst) \($0.value)" }.joined(separator: " · ") }

    private var message: String? {
        if model.boardStyle == .house, model.state.floorsBuilt.allSatisfy({ $0 == 0 }) { return Strings.Sales.notBuilt }
        if model.filter != UnitFilter() { return Strings.Sales.found(model.units.filter(model.filter.matches).count) }
        if model.role != .developer, !model.units.contains(where: { $0.status == .free }) { return Strings.Sales.empty }
        return nil
    }

    private var cells: [StampCell] {
        guard model.role == .developer else {
            let free = model.units.filter { $0.status == .free }
            return [
                StampCell(value: "\(free.count)", name: "свободно"),
                StampCell(value: Formats.shortMoney(free.map(\.price).min() ?? .zero), name: "цена от")
            ]
        }
        return [
            StampCell(value: "\(model.type.salesPace)", name: "темп в месяц, до"),
            StampCell(value: Formats.shortMoney(model.plan.cash.month(model.month).income), name: "за месяц")
        ]
    }
}

struct UnitCard: View {
    @Environment(\.theme) private var theme
    let item: BoardUnit
    let model: MainViewModel
    let isOpen: Bool
    let onEnter: () -> Void

    private var status: String {
        let part = model.plan.house.parts[item.unit.part], built = part.baseFloor + model.state.floorsBuilt[item.unit.part]
        return Strings.status(item.status) + (item.unit.floor > built ? ", \(Strings.Sales.floorNotBuilt)" : "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.Space.m) {
            HStack(spacing: Metrics.Space.s) {
                VStack(alignment: .leading, spacing: 0) {
                    PanelTitle(title: Strings.Sales.title(item.unit))
                    StatusLabel(status: item.status, text: status.capitalizedFirst)
                        .font(Typography.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(Typography.minimumScale)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Strings.Sales.spoken(item))
                .accessibilityAddTraits(.isHeader)
                Button { model.selectedNumber = nil } label: {
                    Image(systemName: Symbols.close)
                        .font(Typography.control)
                        .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                        .contentShape(Shapes.iconButton)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Strings.Sales.close)
                Button(Strings.Sales.open, action: onEnter)
                    .buttonStyle(.mainPill)
            }
            Stamp(cells: [
                StampCell(value: Formats.shortMoney(item.price), name: "цена"),
                StampCell(value: Formats.area(item.area), name: "площадь"),
                StampCell(value: "\(item.unit.floor)", name: "этаж")
            ])
            .accessibilityHidden(true)
            if isOpen {
                VStack(alignment: .leading, spacing: Metrics.Space.xs) {
                    // The stamp rounds millions.
                    if Formats.money(item.price) != Formats.shortMoney(item.price) { Text(Formats.money(item.price)).font(Typography.price) }
                    Text(Strings.Sales.place(item.unit, in: model.plan.house).capitalizedFirst)
                    Text("\(Strings.Sales.kind(item)) · \(Strings.sides(model.plan.house.windowSides(of: item.unit)))")
                }
                .font(Typography.detail)
                Button(Strings.Compare.title, systemImage: Symbols.compare) { model.compare(item.unit.number) }
                    .buttonStyle(.pill)
            }
        }
    }
}

struct SalesMore: View {
    let model: MainViewModel

    var body: some View {
        let state = model.state, cash = model.plan.cash
        Section {
            ForEach(UnitStatus.allCases, id: \.self) { status in
                HStack {
                    StatusLabel(status: status)
                    Spacer()
                    Text("\(model.units.filter { $0.status == status }.count)")
                        .monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            SectionHeader(text: Strings.Sales.legend)
        }
        if model.role == .developer {
            Section {
                InfoRow(title: Strings.Sales.pace, value: Strings.Sales.paceValue(model.type.salesPace))
                InfoRow(
                    title: Strings.Sales.revenue,
                    value: Formats.money(cash.months.prefix(state.month + 1).reduce(.zero) { $0 + $1.income })
                )
                InfoRow(title: Strings.Construction.revenue, value: Formats.money(cash.revenue))
                if let premises = model.plan.house.premises {
                    InfoRow(title: "Помещения", value: Strings.Sales.sold(min(state.soldPremises, premises.count), of: premises.count))
                }
                if !model.offices.isEmpty {
                    InfoRow(title: Strings.Project.offices, value: Strings.Sales.sold(model.offices.count { $0.status == .sold }, of: model.offices.count))
                }
            } footer: {
                SectionHeader(text: Strings.Construction.disclaimer)
            }
        }
    }
}

struct FilterSheet: View {
    @Bindable var model: MainViewModel

    var body: some View {
        let all = model.units
        let rooms = Set(all.map(\.rooms)).sorted()
        let sides = Side.allCases.filter { side in all.contains { $0.unit.facing == side } }
        let top = model.plan.house.maxFloors
        SheetFrame(title: Strings.Sales.filters) {
            Section {
                ForEach(rooms, id: \.self) { count in
                    Toggle(Strings.rooms(count), isOn: contains(count, \.rooms))
                }
            } header: { SectionHeader(text: Strings.Sales.rooms) }
            Section {
                ForEach(sides, id: \.self) { side in
                    Toggle(Strings.side(side).capitalized, isOn: contains(side, \.sides))
                }
            } header: { SectionHeader(text: Strings.Sales.side) }
            if top > 1 {
                Section {
                    let range = model.filter.floors ?? 1...top
                    Stepper("С \(range.lowerBound)-го", value: Binding { range.lowerBound } set: {
                        setFloors($0...max($0, range.upperBound), top: top)
                    }, in: 1...top)
                    Stepper("По \(range.upperBound)-й", value: Binding { range.upperBound } set: {
                        setFloors(min($0, range.lowerBound)...$0, top: top)
                    }, in: 1...top)
                } header: { SectionHeader(text: Strings.Sales.floors) }
            }
            Section {
                priceSlider(all.map(\.price))
                Toggle(Strings.Sales.onlyFree, isOn: $model.filter.onlyFree)
            } footer: {
                SectionHeader(text: Strings.Sales.found(all.filter(model.filter.matches).count))
            }
            Section { Button(Strings.Sales.resetFilters) { model.filter = UnitFilter() } }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private func priceSlider(_ prices: [Money]) -> some View {
        if let low = prices.min(), let high = prices.max(), low < high {
            let value = model.filter.maxPrice ?? high
            VStack(alignment: .leading) {
                InfoRow(title: Strings.Sales.price, value: model.filter.maxPrice == nil ? Strings.Sales.anyPrice : Formats.money(value))
                Slider(value: Binding { Double(min(value, high).somoni) } set: { new in
                    let price = Money(somoni: Int64(new / 1_000) * 1_000)
                    model.filter.maxPrice = price >= high ? nil : price
                }, in: Double(low.somoni)...Double(high.somoni))
                .accessibilityLabel(Strings.Sales.price)
                .accessibilityValue(Formats.money(value))
            }
        }
    }

    private func setFloors(_ range: ClosedRange<Int>, top: Int) { model.filter.floors = range == 1...top ? nil : range }

    private func contains<Value: Hashable>(_ value: Value, _ path: WritableKeyPath<UnitFilter, Set<Value>>) -> Binding<Bool> {
        Binding { model.filter[keyPath: path].contains(value) } set: { isOn in
            if isOn { model.filter[keyPath: path].insert(value) } else { model.filter[keyPath: path].remove(value) }
        }
    }
}
