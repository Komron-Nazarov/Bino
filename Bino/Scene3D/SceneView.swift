import BinoCore
import RealityKit
import SwiftUI

struct SceneView: View {
    let controller: SceneController
    let input: SceneInput
    let onTap: (Int) -> Void
    // Furniture dragged over the floor of the open flat.
    let onGrab: (Point) -> Bool
    let onCarry: (Point) -> Void
    let onDrop: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lastDrag = CGSize.zero
    @State private var zoomStart: Float?
    @State private var isCarrying = false

    @State private var shown = Shown()

    private struct Effects: Equatable { let smoothEdges: Bool, isOn: Bool }

    // Switching effects restarts the renderer, so it happens only on a real change.
    private final class Shown { var effects: Effects? }

    private static let turnPerPoint: Float = 0.006

    var body: some View {
        GeometryReader { frame in
            scene
                .gesture(taps(in: frame.size))
                .gesture(drag(in: frame.size).simultaneously(with: zoom))
        }
        .accessibilityHidden(true)
    }

    private var scene: some View {
        RealityView { content in
            content.camera = .virtual
            content.add(controller.root)
            _ = content.subscribe(to: SceneEvents.Update.self) { [controller] event in controller.advance(event.deltaTime) }
        } update: { content in
            let effects = Effects(smoothEdges: input.graphics.usesMultisampling, isOn: controller.showsEffects)
            if effects != shown.effects {
                shown.effects = effects
                content.renderingEffects.antialiasing = effects.smoothEdges ? .multisample4X : .none
                content.renderingEffects.customPostProcessing = effects.isOn
                    ? .effect(PostEffect(state: controller.effects) { [controller] in Task { @MainActor in controller.turnEffectsOff() } }) : .none
            }
            if let environment = controller.environment { content.environment = .skybox(environment) }
        }
        .task { await controller.prepare() }
        .task(id: input) {
            controller.reduceMotion = reduceMotion
            controller.statusColors = SceneStatusColors(theme: theme)
            controller.apply(input)
        }
    }

    // Inside a flat a double tap walks to that spot; a single tap picks a flat on the facade or a room mark.
    private func taps(in size: CGSize) -> some Gesture {
        SpatialTapGesture(count: 2)
            .onEnded { tap in
                guard controller.isInside, let point = controller.floorPoint(at: tap.location, in: size) else { return }
                controller.walk(to: point)
            }
            .exclusively(before: SpatialTapGesture().onEnded { tap in
                if controller.isInside {
                    guard let point = controller.floorPoint(at: tap.location, in: size), let room = controller.walk?.room(at: point) else { return }
                    controller.walk(to: room.label)
                } else if input.interior == nil, let number = controller.unit(at: tap.location, in: size) {
                    onTap(number)
                }
            })
    }

    private func drag(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                if lastDrag == .zero, input.interior?.view == .plan, let point = controller.floorPoint(at: value.startLocation, in: size) {
                    isCarrying = onGrab(point)
                }
                if isCarrying {
                    if let point = controller.floorPoint(at: value.location, in: size) { onCarry(point) }
                } else {
                    controller.drag(
                        x: Float(value.translation.width - lastDrag.width) * Self.turnPerPoint,
                        y: Float(value.translation.height - lastDrag.height) * Self.turnPerPoint
                    )
                }
                lastDrag = value.translation
            }
            .onEnded { _ in
                if isCarrying { onDrop() } else { controller.endDrag() }
                (lastDrag, isCarrying) = (.zero, false)
            }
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
