import BinoCore
import SwiftUI

// Inside the flat or its plan; the tools of the walk stand on the right.
struct ApartmentTabBar: View {
    @Bindable var apartment: ApartmentViewModel

    var body: some View {
        HStack(alignment: .top, spacing: Metrics.Space.s) {
            ChoiceBar(options: [.walk, .plan], selection: Binding { apartment.tab == .plan ? .plan : .walk } set: { apartment.tab = $0 }, title: Strings.Apartment.tab)
                .glassPanel()
            Spacer(minLength: 0)
            if apartment.tab == .view {
                IconButton(symbol: "xmark", title: Strings.Apartment.back) { apartment.tab = .walk }
            }
        }
        .dynamicTypeSize(...Typography.barLimit)
    }
}

// Ruler and colours over the scene; joystick and small plan only for those who switched them on.
struct WalkOverlay: View {
    let model: MainViewModel
    @Bindable var apartment: ApartmentViewModel
    let scene: SceneController
    @Environment(AppSettings.self) private var settings

    var body: some View {
        VStack(alignment: .trailing, spacing: Metrics.Space.s) {
            WeatherButton(model: model)
            IconButton(symbol: "ruler", title: Strings.Apartment.ruler, isOn: apartment.showsRuler) { apartment.showsRuler.toggle() }
            IconButton(symbol: "paintbrush", title: Strings.Apartment.brush, isOn: apartment.isChoosingFinish) { apartment.isChoosingFinish.toggle() }
            if settings.usesJoystick { MiniMap(graph: apartment.graph, pose: scene.walkPose) { scene.walk(to: $0) } }
            Spacer(minLength: 0)
            HStack(alignment: .bottom) {
                if settings.usesJoystick { Joystick { scene.setStick($0) } }
                Spacer(minLength: 0)
                if !apartment.isChoosingFinish { TourButton(scene: scene) }
            }
            if apartment.isChoosingFinish {
                FinishTools(apartment: apartment)
                    .padding(Metrics.Space.m)
                    .glassPanel(in: RoundedRectangle(cornerRadius: Metrics.Radius.panel, style: .continuous))
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .dynamicTypeSize(...Typography.barLimit)
        .onChange(of: settings.looksWithMotion, initial: true) { _, isOn in scene.followMotion(isOn) }
        .onDisappear { scene.followMotion(false) }
    }
}

// < Living room > with a dot for every room. The arrows walk there through the doors.
struct RoomRow: View {
    @Environment(\.theme) private var theme
    let apartment: ApartmentViewModel
    let scene: SceneController

    var body: some View {
        let rooms = scene.roomShapes, here = scene.walkRoom ?? 0
        HStack(spacing: Metrics.Space.s) {
            arrow("chevron.left", Strings.Apartment.previousRoom) { scene.step(-1) }
            VStack(spacing: Metrics.Space.xs) {
                if rooms.indices.contains(here) {
                    HStack(alignment: .firstTextBaseline, spacing: Metrics.Space.s) {
                        Text(apartment.title(of: here, in: rooms))
                            .font(Typography.number)
                        Text(Formats.area(rooms[here].area))
                            .font(Typography.detail)
                            .foregroundStyle(theme.textSecondary)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(Typography.minimumScale)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                }
                HStack(spacing: Metrics.dot) {
                    ForEach(rooms.indices, id: \.self) { index in
                        Circle()
                            .fill(index == here ? theme.text : theme.textSecondary.opacity(Metrics.roomTint))
                            .frame(width: Metrics.dot, height: Metrics.dot)
                    }
                }
                .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            arrow("chevron.right", Strings.Apartment.nextRoom) { scene.step(1) }
        }
        .disabled(rooms.isEmpty)
    }

    private func arrow(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(Typography.number)
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

// Name and area over every room of the model. A tap goes in.
struct ModelLabels: View {
    @Environment(\.theme) private var theme
    let apartment: ApartmentViewModel
    let scene: SceneController

    var body: some View {
        GeometryReader { frame in
            let rooms = scene.roomShapes
            if scene.modelPose != nil {
                let places = free(rooms, in: frame.size)
                ForEach(rooms.indices, id: \.self) { index in
                    if let place = places[index] {
                        Button {
                            scene.enter(index)
                            apartment.tab = .walk
                        } label: {
                            VStack(spacing: 0) {
                                Text(apartment.title(of: index, in: rooms))
                                Text(Formats.area(rooms[index].area)).foregroundStyle(theme.textSecondary)
                            }
                            .font(Typography.planLabel)
                            .padding(.horizontal, Metrics.Space.s)
                            .padding(.vertical, Metrics.Space.xs)
                            .glassPanel(in: RoundedRectangle(cornerRadius: Metrics.Radius.control, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(Strings.Apartment.enterRoom)
                        .position(place)
                    }
                }
            }
        }
        .dynamicTypeSize(...Typography.barLimit)
    }

    // Big rooms first; a name without space waits until the camera comes closer.
    private func free(_ rooms: [PlanRoom], in size: CGSize) -> [Int: CGPoint] {
        var places: [Int: CGPoint] = [:]
        for index in rooms.indices.sorted(by: { rooms[$0].area > rooms[$1].area }) {
            guard let place = scene.screenPoint(rooms[index].label, height: apartment.layout.ceiling * 0.5, in: size),
                  !places.values.contains(where: { abs($0.x - place.x) < Metrics.roomLabel.width && abs($0.y - place.y) < Metrics.roomLabel.height }) else { continue }
            places[index] = place
        }
        return places
    }
}

// One slider for the hour: sun, shadows and the view change with it.
struct HourRow: View {
    @Environment(\.theme) private var theme
    let model: MainViewModel
    @Bindable var apartment: ApartmentViewModel

    var body: some View {
        HStack(spacing: Metrics.Space.m) {
            Image(systemName: model.isDark(apartment) ? "moon.fill" : "sun.max.fill")
                .font(Typography.control)
                .foregroundStyle(theme.textSecondary)
                .frame(width: Metrics.modeIcon)
                .accessibilityHidden(true)
            Slider(value: $apartment.sunMinutes, in: 300...1_320)
                .accessibilityLabel(Strings.Apartment.time)
                .accessibilityValue(Formats.clock(Int(apartment.sunMinutes)))
            Text(Formats.clock(Int(apartment.sunMinutes)))
                .font(Typography.control.monospacedDigit())
        }
    }
}

// Lengths of the walls of the room around the visitor, drawn along the floor.
struct RulerOverlay: View {
    @Environment(\.theme) private var theme
    let apartment: ApartmentViewModel
    let scene: SceneController

    var body: some View {
        GeometryReader { frame in
            // Every step of the walk redraws the lines.
            let pose = scene.walkPose
            if let index = scene.walkRoom, scene.roomShapes.indices.contains(index), case let room = scene.roomShapes[index], pose.position != Point(0, 0) {
                ForEach(Array(lines(room).enumerated()), id: \.offset) { _, line in
                    let points = stride(from: 0.0, through: 1, by: 0.04).map { scene.screenPoint(line.from + (line.to - line.from) * $0, height: line.low + (line.high - line.low) * $0, in: frame.size) }
                    let seen = points.compactMap(\.self).filter { CGRect(origin: .zero, size: frame.size).insetBy(dx: Metrics.Space.xl, dy: 0).contains($0) }
                    if let first = seen.first, let last = seen.last, hypot(first.x - last.x, first.y - last.y) > Metrics.touchTarget {
                        Path { path in
                            path.move(to: first)
                            path.addLine(to: last)
                        }
                        .stroke(theme.surface, style: StrokeStyle(lineWidth: Metrics.chartLine, lineCap: .round))
                        Text(Formats.length(line.length))
                            .font(Typography.planLabel)
                            .padding(.horizontal, Metrics.Space.s)
                            .padding(.vertical, Metrics.Space.xs)
                            .background(theme.surface, in: Capsule())
                            .position(seen[seen.count / 2])
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private typealias Line = (from: Point, to: Point, low: Double, high: Double, length: Double)

    private func lines(_ room: PlanRoom) -> [Line] {
        // Walls in one line count as one.
        let all = room.corners, corners = all.indices.filter { index in
            let a = all[(index + all.count - 1) % all.count], b = all[index], c = all[(index + 1) % all.count]
            return abs((b.x - a.x) * (c.z - b.z) - (b.z - a.z) * (c.x - b.x)) > 1e-6
        }.map { all[$0] }
        guard let first = corners.first else { return [] }
        func inside(_ point: Point) -> Point { point + (room.label - point) * (0.22 / max(point.distance(to: room.label), 0.3)) }
        let walls: [Line] = corners.indices.map { index in
            let a = corners[index], b = corners[(index + 1) % corners.count]
            return (inside(a), inside(b), 0.02, 0.02, a.distance(to: b))
        }
        let far = corners.max { $0.distance(to: scene.walkPose.position) < $1.distance(to: scene.walkPose.position) } ?? first
        return walls + [(inside(far), inside(far), 0.02, apartment.layout.ceiling - 0.1, apartment.layout.ceiling)]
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
            Button(Strings.Apartment.otherFloors) { apartment.tab = .view }
                .buttonStyle(.pill)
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
            HStack(spacing: 0) {
                ChoiceBar(options: FinishPart.allCases, selection: $apartment.finishPart, title: Strings.Apartment.finish, isStretched: true)
                Button { apartment.isChoosingFinish = false } label: {
                    Image(systemName: "xmark").font(Typography.control).frame(width: Metrics.touchTarget, height: Metrics.touchTarget).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Strings.Apartment.close)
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
            Text(Strings.Apartment.sunHours(model.sunMinutes(apartment)))
                .font(Typography.detail)
                .foregroundStyle(theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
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
