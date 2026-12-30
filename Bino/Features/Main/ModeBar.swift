import SwiftUI

struct ModeBar: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: MainViewModel

    var body: some View {
        HStack(spacing: Metrics.Space.xs) {
            ForEach(AppMode.allCases) { mode in
                let isSelected = model.mode == mode
                Button {
                    withAnimation(Motion.interface(reduceMotion: reduceMotion)) { model.mode = mode }
                } label: {
                    VStack(spacing: Metrics.Space.xs) {
                        Image(systemName: mode.symbol)
                            .font(Typography.control)
                            .frame(height: Metrics.modeIcon)
                        Text(Strings.mode(mode))
                            .font(Typography.caption)
                            .lineLimit(1)
                            .minimumScaleFactor(Typography.minimumScale)
                    }
                    .foregroundStyle(isSelected ? theme.accentText : theme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget)
                    .padding(.vertical, Metrics.Space.xs)
                    .background(
                        isSelected ? theme.muted : .clear,
                        in: RoundedRectangle(cornerRadius: Metrics.Radius.control, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityShowsLargeContentViewer()
            }
        }
    }
}
