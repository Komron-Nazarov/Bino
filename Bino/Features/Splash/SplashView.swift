import SwiftUI

struct SplashView: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()
            AppMark()
                .frame(width: Metrics.splashIcon, height: Metrics.splashIcon)
                .overlay(alignment: .bottom) {
                    Text(AppInfo.author)
                        .font(Typography.control)
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize()
                        .alignmentGuide(.bottom) { $0[.top] - Metrics.Space.l }
                }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(AppInfo.displayName), \(AppInfo.author)")
    }
}

#Preview {
    SplashView()
}
