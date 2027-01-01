import SwiftUI

// One button over the scene: the sign shows the weather, a tap opens the other kinds.
struct WeatherButton: View {
    @Environment(\.theme) private var theme
    @Bindable var model: MainViewModel

    var body: some View {
        Menu {
            Picker(Strings.Light.weather, selection: $model.light.weather) {
                ForEach(Weather.allCases, id: \.self) { Label(Strings.Light.weather($0), systemImage: $0.symbol).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: model.light.weather.symbol)
                .font(Typography.control)
                .foregroundStyle(theme.text)
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Shapes.iconButton)
        }
        .buttonStyle(.plain)
        .glassPanel(in: Shapes.iconButton)
        .accessibilityLabel(Strings.Light.weather)
        .accessibilityValue(Strings.Light.weather(model.light.weather))
    }
}
