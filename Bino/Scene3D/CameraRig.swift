import CoreGraphics
import Foundation
import RealityKit
import simd

struct CameraPose: Equatable {
    var target: Vector
    // Radians; yaw 0 looks from the south, positive turns towards the east.
    var yaw: Float
    var pitch: Float
    var distance: Float

    // From the target towards the camera.
    var back: Vector { Vector(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) }
    var eye: Vector { target + back * distance }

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
    // Very tall houses need a wider lens, otherwise the camera would leave the city.
    var fieldOfView: Float = 38 { didSet { if fieldOfView != oldValue, !isFirstPerson { setLens(fieldOfView, near: 0.5) } } }

    let camera = PerspectiveCamera()
    private(set) var pose = CameraPose(target: .zero, yaw: 0.75, pitch: 0.42, distance: 150)
    private var flight: (from: CameraPose, to: CameraPose, elapsed: Double, duration: Double)?
    private var route: (poses: [CameraPose], elapsed: Double, duration: Double)?
    private var spin = SIMD2<Float>.zero
    private var isHeld = false
    var isGliding = true
    var limits: ClosedRange<Float> = 30...400
    var lowestPitch: Float = 0.06
    var obstacles: [(area: PlotRect, height: Float)] = []
    // Where a double tap brings the camera back to.
    var home: CameraPose?

    init() {
        camera.camera = PerspectiveCameraComponent(near: 0.5, far: 5_000, fieldOfViewInDegrees: fieldOfView)
        apply()
    }

    func set(_ pose: CameraPose) {
        stop()
        self.pose = pose
        apply()
    }

    // The closed panel is a little taller than the bar on top.
    static func framing(width: Float, height: Float) -> CameraPose {
        let distance = max(width * 2.5, height * 2.75) + 40
        // The near corner looks bigger, so the aim moves towards it.
        let side = Vector(cos(openingYaw), 0, -sin(openingYaw)) * width * 0.07
        return CameraPose(
            target: side + Vector(0, height * 0.5 - distance * 0.03, 0), yaw: openingYaw, pitch: height < 26 ? 0.34 : 0.2, distance: distance
        )
    }

    // Width to height of the picture.
    var aspect: Float = 0.46
    // The part of the picture that no panel covers, from -1 to 1.
    private static let free: (side: Float, low: Float, high: Float) = {
        #if DEBUG
        // -portrait YES frames the house in a square for the catalogue.
        if UserDefaults.standard.bool(forKey: "portrait") { return (0.88, -0.37, 0.37) }
        #endif
        return (0.9, -0.42, 0.66)
    }()

    func fitted(_ pose: CameraPose, to points: [Vector]) -> CameraPose {
        let slope = tan(fieldOfView / 2 * .pi / 180), wide = slope * min(aspect, 1)
        var pose = pose
        for _ in 0..<12 {
            let back = Vector(sin(pose.yaw) * cos(pose.pitch), sin(pose.pitch), cos(pose.yaw) * cos(pose.pitch))
            let right = Vector(cos(pose.yaw), 0, -sin(pose.yaw)), up = cross(back, right)
            var low = SIMD2<Float>(repeating: .infinity), high = -low
            for point in points {
                let local = point - pose.target, depth = max(pose.distance - dot(local, back), 1)
                let place = SIMD2(dot(local, right) / depth / wide, dot(local, up) / depth / slope)
                (low, high) = (simd_min(low, place), simd_max(high, place))
            }
            let size = high - low, middle = (low + high) / 2
            pose.target += (right * middle.x * wide + up * (middle.y - (Self.free.high + Self.free.low) / 2) * slope) * pose.distance
            pose.distance *= max(size.x / (2 * Self.free.side), size.y / (Self.free.high - Self.free.low))
        }
        return pose
    }

    func ray(through point: CGPoint, in size: CGSize) -> (origin: Vector, direction: Vector) {
        let slope = tan(camera.camera.fieldOfViewInDegrees / 2 * .pi / 180)
        let x = Float(2 * point.x / size.width - 1) * slope * Float(size.width / size.height)
        let y = Float(1 - 2 * point.y / size.height) * slope
        return (camera.position, normalize(camera.orientation.act(Vector(x, y, -1))))
    }

    func screenPoint(_ place: Vector, in size: CGSize) -> CGPoint? {
        let local = camera.orientation.inverse.act(place - camera.position)
        guard local.z < -0.05 else { return nil }
        let slope = tan(camera.camera.fieldOfViewInDegrees / 2 * .pi / 180), x = local.x / -local.z / slope, y = local.y / -local.z / slope
        return CGPoint(x: (CGFloat(x) * size.height / size.width + 1) / 2 * size.width, y: (1 - CGFloat(y)) / 2 * size.height)
    }

    func fly(to pose: CameraPose, duration: Double) {
        guard duration > 0 else { return set(pose) }
        // Turn the short way round.
        var goal = pose
        goal.yaw = self.pose.yaw + remainder(pose.yaw - self.pose.yaw, 2 * .pi)
        stop()
        flight = (self.pose, goal, 0, duration)
    }

    // A slow pass: down to the street, along the facade, up over the roof and back.
    func tour(around base: CameraPose, duration: Double) {
        stop()
        func shot(_ yaw: Float, _ pitch: Float, _ distance: Float, _ lift: Float) -> CameraPose {
            CameraPose(
                target: base.target + Vector(0, lift * base.distance, 0), yaw: base.yaw + yaw, pitch: pitch,
                distance: max(base.distance * distance, min(limits.lowerBound, base.distance))
            )
        }
        var start = pose
        start.yaw = base.yaw + remainder(pose.yaw - base.yaw, 2 * .pi)
        route = ([start, shot(-0.3, 0.17, 0.76, 0), shot(-0.05, 0.13, 0.56, -0.02), shot(0.28, 0.16, 0.6, 0.02), shot(0.42, 0.55, 0.88, 0), base], 0, duration)
    }

    private func stop() { (flight, route, spin) = (nil, nil, .zero) }

    // The finger has left the screen: the turn dies away on its own.
    func release() { isHeld = false }

    func orbit(yaw: Float, pitch: Float) {
        (flight, route, isHeld) = (nil, nil, true)
        spin = isGliding ? spin * 0.6 + SIMD2(yaw, pitch) * 0.4 * 60 : .zero
        turn(yaw: yaw, pitch: pitch)
    }

    private func turn(yaw: Float, pitch: Float) {
        pose.yaw += yaw
        pose.pitch = min(max(pose.pitch + pitch, lowestPitch), 1.45)
        apply()
    }

    func zoom(from start: Float, by factor: Float) {
        stop()
        pose.distance = min(max(start / factor, limits.lowerBound), limits.upperBound)
        apply()
    }

    func advance(_ seconds: Double) {
        if var trip = route {
            trip.elapsed += seconds
            let share = min(trip.elapsed / trip.duration, 1), eased = Float(share * share * (3 - 2 * share))
            pose = Self.along(trip.poses, eased)
            route = share < 1 ? trip : nil
            return apply()
        }
        if !isHeld, spin != .zero {
            let step = Float(min(seconds, 0.05))
            turn(yaw: spin.x * step, pitch: spin.y * step)
            spin *= exp(-step * 5)
            if simd_length(spin) < 0.01 { spin = .zero }
        }
        guard var current = flight else { return }
        current.elapsed += seconds
        let t = min(current.elapsed / current.duration, 1)
        let eased = Float(t * t * t * (t * (t * 6 - 15) + 10))
        pose = .mix(current.from, current.to, eased)
        // A turn round the house swings outwards a little.
        pose.distance *= 1 + sin(eased * .pi) * min(abs(current.to.yaw - current.from.yaw), 2) * 0.05
        flight = t < 1 ? current : nil
        apply()
    }

    // Smooth curve through all poses.
    private static func along(_ poses: [CameraPose], _ share: Float) -> CameraPose {
        let place = share * Float(poses.count - 1), index = min(Int(place), poses.count - 2), t = place - Float(index)
        let (a, b, c, d) = (poses[max(index - 1, 0)], poses[index], poses[index + 1], poses[min(index + 2, poses.count - 1)])
        func curve(_ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
            let first = 2 * b + (c - a) * t, second = (2 * a - 5 * b + 4 * c - d) * t * t, third = (3 * b - a - 3 * c + d) * t * t * t
            return (first + second + third) / 2
        }
        return CameraPose(
            target: Vector(
                curve(a.target.x, b.target.x, c.target.x, d.target.x), curve(a.target.y, b.target.y, c.target.y, d.target.y),
                curve(a.target.z, b.target.z, c.target.z, d.target.z)
            ),
            yaw: curve(a.yaw, b.yaw, c.yaw, d.yaw), pitch: max(curve(a.pitch, b.pitch, c.pitch, d.pitch), 0.04),
            distance: curve(a.distance, b.distance, c.distance, d.distance)
        )
    }

    private(set) var isFirstPerson = false

    // Eye level view for the walk and the window. The orbit pose waits untouched.
    func look(from eye: Vector, along direction: Vector, fieldOfView: Float = 84) {
        isFirstPerson = true
        stop()
        setLens(fieldOfView, near: 0.05)
        camera.look(at: eye + direction, from: eye, relativeTo: nil)
    }

    func leaveFirstPerson() {
        guard isFirstPerson else { return }
        isFirstPerson = false
        setLens(fieldOfView, near: 0.5)
        apply()
    }

    private func setLens(_ angle: Float, near: Float) {
        guard camera.camera.fieldOfViewInDegrees != angle else { return }
        camera.camera = PerspectiveCameraComponent(near: near, far: 5_000, fieldOfViewInDegrees: angle)
    }

    private func apply() {
        camera.look(at: pose.target, from: lifted(pose).eye, relativeTo: nil)
    }

    // The same look, raised as far as the houses around and the ground demand.
    func lifted(_ pose: CameraPose) -> CameraPose {
        var pose = pose
        for _ in 0..<3 {
            let lowest = clearance(pose.eye)
            guard pose.eye.y < lowest else { break }
            pose.pitch = max(pose.pitch, asin(min((lowest - pose.target.y) / pose.distance, 0.99)))
        }
        return pose
    }

    func isBlocked(_ point: Vector, margin: Float) -> Bool {
        obstacles.contains { point.y < $0.height + margin && $0.area.contains(SIMD2(point.x, point.z), margin: margin) }
    }

    // The camera rises smoothly over neighbours instead of flying through them, and stays above the ground.
    private func clearance(_ eye: Vector) -> Float {
        var height: Float = 1.6
        for (area, roof) in obstacles {
            let x = max(area.x.lowerBound - eye.x, eye.x - area.x.upperBound, 0), z = max(area.z.lowerBound - eye.z, eye.z - area.z.upperBound, 0)
            guard x < 16, z < 16 else { continue }
            height = max(height, (roof + 4) * (1 - simd_smoothstep(3, 16, hypot(x, z))))
        }
        return height
    }

    func goHome() {
        guard let home else { return }
        fly(to: home, duration: isGliding ? Motion.sceneDuration * 0.6 : 0)
    }
}
