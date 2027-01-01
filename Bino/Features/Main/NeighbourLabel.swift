import BinoCore
import SwiftUI

// Names the pale outline of the house that shades our southern windows.
struct NeighbourLabel: View {
    @Environment(\.theme) private var theme
    let scene: SceneController

    var body: some View {
        GeometryReader { frame in
            if let place = scene.southPoint(in: frame.size), frame.frame(in: .local).insetBy(dx: Metrics.roomLabel.width / 2, dy: frame.size.height * 0.2).contains(place) {
                VStack(spacing: 0) {
                    Text(Strings.southHouse)
                    Text("\(Formats.decimal(House.neighbourHeight, digits: 0)) м").foregroundStyle(theme.textSecondary)
                }
                .font(Typography.planLabel)
                .padding(.horizontal, Metrics.Space.s)
                .padding(.vertical, Metrics.Space.xs)
                .glassPanel(in: RoundedRectangle(cornerRadius: Metrics.Radius.control, style: .continuous))
                .position(place)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .dynamicTypeSize(...Typography.barLimit)
    }
}
