import CoreGraphics
import RealityKit
import UIKit

// Four quiet prints in one picture, two by two.
@MainActor
enum ArtPainter {
    static func texture() -> TextureResource? {
        let cell: CGFloat = 512, format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let paper = UIColor(red: 0.93, green: 0.91, blue: 0.87, alpha: 1), ink = UIColor(red: 0.13, green: 0.16, blue: 0.22, alpha: 1)
        let clay = UIColor(red: 0.72, green: 0.52, blue: 0.40, alpha: 1), sage = UIColor(red: 0.56, green: 0.62, blue: 0.56, alpha: 1), sand = UIColor(red: 0.84, green: 0.76, blue: 0.64, alpha: 1)
        let image = UIGraphicsImageRenderer(size: CGSize(width: cell * 2, height: cell * 2), format: format).image { renderer in
            let context = renderer.cgContext
            paper.setFill()
            context.fill(CGRect(x: 0, y: 0, width: cell * 2, height: cell * 2))
            func shape(_ color: UIColor, _ path: UIBezierPath) {
                color.setFill()
                path.fill()
            }
            func part(_ column: Int, _ row: Int, _ draw: () -> Void) {
                context.saveGState()
                context.translateBy(x: CGFloat(column) * cell, y: CGFloat(row) * cell)
                context.clip(to: CGRect(x: 60, y: 60, width: cell - 120, height: cell - 120))
                draw()
                context.restoreGState()
            }
            part(0, 0) {
                for (index, tone) in [sand, clay, ink].enumerated() {
                    let radius = 170 - CGFloat(index) * 52
                    shape(tone, UIBezierPath(arcCenter: CGPoint(x: 256, y: 400), radius: radius, startAngle: .pi, endAngle: 0, clockwise: true))
                }
                shape(clay, UIBezierPath(ovalIn: CGRect(x: 330, y: 100, width: 62, height: 62)))
            }
            part(1, 0) {
                ink.setStroke()
                for line in 0..<15 {
                    let path = UIBezierPath(), y = 120 + CGFloat(line) * 20
                    path.move(to: CGPoint(x: 60, y: y))
                    for x in stride(from: CGFloat(60), through: 452, by: 6) {
                        let bump = exp(-pow((x - 250) / 80, 2)) * CGFloat(line) * 6
                        path.addLine(to: CGPoint(x: x, y: y - bump * (1 + 0.25 * sin(x / 17 + CGFloat(line)))))
                    }
                    path.lineWidth = 2.5
                    path.stroke()
                }
            }
            part(0, 1) {
                for (index, tone) in [sand, sage, sage.mixed(with: ink, 0.45), ink].enumerated() {
                    let path = UIBezierPath(), low = 210 + CGFloat(index) * 62
                    path.move(to: CGPoint(x: 60, y: 460))
                    for x in stride(from: CGFloat(60), through: 460, by: 8) { path.addLine(to: CGPoint(x: x, y: low + 34 * sin(x / 64 + CGFloat(index) * 1.9) + 12 * sin(x / 23))) }
                    path.addLine(to: CGPoint(x: 460, y: 460))
                    shape(tone, path)
                }
                shape(clay, UIBezierPath(ovalIn: CGRect(x: 280, y: 96, width: 76, height: 76)))
            }
            part(1, 1) {
                shape(sage, UIBezierPath(roundedRect: CGRect(x: 110, y: 120, width: 130, height: 270), cornerRadius: 65))
                shape(ink, UIBezierPath(roundedRect: CGRect(x: 262, y: 200, width: 130, height: 190), cornerRadius: 65))
                shape(sand, UIBezierPath(ovalIn: CGRect(x: 268, y: 92, width: 90, height: 90)))
            }
        }
        return image.cgImage.flatMap { try? TextureResource(image: $0, options: .init(semantic: .color)) }
    }
}
