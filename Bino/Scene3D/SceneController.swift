import BinoCore
import Observation
import os
import RealityKit
import UIKit

@MainActor
@Observable
final class SceneController {
    private(set) var environment: EnvironmentResource?
    private(set) var showsEffects = false
    private(set) var isShown = false
    // The first frames come without sky and effects, so they stay covered.
    @ObservationIgnored private var firstFrames = 0
    #if DEBUG
    private(set) var frameRate = 0
    @ObservationIgnored private var frames = (count: 0, seconds: 0.0)
    #endif
    private(set) var walkPose = WalkPose()
    private(set) var isTouring = false

    @ObservationIgnored let root = Entity()
    @ObservationIgnored let camera = CameraRig()
    @ObservationIgnored let effects = EffectState()
    @ObservationIgnored var reduceMotion = false
    @ObservationIgnored private let motion = MotionLook()
    @ObservationIgnored var statusColors = SceneStatusColors()

    @ObservationIgnored private let materials = SceneMaterials()
    @ObservationIgnored private let sunLight = SunLight()
    @ObservationIgnored private var isReady = false
    @ObservationIgnored private var canShowEffects = true
    @ObservationIgnored private var roomLight: EnvironmentResource?
    @ObservationIgnored private var house: HouseAssembly?
    @ObservationIgnored private var site: SiteEnvironment?
    @ObservationIgnored private var stages: ConstructionStages?
    @ObservationIgnored private var paint: FacadePaint?
    @ObservationIgnored private var lights: EveningLights?
    @ObservationIgnored private var particles: SceneParticles?
    @ObservationIgnored private(set) var interior: InteriorAssembly?
    @ObservationIgnored private(set) var walk: WalkController?
    @ObservationIgnored private var windowLook = SIMD2<Float>.zero
    @ObservationIgnored private var windowHeight: (now: Float, goal: Float)?
    @ObservationIgnored private var skies: [String: EnvironmentResource] = [:]
    // The same sky with houses under it, mirrored by windows.
    @ObservationIgnored private let mirror = Entity()
    @ObservationIgnored private let stand = Entity()
    @ObservationIgnored private var mirrors: [String: EnvironmentResource] = [:]
    @ObservationIgnored private var skyKey = ""
    @ObservationIgnored private var isPainting = false
    @ObservationIgnored private var applied: SceneInput?
    @ObservationIgnored private var pending: SceneInput?

    init() {
        root.addChild(camera.camera)
        root.addChild(sunLight.root)
        root.addChild(mirror)
        root.addChild(stand)
    }

    func prepare() async {
        guard !isReady else { return }
        await materials.load()
        roomLight = try? await SkyModel.roomLight()
        var disc = MeshWriter()
        disc.card(centre: .zero, right: Vector(160, 0, 0), up: Vector(0, 0, -160), normal: Vector(0, 1, 0))
        if let mesh = try? disc.mesh() {
            let plate = ModelEntity(mesh: mesh, materials: [NightPainter.stand()])
            plate.components.set(DynamicLightShadowComponent(castsShadow: false))
            stand.addChild(plate)
        }
        isReady = true
        if let pending { apply(pending) }
    }

    // Some graphics chips or screen formats may not fit the effect.
    func turnEffectsOff() { (canShowEffects, showsEffects) = (false, false) }

    func apply(_ input: SceneInput) {
        pending = input
        guard isReady, input != applied else { return }
        let previous = applied
        applied = input
        do {
            try rebuildIfNeeded(input, previous: previous)
            guard let house, let stages, let paint else { return }
            let progress = input.progress, evening = input.light.isEvening
            try house.update(progress)
            house.light(isEvening: evening)
            try stages.update(progress, treeAge: input.treeAge, isEvening: evening)
            try paint.update(board: input.board, selected: input.selected, lit: litUnits(input), built: input.progress.frameLevel(maxFloors: house.house.maxFloors), theme: statusColors)
            lights?.update(input.light, isFinished: progress[.handover] == 1)
            particles?.update(input, frameLevel: Float(progress.frameLevel(maxFloors: house.house.maxFloors)), isCalm: reduceMotion)
            site?.update(isEvening: evening, showsDistrict: input.graphics.contains(.district))
            try applyInterior(input, previous: previous)
            if input.interior == nil { moveCamera(input, previous: previous) }
            let isMoved = previous?.interior?.unit != input.interior?.unit || previous?.interior?.level != input.interior?.level
            let isModel = input.interior?.view == .plan
            if isMoved || isModel != (previous?.interior?.view == .plan) || previous?.sun != input.sun || previous?.config != input.config || previous?.light.isEvening != evening || previous?.light.weather != input.light.weather {
                sunLight.update(
                    input.sun, reach: interior == nil ? shadowReach(house.house) : Self.indoorReach, isEvening: evening || isModel,
                    isCloudy: input.light.weather == .rain, target: interior?.centre ?? .zero
                )
                showSky(input)
            }
            updateEffects(input)
        } catch {
            Logger().error("Scene update failed: \(error)")
            assertionFailure("Scene update failed: \(error)")
        }
    }

    private func updateEffects(_ input: SceneInput) {
        showsEffects = canShowEffects && !input.graphics.isDisjoint(with: .post) && environment != nil
        let direction = SunLight.direction(input.sun), isRaining = input.light.weather == .rain, isEvening = input.light.isEvening
        let sky = isEvening ? SceneColors.duskSky : SceneColors.skyTop
        let shown = sky.channels, isInside = input.interior.map { $0.view != .plan } ?? false, isModel = input.interior?.view == .plan
        let sun = isEvening || isRaining ? 0 : min(max(Float(input.sun.elevation) / 10, 0), 1)
        let roads = site?.roads ?? SIMD4(repeating: 1e6)
        let air = SkyModel.air(sun: SkyModel.sunDirection(input.sun, isEvening: isEvening), isCloudy: isRaining, isInside: isInside)
        let rain: Float = isRaining && !reduceMotion && input.graphics.contains(.particles) ? (input.graphics.contains(.denseParticles) ? 1 : 0.6) : 0
        effects.update {
            ($0.haze, $0.sunHaze) = air
            $0.roads = roads
            $0.features = input.graphics
            $0.sun = SIMD4(direction, sun)
            $0.sky = shown
            $0.wetness = isRaining ? 1 : 0
            $0.rain = rain
            $0.isInside = isInside
            $0.isEvening = isEvening || isModel
        }
    }

    private static let indoorReach: Float = 26

    // MARK: Inside a flat

    private func applyInterior(_ input: SceneInput, previous: SceneInput?) throws {
        guard let house else { return }
        for outside in [house.root, paint?.root, lights?.root] { outside?.isEnabled = input.interior == nil }
        let isModel = input.interior?.view == .plan
        for around in [site?.root, stages?.root, particles?.root] { around?.isEnabled = !isModel }
        stand.isEnabled = isModel
        camera.lowestPitch = isModel ? 0.6 : 0.06
        camera.obstacles = isModel ? [] : site?.obstacles ?? []
        guard let room = input.interior, let unit = house.house.units.first(where: { $0.number == room.unit }),
              let place = UnitPlace(unit, in: house.house) else {
            interior?.root.removeFromParent()
            (interior, walk, isTouring) = (nil, nil, false)
            return camera.leaveFirstPerson()
        }
        if interior?.place != place || previous?.interior?.unit != room.unit || previous?.config != input.config {
            interior?.root.removeFromParent()
            let assembly = InteriorAssembly(place: place, materials: materials, sky: roomLight)
            root.addChild(assembly.root)
            (interior, walk) = (assembly, nil)
        }
        guard let interior else { return }
        let old = interior.graph
        try interior.update(room, isEvening: input.light.isEvening)
        if walk == nil || previous?.interior?.level != room.level {
            walk = WalkController(interior.graph, items: room.plan.levels[min(room.level, room.plan.levels.count - 1)].items, highlight: interior.highlight)
        } else if old != interior.graph {
            walk?.replace(interior.graph)
        }
        switch room.view {
        case .walk: showWalk()
        case .finish(let part):
            if previous?.interior?.view != room.view { walk?.show(part, in: interior.graph, isInstant: reduceMotion || previous?.interior == nil) }
            showWalk()
        case .plan:
            let isNew = previous?.interior?.view != .plan || previous?.interior?.unit != room.unit
            camera.leaveFirstPerson()
            guard isNew else { break }
            let width = Float(interior.bounds.max.x - interior.bounds.min.x), depth = Float(interior.bounds.max.z - interior.bounds.min.z)
            let distance = max(width * 3.9, (depth + 2) * 3.4)
            camera.limits = (distance * 0.35)...(distance * 2)
            let target = interior.centre + interior.worldDirection(Vector(0, 0, distance * 0.03))
            camera.set(CameraPose(target: target, yaw: Float(place.rotation) * .pi / 180, pitch: 1.02, distance: distance))
            camera.home = camera.pose
            stand.position = interior.centre - Vector(0, 0.35, 0)
        case .window(let floor):
            interior.root.isEnabled = false
            let goal = Float(Insolation.windowHeight(floor: floor))
            if case .window = previous?.interior?.view, !reduceMotion { windowHeight?.goal = goal } else { windowHeight = (goal, goal) }
            if previous?.interior?.view != room.view, previous?.interior.map({ if case .window = $0.view { true } else { false } }) != true {
                windowLook = SIMD2(0, -0.14)
            }
            showWindow()
        }
        if case .window = room.view {} else { interior.root.isEnabled = true }
    }

    private var isAtWindow: Bool { if case .window = applied?.interior?.view { true } else { false } }
    var isInside: Bool { applied?.interior?.view.isWalk ?? false }

    private func showWalk() {
        guard let interior, let walk else { return }
        let pose = walk.pose
        let direction = Vector(sin(pose.yaw) * cos(pose.pitch), sin(pose.pitch), cos(pose.yaw) * cos(pose.pitch))
        camera.look(from: interior.world(pose.position, height: Float(WalkMap.eyeHeight)), along: interior.worldDirection(direction))
        if pose != walkPose { walkPose = pose }
        if walk.isTouring != isTouring { isTouring = walk.isTouring }
    }

    private func showWindow() {
        guard let interior, let windowHeight else { return }
        let direction = Vector(sin(windowLook.x) * cos(windowLook.y), sin(windowLook.y), cos(windowLook.x) * cos(windowLook.y))
        let facade = interior.place.facade, outward = interior.worldDirection(Vector(0, 0, 0.2))
        camera.look(from: Vector(Float(facade.x), windowHeight.now, Float(facade.z)) + outward, along: interior.worldDirection(direction))
    }

    func advance(_ seconds: Double) {
        if !isShown, environment != nil {
            firstFrames += 1
            isShown = firstFrames > 12
        }
        #if DEBUG
        countFrame(seconds)
        #endif
        camera.advance(seconds)
        particles?.advance(seconds)
        if !reduceMotion {
            site?.advance(seconds)
            stages?.sway(site?.clock ?? 0)
            if !isInside { paint?.advance(seconds) }
        }
        defer {
            let place = camera.camera.transformMatrix(relativeTo: nil)
            // Only a close look has soft surroundings; from afar everything is sharp.
            let near = camera.isFirstPerson ? 0 : 1 - simd_smoothstep(38, 75, camera.pose.distance), focus = SIMD2(camera.pose.distance, near)
            effects.update { ($0.cameraToWorld, $0.focus) = (place, focus) }
        }
        if isInside, let walk, let interior {
            let step = min(seconds, 0.1)
            if !walk.isTouring, let turn = motion.turn(step) { walk.look(yaw: turn.x, pitch: turn.y) }
            walk.advance(step)
            interior.moveDoors(near: walk.pose.position, seconds: Float(step), isInstant: reduceMotion)
            if walk.pose != walkPose || walk.isTouring != isTouring { showWalk() }
        } else if isAtWindow, var height = windowHeight, height.now != height.goal {
            let left = height.goal - height.now
            height.now = abs(left) < 0.01 ? height.goal : height.now + left * Float(min(1, seconds * 5))
            windowHeight = height
            showWindow()
        }
    }

    #if DEBUG
    private func countFrame(_ seconds: Double) {
        frames = (frames.count + 1, frames.seconds + seconds)
        guard frames.seconds >= 1 else { return }
        frameRate = Int((Double(frames.count) / frames.seconds).rounded())
        frames = (0, 0)
    }
    #endif

    // Radians. Inside, the finger drags the picture; outside, it turns the house.
    func drag(x: Float, y: Float) {
        if isInside {
            walk?.look(yaw: x * 0.7, pitch: y * 0.7)
            showWalk()
        } else if isAtWindow {
            windowLook = SIMD2(min(max(windowLook.x + x * 0.7, -1.35), 1.35), min(max(windowLook.y + y * 0.7, -1.2), 0.8))
            showWindow()
        } else {
            camera.orbit(yaw: -x, pitch: y)
        }
    }

    func endDrag() { camera.release() }

    // Slow pass around the house.
    func startFlight() {
        guard let house, applied?.interior == nil, !reduceMotion else { return }
        camera.tour(around: CameraRig.framing(width: PlotArea(house: house.house).halfWidth * 2, height: Float(house.house.height)), duration: Motion.flightDuration)
    }

    func followMotion(_ isOn: Bool) { motion.run(isOn) }

    func setStick(_ value: SIMD2<Float>) { walk?.stick = value }

    func toggleTour() {
        guard let walk else { return }
        if walk.isTouring { walk.stopTour() } else { walk.startTour() }
        showWalk()
    }

    // Plan point of the floor under a finger.
    func floorPoint(at point: CGPoint, in size: CGSize) -> Point? {
        let ray = camera.ray(through: point, in: size)
        return interior?.floorPoint(from: ray.origin, along: ray.direction)
    }

    func walk(to point: Point) { walk?.go(to: point, isInstant: reduceMotion) }

    // The flat under a finger; both sizes are in points.
    func unit(at point: CGPoint, in size: CGSize) -> Int? {
        guard let house else { return nil }
        let ray = camera.ray(through: point, in: size)
        return UnitWindows(house: house.house).unit(from: ray.origin, along: ray.direction)?.number
    }

    // Outlives the view update that asked for it. Only the latest wish is painted, the slider asks many times a second.
    private func showSky(_ input: SceneInput) {
        let sun = SkyModel.sunDirection(input.sun, isEvening: input.light.isEvening)
        let key = "\(Int((sun.x * 45).rounded())) \(Int((sun.y * 60).rounded())) \(Int((sun.z * 45).rounded())) \(input.light.weather)"
        skyKey = key
        if let known = skies[key] {
            if let city = mirrors[key] { mirror.components.set(ImageBasedLightComponent(source: .single(city), intensityExponent: 0)) }
            return environment = known
        }
        guard !isPainting else { return }
        isPainting = true
        Task {
            let isCloudy = input.light.weather == .rain
            if let made = try? await SkyModel.environment(sun: sun, isCloudy: isCloudy) {
                if skies.count > 16 { (skies, mirrors) = ([:], [:]) }
                skies[key] = made
                environment = made
                if let applied { updateEffects(applied) }
            }
            // The scene is already on screen, reflections follow.
            if skyKey == key, let city = try? await SkyModel.environment(sun: sun, isCloudy: isCloudy, hasCity: true) {
                mirrors[key] = city
                mirror.components.set(ImageBasedLightComponent(source: .single(city), intensityExponent: 0))
            }
            isPainting = false
            if skyKey != key, let applied { showSky(applied) }
        }
    }

    private func litUnits(_ input: SceneInput) -> Set<Int> {
        guard let house, input.light.isEvening, input.progress[.handover] == 1 else { return [] }
        switch input.light.windows {
        case .off: return []
        case .all: return Set(house.house.units.map(\.number))
        case .selected: return Set([input.selected].compactMap(\.self))
        case .random: return input.sold.filter { ($0 * 7_919 + 13) % 10 < 8 }
        }
    }

    private func rebuildIfNeeded(_ input: SceneInput, previous: SceneInput?) throws {
        guard previous?.config != input.config || house == nil else { return }
        let model = House(config: input.config)
        let isSameShape = house?.house.parts == model.parts && previous?.config.typeID == input.config.typeID
        let area = PlotArea(house: model)
        let assembly = try HouseAssembly(house: model, materials: materials)
        house?.root.removeFromParent()
        root.addChild(assembly.root)
        assembly.mirrors(mirror)
        house = assembly
        paint?.root.removeFromParent()
        let sheet = FacadePaint(house: model, materials: materials)
        root.addChild(sheet.root)
        paint = sheet
        guard !isSameShape else { return }

        for old in [site?.root, stages?.root, lights?.root, particles?.root] { old?.removeFromParent() }
        let surroundings = try SiteEnvironment(house: model, area: area, materials: materials)
        let work = try ConstructionStages(house: model, area: area, materials: materials)
        let lamps = try EveningLights(house: model, area: area, materials: materials)
        let air = try SceneParticles(area: area)
        for new in [surroundings.root, work.root, lamps.root, air.root] { root.addChild(new) }
        (site, stages, lights, particles) = (surroundings, work, lamps, air)
    }

    // The first clear line to the flat; in an inner corner the camera has to look from above.
    private func closeUp(of centre: Vector, facing yaw: Float, house: House) -> CameraPose {
        var best = CameraPose(target: centre, yaw: yaw, pitch: 1, distance: 8)
        for pitch in [Float(0.1), 0.6, 0.95] {
            for turn in [Float(0.3), -0.3, 0.7, -0.7] {
                let direction = Vector(sin(yaw + turn) * cos(pitch), sin(pitch), cos(yaw + turn) * cos(pitch))
                let blocked = stride(from: Float(3), through: 49, by: 1).first { Self.isInside(centre + direction * $0, house: house) }
                let distance = blocked.map { $0 - 3 } ?? 46
                guard distance > best.distance else { continue }
                best = CameraPose(target: centre - Vector(0, distance * 0.04, 0), yaw: yaw + turn, pitch: pitch, distance: distance)
            }
            if best.distance >= 40 { break }
        }
        return best
    }

    private static func isInside(_ point: Vector, house: House) -> Bool {
        house.parts.contains { part in
            guard point.y < Float(part.topFloor) * FacadeModule.height + 2, point.y > Float(part.baseFloor) * FacadeModule.height - 2 else { return false }
            let place = HouseAssembly.transform(part, floor: 0).matrix.inverse * SIMD4(point.x, 0, point.z, 1)
            return abs(place.x) < Float(part.width) / 2 + 1 && abs(place.z) < Float(part.depth) / 2 + 1
        }
    }

    private func moveCamera(_ input: SceneInput, previous: SceneInput?) {
        guard let house else { return }
        let isNewHouse = previous?.config.typeID != input.config.typeID
        guard isNewHouse || previous?.focus != input.focus else { return }
        let area = PlotArea(house: house.house), height = Float(house.house.height)
        let base = CameraRig.framing(width: area.halfWidth * 2, height: height)
        camera.limits = (max(area.halfWidth * 2, height) * 0.25 + 12)...(base.distance * 1.7)
        var pose = base
        switch input.focus {
        case .house: break
        case .construction: (pose.yaw, pose.pitch) = (CameraRig.openingYaw, base.pitch + 0.14)
        case .sales: pose.distance = base.distance * 0.86
        case .unit(let number):
            guard let unit = house.house.units.first(where: { $0.number == number }) else { break }
            let panes = UnitWindows(house: house.house).panes(of: unit)
            guard let first = panes.first else { break }
            let centre = panes.reduce(Vector.zero) {
                $0 + $1.face.point(($1.u.lowerBound + $1.u.upperBound) / 2, FacadeModule.height / 2)
            } / Float(panes.count)
            let built = input.progress.frameLevel(maxFloors: house.house.maxFloors)
            guard Double(unit.floor) <= built else {
                pose.distance = base.distance * 0.86
                break
            }
            let yaw = atan2(first.face.normal.x, first.face.normal.z)
            pose = closeUp(of: centre, facing: yaw, house: house.house)
        }
        #if DEBUG
        // -camera "yaw,pitch,distance,x,y,z" repeats the same shot for screenshots.
        let numbers = (UserDefaults.standard.string(forKey: "camera") ?? "").split(separator: ",").compactMap { Float($0) }
        if numbers.count == 6 {
            return camera.set(CameraPose(
                target: Vector(numbers[3], numbers[4], numbers[5]), yaw: numbers[0], pitch: numbers[1], distance: numbers[2]
            ))
        }
        #endif
        camera.isGliding = !reduceMotion
        camera.home = pose
        guard previous == nil, !reduceMotion else { return camera.fly(to: pose, duration: reduceMotion ? 0 : Motion.sceneDuration) }
        // The first look starts further away and higher.
        var start = pose
        (start.yaw, start.pitch, start.distance) = (pose.yaw - 0.35, pose.pitch + 0.22, pose.distance * 1.35)
        camera.set(start)
        camera.fly(to: pose, duration: Motion.openingDuration)
    }

    private func shadowReach(_ house: House) -> Float {
        max(PlotArea(house: house).halfWidth * 2, Float(house.height)) * 0.9 + 60
    }
}
