import SwiftUI

struct TimelineBar: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.theme) private var theme
    @Bindable var model: MainViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.Space.s) {
                Text(model.monthText)
                    .font(Typography.control.monospacedDigit())
                if typeSize <= .large { phase }
                Spacer(minLength: 0)
                Text(model.dateText)
                    .foregroundStyle(theme.textSecondary)
            }
            .font(Typography.detail)
            .lineLimit(1)
            .minimumScaleFactor(Typography.minimumScale)
            if typeSize > .large { phase.font(Typography.detail) }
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

    private var phase: some View {
        Text(model.phaseText)
            .foregroundStyle(theme.textSecondary)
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
