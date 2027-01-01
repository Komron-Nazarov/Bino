import SwiftUI

struct MoreSheet: View {
    @Bindable var model: MainViewModel
    let apartment: ApartmentViewModel
    let canFly: Bool
    let fly: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SheetFrame(title: Strings.mode(model.mode)) {
            if model.mode != .apartment, canFly, !reduceMotion {
                Section {
                    Button(Strings.flight, systemImage: Symbols.flight) {
                        model.sheet = nil
                        fly()
                    }
                }
            }
            switch model.mode {
            case .project: ProjectMore(model: model)
            case .construction: ConstructionMore(model: model)
            case .sales: SalesMore(model: model)
            case .apartment: ApartmentMore(model: model, apartment: apartment)
            }
            if model.mode != .apartment { LightSection(light: $model.light, isEvening: model.isEvening, toggle: model.toggleEvening) }
        }
        .presentationDetents([.medium, .large])
    }
}

struct LightSection: View {
    @Binding var light: LightOptions
    let isEvening: Bool
    let toggle: () -> Void

    var body: some View {
        Section {
            HStack(spacing: Metrics.Space.m) {
                Text(Strings.Light.time)
                Slider(value: Binding { light.minutes } set: { light.minutes = $0; light.isEvening = false }, in: 300...1_380)
                    .accessibilityLabel(Strings.Light.time)
                    .accessibilityValue(Formats.clock(Int(light.minutes)))
                Text(Formats.clock(Int(light.minutes)))
                    .monospacedDigit()
            }
            Picker(Strings.Light.weather, selection: $light.weather) {
                ForEach(Weather.allCases, id: \.self) { Text(Strings.Light.weather($0)).tag($0) }
            }
            Toggle(Strings.Light.evening, isOn: Binding { isEvening } set: { _ in toggle() })
            if isEvening {
                Picker(Strings.Light.windows, selection: $light.windows) {
                    ForEach(WindowLights.allCases, id: \.self) { Text(Strings.Light.windows($0)).tag($0) }
                }
                Toggle(Strings.Light.facade, isOn: $light.facade)
                Toggle(Strings.Light.yard, isOn: $light.yard)
            }
        } header: {
            SectionHeader(text: Strings.Light.title)
        } footer: {
            if isEvening { SectionHeader(text: Strings.Light.footnote) }
        }
    }
}
