import SwiftUI

// Facts in the cells of a drawing stamp: a large figure, its name below, thin gold lines around.
struct StampCell: Identifiable {
    let value: String
    let name: String
    var id: String { name }
}

struct Stamp: View {
    @Environment(\.theme) private var theme
    let cells: [StampCell]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(cells) { cell in
                VStack(alignment: .leading, spacing: 0) {
                    Text(cell.value)
                        .font(Typography.stamp)
                        .contentTransition(.numericText())
                    Text(cell.name)
                        .font(Typography.caption)
                        .foregroundStyle(theme.textSecondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(Typography.tightScale)
                .padding(.leading, cell.id == cells.first?.id ? 0 : Metrics.Space.m)
                .padding(.trailing, Metrics.Space.xs)
                .padding(.vertical, Metrics.Space.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    if cell.id != cells.first?.id { theme.line.frame(width: Metrics.hairline) }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .overlay(alignment: .top) { theme.line.frame(height: Metrics.hairline) }
        .overlay(alignment: .bottom) { theme.line.frame(height: Metrics.hairline) }
    }
}
