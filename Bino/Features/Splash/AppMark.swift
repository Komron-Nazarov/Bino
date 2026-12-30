import SwiftUI

// Temporary mark until the real icon is ready.
struct AppMark: View {
    @Environment(\.theme) private var theme

    var body: some View {
        RoundedRectangle(cornerRadius: Metrics.Radius.icon, style: .continuous)
            .fill(theme.accentText)
            .overlay {
                StepsShape()
                    .fill(theme.onAccent)
                    .padding(Metrics.Space.xl)
            }
    }
}

private struct StepsShape: Shape {
    func path(in rect: CGRect) -> Path {
        let heights: [CGFloat] = [0.4, 0.7, 1]
        let step = rect.width / CGFloat(heights.count)
        var path = Path()
        for (index, height) in heights.enumerated() {
            path.addRect(CGRect(
                x: rect.minX + CGFloat(index) * step,
                y: rect.maxY - rect.height * height,
                width: step,
                height: rect.height * height
            ))
        }
        return path
    }
}
