import SwiftUI

enum MaterialGroup: CaseIterable {
    case plaster, brick, stone, metalAndGlass, wood

    var title: String {
        switch self {
        case .plaster: "Штукатурка"
        case .brick: "Кирпич и керамика"
        case .stone: "Камень"
        case .metalAndGlass: "Металл и стекло"
        case .wood: "Дерево"
        }
    }
}

struct SurfaceMaterial: Identifiable, Hashable {
    let id: String
    let title: String
    let group: MaterialGroup
    let roughness: Float
    let metallic: Float
    // A colour of its own instead of the one in the palette.
    var tone: String?

    var color: Color { Color(hex: tone ?? id) ?? Color("Materials/\(id)") }
    var isTile: Bool { id.hasPrefix("Tile") }
    // Name of the tile pattern: "TileMarble" is laid with "marble".
    var pattern: String? { isTile ? Materials.patterns[id] : nil }
}

extension Color {
    // Own plaster colours are kept as "#RRGGBB" in place of a palette id.
    init?(hex: String) {
        guard hex.hasPrefix("#"), let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(
            .sRGB, red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255
        )
    }

    var hex: String {
        let color = resolve(in: EnvironmentValues())
        let parts = [color.red, color.green, color.blue].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", parts[0], parts[1], parts[2])
    }
}

enum Materials {
    // "WoodWalnut#8A6A50" is walnut stained in that colour.
    static func material(_ id: String) -> SurfaceMaterial {
        if let known = (all + tiles + fabrics).first(where: { $0.id == id }) { return known }
        if let mark = id.firstIndex(of: "#"), mark > id.startIndex {
            var stained = material(String(id[..<mark]))
            stained.tone = String(id[mark...])
            return stained
        }
        return SurfaceMaterial(id: id, title: "Свой цвет", group: .plaster, roughness: 0.9, metallic: 0)
    }

    static func base(of id: String) -> String { id.hasPrefix("#") ? "PlasterMilk" : String(id.prefix { $0 != "#" }) }

    // Paint is only a colour, everything else keeps its pattern.
    static func stained(_ id: String, _ hex: String) -> String {
        let base = base(of: id)
        return base.hasPrefix("Plaster") || fabrics.contains { $0.id == id } ? hex : base + hex
    }

    // Two sliders, each from -5 to 5: darker to lighter and colder to warmer.
    static func adjusted(_ color: Color, light: Int, warm: Int) -> String {
        let part = color.resolve(in: EnvironmentValues()), share = Float(abs(light)) * 0.09, goal: Float = light > 0 ? 1 : 0, heat = Float(warm)
        func mix(_ value: Float, _ gain: Float) -> Double { Double(min(max((value + (goal - value) * share) * (1 + gain * heat), 0), 1)) }
        return Color(.sRGB, red: mix(part.red, 0.022), green: mix(part.green, 0.002), blue: mix(part.blue, -0.05)).hex
    }

    static let patterns = [
        "TilePorcelain": "porcelain", "TileGraphite": "porcelain", "TileTravertine": "travertine", "TileTerrazzo": "terrazzo", "TileMarble": "marble",
        "TileNero": "nero", "TileGlaze": "glaze", "TileMosaic": "mosaic"
    ]

    static let tiles: [SurfaceMaterial] = [
        .init(id: "TilePorcelain", title: "Керамогранит 60×120", group: .stone, roughness: 1, metallic: 0, tone: "#DDD8CF"),
        .init(id: "TileTravertine", title: "Травертин 60×120", group: .stone, roughness: 1, metallic: 0, tone: "#DCCBB2"),
        .init(id: "TileTerrazzo", title: "Терраццо 60×60", group: .stone, roughness: 1, metallic: 0, tone: "#E6E1DA"),
        .init(id: "TileMarble", title: "Мрамор 60×120", group: .stone, roughness: 1, metallic: 0, tone: "#F1EFEC"),
        .init(id: "TileGlaze", title: "Кабанчик 7,5×30", group: .stone, roughness: 1, metallic: 0, tone: "#EEEAE2"),
        .init(id: "TileMosaic", title: "Мозаика 5×5", group: .stone, roughness: 1, metallic: 0, tone: "#8FA79B"),
        .init(id: "TileGraphite", title: "Тёмный керамогранит", group: .stone, roughness: 1, metallic: 0, tone: "#5A5854"),
        .init(id: "TileNero", title: "Чёрный мрамор", group: .stone, roughness: 1, metallic: 0, tone: "#6B6966")
    ]

    // Upholstery, kept as plain colours.
    static let fabrics: [SurfaceMaterial] = [
        ("#E4DCCF", "Слоновая кость"), ("#B9B2A7", "Тёплый серый"), ("#8E9A8B", "Шалфей"), ("#5B6B7E", "Синий туман"), ("#A9826A", "Кэмел"), ("#3E4148", "Антрацит")
    ].map { SurfaceMaterial(id: $0.0, title: $0.1, group: .plaster, roughness: 0.95, metallic: 0) }

    static let all: [SurfaceMaterial] = [
        .init(id: "PlasterLimestone", title: "Известняк", group: .plaster, roughness: 0.9, metallic: 0),
        .init(id: "PlasterMilk", title: "Молочный", group: .plaster, roughness: 0.9, metallic: 0),
        .init(id: "PlasterSandstone", title: "Песчаник", group: .plaster, roughness: 0.9, metallic: 0),
        .init(id: "PlasterOchre", title: "Охра", group: .plaster, roughness: 0.9, metallic: 0),
        .init(id: "PlasterSage", title: "Шалфей", group: .plaster, roughness: 0.9, metallic: 0),
        .init(id: "PlasterWarmGray", title: "Серый тёплый", group: .plaster, roughness: 0.9, metallic: 0),

        .init(id: "BrickRed", title: "Красный кирпич", group: .brick, roughness: 0.85, metallic: 0),
        .init(id: "BrickTerracotta", title: "Терракота", group: .brick, roughness: 0.8, metallic: 0),
        .init(id: "BrickDarkClinker", title: "Клинкер тёмный", group: .brick, roughness: 0.7, metallic: 0),
        .init(id: "BrickWhite", title: "Белый кирпич", group: .brick, roughness: 0.85, metallic: 0),
        .init(id: "BrickSand", title: "Песочный кирпич", group: .brick, roughness: 0.85, metallic: 0),
        .init(id: "CeramicGreenGlaze", title: "Глазурь зелёная", group: .brick, roughness: 0.25, metallic: 0),

        .init(id: "StoneTravertine", title: "Травертин", group: .stone, roughness: 0.6, metallic: 0),
        .init(id: "StoneGrayLimestone", title: "Известняк серый", group: .stone, roughness: 0.75, metallic: 0),
        .init(id: "StoneDarkGranite", title: "Гранит тёмный", group: .stone, roughness: 0.4, metallic: 0),
        .init(id: "StoneBasalt", title: "Базальт", group: .stone, roughness: 0.65, metallic: 0),
        .init(id: "StoneMarble", title: "Мрамор", group: .stone, roughness: 0.25, metallic: 0),
        .init(id: "StonePinkTuff", title: "Туф розовый", group: .stone, roughness: 0.9, metallic: 0),

        .init(id: "MetalGraphite", title: "Графит", group: .metalAndGlass, roughness: 0.5, metallic: 1),
        .init(id: "MetalBronze", title: "Бронза", group: .metalAndGlass, roughness: 0.35, metallic: 1),
        .init(id: "MetalCopper", title: "Медь", group: .metalAndGlass, roughness: 0.35, metallic: 1),
        .init(id: "MetalSteel", title: "Сталь", group: .metalAndGlass, roughness: 0.3, metallic: 1),
        .init(id: "GlassDark", title: "Стекло тёмное", group: .metalAndGlass, roughness: 0.05, metallic: 0),
        .init(id: "GlassSmoked", title: "Стекло дымчатое", group: .metalAndGlass, roughness: 0.05, metallic: 0),

        .init(id: "WoodLarch", title: "Лиственница", group: .wood, roughness: 0.65, metallic: 0),
        .init(id: "WoodLightOak", title: "Дуб светлый", group: .wood, roughness: 0.6, metallic: 0),
        .init(id: "WoodWalnut", title: "Орех", group: .wood, roughness: 0.55, metallic: 0),
        .init(id: "WoodCharred", title: "Обожжённое", group: .wood, roughness: 0.85, metallic: 0),
        .init(id: "WoodThermoPine", title: "Термососна", group: .wood, roughness: 0.65, metallic: 0),
        .init(id: "WoodBamboo", title: "Бамбук", group: .wood, roughness: 0.55, metallic: 0)
    ]
}
