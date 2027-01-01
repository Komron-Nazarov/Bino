import BinoCore
import SwiftUI

// The sign tells the status, the colour only helps.
extension UnitStatus {
    var symbol: String {
        switch self {
        case .free: Symbols.free
        case .reserved: Symbols.reserved
        case .sold: Symbols.sold
        }
    }

    func color(_ theme: Theme) -> Color {
        switch self {
        case .free: theme.free
        case .reserved: theme.booked
        case .sold: theme.sold
        }
    }

    func fill(_ theme: Theme) -> Color { self == .sold ? theme.surface : theme.muted }
    func ink(_ theme: Theme) -> Color { self == .sold ? theme.textSecondary : theme.text }
}

struct StatusLabel: View {
    @Environment(\.theme) private var theme
    let status: UnitStatus
    var text: String?

    var body: some View {
        Label { Text(text ?? Strings.status(status)) } icon: { Image(systemName: status.symbol).foregroundStyle(status.color(theme)).fontWeight(.semibold) }
    }
}
