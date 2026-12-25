import Foundation
import CoreGraphics
import Metal

/// Draws a 6 x 8 icon atlas for all 48 placeable resources. Metals are rendered
/// as polished metallic nuggets; energy, mineral and biological resources get
/// their own distinct iconography (flame, droplet, crystals, rocks, trees, ...).
/// (City and war markers use their own 6 x 3 atlas; the shader picks rows from
/// the instance's atlas flag.)
enum ResourceIcons {
    static let cellSize = 160
    static let columns = 6
    static let rows = 8
    static var width: Int { cellSize * columns }
    static var height: Int { cellSize * rows }

    private static let cs = CGColorSpace(name: CGColorSpace.sRGB)!

    // MARK: - Public API

    /// Renders the atlas as straight-alpha RGBA8 bytes in row-major order.
    static func renderRGBA() -> (bytes: [UInt8], width: Int, height: Int) {
        let w = width
        let h = height
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info) else {
            return ([UInt8](repeating: 0, count: w * h * 4), w, h)
        }
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        for type in ResourceType.allCases {
            let idx = type.atlasIndex
            let col = idx % columns
            let row = idx / columns
            let ox = CGFloat(col * cellSize)
            let oy = CGFloat(h - (row + 1) * cellSize)
            ctx.saveGState()
            ctx.translateBy(x: ox, y: oy)
            ctx.clip(to: CGRect(x: 0, y: 0, width: cellSize, height: cellSize))
            draw(type, ctx)
            ctx.restoreGState()
        }

        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        if let data = ctx.data {
            bytes.withUnsafeMutableBytes { dst in
                if let base = dst.baseAddress {
                    memcpy(base, data, w * h * 4)
                }
            }
        }
        // Convert CGContext's premultiplied RGBA to straight alpha for blending.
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
        let rendered = renderRGBA()
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: rendered.width, height: rendered.height, mipmapped: false)
        desc.usage = [.shaderRead]
        desc.storageMode = .shared
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        tex.label = "ResourceIcons"
        rendered.bytes.withUnsafeBytes { raw in
            tex.replace(
                region: MTLRegionMake2D(0, 0, rendered.width, rendered.height),
                mipmapLevel: 0,
                withBytes: raw.baseAddress!,
                bytesPerRow: rendered.width * 4
            )
        }
        return tex
    }

    // MARK: - Color helpers

    private static func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: cs, components: [r, g, b, a])!
    }

    private static func col(_ v: SIMD3<Float>, _ a: CGFloat = 1) -> CGColor {
        col(CGFloat(v.x), CGFloat(v.y), CGFloat(v.z), a)
    }

    private static func radial(_ ctx: CGContext, colors: [CGColor], locations: [CGFloat], center: CGPoint, radius: CGFloat, innerCenter: CGPoint? = nil, innerRadius: CGFloat = 0) {
        guard let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locations) else { return }
        ctx.drawRadialGradient(grad, startCenter: innerCenter ?? center, startRadius: innerRadius, endCenter: center, endRadius: radius, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private static func linear(_ ctx: CGContext, colors: [CGColor], locations: [CGFloat], from: CGPoint, to: CGPoint) {
        guard let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locations) else { return }
        ctx.drawLinearGradient(grad, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private static func softGlow(_ ctx: CGContext, center: CGPoint, radius: CGFloat, color: CGColor) {
        radial(ctx, colors: [color, color, color.copy(alpha: 0)!], locations: [0, 0.35, 1], center: center, radius: radius)
    }

    private static func smoothClosedPath(_ pts: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        let n = pts.count
        guard n > 2 else { return path }
        path.move(to: pts[0])
        for i in 0..<n {
            let p0 = pts[(i - 1 + n) % n]
            let p1 = pts[i]
            let p2 = pts[(i + 1) % n]
            let p3 = pts[(i + 2) % n]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6.0, y: p1.y + (p2.y - p0.y) / 6.0)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6.0, y: p2.y - (p3.y - p1.y) / 6.0)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        path.closeSubpath()
        return path
    }

    private static func sparkle(_ ctx: CGContext, center: CGPoint, radius: CGFloat, color: CGColor = col(1, 1, 1, 0.95)) {
        let p = CGMutablePath()
        let r = radius
        let w = radius * 0.22
        p.move(to: CGPoint(x: center.x, y: center.y + r))
        p.addQuadCurve(to: CGPoint(x: center.x + r, y: center.y), control: CGPoint(x: center.x + w, y: center.y + w))
        p.addQuadCurve(to: CGPoint(x: center.x, y: center.y - r), control: CGPoint(x: center.x + w, y: center.y - w))
        p.addQuadCurve(to: CGPoint(x: center.x - r, y: center.y), control: CGPoint(x: center.x - w, y: center.y - w))
        p.addQuadCurve(to: CGPoint(x: center.x, y: center.y + r), control: CGPoint(x: center.x - w, y: center.y + w))
        p.closeSubpath()
        ctx.addPath(p)
        ctx.setFillColor(color)
        ctx.fillPath()
        ctx.setFillColor(col(1, 1, 1, 0.95))
        ctx.fillEllipse(in: CGRect(x: center.x - r * 0.17, y: center.y - r * 0.17, width: r * 0.34, height: r * 0.34))
    }

    // MARK: - Dispatch

    private static func draw(_ type: ResourceType, _ ctx: CGContext) {
        switch type {
        case .iron, .copper, .tin, .gold, .silver, .platinum, .aluminum, .lead, .nickel,
             .zinc, .cobalt, .tungsten, .titanium, .chromium, .manganese, .rareEarths:
            drawMetal(type, ctx)
        case .coal, .oilShale, .tarSands: drawCoal(ctx)
        case .oil: drawOil(ctx)
        case .naturalGas: drawGas(ctx)
        case .uranium: drawUranium(ctx)
        case .peat: drawOreChunks(type, ctx)
        case .thorium, .graphite: drawCrystalCluster(type, ctx)
        case .quarry: drawQuarry(ctx)
        case .salt: drawSalt(ctx)
        case .sulfur: drawSulfur(ctx)
        case .gems: drawGems(ctx)
        case .limestone, .gypsum, .clay, .phosphate, .potash, .marble, .granite, .slate:
            drawOreChunks(type, ctx)
        case .wood: drawWood(ctx)
        case .wheat, .rice, .cotton, .wool, .rubber, .spices, .silk, .coffee, .sugar:
            drawBioSprig(type, ctx)
        case .fish:
            drawFish(type, ctx)
        }
    }

    // MARK: - Metals

    private struct MetalPalette {
        var light: CGColor
        var mid: CGColor
        var dark: CGColor
        var outline: CGColor
        var glow: CGColor
    }

    private static func metalPalette(_ type: ResourceType) -> MetalPalette {
        switch type {
        case .gold:
            return MetalPalette(light: col(1.0, 0.98, 0.72), mid: col(1.0, 0.77, 0.22), dark: col(0.55, 0.30, 0.03), outline: col(0.32, 0.16, 0.0, 0.85), glow: col(1.0, 0.78, 0.20, 0.42))
        case .silver:
            return MetalPalette(light: col(1.0, 1.0, 1.0), mid: col(0.80, 0.85, 0.92), dark: col(0.36, 0.42, 0.53), outline: col(0.19, 0.23, 0.31, 0.85), glow: col(0.82, 0.90, 1.0, 0.40))
        case .copper:
            return MetalPalette(light: col(1.0, 0.86, 0.68), mid: col(0.88, 0.44, 0.21), dark: col(0.42, 0.16, 0.05), outline: col(0.24, 0.08, 0.02, 0.85), glow: col(1.0, 0.52, 0.24, 0.42))
        case .tin:
            return MetalPalette(light: col(0.95, 0.99, 1.0), mid: col(0.64, 0.75, 0.86), dark: col(0.28, 0.38, 0.52), outline: col(0.14, 0.20, 0.29, 0.85), glow: col(0.68, 0.82, 1.0, 0.38))
        case .iron:
            return MetalPalette(light: col(1.0, 0.80, 0.68), mid: col(0.64, 0.29, 0.18), dark: col(0.27, 0.10, 0.06), outline: col(0.12, 0.04, 0.02, 0.88), glow: col(1.0, 0.46, 0.26, 0.40))
        case .platinum:
            return MetalPalette(light: col(1.0, 1.0, 1.0), mid: col(0.68, 0.84, 0.98), dark: col(0.27, 0.42, 0.60), outline: col(0.12, 0.20, 0.32, 0.85), glow: col(0.68, 0.90, 1.0, 0.42))
        case .aluminum:
            return MetalPalette(light: col(1.0, 1.0, 1.0), mid: col(0.75, 0.79, 0.84), dark: col(0.37, 0.42, 0.48), outline: col(0.19, 0.22, 0.26, 0.85), glow: col(0.84, 0.90, 0.97, 0.36))
        case .lead:
            return MetalPalette(light: col(0.82, 0.87, 1.0), mid: col(0.42, 0.48, 0.65), dark: col(0.17, 0.21, 0.35), outline: col(0.07, 0.09, 0.17, 0.88), glow: col(0.52, 0.62, 0.92, 0.40))
        case .nickel:
            return MetalPalette(light: col(0.94, 0.98, 0.88), mid: col(0.58, 0.66, 0.51), dark: col(0.25, 0.31, 0.22), outline: col(0.11, 0.14, 0.09, 0.85), glow: col(0.70, 0.82, 0.60, 0.38))
        default:
            // Generic metal derived from the resource's UI colour and halo.
            let b = type.uiRGB
            let g = type.glowRGB
            let light = SIMD3<Float>(b.x + (1 - b.x) * 0.62, b.y + (1 - b.y) * 0.62, b.z + (1 - b.z) * 0.62)
            let dark = SIMD3<Float>(b.x * 0.34, b.y * 0.34, b.z * 0.34)
            let outline = SIMD3<Float>(b.x * 0.16, b.y * 0.16, b.z * 0.16)
            return MetalPalette(light: col(light), mid: col(b), dark: col(dark), outline: col(outline, 0.88), glow: col(g, 0.42))
        }
    }

    private static func drawMetal(_ type: ResourceType, _ ctx: CGContext) {
        let p = metalPalette(type)
        softGlow(ctx, center: CGPoint(x: 80, y: 82), radius: 78, color: p.glow)
        // Back nuggets.
        nugget(ctx, center: CGPoint(x: 52, y: 104), rx: 27, ry: 21, rotation: 0.35, p: p, phase: 1)
        nugget(ctx, center: CGPoint(x: 111, y: 104), rx: 25, ry: 20, rotation: -0.42, p: p, phase: 2)
        // Front hero nugget.
        nugget(ctx, center: CGPoint(x: 81, y: 66), rx: 49, ry: 36, rotation: 0.06, p: p, phase: 0)
        // Metallic glints.
        sparkle(ctx, center: CGPoint(x: 121, y: 126), radius: 14)
        sparkle(ctx, center: CGPoint(x: 38, y: 129), radius: 7, color: col(1, 1, 1, 0.8))
        sparkle(ctx, center: CGPoint(x: 70, y: 78), radius: 6, color: col(1, 1, 1, 0.75))
    }

    private static func nugget(_ ctx: CGContext, center: CGPoint, rx: CGFloat, ry: CGFloat, rotation: CGFloat, p: MetalPalette, phase: Int) {
        let factors: [CGFloat] = [1.00, 0.88, 1.05, 0.94, 1.02, 0.86, 1.04, 0.93, 1.01, 0.90]
        let n = factors.count
        var pts: [CGPoint] = []
        for i in 0..<n {
            let ang = CGFloat(i) / CGFloat(n) * 2 * .pi + CGFloat(phase) * 0.37
            let r = factors[(i + phase) % n]
            // Slightly flatter bottom than top for a nugget silhouette.
            let sy = sin(ang) < 0 ? 0.86 : 1.0
            pts.append(CGPoint(x: cos(ang) * rx * r, y: sin(ang) * ry * r * sy))
        }
        let path = smoothClosedPath(pts)

        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: rotation)

        // Soft cast shadow.
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 9, color: col(0, 0, 0, 0.55))
        ctx.addPath(path)
        ctx.setFillColor(p.dark)
        ctx.fillPath()
        ctx.restoreGState()

        // Gradient fill.
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let dark2 = p.dark.copy(alpha: 1)!
        radial(
            ctx,
            colors: [p.light, p.mid, p.dark, dark2],
            locations: [0.0, 0.36, 0.78, 1.0],
            center: CGPoint(x: rx * 0.12, y: -ry * 0.10),
            radius: max(rx, ry) * 1.5,
            innerCenter: CGPoint(x: -rx * 0.36, y: ry * 0.42),
            innerRadius: 2
        )
        linear(ctx, colors: [col(0, 0, 0, 0), col(0, 0, 0, 0.36)], locations: [0.42, 1.0], from: CGPoint(x: 0, y: ry), to: CGPoint(x: 0, y: -ry))

        // Bright specular window and streak.
        ctx.saveGState()
        ctx.translateBy(x: -rx * 0.28, y: ry * 0.34)
        ctx.rotate(by: -0.42)
        ctx.setFillColor(col(1, 1, 1, 0.58))
        ctx.fillEllipse(in: CGRect(x: -rx * 0.34, y: -ry * 0.16, width: rx * 0.70, height: ry * 0.34))
        ctx.setFillColor(col(1, 1, 1, 0.82))
        ctx.fillEllipse(in: CGRect(x: -rx * 0.16, y: -ry * 0.08, width: rx * 0.26, height: ry * 0.18))
        ctx.restoreGState()

        // Lower reflected sheen.
        ctx.setFillColor(p.light.copy(alpha: 0.28)!)
        ctx.fillEllipse(in: CGRect(x: rx * 0.10, y: -ry * 0.74, width: rx * 0.62, height: ry * 0.18))
        ctx.restoreGState()

        // Dark metal outline and inner bevel.
        ctx.addPath(path)
        ctx.setStrokeColor(p.outline)
        ctx.setLineWidth(3.2)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.addPath(path)
        ctx.setStrokeColor(p.light.copy(alpha: 0.36)!)
        ctx.setLineWidth(1.3)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: - Coal

    private static func drawCoal(_ ctx: CGContext) {
        softGlow(ctx, center: CGPoint(x: 80, y: 78), radius: 76, color: col(0.38, 0.46, 0.64, 0.34))
        let light = col(0.34, 0.39, 0.50)
        let mid = col(0.13, 0.15, 0.21)
        let dark = col(0.035, 0.04, 0.06)
        softGlow(ctx, center: CGPoint(x: 80, y: 44), radius: 56, color: col(0, 0, 0, 0.5))
        angularChunk(ctx, points: [(50, 96), (72, 121), (100, 111), (104, 87), (76, 75), (52, 80)], light: light, mid: mid, dark: dark, highlight: CGPoint(x: 69, y: 103), phase: 1)
        angularChunk(ctx, points: [(94, 92), (120, 108), (133, 82), (126, 56), (102, 52), (88, 70)], light: light, mid: mid, dark: dark, highlight: CGPoint(x: 112, y: 86), phase: 2)
        angularChunk(ctx, points: [(44, 74), (66, 92), (106, 85), (121, 56), (102, 30), (66, 28), (40, 48)], light: light, mid: mid, dark: dark, highlight: CGPoint(x: 73, y: 70), phase: 0)
        sparkle(ctx, center: CGPoint(x: 108, y: 68), radius: 6, color: col(0.8, 0.9, 1.0, 0.5))
    }

    private static func angularChunk(_ ctx: CGContext, points: [(CGFloat, CGFloat)], light: CGColor, mid: CGColor, dark: CGColor, highlight: CGPoint, phase: Int) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: points[0].0, y: points[0].1))
        for p in points.dropFirst() { path.addLine(to: CGPoint(x: p.0, y: p.1)) }
        path.closeSubpath()

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -3), blur: 6, color: col(0, 0, 0, 0.5))
        ctx.addPath(path)
        ctx.setFillColor(mid)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        var minY: CGFloat = 999, maxY: CGFloat = -999
        for p in points { minY = min(minY, p.1); maxY = max(maxY, p.1) }
        linear(ctx, colors: [light, mid, dark, col(0, 0, 0, 0.9)], locations: [0, 0.30, 0.72, 1.0], from: CGPoint(x: highlight.x, y: maxY), to: CGPoint(x: highlight.x + 10, y: minY))
        // Facet highlight.
        let facet = CGMutablePath()
        let hp0 = CGPoint(x: points[0].0, y: points[0].1)
        let hp1 = CGPoint(x: points[1].0, y: points[1].1)
        let hp2 = CGPoint(x: points[2].0, y: points[2].1)
        facet.move(to: hp0)
        facet.addLine(to: CGPoint(x: (hp0.x + hp1.x) / 2, y: (hp0.y + hp1.y) / 2))
        facet.addLine(to: highlight)
        facet.addLine(to: CGPoint(x: (hp0.x + hp2.x) / 2, y: (hp0.y + hp2.y) / 2))
        facet.closeSubpath()
        ctx.addPath(facet)
        ctx.setFillColor(light.copy(alpha: 0.5)!)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.addPath(path)
        ctx.setStrokeColor(col(0.02, 0.02, 0.04, 0.9))
        ctx.setLineWidth(3)
        ctx.setLineJoin(.round)
        ctx.strokePath()
    }

    // MARK: - Oil

    private static func drawOil(_ ctx: CGContext) {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 80, y: 140))
        p.addCurve(to: CGPoint(x: 124, y: 64), control1: CGPoint(x: 94, y: 112), control2: CGPoint(x: 124, y: 94))
        p.addCurve(to: CGPoint(x: 80, y: 22), control1: CGPoint(x: 124, y: 38), control2: CGPoint(x: 104, y: 22))
        p.addCurve(to: CGPoint(x: 36, y: 64), control1: CGPoint(x: 56, y: 22), control2: CGPoint(x: 36, y: 38))
        p.addCurve(to: CGPoint(x: 80, y: 140), control1: CGPoint(x: 36, y: 94), control2: CGPoint(x: 66, y: 112))
        p.closeSubpath()

        softGlow(ctx, center: CGPoint(x: 80, y: 78), radius: 78, color: col(0.55, 0.34, 0.92, 0.42))
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -5), blur: 10, color: col(0, 0, 0, 0.55))
        ctx.addPath(p)
        ctx.setFillColor(col(0.02, 0.02, 0.05))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(p)
        ctx.clip()
        radial(ctx, colors: [col(0.26, 0.32, 0.52), col(0.10, 0.10, 0.17), col(0.025, 0.025, 0.05), col(0.01, 0.01, 0.02)], locations: [0, 0.35, 0.75, 1], center: CGPoint(x: 82, y: 62), radius: 68, innerCenter: CGPoint(x: 62, y: 98), innerRadius: 2)
        // Iridescent oil-film arcs.
        let bands: [(CGColor, CGPoint, CGPoint, CGPoint, CGPoint, CGFloat)] = [
            (col(0.25, 0.9, 0.95, 0.75), CGPoint(x: 46, y: 46), CGPoint(x: 58, y: 30), CGPoint(x: 74, y: 56), CGPoint(x: 64, y: 72), 5),
            (col(0.85, 0.4, 0.95, 0.6), CGPoint(x: 84, y: 34), CGPoint(x: 104, y: 42), CGPoint(x: 100, y: 62), CGPoint(x: 84, y: 58), 4),
            (col(0.35, 0.75, 1.0, 0.55), CGPoint(x: 104, y: 66), CGPoint(x: 116, y: 84), CGPoint(x: 88, y: 88), CGPoint(x: 80, y: 76), 4)
        ]
        for (c, p0, p1, p2, p3, w) in bands {
            let band = CGMutablePath()
            band.move(to: p0)
            band.addCurve(to: p3, control1: p1, control2: p2)
            ctx.addPath(band)
            ctx.setStrokeColor(c)
            ctx.setLineWidth(w)
            ctx.setLineCap(.round)
            ctx.strokePath()
        }
        // Glossy highlight.
        ctx.saveGState()
        ctx.translateBy(x: 62, y: 96)
        ctx.rotate(by: 0.45)
        ctx.setFillColor(col(1, 1, 1, 0.62))
        ctx.fillEllipse(in: CGRect(x: -16, y: -7, width: 32, height: 14))
        ctx.setFillColor(col(1, 1, 1, 0.85))
        ctx.fillEllipse(in: CGRect(x: -9, y: -3, width: 14, height: 6))
        ctx.restoreGState()
        ctx.restoreGState()

        ctx.addPath(p)
        ctx.setStrokeColor(col(0.5, 0.36, 0.9, 0.6))
        ctx.setLineWidth(2.4)
        ctx.strokePath()
        sparkle(ctx, center: CGPoint(x: 112, y: 112), radius: 7, color: col(1, 1, 1, 0.8))
    }

    // MARK: - Natural gas

    private static func drawGas(_ ctx: CGContext) {
        softGlow(ctx, center: CGPoint(x: 80, y: 76), radius: 80, color: col(0.25, 0.68, 1.0, 0.52))
        let outer = CGMutablePath()
        outer.move(to: CGPoint(x: 80, y: 144))
        outer.addCurve(to: CGPoint(x: 121, y: 74), control1: CGPoint(x: 96, y: 120), control2: CGPoint(x: 121, y: 104))
        outer.addCurve(to: CGPoint(x: 80, y: 20), control1: CGPoint(x: 121, y: 42), control2: CGPoint(x: 102, y: 20))
        outer.addCurve(to: CGPoint(x: 39, y: 70), control1: CGPoint(x: 58, y: 20), control2: CGPoint(x: 39, y: 40))
        outer.addCurve(to: CGPoint(x: 58, y: 98), control1: CGPoint(x: 39, y: 84), control2: CGPoint(x: 48, y: 92))
        outer.addCurve(to: CGPoint(x: 66, y: 80), control1: CGPoint(x: 62, y: 92), control2: CGPoint(x: 62, y: 86))
        outer.addCurve(to: CGPoint(x: 80, y: 144), control1: CGPoint(x: 80, y: 96), control2: CGPoint(x: 70, y: 118))
        outer.closeSubpath()

        ctx.setShadow(offset: .zero, blur: 16, color: col(0.25, 0.70, 1.0, 0.9))
        ctx.saveGState()
        ctx.addPath(outer)
        ctx.clip()
        linear(ctx, colors: [col(0.55, 0.88, 1.0), col(0.16, 0.55, 1.0), col(0.10, 0.28, 0.86), col(0.16, 0.20, 0.62)], locations: [0, 0.35, 0.75, 1], from: CGPoint(x: 80, y: 144), to: CGPoint(x: 80, y: 22))
        ctx.restoreGState()
        ctx.restoreGState()

        // Inner hot core.
        let inner = CGMutablePath()
        inner.move(to: CGPoint(x: 82, y: 104))
        inner.addCurve(to: CGPoint(x: 104, y: 64), control1: CGPoint(x: 92, y: 88), control2: CGPoint(x: 104, y: 78))
        inner.addCurve(to: CGPoint(x: 80, y: 38), control1: CGPoint(x: 104, y: 50), control2: CGPoint(x: 93, y: 38))
        inner.addCurve(to: CGPoint(x: 58, y: 64), control1: CGPoint(x: 67, y: 38), control2: CGPoint(x: 58, y: 50))
        inner.addCurve(to: CGPoint(x: 82, y: 104), control1: CGPoint(x: 58, y: 80), control2: CGPoint(x: 72, y: 92))
        inner.closeSubpath()
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 8, color: col(0.8, 0.97, 1.0, 0.9))
        ctx.addPath(inner)
        ctx.clip()
        radial(ctx, colors: [col(1, 1, 1), col(0.82, 0.96, 1.0), col(0.45, 0.82, 1.0)], locations: [0, 0.55, 1], center: CGPoint(x: 82, y: 62), radius: 38)
        ctx.restoreGState()
        ctx.restoreGState()

        ctx.addPath(outer)
        ctx.setStrokeColor(col(0.75, 0.95, 1.0, 0.55))
        ctx.setLineWidth(2.2)
        ctx.strokePath()
        sparkle(ctx, center: CGPoint(x: 60, y: 112), radius: 7)
    }

    // MARK: - Crystals helper

    private static func crystal(_ ctx: CGContext, base: CGPoint, tip: CGPoint, width: CGFloat, light: CGColor, mid: CGColor, dark: CGColor, outline: CGColor) {
        let dx = tip.x - base.x
        let dy = tip.y - base.y
        let len = max(sqrt(dx * dx + dy * dy), 1)
        let ux = dx / len, uy = dy / len
        let px = -uy, py = ux
        let w = width * 0.5
        let shoulder = 0.70
        let midBase = CGPoint(x: base.x + ux * len * 0.06, y: base.y + uy * len * 0.06)
        let shoulderL = CGPoint(x: base.x + ux * len * shoulder + px * w, y: base.y + uy * len * shoulder + py * w)
        let shoulderR = CGPoint(x: base.x + ux * len * shoulder - px * w, y: base.y + uy * len * shoulder - py * w)
        let baseL = CGPoint(x: base.x + px * w, y: base.y + py * w)
        let baseR = CGPoint(x: base.x - px * w, y: base.y - py * w)

        let left = CGMutablePath()
        left.move(to: baseL); left.addLine(to: shoulderL); left.addLine(to: tip); left.addLine(to: midBase); left.closeSubpath()
        let right = CGMutablePath()
        right.move(to: midBase); right.addLine(to: tip); right.addLine(to: shoulderR); right.addLine(to: baseR); right.closeSubpath()
        let whole = CGMutablePath()
        whole.move(to: baseL); whole.addLine(to: shoulderL); whole.addLine(to: tip); whole.addLine(to: shoulderR); whole.addLine(to: baseR); whole.closeSubpath()

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 5, color: col(0, 0, 0, 0.4))
        ctx.addPath(whole)
        ctx.setFillColor(mid)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(left); ctx.clip()
        linear(ctx, colors: [light, mid, dark], locations: [0, 0.55, 1], from: shoulderL, to: baseR)
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(right); ctx.clip()
        linear(ctx, colors: [mid, dark, col(0, 0, 0, 0.55)], locations: [0, 0.55, 1], from: shoulderR, to: baseL)
        ctx.restoreGState()

        // Central ridge highlight.
        ctx.move(to: CGPoint(x: base.x + ux * len * 0.10, y: base.y + uy * len * 0.10))
        ctx.addLine(to: CGPoint(x: tip.x - ux * len * 0.08, y: tip.y - uy * len * 0.08))
        ctx.setStrokeColor(col(1, 1, 1, 0.62))
        ctx.setLineWidth(2.2)
        ctx.setLineCap(.round)
        ctx.strokePath()

        ctx.addPath(whole)
        ctx.setStrokeColor(outline)
        ctx.setLineWidth(2.4)
        ctx.setLineJoin(.round)
        ctx.strokePath()
    }

    // MARK: - Uranium

    private static func drawUranium(_ ctx: CGContext) {
        softGlow(ctx, center: CGPoint(x: 80, y: 82), radius: 82, color: col(0.50, 1.0, 0.22, 0.50))
        // Host rock.
        ctx.setFillColor(col(0.16, 0.18, 0.15, 0.95))
        ctx.fillEllipse(in: CGRect(x: 27, y: 24, width: 108, height: 42))
        ctx.setFillColor(col(0.28, 0.31, 0.26, 0.9))
        ctx.fillEllipse(in: CGRect(x: 40, y: 40, width: 72, height: 26))

        let light = col(0.88, 1.0, 0.55)
        let mid = col(0.48, 0.88, 0.20)
        let dark = col(0.10, 0.40, 0.08)
        let outline = col(0.06, 0.25, 0.06, 0.9)

        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 12, color: col(0.55, 1.0, 0.25, 0.85))
        crystal(ctx, base: CGPoint(x: 58, y: 42), tip: CGPoint(x: 46, y: 112), width: 26, light: light, mid: mid, dark: dark, outline: outline)
        crystal(ctx, base: CGPoint(x: 100, y: 42), tip: CGPoint(x: 118, y: 106), width: 24, light: light, mid: mid, dark: dark, outline: outline)
        ctx.restoreGState()
        crystal(ctx, base: CGPoint(x: 80, y: 38), tip: CGPoint(x: 81, y: 142), width: 30, light: light, mid: mid, dark: dark, outline: outline)

        sparkle(ctx, center: CGPoint(x: 83, y: 122), radius: 9, color: col(0.95, 1.0, 0.85, 0.95))
        sparkle(ctx, center: CGPoint(x: 43, y: 122), radius: 7, color: col(0.85, 1.0, 0.7, 0.85))
        sparkle(ctx, center: CGPoint(x: 124, y: 118), radius: 6, color: col(0.85, 1.0, 0.7, 0.85))
    }

    // MARK: - Quarry stone

    private static func drawQuarry(_ ctx: CGContext) {
        softGlow(ctx, center: CGPoint(x: 80, y: 78), radius: 78, color: col(0.78, 0.80, 0.78, 0.34))
        let light = col(0.86, 0.85, 0.81)
        let mid = col(0.58, 0.57, 0.55)
        let dark = col(0.26, 0.26, 0.27)
        angularChunk(ctx, points: [(48, 92), (72, 124), (102, 118), (112, 86), (86, 68), (56, 72)], light: light, mid: mid, dark: dark, highlight: CGPoint(x: 77, y: 103), phase: 1)
        angularChunk(ctx, points: [(88, 80), (122, 98), (138, 66), (126, 38), (98, 36), (84, 56)], light: light, mid: mid, dark: dark, highlight: CGPoint(x: 111, y: 78), phase: 2)
        angularChunk(ctx, points: [(34, 64), (54, 84), (104, 78), (124, 44), (100, 22), (56, 22), (30, 40)], light: light, mid: mid, dark: dark, highlight: CGPoint(x: 68, y: 62), phase: 0)
        // Quarry chisel lines.
        ctx.setStrokeColor(col(1, 1, 1, 0.28))
        ctx.setLineWidth(2)
        ctx.move(to: CGPoint(x: 62, y: 60)); ctx.addLine(to: CGPoint(x: 88, y: 48))
        ctx.move(to: CGPoint(x: 72, y: 66)); ctx.addLine(to: CGPoint(x: 96, y: 54))
        ctx.strokePath()
    }

    // MARK: - Salt (isometric cubes)

    private static func drawSalt(_ ctx: CGContext) {
        softGlow(ctx, center: CGPoint(x: 80, y: 80), radius: 78, color: col(1.0, 0.92, 0.95, 0.40))
        isoCube(ctx, center: CGPoint(x: 56, y: 88), size: 42, top: col(1, 1, 1), left: col(0.95, 0.86, 0.90), right: col(0.74, 0.63, 0.72), outline: col(0.48, 0.38, 0.46, 0.8))
        isoCube(ctx, center: CGPoint(x: 105, y: 98), size: 34, top: col(0.99, 0.98, 1.0), left: col(0.90, 0.84, 0.92), right: col(0.68, 0.62, 0.78), outline: col(0.45, 0.40, 0.52, 0.8))
        isoCube(ctx, center: CGPoint(x: 80, y: 60), size: 56, top: col(1, 1, 1), left: col(0.96, 0.88, 0.92), right: col(0.72, 0.62, 0.72), outline: col(0.46, 0.36, 0.44, 0.85))
        sparkle(ctx, center: CGPoint(x: 66, y: 80), radius: 8)
        sparkle(ctx, center: CGPoint(x: 114, y: 118), radius: 6, color: col(1, 1, 1, 0.8))
    }

    private static func isoCube(_ ctx: CGContext, center: CGPoint, size: CGFloat, top: CGColor, left: CGColor, right: CGColor, outline: CGColor) {
        let hw = size * 0.52
        let hh = size * 0.27
        let depth = size * 0.62
        let topPt = CGPoint(x: center.x, y: center.y + hh + depth * 0.5)
        let leftTop = CGPoint(x: center.x - hw, y: center.y + depth * 0.5)
        let rightTop = CGPoint(x: center.x + hw, y: center.y + depth * 0.5)
        let midPt = CGPoint(x: center.x, y: center.y + depth * 0.5 - hh)
        let leftBottom = CGPoint(x: center.x - hw, y: center.y + depth * 0.5 - depth - hh * 0.1)
        let rightBottom = CGPoint(x: center.x + hw, y: center.y + depth * 0.5 - depth - hh * 0.1)
        let centerBottom = CGPoint(x: center.x, y: center.y + depth * 0.5 - hh - depth)

        // Left face.
        let lf = CGMutablePath()
        lf.move(to: leftTop); lf.addLine(to: midPt); lf.addLine(to: centerBottom); lf.addLine(to: leftBottom); lf.closeSubpath()
        ctx.addPath(lf); ctx.setFillColor(left); ctx.fillPath()
        // Right face.
        let rf = CGMutablePath()
        rf.move(to: rightTop); rf.addLine(to: midPt); rf.addLine(to: centerBottom); rf.addLine(to: rightBottom); rf.closeSubpath()
        ctx.addPath(rf); ctx.setFillColor(right); ctx.fillPath()
        // Top face.
        let tf = CGMutablePath()
        tf.move(to: topPt); tf.addLine(to: rightTop); tf.addLine(to: midPt); tf.addLine(to: leftTop); tf.closeSubpath()
        ctx.addPath(tf); ctx.setFillColor(top); ctx.fillPath()

        ctx.setStrokeColor(outline)
        ctx.setLineWidth(2.0)
        ctx.setLineJoin(.round)
        ctx.addPath(tf); ctx.strokePath()
        ctx.addPath(lf); ctx.strokePath()
        ctx.addPath(rf); ctx.strokePath()
    }

    // MARK: - Sulfur

    private static func drawSulfur(_ ctx: CGContext) {
        softGlow(ctx, center: CGPoint(x: 80, y: 82), radius: 80, color: col(1.0, 0.86, 0.20, 0.42))
        let light = col(1.0, 0.98, 0.62)
        let mid = col(1.0, 0.82, 0.16)
        let dark = col(0.62, 0.34, 0.02)
        let outline = col(0.36, 0.20, 0.0, 0.85)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -3), blur: 7, color: col(0, 0, 0, 0.35))
        crystal(ctx, base: CGPoint(x: 52, y: 38), tip: CGPoint(x: 38, y: 106), width: 30, light: light, mid: mid, dark: dark, outline: outline)
        crystal(ctx, base: CGPoint(x: 108, y: 38), tip: CGPoint(x: 122, y: 100), width: 28, light: light, mid: mid, dark: dark, outline: outline)
        ctx.restoreGState()
        crystal(ctx, base: CGPoint(x: 80, y: 32), tip: CGPoint(x: 84, y: 140), width: 36, light: light, mid: mid, dark: dark, outline: outline)
        // Small yellow chunks at base.
        angularChunk(ctx, points: [(44, 36), (60, 50), (80, 44), (86, 28), (64, 20), (46, 24)], light: light, mid: mid, dark: dark, highlight: CGPoint(x: 62, y: 38), phase: 1)
        sparkle(ctx, center: CGPoint(x: 116, y: 118), radius: 8)
    }

    // MARK: - Gems

    private static func drawGems(_ ctx: CGContext) {
        softGlow(ctx, center: CGPoint(x: 80, y: 80), radius: 82, color: col(0.40, 0.88, 1.0, 0.48))
        let topY: CGFloat = 118, girdleY: CGFloat = 88, tipY: CGFloat = 22
        let tl = CGPoint(x: 48, y: topY), tr = CGPoint(x: 112, y: topY)
        let gl = CGPoint(x: 32, y: girdleY), gr = CGPoint(x: 128, y: girdleY)
        let g1 = CGPoint(x: 64, y: girdleY), g2 = CGPoint(x: 96, y: girdleY)
        let tip = CGPoint(x: 80, y: tipY)

        func face(_ pts: [CGPoint], _ c1: CGColor, _ c2: CGColor, from: CGPoint, to: CGPoint) {
            let p = CGMutablePath()
            p.move(to: pts[0]); for q in pts.dropFirst() { p.addLine(to: q) }; p.closeSubpath()
            ctx.saveGState(); ctx.addPath(p); ctx.clip(); linear(ctx, colors: [c1, c2], locations: [0, 1], from: from, to: to); ctx.restoreGState()
            ctx.addPath(p); ctx.setStrokeColor(col(1, 1, 1, 0.5)); ctx.setLineWidth(1.8); ctx.setLineJoin(.round); ctx.strokePath()
        }

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 10, color: col(0.1, 0.5, 0.9, 0.6))
        // Pavilion (lower half).
        face([gl, g1, tip], col(0.40, 0.88, 1.0), col(0.10, 0.45, 0.90), from: gl, to: tip)
        face([g1, g2, tip], col(0.85, 0.98, 1.0), col(0.30, 0.62, 0.98), from: g1, to: tip)
        face([g2, gr, tip], col(0.62, 0.60, 1.0), col(0.30, 0.22, 0.72), from: gr, to: tip)
        // Crown (upper half).
        face([tl, g1, gl], col(0.80, 0.98, 1.0), col(0.22, 0.72, 0.96), from: tl, to: gl)
        face([tl, tr, g2, g1], col(0.95, 1.0, 1.0), col(0.48, 0.86, 1.0), from: tl, to: g2)
        face([tr, gr, g2], col(0.72, 0.72, 1.0), col(0.30, 0.38, 0.88), from: tr, to: gr)
        ctx.restoreGState()

        // Outline.
        let outline = CGMutablePath()
        outline.move(to: tl); outline.addLine(to: tr); outline.addLine(to: gr); outline.addLine(to: tip); outline.addLine(to: gl); outline.closeSubpath()
        ctx.addPath(outline)
        ctx.setStrokeColor(col(0.88, 0.97, 1.0, 0.85))
        ctx.setLineWidth(2.6)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        sparkle(ctx, center: CGPoint(x: 62, y: 102), radius: 13)
        sparkle(ctx, center: CGPoint(x: 116, y: 122), radius: 7, color: col(1, 1, 1, 0.85))
        sparkle(ctx, center: CGPoint(x: 80, y: 56), radius: 6, color: col(1, 1, 1, 0.75))
    }

    // MARK: - Wood (Forest)

    private static func drawWood(_ ctx: CGContext) {
        softGlow(ctx, center: CGPoint(x: 80, y: 76), radius: 80, color: col(0.34, 0.90, 0.42, 0.42))
        // Forest floor.
        ctx.setFillColor(col(0.20, 0.34, 0.16, 0.95))
        ctx.fillEllipse(in: CGRect(x: 24, y: 22, width: 112, height: 34))
        ctx.setFillColor(col(0.32, 0.52, 0.22, 0.75))
        ctx.fillEllipse(in: CGRect(x: 38, y: 34, width: 84, height: 22))

        func pine(_ x: CGFloat, _ baseY: CGFloat, _ h: CGFloat, hueShift: CGFloat, glow: Bool) {
            let trunkW = h * 0.10
            ctx.setFillColor(col(0.40, 0.25, 0.13))
            ctx.fill(CGRect(x: x - trunkW * 0.5, y: baseY, width: trunkW, height: h * 0.34))
            let dark = col(0.05 + 0.03 * hueShift, 0.28, 0.13)
            let mid = col(0.12 + 0.05 * hueShift, 0.50, 0.20)
            let light = col(0.42 + 0.08 * hueShift, 0.80, 0.34)
            if glow {
                ctx.setShadow(offset: .zero, blur: 8, color: col(0.35, 0.92, 0.42, 0.55))
            }
            for tier in 0..<3 {
                let f = CGFloat(tier)
                let tierBottom = baseY + h * (0.24 + 0.18 * f)
                let tierTop = baseY + h * (0.52 + 0.20 * f)
                let halfW = h * (0.27 - 0.055 * f)
                let p = CGMutablePath()
                p.move(to: CGPoint(x: x, y: tierTop))
                p.addLine(to: CGPoint(x: x + halfW, y: tierBottom))
                p.addQuadCurve(to: CGPoint(x: x, y: tierBottom + h * 0.04), control: CGPoint(x: x + halfW * 0.5, y: tierBottom - h * 0.03))
                p.addQuadCurve(to: CGPoint(x: x - halfW, y: tierBottom), control: CGPoint(x: x - halfW * 0.5, y: tierBottom - h * 0.03))
                p.closeSubpath()
                ctx.saveGState()
                ctx.addPath(p); ctx.clip()
                linear(ctx, colors: [light, mid, dark], locations: [0, 0.5, 1], from: CGPoint(x: x - halfW, y: tierTop), to: CGPoint(x: x + halfW, y: tierBottom))
                // Lit left-side highlight.
                let hp = CGMutablePath()
                hp.move(to: CGPoint(x: x, y: tierTop))
                hp.addLine(to: CGPoint(x: x - halfW * 0.88, y: tierBottom + h * 0.015))
                hp.addLine(to: CGPoint(x: x - halfW * 0.15, y: tierBottom + h * 0.03))
                hp.closeSubpath()
                ctx.addPath(hp); ctx.setFillColor(col(0.72, 0.95, 0.45, 0.30)); ctx.fillPath()
                ctx.restoreGState()
                ctx.addPath(p); ctx.setStrokeColor(col(0.04, 0.18, 0.08, 0.75)); ctx.setLineWidth(1.8); ctx.setLineJoin(.round); ctx.strokePath()
            }
            ctx.setShadow(offset: .zero, blur: 0, color: col(0, 0, 0, 0))
        }

        pine(50, 34, 58, hueShift: -0.4, glow: false)
        pine(112, 34, 56, hueShift: -0.2, glow: false)
        pine(81, 32, 78, hueShift: 0.2, glow: true)
        sparkle(ctx, center: CGPoint(x: 114, y: 122), radius: 6, color: col(0.85, 1.0, 0.75, 0.8))
    }

    // MARK: - Generic ore / rock chunks

    private static func drawOreChunks(_ type: ResourceType, _ ctx: CGContext) {
        let b = type.uiRGB
        let g = type.glowRGB
        let light = SIMD3<Float>(b.x + (1 - b.x) * 0.55, b.y + (1 - b.y) * 0.55, b.z + (1 - b.z) * 0.55)
        let dark = SIMD3<Float>(b.x * 0.34, b.y * 0.34, b.z * 0.34)
        softGlow(ctx, center: CGPoint(x: 80, y: 78), radius: 78, color: col(g, 0.38))
        let lc = col(light), mc = col(b), dc = col(dark)
        angularChunk(ctx, points: [(50, 96), (72, 121), (100, 111), (104, 87), (76, 75), (52, 80)], light: lc, mid: mc, dark: dc, highlight: CGPoint(x: 69, y: 103), phase: 1)
        angularChunk(ctx, points: [(94, 92), (120, 108), (133, 82), (126, 56), (102, 52), (88, 70)], light: lc, mid: mc, dark: dc, highlight: CGPoint(x: 112, y: 86), phase: 2)
        angularChunk(ctx, points: [(44, 74), (66, 92), (106, 85), (121, 56), (102, 30), (66, 28), (40, 48)], light: lc, mid: mc, dark: dc, highlight: CGPoint(x: 73, y: 70), phase: 0)
        sparkle(ctx, center: CGPoint(x: 108, y: 68), radius: 6, color: col(1, 1, 1, 0.45))
    }

    // MARK: - Generic crystal cluster (thorium, graphite)

    private static func drawCrystalCluster(_ type: ResourceType, _ ctx: CGContext) {
        let b = type.uiRGB
        let g = type.glowRGB
        let light = SIMD3<Float>(b.x + (1 - b.x) * 0.58, b.y + (1 - b.y) * 0.58, b.z + (1 - b.z) * 0.58)
        let dark = SIMD3<Float>(b.x * 0.32, b.y * 0.32, b.z * 0.32)
        let outline = SIMD3<Float>(b.x * 0.16, b.y * 0.16, b.z * 0.16)
        softGlow(ctx, center: CGPoint(x: 80, y: 82), radius: 80, color: col(g, 0.46))
        ctx.setFillColor(col(dark, 0.95))
        ctx.fillEllipse(in: CGRect(x: 27, y: 24, width: 108, height: 42))
        ctx.setFillColor(col(b, 0.55))
        ctx.fillEllipse(in: CGRect(x: 40, y: 40, width: 72, height: 26))
        let lc = col(light), mc = col(b), dc = col(dark), oc = col(outline, 0.9)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 12, color: col(g, 0.75))
        crystal(ctx, base: CGPoint(x: 58, y: 42), tip: CGPoint(x: 46, y: 112), width: 26, light: lc, mid: mc, dark: dc, outline: oc)
        crystal(ctx, base: CGPoint(x: 100, y: 42), tip: CGPoint(x: 118, y: 106), width: 24, light: lc, mid: mc, dark: dc, outline: oc)
        ctx.restoreGState()
        crystal(ctx, base: CGPoint(x: 80, y: 38), tip: CGPoint(x: 81, y: 142), width: 30, light: lc, mid: mc, dark: dc, outline: oc)
        sparkle(ctx, center: CGPoint(x: 83, y: 122), radius: 8, color: col(1, 1, 1, 0.9))
        sparkle(ctx, center: CGPoint(x: 124, y: 118), radius: 6, color: col(1, 1, 1, 0.75))
    }

    // MARK: - Generic biological sprig (crops, fibres, spices, ...)

    private static func leaf(_ ctx: CGContext, x: CGFloat, y: CGFloat, angle: CGFloat, length: CGFloat, width: CGFloat, color: CGColor, highlight: CGColor) {
        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        ctx.rotate(by: angle)
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addQuadCurve(to: CGPoint(x: length, y: 0), control: CGPoint(x: length * 0.5, y: width))
        p.addQuadCurve(to: CGPoint(x: 0, y: 0), control: CGPoint(x: length * 0.5, y: -width))
        p.closeSubpath()
        ctx.addPath(p)
        ctx.setFillColor(color)
        ctx.fillPath()
        ctx.move(to: CGPoint(x: length * 0.10, y: 0))
        ctx.addLine(to: CGPoint(x: length * 0.86, y: 0))
        ctx.setStrokeColor(highlight)
        ctx.setLineWidth(1.8)
        ctx.setLineCap(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func drawBioSprig(_ type: ResourceType, _ ctx: CGContext) {
        let b = type.uiRGB
        let g = type.glowRGB
        let light = SIMD3<Float>(b.x + (1 - b.x) * 0.5, b.y + (1 - b.y) * 0.5, b.z + (1 - b.z) * 0.5)
        let dark = SIMD3<Float>(b.x * 0.38, b.y * 0.38, b.z * 0.38)
        softGlow(ctx, center: CGPoint(x: 80, y: 78), radius: 78, color: col(g, 0.40))
        // Stalk.
        let stem = CGMutablePath()
        stem.move(to: CGPoint(x: 80, y: 26))
        stem.addQuadCurve(to: CGPoint(x: 80, y: 128), control: CGPoint(x: 86, y: 76))
        ctx.addPath(stem)
        ctx.setStrokeColor(col(dark, 1))
        ctx.setLineWidth(6.0)
        ctx.setLineCap(.round)
        ctx.strokePath()
        // Leaf pairs and crown.
        let lc = col(b), hl = col(light, 0.75)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -3), blur: 7, color: col(0, 0, 0, 0.35))
        leaf(ctx, x: 80, y: 48, angle: 0.80, length: 50, width: 16, color: lc, highlight: hl)
        leaf(ctx, x: 80, y: 48, angle: 2.34, length: 50, width: 16, color: lc, highlight: hl)
        ctx.restoreGState()
        leaf(ctx, x: 80, y: 72, angle: 0.62, length: 56, width: 18, color: lc, highlight: hl)
        leaf(ctx, x: 80, y: 72, angle: 2.52, length: 56, width: 18, color: lc, highlight: hl)
        leaf(ctx, x: 80, y: 96, angle: 0.86, length: 44, width: 14, color: lc, highlight: hl)
        leaf(ctx, x: 80, y: 96, angle: 2.28, length: 44, width: 14, color: lc, highlight: hl)
        leaf(ctx, x: 80, y: 118, angle: 1.50, length: 34, width: 11, color: lc, highlight: hl)
        // Berries / seed heads in the halo colour.
        let bc = col(g, 0.95)
        ctx.setFillColor(bc)
        for p in [CGPoint(x: 58, y: 108), CGPoint(x: 101, y: 110), CGPoint(x: 66, y: 126)] {
            ctx.fillEllipse(in: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
        }
        sparkle(ctx, center: CGPoint(x: 114, y: 124), radius: 6, color: col(1, 1, 1, 0.7))
    }

    // MARK: - Fish

    private static func drawFish(_ type: ResourceType, _ ctx: CGContext) {
        let b = type.uiRGB
        let g = type.glowRGB
        let light = SIMD3<Float>(b.x + (1 - b.x) * 0.55, b.y + (1 - b.y) * 0.55, b.z + (1 - b.z) * 0.55)
        let dark = SIMD3<Float>(b.x * 0.36, b.y * 0.36, b.z * 0.36)
        softGlow(ctx, center: CGPoint(x: 80, y: 80), radius: 80, color: col(g, 0.42))
        // Body.
        ctx.saveGState()
        ctx.translateBy(x: 74, y: 80)
        ctx.rotate(by: 0.10)
        ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 9, color: col(0, 0, 0, 0.45))
        ctx.setFillColor(col(b))
        ctx.fillEllipse(in: CGRect(x: -46, y: -24, width: 92, height: 48))
        ctx.restoreGState()
        // Belly highlight.
        ctx.saveGState()
        ctx.translateBy(x: 72, y: 74)
        ctx.rotate(by: 0.10)
        ctx.setFillColor(col(light, 0.55))
        ctx.fillEllipse(in: CGRect(x: -32, y: 2, width: 58, height: 16))
        ctx.restoreGState()
        // Tail fin.
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: 112, y: 82))
        tail.addLine(to: CGPoint(x: 144, y: 104))
        tail.addQuadCurve(to: CGPoint(x: 136, y: 80), control: CGPoint(x: 146, y: 92))
        tail.addQuadCurve(to: CGPoint(x: 144, y: 54), control: CGPoint(x: 146, y: 66))
        tail.closeSubpath()
        ctx.addPath(tail)
        ctx.setFillColor(col(dark))
        ctx.fillPath()
        // Dorsal fin.
        let fin = CGMutablePath()
        fin.move(to: CGPoint(x: 56, y: 102))
        fin.addQuadCurve(to: CGPoint(x: 92, y: 100), control: CGPoint(x: 72, y: 126))
        fin.closeSubpath()
        ctx.addPath(fin)
        ctx.setFillColor(col(dark, 0.9))
        ctx.fillPath()
        // Gills and eye.
        ctx.setStrokeColor(col(dark, 0.8))
        ctx.setLineWidth(2.2)
        ctx.move(to: CGPoint(x: 52, y: 98))
        ctx.addQuadCurve(to: CGPoint(x: 52, y: 64), control: CGPoint(x: 42, y: 81))
        ctx.strokePath()
        ctx.setFillColor(col(1, 1, 1, 0.95))
        ctx.fillEllipse(in: CGRect(x: 55, y: 84, width: 11, height: 11))
        ctx.setFillColor(col(0.06, 0.08, 0.12, 1))
        ctx.fillEllipse(in: CGRect(x: 58, y: 87, width: 6, height: 6))
        // Bubbles.
        ctx.setStrokeColor(col(1, 1, 1, 0.55))
        ctx.setLineWidth(2.0)
        ctx.strokeEllipse(in: CGRect(x: 26, y: 104, width: 8, height: 8))
        ctx.strokeEllipse(in: CGRect(x: 18, y: 118, width: 5, height: 5))
        sparkle(ctx, center: CGPoint(x: 116, y: 54), radius: 6, color: col(1, 1, 1, 0.7))
    }
}
