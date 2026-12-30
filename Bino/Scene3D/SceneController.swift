import BinoCore
import Observation
import RealityKit
import UIKit

@MainActor
@Observable
final class SceneController {
    private(set) var environment: EnvironmentResource?
    private(set) var glows = false

    @ObservationIgnored let root = Entity()
    @ObservationIgnored let camera = CameraRig()
    @ObservationIgnored var reduceMotion = false
    @ObservationIgnored var statusColors = SceneStatusColors()

    @ObservationIgnored private let materials = SceneMaterials()
    @ObservationIgnored private let sunLight = SunLight()
    @ObservationIgnored private var isReady = false
    @ObservationIgnored private var house: HouseAssembly?
    @ObservationIgnored private var site: SiteEnvironment?
    @ObservationIgnored private var stages: ConstructionStages?
    @ObservationIgnored private var paint: FacadePaint?
    @ObservationIgnored private var lights: EveningLights?
    @ObservationIgnored private var skies: [String: EnvironmentResource] = [:]
    @ObservationIgnored private var skyKey = ""
    @ObservationIgnored private var applied: SceneInput?
    @ObservationIgnored private var pending: SceneInput?

    init() {
        root.addChild(camera.camera)
        root.addChild(sunLight.root)
    }

    func prepare() async {
        guard !isReady else { return }
        await materials.load()
        isReady = true
        if let pending { apply(pending) }
    }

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
            try stages.update(progress, treeAge: input.treeAge, isEvening: evening)
            try paint.update(board: input.board, selected: input.selected, lit: litUnits(input), built: input.progress.frameLevel(maxFloors: house.house.maxFloors), theme: statusColors)
            lights?.update(input.light, isFinished: progress[.handover] == 1)
            site?.update(isEvening: evening, isEconomy: input.isEconomy)
            moveCamera(input, previous: previous)
            if previous?.sun != input.sun || previous?.config != input.config || previous?.light.isEvening != evening {
                sunLight.update(input.sun, reach: shadowReach(house.house), isEvening: evening)
                showSky(input)
            }
            glows = evening && !input.isEconomy && environment != nil
        } catch {
            assertionFailure("Scene update failed: \(error)")
        }
    }

    // The flat under a finger; both sizes are in points.
    func unit(at point: CGPoint, in size: CGSize) -> Int? {
        guard let house else { return nil }
        let ray = camera.ray(through: point, in: size)
        return UnitWindows(house: house.house).unit(from: ray.origin, along: ray.direction)?.number
    }

    // Outlives the view update that asked for it, the simulation changes the input many times a second.
    private func showSky(_ input: SceneInput) {
        let evening = input.light.isEvening
        let key = evening ? "evening" : "\(Int(input.sun.azimuth.rounded()))-\(Int(input.sun.elevation.rounded()))"
        skyKey = key
        if let known = skies[key] { return environment = known }
        Task {
            guard let made = try? await SkyModel.environment(isEvening: evening, sun: input.sun) else { return }
            if skies.count > 16 { skies.removeAll() }
            skies[key] = made
            guard skyKey == key else { return }
            environment = made
            glows = evening && applied?.isEconomy == false
        }
    }

    private func litUnits(_ input: SceneInput) -> Set<Int> {
        guard let house, input.light.isEvening, input.progress[.handover] == 1 else { return [] }
        switch input.light.windows {
        case .off: return []
        case .all: return Set(house.house.units.map(\.number))
        case .selected: return Set([input.selected].compactMap(\.self))
        case .random: return input.sold.filter { ($0 * 7_919 + 13) % 10 < 6 }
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
        house = assembly
        paint?.root.removeFromParent()
        let sheet = FacadePaint(house: model)
        root.addChild(sheet.root)
        paint = sheet
        guard !isSameShape else { return }

        for old in [site?.root, stages?.root, lights?.root] { old?.removeFromParent() }
        let surroundings = try SiteEnvironment(house: model, area: area, materials: materials)
        let work = try ConstructionStages(house: model, area: area, materials: materials)
        let lamps = EveningLights(house: model, area: area)
        for new in [surroundings.root, work.root, lamps.root] { root.addChild(new) }
        (site, stages, lights) = (surroundings, work, lamps)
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
            let distance: Float = 31
            pose = CameraPose(
                target: centre - Vector(0, distance * 0.13, 0), yaw: atan2(first.face.normal.x, first.face.normal.z) + 0.3,
                pitch: 0.1, distance: distance
            )
        }
        camera.fly(to: pose, duration: previous == nil || reduceMotion ? 0 : Motion.sceneDuration)
    }

    private func shadowReach(_ house: House) -> Float {
        max(PlotArea(house: house).halfWidth * 2, Float(house.height)) * 0.9 + 60
    }
}
