import BinoCore
import SwiftUI

struct ChessboardGrid: View {
    @Environment(\.theme) private var theme
    let model: MainViewModel

    var body: some View {
        let units = model.spaces
        // One tower is one block, whatever its zones are.
        let isTower = model.plan.house.isTower, blocks = Dictionary(grouping: units) { isTower ? 0 : $0.unit.part }.sorted { $0.key < $1.key }
        FloorJumps(floors: model.plan.house.maxFloors, start: model.selectedUnit?.unit.floor) {
            HStack(alignment: .bottom, spacing: Metrics.Space.l) {
                ForEach(blocks, id: \.key) { key, items in
                    block(items, title: blocks.count > 1 ? Strings.Sales.block(items[0].unit, in: model.plan.house) : nil)
                }
            }
            .padding(Metrics.Space.m)
        }
        .glassPanel(in: RoundedRectangle(cornerRadius: Metrics.Radius.panel, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: Metrics.Radius.panel, style: .continuous))
        .dynamicTypeSize(...Typography.barLimit)
    }

    private func block(_ items: [BoardUnit], title: String?) -> some View {
        let floors = Dictionary(grouping: items, by: \.unit.floor).sorted { $0.key > $1.key }
        // Lazy rows do not know the widest of them.
        let width = Metrics.swatch + CGFloat(floors.map(\.value.count).max() ?? 0) * (Metrics.cell + Metrics.Space.xs)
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
                            .minimumScaleFactor(Typography.tightScale)
                            .lineLimit(1)
                            .accessibilityHidden(true)
                        ForEach(row) { cell($0) }
                    }
                    .frame(width: width, alignment: .leading)
                    .id(FloorMark(floor: floor))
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
                Text(verbatim: "\(item.unit.shownNumber)")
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

struct FloorMark: Hashable { let floor: Int }

// Scrolls a tall house; towers get a row of buttons, one for every ten floors.
struct FloorJumps<Content: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let floors: Int
    var start: Int?
    @ViewBuilder let content: Content

    private static var tall: Int { 35 }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView([.horizontal, .vertical]) { content }
                .defaultScrollAnchor(.bottomLeading)
                .defaultScrollAnchor(.center, for: .alignment)
                .onAppear { if floors > Self.tall, let start { reader.scrollTo(FloorMark(floor: start), anchor: .leading) } }
                .safeAreaInset(edge: .top, spacing: 0) {
                    if floors > Self.tall {
                        ScrollView(.horizontal) {
                            HStack(spacing: Metrics.Space.xs) {
                                ForEach(Array(stride(from: 10, through: floors, by: 10)), id: \.self) { floor in
                                    Button("\(floor)") { withAnimation(Motion.interface(reduceMotion: reduceMotion)) { reader.scrollTo(FloorMark(floor: floor), anchor: .leading) } }
                                        .font(Typography.control.monospacedDigit())
                                        .foregroundStyle(theme.text)
                                        .frame(minWidth: Metrics.touchTarget, minHeight: Metrics.touchTarget)
                                        .background(theme.muted, in: Capsule())
                                        .accessibilityLabel(Strings.Plan.floor(floor))
                                }
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, Metrics.Space.m)
                            .padding(.vertical, Metrics.Space.xs)
                        }
                        .scrollIndicators(.hidden)
                        .background(.bar)
                    }
                }
        }
    }
}
