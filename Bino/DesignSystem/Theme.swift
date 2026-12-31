import SwiftUI

struct Theme: Equatable {
    let id: ThemeID

    var background: Color { color("Background") }
    var surface: Color { color("Surface") }
    var muted: Color { color("Muted") }
    var text: Color { color("Text") }
    var textSecondary: Color { color("TextSecondary") }
    var line: Color { color("Line") }

    // accent is for graphics only, accentText marks what is chosen and is safe for text and fills.
    var accent: Color { color("Accent") }
    var accentText: Color { color("AccentText") }
    var onAccent: Color { color("OnAccent") }

    // Only for the one main button of a screen.
    var gold: Color { color("Gold") }
    var onGold: Color { color("OnGold") }

    private func color(_ token: String) -> Color {
        Color("Themes/\(id.assetFolder)/\(token)")
    }
}

extension EnvironmentValues {
    @Entry var theme = Theme(id: .day)
}

private struct ThemedModifier: ViewModifier {
    @Environment(AppSettings.self) private var settings
    @Environment(\.colorScheme) private var systemScheme

    func body(content: Content) -> some View {
        let theme = Theme(id: settings.themeID.resolved(for: systemScheme))
        content
            .foregroundStyle(theme.text)
            .tint(theme.accentText)
            .environment(\.theme, theme)
            .preferredColorScheme(settings.themeID.forcedScheme)
    }
}

extension View {
    func themed() -> some View { modifier(ThemedModifier()) }
}
