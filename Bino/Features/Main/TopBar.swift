import SwiftUI

// The name of the house on the left, one menu on the right. Everything rare lives in the menu.
struct TopBar: View {
    @Environment(\.theme) private var theme
    @Environment(AppSettings.self) private var settings
    @Bindable var model: MainViewModel
    let present: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Metrics.Space.s) {
            HStack(spacing: Metrics.Space.s) {
                Glyph()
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
            }
            .lineLimit(1)
            .minimumScaleFactor(Typography.minimumScale)
            .padding(.horizontal, Metrics.Space.l)
            .padding(.vertical, Metrics.Space.s)
            .frame(minHeight: Metrics.mainButton)
            .glassPanel(in: Shapes.card)
            .goldFrame(in: Shapes.card)
            Spacer(minLength: 0)
            VStack(spacing: Metrics.Space.s) {
                menu
                if model.mode != .apartment { WeatherButton(model: model) }
                if model.mode == .project, settings.showsScene { IconButton(symbol: Symbols.play, title: Strings.Show.title, action: present) }
            }
        }
        .dynamicTypeSize(...Typography.barLimit)
    }

    private var menu: some View {
        @Bindable var settings = settings
        return Menu {
            // An inline picker would hide the heading.
            Section(Strings.role) {
                ForEach(Role.allCases) { role in
                    Toggle(Strings.role(role), isOn: Binding { model.role == role } set: { _ in model.role = role })
                }
            }
            if settings.showsScene { Button(Strings.Show.title, systemImage: Symbols.presentation, action: present) }
            if let number = model.selectedNumber, model.mode == .apartment || model.mode == .sales {
                if model.mode == .apartment { Button(Strings.Show.share, systemImage: Symbols.share) { model.sheet = .share } }
                Button(Strings.Compare.title, systemImage: Symbols.compare) { model.compare(number) }
            }
            Button(Strings.allTools, systemImage: Symbols.tools) { model.sheet = .more }
            // Inside a flat the hour slider does this.
            if model.mode != .apartment {
                Picker(Strings.neighbours, systemImage: Symbols.building, selection: $settings.neighbours) {
                    ForEach(NeighbourMode.allCases, id: \.self) { Text(Strings.neighbours($0)).tag($0) }
                }
                .pickerStyle(.menu)
                Button(model.isEvening ? Strings.Light.day : Strings.Light.evening, systemImage: model.isEvening ? Symbols.sun : Symbols.moon) { model.toggleEvening() }
            }
            Button(Strings.Settings.title, systemImage: Symbols.settings) { model.sheet = .settings }
        } label: {
            Image(systemName: Symbols.menu)
                .font(Typography.control)
                .foregroundStyle(theme.text)
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Shapes.iconButton)
        }
        .buttonStyle(.plain)
        .glassPanel(in: Shapes.iconButton)
        .accessibilityLabel(Strings.menu)
    }
}
