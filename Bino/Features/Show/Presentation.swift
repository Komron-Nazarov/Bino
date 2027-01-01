import BinoCore
import Observation
import SwiftUI

// The whole house in under a minute: day, construction, evening, a flat and the view from its window.
@MainActor
@Observable
final class Presentation {
    enum Step: CaseIterable {
        case day, construction, evening, flat, view

        var seconds: Double {
            switch self {
            case .day, .construction, .evening: 11
            case .flat: 14
            case .view: 7
            }
        }
    }

    private(set) var step: Step?
    private(set) var progress = 0.0

    @ObservationIgnored private var run: Task<Void, Never>?
    @ObservationIgnored private var before: Before?
    @ObservationIgnored private var isSkipping = false

    private struct Before { let mode: AppMode, light: LightOptions, position: Double, unit: Int?, tab: ApartmentTab, scope: PlanScope, minutes: Double }

    var isOn: Bool { step != nil }

    func start(_ model: MainViewModel, _ apartment: ApartmentViewModel, _ scene: SceneController, reduceMotion: Bool) {
        guard run == nil else { return }
        before = Before(
            mode: model.mode, light: model.light, position: model.position, unit: model.selectedNumber, tab: apartment.tab,
            scope: apartment.scope, minutes: apartment.sunMinutes
        )
        apartment.finishEditing()
        UIApplication.shared.isIdleTimerDisabled = true
        run = Task { [weak self] in
            for step in Step.allCases {
                guard let self, !Task.isCancelled else { return }
                self.open(step, model, apartment, scene)
                await self.play(step, model, scene, reduceMotion: reduceMotion)
            }
            self?.stop(model, apartment)
        }
    }

    func skip() { isSkipping = true }

    func stop(_ model: MainViewModel, _ apartment: ApartmentViewModel) {
        run?.cancel()
        run = nil
        UIApplication.shared.isIdleTimerDisabled = false
        guard let before else { return }
        self.before = nil
        model.light = before.light
        model.present(position: before.position)
        model.selectedNumber = before.unit
        (apartment.scope, apartment.tab, apartment.sunMinutes) = (before.scope, before.tab, before.minutes)
        model.mode = before.mode
        (step, progress) = (nil, 0)
    }

    private func open(_ step: Step, _ model: MainViewModel, _ apartment: ApartmentViewModel, _ scene: SceneController) {
        (self.step, progress, isSkipping) = (step, 0, false)
        let end = Double(model.plan.schedule.handoverMonth)
        switch step {
        case .day:
            model.light = LightOptions()
            model.present(position: end)
            model.mode = .project
        case .construction:
            model.present(position: 0)
            model.mode = .construction
        case .evening:
            model.present(position: end)
            model.light.isEvening = true
            model.mode = .project
        case .flat:
            model.light.isEvening = false
            if model.selectedNumber == nil { model.selectFirstFree() }
            (apartment.sunMinutes, apartment.scope, apartment.tab) = (LightOptions().minutes, .flat, .walk)
            model.mode = .apartment
        case .view:
            apartment.viewFloor = model.selectedUnit?.unit.floor ?? 1
            apartment.tab = .view
        }
    }

    private func play(_ step: Step, _ model: MainViewModel, _ scene: SceneController, reduceMotion: Bool) async {
        let clock = ContinuousClock(), start = clock.now, end = Double(model.plan.schedule.handoverMonth)
        var hasMoved = false
        while !Task.isCancelled, !isSkipping {
            let passed = (clock.now - start) / .seconds(1)
            progress = min(passed / step.seconds, 1)
            if progress >= 1 { return }
            switch step {
            case .day, .evening:
                // The camera first settles on the house.
                if !hasMoved, passed > Motion.sceneDuration {
                    hasMoved = true
                    scene.startFlight(duration: step.seconds - Motion.sceneDuration)
                }
            case .construction: model.present(position: end * (reduceMotion ? (progress * 5).rounded(.down) / 4 : min(progress * 1.1, 1)))
            case .flat:
                // Half of the time in the main room, then a walk to the next one.
                if !hasMoved, passed > step.seconds / 2, scene.isWalking {
                    hasMoved = true
                    scene.step(1)
                }
            case .view: break
            }
            try? await Task.sleep(for: Motion.simulationFrame)
        }
    }
}

// Big words over the clean picture. A tap goes on, the cross ends the show.
struct PresentationView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let show: Presentation
    let model: MainViewModel
    let apartment: ApartmentViewModel

    var body: some View {
        if let step = show.step {
            VStack(alignment: .leading, spacing: Metrics.Space.m) {
                HStack(spacing: Metrics.Space.s) {
                    ForEach(Presentation.Step.allCases, id: \.self) { item in
                        Capsule()
                            .fill(SceneTheme.caption.opacity(Metrics.dimmed))
                            .overlay(alignment: .leading) {
                                GeometryReader { frame in Capsule().fill(SceneTheme.caption).frame(width: frame.size.width * share(item, now: step)) }
                            }
                            .frame(height: Metrics.progressLine)
                    }
                    .accessibilityHidden(true)
                    IconButton(symbol: Symbols.close, title: Strings.Show.stop) { show.stop(model, apartment) }
                }
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: Metrics.Space.s) {
                    Text(title(step)).font(Typography.display)
                    Text(detail(step)).font(Typography.number).contentTransition(.numericText())
                    Text(Strings.demoData).font(Typography.caption).opacity(Metrics.furnitureOpacity)
                }
                .id(step)
                .transition(.opacity)
                .foregroundStyle(SceneTheme.caption)
                .shadow(color: SceneTheme.captionShadow, radius: Metrics.Space.s)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            .padding(Metrics.Space.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                LinearGradient(colors: [.clear, .black.opacity(Metrics.roomTint)], startPoint: .center, endPoint: .bottom).ignoresSafeArea()
            }
            .contentShape(Rectangle())
            .onTapGesture { show.skip() }
            .accessibilityAction(named: Strings.Show.next) { show.skip() }
            .animation(Motion.interface(reduceMotion: reduceMotion), value: step)
            .dynamicTypeSize(...Typography.barLimit)
        }
    }

    private func share(_ item: Presentation.Step, now: Presentation.Step) -> Double {
        let all = Presentation.Step.allCases, a = all.firstIndex(of: item) ?? 0, b = all.firstIndex(of: now) ?? 0
        return a < b ? 1 : a == b ? show.progress : 0
    }

    private func title(_ step: Presentation.Step) -> String {
        switch step {
        case .day: model.type.name
        case .construction: Strings.Show.construction
        case .evening: Strings.Show.evening
        case .flat: model.selectedUnit.map { Strings.Sales.title($0.unit) } ?? ""
        case .view: Strings.Show.view(apartment.viewFloor)
        }
    }

    private func detail(_ step: Presentation.Step) -> String {
        switch step {
        case .day: Strings.Project.facts(model.plan.house)
        case .construction: "\(model.phaseText), \(model.dateText)"
        case .evening: Strings.Sales.sold(model.state.soldUnits, of: model.plan.house.units.count)
        case .flat: model.selectedUnit.map { "\(Formats.area($0.area)) · \(Strings.Sales.kind($0)) · \(Formats.shortMoney($0.price))" } ?? ""
        case .view: Strings.Apartment.sunHours(model.sunMinutes(apartment))
        }
    }
}
