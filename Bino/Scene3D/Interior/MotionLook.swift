import CoreMotion

// Turns of the phone since the last frame, in radians.
@MainActor
final class MotionLook {
    private let manager = CMMotionManager()
    private var isRunning = false

    func run(_ isOn: Bool) {
        guard isOn != isRunning, manager.isDeviceMotionAvailable else { return }
        isRunning = isOn
        if isOn {
            manager.deviceMotionUpdateInterval = 1 / 60
            manager.startDeviceMotionUpdates()
        } else {
            manager.stopDeviceMotionUpdates()
        }
    }

    func turn(_ seconds: Double) -> SIMD2<Float>? {
        guard isRunning, let motion = manager.deviceMotion else { return nil }
        let (rate, down) = (motion.rotationRate, motion.gravity)
        let yaw = -(rate.x * down.x + rate.y * down.y + rate.z * down.z)
        guard abs(yaw) + abs(rate.x) > 0.02 else { return nil }
        return SIMD2(Float(yaw * seconds), Float(rate.x * seconds))
    }
}
