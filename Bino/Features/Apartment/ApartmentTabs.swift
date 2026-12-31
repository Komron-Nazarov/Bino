import BinoCore
import SwiftUI

// Three places to be, plus sun and view as extras of the walk.
struct ApartmentTabBar: View {
    @Bindable var apartment: ApartmentViewModel

    var body: some View {
        HStack(spacing: Metrics.Space.s) {
            ChoiceBar(options: [.walk, .plan, .finish], selection: Binding {
                [.sun, .view].contains(apartment.tab) ? .walk : apartment.tab
            } set: { apartment.tab = $0 }, title: Strings.Apartment.tab)
                .glassPanel()
            Spacer(minLength: 0)
            if apartment.tab != .plan, apartment.tab != .finish {
                extra(.sun, "sun.horizon")
                extra(.view, "binoculars")
            }
        }
        .dynamicTypeSize(...Typography.barLimit)
    }

    private func extra(_ tab: ApartmentTab, _ symbol: String) -> some View {
        let isOn = apartment.tab == tab
        return IconButton(symbol: symbol, title: Strings.Apartment.tab(tab), isOn: isOn) { apartment.tab = isOn ? .walk : tab }
    }
}

// Joystick and mini-map over the scene while walking.
struct WalkOverlay: View {
    let apartment: ApartmentViewModel
    let scene: SceneController
    @Environment(AppSettings.self) private var settings

    var body: some View {
        ZStack {
            MiniMap(graph: apartment.graph, pose: scene.walkPose) { scene.walk(to: $0) }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            Joystick { scene.setStick($0) }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .onChange(of: settings.looksWithMotion, initial: true) { _, isOn in scene.followMotion(isOn) }
        .onDisappear { scene.followMotion(false) }
    }
}

struct Joystick: View {
    @Environment(\.theme) private var theme
    let onChange: (SIMD2<Float>) -> Void
    @State private var offset = CGSize.zero

    var body: some View {
        let reach = (Metrics.joystick - Metrics.joystickKnob) / 2
        Circle()
            .fill(theme.accentText)
            .frame(width: Metrics.joystickKnob, height: Metrics.joystickKnob)
            .offset(offset)
            .frame(width: Metrics.joystick, height: Metrics.joystick)
            .glassPanel(in: Circle())
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let (x, y) = (value.translation.width, value.translation.height)
                        let factor = min(1, reach / max(hypot(x, y), 1))
                        offset = CGSize(width: x * factor, height: y * factor)
                        onChange(SIMD2(Float(offset.width / reach), Float(-offset.height / reach)))
                    }
                    .onEnded { _ in
                        offset = .zero
                        onChange(.zero)
                    }
            )
            .onDisappear { onChange(.zero) }
            .accessibilityLabel(Strings.Apartment.joystick)
            .accessibilityHint(Strings.Apartment.joystickHint)
    }
}

struct MiniMap: View {
    @Environment(\.theme) private var theme
    let graph: PlanGraph
    let pose: WalkPose
    let onTap: (Point) -> Void

    var body: some View {
        let size = CGSize(width: Metrics.miniMap, height: Metrics.miniMap)
        let transform = PlanTransform(graph: graph, size: size, inset: Metrics.Space.m)
        Canvas { context, _ in
            for wall in graph.walls {
                let line = graph.segment(wall)
                var path = Path()
                path.move(to: transform.screen(line.start))
                path.addLine(to: transform.screen(line.end))
                context.stroke(path, with: .color(theme.text), lineWidth: wall.isOuter ? Metrics.selectionLine : Metrics.planOutline)
            }
            for door in graph.openings where door.kind != .window {
                guard let wall = graph.wall(door.wall) else { continue }
                let line = graph.segment(wall), half = door.width / 2 / line.length
                var path = Path()
                path.move(to: transform.screen(line.point(at: door.position - half)))
                path.addLine(to: transform.screen(line.point(at: door.position + half)))
                context.stroke(path, with: .color(theme.surface), lineWidth: Metrics.selectionLine)
            }
            let spot = transform.screen(pose.position), dot = Metrics.mapDot
            var view = Path()
            view.move(to: spot)
            view.addArc(
                center: spot, radius: dot * 3, startAngle: .radians(.pi / 2 - Double(pose.yaw) - 0.4),
                endAngle: .radians(.pi / 2 - Double(pose.yaw) + 0.4), clockwise: false
            )
            view.closeSubpath()
            context.fill(view, with: .color(theme.accent.opacity(Metrics.roomTint)))
            context.fill(Path(ellipseIn: CGRect(x: spot.x - dot / 2, y: spot.y - dot / 2, width: dot, height: dot)), with: .color(theme.accentText))
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .onTapGesture { onTap(transform.plan($0)) }
        .glassPanel(in: RoundedRectangle(cornerRadius: Metrics.Radius.control, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel(Strings.Apartment.map)
        .accessibilityValue(roomName)
    }

    private var roomName: String {
        let rooms = graph.rooms()
        return rooms.first { $0.contains(pose.position) }.map { Strings.room(graph.kind(of: $0, among: rooms)) } ?? ""
    }
}

struct TourButton: View {
    let scene: SceneController

    var body: some View {
        Button { scene.toggleTour() } label: {
            Label(
                scene.isTouring ? Strings.Apartment.stopTour : Strings.Apartment.tour, systemImage: scene.isTouring ? "pause.fill" : "play.fill"
            )
        }
        .buttonStyle(.mainPill)
    }
}

struct WalkTools: View {
    let apartment: ApartmentViewModel
    let scene: SceneController

    var body: some View {
        ButtonRow {
            Menu(Strings.Apartment.rooms) {
                ForEach(Array(apartment.report.rooms.enumerated()), id: \.offset) { _, room in
                    Button("\(Strings.room(room.kind)), \(Formats.area(room.shape.area))") { scene.walk(to: room.shape.label) }
                }
            }
            .buttonStyle(.pill)
            if apartment.plan.levels.count > 1 { LevelMenu(apartment: apartment) }
        }
    }
}

struct LevelMenu: View {
    @Bindable var apartment: ApartmentViewModel

    var body: some View {
        Menu("\(Strings.Apartment.level) \(apartment.level + 1)") {
            Picker(Strings.Apartment.level, selection: $apartment.level) {
                ForEach(apartment.plan.levels.indices, id: \.self) { Text(Strings.Apartment.levelNumber($0)).tag($0) }
            }
        }
        .buttonStyle(.pill)
    }
}

struct FinishTools: View {
    @Environment(\.theme) private var theme
    @Bindable var apartment: ApartmentViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.Space.s) {
            HStack(spacing: Metrics.Space.s) {
                ChoiceBar(options: FinishPart.allCases, selection: $apartment.finishPart, title: Strings.Apartment.finish)
                    .background(theme.muted, in: Capsule())
                Spacer(minLength: 0)
            }
            ScrollView(.horizontal) {
                HStack(spacing: Metrics.Space.s) {
                    ForEach(apartment.finishPart.materials) { swatch($0) }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func swatch(_ material: SurfaceMaterial) -> some View {
        let isSelected = apartment.plan.finishes[keyPath: apartment.finishPart.path] == material.id
        return Button { apartment.setFinish(material.id) } label: {
            Circle()
                .fill(material.color)
                .overlay { Circle().strokeBorder(isSelected ? theme.accentText : theme.line, lineWidth: isSelected ? Metrics.selectionLine : Metrics.hairline) }
                .overlay { if isSelected { Image(systemName: "checkmark").font(Typography.detail).foregroundStyle(theme.onAccent).padding(Metrics.Space.xs).background(theme.accentText, in: Circle()) } }
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(material.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct SunTools: View {
    @Environment(\.theme) private var theme
    let model: MainViewModel
    @Bindable var apartment: ApartmentViewModel

    var body: some View {
        VStack(spacing: Metrics.Space.s) {
            HStack(spacing: Metrics.Space.s) {
                Menu(Strings.Apartment.day(apartment.sunDay)) {
                    Picker(Strings.Apartment.date, selection: $apartment.sunDay) {
                        ForEach(SunDay.allCases, id: \.self) { Text(Strings.Apartment.day($0)).tag($0) }
                    }
                }
                .buttonStyle(.pill)
                Text(model.isSunInWindow(apartment) ? Strings.Apartment.sunNow : Strings.Apartment.noSunNow)
                    .font(Typography.detail)
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            HStack(spacing: Metrics.Space.m) {
                Image(systemName: "sun.max")
                    .accessibilityHidden(true)
                Slider(value: $apartment.sunMinutes, in: 240...1_260)
                    .accessibilityLabel(Strings.Apartment.time)
                    .accessibilityValue(Formats.clock(Int(apartment.sunMinutes)))
                Text(Formats.clock(Int(apartment.sunMinutes)))
                    .font(Typography.control.monospacedDigit())
            }
        }
    }
}

struct ViewTools: View {
    @Environment(\.theme) private var theme
    let model: MainViewModel
    @Bindable var apartment: ApartmentViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.Space.s) {
            HStack(spacing: Metrics.Space.s) {
                StepPill(title: Strings.Apartment.floor, value: $apartment.viewFloor, range: 1...max(model.plan.house.maxFloors, 1))
                Spacer(minLength: 0)
            }
            Text(model.winterSunReason(apartment))
                .font(Typography.detail)
                .foregroundStyle(theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
