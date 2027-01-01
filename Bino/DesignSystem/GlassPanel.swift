import SwiftUI

// A sheet of blue drawing paper over the scene, dense enough to read over a bright sky.
private struct GlassPanel<S: InsettableShape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.theme) private var theme
    let shape: S

    func body(content: Content) -> some View {
        content.background(theme.surface.opacity(reduceTransparency ? 1 : Metrics.panelOpacity), in: shape)
    }
}

private struct GoldFrame<S: InsettableShape>: ViewModifier {
    @Environment(\.theme) private var theme
    let shape: S

    func body(content: Content) -> some View {
        content.overlay { shape.inset(by: Metrics.frameInset).strokeBorder(theme.line, lineWidth: Metrics.hairline).allowsHitTesting(false) }
    }
}

extension View {
    func glassPanel(in shape: some InsettableShape = Shapes.track) -> some View {
        modifier(GlassPanel(shape: shape))
    }

    // Only for the main panel, the name of the house and the card of a flat.
    func goldFrame(in shape: some InsettableShape = Shapes.panel) -> some View {
        modifier(GoldFrame(shape: shape))
    }
}
