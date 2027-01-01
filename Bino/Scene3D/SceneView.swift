import BinoCore
import RealityKit
import SwiftUI

struct SceneView: View {
    let controller: SceneController
    let input: SceneInput
    let onTap: (Int) -> Void
    // A wall, the ceiling or a sofa was touched.
    let onPart: (FinishPart, Point?) -> Void
    // Furniture dragged over the floor of the open flat.
    let onGrab: (Point) -> Bool
    let onCarry: (Point) -> Void
    let onDrop: () -> Void
    let onCancel: () -> Void
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lastDrag = CGSize.zero
    @State private var zoomStart: Float?
    @State private var isCarrying = false
    @State private var isTurning = false

    @State private var shown = Shown()

    // The renderer does not take effects back once they were off, so they stay on and every quality only changes their set.
    private final class Shown { var hasEffects = false }

    private static let turnPerPoint: Float = 0.006

    var body: some View {
        GeometryReader { frame in
            let scale = input.graphics.renderScale * controller.renderScale
            scene
                .frame(width: frame.size.width * scale, height: frame.size.height * scale)
                .scaleEffect(1 / scale)
                .frame(width: frame.size.width, height: frame.size.height)
                .contentShape(.rect)
                .gesture(taps(in: frame.size))
                .gesture(drag(in: frame.size).simultaneously(with: zoom))
                .simultaneousGesture(hold(in: frame.size))
                .gesture(TwoFingerPan(isOn: input.interior?.view == .plan) { step in
                    if !isTurning {
                        isTurning = true
                        if isCarrying { onCancel() }
                        isCarrying = false
                    }
                    controller.drag(x: Float(step.x) * Self.turnPerPoint, y: Float(step.y) * Self.turnPerPoint)
                } onEnd: {
                    isTurning = false
                    controller.endDrag()
                })
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width / max($0.size.height, 1) } action: { controller.camera.aspect = Float($0) }
        .accessibilityHidden(true)
    }

    private var scene: some View {
        RealityView { content in
            content.camera = .virtual
            content.add(controller.root)
            _ = content.subscribe(to: SceneEvents.Update.self) { [controller] event in controller.advance(event.deltaTime) }
        } update: { content in
            if controller.showsEffects != shown.hasEffects {
                shown.hasEffects = controller.showsEffects
                content.renderingEffects.antialiasing = shown.hasEffects ? .none : .multisample4X
                content.renderingEffects.customPostProcessing = shown.hasEffects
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

    // Inside, a tap on the floor walks there. Outside it picks a flat, and two taps bring the camera back.
    private func taps(in size: CGSize) -> some Gesture {
        SpatialTapGesture(count: 2)
            .onEnded { tap in
                if controller.isInside { walk(to: tap.location, in: size) } else { controller.camera.goHome() }
            }
            .exclusively(before: SpatialTapGesture().onEnded { tap in
                if controller.isInside {
                    walk(to: tap.location, in: size)
                } else if input.interior == nil, let number = controller.unit(at: tap.location, in: size) {
                    onTap(number)
                }
            })
    }

    // The floor answers a tap with a walk, so its colours open on a long press.
    private func hold(in size: CGSize) -> some Gesture {
        LongPressGesture(minimumDuration: 0.4)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .onEnded { value in
                guard case .second(true, let touch?) = value, hypot(touch.translation.width, touch.translation.height) < 10,
                      case .floor(let point) = controller.touched(at: touch.startLocation, in: size) else { return }
                onPart(.floor, point)
            }
    }

    private func walk(to place: CGPoint, in size: CGSize) {
        switch controller.touched(at: place, in: size) {
        case .floor(let point): controller.walk(to: point)
        case .part(let part, let point): onPart(part, point)
        case nil: break
        }
    }

    private func drag(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                defer { lastDrag = value.translation }
                guard !isTurning else { return }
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

// Two fingers turn the model while one of them may hold furniture.
private struct TwoFingerPan: UIGestureRecognizerRepresentable {
    let isOn: Bool
    let onStep: (CGPoint) -> Void
    let onEnd: () -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        (pan.minimumNumberOfTouches, pan.maximumNumberOfTouches, pan.delegate, pan.isEnabled) = (2, 2, context.coordinator, isOn)
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) { pan.isEnabled = isOn }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began, .changed:
            onStep(pan.translation(in: pan.view))
            pan.setTranslation(.zero, in: pan.view)
        default: onEnd()
        }
    }
}

extension SceneStatusColors {
    init(theme: Theme) {
        self.init(sold: UIColor(theme.sold), reserved: UIColor(theme.booked), free: UIColor(theme.free), mark: UIColor(theme.accent))
    }
}
