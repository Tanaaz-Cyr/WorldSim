#!/usr/bin/env swift
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Renders the WorldSim application icon (1024×1024 PNG).

let size = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [r, g, b, a])!
}

func roundedRect(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func drawLinearGradient(_ ctx: CGContext, colors: [CGColor], locations: [CGFloat], from: CGPoint, to: CGPoint) {
    let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locations)!
    ctx.drawLinearGradient(grad, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

func drawRadialGradient(_ ctx: CGContext, colors: [CGColor], locations: [CGFloat], center: CGPoint, radius: CGFloat, innerCenter: CGPoint? = nil, innerRadius: CGFloat = 0) {
    let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locations)!
    ctx.drawRadialGradient(grad, startCenter: innerCenter ?? center, startRadius: innerRadius, endCenter: center, endRadius: radius, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

func smoothClosedPath(_ pts: [CGPoint]) -> CGPath {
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

// Background app tile.
let tile = CGRect(x: 64, y: 64, width: 896, height: 896)
let tilePath = roundedRect(tile, 208)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -22), blur: 46, color: color(0, 0, 0, 0.55))
ctx.addPath(tilePath)
ctx.setFillColor(color(0.03, 0.06, 0.14))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tilePath)
ctx.clip()

// Deep space gradient.
drawLinearGradient(ctx, colors: [color(0.025, 0.05, 0.13), color(0.04, 0.11, 0.27), color(0.03, 0.07, 0.17)], locations: [0, 0.55, 1], from: CGPoint(x: 512, y: 960), to: CGPoint(x: 512, y: 64))
// Soft blue nebula glow.
ctx.setBlendMode(.screen)
drawRadialGradient(ctx, colors: [color(0.10, 0.35, 0.85, 0.55), color(0.10, 0.25, 0.65, 0.16), color(0, 0, 0, 0)], locations: [0, 0.55, 1], center: CGPoint(x: 640, y: 520), radius: 560)
drawRadialGradient(ctx, colors: [color(0.45, 0.22, 0.85, 0.25), color(0, 0, 0, 0)], locations: [0, 1], center: CGPoint(x: 280, y: 760), radius: 420)
ctx.setBlendMode(.normal)

// Stars.
var rng: UInt64 = 0xC0FFEE1234
func rand() -> CGFloat {
    rng = rng &* 6364136223846793005 &+ 1442695040888963407
    return CGFloat((rng >> 33) & 0xFFFFFF) / CGFloat(0xFFFFFF)
}
for _ in 0..<120 {
    let x = tile.minX + rand() * tile.width
    let y = tile.minY + rand() * tile.height
    let r = 1.2 + pow(rand(), 3) * 5.0
    let a = 0.35 + rand() * 0.65
    ctx.setFillColor(color(0.8 + rand() * 0.2, 0.88 + rand() * 0.12, 1.0, a))
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

// Orbit ring (back half).
ctx.saveGState()
ctx.translateBy(x: 512, y: 500)
ctx.rotate(by: -0.38)
ctx.setStrokeColor(color(0.55, 0.88, 1.0, 0.55))
ctx.setLineWidth(12)
ctx.strokeEllipse(in: CGRect(x: -420, y: -125, width: 840, height: 250))
ctx.setStrokeColor(color(0.85, 0.96, 1.0, 0.22))
ctx.setLineWidth(3)
ctx.strokeEllipse(in: CGRect(x: -452, y: -152, width: 904, height: 304))
ctx.restoreGState()

// Planet shadow.
let center = CGPoint(x: 512, y: 492)
let radius: CGFloat = 276
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -26), blur: 70, color: color(0.0, 0.02, 0.10, 0.85))
ctx.setFillColor(color(0.02, 0.06, 0.18))
ctx.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
ctx.restoreGState()

// Planet sphere.
ctx.saveGState()
let circle = CGPath(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2), transform: nil)
ctx.addPath(circle)
ctx.clip()

drawRadialGradient(ctx, colors: [color(0.31, 0.74, 1.0), color(0.10, 0.38, 0.92), color(0.025, 0.11, 0.48), color(0.01, 0.04, 0.22)], locations: [0, 0.30, 0.68, 1], center: center, radius: radius * 1.05, innerCenter: CGPoint(x: center.x - 105, y: center.y + 120), innerRadius: radius * 0.08)

// Ocean current streaks.
ctx.setBlendMode(.screen)
for i in 0..<7 {
    let y = center.y - 150 + CGFloat(i) * 52
    let path = CGMutablePath()
    path.move(to: CGPoint(x: center.x - 300, y: y))
    path.addCurve(to: CGPoint(x: center.x + 300, y: y + CGFloat(i % 2 == 0 ? 26 : -20)), control1: CGPoint(x: center.x - 100, y: y + 44), control2: CGPoint(x: center.x + 100, y: y - 34))
    ctx.addPath(path)
    ctx.setStrokeColor(color(0.35, 0.75, 1.0, 0.12))
    ctx.setLineWidth(9)
    ctx.setLineCap(.round)
    ctx.strokePath()
}
ctx.setBlendMode(.normal)

// Continents.
func blob(_ unitPoints: [(CGFloat, CGFloat)], _ scale: CGFloat, _ offset: CGPoint, color: CGColor) -> CGPath {
    let pts = unitPoints.map { CGPoint(x: center.x + $0.0 * radius * scale + offset.x, y: center.y + $0.1 * radius * scale + offset.y) }
    return smoothClosedPath(pts)
}

let landGreen = color(0.17, 0.62, 0.38)
let landLight = color(0.36, 0.78, 0.42)
let landDark = color(0.08, 0.42, 0.28)
let landSand = color(0.88, 0.72, 0.38)

// Main continent (centre-left).
let c1 = blob([(-0.62, 0.30), (-0.25, 0.52), (0.10, 0.38), (0.24, 0.12), (0.08, -0.10), (-0.12, -0.28), (-0.40, -0.20), (-0.66, 0.02)], 1.0, CGPoint(x: -24, y: 14), color: landGreen)
ctx.addPath(c1); ctx.setFillColor(landGreen); ctx.fillPath()
// Desert patch.
ctx.saveGState()
ctx.addPath(c1); ctx.clip()
ctx.setFillColor(landSand)
ctx.fillEllipse(in: CGRect(x: center.x - 120, y: center.y + 35, width: 130, height: 82))
ctx.setFillColor(landLight)
ctx.fillEllipse(in: CGRect(x: center.x - 215, y: center.y + 30, width: 110, height: 70))
ctx.setFillColor(landDark)
ctx.fillEllipse(in: CGRect(x: center.x - 120, y: center.y - 80, width: 150, height: 90))
ctx.restoreGState()

// Northern continent.
let c2 = blob([(0.02, 0.74), (0.30, 0.86), (0.58, 0.72), (0.74, 0.50), (0.56, 0.38), (0.32, 0.42), (0.16, 0.54)], 1.0, CGPoint(x: 14, y: -26), color: landGreen)
ctx.addPath(c2); ctx.setFillColor(color(0.22, 0.66, 0.40)); ctx.fillPath()
ctx.saveGState()
ctx.addPath(c2); ctx.clip()
ctx.setFillColor(landSand)
ctx.fillEllipse(in: CGRect(x: center.x + 55, y: center.y + 120, width: 120, height: 66))
ctx.setFillColor(landDark)
ctx.fillEllipse(in: CGRect(x: center.x + 120, y: center.y + 40, width: 90, height: 80))
ctx.restoreGState()

// Southern island chain.
let c3 = blob([(-0.42, -0.48), (-0.16, -0.38), (0.08, -0.50), (0.20, -0.70), (-0.02, -0.82), (-0.30, -0.74), (-0.50, -0.62)], 1.0, CGPoint(x: -22, y: 10), color: landGreen)
ctx.addPath(c3); ctx.setFillColor(color(0.20, 0.64, 0.38)); ctx.fillPath()
ctx.setFillColor(landSand)
ctx.fillEllipse(in: CGRect(x: center.x - 105, y: center.y - 205, width: 95, height: 46))
ctx.setFillColor(landGreen)
ctx.fillEllipse(in: CGRect(x: center.x + 135, y: center.y - 150, width: 85, height: 58))

// Small islands.
ctx.setFillColor(color(0.28, 0.70, 0.42))
ctx.fillEllipse(in: CGRect(x: center.x - 245, y: center.y + 125, width: 36, height: 22))
ctx.fillEllipse(in: CGRect(x: center.x + 185, y: center.y - 25, width: 42, height: 26))
ctx.fillEllipse(in: CGRect(x: center.x - 190, y: center.y - 118, width: 26, height: 18))

// Cloud bands and swirls.
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
func cloudStroke(_ pts: [CGPoint], _ width: CGFloat, _ alpha: CGFloat) {
    let path = CGMutablePath()
    path.move(to: pts[0])
    for i in 1..<pts.count {
        let prev = pts[i - 1], p = pts[i]
        let mid = CGPoint(x: (prev.x + p.x) / 2, y: (prev.y + p.y) / 2)
        path.addQuadCurve(to: mid, control: prev)
    }
    path.addLine(to: pts.last!)
    ctx.addPath(path)
    ctx.setStrokeColor(color(1, 1, 1, alpha))
    ctx.setLineWidth(width)
    ctx.strokePath()
}
cloudStroke([CGPoint(x: 270, y: 660), CGPoint(x: 370, y: 705), CGPoint(x: 480, y: 690), CGPoint(x: 560, y: 640)], 26, 0.82)
cloudStroke([CGPoint(x: 290, y: 625), CGPoint(x: 390, y: 660), CGPoint(x: 470, y: 650)], 16, 0.62)
cloudStroke([CGPoint(x: 620, y: 390), CGPoint(x: 690, y: 345), CGPoint(x: 740, y: 360), CGPoint(x: 735, y: 400), CGPoint(x: 690, y: 408)], 22, 0.80)
cloudStroke([CGPoint(x: 620, y: 300), CGPoint(x: 660, y: 255), CGPoint(x: 730, y: 240)], 14, 0.58)
cloudStroke([CGPoint(x: 350, y: 415), CGPoint(x: 430, y: 380), CGPoint(x: 510, y: 390), CGPoint(x: 560, y: 430), CGPoint(x: 540, y: 470), CGPoint(x: 490, y: 465)], 18, 0.68)

// Hurricane spiral accent on the lower-right limb.
ctx.saveGState()
ctx.translateBy(x: center.x + 150, y: center.y - 122)
for arm in 0..<3 {
    let p = CGMutablePath()
    let start = CGFloat(arm) * (2 * .pi / 3)
    var first = true
    for s in 0...26 {
        let t = CGFloat(s) / 26.0
        let ang = start + t * 4.2
        let rr = 8 + t * 72
        let pt = CGPoint(x: cos(ang) * rr, y: sin(ang) * rr)
        if first { p.move(to: pt); first = false } else { p.addLine(to: pt) }
    }
    ctx.addPath(p)
    ctx.setStrokeColor(color(1, 1, 1, 0.86))
    ctx.setLineWidth(11)
    ctx.setLineCap(.round)
    ctx.strokePath()
}
ctx.setFillColor(color(0.05, 0.25, 0.6, 0.9))
ctx.fillEllipse(in: CGRect(x: -11, y: -11, width: 22, height: 22))
ctx.restoreGState()

// Day/night shading across the sphere.
drawRadialGradient(ctx, colors: [color(0, 0, 0, 0), color(0, 0, 0, 0.0), color(0.0, 0.01, 0.08, 0.62)], locations: [0, 0.58, 1], center: CGPoint(x: center.x - 100, y: center.y + 120), radius: radius * 1.65)
// Specular highlight.
ctx.setBlendMode(.screen)
drawRadialGradient(ctx, colors: [color(1, 1, 1, 0.34), color(0.5, 0.8, 1.0, 0.10), color(0, 0, 0, 0)], locations: [0, 0.35, 1], center: CGPoint(x: center.x - 105, y: center.y + 130), radius: radius * 0.7)
ctx.setBlendMode(.normal)
ctx.restoreGState()

// Atmosphere rim.
ctx.saveGState()
ctx.addPath(circle)
ctx.setStrokeColor(color(0.52, 0.86, 1.0, 0.62))
ctx.setLineWidth(7)
ctx.strokePath()
ctx.restoreGState()

// Orbit ring (front half).
ctx.saveGState()
ctx.translateBy(x: 512, y: 500)
ctx.rotate(by: -0.38)
ctx.clip(to: CGRect(x: -460, y: -170, width: 920, height: 170))
ctx.setStrokeColor(color(0.72, 0.93, 1.0, 0.88))
ctx.setLineWidth(12)
ctx.strokeEllipse(in: CGRect(x: -420, y: -125, width: 840, height: 250))
ctx.restoreGState()

// Moon on the orbit.
let moon = CGPoint(x: 822, y: 742)
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 26, color: color(0.45, 0.85, 1.0, 0.85))
ctx.setFillColor(color(0.86, 0.95, 1.0))
ctx.fillEllipse(in: CGRect(x: moon.x - 30, y: moon.y - 30, width: 60, height: 60))
ctx.restoreGState()
ctx.saveGState()
ctx.addEllipse(in: CGRect(x: moon.x - 30, y: moon.y - 30, width: 60, height: 60))
ctx.clip()
drawRadialGradient(ctx, colors: [color(1, 1, 1), color(0.62, 0.80, 0.95), color(0.25, 0.42, 0.72)], locations: [0, 0.55, 1], center: moon, radius: 32, innerCenter: CGPoint(x: moon.x - 10, y: moon.y + 12), innerRadius: 2)
ctx.restoreGState()

// Glass highlight at tile top.
drawLinearGradient(ctx, colors: [color(1, 1, 1, 0.15), color(1, 1, 1, 0.0)], locations: [0, 1], from: CGPoint(x: 512, y: 960), to: CGPoint(x: 512, y: 640))
ctx.restoreGState()

// Tile border.
ctx.addPath(tilePath)
ctx.setStrokeColor(color(1, 1, 1, 0.16))
ctx.setLineWidth(5)
ctx.strokePath()

let image = ctx.makeImage()!
let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/AppIcon-1024.png"
let url = URL(fileURLWithPath: outPath) as CFURL
let dest = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
CGImageDestinationFinalize(dest)
print("Wrote \(outPath)")
