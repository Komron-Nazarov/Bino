import SwiftUI

struct MoreSheet: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let mode: AppMode

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(Strings.laterStage)
                    .font(Typography.body)
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Metrics.Space.l)
            }
            .background(theme.background)
            .navigationTitle(Strings.mode(mode))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(Strings.done) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
