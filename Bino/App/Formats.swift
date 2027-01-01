import BinoCore
import Foundation

enum Formats {
    static func clock(_ minutes: Int) -> String { String(format: "%d:%02d", minutes / 60, minutes % 60) }
    static func duration(_ minutes: Int) -> String { minutes % 60 == 0 ? "\(minutes / 60) ч" : "\(minutes / 60) ч \(minutes % 60) мин" }

    private static let locale = Locale(identifier: "ru_RU")

    static func money(_ value: Money) -> String { "\(number(value.somoni)) с." }

    // Whole somoni up to a million, then millions with two digits.
    static func shortMoney(_ value: Money) -> String {
        guard abs(value.somoni) >= 1_000_000 else { return money(value) }
        let millions = Double(value.somoni) / 1_000_000
        return "\(millions.formatted(.number.precision(.fractionLength(2)).locale(locale))) млн с."
    }

    static func number(_ value: Int64) -> String { value.formatted(.number.locale(locale)) }
    static func number(_ value: Int) -> String { number(Int64(value)) }

    static func area(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))) м²"
    }

    static func length(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(2)).locale(locale))) м"
    }

    static func decimal(_ value: Double, digits: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(0...digits)).locale(locale))
    }

    static func percent(_ share: Double) -> String { "\(Int((share * 100).rounded())) %" }

    static func duration(minutes: Int) -> String { "\(minutes / 60) ч \(String(format: "%02d", minutes % 60)) мин" }

    static func clock(minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

    static func plural(_ count: Int, _ one: String, _ few: String, _ many: String) -> String {
        let tens = count % 100, ones = count % 10
        if (11...14).contains(tens) { return many }
        return ones == 1 ? one : ((2...4).contains(ones) ? few : many)
    }

    static func counted(_ count: Int, _ one: String, _ few: String, _ many: String) -> String {
        "\(number(count)) \(plural(count, one, few, many))"
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
