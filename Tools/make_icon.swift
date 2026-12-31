import AppKit

// Draws the icon and the splash mark: the letter B as two bays of a facade with one lit window.
// Run: swift Tools/make_icon.swift

let assets = URL(fileURLWithPath: "Bino/Resources/Assets.xcassets")

func color(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func draw(_ path: String, top: Int, bottom: Int, line: Int, window: (Int, Int), size: Int = 1024) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.translateBy(x: 0, y: CGFloat(size))
    context.scaleBy(x: CGFloat(size) / 1024, y: -CGFloat(size) / 1024)
    func fill(_ from: Int, _ to: Int, _ start: CGPoint, _ end: CGPoint) {
        context.drawLinearGradient(CGGradient(colorsSpace: space, colors: [color(from), color(to)] as CFArray, locations: [0, 1])!, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    fill(top, bottom, .zero, CGPoint(x: 0, y: 1024))

    let width: CGFloat = 52
    func bay(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: radius)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
    let upper = CGRect(x: 330, y: 226, width: 322, height: 264), lower = CGRect(x: 330, y: 490, width: 390, height: 308)
    // Light behind the upper bay.
    context.saveGState()
    context.addPath(bay(upper.insetBy(dx: 46, dy: 46), 58))
    context.clip()
    fill(window.0, window.1, CGPoint(x: 0, y: upper.minY), CGPoint(x: 0, y: upper.maxY))
    context.restoreGState()
    context.setStrokeColor(color(line))
    context.setLineWidth(width)
    context.setLineJoin(.round)
    context.addPath(bay(upper, 104))
    context.addPath(bay(lower, 124))
    context.strokePath()
    // Slim mullions.
    context.setLineWidth(14)
    for x in [CGFloat(460), 590] {
        context.move(to: CGPoint(x: x, y: lower.minY))
        context.addLine(to: CGPoint(x: x, y: lower.maxY))
    }
    context.strokePath()

    let image = NSBitmapImageRep(cgImage: context.makeImage()!)
    try! image.representation(using: .png, properties: [:])!.write(to: assets.appending(path: path))
}

draw("AppIcon.appiconset/IconLight.png", top: 0xFFFFFF, bottom: 0xE9EDF3, line: 0x101828, window: (0xF3DFA9, 0xDDBB6B))
draw("AppIcon.appiconset/IconDark.png", top: 0x17274A, bottom: 0x0B1526, line: 0xF6F1E4, window: (0xF3DFA9, 0xDDBB6B))
draw("AppIcon.appiconset/IconTinted.png", top: 0x000000, bottom: 0x000000, line: 0xFFFFFF, window: (0x9A9A9A, 0x8A8A8A))
draw("Mark.imageset/MarkLight.png", top: 0xFFFFFF, bottom: 0xE9EDF3, line: 0x101828, window: (0xF3DFA9, 0xDDBB6B), size: 480)
draw("Mark.imageset/MarkDark.png", top: 0x17274A, bottom: 0x0B1526, line: 0xF6F1E4, window: (0xF3DFA9, 0xDDBB6B), size: 480)
