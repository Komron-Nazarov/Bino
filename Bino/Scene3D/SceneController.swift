import BinoCore
import Observation
import RealityKit
import UIKit

struct SceneInput: Equatable {
    var config: ProjectConfig
    var frameLevel: Double
    var facadeLevel: Double
    var roof: Double
    var sun: SunPosition
}

@MainActor
@Observable
final class SceneController {
    private(set) var isReady = false
    private(set) var environment: EnvironmentResource?

    @ObservationIgnored let root = Entity()
    @ObservationIgnored let camera = CameraRig()
    @ObservationIgnored private let materials = SceneMaterials()
    @ObservationIgnored private let sunLight = SunLight()
    @ObservationIgnored private var house: HouseAssembly?
    @ObservationIgnored private var site: SiteEnvironment?
    @ObservationIgnored private var shadowReach: Float = 120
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
        if let pending { await apply(pending) }
    }

    func apply(_ input: SceneInput) async {
        pending = input
        guard isReady, input != applied else { return }
        let previous = applied
        applied = input
        do {
            if previous?.config != input.config { try rebuild(input.config, keepsCamera: previous?.config.typeID == input.config.typeID) }
            try house?.update(frameLevel: input.frameLevel, facadeLevel: input.facadeLevel, roof: input.roof)
            if previous?.sun != input.sun || previous?.config != input.config {
                sunLight.update(input.sun, reach: shadowReach)
                environment = try await SkyModel.environment(isEvening: input.sun.elevation <= 0, sun: input.sun)
            }
        } catch {
            assertionFailure("Scene update failed: \(error)")
        }
    }

    private func rebuild(_ config: ProjectConfig, keepsCamera: Bool) throws {
        let model = House(config: config)
        house?.root.removeFromParent()
        site?.root.removeFromParent()
        let assembly = try HouseAssembly(house: model, materials: materials)
        let surroundings = try SiteEnvironment(house: model, materials: materials)
        root.addChild(surroundings.root)
        root.addChild(assembly.root)
        house = assembly
        site = surroundings
        shadowReach = max(Self.width(of: model), Float(model.height)) * 0.9 + 60
        guard !keepsCamera else { return }
        camera.frame(width: Self.width(of: model), height: Float(model.height))
    }

    private static func width(of house: House) -> Float {
        Float(house.parts.map { abs($0.x) + max($0.width, $0.depth) / 2 }.max() ?? 20) * 2
    }
}
