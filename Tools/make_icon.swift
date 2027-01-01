import AppKit

// Draws the icon and the splash mark: the letter B as a drawing of a house with a lit window and terraces.
// The same outline without a background is Glyph.imageset.
// Run: swift Tools/make_icon.swift

let assets = URL(fileURLWithPath: "Bino/Resources/Assets.xcassets")

func color(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

// Half a stadium: straight on the left, round on the right.
func bay(x: CGFloat, top: CGFloat, straight: CGFloat, radius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: x, y: top))
    path.addLine(to: CGPoint(x: x + straight, y: top))
    path.addArc(center: CGPoint(x: x + straight, y: top + radius), radius: radius, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
    path.addLine(to: CGPoint(x: x, y: top + radius * 2))
    path.closeSubpath()
    return path
}

func draw(_ path: String, paper: Int, line: Int, window: Int, share: CGFloat = 0.55, size: Int = 1024) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.setFillColor(color(paper))
    context.fill(CGRect(x: 0, y: 0, width: size, height: size))

    // The mark lives on a grid of 64 and is 55.5 high. Its heavy left side asks for a small shift to the right.
    let scale = CGFloat(size) * share / 55.5
    context.translateBy(x: CGFloat(size) / 2, y: CGFloat(size) / 2)
    context.scaleBy(x: scale, y: -scale)
    context.translateBy(x: -31.3, y: -32.5)

    context.setStrokeColor(color(line))
    context.setLineWidth(5.5)
    context.setLineJoin(.round)
    context.addPath(bay(x: 14.5, top: 7.5, straight: 18, radius: 11.5))
    context.addPath(bay(x: 14.5, top: 30.5, straight: 21, radius: 13.5))
    context.strokePath()

    context.setFillColor(color(window))
    context.addPath(bay(x: 21, top: 14, straight: 11.5, radius: 5))
    context.fillPath()

    context.setFillColor(color(line))
    context.addLines(between: [(21, 51), (21, 37), (27.5, 37), (27.5, 41.7), (33.8, 41.7), (33.8, 46.3), (39.8, 46.3), (39.8, 51)].map { CGPoint(x: $0.0, y: $0.1) })
    context.closePath()
    context.fillPath()

    let image = NSBitmapImageRep(cgImage: context.makeImage()!)
    try! image.representation(using: .png, properties: [:])!.write(to: assets.appending(path: path))
}

draw("AppIcon.appiconset/IconLight.png", paper: 0xF7F3EB, line: 0x18233F, window: 0xE8CC87)
draw("AppIcon.appiconset/IconDark.png", paper: 0x0A1020, line: 0xF5F0E4, window: 0xE8CC87)
draw("AppIcon.appiconset/IconTinted.png", paper: 0x000000, line: 0xFFFFFF, window: 0xA0A0A0)
draw("Mark.imageset/MarkLight.png", paper: 0xF7F3EB, line: 0x18233F, window: 0xE8CC87, size: 480)
draw("Mark.imageset/MarkDark.png", paper: 0x18233F, line: 0xF5F0E4, window: 0xE8CC87, size: 480)
