import BinoCore
import SwiftUI

struct ProjectPanel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var model: MainViewModel
    let isOpen: Bool

    var body: some View {
        VStack(spacing: Metrics.Space.m) {
            HStack(spacing: Metrics.Space.s) {
                Button { model.sheet = .catalog } label: {
                    PanelTitle(title: Strings.Project.choose, opensList: true)
                        .frame(minHeight: Metrics.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(Strings.Project.catalog)
                Button(Strings.Project.build) { model.build(reduceMotion: reduceMotion) }
                    .buttonStyle(.mainPill)
            }
            Stamp(cells: Strings.Project.stamp(model.plan.house, months: model.plan.schedule.handoverMonth))
                .contentShape(Rectangle())
                .onTapGesture { model.sheet = .catalog }
            if isOpen {
                ButtonRow {
                    Button(Strings.Project.house) { model.sheet = .catalog }
                        .buttonStyle(.pill)
                        .layoutPriority(1)
                    if let range = model.floorRange {
                        StepPill(title: Strings.Project.floors, value: $model.floors, range: range)
                    }
                    Button(Strings.Project.facade) { model.sheet = .facade }
                        .buttonStyle(.pill)
                }
            }
        }
    }
}

struct ProjectMore: View {
    @Environment(\.theme) private var theme
    @Bindable var model: MainViewModel

    var body: some View {
        Section {
            if let rule = model.type.sections {
                let sections = Binding { model.config.sections ?? rule.standard } set: { model.config.sections = $0 }
                Stepper("\(Strings.Project.sections): \(sections.wrappedValue)", value: sections, in: rule.range)
            }
            if model.floorRange == nil {
                Text(Strings.Project.fixedFloors)
                    .foregroundStyle(theme.textSecondary)
            }
            if model.type.isGlass {
                choice(Strings.Project.glass, GlassTint.allCases, $model.glass, Strings.Project.tint)
            } else {
                choice(Strings.Project.windows, WindowStyle.allCases, $model.config.look.windows, Strings.windows)
                choice(Strings.Project.roof, RoofStyle.allCases, $model.config.look.roof, Strings.roof)
                choice(Strings.Project.balconies, BalconyStyle.allCases, $model.config.look.balconies, Strings.balconies)
            }
            if model.type.allowsShops { Toggle(Strings.Project.shops, isOn: $model.config.look.shops) }
            if model.type.allowsOffices {
                Picker(Strings.Project.offices, selection: $model.officeFloors) {
                    ForEach(model.type.officeChoices, id: \.self) { Text(Strings.Project.officeFloors($0)).tag($0) }
                }
            }
            Button(Strings.Bill.house) { model.sheet = .materials }
        }
        if !model.type.isGlass {
            Section {
                MaterialGrid(selection: $model.config.look.accent)
            } header: {
                SectionHeader(text: Strings.Project.accent)
            }
            Section {
                MaterialGrid(selection: $model.config.look.frame)
            } header: {
                SectionHeader(text: Strings.Project.frame)
            }
        }
        Section {
            Button(Strings.Project.reset) { model.resetLook() }
        }
    }

    private func choice<Value: Hashable>(
        _ title: String, _ options: [Value], _ selection: Binding<Value>, _ name: @escaping (Value) -> String
    ) -> some View {
        Picker(title, selection: selection) {
            ForEach(options, id: \.self) { Text(name($0)).tag($0) }
        }
    }
}

struct FacadeSheet: View {
    @Bindable var model: MainViewModel
    let apartment: ApartmentViewModel

    var body: some View {
        SheetFrame(title: Strings.Project.facade) {
            if model.type.isGlass {
                Section {
                    Picker(Strings.Project.glass, selection: $model.glass) {
                        ForEach(GlassTint.allCases, id: \.self) { tint in
                            Label { Text(Strings.Project.tint(tint)) } icon: { Image(systemName: Symbols.sample).foregroundStyle(tint.sample) }.tag(tint)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
            } else {
                Section {
                    ShadeTools(id: $model.config.look.facade, shades: Paints.facade, own: apartment.ownColors) { apartment.keepColor($0) }
                    Button(Strings.Apartment.revert) { model.config.look.facade = model.plan.house.type.look.facade }
                        .disabled(model.config.look.facade == model.plan.house.type.look.facade)
                }
                Section { MaterialGrid(selection: $model.config.look.facade) }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
    }

}

extension GlassTint {
    // The same coats as on the house.
    @MainActor var sample: Color { Color(uiColor: SceneColors.glass(self)) }
}

struct MaterialGrid: View {
    @Environment(\.theme) private var theme
    @Binding var selection: String

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.Space.m) {
            ForEach(MaterialGroup.allCases, id: \.self) { group in
                VStack(alignment: .leading, spacing: Metrics.Space.xs) {
                    Text(group.title)
                        .font(Typography.detail)
                        .foregroundStyle(theme.textSecondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: Metrics.material), spacing: Metrics.Space.s)]) {
                        ForEach(Materials.all.filter { $0.group == group }) { swatch($0) }
                    }
                }
            }
        }
        .padding(.vertical, Metrics.Space.xs)
    }

    private func swatch(_ material: SurfaceMaterial) -> some View {
        let isSelected = material.id == selection
        let shape = Shapes.card
        return Button { selection = material.id } label: {
            shape.fill(material.color)
                .frame(height: Metrics.material)
                .overlay {
                    shape.strokeBorder(isSelected ? theme.accent : theme.hair, lineWidth: isSelected ? Metrics.selectionLine : Metrics.hairline)
                }
                .overlay(alignment: .bottomTrailing) {
                    if isSelected {
                        Image(systemName: Symbols.checkFilled)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(theme.onAccent, theme.accent)
                            .padding(Metrics.Space.xs)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(material.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
