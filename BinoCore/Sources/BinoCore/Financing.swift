public enum Financing: String, CaseIterable, Codable, Sendable {
    case ownFunds, credit

    // Percent of the budget and of the debt per year.
    public static let limitPercent: Int64 = 40
    public static let yearlyRate: Int64 = 18

    func limit(budget: Money) -> Money {
        self == .credit ? budget.scaled(Self.limitPercent, over: 100) : .zero
    }

    static func monthlyInterest(on debt: Money) -> Money { debt.scaled(yearlyRate, over: 1_200) }
}
