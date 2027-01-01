import SwiftUI

struct AppMark: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Image(.mark)
            .resizable()
            .clipShape(Shapes.icon)
            .environment(\.colorScheme, theme.id == .evening ? .dark : .light)
    }
}

// The letter alone, for a dark sheet.
struct Glyph: View {
    var size = Metrics.glyph

    var body: some View {
        Image(decorative: "Glyph")
            .resizable()
            .frame(width: size, height: size)
    }
}
