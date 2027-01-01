import Metal
import RealityKit

struct PostEffect: PostProcessEffect, @unchecked Sendable {
    let state: EffectState
    let onFailure: @Sendable () -> Void
    private var chain: PostChain?

    init(state: EffectState, onFailure: @escaping @Sendable () -> Void) { (self.state, self.onFailure) = (state, onFailure) }

    mutating func prepare(for device: any MTLDevice) {
        chain = PostChain(device: device)
        if chain == nil { onFailure() }
    }

    mutating func postProcess(context: borrowing PostProcessEffectContext<any MTLCommandBuffer>) {
        #if DEBUG
        context.commandBuffer.addCompletedHandler { [state] in state.addDrawing($0.gpuEndTime - $0.gpuStartTime) }
        #endif
        let source = context.sourceColorTexture, target = context.targetColorTexture
        let isDone = chain?.encode(
            from: source, depth: context.sourceDepthTexture, to: target, projection: context.projection,
            time: Float(context.time.truncatingRemainder(dividingBy: 3_600)), frame: state.current, photo: state.photo, in: context.commandBuffer
        ) ?? false
        guard !isDone else { return }
        // Without the effects the picture still has to reach the screen.
        PostChain.copy(source, to: target, in: context.commandBuffer)
        onFailure()
    }
}
