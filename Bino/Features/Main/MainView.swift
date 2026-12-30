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
                SceneView(controller: scene, input: model.sceneInput)
                    .ignoresSafeArea()
                    .opacity(scene.environment == nil ? 0 : 1)
            }
            VStack(spacing: Metrics.Space.s) {
                TopBar(model: model)
                if model.mode == .sales, model.boardStyle == .grid {
                    ChessboardGrid(model: model)
                } else if model.mode == .apartment, apartment.tab == .plan {
                    PlanCard(model: apartment)
                } else {
                    Spacer(minLength: 0)
                    if !settings.showsScene {
                        HouseSketch(house: model.plan.house, floorsBuilt: model.state.floorsBuilt, isFinished: model.state.isFacadeReady)
                            .frame(maxHeight: Metrics.sketch)
                    }
                }
                BottomPanel(model: model, apartment: apartment)
            }
            .frame(maxWidth: Metrics.panelMaxWidth)
            .padding(.horizontal, Metrics.Space.m)
            .padding(.vertical, Metrics.Space.s)
        }
        .task(id: model.apartmentKey) { apartment.open(model.selectedUnit?.unit, typeID: model.config.typeID) }
        .sheet(item: $model.sheet) { sheet in
            Group {
                switch sheet {
                case .more: MoreSheet(model: model, apartment: apartment)
                case .settings: SettingsView()
                case .catalog: CatalogSheet(model: model)
                case .facade: FacadeSheet(model: model)
                case .filters: FilterSheet(model: model)
                }
            }
            .themed()
        }
    }
}

#Preview {
    MainView()
        .themed()
        .environment(AppSettings())
}
