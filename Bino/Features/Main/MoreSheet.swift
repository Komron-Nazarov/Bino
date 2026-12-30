import SwiftUI

struct MoreSheet: View {
    @Bindable var model: MainViewModel
    let apartment: ApartmentViewModel

    var body: some View {
        SheetFrame(title: Strings.mode(model.mode)) {
            switch model.mode {
            case .project: ProjectMore(model: model)
            case .construction: ConstructionMore(model: model)
            case .sales: SalesMore(model: model)
            case .apartment: ApartmentMore(model: model, apartment: apartment)
            }
            if model.mode != .apartment { LightSection(light: $model.light) }
        }
        .presentationDetents([.medium, .large])
    }
}

struct LightSection: View {
    @Binding var light: LightOptions

    var body: some View {
        Section {
            Toggle(Strings.Light.evening, isOn: $light.isEvening)
            if light.isEvening {
                Picker(Strings.Light.windows, selection: $light.windows) {
                    ForEach(WindowLights.allCases, id: \.self) { Text(Strings.Light.windows($0)).tag($0) }
                }
                Toggle(Strings.Light.facade, isOn: $light.facade)
                Toggle(Strings.Light.yard, isOn: $light.yard)
            }
        } header: {
            SectionHeader(text: Strings.Light.title)
        } footer: {
            if light.isEvening { SectionHeader(text: Strings.Light.footnote) }
        }
    }
}
