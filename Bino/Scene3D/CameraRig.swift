import CoreGraphics
import RealityKit
import simd

struct CameraPose: Equatable {
    var target: Vector
    // Radians; yaw 0 looks from the south, positive turns towards the east.
    var yaw: Float
    var pitch: Float
    var distance: Float

    static func mix(_ a: CameraPose, _ b: CameraPose, _ t: Float) -> CameraPose {
        CameraPose(
            target: simd_mix(a.target, b.target, Vector(repeating: t)), yaw: a.yaw + (b.yaw - a.yaw) * t,
            pitch: a.pitch + (b.pitch - a.pitch) * t, distance: a.distance + (b.distance - a.distance) * t
        )
    }
}

@MainActor
final class CameraRig {
    static let openingYaw: Float = 0.9
    private static let fieldOfView: Float = 38

    let camera = PerspectiveCamera()
    private(set) var pose = CameraPose(target: .zero, yaw: 0.75, pitch: 0.42, distance: 150)
    private var flight: (from: CameraPose, to: CameraPose, elapsed: Double, duration: Double)?
    var limits: ClosedRange<Float> = 30...400

    init() {
        camera.camera = PerspectiveCameraComponent(near: 0.5, far: 5_000, fieldOfViewInDegrees: Self.fieldOfView)
        apply()
    }

    func set(_ pose: CameraPose) {
        flight = nil
        self.pose = pose
        apply()
    }

    // The panel covers the lower part of a portrait screen, so the aim point sits below the middle of the house.
    static func framing(width: Float, height: Float) -> CameraPose {
        let distance = max(width * 2.3, height * 2.75) + 55
        return CameraPose(
            target: Vector(0, height * 0.5 - distance * 0.12, 0), yaw: openingYaw, pitch: height < 26 ? 0.34 : 0.2, distance: distance
        )
    }

    func ray(through point: CGPoint, in size: CGSize) -> (origin: Vector, direction: Vector) {
        let slope = tan(camera.camera.fieldOfViewInDegrees / 2 * .pi / 180)
        let x = Float(2 * point.x / size.width - 1) * slope * Float(size.width / size.height)
        let y = Float(1 - 2 * point.y / size.height) * slope
        return (camera.position, normalize(camera.orientation.act(Vector(x, y, -1))))
    }

    func fly(to pose: CameraPose, duration: Double) {
        guard duration > 0 else { return set(pose) }
        // Turn the short way round.
        var goal = pose
        goal.yaw = self.pose.yaw + remainder(pose.yaw - self.pose.yaw, 2 * .pi)
        flight = (self.pose, goal, 0, duration)
    }

    func orbit(yaw: Float, pitch: Float) {
        flight = nil
        pose.yaw += yaw
        pose.pitch = min(max(pose.pitch + pitch, 0.06), 1.45)
        apply()
    }

    func zoom(from start: Float, by factor: Float) {
        flight = nil
        pose.distance = min(max(start / factor, limits.lowerBound), limits.upperBound)
        apply()
    }

    func advance(_ seconds: Double) {
        guard var current = flight else { return }
        current.elapsed += seconds
        let t = min(current.elapsed / current.duration, 1)
        let eased = Float(t * t * (3 - 2 * t))
        pose = .mix(current.from, current.to, eased)
        flight = t < 1 ? current : nil
        apply()
    }

    private(set) var isFirstPerson = false

    // Eye level view for the walk and the window. The orbit pose waits untouched.
    func look(from eye: Vector, along direction: Vector, fieldOfView: Float = 86) {
        isFirstPerson = true
        flight = nil
        setLens(fieldOfView, near: 0.05)
        camera.look(at: eye + direction, from: eye, relativeTo: nil)
    }

    func leaveFirstPerson() {
        guard isFirstPerson else { return }
        isFirstPerson = false
        setLens(Self.fieldOfView, near: 0.5)
        apply()
    }

    private func setLens(_ angle: Float, near: Float) {
        guard camera.camera.fieldOfViewInDegrees != angle else { return }
        camera.camera = PerspectiveCameraComponent(near: near, far: 5_000, fieldOfViewInDegrees: angle)
    }

    private func apply() {
        let direction = Vector(sin(pose.yaw) * cos(pose.pitch), sin(pose.pitch), cos(pose.yaw) * cos(pose.pitch))
        camera.look(at: pose.target, from: pose.target + direction * pose.distance, relativeTo: nil)
    }
}
