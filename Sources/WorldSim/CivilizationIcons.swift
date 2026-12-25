import Foundation
import CoreGraphics
import Metal

/// Draws a 6 x 3 atlas whose first four cells hold map marker icons:
/// 0 = capital (grand temple with star), 1 = city (houses and tower), 2 = town
/// (smaller huts), 3 = crossed swords (a war in progress, drawn in its own
/// steel and gold colours and not tinted by the shader). City icons are drawn
/// in light neutral tones and tinted with the owning nation's colour in Metal.
enum CivilizationIcons {
    static let cellSize = 160
    static let columns = 6
    static let rows = 3
    static var width: Int { cellSize * columns }
    static var height: Int { cellSize * rows }

    private static let cs = CGColorSpace(name: CGColorSpace.sRGB)!

    static func renderRGBA() -> (bytes: [UInt8], width: Int, height: Int) {
        let w = width, h = height
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info) else {
            return ([UInt8](repeating: 0, count: w * h * 4), w, h)
        }
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        for icon in 0..<4 {
            ctx.saveGState()
            ctx.translateBy(x: CGFloat(icon * cellSize), y: CGFloat(h - cellSize))
            ctx.clip(to: CGRect(x: 0, y: 0, width: cellSize, height: cellSize))
            switch icon {
            case 0: drawCapital(ctx)
            case 1: drawCity(ctx)
            case 2: drawTown(ctx)
            default: drawSwords(ctx)
            }
            ctx.restoreGState()
        }

        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        if let data = ctx.data {
            bytes.withUnsafeMutableBytes { dst in
                if let base = dst.baseAddress { memcpy(base, data, w * h * 4) }
            }
        }
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let a = Int(bytes[i + 3])
            if a > 0 && a < 255 {
                bytes[i + 0] = UInt8(min(255, (Int(bytes[i + 0]) * 255 + a / 2) / a))
                bytes[i + 1] = UInt8(min(255, (Int(bytes[i + 1]) * 255 + a / 2) / a))
                bytes[i + 2] = UInt8(min(255, (Int(bytes[i + 2]) * 255 + a / 2) / a))
            }
        }
        return (bytes, w, h)
    }

    static func makeTexture(device: MTLDevice) -> MTLTexture? {
        let r = renderRGBA()
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: r.width, height: r.height, mipmapped: false)
        desc.usage = [.shaderRead]
        desc.storageMode = .shared
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        tex.label = "CityIcons"
        r.bytes.withUnsafeBytes { raw in
            tex.replace(region: MTLRegionMake2D(0, 0, r.width, r.height), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: r.width * 4)
        }
        return tex
    }

    // MARK: Drawing helpers

    private static func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: cs, components: [r, g, b, a])!
    }

    private static func gradient(_ ctx: CGContext, colors: [CGColor], locations: [CGFloat], from: CGPoint, to: CGPoint) {
        guard let g = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locations) else { return }
        ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private static func softShadow(_ ctx: CGContext, center: CGPoint, rx: CGFloat, ry: CGFloat, alpha: CGFloat = 0.6) {
        guard let g = CGGradient(colorsSpace: cs, colors: [col(0, 0, 0, alpha), col(0, 0, 0, alpha * 0.4), col(0, 0, 0, 0)] as CFArray, locations: [0, 0.55, 1]) else { return }
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.scaleBy(x: 1.0, y: ry / rx)
        ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: rx, options: [])
        ctx.restoreGState()
    }

    private static func outlined(_ ctx: CGContext, _ path: CGPath, fill: [CGColor], from: CGPoint, to: CGPoint, outlineAlpha: CGFloat = 0.80, lineWidth: CGFloat = 3.2) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        gradient(ctx, colors: fill, locations: [0, 1], from: from, to: to)
        ctx.restoreGState()
        ctx.addPath(path)
        ctx.setStrokeColor(col(0.02, 0.025, 0.04, outlineAlpha))
        ctx.setLineWidth(lineWidth)
        ctx.setLineJoin(.round)
        ctx.strokePath()
    }

    private static func star(_ ctx: CGContext, center: CGPoint, outer: CGFloat, inner: CGFloat, points: Int, color: CGColor) {
        let p = CGMutablePath()
        for i in 0..<(points * 2) {
            let r = i % 2 == 0 ? outer : inner
            let ang = CGFloat(i) / CGFloat(points * 2) * 2 * .pi + .pi / 2
            let pt = CGPoint(x: center.x + cos(ang) * r, y: center.y + sin(ang) * r)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        ctx.addPath(p)
        ctx.setFillColor(color)
        ctx.fillPath()
        ctx.addPath(p)
        ctx.setStrokeColor(col(0.05, 0.04, 0.03, 0.75))
        ctx.setLineWidth(2.2)
        ctx.setLineJoin(.round)
        ctx.strokePath()
    }

    // MARK: Icons

    private static func drawTown(_ ctx: CGContext) {
        softShadow(ctx, center: CGPoint(x: 80, y: 34), rx: 58, ry: 17, alpha: 0.55)
        let dark = col(0.50, 0.52, 0.58)
        let mid = col(0.78, 0.80, 0.86)
        let light = col(0.98, 0.98, 1.0)
        // Left hut.
        let lh = CGMutablePath()
        lh.move(to: CGPoint(x: 32, y: 44)); lh.addLine(to: CGPoint(x: 56, y: 86)); lh.addLine(to: CGPoint(x: 80, y: 44)); lh.closeSubpath()
        outlined(ctx, lh, fill: [light, mid], from: CGPoint(x: 56, y: 86), to: CGPoint(x: 56, y: 44))
        // Hut body.
        let lb = CGMutablePath()
        lb.addRoundedRect(in: CGRect(x: 42, y: 28, width: 28, height: 24), cornerWidth: 3, cornerHeight: 3)
        outlined(ctx, lb, fill: [light, mid], from: CGPoint(x: 42, y: 52), to: CGPoint(x: 70, y: 28), lineWidth: 2.6)
        // Right hut.
        let rh = CGMutablePath()
        rh.move(to: CGPoint(x: 82, y: 46)); rh.addLine(to: CGPoint(x: 108, y: 92)); rh.addLine(to: CGPoint(x: 134, y: 46)); rh.closeSubpath()
        outlined(ctx, rh, fill: [light, mid], from: CGPoint(x: 108, y: 92), to: CGPoint(x: 108, y: 46))
        let rb = CGMutablePath()
        rb.addRoundedRect(in: CGRect(x: 93, y: 28, width: 30, height: 25), cornerWidth: 3, cornerHeight: 3)
        outlined(ctx, rb, fill: [light, mid], from: CGPoint(x: 93, y: 53), to: CGPoint(x: 123, y: 28), lineWidth: 2.6)
        // Door and window.
        ctx.setFillColor(col(0.08, 0.10, 0.16, 0.78))
        ctx.fill(CGRect(x: 52, y: 28, width: 8, height: 14))
        ctx.fill(CGRect(x: 103, y: 28, width: 9, height: 15))
        ctx.setFillColor(col(0.98, 0.86, 0.52, 0.95))
        ctx.fill(CGRect(x: 61, y: 35, width: 4, height: 5))
        ctx.fill(CGRect(x: 114, y: 35, width: 4, height: 5))
        _ = dark
    }

    private static func drawCity(_ ctx: CGContext) {
        softShadow(ctx, center: CGPoint(x: 80, y: 32), rx: 66, ry: 18, alpha: 0.6)
        let mid = col(0.76, 0.79, 0.86)
        let light = col(0.98, 0.98, 1.0)
        // Back wall.
        let wall = CGMutablePath()
        wall.addRoundedRect(in: CGRect(x: 34, y: 30, width: 92, height: 48), cornerWidth: 4, cornerHeight: 4)
        outlined(ctx, wall, fill: [mid, col(0.58, 0.62, 0.72)], from: CGPoint(x: 80, y: 78), to: CGPoint(x: 80, y: 30))
        // Battlements.
        for i in 0..<6 {
            let x = 36 + CGFloat(i) * 15.0
            let crenel = CGMutablePath()
            crenel.addRect(CGRect(x: x, y: 76, width: 9, height: 11))
            outlined(ctx, crenel, fill: [light, mid], from: CGPoint(x: x, y: 87), to: CGPoint(x: x + 9, y: 76), lineWidth: 2.4)
        }
        // Tower.
        let tower = CGMutablePath()
        tower.addRoundedRect(in: CGRect(x: 64, y: 56, width: 32, height: 62), cornerWidth: 4, cornerHeight: 4)
        outlined(ctx, tower, fill: [light, mid], from: CGPoint(x: 64, y: 118), to: CGPoint(x: 96, y: 56))
        let roof = CGMutablePath()
        roof.move(to: CGPoint(x: 58, y: 114)); roof.addLine(to: CGPoint(x: 80, y: 140)); roof.addLine(to: CGPoint(x: 102, y: 114)); roof.closeSubpath()
        outlined(ctx, roof, fill: [light, mid], from: CGPoint(x: 80, y: 140), to: CGPoint(x: 80, y: 114))
        // Gate and windows.
        ctx.setFillColor(col(0.08, 0.10, 0.16, 0.80))
        let gate = CGMutablePath()
        gate.move(to: CGPoint(x: 71, y: 30)); gate.addLine(to: CGPoint(x: 71, y: 48)); gate.addQuadCurve(to: CGPoint(x: 89, y: 48), control: CGPoint(x: 80, y: 58)); gate.addLine(to: CGPoint(x: 89, y: 30)); gate.closeSubpath()
        ctx.addPath(gate); ctx.fillPath()
        for p in [CGPoint(x: 49, y: 56), CGPoint(x: 60, y: 56), CGPoint(x: 100, y: 56), CGPoint(x: 111, y: 56), CGPoint(x: 80, y: 84)] {
            ctx.setFillColor(col(0.98, 0.86, 0.52, 0.95))
            ctx.fillEllipse(in: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
        }
    }

    private static func drawCapital(_ ctx: CGContext) {
        softShadow(ctx, center: CGPoint(x: 80, y: 30), rx: 72, ry: 20, alpha: 0.65)
        let light = col(1.0, 1.0, 1.0)
        let mid = col(0.80, 0.82, 0.88)
        let dark = col(0.58, 0.62, 0.72)
        // Stepped platform.
        let step1 = CGMutablePath()
        step1.addRoundedRect(in: CGRect(x: 20, y: 22, width: 120, height: 16), cornerWidth: 4, cornerHeight: 4)
        outlined(ctx, step1, fill: [light, mid], from: CGPoint(x: 80, y: 38), to: CGPoint(x: 80, y: 22))
        let step2 = CGMutablePath()
        step2.addRoundedRect(in: CGRect(x: 32, y: 38, width: 96, height: 12), cornerWidth: 3, cornerHeight: 3)
        outlined(ctx, step2, fill: [light, mid], from: CGPoint(x: 80, y: 50), to: CGPoint(x: 80, y: 38))
        // Columns and entablature.
        for i in 0..<5 {
            let x = 46 + CGFloat(i) * 17.0
            let colP = CGMutablePath()
            colP.addRoundedRect(in: CGRect(x: x, y: 50, width: 12, height: 46), cornerWidth: 3, cornerHeight: 3)
            outlined(ctx, colP, fill: [light, mid], from: CGPoint(x: x, y: 96), to: CGPoint(x: x + 12, y: 50), lineWidth: 2.4)
        }
        let pediment = CGMutablePath()
        pediment.move(to: CGPoint(x: 28, y: 96)); pediment.addLine(to: CGPoint(x: 80, y: 132)); pediment.addLine(to: CGPoint(x: 132, y: 96)); pediment.closeSubpath()
        outlined(ctx, pediment, fill: [light, mid], from: CGPoint(x: 80, y: 132), to: CGPoint(x: 80, y: 96))
        // Door.
        ctx.setFillColor(col(0.08, 0.10, 0.16, 0.82))
        ctx.fill(CGRect(x: 70, y: 38, width: 20, height: 32))
        // Gold-ish star above the pediment.
        star(ctx, center: CGPoint(x: 80, y: 128), outer: 20, inner: 8.5, points: 5, color: col(1.0, 0.82, 0.30))
        _ = dark
    }

    /// Crossing swords: the war marker drawn at the front line between two
    /// nations at war. Two steel blades with gold guards and pommels.
    private static func drawSwords(_ ctx: CGContext) {
        softShadow(ctx, center: CGPoint(x: 80, y: 34), rx: 64, ry: 18, alpha: 0.62)
        drawSword(ctx, angle: CGFloat(-40 * Double.pi / 180))
        drawSword(ctx, angle: CGFloat(40 * Double.pi / 180))
    }

    private static func drawSword(_ ctx: CGContext, angle: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: 80, y: 74)
        ctx.scaleBy(x: 1.06, y: 1.06)
        ctx.rotate(by: angle)

        // Blade (pointing up).
        let blade = CGMutablePath()
        blade.move(to: CGPoint(x: -9, y: 8))
        blade.addLine(to: CGPoint(x: -8, y: 54))
        blade.addLine(to: CGPoint(x: 0, y: 68))
        blade.addLine(to: CGPoint(x: 8, y: 54))
        blade.addLine(to: CGPoint(x: 9, y: 8))
        blade.closeSubpath()
        outlined(ctx, blade, fill: [col(1.0, 1.0, 1.0), col(0.60, 0.67, 0.78)],
                 from: CGPoint(x: -8, y: 8), to: CGPoint(x: 8, y: 60), outlineAlpha: 0.92, lineWidth: 3.4)
        // Fuller (centre groove).
        ctx.setStrokeColor(col(0.40, 0.46, 0.58, 0.85))
        ctx.setLineWidth(2.0)
        ctx.move(to: CGPoint(x: 0, y: 14))
        ctx.addLine(to: CGPoint(x: 0, y: 56))
        ctx.strokePath()

        // Crossguard.
        let guardP = CGMutablePath()
        guardP.addRoundedRect(in: CGRect(x: -24, y: 1, width: 48, height: 11), cornerWidth: 4, cornerHeight: 4)
        outlined(ctx, guardP, fill: [col(1.0, 0.90, 0.52), col(0.84, 0.58, 0.18)],
                 from: CGPoint(x: 0, y: 12), to: CGPoint(x: 0, y: 1), outlineAlpha: 0.9, lineWidth: 2.8)

        // Grip.
        let gripP = CGMutablePath()
        gripP.addRoundedRect(in: CGRect(x: -6, y: -28, width: 12, height: 30), cornerWidth: 3, cornerHeight: 3)
        outlined(ctx, gripP, fill: [col(0.58, 0.36, 0.20), col(0.30, 0.18, 0.10)],
                 from: CGPoint(x: -6, y: -28), to: CGPoint(x: 6, y: 2), outlineAlpha: 0.9, lineWidth: 2.6)

        // Pommel.
        let pom = CGMutablePath()
        pom.addEllipse(in: CGRect(x: -10, y: -42, width: 20, height: 19))
        outlined(ctx, pom, fill: [col(1.0, 0.90, 0.52), col(0.84, 0.58, 0.18)],
                 from: CGPoint(x: -8, y: -23), to: CGPoint(x: 8, y: -42), outlineAlpha: 0.9, lineWidth: 2.6)
        ctx.restoreGState()
    }

}
