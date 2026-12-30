public enum ConstructionStage: String, CaseIterable, Sendable {
    case site, excavation, foundation, frame, roof, facade, finishing, handover
}

extension ConstructionStage {
    // Percent of the budget; engineering runs in parallel and takes the rest.
    public var budgetPercent: Int64 {
        switch self {
        case .site, .finishing: 10
        case .excavation, .roof: 4
        case .foundation: 8
        case .frame: 30
        case .facade: 14
        case .handover: 6
        }
    }

    public static let engineeringPercent: Int64 = 14
}

public struct StageSpan: Equatable, Sendable {
    public let stage: ConstructionStage
    public let firstMonth: Int
    public let duration: Int

    public var lastMonth: Int { firstMonth + duration - 1 }
}

public struct ConstructionSchedule: Equatable, Sendable {
    public let spans: [StageSpan]

    public init(maxFloors: Int, permitDelay: Int = 0) {
        precondition(maxFloors > 0 && permitDelay >= 0)
        var next = 1
        spans = ConstructionStage.allCases.map { stage in
            var duration = Self.baseDuration(of: stage, maxFloors: maxFloors)
            if stage == .site { duration += permitDelay }
            defer { next += duration }
            return StageSpan(stage: stage, firstMonth: next, duration: duration)
        }
    }

    public var handoverMonth: Int { spans.reduce(0) { $0 + $1.duration } }

    public var salesStart: Int { span(of: .excavation).firstMonth }
    public var engineering: ClosedRange<Int> { span(of: .facade).firstMonth...span(of: .finishing).lastMonth }

    public func span(of stage: ConstructionStage) -> StageSpan {
        spans.first { $0.stage == stage }!
    }

    private static func baseDuration(of stage: ConstructionStage, maxFloors: Int) -> Int {
        switch stage {
        case .site: 3
        case .excavation: 1
        case .foundation: maxFloors <= 3 ? 1 : 2
        case .frame: (maxFloors + 1) / 2
        case .roof: 1
        case .facade: maxFloors <= 3 ? 1 : (maxFloors <= 7 ? 2 : 3)
        case .finishing: 2
        case .handover: 1
        }
    }
}

public struct EstimateLine: Equatable, Sendable {
    // Nil is engineering, which has no stage of its own.
    public let stage: ConstructionStage?
    public let percent: Int64
    public let amount: Money
    public let months: ClosedRange<Int>
}

extension ConstructionSchedule {
    public func estimate(budget: Money) -> [EstimateLine] {
        spans.map { span in
            EstimateLine(
                stage: span.stage, percent: span.stage.budgetPercent,
                amount: budget.scaled(span.stage.budgetPercent, over: 100), months: span.firstMonth...span.lastMonth
            )
        } + [EstimateLine(
            stage: nil, percent: ConstructionStage.engineeringPercent,
            amount: budget.scaled(ConstructionStage.engineeringPercent, over: 100), months: engineering
        )]
    }
}
