import SwiftUI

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
                    HStack(spacing: Metrics.Space.xs) {
                        Image(systemName: mode.symbol)
                        if isSelected {
                            Text(Strings.mode(mode))
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                    .font(Typography.control)
                    .foregroundStyle(isSelected ? theme.onAccent : theme.text)
                    .padding(.horizontal, isSelected ? Metrics.Space.m : 0)
                    .frame(minWidth: Metrics.stepWidth, maxWidth: isSelected ? nil : .infinity, minHeight: Metrics.touchTarget)
                    .background(isSelected ? theme.accentText : .clear, in: Capsule())
                    .contentShape(Rectangle())
                    .fixedSize(horizontal: isSelected, vertical: false)
                }
                .buttonStyle(.plain)
                .layoutPriority(isSelected ? 1 : 0)
                .accessibilityLabel(Strings.mode(mode))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityShowsLargeContentViewer()
            }
        }
        .glassPanel()
    }
}
