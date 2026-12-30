import Foundation
import Testing
@testable import BinoCore

struct TimelineTests {
    private let timeline = Timeline(schedule: ConstructionSchedule(maxFloors: 14), startYear: 2026)

    @Test func phases() {
        #expect(timeline.phase(at: 0) == .emptySite)
        #expect(timeline.phase(at: 4) == .building(stage: .excavation, progress: 1))
        #expect(timeline.phase(at: 7) == .building(stage: .frame, progress: 1.0 / 7))
        #expect(timeline.phase(at: 20) == .completed(monthsSinceHandover: 0))
        #expect(timeline.phase(at: 140) == .completed(monthsSinceHandover: 120))
    }

    @Test func monthIsClamped() {
        #expect(timeline.lastMonth == 140)
        #expect(timeline.phase(at: -5) == timeline.phase(at: 0))
        #expect(timeline.phase(at: 500) == timeline.phase(at: 140))
    }

    @Test(arguments: [(0, 2026, 3), (9, 2026, 12), (10, 2027, 1), (140, 2037, 11)])
    func dates(month: Int, expectedYear: Int, expectedMonth: Int) {
        let parts = Timeline.calendar.dateComponents([.year, .month, .day], from: timeline.date(at: month))
        #expect(parts.year == expectedYear)
        #expect(parts.month == expectedMonth)
        #expect(parts.day == 1)
    }
}
