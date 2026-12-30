import BinoCore
import Foundation
import Observation

@MainActor
@Observable
final class MainViewModel {
    var role = Role.developer
    var mode = AppMode.project
    var showsMore = false
    var showsSettings = false
    private(set) var month = 0

    let timeline: Timeline

    // 14 floors until the catalog lands in the next stage.
    init(maxFloors: Int = 14, now: Date = .now) {
        timeline = Timeline(
            schedule: ConstructionSchedule(maxFloors: maxFloors),
            startYear: Timeline.calendar.component(.year, from: now)
        )
    }

    var sliderValue: Double {
        get { Double(month) }
        set { month = timeline.clamped(Int(newValue.rounded())) }
    }

    var monthText: String { Strings.TimelineBar.month(month) }
    var dateText: String { Strings.TimelineBar.date(timeline.date(at: month)) }
    var phaseText: String { Strings.TimelineBar.phase(timeline.phase(at: month)) }

    func moveMonth(by offset: Int) {
        month = timeline.clamped(month + offset)
    }
}
