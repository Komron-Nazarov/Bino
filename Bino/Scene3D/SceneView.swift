import RealityKit
import SwiftUI

struct SceneView: View {
    let controller: SceneController
    let input: SceneInput
    let onTap: (Int) -> Void
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lastDrag = CGSize.zero
    @State private var zoomStart: Float?

    @State private var shown = Shown()

    private struct Effects: Equatable { let isEconomy: Bool, glows: Bool }

    // Switching effects restarts the renderer, so it happens only on a real change.
    private final class Shown { var effects: Effects? }

    private static let turnPerPoint: Float = 0.006

    var body: some View {
        GeometryReader { frame in
            scene.gesture(SpatialTapGesture().onEnded { tap in
                if let number = controller.unit(at: tap.location, in: frame.size) { onTap(number) }
            })
        }
        .accessibilityHidden(true)
    }

    private var scene: some View {
        RealityView { content in
            content.camera = .virtual
            content.add(controller.root)
            let camera = controller.camera
            _ = content.subscribe(to: SceneEvents.Update.self) { event in camera.advance(event.deltaTime) }
        } update: { content in
            let effects = Effects(isEconomy: input.isEconomy, glows: controller.glows)
            if effects != shown.effects {
                shown.effects = effects
                content.renderingEffects.antialiasing = effects.isEconomy ? .none : .multisample4X
                content.renderingEffects.customPostProcessing = effects.glows ? .effect(Glow()) : .none
            }
            if let environment = controller.environment { content.environment = .skybox(environment) }
        }
        .gesture(drag.simultaneously(with: zoom))
        .task { await controller.prepare() }
        .task(id: input) {
            controller.reduceMotion = reduceMotion
            controller.statusColors = SceneStatusColors(theme: theme)
            controller.apply(input)
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                controller.camera.orbit(
                    yaw: -Float(value.translation.width - lastDrag.width) * Self.turnPerPoint,
                    pitch: Float(value.translation.height - lastDrag.height) * Self.turnPerPoint
                )
                lastDrag = value.translation
            }
            .onEnded { _ in lastDrag = .zero }
    }

    private var zoom: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = zoomStart ?? controller.camera.pose.distance
                zoomStart = start
                controller.camera.zoom(from: start, by: Float(value.magnification))
            }
            .onEnded { _ in zoomStart = nil }
    }
}

extension SceneStatusColors {
    init(theme: Theme) {
        self.init(sold: UIColor(theme.accentText), reserved: UIColor(theme.accent), free: UIColor(theme.surface))
    }
}
