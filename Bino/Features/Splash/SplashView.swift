import SwiftUI

struct SplashView: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSettled = false

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()
            VStack(spacing: Metrics.Space.s) {
                AppMark()
                    .frame(width: Metrics.splashIcon, height: Metrics.splashIcon)
                    .scaleEffect(isSettled || reduceMotion ? 1 : Metrics.splashScale)
                    .padding(.bottom, Metrics.Space.l)
                Text(AppInfo.displayName)
                    .font(Typography.display)
                Text(AppInfo.author)
                    .font(Typography.control)
                    .foregroundStyle(theme.textSecondary)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, Metrics.Space.xl)
        }
        .onAppear { withAnimation(Motion.scene(reduceMotion: reduceMotion)) { isSettled = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(AppInfo.displayName), \(AppInfo.author)")
    }
}

#Preview {
    SplashView()
}
