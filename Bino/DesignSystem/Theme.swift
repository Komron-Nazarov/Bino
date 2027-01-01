import SwiftUI

struct Theme: Equatable {
    let id: ThemeID

    var background: Color { color("Background") }
    var surface: Color { color("Surface") }
    var muted: Color { color("Muted") }
    var text: Color { color("Text") }
    var textSecondary: Color { color("TextSecondary") }

    // Muted gold of the drawing: full in frames and stamps, faint between rows.
    var line: Color { color("Line") }
    var hair: Color { line.opacity(Metrics.faint) }

    // accentText marks what is chosen, accent is for actions in lists and small signs.
    var accent: Color { color("Accent") }
    var accentText: Color { color("AccentText") }
    var onAccent: Color { color("OnAccent") }

    // Only for the one main button of a screen.
    var gold: Color { color("Gold") }
    var onGold: Color { color("OnGold") }

    var free: Color { color("Free") }
    var booked: Color { color("Booked") }
    var sold: Color { color("Sold") }
    var warning: Color { color("Warning") }
    var error: Color { color("Error") }

    private func color(_ token: String) -> Color {
        Color("Themes/\(id.assetFolder)/\(token)")
    }
}

extension EnvironmentValues {
    @Entry var theme = Theme(id: .day)
}

private struct ThemedModifier: ViewModifier {
    @Environment(AppSettings.self) private var settings

    func body(content: Content) -> some View {
        let theme = Theme(id: settings.themeID.resolved(for: settings.systemScheme))
        content
            .font(Typography.body)
            .foregroundStyle(theme.text)
            .tint(theme.accentText)
            .environment(\.theme, theme)
            .background { SystemSchemeReader { settings.systemScheme = $0 } }
            // The sheet is dark blue by day too, so menus, keyboards and the status bar are always light on dark.
            .preferredColorScheme(.dark)
    }
}

// The app itself is always dark, so what the phone is set to is asked from the scene around it.
private struct SystemSchemeReader: UIViewRepresentable {
    let onChange: (ColorScheme) -> Void

    func makeUIView(context: Context) -> ReaderView { ReaderView(onChange: onChange) }
    func updateUIView(_ view: ReaderView, context: Context) {}

    final class ReaderView: UIView {
        private let onChange: (ColorScheme) -> Void
        private weak var observed: UIWindowScene?

        init(onChange: @escaping (ColorScheme) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let scene = window?.windowScene, scene !== observed else { return }
            observed = scene
            let onChange = onChange
            onChange(.init(scene.traitCollection.userInterfaceStyle) ?? .light)
            scene.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (scene: UIWindowScene, _: UITraitCollection) in
                onChange(.init(scene.traitCollection.userInterfaceStyle) ?? .light)
            }
        }
    }
}

extension View {
    func themed() -> some View { modifier(ThemedModifier()) }
}
