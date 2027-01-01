public enum Catalog {
    private static let twoByTwo: [Side] = [.south, .south, .north, .north]
    private static let slabMix = ["2k-49", "2k-55", "1k-36", "3k-72", "2k-49", "2k-55", "1k-36", "3k-72"]

    // The twelve houses of the specification.
    public static let all: [HouseType] = [
        HouseType(
            id: "tower", name: "Точечная башня", summary: "Восьмигранник с кольцевыми балконами",
            floors: .adjustable(20...34), sections: nil,
            arrangement: .octagon(size: 24, floors: 28, mix: ["3k-72", "2k-55", "2k-49", "3k-72", "2k-55", "2k-49"]),
            area: 58, price: 11_000, cost: 8_800, ownFunds: Money(somoni: 6_000_000), salesPace: 6, premises: nil,
            look: HouseLook(facade: "GlassSmoked", accent: "PlasterMilk", windows: .panoramic, balconies: .ring),
            allowsShops: true
        ),
        HouseType(
            id: "sectional", name: "Секционный дом", summary: "Три секции с перепадом высот",
            floors: .adjustable(9...16), sections: SectionRule(standard: 3, range: 2...5),
            arrangement: .row(
                width: 20, depth: 14, floors: [12, 14], sides: twoByTwo, mix: ["2k-49", "3k-72", "2k-55", "1k-36"]
            ),
            area: 55, price: 7_000, cost: 5_600, ownFunds: Money(somoni: 2_000_000), salesPace: 8, premises: nil,
            look: HouseLook(facade: "PlasterLimestone", accent: "BrickTerracotta"),
            allowsShops: true
        ),
        HouseType(
            id: "slab", name: "Дом-пластина", summary: "Длинный дом с полосами лоджий",
            floors: .adjustable(12...20), sections: nil,
            arrangement: .row(
                width: 70, depth: 15, floors: [17],
                sides: Array(repeating: .south, count: 8) + Array(repeating: .north, count: 8), mix: slabMix + slabMix
            ),
            area: 52, price: 6_500, cost: 5_200, ownFunds: Money(somoni: 4_000_000), salesPace: 12, premises: nil,
            look: HouseLook(facade: "PlasterMilk", accent: "PlasterSage", balconies: .loggia),
            allowsShops: true
        ),
        HouseType(
            id: "courtyard", name: "Квартал с двором", summary: "Четыре корпуса вокруг двора без машин",
            floors: .adjustable(5...9), sections: nil,
            arrangement: .courtyard(
                length: 42.25, depth: 14.25, floors: [8, 6, 7, 9],
                mix: ["2k-55", "3k-72", "2k-49", "3k-72", "2k-55", "3k-72", "2k-49", "2k-55"]
            ),
            area: 60, price: 8_500, cost: 6_800, ownFunds: Money(somoni: 5_000_000), salesPace: 10, premises: nil,
            look: HouseLook(facade: "BrickRed", accent: "StoneTravertine"),
            allowsShops: true
        ),
        HouseType(
            id: "cascade", name: "Каскад с террасами", summary: "Шесть ступеней с садом на каждой",
            floors: .fixed, sections: nil,
            arrangement: .row(
                width: 18, depth: 18, floors: [4, 6, 8, 10, 12, 14], sides: twoByTwo,
                mix: ["3k-72", "2k-55", "3k-72", "2k-55"]
            ),
            area: 64, price: 10_000, cost: 8_000, ownFunds: Money(somoni: 5_000_000), salesPace: 8, premises: nil,
            look: HouseLook(facade: "PlasterSandstone", accent: "WoodLarch", roof: .garden),
            allowsShops: true
        ),
        HouseType(
            id: "corner", name: "Угловой дом", summary: "Два крыла и стеклянное кафе в углу",
            floors: .adjustable(8...12), sections: nil,
            arrangement: .corner(
                front: 34, wing: 20, depth: 14, floors: 10,
                frontMix: ["2k-49", "3k-72", "2k-55", "1k-36", "3k-72", "2k-49"],
                wingMix: ["3k-72", "2k-55", "1k-36", "3k-72"]
            ),
            area: 56, price: 8_000, cost: 6_400, ownFunds: Money(somoni: 3_000_000), salesPace: 6, premises: nil,
            look: HouseLook(facade: "BrickSand", accent: "BrickDarkClinker"),
            allowsShops: true
        ),
        HouseType(
            id: "club", name: "Клубный дом", summary: "Большие террасы, дерево и сад на крыше",
            floors: .adjustable(4...7), sections: nil,
            arrangement: .row(
                width: 32, depth: 19, floors: [5], sides: twoByTwo, mix: Array(repeating: "4k-110", count: 4)
            ),
            area: 110, price: 14_000, cost: 11_000, ownFunds: Money(somoni: 3_000_000), salesPace: 2, premises: nil,
            look: HouseLook(facade: "StoneTravertine", accent: "WoodThermoPine", windows: .panoramic, roof: .garden),
            allowsShops: false
        ),
        HouseType(
            id: "townhouses", name: "Таунхаусы", summary: "Ряд домов со скатными крышами и садиками",
            floors: .fixed, sections: SectionRule(standard: 7, range: 4...10),
            arrangement: .houses(width: 6.8, depth: 9.2, floors: 3, layout: "house-150"),
            area: 150, price: 9_000, cost: 7_000, ownFunds: Money(somoni: 2_000_000), salesPace: 1, premises: nil,
            look: HouseLook(facade: "BrickWhite", accent: "WoodCharred", roof: .pitched, balconies: .none),
            allowsShops: false
        ),
        HouseType(
            id: "villa", name: "Вилла", summary: "Консоль второго этажа над бассейном",
            floors: .fixed, sections: nil,
            arrangement: .houses(width: 17, depth: 10.8, floors: 2, layout: "villa-320"),
            area: 320, price: 12_000, cost: 9_000, ownFunds: Money(somoni: 1_000_000), salesPace: 1, premises: nil,
            look: HouseLook(facade: "PlasterMilk", accent: "WoodWalnut", windows: .panoramic, balconies: .none),
            allowsShops: false
        ),
        HouseType(
            id: "podium", name: "Стилобат и башня", summary: "Магазины внизу и сад на крыше стилобата",
            floors: .fixed, sections: nil,
            arrangement: .podium(
                width: 48, depth: 30, floors: 3, towerSize: 22, towerFloors: 24,
                mix: ["3k-72", "2k-55", "3k-72", "2k-55", "3k-72", "2k-49"]
            ),
            area: 62, price: 10_500, cost: 8_400, ownFunds: Money(somoni: 6_000_000), salesPace: 6,
            premises: Premises(count: 6, area: 600, price: 9_000),
            look: HouseLook(facade: "MetalBronze", accent: "StoneGrayLimestone", windows: .panoramic, roof: .garden),
            allowsShops: false
        ),
        HouseType(
            id: "wave", name: "Волна", summary: "Фасад, изогнутый по дуге",
            floors: .fixed, sections: nil,
            arrangement: .arc(
                radius: 90, width: 7.6, depth: 13,
                floors: [8, 9, 9, 10, 10, 10, 10, 10, 10, 10, 10, 9, 9, 8], layout: "3k-72"
            ),
            area: 72, price: 9_500, cost: 7_600, ownFunds: Money(somoni: 4_000_000), salesPace: 6, premises: nil,
            look: HouseLook(facade: "PlasterMilk", accent: "WoodLightOak"),
            allowsShops: false
        ),
        HouseType(
            id: "arch", name: "Дом-арка", summary: "Две башни и мост над проездом",
            floors: .fixed, sections: nil,
            arrangement: .arch(
                towerSize: 17, gap: 30, floors: 14, bridgeFloors: 4,
                towerMix: ["3k-72", "2k-49", "2k-55", "2k-49"],
                bridgeMix: ["3k-72", "2k-55", "2k-49", "3k-72", "2k-55", "2k-49"]
            ),
            area: 57, price: 9_000, cost: 7_200, ownFunds: Money(somoni: 4_000_000), salesPace: 6, premises: nil,
            look: HouseLook(facade: "StoneGrayLimestone", accent: "MetalCopper"),
            allowsShops: false
        )
    ]

    // Newer houses of glass. Areas, prices and terms are demo data.
    public static let glass: [HouseType] = [
        HouseType(
            id: "skyscraper", name: "Стеклянный небоскрёб", summary: "Сплошное стекло, 100 этажей и светящаяся вершина",
            floors: .adjustable(40...100), sections: nil,
            arrangement: .stack(Stack(
                size: 40, floors: 100, lobby: 3, officeShare: 0.2, sides: aroundEight,
                mix: ["3k-72", "2k-55", "3k-72", "3k-72", "3k-72", "2k-55", "3k-72", "3k-72"],
                topFloors: 4, topSides: [.south, .west, .north, .east], topMix: ["4k-110"], taper: 0.996
            )),
            area: 69, price: 15_000, cost: 14_000, ownFunds: Money(somoni: 60_000_000), salesPace: 13,
            premises: Premises(count: 6, area: 150, price: 22_000),
            look: HouseLook(facade: "GlassSmoked", accent: "MetalSteel", windows: .panoramic, balconies: .none, glass: .blue),
            allowsShops: false, officeFloors: 20
        ),
        HouseType(
            id: "glassHouse", name: "Стеклянный дом", summary: "Офисы внизу и сад за стеклом на крыше",
            floors: .adjustable(8...30), sections: nil,
            arrangement: .row(width: 21, depth: 16, floors: [12, 9], sides: twoByTwo, mix: ["3k-72", "2k-55", "2k-55", "3k-72"]),
            area: 63, price: 11_500, cost: 9_200, ownFunds: Money(somoni: 4_000_000), salesPace: 5, premises: nil,
            look: HouseLook(facade: "GlassSmoked", accent: "MetalSteel", windows: .panoramic, roof: .garden, balconies: .none, glass: .clear),
            allowsShops: true, officeFloors: 2
        ),
        HouseType(
            id: "spiral", name: "Спиральная башня", summary: "Каждый этаж повёрнут: стеклянный вихрь до неба",
            floors: .adjustable(40...80), sections: nil,
            arrangement: .stack(Stack(
                size: 30, floors: 60, lobby: 2, sides: [.south, .south, .west, .north, .north, .east],
                mix: ["3k-72", "2k-55", "2k-55", "3k-72", "2k-55", "2k-55"],
                topFloors: 3, topSides: [.south, .west, .north, .east], topMix: ["4k-110"], turn: 2.5, taper: 0.998
            )),
            area: 62, price: 15_000, cost: 12_500, ownFunds: Money(somoni: 20_000_000), salesPace: 8,
            premises: Premises(count: 4, area: 120, price: 20_000),
            look: HouseLook(facade: "GlassSmoked", accent: "MetalSteel", windows: .panoramic, balconies: .none, glass: .clear),
            allowsShops: false
        )
    ]
    private static let aroundEight: [Side] = [.south, .south, .south, .west, .north, .north, .north, .east]

    public static func type(_ id: String) -> HouseType? { (all + glass).first { $0.id == id } }
}
