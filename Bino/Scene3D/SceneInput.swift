import BinoCore

enum Weather: String, CaseIterable {
    case clear, cloudy, rain, snow, fog

    var symbol: String {
        switch self {
        case .clear: Symbols.sun
        case .cloudy: Symbols.cloud
        case .rain: Symbols.rain
        case .snow: Symbols.snow
        case .fog: Symbols.fog
        }
    }

    // How much of the sky the clouds take, for SkyPainter.
    var clouds: Float {
        switch self {
        case .clear: 0.3
        case .cloudy: 0.82
        case .rain, .fog: 1.6
        case .snow: 1.5
        }
    }

    // Share of direct sun that reaches the ground.
    var sun: Float {
        switch self {
        case .clear: 1
        case .cloudy: 0.62
        case .rain, .snow: 0.22
        case .fog: 0.08
        }
    }

    // How fast distant things fade.
    var haze: Float {
        switch self {
        case .clear: 0.0005
        case .cloudy: 0.0008
        case .rain: 0.0016
        case .snow: 0.0034
        case .fog: 0.0055
        }
    }
}

enum WindowLights: String, CaseIterable { case off, random, all, selected }

struct LightOptions: Equatable {
    var isEvening = false
    // Clock time outside, in minutes after midnight.
    var minutes = 690.0
    var weather = Weather.clear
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
    // Calendar month, for falling leaves.
    var season: Int
    var light: LightOptions
    var board: BoardPaint?
    var selected: Int?
    var sold: Set<Int>
    var focus: SceneFocus
    var graphics: GraphicsFeatures
    var neighbours = NeighbourMode.auto
    var interior: InteriorInput?
}
