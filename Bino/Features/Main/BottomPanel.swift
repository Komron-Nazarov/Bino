import SwiftUI

struct BottomPanel: View {
    @Environment(\.theme) private var theme
    let model: MainViewModel

    var body: some View {
        VStack(spacing: Metrics.Space.m) {
            HStack {
                Text(Strings.mode(model.mode))
                    .font(Typography.title)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    model.showsMore = true
                } label: {
                    Text(Strings.more)
                        .font(Typography.control)
                        .padding(.horizontal, Metrics.Space.l)
                        .frame(minHeight: Metrics.touchTarget)
                        .background(theme.muted, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            TimelineBar(model: model)
            Divider().overlay(theme.line)
            ModeBar(model: model)
        }
        .padding(Metrics.Space.l)
        .glassPanel(in: RoundedRectangle(cornerRadius: Metrics.Radius.panel, style: .continuous))
        .dynamicTypeSize(...Typography.barLimit)
    }
}
