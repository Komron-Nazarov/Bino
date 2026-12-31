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
                if !scene.isShown {
                    SceneBackdrop()
                    ProgressView(Strings.loading).dynamicTypeSize(...Typography.barLimit)
                }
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
                HintCard(mode: model.mode)
                BottomPanel(model: model, apartment: apartment, scene: scene)
                    .layoutPriority(1)
            }
            .frame(maxWidth: Metrics.panelMaxWidth)
            .padding(.horizontal, Metrics.Space.m)
            .padding(.vertical, Metrics.Space.s)
        }
        .task(id: model.apartmentKey) { apartment.open(model.selectedUnit?.unit, typeID: model.config.typeID) }
        .task { await settings.watchTemperature() }
        // A finished step needs no hint any more.
        .onChange(of: model.mode) { old, _ in settings.seenHints.insert(old) }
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
        if !settings.showsScene || (apartment.tab == .plan && !apartment.showsModel) {
            PlanCard(model: apartment)
        } else if ![.walk, .sun].contains(apartment.tab) || scene.environment == nil {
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
