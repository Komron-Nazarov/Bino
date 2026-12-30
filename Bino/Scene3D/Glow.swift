import Metal
import RealityKit

// Soft light around bright windows and lamps in the evening.
struct Glow: PostProcessEffect, @unchecked Sendable {
    let onFailure: @Sendable () -> Void
    private var pass: GlowPass?

    init(onFailure: @escaping @Sendable () -> Void) { self.onFailure = onFailure }

    mutating func prepare(for device: any MTLDevice) {
        pass = GlowPass(device: device)
        if pass == nil { onFailure() }
    }

    mutating func postProcess(context: borrowing PostProcessEffectContext<any MTLCommandBuffer>) {
        let source = context.sourceColorTexture, target = context.targetColorTexture
        let isDone = pass?.encode(from: source, to: target, in: context.commandBuffer) ?? false
        guard !isDone else { return }
        // Without the glow the picture still has to reach the screen.
        GlowPass.copy(source, to: target, in: context.commandBuffer)
        onFailure()
    }
}
