import Foundation

// The scene gives up some of its own pixels when the phone cannot keep the pace. Text and buttons are not touched.
struct Sharpness {
    static let steps: [Double] = [1, 0.9, 0.8, 0.72]
    private static let window = 1.5
    private static let patience = 2

    // Inside a flat and outside the house the load is different, so each remembers its own step.
    private var levels = [0, 0]
    private var frames = (count: 0, seconds: 0.0), slow = 0, place = 0

    var scale: Double { Self.steps[levels[place]] }

    mutating func count(_ seconds: Double, isInside: Bool, goal: Double) {
        if place != (isInside ? 1 : 0) { (place, slow, frames) = (isInside ? 1 : 0, 0, (0, 0)) }
        // A single long pause is a loading, not a slow scene.
        guard seconds < 0.25 else { return frames = (0, 0) }
        frames = (frames.count + 1, frames.seconds + seconds)
        guard frames.seconds > Self.window else { return }
        slow = Double(frames.count) / frames.seconds < goal * 0.93 ? slow + 1 : 0
        frames = (0, 0)
        guard slow >= Self.patience, levels[place] < Self.steps.count - 1 else { return }
        levels[place] += 1
        slow = 0
    }

    mutating func reset() { self = Sharpness() }
}
