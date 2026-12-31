import BinoCore

enum WindowLights: String, CaseIterable { case off, random, all, selected }

struct LightOptions: Equatable {
    var isEvening = false
    // Clock time outside, in minutes after midnight.
    var minutes = 690.0
    var windows = WindowLights.random
    var facade = true
    var yard = true
}

struct BoardPaint: Equatable {
    var sold: Set<Int> = []
    var reserved: Set<Int> = []
    // Flats that pass the filters.
    var shown: Set<Int> = []
}

enum SceneFocus: Equatable {
    case house, construction, sales, unit(Int)
}

struct SceneInput: Equatable {
    var config: ProjectConfig
    var progress: BuildProgress
    var treeAge: Double
    var sun: SunPosition
    var light: LightOptions
    var board: BoardPaint?
    var selected: Int?
    var sold: Set<Int>
    var focus: SceneFocus
    var isEconomy: Bool
    var interior: InteriorInput?
}
