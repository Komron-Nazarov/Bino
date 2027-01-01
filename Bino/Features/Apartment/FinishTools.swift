import SwiftUI

// Material, eight shades, two sliders and own colours for the surface that was touched.
struct FinishTools: View {
    @Environment(\.theme) private var theme
    @Bindable var apartment: ApartmentViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.Space.s) {
            HStack(spacing: 0) {
                ScrollView(.horizontal) {
                    ChoiceBar(options: parts, selection: $apartment.finishPart, title: Strings.Apartment.finish)
                }
                .scrollIndicators(.hidden)
                Button { apartment.isChoosingFinish = false } label: {
                    Image(systemName: "xmark").font(Typography.control).frame(width: Metrics.touchTarget, height: Metrics.touchTarget).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Strings.Apartment.close)
            }
            if !apartment.finishPart.materials.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: Metrics.Space.s) {
                        if apartment.finishPart.isTile { sets }
                        ForEach(apartment.finishPart.materials) { material in
                            MaterialChip(material: material, isSelected: Materials.base(of: apartment.finish) == material.id) { apartment.setFinish(material.id) }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            ShadeTools(id: Binding { apartment.finish } set: { apartment.setFinish($0) }, shades: apartment.finishPart.shades, own: apartment.ownColors) { apartment.keepColor($0) }
                .id("\(apartment.finishPart.rawValue) \(String(describing: apartment.finishPoint))")
            HStack(spacing: Metrics.Space.s) {
                if apartment.finishRoom != nil {
                    Button { apartment.spreadFinish() } label: { Text(Strings.Apartment.wholeFlat).frame(maxWidth: .infinity) }.buttonStyle(.pill)
                }
                Button { apartment.revertFinish() } label: { Text(Strings.Apartment.revert).frame(maxWidth: .infinity) }
                    .buttonStyle(.pill)
                    .disabled(!apartment.canRevertFinish)
            }
        }
    }

    // Tiles come first in a bathroom.
    private var parts: [FinishPart] {
        let isWet = apartment.finishPart.isTile
        return FinishPart.allCases.filter { $0.isTile == isWet } + FinishPart.allCases.filter { $0.isTile != isWet }
    }

    private var sets: some View {
        Menu(Strings.Apartment.tileSets) {
            ForEach(TileSet.all) { set in Button(set.title) { apartment.use(set) } }
        }
        .buttonStyle(.pill)
    }
}

// A piece of the material itself with its name.
struct MaterialChip: View {
    @Environment(\.theme) private var theme
    let material: SurfaceMaterial
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Metrics.Space.s) {
                material.color
                    .overlay {
                        if let pattern = material.pattern { Image("Tile-\(pattern)").resizable().scaledToFill().blendMode(.multiply) }
                    }
                    .frame(width: Metrics.chip, height: Metrics.chip)
                    .clipShape(RoundedRectangle(cornerRadius: Metrics.cellRadius, style: .continuous))
                Text(material.title)
                    .font(Typography.detail)
                    .foregroundStyle(theme.text)
            }
            .padding(Metrics.Space.xs)
            .padding(.trailing, Metrics.Space.s)
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.Radius.control, style: .continuous)
                    .strokeBorder(isSelected ? theme.accentText : theme.line, lineWidth: isSelected ? Metrics.editBorder : Metrics.hairline)
            }
            .frame(minHeight: Metrics.touchTarget)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(material.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// The colour of any surface, indoors and on the facade.
struct ShadeTools: View {
    @Environment(\.theme) private var theme
    @Binding var id: String
    let shades: [String]
    let own: [String]
    let onKeep: (String) -> Void
    // The colour the sliders start from.
    @State private var start: Color?
    @State private var light = 0.0
    @State private var warm = 0.0

    private static let range = -5.0...5.0

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.Space.s) {
            ScrollView(.horizontal) {
                HStack(spacing: Metrics.Space.xs) {
                    ColorPicker(Strings.Apartment.ownShade, selection: Binding { color } set: { pick($0.hex) }, supportsOpacity: false)
                        .labelsHidden()
                        .frame(minWidth: Metrics.touchTarget, minHeight: Metrics.touchTarget)
                    Button(Strings.Apartment.keepColor, systemImage: own.contains(color.hex) ? "heart.fill" : "heart") { onKeep(color.hex) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .frame(minWidth: Metrics.touchTarget, minHeight: Metrics.touchTarget)
                    ForEach(shades, id: \.self) { swatch($0) }
                    if !own.isEmpty {
                        Divider().frame(height: Metrics.swatch)
                        ForEach(own, id: \.self) { swatch($0) }
                    }
                }
            }
            .scrollIndicators(.hidden)
            HStack(spacing: Metrics.Space.l) {
                slider(Strings.Apartment.darker, Strings.Apartment.lighter, $light)
                slider(Strings.Apartment.colder, Strings.Apartment.warmer, $warm)
            }
        }
    }

    private var color: Color { Materials.material(id).color }

    private func pick(_ hex: String) {
        (start, light, warm) = (nil, 0, 0)
        id = Materials.stained(id, hex)
    }

    private func slider(_ low: String, _ high: String, _ value: Binding<Double>) -> some View {
        VStack(spacing: 0) {
            Slider(value: Binding { value.wrappedValue } set: { new in
                if start == nil { start = color }
                value.wrappedValue = new
                id = Materials.stained(id, Materials.adjusted(start ?? color, light: Int(light), warm: Int(warm)))
            }, in: Self.range, step: 1)
            .tint(theme.accent)
            .accessibilityLabel("\(low), \(high)")
            HStack {
                Text(low)
                Spacer(minLength: 0)
                Text(high)
            }
            .font(Typography.caption)
            .foregroundStyle(theme.textSecondary)
            .accessibilityHidden(true)
        }
    }

    private func swatch(_ hex: String) -> some View {
        let isSelected = color.hex == hex
        return Button { pick(hex) } label: {
            Circle()
                .fill(Materials.material(hex).color)
                .overlay { Circle().strokeBorder(isSelected ? theme.accentText : theme.line, lineWidth: isSelected ? Metrics.selectionLine : Metrics.hairline) }
                .frame(width: Metrics.shade, height: Metrics.shade)
                .frame(minWidth: Metrics.touchTarget, minHeight: Metrics.touchTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Strings.Apartment.shade(hex))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
