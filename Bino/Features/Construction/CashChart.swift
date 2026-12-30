import BinoCore
import Charts
import SwiftUI

struct CashChart: View {
    @Environment(\.theme) private var theme
    let cash: CashResult
    let month: Int

    var body: some View {
        Chart {
            ForEach(cash.months, id: \.month) { item in
                LineMark(
                    x: .value(Strings.Construction.month, item.month), y: .value(Strings.Construction.millions, millions(item.cash)),
                    series: .value("", Strings.Construction.cash)
                )
                .foregroundStyle(by: .value("", Strings.Construction.cash))
                if cash.creditLimit > .zero {
                    LineMark(
                        x: .value(Strings.Construction.month, item.month), y: .value(Strings.Construction.millions, millions(item.debt)),
                        series: .value("", Strings.Construction.debt)
                    )
                    .foregroundStyle(by: .value("", Strings.Construction.debt))
                    .lineStyle(StrokeStyle(lineWidth: Metrics.chartLine, dash: [Metrics.Space.s, Metrics.Space.xs]))
                }
            }
            RuleMark(y: .value(Strings.Construction.millions, 0))
                .foregroundStyle(theme.textSecondary)
                .lineStyle(StrokeStyle(lineWidth: Metrics.hairline, dash: [Metrics.Space.xs]))
            RuleMark(x: .value(Strings.Construction.month, min(month, cash.last.month)))
                .foregroundStyle(theme.line)
            if cash.hasGap {
                PointMark(
                    x: .value(Strings.Construction.month, cash.lowestCashMonth),
                    y: .value(Strings.Construction.millions, millions(cash.lowestCash))
                )
                .foregroundStyle(theme.accentText)
                .annotation(position: .top) {
                    Label(Strings.Construction.gap, systemImage: "exclamationmark.triangle.fill")
                        .font(Typography.caption)
                        .foregroundStyle(theme.text)
                }
            }
        }
        .chartForegroundStyleScale([Strings.Construction.cash: theme.accentText, Strings.Construction.debt: theme.textSecondary])
        .chartLegend(cash.creditLimit > .zero ? .visible : .hidden)
        .chartXAxisLabel(Strings.Construction.month)
        .chartYAxisLabel(Strings.Construction.millions)
        .frame(height: Metrics.chart)
    }

    private func millions(_ value: Money) -> Double { Double(value.somoni) / 1_000_000 }
}

// Cash by month for the panel; no axes, the exact number stands next to it.
struct MiniCashChart: View {
    @Environment(\.theme) private var theme
    let cash: CashResult
    let month: Int

    var body: some View {
        Chart(cash.months, id: \.month) { item in
            BarMark(
                x: .value(Strings.Construction.month, String(item.month)),
                y: .value(Strings.Construction.cash, Double(item.cash.somoni)), width: .ratio(0.6)
            )
            .foregroundStyle(item.month == min(month, cash.last.month) ? theme.accentText : theme.accent.opacity(Metrics.pressedOpacity))
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: Metrics.miniChart)
        .accessibilityHidden(true)
    }
}
