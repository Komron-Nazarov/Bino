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

    var color: Color { Color(hex: id) ?? Color("Materials/\(id)") }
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
    static func material(_ id: String) -> SurfaceMaterial {
        if let known = (all + fabrics).first(where: { $0.id == id }) { return known }
        return SurfaceMaterial(id: id, title: "Свой цвет", group: .plaster, roughness: 0.9, metallic: 0)
    }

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
