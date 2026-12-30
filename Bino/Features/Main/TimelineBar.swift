import SwiftUI

struct TimelineBar: View {
    @Environment(\.theme) private var theme
    @Bindable var model: MainViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.Space.s) {
                Text(model.monthText)
                    .font(Typography.control.monospacedDigit())
                Text(model.phaseText)
                    .foregroundStyle(theme.textSecondary)
                Spacer(minLength: 0)
                Text(model.dateText)
                    .foregroundStyle(theme.textSecondary)
            }
            .font(Typography.detail)
            .lineLimit(1)
            .minimumScaleFactor(Typography.minimumScale)
            HStack(spacing: 0) {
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
