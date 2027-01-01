import BinoCore
import Foundation

// Keeps the project between launches as plain values, one key each.
@MainActor
struct ProjectStore {
    private enum Key: String { case type, house, month, role, mode, financing, risks, unit, tab, light, minutes, colors }
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var config: ProjectConfig {
        get {
            let type = text(.type).flatMap(Catalog.type) ?? Catalog.type("sectional") ?? Catalog.all[0]
            #if DEBUG
            // -shops YES and -offices N show the glazed lower floors in screenshots.
            if defaults.bool(forKey: "shops") || defaults.object(forKey: "offices") != nil {
                var config = ProjectConfig(type: type)
                config.look.shops = defaults.bool(forKey: "shops")
                config.officeFloors = defaults.integer(forKey: "offices")
                return config
            }
            #endif
            guard let data = text(.house)?.data(using: .utf8), let saved = try? JSONDecoder().decode(ProjectConfig.self, from: data),
                  saved.typeID == type.id else { return ProjectConfig(type: type) }
            return saved
        }
        nonmutating set {
            save(newValue.typeID, .type)
            save((try? JSONEncoder().encode(newValue)).map { String(decoding: $0, as: UTF8.self) }, .house)
        }
    }

    var month: Int? {
        get { text(.month).flatMap(Int.init) }
        nonmutating set { save(newValue.map(String.init), .month) }
    }

    var role: Role {
        get { text(.role).flatMap(Role.init) ?? .developer }
        nonmutating set { save(newValue.rawValue, .role) }
    }

    var mode: AppMode {
        get { text(.mode).flatMap(AppMode.init) ?? .project }
        nonmutating set { save(newValue.rawValue, .mode) }
    }

    var financing: Financing {
        get { text(.financing).flatMap(Financing.init) ?? .ownFunds }
        nonmutating set { save(newValue.rawValue, .financing) }
    }

    var ownColors: [String] {
        get { (text(.colors) ?? "").split(separator: ",").map(String.init) }
        nonmutating set { save(newValue.joined(separator: ","), .colors) }
    }

    var risks: Set<Risk> {
        get { Set((text(.risks) ?? "").split(separator: ",").compactMap { Risk(rawValue: String($0)) }) }
        nonmutating set { save(newValue.map(\.rawValue).sorted().joined(separator: ","), .risks) }
    }

    var light: LightOptions {
        get {
            guard let words = text(.light)?.split(separator: ",").map(String.init) else { return LightOptions() }
            return LightOptions(
                isEvening: words.contains("evening"), minutes: words.lazy.compactMap(Double.init).first ?? 690,
                weather: words.lazy.compactMap(Weather.init).first ?? .clear, windows: words.lazy.compactMap(WindowLights.init).first ?? .random,
                facade: words.contains("facade"), yard: words.contains("yard")
            )
        }
        nonmutating set {
            let words = [newValue.isEvening ? "evening" : nil, newValue.windows.rawValue, newValue.facade ? "facade" : nil, newValue.yard ? "yard" : nil, String(newValue.minutes), newValue.weather.rawValue]
            save(words.compactMap(\.self).joined(separator: ","), .light)
        }
    }

    var tab: ApartmentTab {
        get { text(.tab).flatMap(ApartmentTab.init) ?? .walk }
        nonmutating set { save(newValue.rawValue, .tab) }
    }

    var sunMinutes: Double { text(.minutes).flatMap(Double.init) ?? 690 }

    var unit: Int? {
        get { text(.unit).flatMap(Int.init) }
        nonmutating set { save(newValue.map(String.init), .unit) }
    }

    private func text(_ key: Key) -> String? { defaults.string(forKey: key.rawValue) }
    private func save(_ value: String?, _ key: Key) { defaults.set(value, forKey: key.rawValue) }
}
