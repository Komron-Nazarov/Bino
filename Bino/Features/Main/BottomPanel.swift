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
        // An open panel in a flat has little room to spare.
        VStack(spacing: isOpen ? Metrics.Space.xs : Metrics.Space.s) {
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
            ModeBar(model: model)
        }
        .padding(.horizontal, Metrics.Space.l)
        .padding(.bottom, Metrics.Space.m)
        .glassPanel(in: Shapes.panel)
        .goldFrame()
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
                .fill(theme.line)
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
    var detail: String?
    var opensList = false

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.Space.xs) {
            HStack(spacing: Metrics.Space.xs) {
                Text(title)
                    .font(Typography.number)
                    .lineLimit(1)
                    .minimumScaleFactor(Typography.minimumScale)
                    .accessibilityAddTraits(.isHeader)
                if opensList { Image(systemName: Symbols.down).font(Typography.caption).accessibilityHidden(true) }
            }
            if let detail {
                Text(detail)
                    .font(Typography.detail)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(typeSize > .large ? 2 : 1)
                    .minimumScaleFactor(Typography.minimumScale)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
