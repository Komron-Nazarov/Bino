import SwiftUI

struct MainView: View {
    @State private var model = MainViewModel()

    var body: some View {
        ZStack {
            SceneBackdrop()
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
