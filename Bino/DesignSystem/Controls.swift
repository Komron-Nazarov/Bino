import SwiftUI

struct PillButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    var isMain = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.control)
            .lineLimit(1)
            .minimumScaleFactor(Typography.minimumScale)
            .foregroundStyle(isMain ? theme.onGold : theme.text)
            .padding(.horizontal, Metrics.Space.l)
            .frame(minHeight: isMain ? Metrics.mainButton : Metrics.touchTarget)
            .background(isMain ? theme.gold : theme.muted, in: Shapes.button)
            .overlay { if !isMain { Shapes.button.strokeBorder(theme.hair, lineWidth: Metrics.hairline) } }
            .opacity(configuration.isPressed || !isEnabled ? Metrics.pressedOpacity : 1)
            .contentShape(Shapes.button)
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle() }
    static var mainPill: PillButtonStyle { PillButtonStyle(isMain: true) }
}

// Several exclusive choices in one track.
struct ChoiceBar<Value: Hashable>: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    var isStretched = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    withAnimation(Motion.interface(reduceMotion: reduceMotion)) { selection = option }
                } label: {
                    Text(title(option))
                        .font(Typography.control)
                        .lineLimit(1)
                        .minimumScaleFactor(isStretched ? Typography.tightScale : Typography.minimumScale)
                        .foregroundStyle(isSelected ? theme.onAccent : theme.textSecondary)
                        .padding(.horizontal, isStretched ? Metrics.Space.s : Metrics.Space.m)
                        .frame(maxWidth: isStretched ? .infinity : nil, minHeight: Metrics.touchTarget)
                        .background { if isSelected { Shapes.thumb.inset(by: Metrics.thumbInset).fill(theme.accentText) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityShowsLargeContentViewer()
            }
        }
    }
}

// Buttons in a row; with large text the row scrolls instead of cutting the words.
struct ButtonRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder let content: Content

    var body: some View {
        if typeSize > .large {
            ScrollView(.horizontal) { HStack(spacing: Metrics.Space.s) { content } }
                .scrollIndicators(.hidden)
        } else {
            HStack(spacing: Metrics.Space.s) {
                content
                Spacer(minLength: 0)
            }
        }
    }
}

// Square button with a sign over the scene.
struct IconButton: View {
    @Environment(\.theme) private var theme
    let symbol: String
    let title: String
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(Typography.control)
                .foregroundStyle(isOn ? theme.onAccent : theme.text)
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .background(isOn ? theme.accentText : .clear, in: Shapes.iconButton)
                .contentShape(Shapes.iconButton)
        }
        .buttonStyle(.plain)
        .glassPanel(in: Shapes.iconButton)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct StepPill: View {
    @Environment(\.theme) private var theme
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    @State private var draft: Double?

    // Tall towers have too many floors to step through.
    private static let longRange = 35

    var body: some View {
        HStack(spacing: 0) {
            button(Symbols.less, offset: -1)
            if range.count > Self.longRange {
                Button { draft = Double(value) } label: { label.frame(minHeight: Metrics.touchTarget).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .popover(isPresented: Binding { draft != nil } set: { if !$0 { draft = nil } }) { slider }
            } else {
                label
            }
            button(Symbols.more, offset: 1)
        }
        .background(theme.muted, in: Shapes.button)
        .overlay { Shapes.button.strokeBorder(theme.hair, lineWidth: Metrics.hairline) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: change(by: 1)
            case .decrement: change(by: -1)
            @unknown default: break
            }
        }
    }

    private var label: some View {
        Text("\(title) \(value)")
            .font(Typography.control.monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(Typography.minimumScale)
    }

    private var slider: some View {
        VStack(spacing: Metrics.Space.s) {
            Text("\(title) \(Int(draft ?? Double(value)))").font(Typography.stamp)
            Slider(value: Binding { draft ?? Double(value) } set: { draft = $0 }, in: Double(range.lowerBound)...Double(range.upperBound), step: 1) {
                Text(title)
            } minimumValueLabel: {
                Text("\(range.lowerBound)").font(Typography.detail)
            } maximumValueLabel: {
                Text("\(range.upperBound)").font(Typography.detail)
            } onEditingChanged: { isEditing in
                if !isEditing, let draft { value = Int(draft) }
            }
        }
        .padding(Metrics.Space.l)
        .frame(width: Metrics.popover)
        .presentationCompactAdaptation(.popover)
    }

    private func button(_ symbol: String, offset: Int) -> some View {
        Button { change(by: offset) } label: {
            Image(systemName: symbol)
                .font(Typography.control)
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(!range.contains(value + offset))
    }

    private func change(by offset: Int) {
        guard range.contains(value + offset) else { return }
        value += offset
    }
}

struct InfoRow: View {
    @Environment(\.theme) private var theme
    let title: String
    let value: String
    var isWarning = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.Space.m) {
            Text(title)
                .foregroundStyle(theme.textSecondary)
            Spacer(minLength: Metrics.Space.s)
            if isWarning {
                Image(systemName: Symbols.warning)
                    .foregroundStyle(theme.warning)
                    .accessibilityHidden(true)
            }
            Text(value)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
        .font(Typography.body)
        .accessibilityElement(children: .combine)
    }
}

struct SheetFrame<Content: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        NavigationStack {
            Form { content.listRowBackground(theme.surface).listRowSeparatorTint(theme.hair) }
                .listStyled()
                .scrollContentBackground(.hidden)
                .background(theme.background)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    DoneItem { dismiss() }
                }
        }
    }
}

struct DoneItem: ToolbarContent {
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button(Strings.done, action: action).buttonStyle(.pill).fixedSize()
        }
        .sharedBackgroundVisibility(.hidden)
    }
}

struct SectionHeader: View {
    @Environment(\.theme) private var theme
    let text: String

    var body: some View { Text(text).font(Typography.detail).foregroundStyle(theme.textSecondary).textCase(nil) }
}

// Actions in lists are gold, switches are drawn like the rest of the sheet.
private struct ListStyled: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .font(Typography.body)
            .toggleStyle(StampToggleStyle())
            .tint(theme.accent)
    }
}

extension View {
    func listStyled() -> some View { modifier(ListStyled()) }
}

struct StampToggleStyle: ToggleStyle {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let isOn = configuration.isOn
        HStack(spacing: Metrics.Space.m) {
            VStack(alignment: .leading, spacing: Metrics.Space.xs) { configuration.label }
                .frame(maxWidth: .infinity, alignment: .leading)
            Shapes.track
                .fill(isOn ? theme.accentText : theme.muted)
                .overlay { if !isOn { Shapes.track.strokeBorder(theme.line, lineWidth: Metrics.hairline) } }
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Shapes.thumb
                        .fill(isOn ? theme.onAccent : theme.textSecondary)
                        .aspectRatio(1, contentMode: .fit)
                        .padding(Metrics.thumbInset)
                }
                .frame(width: Metrics.toggle.width, height: Metrics.toggle.height)
        }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(Motion.interface(reduceMotion: reduceMotion)) { configuration.isOn.toggle() } }
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch) }
    }
}
