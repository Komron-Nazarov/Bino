import BinoCore
import SwiftUI

// Two or three flats side by side. The better number of a row is marked.
struct CompareSheet: View {
    @Environment(\.theme) private var theme
    let model: MainViewModel
    let apartment: ApartmentViewModel

    private struct Row: Identifiable {
        let title: String
        let values: [String]
        var best: Set<Int> = []
        var id: String { title }
    }

    var body: some View {
        let items = model.comparedUnits
        SheetFrame(title: Strings.Compare.title) {
            if items.count < 2 { suggestions }
            if items.isEmpty {
                Section { Text(Strings.Compare.empty).foregroundStyle(theme.textSecondary) }
            } else {
                Section {
                    Grid(alignment: .topLeading, horizontalSpacing: Metrics.Space.s, verticalSpacing: Metrics.Space.m) {
                        GridRow { ForEach(items) { header($0) } }
                        ForEach(rows(items)) { row in
                            theme.hair.frame(height: Metrics.hairline)
                            Text(row.title)
                                .font(Typography.caption)
                                .foregroundStyle(theme.textSecondary)
                                .gridCellColumns(items.count)
                            GridRow {
                                ForEach(items.indices, id: \.self) { index in
                                    HStack(alignment: .firstTextBaseline, spacing: Metrics.Space.xs) {
                                        Text(row.values[index]).fixedSize(horizontal: false, vertical: true)
                                        if row.best.contains(index) {
                                            Image(systemName: Symbols.checkFilled).foregroundStyle(theme.free).accessibilityLabel(Strings.Compare.best)
                                        }
                                    }
                                    .font(Typography.control)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                } footer: {
                    SectionHeader(text: Strings.demoData)
                }
            }
            if items.count == 2 { suggestions }
        }
        .dynamicTypeSize(...Typography.barLimit)
    }

    private var suggestions: some View {
        Section {
            ForEach(model.suggestedUnits) { item in
                Button { model.toggleCompared(item.unit.number) } label: {
                    HStack {
                        Text("\(Strings.Sales.title(item.unit)), \(Formats.area(item.area))")
                        Spacer()
                        Text(Formats.shortMoney(item.price)).foregroundStyle(theme.textSecondary)
                        Image(systemName: Symbols.add).accessibilityHidden(true)
                    }
                }
            }
        } header: { SectionHeader(text: Strings.Compare.add) }
    }

    private func header(_ item: BoardUnit) -> some View {
        VStack(alignment: .leading, spacing: Metrics.Space.xs) {
            MiniPlan(graph: apartment.plan(of: item.unit)?.levels.first?.graph ?? PlanGraph()).frame(height: Metrics.miniMap)
            Text(Strings.Sales.title(item.unit)).font(Typography.number).lineLimit(1).minimumScaleFactor(Typography.tightScale)
            HStack {
                Button(Strings.Sales.open) {
                    model.sheet = nil
                    model.selectedNumber = item.unit.number
                    apartment.tab = .walk
                    model.mode = .apartment
                }
                .foregroundStyle(theme.accent)
                Spacer(minLength: 0)
                Button(Strings.Compare.remove, systemImage: Symbols.remove) { model.toggleCompared(item.unit.number) }.labelStyle(.iconOnly)
            }
            .font(Typography.detail)
            .buttonStyle(.borderless)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rows(_ items: [BoardUnit]) -> [Row] {
        func best(_ values: [Double], _ pick: ([Double]) -> Double?) -> Set<Int> {
            guard let top = pick(values), Set(values.map { Int(($0 * 10).rounded()) }).count > 1 else { return [] }
            return Set(values.indices.filter { abs(values[$0] - top) < 0.05 })
        }
        let prices = items.map { Double($0.price.somoni) }, areas = items.map(\.area), metre = zip(prices, areas).map { $0 / $1 }
        let sun = items.map { Double(model.winterSun($0.unit)) }
        return [
            Row(title: Strings.Plan.area, values: areas.map(Formats.area), best: best(areas) { $0.max() }),
            Row(title: Strings.Compare.price, values: items.map { Formats.shortMoney($0.price) }, best: best(prices) { $0.min() }),
            Row(title: Strings.Bill.perMetre, values: metre.map { Formats.money(Money(somoni: Int64($0))) }, best: best(metre) { $0.min() }),
            Row(title: Strings.Compare.sun, values: sun.map { Formats.duration(Int($0)) }, best: best(sun) { $0.max() }),
            Row(title: Strings.Compare.view, values: items.map { "\(Strings.sides(model.plan.house.windowSides(of: $0.unit)).capitalizedFirst), \(Strings.Compare.height(Insolation.windowHeight(floor: $0.unit.floor)))" }),
            Row(title: Strings.Compare.place, values: items.map { Strings.Sales.place($0.unit, in: model.plan.house).capitalizedFirst }),
            Row(title: Strings.Compare.rooms, values: items.map(Strings.Sales.kind)),
            Row(title: Strings.Compare.status, values: items.map { Strings.status($0.status) })
        ]
    }
}

struct MiniPlan: View {
    @Environment(\.theme) private var theme
    let graph: PlanGraph

    var body: some View {
        Canvas { context, size in
            let map = PlanTransform(graph: graph, size: size, inset: Metrics.Space.xs)
            for room in graph.rooms() { context.fill(map.path(room.corners), with: .color(theme.muted)) }
            for wall in graph.walls {
                let line = graph.segment(wall)
                var path = Path()
                path.addLines([map.screen(line.start), map.screen(line.end)])
                context.stroke(path, with: .color(theme.text), lineWidth: wall.isOuter ? Metrics.chartLine : Metrics.hairline)
            }
        }
        .accessibilityHidden(true)
    }
}
