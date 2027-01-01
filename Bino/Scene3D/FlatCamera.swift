import BinoCore
import simd

// Finds the place from which one flat is seen best from outside.
@MainActor
struct FlatCamera {
    private let house: House
    private let camera: CameraRig
    private let slope: Float
    private let parts: [(part: HousePart, outline: [Vector])]

    private static let far: Float = 46, air: Float = 6, good: Float = 0.6
    // From higher up the balcony above hides the windows.
    private static let steep: Float = 0.68
    // A tall phone held upright.
    private static let aspect: Float = 0.46

    init(house: House, camera: CameraRig) {
        (self.house, self.camera) = (house, camera)
        slope = tan(camera.fieldOfView / 2 * .pi / 180)
        parts = house.parts.map { ($0, FacadeModule.outline(of: HouseAssembly.outline($0), y: 0)) }
    }

    func pose(of unit: BinoCore.Unit) -> CameraPose? {
        let panes = UnitWindows(house: house).panes(of: unit)
        guard let first = panes.first else { return nil }
        let marks = panes.flatMap { pane in
            [Float(0.2), 0.5, 0.8].map { share in
                (point: pane.face.point(pane.u.lowerBound + (pane.u.upperBound - pane.u.lowerBound) * share, FacadeModule.height / 2), normal: pane.face.normal)
            }
        }
        let middle = marks.reduce(Vector.zero) { $0 + $1.point } / Float(marks.count), sum = panes.reduce(Vector.zero) { $0 + $1.face.normal }
        let out = length(sum) > 0.1 ? normalize(sum) : first.face.normal
        let front = house.type.isGlass ? out : first.face.normal
        let usual = closeUp(of: house.type.isGlass ? marks[marks.count / 2].point : middle, facing: atan2(front.x, front.z))
        if isFree(usual), seen(marks, from: usual, isSteep: false) >= Self.good { return usual }

        // Otherwise every side, height and distance is tried, and the view from high above only when nothing else shows the flat.
        let near = search(marks, middle: middle, facing: atan2(out.x, out.z), isSteep: false)
        if let near, near.seen >= 0.5 { return near.pose }
        let high = search(marks, middle: middle, facing: atan2(out.x, out.z), isSteep: true)
        return [near, high].compactMap { $0 }.max { $0.seen < $1.seen }?.pose ?? usual
    }

    private func search(_ marks: [(point: Vector, normal: Vector)], middle: Vector, facing yaw: Float, isSteep: Bool) -> (pose: CameraPose, seen: Float)? {
        var best: (pose: CameraPose, seen: Float)?, top = -Float.infinity
        for turn in [Float(0), 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.2, -1.2] {
            for pitch in [Float(0.1), 0.2, 0.3, 0.45, 0.6, 0.8, 0.95] {
                for distance in [Self.far, 38, 31, 25, 20, 16] {
                    let pose = CameraPose(target: middle - Vector(0, distance * 0.04, 0), yaw: yaw + turn, pitch: pitch, distance: distance)
                    guard isFree(pose) else { continue }
                    let share = seen(marks, from: pose, isSteep: isSteep)
                    let score = share * 3 - pitch * 0.5 - abs(turn) * 0.15 - (Self.far - distance) / Self.far * 0.6
                    if score > top { (top, best) = (score, (pose, share)) }
                }
            }
        }
        return best
    }

    private func isFree(_ pose: CameraPose) -> Bool {
        let eye = camera.lifted(pose).eye
        return eye.y > 1.6 && !isInside(eye, margin: Self.air) && !camera.isBlocked(eye, margin: Self.air)
    }

    // Share of the windows that are in the picture, face the camera and have nothing in front.
    private func seen(_ marks: [(point: Vector, normal: Vector)], from wanted: CameraPose, isSteep: Bool) -> Float {
        // Close to a neighbour the camera rises by itself.
        let pose = camera.lifted(wanted), back = pose.back, eye = pose.eye, right = Vector(cos(pose.yaw), 0, -sin(pose.yaw)), up = cross(back, right)
        let count = marks.count { mark in
            let way = eye - mark.point, far = length(way), local = mark.point - eye, depth = -dot(local, back)
            guard depth > 1, abs(dot(local, right)) < depth * slope * Self.aspect * 0.95, abs(dot(local, up)) < depth * slope * 0.6, dot(way, mark.normal) > far * 0.12, isSteep || way.y < far * Self.steep else { return false }
            return !stride(from: Float(1), to: far, by: 1).contains { step in
                let point = mark.point + way * (step / far)
                return isInside(point, margin: 0) || camera.isBlocked(point, margin: 0)
            }
        }
        return Float(count) / Float(marks.count)
    }

    // The first clear line to the flat; in an inner corner the camera has to look from above.
    private func closeUp(of centre: Vector, facing yaw: Float) -> CameraPose {
        var best = CameraPose(target: centre, yaw: yaw, pitch: 1, distance: 8)
        for pitch in [Float(0.1), 0.3, 0.6, 0.95] {
            for turn in [Float(0.3), -0.3, 0.7, -0.7] {
                let direction = Vector(sin(yaw + turn) * cos(pitch), sin(pitch), cos(yaw + turn) * cos(pitch))
                let blocked = stride(from: Float(3), through: 49, by: 1).first { isInside(centre + direction * $0, margin: 1) || camera.isBlocked(centre + direction * $0, margin: 5) }
                let distance = blocked.map { $0 - 3 } ?? Self.far
                guard distance > best.distance else { continue }
                best = CameraPose(target: centre - Vector(0, distance * 0.04, 0), yaw: yaw + turn, pitch: pitch, distance: distance)
            }
            if best.distance >= 40 { break }
        }
        return best
    }

    private func isInside(_ point: Vector, margin: Float) -> Bool {
        parts.contains { part, outline in
            let low = Float(part.baseFloor) * FacadeModule.height, high = Float(part.topFloor) * FacadeModule.height
            guard point.y > low - margin, point.y < high + margin else { return false }
            let floor = min(max(Int(point.y / FacadeModule.height), part.baseFloor), part.topFloor - 1), place = HouseAssembly.transform(part, floor: floor)
            let local = place.rotation.inverse.act(point - place.translation) / place.scale
            // Every outline is convex and runs counterclockwise.
            return outline.indices.allSatisfy { index in
                let a = outline[index], along = normalize(outline[(index + 1) % outline.count] - a)
                return dot(Vector(local.x - a.x, 0, local.z - a.z), cross(along, Vector(0, 1, 0))) < margin
            }
        }
    }
}
