import BinoCore
import Foundation

enum Strings {
    static let demoData = "Демо-данные"
    static let menu = "Меню"
    static let role = "Кто вы"
    static let allTools = "Все инструменты"
    static let done = "Готово"
    static let moreTools = "Показать все инструменты"
    static let lessTools = "Свернуть панель"
    static let selected = "Выбрано"
    static let appName = "Bino"
    static let flight = "Облёт дома"
    static let loading = "Готовим 3D-сцену"

    enum Hints {
        static let skip = "Пропустить"
        static let clear = "Понятно"
        static let again = "Показать подсказки снова"

        static func text(_ mode: AppMode) -> String {
            switch mode {
            case .project: "Шаг 1. Нажмите «Выбор дома» внизу. Панель внизу можно потянуть вверх."
            case .construction: "Шаг 2. Дом растёт по месяцам, шкалу можно двигать пальцем. Потом «К квартирам»."
            case .sales: "Шаг 3. Нажмите на окно дома, чтобы выбрать квартиру. «Подобрать» найдёт свободную."
            case .apartment: "Шаг 4. Стрелки ведут по комнатам. Нажмите на стену или диван, чтобы сменить отделку."
            }
        }
    }

    static let neighbours = "Соседние дома"
    static let southHouse = "Соседний дом"

    static func neighbours(_ mode: NeighbourMode) -> String {
        switch mode {
        case .auto: "Не закрывают вид"
        case .all: "Показать все"
        case .hidden: "Скрыть"
        }
    }

    enum Settings {
        static let title = "Настройки"
        static let theme = "Тема"
        static let themeFootnote = "«Как в системе» включает «Вечер» вместе с тёмным режимом iPhone."
        static let about = "О приложении"
        static let scene = "3D-сцена"
        static let quality = "Качество графики"
        static let qualityFootnote = "Низкое — без эффектов, Высокое — плавно, Ультра — с отражениями. Без 3D остаются схема дома, планы и расчёты."
        static let coolsDown = "Снижать при нагреве"
        static let effects = "Эффекты"
        static let showsScene = "Показывать 3D"
        static let joystick = "Джойстик и мини-план в квартире"
        static let motionLook = "Смотреть поворотом телефона"
        static let units = "Единицы"
        static let unitsValue = "метры, сомони"
        static let motionFootnote = "«Уменьшение движения» берётся из настроек iPhone."

        static func quality(_ quality: GraphicsQuality) -> String {
            switch quality {
            case .low: "Низкое"
            case .high: "Высокое"
            case .ultra: "Ультра"
            }
        }
    }

    enum Light {
        static let title = "Свет"
        static let time = "Время"
        static let evening = "Вечер"
        static let day = "День"
        static let weather = "Погода"
        static let windows = "Свет в окнах"
        static let facade = "Подсветка фасада"
        static let yard = "Фонари во дворе"
        static let footnote = "Окна и подсветка включаются после сдачи дома. «Случайно» зажигает часть проданных квартир."

        static func weather(_ weather: Weather) -> String {
            switch weather {
            case .clear: "Ясно"
            case .cloudy: "Облачно"
            case .rain: "Дождь"
            case .snow: "Снег"
            case .fog: "Туман"
            }
        }

        static func windows(_ lights: WindowLights) -> String {
            switch lights {
            case .off: "Выключен"
            case .random: "Случайно"
            case .all: "Все"
            case .selected: "Выбранная"
            }
        }
    }

    enum TimelineBar {
        static let label = "Шкала времени"
        static let previous = "На месяц назад"
        static let next = "На месяц вперёд"

        static func month(_ month: Int) -> String { "Месяц \(month)" }

        static func date(_ date: Date) -> String {
            var style = Date.FormatStyle(locale: Locale(identifier: "ru_RU"), calendar: Timeline.calendar)
            style.timeZone = Timeline.calendar.timeZone
            return date.formatted(style.month(.wide).year())
        }

        static func phase(_ phase: TimelinePhase) -> String {
            switch phase {
            case .emptySite:
                "Пустой участок"
            case .building(let stage, let progress):
                "\(Strings.stage(stage)), \(Int((progress * 100).rounded())) %"
            case .completed(let months) where months == 0:
                "Дом сдан"
            case .completed(let months):
                "После сдачи: \(months / 12) г. \(months % 12) мес."
            }
        }
    }

    static func role(_ role: Role) -> String {
        switch role {
        case .developer: "Я строю"
        case .buyer: "Я покупаю"
        }
    }

    static func mode(_ mode: AppMode) -> String {
        switch mode {
        case .project: "Проект"
        case .construction: "Стройка"
        case .sales: "Продажи"
        case .apartment: "Квартира"
        }
    }

    static func stage(_ stage: ConstructionStage) -> String {
        switch stage {
        case .site: "Участок и разрешения"
        case .excavation: "Котлован"
        case .foundation: "Фундамент"
        case .frame: "Каркас"
        case .roof: "Кровля"
        case .facade: "Фасад и окна"
        case .finishing: "Отделка"
        case .handover: "Благоустройство и сдача"
        }
    }

    static func theme(_ id: ThemeID) -> String {
        switch id {
        case .system: "Как в системе"
        case .day: "День"
        case .evening: "Вечер"
        }
    }

    static func rooms(_ count: Int) -> String { Formats.counted(count, "комната", "комнаты", "комнат") }

    static func sides(_ sides: [Side]) -> String { sides.map(side).joined(separator: " и ") }

    static func side(_ side: Side) -> String {
        switch side {
        case .south: "юг"
        case .north: "север"
        case .east: "восток"
        case .west: "запад"
        }
    }

    static func status(_ status: UnitStatus) -> String {
        switch status {
        case .free: "свободна"
        case .reserved: "бронь"
        case .sold: "продана"
        }
    }

    static func risk(_ risk: Risk) -> String {
        switch risk {
        case .permitDelay: "Задержка разрешений"
        case .materials: "Материалы дорожают"
        case .slowSales: "Продажи проседают"
        }
    }

    static func riskEffect(_ risk: Risk) -> String {
        switch risk {
        case .permitDelay: "Ещё 2 месяца к первому этапу"
        case .materials: "Затраты на 12 % выше с начала каркаса"
        case .slowSales: "С 4-го по 9-й месяц продаж темп на 40 % ниже"
        }
    }

    static func financing(_ financing: Financing) -> String {
        switch financing {
        case .ownFunds: "Свои и покупатели"
        case .credit: "С кредитом"
        }
    }

    static func windows(_ style: WindowStyle) -> String {
        switch style {
        case .narrow: "Узкие"
        case .wide: "Широкие"
        case .panoramic: "Панорамные"
        }
    }

    static func roof(_ style: RoofStyle) -> String {
        switch style {
        case .flat: "Плоская"
        case .garden: "Сад"
        case .pitched: "Скатная"
        }
    }

    static func balconies(_ style: BalconyStyle) -> String {
        switch style {
        case .none: "Без балконов"
        case .balcony: "Балконы"
        case .loggia: "Лоджии"
        case .ring: "По кругу"
        }
    }

    static func room(_ kind: RoomKind) -> String {
        switch kind {
        case .kitchenLiving: "Кухня-гостиная"
        case .living: "Гостиная"
        case .kitchen: "Кухня"
        case .bedroom: "Спальня"
        case .bathroom: "Санузел"
        case .hall: "Прихожая"
        case .storage: "Кладовая"
        case .stairs: "Лестница"
        case .workspace: "Рабочая зона"
        case .meeting: "Переговорная"
        case .reception: "Ресепшен"
        case .officeKitchen: "Кухня офиса"
        }
    }

    enum Project {
        static let choose = "Выбор дома"
        static let catalog = "Каталог домов"
        static let house = "Дом"
        static let floors = "Этажи"
        static let facade = "Фасад"
        static let sections = "Секции"
        static let build = "Построить"
        static let windows = "Окна"
        static let roof = "Крыша"
        static let balconies = "Балконы"
        static let shops = "Магазины на первом этаже"
        static let offices = "Офисы"

        static func officeFloors(_ count: Int) -> String { count == 0 ? "Нет" : Formats.counted(count, "этаж", "этажа", "этажей") }

        static let glass = "Стекло"
        static let glassGroup = "Стеклянные новостройки"

        static func tint(_ tint: GlassTint) -> String {
            switch tint {
            case .clear: "Прозрачное"
            case .blue: "Голубое"
            case .smoked: "Дымчатое"
            case .bronze: "Бронзовое"
            }
        }

        static let accent = "Детали"
        static let frame = "Рамы и карнизы"
        static let fixedFloors = "Этажность этого дома не меняется"
        static let reset = "Вернуть как в каталоге"

        static func facts(_ house: House) -> String {
            let premises = house.premises.map { " · помещений \($0.count)" } ?? ""
            let offices = house.offices.isEmpty ? "" : " · " + Formats.counted(house.offices.count, "офис", "офиса", "офисов")
            return "\(units(house))\(offices) · до \(house.maxFloors) эт.\(premises)"
        }

        static func stamp(_ house: House, months: Int) -> [StampCell] {
            func cell(_ count: Int, _ one: String, _ few: String, _ many: String) -> StampCell {
                StampCell(value: Formats.number(count), name: Formats.plural(count, one, few, many))
            }
            var cells = [cell(house.units.count, "квартира", "квартиры", "квартир")]
            if !house.offices.isEmpty { cells.append(cell(house.offices.count, "офис", "офиса", "офисов")) }
            cells.append(StampCell(value: "\(house.maxFloors)", name: "этажей, до"))
            if let premises = house.premises { cells.append(StampCell(value: "\(premises.count)", name: "помещений")) }
            return cells + [StampCell(value: "\(months)", name: "мес., срок")]
        }

        static func units(_ house: House) -> String { Formats.counted(house.units.count, "квартира", "квартиры", "квартир") }

    }

    enum Construction {
        static let disclaimer = "Упрощённая модель, вымышленные цены"
        static let simulate = "Построить"
        static let schedule = "Этапы"
        static let chooseFlat = "К квартирам"
        static let stop = "Пауза"
        static let risks = "Риски"
        static let calm = "Спокойный режим"
        static let financing = "Финансирование"
        static let creditTerms = "Лимит 40 % сметы, 18 % годовых. Берётся, когда не хватает кассы, и гасится, как только деньги появляются."
        static let estimate = "Смета по этапам"
        static let engineering = "Инженерные сети"
        static let report = "Касса и долг"
        static let totals = "Итоги"
        static let cash = "Касса"
        static let debt = "Долг"
        static let gap = "Кассовый разрыв"
        static let month = "Месяц"
        static let millions = "млн с."
        static let budget = "Смета"
        static let costs = "Затраты"
        static let revenue = "Выручка"
        static let interest = "Проценты"
        static let profit = "Прибыль"
        static let lowest = "Минимум кассы"
        static let peakDebt = "Максимум долга"
        static let sold = "Продано"
        static let unsold = "Осталось"

        static func ready(_ share: Double) -> String { "Готово \(Formats.percent(share))" }
        static func inMonth(_ value: Money, _ month: Int) -> String { "\(Formats.shortMoney(value)), месяц \(month)" }
        static func months(_ range: ClosedRange<Int>) -> String {
            range.count == 1 ? "мес. \(range.lowerBound)" : "мес. \(range.lowerBound)–\(range.upperBound)"
        }
    }

    enum Sales {
        static let floorNotBuilt = "этаж не построен"
        static let notBuilt = "Этажей пока нет, все квартиры в сетке"
        static let onHouse = "3D"
        static let grid = "Сетка"
        static let filters = "Фильтры"
        static let resetFilters = "Сбросить фильтры"
        static let rooms = "Комнаты"
        static let side = "Сторона"
        static let floors = "Этажи"
        static let price = "Цена до"
        static let anyPrice = "Любая"
        static let onlyFree = "Только свободные"
        static let open = "Зайти"
        static let showFree = "Подобрать"
        static let hint = "Нажмите на окно дома"
        static let close = "Закрыть"
        static let legend = "Обозначения"
        static let empty = "Под фильтры ничего не подходит"
        static let pace = "Темп"
        static let section = "Секция"
        static let revenue = "Поступления"

        static func sold(_ sold: Int, of all: Int) -> String { "\(sold) продано из \(all)" }
        static func found(_ count: Int) -> String { "Подходит: \(count)" }
        static func title(_ unit: BinoCore.Unit) -> String {
            switch unit.layoutID {
            case _ where unit.purpose == .office: "Офис \(unit.shownNumber)"
            case "house-150": "Таунхаус \(unit.number)"
            case "villa-320": "Вилла"
            default: "Квартира \(unit.number)"
            }
        }

        // Entrance, floor and order, the way people look for a door.
        static func place(_ unit: BinoCore.Unit, in house: House) -> String {
            guard house.parts.first(where: { $0.id == unit.part })?.isWholeHouse == false else { return "\(house.parts[unit.part].floors) этажа" }
            let entrance = house.spaces.contains { $0.entrance > 1 } ? "подъезд \(unit.entrance), " : ""
            return entrance + "\(unit.floor) этаж, \(unit.order)-\(unit.purpose == .office ? "й" : "я")"
        }

        static func kind(_ item: BoardUnit) -> String { item.unit.purpose == .office ? "офис с переговорной" : Strings.rooms(item.rooms) }
        static func block(_ unit: BinoCore.Unit, in house: House) -> String {
            house.parts[unit.part].isWholeHouse ? "Дом \(unit.part + 1)" : "Подъезд \(unit.entrance)"
        }
        static func paceValue(_ pace: Int) -> String { "до \(pace) в месяц" }

        static func spoken(_ item: BoardUnit) -> String {
            let thousands = Int(item.price.somoni / 1_000)
            let price = thousands < 1_000
                ? "\(thousands) \(Formats.plural(thousands, "тысяча", "тысячи", "тысяч")) сомони"
                : "\(Formats.decimal(Double(thousands) / 1_000, digits: 2)) миллиона сомони"
            return "\(title(item.unit)), \(item.unit.floor) этаж, \(kind(item)), "
                + "\(Formats.decimal(item.area)) квадратного метра, \(Strings.status(item.status)), \(price)"
        }
    }

    enum Plan {
        static let officeMark = "оф"
        static let wall = "Общая стена"
        static let noNeighbour = "Внешние стены не двигаются: за ними улица, коридор или другой корпус"
        static let area = "Площадь"
        static let core = "Лифты"
        static let corridor = "Коридор"
        static let north = "С"
        static let floorHint = "Нажмите на квартиру"
        static let houseHint = "Нажмите на этаж"

        static func scope(_ scope: PlanScope) -> String {
            switch scope {
            case .house: "Дом"
            case .floor: "Этаж"
            case .flat: "Квартира"
            }
        }

        static func purpose(_ purpose: SpacePurpose) -> String {
            switch purpose {
            case .flat: "Квартиры"
            case .office: "Офисы"
            case .shop: "Магазины"
            case .technical: "Технический этаж"
            }
        }

        static func neighbour(_ unit: BinoCore.Unit) -> String { unit.purpose == .office ? "оф. \(unit.shownNumber)" : "кв. \(unit.number)" }
        static func side(_ edge: PlanEdge, _ unit: BinoCore.Unit) -> String { "\(edge == .left ? "Слева" : "Справа"), \(neighbour(unit))" }
        static func preset(_ layout: Layout) -> String { layout.levels.count > 1 ? layout.title : Strings.rooms(layout.roomCount) + ", как \(layout.title)" }
        static func floor(_ floor: Int) -> String { "Этаж \(floor)" }
        static func entrance(_ number: Int) -> String { "Подъезд \(number)" }
        static func change(_ unit: BinoCore.Unit, from: Double, to: Double) -> String { "\(Sales.title(unit)): \(Formats.area(from)) → \(Formats.area(to))" }
        static func still(_ unit: BinoCore.Unit, _ area: Double) -> String { "\(Sales.title(unit)): \(Formats.area(area)). Сколько прибавим здесь, столько уйдёт там" }

        static func stop(_ stop: BorderLimit.Stop, neighbour: BinoCore.Unit) -> String {
            let owner = stop.isNeighbour ? Plan.neighbour(neighbour) : "здесь"
            return switch stop.issue {
            case .flat(let minimum): "Дальше нельзя, \(owner): вся площадь меньше \(Formats.area(minimum))"
            case .room(let kind, let minimum): "Дальше нельзя, \(owner): \(Strings.room(kind).lowercased()) меньше \(Formats.area(minimum))"
            case .narrow(let kind, let minimum): "Дальше нельзя, \(owner): \(Strings.room(kind).lowercased()) уже \(Formats.length(minimum))"
            case nil: "Дальше нельзя, \(owner): стены сойдутся"
            }
        }
    }

    enum Show {
        static let title = "Презентация"
        static let stop = "Закончить показ"
        static let next = "Дальше"
        static let construction = "Как он строится"
        static let evening = "Вечером"
        static let share = "Поделиться квартирой"
        static let shareShort = "Поделиться"
        static let picture = "Отправить картинкой"
        static let document = "Отправить PDF"
        static let failed = "Карточка не получилась, попробуйте ещё раз"
        static let shareNote = "На снимке то, что сейчас на экране. Карточка уходит только туда, куда вы её отправите"

        static func view(_ floor: Int) -> String { "Вид с \(floor) этажа" }
        static func windows(_ sides: [Side]) -> String { "окна на \(Strings.sides(sides))" }
    }

    enum Compare {
        static let title = "Сравнить квартиры"
        static let short = "Сравнить"
        static let empty = "Выберите две или три квартиры"
        static let add = "Добавить к сравнению"
        static let remove = "Убрать"
        static let best = "Лучше"
        static let price = "Цена"
        static let sun = "Солнце 21 декабря"
        static let view = "Вид из окна"
        static let place = "Где"
        static let rooms = "Что внутри"
        static let status = "Статус"

        static func height(_ metres: Double) -> String { "\(Int(metres.rounded())) м над землёй" }
    }

    enum Bill {
        static let title = "Материалы и подробности"
        static let short = "Материалы"
        static let house = "Материалы всего дома"
        static let total = "Всего, материалы и работа"
        static let note = "Количество посчитано по стенам и проёмам. Цены: демо-данные"
        static let perMetre = "На квадратный метр"

        static func item(_ item: BillItem) -> String {
            switch item {
            case .floor: "Пол"
            case .floorTile: "Плитка на пол"
            case .wallTile: "Плитка на стены"
            case .paint: "Стены под отделку"
            case .ceiling: "Потолок"
            case .skirting: "Плинтус"
            case .door: "Двери в комнаты"
            case .entranceDoor: "Входные двери"
            case .window: "Окна"
            }
        }

        static func quantity(_ line: BillLine) -> String {
            switch line.item.measure {
            case .squareMetres: Formats.area(line.quantity)
            case .metres: "\(Formats.decimal(line.quantity)) м"
            case .pieces: "\(Formats.number(Int(line.quantity))) шт."
            }
        }

        static func rate(_ item: BillItem) -> String {
            let unit = switch item.measure {
            case .squareMetres: "м²"
            case .metres: "м"
            case .pieces: "шт."
            }
            return "\(Formats.number(DemoRates.price(item))) с. за \(unit)"
        }
    }

    static func furniture(_ kind: FurnitureKind) -> String {
        switch kind {
        case .sofa: "Диван"
        case .cornerSofa: "Угловой диван"
        case .armchair: "Кресло"
        case .coffeeTable: "Журнальный стол"
        case .tvStand: "Телевизор"
        case .bookcase: "Стеллаж"
        case .rug: "Ковёр"
        case .floorLamp: "Торшер"
        case .plant: "Растение"
        case .doubleBed: "Двуспальная кровать"
        case .singleBed: "Односпальная кровать"
        case .nightstand: "Тумба"
        case .wardrobe: "Шкаф"
        case .dresser: "Комод"
        case .desk: "Письменный стол"
        case .officeChair: "Рабочее кресло"
        case .crib: "Детская кроватка"
        case .kitchenRun: "Кухонный гарнитур"
        case .kitchenIsland: "Остров"
        case .fridge: "Холодильник"
        case .stove: "Плита"
        case .diningTable: "Обеденный стол"
        case .roundTable: "Круглый стол"
        case .chair: "Стул"
        case .barStool: "Барный стул"
        case .bathtub: "Ванна"
        case .shower: "Душ"
        case .toilet: "Унитаз"
        case .sink: "Раковина"
        case .washer: "Стиральная машина"
        case .shoeRack: "Обувница"
        case .coatRack: "Вешалка"
        }
    }

    static func furnitureGroup(_ group: FurnitureKind.Group) -> String {
        switch group {
        case .living: "Гостиная"
        case .bedroom: "Спальня"
        case .kitchen: "Кухня"
        case .bathroom: "Санузел"
        case .hall: "Прихожая"
        }
    }

    static func placement(_ issue: PlacementIssue) -> String {
        switch issue {
        case .crossesWall: "пересекает стену"
        case .blocksDoor: "мешает двери"
        case .outside: "стоит вне квартиры"
        case .overlapsItem: "пересекает другой предмет"
        }
    }

    static func issue(_ issue: LayoutIssue) -> String {
        switch issue {
        case .flatTooSmall(let area, let minimum):
            "Квартира \(Formats.area(area)), нужно от \(Formats.area(minimum))"
        case .roomTooSmall(_, _, let area, let minimum):
            "\(Formats.area(area)), нужно от \(Formats.area(minimum))"
        case .kitchenZoneTooSmall(_, _, let area, let minimum):
            "Зона кухни \(Formats.area(area)), нужно от \(Formats.area(minimum))"
        case .ceilingTooLow(let height, let minimum):
            "Потолок \(Formats.length(height)), нужно от \(Formats.length(minimum))"
        case .noWindow: "Нет окна"
        case .windowTooSmall: "Окно мало для такой площади"
        case .windowTooLarge: "Окно велико для такой площади"
        case .unreachable: "Нет прохода от входа"
        case .doorWithoutWall: "Двери не хватает стены"
        case .roomsOverlap: "Комнаты пересекаются"
        case .bathroomAboveRoom: "Санузел над жилой комнатой"
        }
    }

    enum Apartment {
        static let undo = "Отменить"
        static let redo = "Повторить"
        static let add = "Добавить"
        static let wall = "Стена"
        static let door = "Дверь"
        static let window = "Окно"
        static let furniture = "Мебель"
        static let turn = "Повернуть"
        static let delete = "Удалить"
        static let roomKind = "Тип комнаты"
        static let wider = "Шире"
        static let narrower = "Уже"
        static let size = "Размер"
        static let presets = "Готовая планировка"
        static let width = "Ширина"
        static let depth = "Глубина"
        static let totalArea = "Общая площадь"
        static let checks = "Проверка норм"
        static let allGood = "Нарушений нет"
        static let rulesNote = "СП 54.13330. Площади по осям стен. Нарушения не мешают редактировать."
        static let readyFurniture = "Расставить мебель"
        static let clearFurniture = "Убрать всю мебель"
        static let reset = "Вернуть исходный план"
        static let level = "Уровень"
        static let plan = "План квартиры"
        static let drawWall = "Проведите пальцем там, где нужна стена"
        static let edit = "Изменить"
        static let editPlan = "Изменить планировку и мебель"
        static let undoAll = "Отменить всё"
        static let editHintModel = "Одним пальцем мебель, двумя поворот"
        static let dragHint = "Тяните стены, окна, двери и мебель"
        static let cancel = "Отмена"

        static func levelNumber(_ index: Int) -> String { "\(index + 1)" }
        static func summary(_ area: Double, _ rooms: Int) -> String { rooms == 0 ? Formats.area(area) : "\(Formats.area(area)) · \(Strings.rooms(rooms))" }
        static func issues(_ count: Int) -> String { Formats.counted(count, "нарушение", "нарушения", "нарушений") }

        static let joystick = "Ходьба"
        static let joystickHint = "Потяните в нужную сторону. Комнату можно выбрать и в списке."
        static let map = "План этажа"
        static let flat = "2D"
        static let model = "3D"
        static let tour = "Экскурсия"
        static let stopTour = "Пауза"
        static let nextRoom = "Следующая комната"
        static let previousRoom = "Предыдущая комната"
        static let ruler = "Размеры комнаты"
        static let brush = "Отделка"
        static let close = "Закрыть"
        static let enterRoom = "Открывает осмотр этой комнаты"
        static let otherFloors = "Вид с других этажей"
        static let back = "Вернуться в комнату"
        static let rooms = "Комнаты"
        static let date = "Дата"
        static let time = "Время"
        static let floor = "Этаж"
        static let sunNow = "Сейчас солнце светит в окно"
        static let noSunNow = "Сейчас прямого солнца нет"
        static let sunHoursTitle = "Прямое солнце в комнате"
        static let sunNote = "По геометрии, без гор и облаков. Не расчёт инсоляции по нормам."
        static let sets = "Готовые наборы отделки"
        static let afterHandover = "Так будет после сдачи дома"

        static func sunHours(_ minutes: Int) -> String { "Прямое солнце в комнате: \(Formats.duration(minutes)) за день" }

        static func winterSun(_ minutes: Int, open: Int) -> String {
            let value = minutes == 0 ? "21 декабря прямого солнца нет." : "21 декабря прямого солнца \(Formats.duration(minutes))."
            if open == 0 { return "\(value) Окна не выходят на солнечную сторону." }
            if minutes == 0 { return "\(value) Соседний дом 30 м закрывает низкое зимнее солнце." }
            if minutes < open { return "\(value) Без соседнего дома было бы \(Formats.duration(open))." }
            return "\(value) Соседний дом не мешает."
        }

        static let ownShade = "Свой цвет"
        static let keepColor = "Сохранить в мои цвета"
        static func shade(_ hex: String) -> String { "Оттенок \(hex)" }
        static let lighter = "Светлее", darker = "Темнее", warmer = "Теплее", colder = "Холоднее"
        static let wholeFlat = "На всю квартиру"
        static let revert = "Вернуть"
        static let tileSets = "Наборы"

        static func finish(_ part: FinishPart) -> String {
            switch part {
            case .floor: "Пол"
            case .walls: "Стены"
            case .ceiling: "Потолок"
            case .tile: "Пол санузла"
            case .wallTile: "Стены санузла"
            case .accent: "Акцент"
            case .fabric: "Ткань"
            }
        }

        static func day(_ day: SunDay) -> String {
            switch day {
            case .timeline: "Месяц по шкале"
            case .march: "21 марта"
            case .june: "21 июня"
            case .december: "21 декабря"
            }
        }

        static func tab(_ tab: ApartmentTab) -> String {
            switch tab {
            case .walk: "Осмотр"
            case .plan: "План"
            case .finish: "Отделка"
            case .sun: "Солнце"
            case .view: "Вид"
            }
        }
    }
}
