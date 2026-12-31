import Foundation

enum GraphicsQuality: String, CaseIterable {
    case low, high, ultra

    var lower: GraphicsQuality { self == .ultra ? .high : .low }

    var features: GraphicsFeatures {
        switch self {
        case .low: [.smoothEdges]
        case .high: [.smoothEdges, .district, .shading, .glow, .haze, .particles, .grading, .vignette, .weather, .mirrors]
        case .ultra: [.fullResolution, .smoothEdges, .district, .shading, .glow, .haze, .contactShadows, .reflections, .sunRays, .particles, .denseParticles,
            .grading, .vignette, .depthOfField, .weather, .mirrors]
        }
    }
}

// Every effect has its own switch; the quality level is only a set of them.
struct GraphicsFeatures: OptionSet, Equatable, Sendable {
    let rawValue: Int

    static let smoothEdges = GraphicsFeatures(rawValue: 1 << 0)
    static let district = GraphicsFeatures(rawValue: 1 << 1)
    static let shading = GraphicsFeatures(rawValue: 1 << 2)
    static let contactShadows = GraphicsFeatures(rawValue: 1 << 3)
    static let reflections = GraphicsFeatures(rawValue: 1 << 4)
    static let glow = GraphicsFeatures(rawValue: 1 << 5)
    static let haze = GraphicsFeatures(rawValue: 1 << 6)
    static let sunRays = GraphicsFeatures(rawValue: 1 << 7)
    static let particles = GraphicsFeatures(rawValue: 1 << 8)
    static let denseParticles = GraphicsFeatures(rawValue: 1 << 9)
    static let grading = GraphicsFeatures(rawValue: 1 << 10)
    static let vignette = GraphicsFeatures(rawValue: 1 << 11)
    static let depthOfField = GraphicsFeatures(rawValue: 1 << 12)
    // Lying snow and drops on the glass.
    static let weather = GraphicsFeatures(rawValue: 1 << 13)

    // Without it the scene is drawn a little smaller and enlarged; buttons and text stay sharp.
    static let fullResolution = GraphicsFeatures(rawValue: 1 << 14)

    // The room behind the mirror of the bathroom.
    static let mirrors = GraphicsFeatures(rawValue: 1 << 15)

    static let named: [(name: String, feature: GraphicsFeatures)] = [
        ("smoothEdges", .smoothEdges), ("district", .district), ("shading", .shading), ("contactShadows", .contactShadows),
        ("reflections", .reflections), ("glow", .glow), ("haze", .haze), ("sunRays", .sunRays), ("particles", .particles),
        ("denseParticles", .denseParticles), ("grading", .grading), ("vignette", .vignette), ("depthOfField", .depthOfField),
        ("weather", .weather), ("fullResolution", .fullResolution),
        ("mirrors", .mirrors)
    ]

    // Effects that need to know how far everything is.
    static let depth: GraphicsFeatures = [.shading, .contactShadows, .reflections, .haze, .sunRays, .depthOfField, .weather]
    var renderScale: Double { contains(.fullResolution) ? 1 : 0.78 }

    init(rawValue: Int) { self.rawValue = rawValue }

    init(names: String) {
        let words = names.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        self = Self.named.reduce(into: []) { if words.contains($1.name) { $0.insert($1.feature) } }
    }

    var names: String { Self.named.filter { contains($0.feature) }.map(\.name).joined(separator: ",") }
}
