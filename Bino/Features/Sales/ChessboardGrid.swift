import BinoCore
import SwiftUI

struct ChessboardGrid: View {
    @Environment(\.theme) private var theme
    let model: MainViewModel

    var body: some View {
        let units = model.spaces
        let blocks = Dictionary(grouping: units, by: \.unit.part).sorted { $0.key < $1.key }
        ScrollView([.horizontal, .vertical]) {
            HStack(alignment: .bottom, spacing: Metrics.Space.l) {
                ForEach(blocks, id: \.key) { key, items in
                    block(items, title: blocks.count > 1 ? Strings.Sales.block(items[0].unit, in: model.plan.house) : nil)
                }
            }
            .padding(Metrics.Space.m)
        }
        .defaultScrollAnchor(.bottomLeading)
        .defaultScrollAnchor(.center, for: .alignment)
        .glassPanel(in: RoundedRectangle(cornerRadius: Metrics.Radius.panel, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: Metrics.Radius.panel, style: .continuous))
        .dynamicTypeSize(...Typography.barLimit)
    }

    private func block(_ items: [BoardUnit], title: String?) -> some View {
        let floors = Dictionary(grouping: items, by: \.unit.floor).sorted { $0.key > $1.key }
        return VStack(alignment: .leading, spacing: Metrics.Space.xs) {
            if let title {
                Text(title)
                    .font(Typography.caption)
                    .foregroundStyle(theme.textSecondary)
            }
            LazyVStack(alignment: .leading, spacing: Metrics.Space.xs) {
                ForEach(floors, id: \.key) { floor, row in
                    HStack(spacing: Metrics.Space.xs) {
                        Text("\(floor)")
                            .font(Typography.detail)
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: Metrics.swatch, alignment: .trailing)
                            .accessibilityHidden(true)
                        ForEach(row) { cell($0) }
                    }
                }
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func cell(_ item: BoardUnit) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.cellRadius, style: .continuous)
        let isSelected = model.selectedNumber == item.unit.number
        let isMatching = model.filter.matches(item)
        return Button {
            model.selectedNumber = item.unit.number
        } label: {
            VStack(spacing: 0) {
                Text("\(item.unit.shownNumber)")
                    .font(Typography.caption)
                    .minimumScaleFactor(Typography.tightScale)
                HStack(spacing: Metrics.hairline) {
                    Text(item.unit.purpose == .office ? Strings.Plan.officeMark : "\(item.rooms)к").font(Typography.planLabel)
                    Image(systemName: item.status.symbol).font(Typography.planLabel).imageScale(.small)
                }
            }
            .foregroundStyle(item.status.ink(theme))
            .frame(width: Metrics.cell, height: Metrics.cell)
            .background(item.status.fill(theme), in: shape)
            .overlay {
                shape.strokeBorder(isSelected ? theme.text : theme.line, lineWidth: isSelected ? Metrics.selectionLine : Metrics.hairline)
            }
            .opacity(isMatching ? 1 : Metrics.dimmed)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Strings.Sales.spoken(item))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHidden(!isMatching)
    }
}
