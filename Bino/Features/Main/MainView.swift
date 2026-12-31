import SwiftUI

struct MainView: View {
    @Environment(AppSettings.self) private var settings
    @State private var model = MainViewModel()
    @State private var apartment = ApartmentViewModel()
    @State private var scene = SceneController()

    var body: some View {
        ZStack {
            SceneBackdrop()
            if settings.showsScene {
                SceneView(controller: scene, input: model.sceneInput(graphics: settings.graphics, apartment: apartment)) { number in
                    if model.mode == .sales { model.selectedNumber = number }
                } onGrab: { apartment.grab($0) } onCarry: { apartment.carry(to: $0) } onDrop: { apartment.drop() }
                    .ignoresSafeArea()
                    .opacity(scene.environment == nil ? 0 : 1)
                if scene.environment == nil { ProgressView(Strings.loading).dynamicTypeSize(...Typography.barLimit) }
            }
            VStack(spacing: Metrics.Space.s) {
                TopBar(model: model)
                #if DEBUG
                if settings.showsScene { FrameRateLabel(scene: scene) }
                #endif
                if model.mode == .sales, model.boardStyle == .grid {
                    ChessboardGrid(model: model)
                } else if model.mode == .apartment {
                    ApartmentTabBar(apartment: apartment)
                    apartmentScene
                } else {
                    Spacer(minLength: 0)
                    if !settings.showsScene {
                        HouseSketch(house: model.plan.house, floorsBuilt: model.state.floorsBuilt, isFinished: model.state.isFacadeReady)
                            .frame(maxHeight: Metrics.sketch)
                    }
                }
                BottomPanel(model: model, apartment: apartment, scene: scene)
                    .layoutPriority(1)
            }
            .frame(maxWidth: Metrics.panelMaxWidth)
            .padding(.horizontal, Metrics.Space.m)
            .padding(.vertical, Metrics.Space.s)
        }
        .task(id: model.apartmentKey) { apartment.open(model.selectedUnit?.unit, typeID: model.config.typeID) }
        .task { await settings.watchTemperature() }
        .sheet(item: $model.sheet) { sheet in
            Group {
                switch sheet {
                case .more: MoreSheet(model: model, apartment: apartment, canFly: settings.showsScene) { scene.startFlight() }
                case .settings: SettingsView()
                case .catalog: CatalogSheet(model: model)
                case .facade: FacadeSheet(model: model)
                case .filters: FilterSheet(model: model)
                }
            }
            .themed()
        }
    }

    @ViewBuilder
    private var apartmentScene: some View {
        if apartment.tab == .plan || !settings.showsScene {
            GeometryReader { frame in
                PlanCard(model: apartment)
                    .frame(height: frame.size.height * (settings.showsScene ? Metrics.planShare : 1))
            }
        } else if apartment.tab == .view || scene.environment == nil {
            Spacer(minLength: 0)
        } else {
            WalkOverlay(apartment: apartment, scene: scene)
        }
    }
}

#if DEBUG
private struct FrameRateLabel: View {
    let scene: SceneController

    var body: some View {
        Text("\(scene.frameRate) FPS")
            .font(Typography.caption)
            .monospacedDigit()
            .padding(.horizontal, Metrics.Space.m)
            .padding(.vertical, Metrics.Space.xs)
            .glassPanel()
            .frame(maxWidth: .infinity, alignment: .trailing)
            .frame(height: 0, alignment: .bottom)
            .accessibilityHidden(true)
    }
}
#endif

#Preview {
    MainView()
        .themed()
        .environment(AppSettings())
}
