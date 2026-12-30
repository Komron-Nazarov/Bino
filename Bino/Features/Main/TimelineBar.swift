import SwiftUI

struct TimelineBar: View {
    @Environment(\.theme) private var theme
    @Bindable var model: MainViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.monthText)
                    .font(Typography.number)
                Spacer()
                Text(model.dateText)
                    .font(Typography.detail)
                    .foregroundStyle(theme.textSecondary)
            }
            Text(model.phaseText)
                .font(Typography.detail)
                .foregroundStyle(theme.textSecondary)
            HStack(spacing: Metrics.Space.xs) {
                stepButton("chevron.left", label: Strings.TimelineBar.previous, offset: -1)
                // No step: iOS 26 would draw a tick for every month.
                Slider(value: $model.sliderValue, in: 0...Double(model.timeline.lastMonth))
                    .accessibilityLabel(Strings.TimelineBar.label)
                    .accessibilityValue("\(model.monthText), \(model.dateText), \(model.phaseText)")
                stepButton("chevron.right", label: Strings.TimelineBar.next, offset: 1)
            }
        }
    }

    private func stepButton(_ symbol: String, label: String, offset: Int) -> some View {
        Button {
            model.moveMonth(by: offset)
        } label: {
            Image(systemName: symbol)
                .font(Typography.control)
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}
