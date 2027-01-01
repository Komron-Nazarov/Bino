import SwiftUI

struct MainView: View {
    var onReady: () -> Void = {}
    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var model = MainViewModel()
    @State private var apartment = ApartmentViewModel()
    @State private var scene = SceneController()
    @State private var show = Presentation()

    var body: some View {
        ZStack {
            SceneBackdrop()
            if settings.showsScene {
                SceneView(controller: scene, input: model.sceneInput(graphics: settings.graphics, neighbours: settings.neighbours, apartment: apartment)) { number in
                    if model.mode == .sales { model.selectedNumber = number }
                } onPart: { part, point in
                    withAnimation(Motion.interface(reduceMotion: reduceMotion)) { apartment.chooseFinish(part, at: point) }
                } onGrab: { apartment.grab($0) } onCarry: { apartment.carry(to: $0) } onDrop: { apartment.drop() } onCancel: { apartment.cancelDrag() }
                    .ignoresSafeArea()
                if !show.isOn, model.mode != .apartment, scene.southPose != nil {
                    NeighbourLabel(scene: scene).ignoresSafeArea()
                }
                if model.mode == .apartment, apartment.showsRuler, apartment.tab == .walk, scene.isWalking {
                    RulerOverlay(apartment: apartment, scene: scene).ignoresSafeArea()
                }
                if model.mode == .apartment, apartment.tab == .plan, apartment.scope == .flat, apartment.showsModel, !apartment.isEditing {
                    ModelLabels(apartment: apartment, scene: scene).ignoresSafeArea()
                }
                if scene.isCrossing { SceneBackdrop().transition(.opacity) }
                if !scene.isShown {
                    SceneBackdrop()
                    ProgressView(Strings.loading).dynamicTypeSize(...Typography.barLimit)
                }
            }
            VStack(spacing: Metrics.Space.s) {
                TopBar(model: model) { show.start(model, apartment, scene, reduceMotion: reduceMotion) }
                #if DEBUG
                if settings.showsScene { FrameRateLabel(scene: scene) }
                #endif
                if model.mode == .sales, model.boardStyle == .grid {
                    ChessboardGrid(model: model)
                } else if model.mode == .apartment {
                    ApartmentTabBar(apartment: apartment)
                    if apartment.isEditing { EditingBadge(isModel: apartment.showsModel && settings.showsScene) }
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
            #if DEBUG
            .opacity(UserDefaults.standard.bool(forKey: "portrait") ? 0 : 1)
            #endif
            .opacity(show.isOn ? 0 : 1)
            .allowsHitTesting(!show.isOn)
            .accessibilityHidden(show.isOn)
            PresentationView(show: show, model: model, apartment: apartment)
        }
        .task(id: model.apartmentKey) { apartment.open(model.selectedNumber.flatMap(model.plan.house.space), in: model.plan.house) }
        .onChange(of: model.config) { apartment.adopt(model.plan.house) }
        .onChange(of: apartment.sharedSides) { _, sides in if let unit = apartment.unit, unit.number == model.selectedNumber { model.share(unit, sides: sides) } }
        .task { await settings.watchTemperature() }
        .onChange(of: scene.isShown || !settings.showsScene, initial: true) { _, isReady in
            if isReady { onReady() }
            #if DEBUG
            if isReady, UserDefaults.standard.bool(forKey: "show") { show.start(model, apartment, scene, reduceMotion: reduceMotion) }
            #endif
        }
        .onChange(of: phase) { if phase == .background, show.isOn { show.stop(model, apartment) } }
        // A finished step needs no hint any more.
        .onChange(of: model.mode) { old, new in
            if show.isOn { return }
            settings.seenHints.insert(old)
            apartment.finishEditing()
            if new == .apartment, model.light.isEvening { apartment.sunMinutes = MainViewModel.lateHour }
        }
        .animation(Motion.crossing, value: scene.isCrossing)
        .sheet(item: $model.sheet) { sheet in
            Group {
                switch sheet {
                case .more: MoreSheet(model: model, apartment: apartment, canFly: settings.showsScene) { scene.startFlight() }
                case .settings: SettingsView()
                case .catalog: CatalogSheet(model: model)
                case .facade: FacadeSheet(model: model, apartment: apartment)
                case .filters: FilterSheet(model: model)
                case .share: ShareSheet(model: model, apartment: apartment, scene: scene)
                case .compare: CompareSheet(model: model, apartment: apartment)
                case .materials: MaterialsSheet(model: model, apartment: apartment)
                }
            }
            .themed()
        }
    }

    @ViewBuilder
    private var apartmentScene: some View {
        if apartment.tab == .plan, apartment.scope == .house {
            HousePlanView(model: model, apartment: apartment)
        } else if apartment.tab == .plan, apartment.scope == .floor {
            FloorPlanView(model: model, apartment: apartment)
        } else if !settings.showsScene || (apartment.tab == .plan && !apartment.showsModel) {
            PlanCard(model: apartment)
        } else if apartment.tab == .view || apartment.tab == .plan || scene.environment == nil {
            Spacer(minLength: 0)
        } else {
            WalkOverlay(model: model, apartment: apartment, scene: scene)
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
            .frame(maxWidth: .infinity, alignment: .center)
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
