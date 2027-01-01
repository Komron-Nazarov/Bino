import SwiftUI

private struct GlassPanel<S: InsettableShape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.theme) private var theme
    let shape: S

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(theme.surface, in: shape)
                .overlay { shape.strokeBorder(theme.line, lineWidth: Metrics.hairline) }
        } else {
            content
                .glassEffect(.regular.tint(theme.surface.opacity(Metrics.glassTint)), in: shape)
        }
    }
}

extension View {
    func glassPanel(in shape: some InsettableShape = Shapes.tag) -> some View {
        modifier(GlassPanel(shape: shape))
    }
}
