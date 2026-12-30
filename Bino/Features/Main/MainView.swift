import SwiftUI

struct MainView: View {
    @State private var model = MainViewModel()
    @State private var scene = SceneController()

    var body: some View {
        ZStack {
            SceneBackdrop()
            SceneView(controller: scene, input: model.sceneInput)
                .ignoresSafeArea()
                .opacity(scene.environment == nil ? 0 : 1)
            VStack(spacing: Metrics.Space.s) {
                TopBar(model: model)
                Spacer()
                BottomPanel(model: model)
            }
            .frame(maxWidth: Metrics.panelMaxWidth)
            .padding(.horizontal, Metrics.Space.m)
            .padding(.vertical, Metrics.Space.s)
        }
        .sheet(isPresented: $model.showsMore) {
            MoreSheet(mode: model.mode)
                .themed()
        }
        .sheet(isPresented: $model.showsSettings) {
            SettingsView()
                .themed()
        }
    }
}

#Preview {
    MainView()
        .themed()
        .environment(AppSettings())
}
