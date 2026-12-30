import BinoCore
import Foundation

enum Strings {
    static let demoData = "Демо-данные"
    static let more = "Ещё"
    static let done = "Готово"
    static let laterStage = "Настройки этого режима появятся на следующих этапах."

    enum Settings {
        static let title = "Настройки"
        static let theme = "Тема"
        static let themeFootnote = "«Известняк» и «Бетон» вечером сменяются тёмной парой вместе с системой."
        static let about = "О приложении"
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
        case .limestone: "Известняк"
        case .concrete: "Бетон"
        case .sand: "Песок"
        case .sage: "Шалфей"
        case .terracotta: "Терракота"
        case .olive: "Олива"
        case .graphite: "Графит"
        case .night: "Ночь"
        }
    }
}
