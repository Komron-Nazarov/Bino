import SwiftUI

// Four sections with names at the bottom of the panel, in reach of a thumb.
struct ModeBar: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: MainViewModel

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppMode.allCases) { mode in
                let isSelected = model.mode == mode
                Button {
                    withAnimation(Motion.interface(reduceMotion: reduceMotion)) { model.mode = mode }
                } label: {
                    VStack(spacing: Metrics.Space.xs) {
                        Image(systemName: mode.symbol)
                            .symbolVariant(isSelected ? .fill : .none)
                            .font(Typography.body)
                            .frame(height: Metrics.modeIcon)
                        Text(Strings.mode(mode))
                            .font(isSelected ? Typography.captionStrong : Typography.caption)
                            .lineLimit(1)
                            .minimumScaleFactor(Typography.minimumScale)
                    }
                    .foregroundStyle(isSelected ? theme.text : theme.textSecondary)
                    .padding(.vertical, Metrics.Space.xs)
                    .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget)
                    .background(isSelected ? theme.muted : .clear, in: Shapes.button)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Strings.mode(mode))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityShowsLargeContentViewer()
            }
        }
    }
}
