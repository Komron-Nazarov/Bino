import SwiftUI

struct TopBar: View {
    let model: MainViewModel

    var body: some View {
        VStack(spacing: Metrics.Space.s) {
            HStack(spacing: Metrics.Space.s) {
                ModeBar(model: model)
                // Inside a flat the hour slider does this.
                if model.mode != .apartment { IconButton(symbol: model.isEvening ? "sun.max" : "moon", title: model.isEvening ? Strings.Light.day : Strings.Light.evening) {
                    model.toggleEvening()
                } }
                IconButton(symbol: "gearshape", title: Strings.Settings.title) { model.sheet = .settings }
            }
            // No prices inside a flat.
            if model.mode != .apartment {
                Text(Strings.demoData)
                    .font(Typography.caption)
                    .padding(.horizontal, Metrics.Space.m)
                    .padding(.vertical, Metrics.Space.xs)
                    .glassPanel()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .dynamicTypeSize(...Typography.barLimit)
    }
}
