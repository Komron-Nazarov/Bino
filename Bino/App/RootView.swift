import SwiftUI

struct RootView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsSplash = true
    @State private var showsMain = false
    @State private var isReady = false

    var body: some View {
        ZStack {
            if showsMain {
                MainView { isReady = true }
                    .accessibilityHidden(showsSplash)
            }
            if showsSplash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .task {
            // The splash is drawn first, the scene is built behind it.
            try? await Task.sleep(for: Motion.splashLead)
            showsMain = true
            try? await Task.sleep(for: Motion.splashHold)
            // The house appears finished; a slow phone still gets in after the limit.
            let limit = ContinuousClock.now + Motion.splashLimit
            while !isReady, ContinuousClock.now < limit { try? await Task.sleep(for: Motion.splashCheck) }
            withAnimation(Motion.scene(reduceMotion: reduceMotion)) {
                showsSplash = false
            }
        }
    }
}
