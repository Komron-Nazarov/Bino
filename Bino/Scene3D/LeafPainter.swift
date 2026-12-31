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
        // Leaves sit along twigs that fan out from the middle, so the outline stays loose.
        let twigs = 17, perTwig = 26
        for index in 0..<twigs * perTwig {
            let twig = index % twigs, share = CGFloat(index / twigs + 1) / CGFloat(perTwig)
            let reach: CGFloat = twig % 3 == 0 ? 226 : (twig % 3 == 1 ? 196 : 158)
            let bend = sin(CGFloat(twig) * 5.1) * 0.7, angle = (CGFloat(twig) / CGFloat(twigs)) * 2 * .pi + bend * share
            let spread = (CGFloat(random.next()) - 0.5) * 150 * (1.25 - 0.75 * share)
            let x = 256 + cos(angle) * reach * share - sin(angle) * spread, y = 256 + sin(angle) * reach * share + cos(angle) * spread
            let length = 22 + CGFloat(random.next()) * 16, width = length * 0.5
            context.saveGState()
            context.translateBy(x: x, y: y)
            context.rotate(by: angle + (CGFloat(random.next()) - 0.5) * 2.4)
            let leaf = CGMutablePath()
            leaf.move(to: CGPoint(x: -length / 2, y: 0))
            leaf.addQuadCurve(to: CGPoint(x: length / 2, y: 0), control: CGPoint(x: 0, y: width))
            leaf.addQuadCurve(to: CGPoint(x: -length / 2, y: 0), control: CGPoint(x: 0, y: -width))
            let tone = 0.5 + 0.5 * CGFloat(index) / CGFloat(twigs * perTwig) * (0.7 + 0.3 * CGFloat(random.next()))
            context.setFillColor(gray: isMask ? 1 : tone, alpha: 1)
            context.addPath(leaf)
            context.fillPath()
            if !isMask {
                context.setStrokeColor(gray: tone * 0.75, alpha: 1)
                context.setLineWidth(1)
                context.move(to: CGPoint(x: -length / 2, y: 0))
                context.addLine(to: CGPoint(x: length / 2, y: 0))
                context.strokePath()
            }
            context.restoreGState()
        }
        return context.makeImage()
    }
}
