import RealityKit
import SwiftUI

struct SceneView: View {
    let controller: SceneController
    let input: SceneInput
    @State private var lastDrag = CGSize.zero
    @State private var zoomStart: Float?

    private static let turnPerPoint: Float = 0.006

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.renderingEffects.antialiasing = .multisample4X
            content.add(controller.root)
            let camera = controller.camera
            _ = content.subscribe(to: SceneEvents.Update.self) { event in camera.advance(event.deltaTime) }
        } update: { content in
            if let environment = controller.environment { content.environment = .skybox(environment) }
        }
        .gesture(drag.simultaneously(with: zoom))
        .task { await controller.prepare() }
        .task(id: input) { await controller.apply(input) }
        .accessibilityHidden(true)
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
