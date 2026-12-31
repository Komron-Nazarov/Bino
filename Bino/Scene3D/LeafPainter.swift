import CoreGraphics

// A twig with many leaves for the crown cards. Grey, the tint adds the colour.
enum LeafPainter {
    static func paint(isMask: Bool) -> CGImage? {
        let size = 512
        guard let context = CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(gray: isMask ? 0 : 0.55, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: size, height: size))
        var random = NoiseGenerator(state: 99)
        for index in 0..<130 {
            let angle = CGFloat(random.next()) * 2 * .pi, radius = CGFloat(random.next()).squareRoot() * 196
            let x = 256 + cos(angle) * radius, y = 256 + sin(angle) * radius
            let length = 52 + CGFloat(random.next()) * 34, width = length * 0.44
            context.saveGState()
            context.translateBy(x: x, y: y)
            context.rotate(by: angle + (CGFloat(random.next()) - 0.5) * 2)
            let leaf = CGMutablePath()
            leaf.move(to: CGPoint(x: -length / 2, y: 0))
            leaf.addQuadCurve(to: CGPoint(x: length / 2, y: 0), control: CGPoint(x: 0, y: width))
            leaf.addQuadCurve(to: CGPoint(x: -length / 2, y: 0), control: CGPoint(x: 0, y: -width))
            let tone = 0.5 + 0.5 * CGFloat(index) / 130 * (0.7 + 0.3 * CGFloat(random.next()))
            context.setFillColor(gray: isMask ? 1 : tone, alpha: 1)
            context.addPath(leaf)
            context.fillPath()
            if !isMask {
                context.setStrokeColor(gray: tone * 0.75, alpha: 1)
                context.setLineWidth(1.6)
                context.move(to: CGPoint(x: -length / 2, y: 0))
                context.addLine(to: CGPoint(x: length / 2, y: 0))
                context.strokePath()
            }
            context.restoreGState()
        }
        return context.makeImage()
    }
}
