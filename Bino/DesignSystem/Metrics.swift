import CoreGraphics

enum Metrics {
    static let editBorder: CGFloat = 2
    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let panel: CGFloat = 20
        static let card: CGFloat = 16
        static let button: CGFloat = 12
        static let iconButton: CGFloat = 14
        static let track: CGFloat = 10
        static let thumb: CGFloat = 7
        static let tag: CGFloat = 8
        static let icon: CGFloat = 27
    }

    static let storey: CGFloat = 34
    static let houseColumn: CGFloat = 92
    static let popover: CGFloat = 300
    static let touchTarget: CGFloat = 44
    static let mainButton: CGFloat = 48
    static let hairline: CGFloat = 1
    static let faint = 0.3
    // The gold line runs inside a panel, like the frame of a drawing.
    static let frameInset: CGFloat = 6
    static let thumbInset: CGFloat = 3
    static let glyph: CGFloat = 30
    static let ground: CGFloat = 2
    static let mark = CGSize(width: 26, height: 26)
    static let toggle = CGSize(width: 50, height: 30)
    static let splashIcon: CGFloat = 120
    static let splashScale: CGFloat = 0.92
    static let swatch: CGFloat = 20
    static let chip: CGFloat = 36
    static let shade: CGFloat = 34
    static let panelMaxWidth: CGFloat = 560
    static let panelOpacity = 0.93
    static let pressedOpacity = 0.5
    static let dimmed = 0.25
    static let cell: CGFloat = 44
    static let cellRadius: CGFloat = 8
    static let material: CGFloat = 52
    static let sketch: CGFloat = 340
    static let catalogColumn: CGFloat = 150
    static let miniChart: CGFloat = 40
    static let miniChartWidth: CGFloat = 130
    static let planLabel: CGFloat = 34
    static let roomLabel = CGSize(width: 74, height: 36)
    static let narrowFlat: CGFloat = 46
    static let planReach: CGFloat = 22
    static let planInset: CGFloat = 34
    static let planOutline: CGFloat = 1.5
    static let warningOpacity = 0.28
    static let roomTint = 0.45
    static let furnitureOpacity = 0.85
    static let joystick: CGFloat = 96
    static let joystickKnob: CGFloat = 40
    static let miniMap: CGFloat = 88
    static let handle = CGSize(width: 36, height: 4)
    static let swipe: CGFloat = 16
    static let stepWidth: CGFloat = 40
    static let mapDot: CGFloat = 9
    static let dot: CGFloat = 5
    static let compass: CGFloat = 36
    static let chart: CGFloat = 220
    static let modeIcon: CGFloat = 20
    static let chartLine: CGFloat = 2
    static let selectionLine: CGFloat = 3
    static let progressLine: CGFloat = 3
    // Points for a metre of a house in the section.
    static let houseScale: CGFloat = 5
    static let planWindow: CGFloat = 4.8
    static let planHighlight: CGFloat = 8.5
    static let planNarrow: CGFloat = 88.4
    static let planPlate = CGSize(width: 81.6, height: 30.6)
    static let planPlateNarrow = CGSize(width: 40.8, height: 17)
    static let planMark: CGFloat = 27.2
    static let planMarkNarrow: CGFloat = 20.4

    // The picture for sharing a flat.
    enum Card {
        static let size = CGSize(width: 420, height: 724)
        static let frame: CGFloat = 10
        static let stamp: CGFloat = 60
        static let photo: CGFloat = 300
        static let plan: CGFloat = 250
        static let scale: CGFloat = 3
    }
}
