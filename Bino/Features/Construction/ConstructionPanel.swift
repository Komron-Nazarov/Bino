import BinoCore
import SwiftUI

struct ConstructionPanel: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: MainViewModel
    let isOpen: Bool

    var body: some View {
        let state = model.state
        VStack(spacing: Metrics.Space.s) {
            HStack(spacing: Metrics.Space.s) {
                PanelTitle(title: Strings.Construction.ready(state.readiness), detail: model.phaseText)
                if isOpen, model.role == .developer {
                    MiniCashChart(cash: model.plan.cash, month: model.month)
                        .frame(width: Metrics.miniChartWidth)
                } else if model.isFlatBuilt, !model.isSimulating {
                    Button(Strings.Construction.chooseFlat) { model.mode = .sales }
                        .buttonStyle(.mainPill)
                } else {
                    simulate
                }
            }
            // Money and risks are for the developer.
            if isOpen, model.role == .developer {
                Stamp(cells: facts(state))
                HStack(spacing: Metrics.Space.s) {
                    simulate
                    riskMenu
                    Spacer(minLength: 0)
                }
                Text(Strings.Construction.disclaimer)
                    .font(Typography.detail)
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var simulate: some View {
        Button {
            model.toggleSimulation(reduceMotion: reduceMotion)
        } label: {
            Label(
                model.isSimulating ? Strings.Construction.stop : Strings.Construction.simulate,
                systemImage: model.isSimulating ? Symbols.pause : Symbols.play
            )
        }
        .buttonStyle(.mainPill)
    }

    private var riskMenu: some View {
        Menu {
            ForEach(Risk.allCases, id: \.self) { risk in
                Toggle(Strings.risk(risk), isOn: Binding { model.risks.contains(risk) } set: { _ in model.toggle(risk) })
            }
            Divider()
            Button(Strings.Construction.calm) { model.risks = [] }
                .disabled(model.risks.isEmpty)
        } label: {
            Text(model.risks.isEmpty ? Strings.Construction.risks : "\(Strings.Construction.risks): \(model.risks.count)")
        }
        .menuActionDismissBehavior(.disabled)
        .buttonStyle(.pill)
    }

    private func facts(_ state: TimelineState) -> [StampCell] {
        let cash = StampCell(value: Formats.shortMoney(state.cash), name: Strings.Construction.cash.lowercased())
        return state.debt > .zero ? [cash, StampCell(value: Formats.shortMoney(state.debt), name: Strings.Construction.debt.lowercased())] : [cash]
    }
}

struct ConstructionMore: View {
    @Environment(\.theme) private var theme
    @Bindable var model: MainViewModel

    var body: some View {
        if model.role == .developer { money } else { stages }
    }

    private var stages: some View {
        Section {
            ForEach(model.plan.schedule.estimate(budget: model.plan.cash.budget).filter { $0.stage != nil }, id: \.stage) { line in
                InfoRow(title: line.stage.map(Strings.stage) ?? "", value: Strings.Construction.months(line.months))
            }
        } header: {
            SectionHeader(text: Strings.Construction.schedule)
        }
    }

    @ViewBuilder
    private var money: some View {
        let cash = model.plan.cash
        Section {
            CashChart(cash: cash, month: model.month)
                .padding(.vertical, Metrics.Space.s)
        } header: {
            SectionHeader(text: Strings.Construction.report)
        } footer: {
            SectionHeader(text: Strings.Construction.disclaimer)
        }
        Section {
            InfoRow(title: Strings.Construction.revenue, value: Formats.money(cash.revenue))
            InfoRow(title: Strings.Construction.costs, value: Formats.money(cash.costs))
            if cash.interest > .zero { InfoRow(title: Strings.Construction.interest, value: Formats.money(cash.interest)) }
            InfoRow(title: Strings.Construction.profit, value: Formats.money(cash.profit), isWarning: cash.profit < .zero)
            InfoRow(
                title: cash.hasGap ? Strings.Construction.gap : Strings.Construction.lowest,
                value: Strings.Construction.inMonth(cash.lowestCash, cash.lowestCashMonth), isWarning: cash.hasGap
            )
            if cash.peakDebt > .zero {
                InfoRow(title: Strings.Construction.peakDebt, value: Strings.Construction.inMonth(cash.peakDebt, cash.peakDebtMonth))
            }
            InfoRow(title: Strings.Construction.sold, value: "\(cash.last.soldUnits + cash.last.soldPremises)")
            InfoRow(title: Strings.Construction.unsold, value: "\(cash.unsold)")
        } header: {
            SectionHeader(text: Strings.Construction.totals)
        }
        Section {
            ChoiceBar(options: Financing.allCases, selection: $model.financing, title: Strings.financing, isStretched: true)
                .background(theme.muted, in: Shapes.track)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Strings.Construction.financing)
        } header: {
            SectionHeader(text: Strings.Construction.financing)
        } footer: {
            SectionHeader(text: Strings.Construction.creditTerms)
        }
        Section {
            ForEach(Risk.allCases, id: \.self) { risk in
                Toggle(isOn: Binding { model.risks.contains(risk) } set: { _ in model.toggle(risk) }) {
                    Text(Strings.risk(risk))
                    Text(Strings.riskEffect(risk))
                        .foregroundStyle(theme.textSecondary)
                }
            }
            Button(Strings.Construction.calm) { model.risks = [] }
                .disabled(model.risks.isEmpty)
        } header: {
            SectionHeader(text: Strings.Construction.risks)
        }
        Section {
            ForEach(model.plan.schedule.estimate(budget: cash.budget), id: \.stage) { line in
                InfoRow(
                    title: "\(line.stage.map(Strings.stage) ?? Strings.Construction.engineering), \(Strings.Construction.months(line.months))",
                    value: "\(Formats.shortMoney(line.amount))"
                )
            }
            InfoRow(title: Strings.Construction.budget, value: Formats.money(cash.budget))
        } header: {
            SectionHeader(text: Strings.Construction.estimate)
        }
    }
}
