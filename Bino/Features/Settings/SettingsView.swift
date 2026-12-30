import SwiftUI

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(ThemeID.allCases) { id in
                        ThemeRow(id: id, isSelected: settings.themeID == id) { settings.themeID = id }
                    }
                } header: {
                    Text(Strings.Settings.theme)
                        .foregroundStyle(theme.textSecondary)
                } footer: {
                    Text(Strings.Settings.themeFootnote)
                        .foregroundStyle(theme.textSecondary)
                }
                .listRowBackground(theme.surface)
                .listRowSeparatorTint(theme.line)

                Section {
                    VStack(alignment: .leading, spacing: Metrics.Space.xs) {
                        Text(AppInfo.displayName)
                            .font(Typography.title)
                        Text("\(AppInfo.author) · \(AppInfo.version)")
                            .font(Typography.detail)
                            .foregroundStyle(theme.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                } header: {
                    Text(Strings.Settings.about)
                        .foregroundStyle(theme.textSecondary)
                }
                .listRowBackground(theme.surface)
            }
            .scrollContentBackground(.hidden)
            .background(theme.background)
            .navigationTitle(Strings.Settings.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(Strings.done) { dismiss() }
                }
            }
        }
    }
}

private struct ThemeRow: View {
    @Environment(\.theme) private var theme
    let id: ThemeID
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        let preview = Theme(id: id)
        Button(action: select) {
            HStack(spacing: Metrics.Space.m) {
                HStack(spacing: Metrics.Space.xs) {
                    swatch(preview.background)
                    swatch(preview.muted)
                    swatch(preview.accent)
                }
                .accessibilityHidden(true)
                Text(Strings.theme(id))
                    .font(Typography.body)
                    .foregroundStyle(theme.text)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(Typography.control)
                        .foregroundStyle(theme.accentText)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: Metrics.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func swatch(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .overlay { Circle().strokeBorder(theme.line, lineWidth: Metrics.hairline) }
            .frame(width: Metrics.swatch, height: Metrics.swatch)
    }
}
