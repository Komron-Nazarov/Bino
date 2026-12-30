import SwiftUI

struct TopBar: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: MainViewModel

    var body: some View {
        VStack(spacing: Metrics.Space.s) {
            HStack(spacing: Metrics.Space.s) {
                roleSwitch
                Spacer(minLength: 0)
                iconButton(model.light.isEvening ? "sun.max" : "moon", label: model.light.isEvening ? Strings.Light.day : Strings.Light.evening) {
                    model.light.isEvening.toggle()
                }
                iconButton("gearshape", label: Strings.Settings.title) { model.sheet = .settings }
            }
            Text(Strings.demoData)
                .font(Typography.caption)
                .padding(.horizontal, Metrics.Space.m)
                .padding(.vertical, Metrics.Space.xs)
                .glassPanel()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .dynamicTypeSize(...Typography.barLimit)
    }

    private var roleSwitch: some View {
        HStack(spacing: 0) {
            ForEach(Role.allCases) { role in
                let isSelected = model.role == role
                Button {
                    withAnimation(Motion.interface(reduceMotion: reduceMotion)) { model.role = role }
                } label: {
                    Text(Strings.role(role))
                        .font(Typography.control)
                        .lineLimit(1)
                        .foregroundStyle(isSelected ? theme.onAccent : theme.text)
                        .padding(.horizontal, Metrics.Space.l)
                        .frame(minHeight: Metrics.touchTarget)
                        .background(isSelected ? theme.accentText : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityShowsLargeContentViewer()
            }
        }
        .glassPanel()
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(Typography.control)
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassPanel(in: Circle())
        .accessibilityLabel(label)
    }
}
