import SwiftUI

struct RootView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsSplash = true

    var body: some View {
        ZStack {
            MainView()
                .accessibilityHidden(showsSplash)
            if showsSplash {
                SplashView()
                    .transition(.opacity)
            }
        }
        .task {
            try? await Task.sleep(for: Motion.splashHold)
            withAnimation(Motion.scene(reduceMotion: reduceMotion)) {
                showsSplash = false
            }
        }
    }
}
