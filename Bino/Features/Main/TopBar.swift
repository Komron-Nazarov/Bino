import SwiftUI

// The name of the house on the left, one menu on the right. Everything rare lives in the menu.
struct TopBar: View {
    @Environment(\.theme) private var theme
    @Environment(AppSettings.self) private var settings
    @Bindable var model: MainViewModel

    var body: some View {
        HStack(alignment: .top, spacing: Metrics.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(model.type.name)
                    .font(Typography.number)
                    .accessibilityAddTraits(.isHeader)
                // No prices inside a flat.
                if model.mode != .apartment {
                    Text(Strings.demoData)
                        .font(Typography.caption)
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(Typography.minimumScale)
            .padding(.horizontal, Metrics.Space.l)
            .padding(.vertical, Metrics.Space.xs)
            .frame(minHeight: Metrics.touchTarget)
            .glassPanel()
            Spacer(minLength: 0)
            VStack(spacing: Metrics.Space.s) {
                menu
                if model.mode != .apartment { WeatherButton(model: model) }
            }
        }
        .dynamicTypeSize(...Typography.barLimit)
    }

    private var menu: some View {
        @Bindable var settings = settings
        return Menu {
            Picker(Strings.role, selection: $model.role) {
                ForEach(Role.allCases) { Text(Strings.role($0)).tag($0) }
            }
            .pickerStyle(.inline)
            Button(Strings.allTools, systemImage: "slider.horizontal.3") { model.sheet = .more }
            // Inside a flat the hour slider does this.
            if model.mode != .apartment {
                Picker(Strings.neighbours, systemImage: "building.2", selection: $settings.neighbours) {
                    ForEach(NeighbourMode.allCases, id: \.self) { Text(Strings.neighbours($0)).tag($0) }
                }
                .pickerStyle(.menu)
                Button(model.isEvening ? Strings.Light.day : Strings.Light.evening, systemImage: model.isEvening ? "sun.max" : "moon") { model.toggleEvening() }
            }
            Button(Strings.Settings.title, systemImage: "gearshape") { model.sheet = .settings }
        } label: {
            Image(systemName: "line.3.horizontal")
                .font(Typography.control)
                .foregroundStyle(theme.text)
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassPanel(in: Circle())
        .accessibilityLabel(Strings.menu)
    }
}
