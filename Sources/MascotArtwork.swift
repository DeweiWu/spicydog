import AppKit

/// Both poses share a fixed nose anchor. Rasterize only once, never on animation frames.
enum MascotArtwork {
    static let idle = draw(alert: false)
    static let excited = draw(alert: true)

    private static func draw(alert: Bool) -> CGImage? {
        guard let c = CGContext(data: nil, width: 480, height: 216, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.translateBy(x: 0, y: 216)
        c.scaleBy(x: 4, y: -4)
        c.setLineJoin(.round)
        c.setLineCap(.round)
        func color(_ rgb: Int) -> CGColor {
            CGColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                    blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
        let ink = color(0x24130C), fur = color(0xE9A15F), cream = color(0xFFF3DB)
        c.setStrokeColor(ink)
        func shape(_ path: CGPath, _ fill: CGColor, _ width: CGFloat = 2.8) {
            c.addPath(path)
            c.setFillColor(fill)
            c.setLineWidth(width)
            c.drawPath(using: .fillStroke)
        }
        let p = CGMutablePath()
        func move(_ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x: x, y: y)) }
        func line(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: CGPoint(x: x, y: y)) }
        func curve(_ a: CGFloat, _ b: CGFloat, _ d: CGFloat, _ e: CGFloat, _ x: CGFloat, _ y: CGFloat) {
            p.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a, y: b), control2: CGPoint(x: d, y: e))
        }
        move(23,45)
        curve(16,16,35,11,49,17)
        line(45,12); line(55,13)
        curve(60,8,72,4,79,5)
        line(74,10)
        if alert {
            curve(85,-3,100,2,105,15)
            curve(109,27,95,23,89,16)
        } else {
            curve(104,-1,119,16,117,28)
            curve(115,38,102,35,98,26)
            curve(95,21,92,20,89,20)
        }
        line(99,35); line(94,34); line(98,41); line(92,39)
        curve(89,55,47,56,23,45)
        p.closeSubpath()
        shape(p,fur)
        let grin = CGMutablePath()
        grin.move(to: CGPoint(x: 25,y: 46))
        grin.addCurve(to: CGPoint(x: 84,y: 29),control1: CGPoint(x: 54,y: 47),control2: CGPoint(x: 73,y: 30))
        grin.addCurve(to: CGPoint(x: 76,y: 48),control1: CGPoint(x: 94,y: 26),control2: CGPoint(x: 91,y: 42))
        grin.addQuadCurve(to: CGPoint(x: 25,y: 46),control: CGPoint(x: 50,y: 56))
        shape(grin,cream,2.4)
        c.setLineWidth(1.6)
        for (x,y) in [(51,44),(66,38),(79,32)] {
            c.move(to: CGPoint(x:x,y:y))
            c.addLine(to: CGPoint(x:x+4,y:x == 79 ? 43 : 49))
            c.strokePath()
        }
        let eye = CGMutablePath()
        eye.move(to: CGPoint(x: 54,y: 24))
        if alert {
            eye.addCurve(to: CGPoint(x: 74,y: 11),control1: CGPoint(x: 54,y: 13),control2: CGPoint(x: 69,y: 4))
            eye.addCurve(to: CGPoint(x: 54,y: 24),control1: CGPoint(x: 83,y: 24),control2: CGPoint(x: 56,y: 38))
            c.setFillColor(color(0xFFC530))
            for tri in [[106,10,110,0,115,3],[109,14,118,8,120,13]] {
                c.move(to: CGPoint(x:tri[0],y:tri[1]))
                c.addLine(to: CGPoint(x:tri[2],y:tri[3]))
                c.addLine(to: CGPoint(x:tri[4],y:tri[5]))
                c.fillPath()
            }
        } else {
            eye.addLine(to: CGPoint(x: 81,y: 13))
            eye.addCurve(to: CGPoint(x: 54,y: 24),control1: CGPoint(x: 79,y: 29),control2: CGPoint(x: 59,y: 34))
        }
        shape(eye,cream,2.6)
        c.setFillColor(ink)
        c.fillEllipse(in: CGRect(x:56,y:alert ? 17 : 22,width:6,height:alert ? 10 : 5))
        // Broad bridge and tapered tip wrap over the muzzle.
        let nose = CGMutablePath()
        nose.move(to: CGPoint(x: 3, y: 24))
        nose.addCurve(to: CGPoint(x: 40, y: 11), control1: CGPoint(x: 3, y: 13), control2: CGPoint(x: 24, y: 9))
        nose.addCurve(to: CGPoint(x: 48, y: 27), control1: CGPoint(x: 49, y: 12), control2: CGPoint(x: 52, y: 17))
        nose.addCurve(to: CGPoint(x: 25, y: 51), control1: CGPoint(x: 44, y: 40), control2: CGPoint(x: 33, y: 51))
        nose.addCurve(to: CGPoint(x: 3, y: 24), control1: CGPoint(x: 16, y: 51), control2: CGPoint(x: 3, y: 35))
        nose.closeSubpath()
        shape(nose,color(0x321F14),2.5)
        c.setStrokeColor(color(0xAC8060))
        c.setLineWidth(3)
        c.move(to: CGPoint(x: 10, y: 22))
        c.addQuadCurve(to: CGPoint(x: 23, y: 16), control: CGPoint(x: 13, y: 17))
        c.strokePath()
        return c.makeImage()
    }
}
