import BinoCore
import SwiftUI

// Plan metres to screen points; the facade side is at the bottom.
struct PlanTransform {
    let scale: Double
    let offset: CGPoint

    init(graph: PlanGraph, size: CGSize, inset margin: CGFloat = Metrics.planInset) {
        let (low, high) = graph.bounds
        let width = max(high.x - low.x, 1), depth = max(high.z - low.z, 1)
        let inset = margin * 2
        scale = max(min((size.width - inset) / width, (size.height - inset) / depth), 1)
        offset = CGPoint(
            x: (size.width - width * scale) / 2 - low.x * scale, y: (size.height - depth * scale) / 2 - low.z * scale
        )
    }

    func screen(_ point: Point) -> CGPoint { CGPoint(x: offset.x + point.x * scale, y: offset.y + point.z * scale) }
    func plan(_ point: CGPoint) -> Point { Point((point.x - offset.x) / scale, (point.y - offset.y) / scale) }

    func path(_ points: [Point]) -> Path {
        var path = Path()
        path.addLines(points.map(screen))
        path.closeSubpath()
        return path
    }
}

struct PlanCanvas: View {
    @Environment(\.theme) private var theme
    let model: ApartmentViewModel
    @State private var frozen: PlanTransform?
    @State private var action = DragAction.none
    @State private var draft: (from: Point, to: Point)?

    private enum DragAction { case none, wall(Int, applied: Double), side(PlanEdge), opening(Int), item(Int, offset: Point), draw, ignored }

    var body: some View {
        GeometryReader { proxy in
            let transform = frozen ?? PlanTransform(graph: model.graph, size: proxy.size)
            Canvas { context, _ in draw(context, transform) }
                .contentShape(Rectangle())
                .gesture(drag(transform))
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Strings.Apartment.plan)
                .accessibilityChildren { rooms }
        }
    }

    private var rooms: some View {
        ForEach(Array(model.report.rooms.enumerated()), id: \.offset) { _, room in
            Button("\(Strings.room(room.kind)), \(Formats.area(room.shape.area))") { if model.isEditing { model.selection = .room(room.shape.label) } }
                .accessibilityValue(room.issues.map(Strings.issue).joined(separator: ", "))
        }
    }

    // MARK: Touches

    private func drag(_ transform: PlanTransform) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let start = transform.plan(value.startLocation), now = transform.plan(value.location)
                let hasMoved = abs(value.translation.width) + abs(value.translation.height) > Metrics.Space.s
                if case .none = action {
                    guard model.isEditing, hasMoved || model.tool == .wall else { return }
                    frozen = transform
                    action = begin(at: start, reach: Metrics.planReach / transform.scale)
                }
                update(from: start, to: now)
            }
            .onEnded { value in
                switch action {
                case .none:
                    guard model.isEditing else { break }
                    model.selection = hit(transform.plan(value.location), reach: Metrics.planReach / transform.scale)
                case .draw:
                    if let draft { model.changeGraph { $0.addWall(from: draft.from, to: draft.to) } }
                    model.tool = .select
                case .ignored: break
                default: model.endDrag()
                }
                (action, draft, frozen) = (.none, nil, nil)
            }
    }

    private func begin(at point: Point, reach: Double) -> DragAction {
        if model.tool == .wall { return .draw }
        let target = hit(point, reach: reach)
        model.selection = target
        switch target {
        case .wall(let id):
            guard let wall = model.graph.wall(id), wall.isOuter else { model.beginDrag(); return .wall(id, applied: 0) }
            // The facade and the corridor stay, a common wall moves with the neighbour.
            guard let edge = model.commonEdge(of: wall) else { return .ignored }
            model.edge = edge
            model.beginDrag()
            return .side(edge)
        case .opening(let id): model.beginDrag(); return .opening(id)
        case .item(let id):
            guard let item = model.items.first(where: { $0.id == id }) else { return .ignored }
            model.beginDrag()
            return .item(id, offset: item.position - point)
        case .room, nil: return .ignored
        }
    }

    private func update(from start: Point, to point: Point) {
        switch action {
        case .none, .ignored: break
        case .draw: draft = (start, point)
        case .wall(let id, let applied):
            guard let wall = model.graph.wall(id) else { return }
            let direction = model.graph.segment(wall).direction, offset = point - start
            let wanted = -offset.x * direction.z + offset.z * direction.x
            var step = 0.0
            model.drag { step = $0.graph.moveWall(id, by: wanted - applied) }
            action = .wall(id, applied: applied + step)
        case .side(let edge): model.dragSide(edge, by: (edge == .left ? start.x - point.x : point.x - start.x) * model.graph.depth)
        case .opening(let id): model.drag { $0.graph.moveOpening(id, to: point) }
        case .item(let id, let offset):
            model.drag { $0.move(id, to: point + offset) }
        }
    }

    private func hit(_ point: Point, reach: Double) -> PlanSelection? {
        if let item = model.items.filter({ !$0.kind.isFlat && contains($0, point) }).min(by: { size($0) < size($1) }) { return .item(item.id) }
        if let opening = model.graph.nearestOpening(to: point, within: reach / 2) { return .opening(opening.id) }
        if let wall = model.graph.nearestWall(to: point, within: reach) { return .wall(wall.id) }
        if let rug = model.items.first(where: { contains($0, point) }) { return .item(rug.id) }
        return model.report.rooms.first { $0.shape.contains(point) }.map { .room($0.shape.label) }
    }

    private func contains(_ item: PlacedItem, _ point: Point) -> Bool {
        item.contains(point)
    }

    private func size(_ item: PlacedItem) -> Double { item.kind.size.width * item.kind.size.depth }

    // MARK: Drawing

    private func draw(_ context: GraphicsContext, _ transform: PlanTransform) {
        for room in model.report.rooms { drawRoom(room, context, transform) }
        for item in model.items.sorted(by: { $0.kind.isFlat && !$1.kind.isFlat }) { drawItem(item, context, transform) }
        for wall in model.graph.walls { drawWall(wall, context, transform) }
        for opening in (model.isEditing ? model.graph : model.shownGraph).openings { drawOpening(opening, context, transform) }
        var taken: [CGRect] = []
        for room in model.report.rooms.sorted(by: { $0.shape.area > $1.shape.area }) { drawLabel(room, context, transform, &taken) }
        drawSizes(context, transform)
        if let draft {
            var path = Path()
            path.addLines([transform.screen(draft.from), transform.screen(draft.to)])
            context.stroke(path, with: .color(theme.accentText), style: StrokeStyle(lineWidth: Metrics.selectionLine, dash: [Metrics.Space.s]))
        }
    }

    private func drawRoom(_ room: PlanReport.Room, _ context: GraphicsContext, _ transform: PlanTransform) {
        let path = transform.path(room.shape.corners)
        let isTiled = room.kind == .bathroom
        let finish = Materials.material(model.plan.finish(isTiled ? .tile : .floor, in: room.shape, level: model.level)).color
        context.fill(path, with: .color(theme.surface))
        context.fill(path, with: .color(finish.opacity(Metrics.roomTint)))
        if !room.issues.isEmpty { context.fill(path, with: .color(theme.accent.opacity(Metrics.warningOpacity))) }
        if room.shape == model.selectedRoom?.shape {
            context.stroke(path, with: .color(theme.accentText), lineWidth: Metrics.planLabel / 4)
        }
    }

    private func drawWall(_ wall: PlanWall, _ context: GraphicsContext, _ transform: PlanTransform) {
        let line = model.graph.segment(wall), isSelected = model.selection == .wall(wall.id)
        var path = Path()
        path.addLines([transform.screen(line.start), transform.screen(line.end)])
        context.stroke(
            path, with: .color(isSelected ? theme.accentText : theme.text),
            style: StrokeStyle(lineWidth: wall.thickness * transform.scale, lineCap: .square)
        )
        guard isSelected else { return }
        label(Formats.length(line.length), at: transform.screen(line.point(at: 0.5)), context, isBoxed: true)
    }

    private func drawOpening(_ item: PlanOpening, _ context: GraphicsContext, _ transform: PlanTransform) {
        guard let wall = model.graph.wall(item.wall) else { return }
        let line = model.graph.segment(wall), half = item.width / 2 / line.length
        let a = line.point(at: item.position - half), b = line.point(at: item.position + half)
        let isSelected = model.selection == .opening(item.id)
        let ink = isSelected ? theme.accentText : theme.text
        var gap = Path()
        gap.addLines([transform.screen(a), transform.screen(b)])
        context.stroke(gap, with: .color(theme.surface), lineWidth: wall.thickness * transform.scale + Metrics.hairline)
        guard item.kind != .window else {
            for side in [-1.0, 0, 1] {
                let shift = Point(-line.direction.z, line.direction.x) * (side * wall.thickness * 0.38)
                var pane = Path()
                pane.addLines([transform.screen(a + shift), transform.screen(b + shift)])
                context.stroke(pane, with: .color(ink), lineWidth: Metrics.planOutline)
            }
            return
        }
        let normal = Point(line.direction.z, -line.direction.x)
        let open = a + normal * (item.kind == .entrance ? -item.width : item.width)
        var leaf = Path()
        leaf.addLines([transform.screen(a), transform.screen(open)])
        context.stroke(leaf, with: .color(ink), lineWidth: Metrics.planOutline * 2)
        let centre = transform.screen(a), from = transform.screen(b), to = transform.screen(open)
        var swing = Path()
        swing.move(to: from)
        let start = atan2(from.y - centre.y, from.x - centre.x), end = atan2(to.y - centre.y, to.x - centre.x)
        let turn = (end - start + 3 * .pi).truncatingRemainder(dividingBy: 2 * .pi) - .pi
        swing.addArc(
            center: centre, radius: item.width * transform.scale, startAngle: .radians(start), endAngle: .radians(end), clockwise: turn < 0
        )
        context.stroke(swing, with: .color(ink.opacity(Metrics.pressedOpacity)), lineWidth: Metrics.hairline)
    }

    private func drawItem(_ item: PlacedItem, _ context: GraphicsContext, _ transform: PlanTransform) {
        let corners = item.footprint.corners, path = transform.path(corners)
        let isSelected = model.selection == .item(item.id), hasIssue = !model.placementIssues(item).isEmpty
        context.fill(path, with: .color(theme.muted.opacity(item.kind.isFlat ? Metrics.roomTint : Metrics.furnitureOpacity)))
        context.stroke(
            path, with: .color(isSelected || hasIssue ? theme.accentText : theme.textSecondary),
            style: StrokeStyle(
                lineWidth: isSelected ? Metrics.selectionLine : Metrics.planOutline, dash: hasIssue ? [Metrics.Space.xs, Metrics.Space.xs] : []
            )
        )
        // The line marks the back of the piece.
        let inner = Footprint(
            centre: item.position, width: item.kind.size.width, depth: item.kind.size.depth * 0.6, rotation: item.rotation
        ).corners
        var back = Path()
        back.addLines([transform.screen(inner[0]), transform.screen(inner[1])])
        context.stroke(back, with: .color(theme.textSecondary), lineWidth: Metrics.hairline)
        if hasIssue { symbol("exclamationmark.triangle.fill", at: transform.screen(item.position), context) }
    }

    private func drawLabel(_ room: PlanReport.Room, _ context: GraphicsContext, _ transform: PlanTransform, _ taken: inout [CGRect]) {
        let centre = transform.screen(room.shape.label)
        let area = Formats.area(room.shape.area)
        let xs = room.shape.corners.map(\.x)
        let isNarrow = (xs.max()! - xs.min()!) * transform.scale < Metrics.planLabel * 2.6
        let size = CGSize(width: Metrics.planLabel * (isNarrow ? 1.2 : 2.4), height: Metrics.planLabel * (isNarrow ? 0.5 : 0.9))
        let frame = CGRect(x: centre.x - size.width / 2, y: centre.y - size.height / 2, width: size.width, height: size.height)
        // On a small plan the larger rooms keep their labels.
        guard !taken.contains(where: { $0.intersects(frame) }) else { return }
        taken.append(frame)
        label(isNarrow ? area : "\(Strings.room(room.kind))\n\(area)", at: centre, context, isBoxed: true)
        if !room.issues.isEmpty {
            symbol("exclamationmark.triangle.fill", at: CGPoint(x: centre.x, y: centre.y - Metrics.planLabel * (isNarrow ? 0.6 : 0.8)), context)
        }
    }

    private func drawSizes(_ context: GraphicsContext, _ transform: PlanTransform) {
        let (low, high) = model.graph.bounds
        let a = transform.screen(low), b = transform.screen(high), gap = Metrics.planInset * 0.6
        label(Formats.length(high.x - low.x), at: CGPoint(x: (a.x + b.x) / 2, y: a.y - gap), context)
        var side = context
        side.translateBy(x: a.x - gap, y: (a.y + b.y) / 2)
        side.rotate(by: .degrees(-90))
        label(Formats.length(high.z - low.z) + (model.neighbour(at: .left).map { " · \(Strings.Plan.neighbour($0))" } ?? ""), at: .zero, side)
        guard let next = model.neighbour(at: .right) else { return }
        var right = context
        right.translateBy(x: b.x + gap, y: (a.y + b.y) / 2)
        right.rotate(by: .degrees(90))
        label(Strings.Plan.neighbour(next), at: .zero, right)
    }

    private func symbol(_ name: String, at point: CGPoint, _ context: GraphicsContext) {
        context.draw(Text(Image(systemName: name)).font(Typography.caption).foregroundStyle(theme.accentText), at: point)
    }

    private func label(_ text: String, at point: CGPoint, _ context: GraphicsContext, isBoxed: Bool = false) {
        let resolved = context.resolve(Text(text).font(Typography.planLabel).foregroundStyle(theme.text))
        let size = resolved.measure(in: CGSize(width: 200, height: 100))
        let box = CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height)
        if isBoxed {
            context.fill(
                Path(roundedRect: box.insetBy(dx: -Metrics.Space.xs, dy: -Metrics.hairline), cornerRadius: Metrics.Space.xs),
                with: .color(theme.surface.opacity(Metrics.furnitureOpacity))
            )
        }
        context.draw(resolved, in: box)
    }
}
