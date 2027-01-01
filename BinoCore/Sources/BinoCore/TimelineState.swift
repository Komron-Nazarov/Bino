import Foundation

// Shares from 0 to 1. Accepts fractions of a month so the scene can move smoothly between them.
public struct BuildProgress: Equatable, Sendable {
    public let month: Double
    private let shares: [Double]

    public init(month: Double, schedule: ConstructionSchedule) {
        self.month = month
        shares = schedule.spans.map { span in
            min(max((month - Double(span.firstMonth - 1)) / Double(span.duration), 0), 1)
        }
    }

    public subscript(stage: ConstructionStage) -> Double {
        shares[ConstructionStage.allCases.firstIndex(of: stage)!]
    }

    // Height of the finished frame, in floors.
    public func frameLevel(maxFloors: Int) -> Double { self[.frame] * Double(maxFloors) }
}

public struct TimelineState: Equatable, Sendable {
    public let month: Int
    public let phase: TimelinePhase
    public let readiness: Double
    public let floorsBuilt: [Int]
    public let isFacadeReady: Bool
    public let isYardReady: Bool
    public let soldUnits: Int
    public let soldPremises: Int
    public let cash: Money
    public let debt: Money
    public let date: Date
    public let treeAge: Double
}

public struct ProjectPlan: Sendable {
    public static let treeGrowthYears = 5.0

    public let house: House
    public let schedule: ConstructionSchedule
    public let timeline: Timeline
    public let cash: CashResult
    public let board: Chessboard

    public init(config: ProjectConfig, financing: Financing = .ownFunds, risks: Set<Risk> = [], startYear: Int) {
        house = House(config: config)
        let model = CashModel(house: house, financing: financing, risks: risks)
        schedule = model.schedule
        timeline = Timeline(schedule: schedule, startYear: startYear)
        cash = model.run()
        board = Chessboard(house: house)
    }

    public func state(at month: Int) -> TimelineState {
        let month = timeline.clamped(month)
        let progress = BuildProgress(month: Double(month), schedule: schedule)
        let level = Int((progress.frameLevel(maxFloors: house.maxFloors) + 1e-9).rounded(.down))
        let money = cash.month(month)
        let monthsAfter = max(0, month - schedule.handoverMonth)
        return TimelineState(
            month: month,
            phase: timeline.phase(at: month),
            readiness: Double(min(month, schedule.handoverMonth)) / Double(schedule.handoverMonth),
            floorsBuilt: house.parts.map { min(max(level - $0.baseFloor, 0), $0.floors) },
            isFacadeReady: progress[.facade] == 1,
            isYardReady: progress[.handover] == 1,
            soldUnits: money.soldUnits, soldPremises: money.soldPremises,
            cash: money.cash, debt: money.debt,
            date: timeline.date(at: month),
            treeAge: min(Double(monthsAfter) / 12, Self.treeGrowthYears)
        )
    }

    public func offices(at month: Int) -> [BoardUnit] {
        house.offices.isEmpty ? [] : board.offices(month: month, soldPremises: state(at: month).soldPremises, schedule: schedule)
    }

    public func units(at month: Int) -> [BoardUnit] {
        board.units(month: month, sold: state(at: month).soldUnits, schedule: schedule)
    }
}
