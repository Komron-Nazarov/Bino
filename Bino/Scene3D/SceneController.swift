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
    private(set) var renderScale = 1.0
    @ObservationIgnored private var sharpness = Sharpness()
    private(set) var isShown = false
    // The first frames come without sky and effects, so they stay covered.
    @ObservationIgnored private var firstFrames = 0
    #if DEBUG
    private(set) var frameRate = 0
    @ObservationIgnored private var bench = SceneBench()
    @ObservationIgnored private var frames = (count: 0, seconds: 0.0)
    #endif
    private(set) var walkPose = WalkPose()
    private(set) var walkRoom: Int?
    // The camera round the model without a ceiling; the names of the rooms follow it.
    private(set) var modelPose: CameraPose?
    private(set) var isTouring = false
    // The camera while the southern neighbour is only an outline.
    private(set) var southPose: CameraPose?
    private(set) var isWalking = false
    // Soft cover for the moment when the camera passes the glass.
    private(set) var isCrossing = false
    @ObservationIgnored private var entering: (input: SceneInput, elapsed: Double)?
    @ObservationIgnored private var arrived: Double?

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
    // Sky light for the city seen through a window: eyes adapted to a room see the street brighter.
    @ObservationIgnored private let street = Entity()
    @ObservationIgnored private var mirrors: [String: EnvironmentResource] = [:]
    @ObservationIgnored private var isStreetLit = false
    @ObservationIgnored private var streetSky: EnvironmentResource?
    @ObservationIgnored private var skyKey = ""
    @ObservationIgnored private var isPainting = false
    @ObservationIgnored private var isBuilding = false
    @ObservationIgnored private var built: ProjectConfig?
    @ObservationIgnored private var applied: SceneInput?
    @ObservationIgnored private var pending: SceneInput?

    init() {
        root.addChild(camera.camera)
        root.addChild(sunLight.root)
        root.addChild(mirror)
        root.addChild(stand)
        root.addChild(street)
    }

    func prepare() async {
        guard !isReady else { return }
        await materials.load()
        roomLight = try? await SkyModel.roomLight()
        var disc = MeshWriter()
        disc.card(centre: .zero, right: Vector(160, 0, 0), up: Vector(0, 0, -160), normal: Vector(0, 1, 0))
        if let mesh = try? disc.mesh() {
            for isEvening in [false, true] {
                let plate = ModelEntity(mesh: mesh, materials: [NightPainter.stand(isEvening: isEvening)])
                plate.components.set(DynamicLightShadowComponent(castsShadow: false))
                stand.addChild(plate)
            }
        }
        isReady = true
        if let pending { apply(pending) }
    }

    // Some graphics chips or screen formats may not fit the effect.
    func turnEffectsOff() { (canShowEffects, showsEffects) = (false, false) }

    func apply(_ input: SceneInput) {
        pending = input
        guard isReady, input != applied else { return }
        if entering != nil {
            guard input.interior == nil else {
                entering?.input = input
                return
            }
            (entering, isCrossing) = (nil, false)
        }
        if startEntering(input) { return }
        present(input)
    }

    // Another house is built in short steps while the old one stays on the screen.
    private func present(_ input: SceneInput) {
        guard !isBuilding else { return }
        guard needsHouse(input) else { return show(input) }
        isBuilding = true
        Task {
            do {
                try await build(input.config)
            } catch {
                failed(error)
            }
            isBuilding = false
            show(input)
            if let pending, pending != input { apply(pending) }
        }
    }

    private func failed(_ error: any Error) {
        Logger().error("Scene update failed: \(error)")
        assertionFailure("Scene update failed: \(error)")
    }

    // From outside the camera flies up to the window of the flat and goes in through the glass.
    private func startEntering(_ input: SceneInput) -> Bool {
        guard let previous = applied, previous.interior == nil, previous.config == input.config, !reduceMotion, let inside = input.interior, inside.view.isWalk,
              let house, let window = window(of: inside.unit, house.house), input.progress[.handover] == 1 else { return false }
        entering = (input, 0)
        camera.fly(to: CameraPose(target: window.centre, yaw: window.yaw, pitch: 0.02, distance: 2.6), duration: Motion.entryDuration)
        return true
    }

    private func finishEntering() {
        guard let input = entering?.input else { return }
        entering = nil
        present(input)
        walk?.enter(isInstant: reduceMotion)
        if walk != nil { showWalk() }
        arrived = 0
    }

    private func window(of number: Int, _ house: House) -> (centre: Vector, yaw: Float)? {
        guard let unit = house.space(number) else { return nil }
        let panes = UnitWindows(house: house).panes(of: unit)
        // Corner flats of a glass house are entered through the main side.
        let main = UnitPlace(unit, in: house).map { Float($0.rotation) * .pi / 180 } ?? 0, front = Vector(sin(main), 0, cos(main))
        guard let pane = house.type.isGlass ? panes.max(by: { dot($0.face.normal, front) < dot($1.face.normal, front) }) : panes.first else { return nil }
        return (pane.face.point((pane.u.lowerBound + pane.u.upperBound) / 2, FacadeModule.height / 2), atan2(pane.face.normal.x, pane.face.normal.z))
    }

    private func show(_ input: SceneInput) {
        let previous = applied
        applied = input
        do {
            moveWalls(input)
            guard let house, let stages, let paint else { return }
            if previous?.graphics != input.graphics { sharpness.reset() }
            let progress = input.progress, evening = input.light.isEvening
            try house.update(progress)
            house.light(isEvening: evening, weather: input.graphics.contains(.weather) ? input.light.weather : .clear)
            try stages.update(progress, treeAge: input.treeAge)
            try paint.update(board: input.board, selected: input.selected, lit: litUnits(input), built: input.progress.frameLevel(maxFloors: house.house.maxFloors), detailed: house.detailed, theme: statusColors)
            lights?.update(input.light, isFinished: progress[.handover] == 1)
            particles?.update(input, frameLevel: Float(progress.frameLevel(maxFloors: house.house.maxFloors)), isCalm: reduceMotion)
            site?.update(isEvening: evening, showsDistrict: input.graphics.contains(.district))
            try applyInterior(input, previous: previous)
            if input.interior == nil { moveCamera(input, previous: previous) }
            let isMoved = previous?.interior?.unit != input.interior?.unit || previous?.interior?.level != input.interior?.level
            let isModel = input.interior?.view == .plan
            if isMoved || isModel != (previous?.interior?.view == .plan) || previous?.sun != input.sun || previous?.config != input.config || previous?.light.isEvening != evening || previous?.light.weather != input.light.weather {
                sunLight.update(
                    input.sun, reach: interior == nil ? shadowReach(house.house) : Self.indoorReach, isEvening: evening,
                    weather: input.light.weather, target: interior?.centre ?? .zero
                )
                showSky(input)
            }
            updateEffects(input)
        } catch {
            failed(error)
        }
    }

    private func updateEffects(_ input: SceneInput) {
        if isWalking != isInside { isWalking = isInside }
        showsEffects = canShowEffects && environment != nil
        let direction = SunLight.direction(input.sun), weather = input.light.weather, isEvening = input.light.isEvening
        let sky = isEvening ? SceneColors.duskSky : SceneColors.skyTop
        let shown = sky.channels, isInside = input.interior.map { $0.view != .plan } ?? false, isModel = input.interior?.view == .plan
        let sun = isEvening ? 0 : weather.sun * min(max(Float(input.sun.elevation) / 10, 0), 1)
        let roads = site?.roads ?? SIMD4(repeating: 1e6)
        let air = SkyModel.air(sun: SkyModel.sunDirection(input.sun, isEvening: isEvening), weather: weather, isInside: isInside || isModel)
        let falling: Float = !reduceMotion && input.graphics.contains(.particles) ? (input.graphics.contains(.denseParticles) ? 1 : 0.6) : 0
        let hasWeather = input.graphics.contains(.weather) && !isModel
        var pane = SIMD4<Float>()
        if hasWeather, isInside, weather == .rain, let interior {
            // The wall with the windows: drops stay on its glass while the visitor walks.
            let out = interior.worldDirection(Vector(0, 0, 1)), place = interior.place.facade
            pane = SIMD4(out.x, out.z, out.x * Float(place.x) + out.z * Float(place.z), 1)
        }
        let glass = pane
        effects.update {
            ($0.haze, $0.sunHaze) = air
            $0.roads = roads
            $0.features = input.graphics
            $0.sun = SIMD4(direction, sun)
            $0.sky = shown
            $0.wetness = weather == .rain ? 1 : 0
            $0.rain = weather == .rain ? falling : 0
            $0.snow = hasWeather && weather == .snow ? SIMD2(1, falling) : .zero
            $0.pane = glass
            $0.isInside = isInside
            $0.isEvening = isEvening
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
        for (index, plate) in stand.children.enumerated() { plate.isEnabled = (index == 1) == input.light.isEvening }
        camera.lowestPitch = isModel ? 0.6 : 0.06
        // Houses that step aside are no obstacle for the camera.
        camera.obstacles = isModel || input.neighbours != .all ? [] : site?.obstacles ?? []
        guard let room = input.interior, let unit = house.house.space(room.unit),
              let place = UnitPlace(unit, in: house.house) else {
            interior?.root.removeFromParent()
            (interior, walk, isTouring) = (nil, nil, false)
            lightStreet(isInside: false)
            return camera.leaveFirstPerson()
        }
        let isSameFlat = interior != nil && previous?.interior?.unit == room.unit && previous?.config.building == input.config.building
        if isSameFlat {
            interior?.place = place
        } else {
            interior?.root.removeFromParent()
            let assembly = InteriorAssembly(place: place, materials: materials, sky: roomLight)
            root.addChild(assembly.root)
            (interior, walk) = (assembly, nil)
        }
        lightStreet(isInside: true)
        guard let interior else { return }
        let items = room.plan.levels[min(room.level, room.plan.levels.count - 1)].items
        try interior.update(room, isEvening: input.light.isEvening, daylight: simd_smoothstep(0, 22, Float(input.sun.elevation)), hasMirrors: input.graphics.contains(.mirrors))
        if walk == nil || previous?.interior?.level != room.level {
            walk = WalkController(interior.graph, items: items)
            #if DEBUG
            // -room N opens a room by its place in the row.
            walk?.visit(UserDefaults.standard.integer(forKey: "room"), isInstant: true)
            #endif
        } else if previous?.interior?.plan != room.plan {
            walk?.replace(interior.graph, items: items)
        }
        switch room.view {
        case .walk: showWalk()
        case .finish(let part):
            if previous?.interior?.view != room.view { walk?.show(part, isInstant: reduceMotion || previous?.interior == nil) }
            showWalk()
        case .plan:
            let isNew = previous?.interior?.view != .plan || previous?.interior?.unit != room.unit
            camera.leaveFirstPerson()
            guard isNew else { break }
            let width = Float(interior.bounds.max.x - interior.bounds.min.x), depth = Float(interior.bounds.max.z - interior.bounds.min.z)
            let distance = max(width * 4.15, (depth + 2) * 3.4)
            camera.limits = (distance * 0.35)...(distance * 2)
            let target = interior.centre + interior.worldDirection(Vector(0, 0, distance * 0.03))
            camera.set(CameraPose(target: target, yaw: Float(place.rotation) * .pi / 180, pitch: 1.12, distance: distance))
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

    private func lightStreet(isInside: Bool) {
        guard let site, let environment else { return }
        guard isInside != isStreetLit || streetSky !== environment else { return }
        if isInside { street.components.set(ImageBasedLightComponent(source: .single(environment), intensityExponent: applied?.light.isEvening == true ? 0.2 : applied?.light.weather == .clear ? 1.6 : 2.3)) }
        if isInside != isStreetLit { receive(site.root, isInside: isInside) }
        (isStreetLit, streetSky) = (isInside, environment)
    }

    private func receive(_ entity: Entity, isInside: Bool) {
        if entity.components.has(ModelComponent.self) {
            if isInside { entity.components.set(ImageBasedLightReceiverComponent(imageBasedLight: street)) } else { entity.components.remove(ImageBasedLightReceiverComponent.self) }
        }
        for child in entity.children { receive(child, isInside: isInside) }
    }

    private func keepPace(_ seconds: Double) {
        guard isShown, !isBuilding, let applied else { return }
        #if targetEnvironment(simulator)
        let scale = UserDefaults.standard.object(forKey: "scale") as? String ?? "1"
        if let forced = Double(scale), forced != renderScale { renderScale = forced }
        #else
        sharpness.count(seconds, isInside: applied.interior != nil, goal: applied.graphics.contains(.fullResolution) ? 30 : 60)
        if sharpness.scale != renderScale { renderScale = sharpness.scale }
        #endif
    }

    private func keepViewClear(_ seconds: Double) {
        guard let site, let applied else { return }
        let isOutside = applied.interior == nil
        site.clearView.update(eye: isOutside ? camera.camera.position : nil, mode: applied.neighbours, seconds: seconds, isInstant: reduceMotion)
        let pose = isOutside && site.clearView.isHidden(at: site.southern) ? camera.pose : nil
        if southPose != pose { southPose = pose }
    }

    func southPoint(in size: CGSize) -> CGPoint? {
        guard southPose != nil, let site else { return nil }
        return camera.screenPoint(site.southern, in: size)
    }

    private var isAtWindow: Bool { if case .window = applied?.interior?.view { true } else { false } }
    var isInside: Bool { applied?.interior?.view.isWalk ?? false }

    private func showWalk() {
        guard let interior, let walk else { return }
        let pose = walk.pose
        let direction = Vector(sin(pose.yaw) * cos(pose.pitch), sin(pose.pitch), cos(pose.yaw) * cos(pose.pitch))
        camera.look(from: interior.world(pose.position, height: Float(WalkMap.eyeHeight)), along: interior.worldDirection(direction), fieldOfView: pose.lens)
        if pose != walkPose { walkPose = pose }
        if walk.room != walkRoom { walkRoom = walk.room }
        if walk.isTouring != isTouring { isTouring = walk.isTouring }
    }

    private func showWindow() {
        guard let interior, let windowHeight else { return }
        let direction = Vector(sin(windowLook.x) * cos(windowLook.y), sin(windowLook.y), cos(windowLook.x) * cos(windowLook.y))
        let facade = interior.place.facade, outward = interior.worldDirection(Vector(0, 0, 0.2))
        camera.look(from: Vector(Float(facade.x), windowHeight.now, Float(facade.z)) + outward, along: interior.worldDirection(direction))
    }

    func advance(_ seconds: Double) {
        #if DEBUG
        let begin = ContinuousClock.now
        defer { bench?.count(seconds, work: (ContinuousClock.now - begin) / .milliseconds(1), self) }
        #endif
        if !isShown, environment != nil {
            firstFrames += 1
            isShown = firstFrames > 12
            #if DEBUG
            if isShown, UserDefaults.standard.bool(forKey: "load") { Task { await measureLoad() } }
            #endif
        }
        #if DEBUG
        countFrame(seconds)
        #endif
        keepPace(seconds)
        camera.advance(seconds)
        if var trip = entering {
            trip.elapsed += min(seconds, 0.1)
            entering = trip
            if !isCrossing, trip.elapsed > Motion.entryDuration - 0.35 { isCrossing = true }
            if trip.elapsed > Motion.entryDuration { finishEntering() }
        }
        if let waited = arrived {
            arrived = waited + min(seconds, 0.05)
            if waited > 0.12 { (arrived, isCrossing) = (nil, false) }
        }
        particles?.advance(seconds)
        showRooms()
        if !reduceMotion {
            site?.advance(seconds, eye: camera.camera.position)
            stages?.sway(site?.clock ?? 0)
            if !isInside { paint?.advance(seconds) }
        }
        let round = applied?.interior?.view == .plan ? camera.pose : nil
        if modelPose != round { modelPose = round }
        keepViewClear(seconds)
        defer {
            let place = camera.camera.transformMatrix(relativeTo: nil)
            // Only a close look has soft surroundings; from afar everything is sharp.
            let near = camera.isFirstPerson ? 0 : 1 - simd_smoothstep(38, 75, camera.pose.distance), focus = SIMD2(camera.pose.distance, near)
            effects.update { ($0.cameraToWorld, $0.focus) = (place, focus) }
        }
        #if DEBUG
        if isShown, bench != nil, applied?.interior == nil { camera.orbit(yaw: Float(seconds) * 0.25, pitch: 0) }
        if isShown, bench != nil, isInside, !isTouring { toggleTour() }
        #endif
        if isInside, let walk, let interior {
            let step = min(seconds, 0.1)
            if !walk.isTouring, let turn = motion.turn(step) { walk.look(yaw: turn.x, pitch: turn.y) }
            walk.advance(step)
            interior.watchMirrors(from: camera.camera.position)
            interior.moveDoors(seconds: Float(step), isInstant: reduceMotion, swing: walk.swing)
            if walk.pose != walkPose || walk.isTouring != isTouring { showWalk() }
        } else if isAtWindow, var height = windowHeight, height.now != height.goal {
            let left = height.goal - height.now
            height.now = abs(left) < 0.01 ? height.goal : height.now + left * Float(min(1, seconds * 5))
            windowHeight = height
            showWindow()
        }
    }

    #if DEBUG
    // -load YES goes through all houses by day and in the evening, or measures the open flat.
    private func measureLoad() async {
        guard let start = applied else { return }
        var lines = [SceneLoad.heading()]
        func measure(_ name: String, _ input: SceneInput) async {
            let start = ContinuousClock.now
            if needsHouse(input) { try? await build(input.config) }
            let whole = (ContinuousClock.now - start) / .milliseconds(1), build = SceneLoad.milliseconds { show(input) }
            camera.goHome()
            for _ in 0..<90 { advance(1 / 30) }
            let still = SceneLoad.milliseconds { for _ in 0..<120 { advance(1 / 60) } } / 120
            var worst = 0.0, sum = 0.0
            for _ in 0..<180 {
                let step = SceneLoad.milliseconds {
                    if isInside { walk?.look(yaw: 0.02, pitch: 0) } else { camera.orbit(yaw: 0.02, pitch: 0) }
                    advance(1 / 60)
                }
                (worst, sum) = (max(worst, step), sum + step)
            }
            try? await Task.sleep(for: .seconds(1.2))
            let eye = camera.camera.position(relativeTo: nil), view = camera.camera.transformMatrix(relativeTo: nil).inverse, half = camera.camera.camera.fieldOfViewInDegrees * .pi / 360
            let load = SceneLoad(of: root) { box in
                let radius = length(box.extents) / 2
                guard distance(box.center, eye) > radius else { return true }
                let p = view * SIMD4(box.center, 1), up = tan(half), side = up * camera.aspect
                return p.z < radius && abs(p.y) < -p.z * up + radius * sqrt(1 + up * up) && abs(p.x) < -p.z * side + radius * sqrt(1 + side * side)
            }
            if lines.count == 1 { try? load.heaviest.sorted { $0.triangles > $1.triangles }.prefix(60).map { "\($0.triangles)\t\($0.draws)\t\($0.name)" }.joined(separator: "\n").write(to: .documentsDirectory.appending(path: "heavy.tsv"), atomically: true, encoding: .utf8) }
            lines.append(load.line(name, build: build, whole: whole, still: still, turn: sum / 180, worst: worst))
        }
        if start.interior == nil {
            for type in Catalog.all + Catalog.glass {
                for isEvening in [false, true] {
                    var input = start
                    input.config = ProjectConfig(type: type)
                    input.light.isEvening = isEvening
                    input.selected = nil
                    await measure("\(type.id) \(isEvening ? "evening" : "day")", input)
                }
            }
        } else {
            await measure("flat", start)
        }
        try? lines.joined(separator: "\n").write(to: .documentsDirectory.appending(path: "load.tsv"), atomically: true, encoding: .utf8)
    }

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
    // The frame on the screen without panels; nil when the effects are off.
    func photo() async -> CGImage? {
        guard showsEffects, isShown else { return nil }
        let request = effects.photo
        return await withCheckedContinuation { next in
            request.ask { next.resume(returning: $0) }
            Task {
                try? await Task.sleep(for: Motion.photoLimit)
                request.take()?(nil)
            }
        }
    }

    func startFlight(duration: Double = Motion.flightDuration) {
        guard let house, applied?.interior == nil, !reduceMotion else { return }
        camera.tour(around: opening(house.house), duration: duration)
    }

    func followMotion(_ isOn: Bool) { motion.run(isOn) }

    func setStick(_ value: SIMD2<Float>) { walk?.stick = value }

    // Rooms as places in a row, for the arrows under the scene.
    var roomShapes: [PlanRoom] { walk?.rooms ?? [] }

    // Quick taps add up, even while the visitor is still on the way.
    func step(_ count: Int) {
        guard let walk, !walk.rooms.isEmpty else { return }
        let from = walk.target ?? walk.room ?? 0
        walk.stopTour()
        walk.visit((from + count + walk.rooms.count) % walk.rooms.count, isInstant: reduceMotion)
        showWalk()
    }

    // A point of the flat on the screen, in points; nil behind the camera.
    func screenPoint(_ point: Point, height: Double, in size: CGSize) -> CGPoint? {
        guard let interior else { return nil }
        return camera.screenPoint(interior.world(point, height: Float(height)), in: size)
    }

    enum Touched: Equatable { case floor(Point), part(FinishPart, Point?) }

    // What a finger points at inside the flat.
    func touched(at point: CGPoint, in size: CGSize) -> Touched? {
        guard isInside, let interior, let input = applied?.interior else { return nil }
        let ray = camera.ray(through: point, in: size)
        return interior.touched(from: ray.origin, along: ray.direction, items: input.plan.levels[min(input.level, input.plan.levels.count - 1)].items, ceiling: Float(input.ceiling))
    }

    func toggleTour() {
        guard let walk else { return }
        if walk.isTouring { walk.stopTour() } else { walk.startTour(isInstant: reduceMotion) }
        showWalk()
    }

    // Plan point of the floor under a finger.
    func floorPoint(at point: CGPoint, in size: CGSize) -> Point? {
        let ray = camera.ray(through: point, in: size)
        return interior?.floorPoint(from: ray.origin, along: ray.direction)
    }

    // From the model straight into a room.
    func enter(_ room: Int) { walk?.visit(room, isInstant: true) }

    func walk(to point: Point) { walk?.go(to: point, isInstant: reduceMotion) }

    // The flat under a finger; both sizes are in points.
    func unit(at point: CGPoint, in size: CGSize) -> Int? {
        guard !isBuilding, let house else { return nil }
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
            environment = known
            if isStreetLit { lightStreet(isInside: true) }
            return
        }
        guard !isPainting else { return }
        isPainting = true
        Task {
            let weather = input.light.weather
            if let made = try? await SkyModel.environment(sun: sun, weather: weather) {
                if skies.count > 16 { (skies, mirrors) = ([:], [:]) }
                skies[key] = made
                environment = made
                if isStreetLit { lightStreet(isInside: true) }
                if let applied { updateEffects(applied) }
            }
            // The scene is already on screen, reflections follow.
            if skyKey == key, let city = try? await SkyModel.environment(sun: sun, weather: weather, hasCity: true) {
                mirrors[key] = city
                mirror.components.set(ImageBasedLightComponent(source: .single(city), intensityExponent: 0))
            }
            isPainting = false
            if skyKey != key, let applied { showSky(applied) }
        }
    }

    // A glass tower gets its rooms floor by floor as the camera comes near.
    private func showRooms() {
        guard let house, let paint, let input = applied, input.interior == nil, house.detailed != nil else { return }
        let before = house.detailed
        try? house.update(eye: camera.camera.position)
        guard house.detailed != before else { return }
        try? paint.update(
            board: input.board, selected: input.selected, lit: litUnits(input), built: input.progress.frameLevel(maxFloors: house.house.maxFloors),
            detailed: house.detailed, theme: statusColors
        )
    }

    private func litUnits(_ input: SceneInput) -> Set<Int> {
        guard let house, input.light.isEvening, input.progress[.handover] == 1 else { return [] }
        switch input.light.windows {
        case .off: return []
        case .all: return Set(house.house.spaces.map(\.number))
        case .selected: return Set([input.selected].compactMap(\.self))
        case .random: return input.sold.filter { ($0 * 7_919 + 13) % 10 < 8 }
        }
    }

    private func needsHouse(_ input: SceneInput) -> Bool { built?.building != input.config.building }

    // Only the common walls moved: the windows change their owner, the building stays.
    private func moveWalls(_ input: SceneInput) {
        guard let house, let built, built != input.config, built.building == input.config.building else { return }
        self.built = input.config
        house.house = House(config: input.config)
        place(FacadePaint(house: house.house, materials: materials))
    }

    private func place(_ sheet: FacadePaint) {
        paint?.root.removeFromParent()
        root.addChild(sheet.root)
        paint = sheet
    }

    private func build(_ config: ProjectConfig) async throws {
        let model = House(config: config), area = PlotArea(house: model)
        let isSameShape = house?.house.parts == model.parts && built?.typeID == config.typeID
        let assembly = try await HouseAssembly(house: model, materials: materials)
        assembly.mirrors(mirror)
        guard !isSameShape else { return replace(assembly, config) }

        let surroundings = try await SiteEnvironment(house: model, area: area, materials: materials)
        for pane in surroundings.panes { pane.components.set(ImageBasedLightReceiverComponent(imageBasedLight: mirror)) }
        let work = try ConstructionStages(house: model, area: area, materials: materials)
        let lamps = try EveningLights(house: model, area: area, materials: materials)
        let air = try SceneParticles(area: area)
        for old in [site?.root, stages?.root, lights?.root, particles?.root] { old?.removeFromParent() }
        for new in [surroundings.root, work.root, lamps.root, air.root] { root.addChild(new) }
        (site, stages, lights, particles) = (surroundings, work, lamps, air)
        isStreetLit = false
        replace(assembly, config)
    }

    private func replace(_ assembly: HouseAssembly, _ config: ProjectConfig) {
        house?.root.removeFromParent()
        root.addChild(assembly.root)
        (house, built) = (assembly, config)
        place(FacadePaint(house: assembly.house, materials: materials))
    }

    // Turns and lifts the look at the house until no neighbour stands in front of it.
    private func unhidden(_ pose: CameraPose, house: House) -> CameraPose {
        let area = PlotArea(house: house), half = area.halfWidth * 0.8, height = Float(house.height)
        let marks = [Float(0.15), 0.5, 0.95].flatMap { y in [Float(-1), 0, 1].map { Vector($0 * half, y * height, 0) } }
        var best = pose, least = Float.infinity
        for lift in [Float(0), 0.1, 0.2, 0.32] {
            for turn in [Float(0), 0.2, -0.2, 0.4, -0.4, 0.65, -0.65] {
                var next = pose
                (next.yaw, next.pitch) = (pose.yaw + turn, pose.pitch + lift)
                let eye = next.target + Vector(sin(next.yaw) * cos(next.pitch), sin(next.pitch), cos(next.yaw) * cos(next.pitch)) * next.distance
                let hidden = marks.count { mark in
                    stride(from: Float(0.04), through: 0.96, by: 0.02).contains { camera.isBlocked(simd_mix(mark, eye, Vector(repeating: $0)), margin: 0) }
                }
                // The lift that keeps the camera out of roofs spoils the picture as well.
                let cost = Float(hidden) * 1.5 + (camera.isBlocked(eye, margin: 12) ? 4 : 0) + abs(turn) * 1.2 + lift * 3
                if cost < least { (least, best) = (cost, next) }
            }
        }
        return best
    }

    // The whole house between the top bar and the panel, as big as it fits.
    private func opening(_ house: House) -> CameraPose {
        camera.fieldOfView = house.height > 130 ? 56 : 38
        let corners = house.parts.flatMap { part in
            [part.baseFloor, part.topFloor].flatMap { floor in
                if part.shape == .rounded {
                    let place = HouseAssembly.transform(part, floor: floor), rise = floor == house.maxFloors ? RoofModule.glassCrown : 0
                    return FacadeModule.outline(of: HouseAssembly.outline(part), y: 0).map { place.rotation.act($0 * place.scale) + place.translation + Vector(0, rise, 0) }
                }
                let place = HouseAssembly.transform(part, floor: 0)
                return FacadeModule.outline(of: HouseAssembly.outline(part), y: 0).map { place.rotation.act($0) + HouseAssembly.shift(part, floor: max(floor - 1, 0)) + Vector(0, Float(floor) * FacadeModule.height + (floor == part.topFloor && part.shape == .octagon ? RoofModule.crown : 0), 0) }
            }
        }
        // A small house keeps some garden around it.
        var pose = camera.fitted(CameraRig.framing(width: PlotArea(house: house).halfWidth * 2, height: Float(house.height)), to: corners)
        pose.distance = max(pose.distance, 78)
        return pose
    }

    private func moveCamera(_ input: SceneInput, previous: SceneInput?) {
        guard let house else { return }
        let isNewHouse = previous?.config.typeID != input.config.typeID
        guard isNewHouse || previous?.focus != input.focus || previous?.interior != nil else { return }
        let area = PlotArea(house: house.house), height = Float(house.house.height)
        let base = opening(house.house)
        camera.limits = (max(area.halfWidth * 2, height) * 0.25 + 12)...(base.distance * 1.7)
        var pose = base
        switch input.focus {
        case .house: break
        case .construction: (pose.yaw, pose.pitch) = (CameraRig.openingYaw, base.pitch + 0.14)
        case .sales: pose.distance = base.distance * 0.86
        case .unit(let number):
            guard let unit = house.house.space(number) else { break }
            guard Double(unit.floor) <= input.progress.frameLevel(maxFloors: house.house.maxFloors) else {
                pose.distance = base.distance * 0.86
                break
            }
            if let near = FlatCamera(house: house.house, camera: camera).pose(of: unit) { pose = near }
        }
        if case .unit = input.focus {} else if input.neighbours == .all { pose = unhidden(pose, house: house.house) }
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

extension ProjectConfig {
    var building: ProjectConfig {
        var copy = self
        copy.borders = nil
        return copy
    }
}
