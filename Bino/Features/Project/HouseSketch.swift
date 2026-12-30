import BinoCore
import SwiftUI

// South view of a house drawn from the same data as the 3D scene.
struct HouseSketch: View {
    let house: House
    var floorsBuilt: [Int]?
    var isFinished = true

    var body: some View {
        Canvas { context, size in
            let boxes = house.parts.map { part -> (part: HousePart, left: Double, width: Double) in
                let angle = abs(part.rotation) * .pi / 180
                let width = part.width * cos(angle) + part.depth * sin(angle)
                return (part, part.x - width / 2, width)
            }
            let left = boxes.map(\.left).min() ?? 0, right = boxes.map { $0.left + $0.width }.max() ?? 1
            let scale = min(size.width / (right - left), size.height / (house.height + 4))
            let shift = (size.width - (right - left) * scale) / 2
            let look = house.look
            let wall = Materials.material(look.facade).color, detail = Materials.material(look.accent).color
            for box in boxes.sorted(by: { $0.part.z < $1.part.z }) {
                let part = box.part, built = floorsBuilt?[part.id] ?? part.floors
                guard built > 0 else { continue }
                let frame = CGRect(
                    x: shift + (box.left - left) * scale, y: size.height - Double(part.baseFloor + built) * House.floorHeight * scale,
                    width: box.width * scale, height: Double(built) * House.floorHeight * scale
                )
                context.fill(Path(frame), with: .color(isFinished ? wall : Color("Scene/Concrete")))
                context.stroke(Path(frame), with: .color(detail), lineWidth: Metrics.hairline)
                let columns = max(2, Int(box.width / 4)), floor = House.floorHeight * scale, step = frame.width / Double(columns)
                for row in 0..<built {
                    for column in 0..<columns {
                        let window = CGRect(
                            x: frame.minX + step * (Double(column) + 0.24), y: frame.minY + floor * (Double(row) + 0.2),
                            width: step * 0.52, height: floor * 0.55
                        )
                        context.fill(Path(window), with: .color(Color("Scene/Glass")))
                    }
                }
                guard isFinished else { continue }
                if look.roof == .pitched {
                    var roof = Path()
                    roof.move(to: CGPoint(x: frame.minX, y: frame.minY))
                    roof.addLine(to: CGPoint(x: frame.midX, y: frame.minY - part.depth * 0.35 * scale))
                    roof.addLine(to: CGPoint(x: frame.maxX, y: frame.minY))
                    context.fill(roof, with: .color(detail))
                } else {
                    let color = look.roof == .garden ? Color("Scene/Leaves") : detail
                    context.fill(
                        Path(CGRect(x: frame.minX, y: frame.minY - scale, width: frame.width, height: scale * 1.2)), with: .color(color)
                    )
                }
            }
        }
        .accessibilityHidden(true)
    }
}
