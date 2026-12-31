import SwiftUI

// Closed, it holds one line of facts and one main button. Swiping up shows the rest.
struct BottomPanel: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: MainViewModel
    let apartment: ApartmentViewModel
    let scene: SceneController
    @State private var isOpen = false

    var body: some View {
        VStack(spacing: Metrics.Space.xs) {
            handle
            Group {
                switch model.mode {
                case .project: ProjectPanel(model: model, isOpen: isOpen)
                case .construction: ConstructionPanel(model: model, isOpen: isOpen)
                case .sales:
                    SalesPanel(model: model, isOpen: isOpen) {
                        apartment.tab = .walk
                        model.mode = .apartment
                    }
                case .apartment: ApartmentPanel(model: model, apartment: apartment, scene: scene, isOpen: isOpen)
                }
            }
            .transition(.opacity)
            // Months matter while building; elsewhere they wait in the open panel.
            if isOpen || model.mode == .construction { TimelineBar(model: model, isSlim: !isOpen) }
            Divider().overlay(theme.line)
            ModeBar(model: model)
        }
        .padding(.horizontal, Metrics.Space.l)
        .padding(.bottom, Metrics.Space.s)
        .glassPanel(in: RoundedRectangle(cornerRadius: Metrics.Radius.panel, style: .continuous))
        .dynamicTypeSize(...Typography.barLimit)
        .simultaneousGesture(
            DragGesture(minimumDistance: Metrics.swipe).onEnded { swipe in
                let (x, y) = (swipe.translation.width, swipe.translation.height)
                if abs(y) > abs(x) * 2 { show(y < 0) }
            }
        )
        .onChange(of: model.mode) { isOpen = false }
    }

    private var handle: some View {
        Button { show(!isOpen) } label: {
            Capsule()
                .fill(theme.textSecondary.opacity(Metrics.roomTint))
                .frame(width: Metrics.handle.width, height: Metrics.handle.height)
                .frame(maxWidth: .infinity, minHeight: Metrics.modeIcon)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOpen ? Strings.lessTools : Strings.moreTools)
    }

    private func show(_ isShown: Bool) {
        withAnimation(Motion.interface(reduceMotion: reduceMotion)) { isOpen = isShown }
    }
}

struct PanelTitle: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.theme) private var theme
    let title: String
    let detail: String
    var opensList = false

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.Space.xs) {
            HStack(spacing: Metrics.Space.xs) {
                Text(title)
                    .font(Typography.number)
                    .lineLimit(1)
                    .minimumScaleFactor(Typography.minimumScale)
                    .accessibilityAddTraits(.isHeader)
                if opensList { Image(systemName: "chevron.down").font(Typography.caption).accessibilityHidden(true) }
            }
            Text(detail)
                .font(Typography.detail)
                .foregroundStyle(theme.textSecondary)
                .lineLimit(typeSize > .large ? 2 : 1)
                .minimumScaleFactor(Typography.minimumScale)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
