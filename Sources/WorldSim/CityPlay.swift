import Foundation
import simd

/// Where children play: a meadow with a rope swing at first, later a playground with everything that goes with it.
extension CityArchitect {
    /// `land`: height of the ground over the middle at a point (metres). +z faces the street.
    mutating func playground(_ w: Float, _ d: Float, land: (Float, Float) -> Float) -> CityWorkplan.Green {
        typealias V = SIMD3<Float>
        let old = era < 9, wood = rgb(0.20, 0.135, 0.08), steel = pick([rgb(0.45, 0.06, 0.04), rgb(0.05, 0.16, 0.36), rgb(0.50, 0.36, 0.04), rgb(0.07, 0.28, 0.14)]), mat = old ? Mat.timber : Mat.paint
        var g = CityWorkplan.Green(pos: .zero, yaw: 0, size: SIMD2(w, d), ring: nil, ball: nil, run: nil, name: era < 3 ? "the meadow" : era < 9 ? "the green" : "the playground")
        // Swings hang from a beam between two pairs of crossed poles, in this age as in the first.
        let sx = -w * 0.26, sz = -d * 0.26, y = land(sx, sz), H: Float = 2.45, n = era == 0 ? 1 : 2, half = Float(n) * 0.75 + 0.15; g.pivot = y + H - 0.06
        for s in [Float(-1), 1] { for q in [Float(-1), 1] { let gx = sx + s * (half + 0.12), gz = sz + q * 0.95; stick([V(gx, land(gx, gz) - 0.4, gz), V(sx + s * half, y + H + (old ? 0.18 : 0.03), sz - q * (old ? 0.08 : 0))], old ? 0.065 : 0.035, old ? 0.05 : 0.035, mat, old ? wood : steel) } }
        f.beam(V(sx - half - 0.1, y + H, sz), V(sx + half + 0.1, y + H, sz), old ? 0.11 : 0.07, mat, old ? wood * 0.9 : steel); for k in 0..<n { g.swings.append(SIMD2(sx + (Float(k) - Float(n - 1) / 2) * 1.5, sz)) }
        if !old { f.box(sx - half - 0.6, sx + half + 0.6, y - 1, y + 0.02, sz - 1.9, sz + 1.9, era < 12 ? Mat.soil : Mat.paint, era < 12 ? rgb(0.42, 0.34, 0.22) : rgb(0.12, 0.20, 0.13)) }
        // A log to climb on, later a slide and a climbing frame.
        let cx = w * 0.28, cz = -d * 0.28, cy = land(cx, cz)
        if era < 5 { stick([V(cx - 1.9, cy + 0.20, cz - 0.3), V(cx, cy + 0.26, cz), V(cx + 1.8, cy + 0.16, cz + 0.5)], 0.25, 0.19, Mat.bark, rgb(0.17, 0.12, 0.08), sides: 12); stone(cx - 1.2, cy, cz + 1.1, 0.35); stone(cx + 0.9, cy, cz - 1.0, 0.42) }
        else if old { for s in [Float(-1), 1] { f.cylinder(cx + s * 1.1, cz, cy - 0.5, cy + 1.3, 0.07, 0.06, 9, Mat.timber, wood) }; f.beam(V(cx - 1.1, cy + 1.22, cz), V(cx + 1.1, cy + 1.22, cz), 0.07, Mat.timber, wood); f.beam(V(cx - 1.6, cy + 0.30, cz + 1.7), V(cx + 1.6, cy + 0.74, cz + 1.7), 0.13, Mat.planks, wood * 1.3); f.cylinder(cx, cz + 1.7, cy, cy + 0.50, 0.16, 0.10, 8, Mat.timber, wood) }
        else {
            for a in [Float(-0.55), 0.55] { for b in [Float(-0.55), 0.55] { f.cylinder(cx + a, cz + b, cy - 0.3, cy + 2.7, 0.045, 0.045, 9, Mat.paint, steel) } }; f.box(cx - 0.6, cx + 0.6, cy + 1.45, cy + 1.53, cz - 0.6, cz + 0.6, Mat.planks, rgb(0.34, 0.23, 0.13), bottom: true); f.hip(1.2, 1.2, cy + 2.7, 0.55, over: 0.18, Mat.paint, rgb(0.42, 0.06, 0.05), cx: cx, cz: cz)
            let m = 9; var p: [V] = []; for k in 0...m { let t = Float(k) / Float(m); p.append(V(cx, cy + 0.18 + 1.34 * (1 - t) * (1 - t * 0.25), cz + 0.6 + 2.6 * t)) }; for k in 0..<m { let (a, b) = (p[k], p[k + 1]); f.quad(a + V(-0.27, 0, 0), a + V(0.27, 0, 0), b + V(0.27, 0, 0), b + V(-0.27, 0, 0), Mat.metal, rgb(0.55, 0.56, 0.58), hint: V(0, 1, 0)); f.quad(a + V(-0.27, -0.04, 0), a + V(0.27, -0.04, 0), b + V(0.27, -0.04, 0), b + V(-0.27, -0.04, 0), Mat.metal, steel, hint: V(0, -1, 0)); for s in [Float(-1), 1] { f.beam(a + V(s * 0.28, 0.09, 0), b + V(s * 0.28, 0.09, 0), 0.05, Mat.paint, steel) } }
            for s in [Float(-1), 1] { f.beam(V(cx + s * 0.24, cy, cz - 1.25), V(cx + s * 0.24, cy + 1.5, cz - 0.6), 0.05, Mat.paint, steel) }; for k in 1..<6 { let t = Float(k) / 6; f.beam(V(cx - 0.24, cy + 1.5 * t, cz - 1.25 + 0.65 * t), V(cx + 0.24, cy + 1.5 * t, cz - 1.25 + 0.65 * t), 0.035, Mat.metal, rgb(0.4, 0.4, 0.42)) }
        }
        if era >= 3 { let t: Float = 0.05; var x = -w / 2; while x < w / 2 { let q = min(x + 1.8, w / 2); for z in [-d / 2] { f.cylinder(x, z, land(x, z) - 0.3, land(x, z) + 0.9, t, t, 7, Mat.timber, wood); for h in [Float(0.42), 0.80] { f.beam(V(x, land(x, z) + h, z), V(q, land(q, z) + h, z), 0.045, Mat.timber, wood * 1.1) } }; x = q } }
        g.ring = SIMD2(w * 0.23, d * 0.20); g.ball = SIMD2(-w * 0.25, d * 0.22); g.run = (SIMD2(0, d * 0.40), SIMD2(w * 0.30, 0.9)); return g
    }
}
