import BinoCore
import SwiftUI

extension UnitStatus {
    var symbol: String {
        switch self {
        case .free: Symbols.free
        case .reserved: Symbols.reserved
        case .sold: Symbols.check
        }
    }

    func fill(_ theme: Theme) -> Color {
        switch self {
        case .free: theme.surface
        case .reserved: theme.muted
        case .sold: theme.accentText
        }
    }

    func ink(_ theme: Theme) -> Color { self == .sold ? theme.onAccent : theme.text }
}
