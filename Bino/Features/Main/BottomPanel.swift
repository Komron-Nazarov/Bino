import SwiftUI

struct BottomPanel: View {
    @Environment(\.theme) private var theme
    let model: MainViewModel
    let apartment: ApartmentViewModel
    let scene: SceneController

    var body: some View {
        VStack(spacing: Metrics.Space.m) {
            Group {
                switch model.mode {
                case .project: ProjectPanel(model: model)
                case .construction: ConstructionPanel(model: model)
                case .sales: SalesPanel(model: model)
                case .apartment: ApartmentPanel(model: model, apartment: apartment, scene: scene)
                }
            }
            .transition(.opacity)
            TimelineBar(model: model)
            Divider().overlay(theme.line)
            ModeBar(model: model)
        }
        .padding(Metrics.Space.l)
        .glassPanel(in: RoundedRectangle(cornerRadius: Metrics.Radius.panel, style: .continuous))
        .dynamicTypeSize(...Typography.barLimit)
    }
}

struct PanelTitle: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.theme) private var theme
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.Space.xs) {
            Text(title)
                .font(Typography.title)
                .lineLimit(1)
                .minimumScaleFactor(Typography.minimumScale)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(Typography.detail)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(typeSize > .large ? 2 : 1)
                .minimumScaleFactor(Typography.minimumScale)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MoreButton: View {
    let model: MainViewModel

    var body: some View {
        Button(Strings.more) { model.sheet = .more }
            .buttonStyle(.pill)
    }
}
