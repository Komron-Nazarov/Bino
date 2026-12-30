import SwiftUI

// Stands in for the RealityKit scene until stage 3.
struct SceneBackdrop: View {
    var scene = SceneTheme.day

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: scene.skyTop, location: 0),
                .init(color: scene.horizon, location: scene.horizonPosition),
                .init(color: scene.ground, location: scene.horizonPosition),
                .init(color: scene.ground, location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
