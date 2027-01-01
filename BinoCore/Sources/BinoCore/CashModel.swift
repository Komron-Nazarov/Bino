public struct CashMonth: Equatable, Sendable {
    public let month: Int
    public let income: Money
    public let costs: Money
    public let interest: Money
    public let cash: Money
    public let debt: Money
    public let soldUnits: Int
    public let soldPremises: Int
}

public struct CashResult: Equatable, Sendable {
    public let budget: Money
    public let creditLimit: Money
    public let ownFunds: Money
    // Starts with month 0, before any work.
    public let months: [CashMonth]
    public let lowestCash: Money
    public let lowestCashMonth: Int
    public let peakDebt: Money
    public let peakDebtMonth: Int
    public let interest: Money
    public let revenue: Money
    public let costs: Money
    public let unitCount: Int
    public let premisesCount: Int

    public var last: CashMonth { months[months.count - 1] }
    public var profit: Money { last.cash - last.debt - ownFunds }
    public var hasGap: Bool { lowestCash < .zero }
    public var unsold: Int { unitCount + premisesCount - last.soldUnits - last.soldPremises }

    public func month(_ month: Int) -> CashMonth { months[min(max(month, 0), months.count - 1)] }
}

public struct CashModel: Sendable {
    public let house: House
    public let financing: Financing
    public let risks: Set<Risk>
    public let schedule: ConstructionSchedule

    public init(house: House, financing: Financing = .ownFunds, risks: Set<Risk> = []) {
        self.house = house
        self.financing = financing
        self.risks = risks
        schedule = ConstructionSchedule(
            maxFloors: house.maxFloors, permitDelay: risks.contains(.permitDelay) ? Risk.delayMonths : 0
        )
    }

    public var plannedCosts: [Money] {
        var costs = Array(repeating: Money.zero, count: schedule.handoverMonth + 1)
        func spend(_ percent: Int64, over months: ClosedRange<Int>) {
            let parts = house.budget.scaled(percent, over: 100).split(into: months.count)
            for (month, part) in zip(months, parts) { costs[month] += part }
        }
        for span in schedule.spans { spend(span.stage.budgetPercent, over: span.firstMonth...span.lastMonth) }
        spend(ConstructionStage.engineeringPercent, over: schedule.engineering)
        if risks.contains(.materials) {
            for month in schedule.span(of: .frame).firstMonth...schedule.handoverMonth {
                costs[month] = costs[month].scaled(Risk.materialsPercent, over: 100)
            }
        }
        return costs
    }

    public func run() -> CashResult {
        let handover = schedule.handoverMonth
        let costs = plannedCosts
        let sales = sell()
        let limit = financing.limit(budget: house.budget)
        let type = house.type

        var cash = type.ownFunds, debt = Money.zero
        var lowest = cash, lowestMonth = 0, peak = Money.zero, peakMonth = 0
        var totalInterest = Money.zero
        var months = [CashMonth(
            month: 0, income: .zero, costs: .zero, interest: .zero, cash: cash, debt: debt, soldUnits: 0, soldPremises: 0
        )]
        for month in 1...handover {
            let interest = Financing.monthlyInterest(on: debt)
            cash += sales.income[month] - costs[month] - interest
            totalInterest += interest
            if cash < .zero {
                let draw = min(-cash, limit - debt)
                if draw > .zero {
                    cash += draw
                    debt += draw
                }
            } else if debt > .zero {
                let payment = min(cash, debt)
                cash -= payment
                debt -= payment
            }
            if cash < lowest { (lowest, lowestMonth) = (cash, month) }
            if debt > peak { (peak, peakMonth) = (debt, month) }
            months.append(CashMonth(
                month: month, income: sales.income[month], costs: costs[month], interest: interest, cash: cash, debt: debt,
                soldUnits: sales.units[month], soldPremises: sales.premises[month]
            ))
        }
        return CashResult(
            budget: house.budget, creditLimit: limit, ownFunds: type.ownFunds, months: months,
            lowestCash: lowest, lowestCashMonth: lowestMonth, peakDebt: peak, peakDebtMonth: peakMonth,
            interest: totalInterest, revenue: sales.income.reduce(.zero, +), costs: costs.reduce(.zero, +),
            unitCount: house.units.count, premisesCount: house.commerce.reduce(0) { $0 + $1.count }
        )
    }

    private func sell() -> (income: [Money], units: [Int], premises: [Int]) {
        let handover = schedule.handoverMonth
        var income = Array(repeating: Money.zero, count: handover + 1)
        var units = Array(repeating: 0, count: handover + 1), premises = units
        let offers = house.commerce, premisesCount = offers.reduce(0) { $0 + $1.count }
        for month in schedule.salesStart...handover {
            let salesMonth = month - schedule.salesStart + 1
            let isSlow = risks.contains(.slowSales) && Risk.slowMonths.contains(salesMonth)
            let pace = isSlow ? Risk.slowed(house.type.salesPace) : house.type.salesPace
            let soldUnits = min(pace, house.units.count - units[month - 1])
            let soldPremises = min(pace - soldUnits, premisesCount - premises[month - 1])
            units[month] = units[month - 1] + soldUnits
            premises[month] = premises[month - 1] + soldPremises

            var value = Money(somoni: Int64(soldUnits * house.type.area * house.type.price))
            var first = 0
            for offer in offers {
                let sold = max(0, min(premises[month], first + offer.count) - max(premises[month - 1], first))
                value += Money(somoni: Int64(sold * offer.area * offer.price))
                first += offer.count
            }
            value = value.scaled(Int64(99 + salesMonth), over: 100)
            guard month < handover else {
                income[month] += value
                continue
            }
            let deposit = value.scaled(30, over: 100)
            income[month] += deposit
            for (later, part) in zip((month + 1)...handover, (value - deposit).split(into: handover - month)) {
                income[later] += part
            }
        }
        return (income, units, premises)
    }
}
