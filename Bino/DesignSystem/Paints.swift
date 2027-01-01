// Colours and ready sets offered for surfaces. The material ids are in Materials.
enum Paints {
    static let porcelain = "TilePorcelain#C9C3B8"
    static let facade = ["#ECE7DE", "#D9CFBF", "#C2B29B", "#B5764F", "#8A4B3A", "#9AA39A", "#7C8790", "#4A4B4D"]
}

extension FinishPart {
    // Eight shades that go well together.
    var shades: [String] {
        switch self {
        case .walls: ["#F2EEE6", "#E4DCCD", "#D3C6B4", "#C9CCC8", "#AEB8AC", "#9FB0BC", "#C7A58F", "#6F6A66"]
        case .ceiling: ["#FAF9F6", "#F2EEE6", "#E9E4DA", "#DDD8CF", "#D5D8D8", "#C9CCC8", "#B9B2A7", "#6F6A66"]
        case .floor: ["#E0C9A6", "#CFAE84", "#B58F66", "#94704E", "#70523A", "#4E3C30", "#C9C3BA", "#8E8880"]
        case .tile, .wallTile, .accent: ["#F1EFEC", "#DDD8CF", "#DCCBB2", "#B7BDB9", "#8FA79B", "#6D8596", "#B9795C", "#5A5854"]
        case .fabric: ["#E4DCCF", "#B9B2A7", "#8E9A8B", "#5B6B7E", "#A9826A", "#3E4148", "#7C4A3E", "#D9B98C"]
        }
    }
}

// Ready sets of tiles: floor, walls and the wall behind the bath.
struct TileSet: Identifiable {
    let title: String
    let floor: String, walls: String, accent: String
    var id: String { title }

    static let all = [
        TileSet(title: "Крупный керамогранит", floor: Paints.porcelain, walls: "TilePorcelain", accent: "TileTravertine"),
        TileSet(title: "Травертин", floor: "TileTravertine#CDBBA0", walls: "TileTravertine", accent: "TileTravertine#C2A886"),
        TileSet(title: "Терраццо", floor: "TileTerrazzo", walls: "TilePorcelain#E8E4DC", accent: "TileTerrazzo"),
        TileSet(title: "Вертикальный кабанчик", floor: "TileTerrazzo", walls: "TilePorcelain#EAE6DF", accent: "TileGlaze#8FA79B"),
        TileSet(title: "Мозаика в душевой", floor: "TilePorcelain#B9B5AE", walls: "TilePorcelain", accent: "TileMosaic#6D8596"),
        TileSet(title: "Светлый мрамор", floor: "TileMarble#DEDBD6", walls: "TileMarble", accent: "TileNero"),
        TileSet(title: "Тёмный камень", floor: "TileGraphite", walls: "TileGraphite#77736D", accent: "TileNero"),
        TileSet(title: "Терракота", floor: "TilePorcelain#CFC4B4", walls: "TilePorcelain#E8E0D4", accent: "TileGlaze#B9795C")
    ]
}

extension Finishes {
    static let sets: [(title: String, finishes: Finishes)] = [
        ("Светлый дуб", Finishes()),
        ("Тёплый орех", Finishes(floor: "WoodWalnut", walls: "#E4DCCD", tile: "TileMarble#DEDBD6", wallTile: "TileMarble", accent: "TileNero")),
        ("Шалфей", Finishes(walls: "#AEB8AC", tile: "TileTerrazzo", wallTile: "TilePorcelain#EAE6DF", accent: "TileGlaze#8FA79B")),
        ("Лофт", Finishes(floor: "WoodCharred", walls: "BrickRed", ceiling: "PlasterWarmGray", tile: "TileGraphite", wallTile: "TileGraphite#77736D", accent: "TileNero")),
        ("Камень", Finishes(floor: "TileTravertine", walls: "PlasterLimestone", tile: "TileTravertine#CDBBA0", wallTile: "TileTravertine", accent: "TileTravertine#C2A886"))
    ]
}
