import SwiftUI

// One short hint per step, shown until it has been read.
struct HintCard: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppSettings.self) private var settings
    let mode: AppMode

    var body: some View {
        if !settings.seenHints.contains(mode) {
            HStack(spacing: Metrics.Space.m) {
                Text(Strings.Hints.text(mode))
                    .font(Typography.detail)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(Strings.Hints.skip) { close(Set(AppMode.allCases)) }
                    .font(Typography.detail)
                    .foregroundStyle(theme.textSecondary)
                    .frame(minHeight: Metrics.touchTarget)
                Button(Strings.Hints.clear) { close([mode]) }
                    .font(Typography.control)
                    .foregroundStyle(theme.accentText)
                    .frame(minHeight: Metrics.touchTarget)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Metrics.Space.l)
            .padding(.vertical, Metrics.Space.xs)
            .glassPanel(in: RoundedRectangle(cornerRadius: Metrics.Radius.panel, style: .continuous))
            .dynamicTypeSize(...Typography.barLimit)
            .transition(.opacity)
        }
    }

    private func close(_ modes: Set<AppMode>) {
        withAnimation(Motion.interface(reduceMotion: reduceMotion)) { settings.seenHints.formUnion(modes) }
    }
}
