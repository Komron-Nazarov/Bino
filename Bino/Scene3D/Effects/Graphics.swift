import Foundation


enum GraphicsQuality: String, CaseIterable {
    case low, high, ultra

    var lower: GraphicsQuality { self == .ultra ? .high : .low }

    var features: GraphicsFeatures {
        switch self {
        case .low: []
        case .high: [.smoothEdges, .district, .shading, .glow]
        case .ultra: [.smoothEdges, .district, .shading, .glow, .contactShadows, .reflections]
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

    static let named: [(name: String, feature: GraphicsFeatures)] = [
        ("smoothEdges", .smoothEdges), ("district", .district), ("shading", .shading), ("contactShadows", .contactShadows),
        ("reflections", .reflections), ("glow", .glow)
    ]

    // Effects that need the drawn picture.
    static let post: GraphicsFeatures = [.shading, .contactShadows, .reflections, .glow]

    // RealityKit hands over an empty depth texture while multisampling is on, so these effects smooth the edges in a shader.
    static let depth: GraphicsFeatures = [.shading, .contactShadows, .reflections]
    var usesMultisampling: Bool { contains(.smoothEdges) && isDisjoint(with: Self.depth) }

    init(rawValue: Int) { self.rawValue = rawValue }

    init(names: String) {
        let words = names.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        self = Self.named.reduce(into: []) { if words.contains($1.name) { $0.insert($1.feature) } }
    }

    var names: String { Self.named.filter { contains($0.feature) }.map(\.name).joined(separator: ",") }
}
