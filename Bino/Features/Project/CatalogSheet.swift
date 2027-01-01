import BinoCore
import SwiftUI

struct CatalogSheet: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let model: MainViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Metrics.catalogColumn), spacing: Metrics.Space.m)], spacing: Metrics.Space.m) {
                    Section { ForEach(Catalog.all) { card($0) } }
                    Section { ForEach(Catalog.glass) { card($0) } } header: {
                        Text(Strings.Project.glassGroup)
                            .font(Typography.title)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, Metrics.Space.m)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
                .padding(Metrics.Space.l)
            }
            .background(theme.background)
            .navigationTitle(Strings.Project.catalog)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(Strings.done) { dismiss() }
                }
            }
        }
    }

    private func card(_ type: HouseType) -> some View {
        let house = House(config: ProjectConfig(type: type))
        let isSelected = model.config.typeID == type.id
        let shape = RoundedRectangle(cornerRadius: Metrics.Radius.control, style: .continuous)
        return Button {
            model.choose(type)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: Metrics.Space.xs) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay { Image("House-\(type.id)").resizable().scaledToFill() }
                    .clipShape(RoundedRectangle(cornerRadius: Metrics.Radius.control, style: .continuous))
                    .padding(.bottom, Metrics.Space.xs)
                    .accessibilityHidden(true)
                    .layoutPriority(1)
                Text(type.name)
                    .font(Typography.control)
                Text("\(Formats.counted(house.maxFloors, "этаж", "этажа", "этажей")) · \(Strings.Project.units(house))")
                    .font(Typography.detail)
                    .foregroundStyle(theme.textSecondary)
                Text(type.summary)
                    .font(Typography.detail)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(Metrics.Space.m)
            .background(theme.surface, in: shape)
            .overlay {
                shape.strokeBorder(isSelected ? theme.accentText : theme.line, lineWidth: isSelected ? Metrics.selectionLine : Metrics.hairline)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
