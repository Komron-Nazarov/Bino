import os
import simd

// What the effects need to know about the scene. Written on the main thread, read while drawing.
struct EffectFrame: Sendable {
    var features: GraphicsFeatures = []
    var cameraToWorld = matrix_identity_float4x4
    // World direction towards the sun, w is its strength.
    var sun = SIMD4<Float>(0, 1, 0, 0)
    // Colour of the sky for reflections that miss the picture, as seen on screen.
    var sky = SIMD3<Float>(repeating: 0.6)
    // Air far away and air near the sun, as seen on screen; w is how fast things fade in it.
    var haze = SIMD4<Float>()
    var sunHaze = SIMD4<Float>()
    // Metres to the sharp place and how soft the rest is.
    var focus = SIMD2<Float>()
    var wetness: Float = 0
    var rain: Float = 0
    // Snow lying on everything that looks up, and falling flakes.
    var snow = SIMD2<Float>()
    // Plane of the wall with windows, for drops on the glass: normal x and z, distance, strength.
    var pane = SIMD4<Float>()
    // Middle lines of the roads: two along x, then two along z.
    var roads = SIMD4<Float>(repeating: 1e6)
    var isInside = false
    var isEvening = false
}

final class EffectState: Sendable {
    private let frame = OSAllocatedUnfairLock(initialState: EffectFrame())

    let photo = PhotoRequest()

    #if DEBUG
    private let drawing = OSAllocatedUnfairLock(initialState: [Double]())
    func addDrawing(_ seconds: Double) { drawing.withLock { $0.append(seconds) } }
    func takeDrawing() -> [Double] { drawing.withLock { times in defer { times = [] }; return times } }
    #endif

    var current: EffectFrame { frame.withLock { $0 } }
    func update(_ change: @Sendable (inout EffectFrame) -> Void) { frame.withLock { change(&$0) } }
}
