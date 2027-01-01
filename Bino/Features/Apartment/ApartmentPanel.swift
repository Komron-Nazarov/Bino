import BinoCore
import SwiftUI

struct ApartmentPanel: View {
    let model: MainViewModel
    let apartment: ApartmentViewModel
    let scene: SceneController
    let isOpen: Bool

    var body: some View {
        if let item = model.selectedUnit {
            VStack(spacing: Metrics.Space.s) {
                switch apartment.tab {
                case .walk, .finish, .sun:
                    RoomRow(apartment: apartment, scene: scene)
                    HourRow(model: model, apartment: apartment)
                    if isOpen {
                        PanelTitle(title: Strings.Sales.title(item.unit.number), detail: detail(item))
                        SunTools(model: model, apartment: apartment)
                        WalkTools(apartment: apartment, scene: scene)
                    }
                case .plan:
                    HStack(spacing: Metrics.Space.s) {
                        PanelTitle(title: Strings.Sales.title(item.unit.number), detail: detail(item))
                        if scene.environment != nil { PlanSwitch(apartment: apartment) }
                    }
                    if apartment.isEditing {
                        PlanTools(model: apartment)
                        EditingEnd(apartment: apartment)
                    } else {
                        Button { apartment.startEditing() } label: {
                            Label(Strings.Apartment.edit, systemImage: "pencil").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.mainPill)
                    }
                case .view: ViewTools(model: model, apartment: apartment)
                }
            }
        }
    }

    private func detail(_ item: BoardUnit) -> String {
        if apartment.tab != .plan, !model.isFlatBuilt { return Strings.Apartment.afterHandover }
        let total = apartment.total
        let summary = Strings.Apartment.summary(total.area, total.rooms)
        let count = apartment.issueCount
        return "\(item.unit.floor) этаж · \(summary)" + (count > 0 ? " · \(Strings.Apartment.issues(count))" : "")
    }
}

// The drawing or the model without a ceiling, never both.
struct PlanSwitch: View {
    @Environment(\.theme) private var theme
    @Bindable var apartment: ApartmentViewModel

    var body: some View {
        ChoiceBar(options: [false, true], selection: $apartment.showsModel) { $0 ? Strings.Apartment.model : Strings.Apartment.flat }
            .background(theme.muted, in: Capsule())
    }
}

// The way out of editing: keep everything or nothing.
struct EditingEnd: View {
    let apartment: ApartmentViewModel

    var body: some View {
        HStack(spacing: Metrics.Space.s) {
            Button { apartment.cancelEditing() } label: { Text(Strings.Apartment.undoAll).frame(maxWidth: .infinity) }
                .buttonStyle(.pill)
                .disabled(!apartment.canUndo)
            Button { apartment.finishEditing() } label: { Text(Strings.done).frame(maxWidth: .infinity) }
                .buttonStyle(.mainPill)
        }
    }
}

// Says that the plan is open for changes and how the fingers work.
struct EditingBadge: View {
    @Environment(\.theme) private var theme
    let isModel: Bool

    var body: some View {
        Label(isModel ? Strings.Apartment.editHintModel : Strings.Apartment.dragHint, systemImage: "pencil")
            .font(Typography.detail)
            .foregroundStyle(theme.onAccent)
            .padding(.horizontal, Metrics.Space.m)
            .padding(.vertical, Metrics.Space.s)
            .background(theme.accent, in: Capsule())
            .dynamicTypeSize(...Typography.barLimit)
    }
}

struct PlanTools: View {
    @Environment(\.theme) private var theme
    let model: ApartmentViewModel

    var body: some View {
        HStack(spacing: Metrics.Space.s) {
            if model.tool == .wall {
                Text(Strings.Apartment.drawWall)
                    .font(Typography.detail)
                    .foregroundStyle(theme.textSecondary)
                Spacer(minLength: 0)
                Button(Strings.Apartment.cancel) { model.tool = .select }
                    .buttonStyle(.pill)
            } else {
                addMenu
                icon("arrow.uturn.backward", Strings.Apartment.undo) { model.undo() }
                    .disabled(!model.canUndo)
                icon("arrow.uturn.forward", Strings.Apartment.redo) { model.redo() }
                    .disabled(!model.canRedo)
                Spacer(minLength: 0)
                selectionTools
            }
        }
    }

    private var addMenu: some View {
        Menu {
            Button(Strings.Apartment.wall, systemImage: "line.diagonal") { model.tool = .wall }
            Button(Strings.Apartment.door, systemImage: "door.left.hand.open") { model.addOpening(.door) }
            Button(Strings.Apartment.window, systemImage: "window.vertical.closed") { model.addOpening(.window) }
            Menu(Strings.Apartment.furniture, systemImage: "sofa") {
                ForEach(FurnitureKind.Group.allCases, id: \.self) { group in
                    Menu(Strings.furnitureGroup(group)) {
                        ForEach(FurnitureKind.allCases.filter { $0.group == group }, id: \.self) { kind in
                            Button(Strings.furniture(kind)) { model.add(kind) }
                        }
                    }
                }
            }
        } label: {
            Text(Strings.Apartment.add)
        }
        .buttonStyle(.pill)
    }

    @ViewBuilder
    private var selectionTools: some View {
        if let room = model.selectedRoom {
            Menu(Strings.room(room.kind)) {
                ForEach(RoomKind.allCases, id: \.self) { kind in
                    Button(Strings.room(kind)) { model.setKind(kind) }
                }
            }
            .buttonStyle(.pill)
            .accessibilityHint(Strings.Apartment.roomKind)
        }
        if case .item = model.selection { icon("rotate.right", Strings.Apartment.turn) { model.turnSelected() } }
        if case .opening = model.selection {
            icon("arrow.left.and.right", Strings.Apartment.wider) { model.resizeOpening(by: 0.1) }
            icon("arrow.right.and.line.vertical.and.arrow.left", Strings.Apartment.narrower) { model.resizeOpening(by: -0.1) }
        }
        if model.canDelete { icon("trash", Strings.Apartment.delete) { model.deleteSelected() } }
    }

    private func icon(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(Typography.control)
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

struct PlanCard: View {
    @Environment(\.theme) private var theme
    @Bindable var model: ApartmentViewModel

    var body: some View {
        VStack(spacing: 0) {
            if model.plan.levels.count > 1 {
                HStack {
                    Text(Strings.Apartment.level)
                        .font(Typography.detail)
                        .foregroundStyle(theme.textSecondary)
                    ChoiceBar(options: Array(model.plan.levels.indices), selection: $model.level, title: Strings.Apartment.levelNumber)
                }
            }
            PlanCanvas(model: model)
        }
        .padding(Metrics.Space.s)
        .glassPanel(in: RoundedRectangle(cornerRadius: Metrics.Radius.panel, style: .continuous))
        .overlay {
            if model.isEditing { RoundedRectangle(cornerRadius: Metrics.Radius.panel, style: .continuous).strokeBorder(theme.accent, lineWidth: Metrics.editBorder) }
        }
        .dynamicTypeSize(...Typography.barLimit)
    }
}

struct ApartmentMore: View {
    @Environment(\.theme) private var theme
    let model: MainViewModel
    let apartment: ApartmentViewModel

    var body: some View {
        let (low, high) = apartment.graph.bounds
        Section {
            ForEach(Finishes.sets, id: \.title) { set in
                Button { apartment.use(set.finishes) } label: {
                    HStack {
                        Text(set.title)
                        Spacer()
                        ForEach([set.finishes.floor, set.finishes.walls, set.finishes.tile], id: \.self) { id in
                            Circle().fill(Materials.material(id).color).frame(width: Metrics.swatch, height: Metrics.swatch)
                        }
                        if apartment.plan.finishes == set.finishes { Image(systemName: "checkmark").accessibilityLabel(Strings.selected) }
                    }
                }
            }
            ColorPicker(Strings.Apartment.ownPaint, selection: paint, supportsOpacity: false)
        } header: {
            SectionHeader(text: Strings.Apartment.sets)
        }
        Section {
            InfoRow(title: Strings.Apartment.sunHoursTitle, value: Formats.duration(model.sunMinutes(apartment)))
        } footer: {
            SectionHeader(text: Strings.Apartment.sunNote)
        }
        if apartment.isEditing {
            layoutTools(low, high)
        } else {
            Section {
                Button(Strings.Apartment.editPlan, systemImage: "pencil") {
                    apartment.tab = .plan
                    apartment.startEditing()
                }
            }
        }
        Section {
            if apartment.issueCount == 0 {
                Label(Strings.Apartment.allGood, systemImage: "checkmark.circle")
            }
            ForEach(apartment.report.flatIssues, id: \.self) { warning(Strings.issue($0)) }
            ForEach(Array(apartment.report.rooms.enumerated()), id: \.offset) { _, room in
                ForEach(room.issues, id: \.self) { warning("\(Strings.room(room.kind)): \(Strings.issue($0))") }
            }
            ForEach(apartment.items.filter { !apartment.placementIssues($0).isEmpty }) { item in
                let reasons = apartment.placementIssues(item).map(Strings.placement).sorted().joined(separator: ", ")
                warning("\(Strings.furniture(item.kind)) \(reasons)")
            }
        } header: {
            SectionHeader(text: Strings.Apartment.checks)
        } footer: {
            SectionHeader(text: Strings.Apartment.rulesNote)
        }
    }

    // Layout, size and ready furniture change the plan, so they wait for «Изменить».
    @ViewBuilder
    private func layoutTools(_ low: Point, _ high: Point) -> some View {
        Section {
            Menu(Strings.Apartment.presets) {
                ForEach(Layouts.all) { layout in
                    Button("\(layout.title), \(Formats.area(layout.area))") { apartment.usePreset(layout) }
                }
            }
            Stepper("\(Strings.Apartment.width): \(Formats.length(high.x - low.x))") {
                resize(width: high.x - low.x + 0.1, depth: high.z - low.z)
            } onDecrement: {
                resize(width: high.x - low.x - 0.1, depth: high.z - low.z)
            }
            Stepper("\(Strings.Apartment.depth): \(Formats.length(high.z - low.z))") {
                resize(width: high.x - low.x, depth: high.z - low.z + 0.1)
            } onDecrement: {
                resize(width: high.x - low.x, depth: high.z - low.z - 0.1)
            }
            Stepper("\(Strings.Apartment.totalArea): \(Formats.area(apartment.report.area))") {
                apartment.changeGraph { $0.scale(toArea: (apartment.report.area + 1).rounded()) }
            } onDecrement: {
                apartment.changeGraph { $0.scale(toArea: max((apartment.report.area - 1).rounded(), 12)) }
            }
        } header: {
            SectionHeader(text: Strings.Apartment.size)
        }
        Section {
            Button(Strings.Apartment.readyFurniture) { apartment.furnish() }
            Button(Strings.Apartment.clearFurniture) { apartment.clearFurniture() }
            Button(Strings.Apartment.reset) { apartment.reset() }
        }
    }

    private var paint: Binding<Color> {
        Binding { Materials.material(apartment.plan.finishes.walls).color } set: { color in
            var finishes = apartment.plan.finishes
            finishes.walls = color.hex
            apartment.use(finishes)
        }
    }

    private func resize(width: Double, depth: Double) {
        guard min(width, depth) >= 3 else { return }
        apartment.changeGraph { $0.scale(width: width, depth: depth) }
    }

    private func warning(_ text: String) -> some View {
        Label { Text(text) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.accent) }
    }
}
