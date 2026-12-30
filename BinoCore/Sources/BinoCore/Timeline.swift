import Foundation

public enum TimelinePhase: Equatable, Sendable {
    case emptySite
    case building(stage: ConstructionStage, progress: Double)
    case completed(monthsSinceHandover: Int)
}

public struct Timeline: Equatable, Sendable {
    public static let monthsAfterHandover = 120

    public let schedule: ConstructionSchedule
    public let startYear: Int

    public init(schedule: ConstructionSchedule, startYear: Int) {
        self.schedule = schedule
        self.startYear = startYear
    }

    public var lastMonth: Int { schedule.handoverMonth + Self.monthsAfterHandover }

    public func clamped(_ month: Int) -> Int {
        min(max(month, 0), lastMonth)
    }

    // Month N is the state after N full months of work, so month 0 is still an empty site.
    public func phase(at month: Int) -> TimelinePhase {
        let month = clamped(month)
        if month == 0 { return .emptySite }
        if month >= schedule.handoverMonth {
            return .completed(monthsSinceHandover: month - schedule.handoverMonth)
        }
        let span = schedule.spans.first { $0.lastMonth >= month }!
        let progress = Double(month - span.firstMonth + 1) / Double(span.duration)
        return .building(stage: span.stage, progress: progress)
    }

    public func date(at month: Int) -> Date {
        let start = DateComponents(year: startYear, month: 3 + clamped(month), day: 1)
        return Self.calendar.date(from: start)!
    }

    // Dushanbe is UTC+5 all year round.
    public static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 5 * 3600)!
        return calendar
    }()
}
