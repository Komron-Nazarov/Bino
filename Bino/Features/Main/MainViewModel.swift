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
    private(set) var month: Int
    private(set) var config: ProjectConfig
    private(set) var plan: ProjectPlan

    @ObservationIgnored private let startYear: Int

    init(typeID: String = "sectional", now: Date = .now) {
        let arguments = UserDefaults.standard
        let config = ProjectConfig(type: Catalog.type(arguments.string(forKey: "type") ?? typeID) ?? Catalog.all[0])
        startYear = Timeline.calendar.component(.year, from: now)
        self.config = config
        let plan = ProjectPlan(config: config, startYear: startYear)
        self.plan = plan
        month = arguments.object(forKey: "month") == nil ? plan.schedule.handoverMonth : arguments.integer(forKey: "month")
    }

    var timeline: Timeline { plan.timeline }

    var sliderValue: Double {
        get { Double(month) }
        set { month = timeline.clamped(Int(newValue.rounded())) }
    }

    var monthText: String { Strings.TimelineBar.month(month) }
    var dateText: String { Strings.TimelineBar.date(timeline.date(at: month)) }
    var phaseText: String { Strings.TimelineBar.phase(timeline.phase(at: month)) }

    var sceneInput: SceneInput {
        let progress = BuildProgress(month: Double(month), schedule: plan.schedule)
        let floors = plan.house.maxFloors
        let date = Timeline.calendar.dateComponents([.year, .month], from: timeline.date(at: month))
        return SceneInput(
            config: config, frameLevel: progress.frameLevel(maxFloors: floors),
            facadeLevel: progress[.facade] * Double(floors), roof: progress[.roof],
            sun: SunPosition(year: date.year ?? startYear, month: date.month ?? 3, day: 15, minutes: 11 * 60 + 30)
        )
    }

    func moveMonth(by offset: Int) {
        month = timeline.clamped(month + offset)
    }
}
