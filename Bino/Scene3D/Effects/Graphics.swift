import Foundation

enum GraphicsQuality: String, CaseIterable {
    case low, high, ultra

    var lower: GraphicsQuality { self == .ultra ? .high : .low }

    var features: GraphicsFeatures {
        switch self {
        case .low: []
        case .high: [.smoothEdges, .district, .shading, .glow, .haze, .particles, .grading, .vignette, .weather]
        case .ultra: [.smoothEdges, .district, .shading, .glow, .haze, .contactShadows, .reflections, .sunRays, .particles, .denseParticles,
            .grading, .vignette, .depthOfField, .weather]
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

    static let named: [(name: String, feature: GraphicsFeatures)] = [
        ("smoothEdges", .smoothEdges), ("district", .district), ("shading", .shading), ("contactShadows", .contactShadows),
        ("reflections", .reflections), ("glow", .glow), ("haze", .haze), ("sunRays", .sunRays), ("particles", .particles),
        ("denseParticles", .denseParticles), ("grading", .grading), ("vignette", .vignette), ("depthOfField", .depthOfField),
        ("weather", .weather)
    ]

    // Effects that need the drawn picture.
    static let post: GraphicsFeatures = [
        .shading, .contactShadows, .reflections, .glow, .haze, .sunRays, .particles, .grading, .vignette, .depthOfField, .weather
    ]

    // RealityKit hands over an empty depth texture while multisampling is on, so these effects smooth the edges in a shader.
    static let depth: GraphicsFeatures = [.shading, .contactShadows, .reflections, .haze, .sunRays, .depthOfField, .weather]
    var usesMultisampling: Bool { contains(.smoothEdges) && isDisjoint(with: Self.depth) }

    init(rawValue: Int) { self.rawValue = rawValue }

    init(names: String) {
        let words = names.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        self = Self.named.reduce(into: []) { if words.contains($1.name) { $0.insert($1.feature) } }
    }

    var names: String { Self.named.filter { contains($0.feature) }.map(\.name).joined(separator: ",") }
}
