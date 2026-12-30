import simd
import Foundation

/// The railway across the town: a straight line whose level follows the land gently.
struct CityRailway {
    let origin: SIMD2<Float>, dir: SIMD2<Float>, half: Float, step: Float, y: [Float]
    /// Height of the rail head (world units) at distance `s` from the station.
    func height(_ s: Float) -> Float { let t = min(max((s + half) / step, 0), Float(y.count) - 1.001), i = Int(t); return y[i] + (y[i + 1] - y[i]) * (t - Float(i)) }
    func along(_ p: SIMD2<Float>) -> Float { simd_dot(p - origin, dir) }

    init(station b: CityBlock, radius: Float, ground: CityGround) {
        let z = b.halfD + 0.20, c = cosf(b.yaw), s = sinf(b.yaw); origin = SIMD2(b.x + z * s, b.z + z * c); dir = SIMD2(c, -s); half = radius + 6; step = 0.1
        let n = Int(half * 2 / step) + 2; var h = [Float](repeating: 0, count: n); let across = SIMD2(s, c)
        for i in 0..<n { let p = origin + dir * (Float(i) * step - half); h[i] = max(0.01, max(ground.height(p + across * 0.05), ground.height(p - across * 0.05))) }
        let hi = (0..<n).map { i in h[max(0, i - 6)...min(n - 1, i + 6)].max()! }
        y = (0..<n).map { i in let r = hi[max(0, i - 6)...min(n - 1, i + 6)]; return r.reduce(0, +) / Float(r.count) + 0.0085 }
    }
}

/// Stations, railways and airfields, in metres.
extension CityArchitect {
    /// One stretch of track along +x from 0 to L; heights are rail-head levels at both ends relative to the frame.
    mutating func track(_ L: Float, _ y0: Float, _ y1: Float, ground g: (Float, Float), modern: Bool, crossing: Bool, water: Bool, mast: Bool) {
        let bal = rgb(0.125, 0.112, 0.10), sleeper = modern ? rgb(0.36, 0.35, 0.33) : rgb(0.11, 0.075, 0.05)
        func p(_ x: Float, _ dy: Float, _ z: Float) -> SIMD3<Float> { SIMD3(x, y0 + (y1 - y0) * x / L + dy, z) }
        if crossing { f.quad(p(0, -0.015, 1.9), p(L, -0.015, 1.9), p(L, -0.015, -1.9), p(0, -0.015, -1.9), Mat.asphalt, rgb(0.11, 0.11, 0.115), hint: SIMD3(0, 1, 0))
            for sg in [Float(-1), 1] { f.quad(p(0, -0.015, sg * 1.9), p(L, -0.015, sg * 1.9), SIMD3(L, g.1, sg * 5), SIMD3(0, g.0, sg * 5), Mat.asphalt, rgb(0.11, 0.11, 0.115), hint: SIMD3(0, 1, 0)) } }
        else {
            f.quad(p(0, -0.17, 1.6), p(L, -0.17, 1.6), p(L, -0.17, -1.6), p(0, -0.17, -1.6), Mat.gravel, bal, hint: SIMD3(0, 1, 0))
            for sg in [Float(-1), 1] {
                if water { f.quad(p(0, -0.1, sg * 2.1), p(L, -0.1, sg * 2.1), p(L, -1.5, sg * 2.1), p(0, -1.5, sg * 2.1), Mat.weathered, rgb(0.20, 0.21, 0.22), hint: SIMD3(0, 0, sg)); f.quad(p(0, -0.1, sg * 2.1), p(L, -0.1, sg * 2.1), p(L, -0.17, sg * 1.6), p(0, -0.17, sg * 1.6), Mat.concrete, rgb(0.4, 0.39, 0.37), hint: SIMD3(0, 1, 0)) }
                else { let a = 1.9 + max(0, y0 - g.0) * 1.5, b = 1.9 + max(0, y1 - g.1) * 1.5; f.quad(p(0, -0.17, sg * 1.6), p(L, -0.17, sg * 1.6), SIMD3(L, g.1 - 0.25, sg * b), SIMD3(0, g.0 - 0.25, sg * a), Mat.gravel, bal * 0.9, hint: SIMD3(0, 1, sg)) }
            }
            if water { f.box(L / 2 - 0.7, L / 2 + 0.7, -4, min(y0, y1) - 0.9, -1.7, 1.7, Mat.concreteWorn, rgb(0.34, 0.33, 0.31)) }
            let n = max(1, Int(L / 0.65)); for i in 0..<n { let x = (Float(i) + 0.5) * L / Float(n), y = y0 + (y1 - y0) * x / L; f.box(x - 0.13, x + 0.13, y - 0.2, y - 0.13, -1.25, 1.25, modern ? Mat.concrete : Mat.timber, sleeper) }
        }
        for sg in [Float(-1), 1] { let z = sg * 0.76; for (h0, h1, w) in [(Float(-0.13), Float(-0.11), Float(0.07)), (-0.11, 0, 0.035)] { let top = h1 == 0
            f.quad(p(0, h1, z + w), p(L, h1, z + w), p(L, h1, z - w), p(0, h1, z - w), Mat.metal, top ? rgb(0.55, 0.55, 0.56) : rgb(0.16, 0.10, 0.07), hint: SIMD3(0, 1, 0))
            for q in [Float(-1), 1] { f.quad(p(0, h0, z + q * w), p(L, h0, z + q * w), p(L, h1, z + q * w), p(0, h1, z + q * w), Mat.paint, rgb(0.13, 0.075, 0.05), hint: SIMD3(0, 0, q)) } } }
        if modern {
            let wire = rgb(0.05, 0.05, 0.05); f.beam(p(0, 5.0, 0), p(L, 5.0, 0), 0.025, Mat.paint, wire); f.beam(p(0, 5.9, 0), p(L, 5.9, 0), 0.025, Mat.paint, wire)
            if mast { let k = rgb(0.33, 0.35, 0.35); f.box(-0.12, 0.12, min(y0 - 0.6, 0), y0 + 6.9, -2.75, -2.51, Mat.metal, k); f.beam(SIMD3(0, y0 + 6.3, -2.6), SIMD3(0, y0 + 5.95, 0.1), 0.06, Mat.metal, k); f.beam(SIMD3(0, y0 + 5.2, -2.6), SIMD3(0, y0 + 5.9, 0), 0.06, Mat.metal, k); f.beam(SIMD3(0, y0 + 5.3, -1.9), SIMD3(0, y0 + 5.02, 0.25), 0.04, Mat.metal, k) }
        }
    }

    /// Station hall with clock tower, and a long platform under a canopy. Rail level `ry`, track centre at z = `tz`.
    mutating func station(_ w: Float, _ d: Float, tz: Float, rail ry: Float, platform pl: Float, modern: Bool) {
        let b = pick(Self.brickReds), s = rgb(0.54, 0.49, 0.40), hw = w * 0.86, hd = d * 0.62, h: Float = 8.4, cz = -d * 0.12, sd = r()
        f.box(-w * 0.56, w * 0.56, -0.3, 0.12, -d * 0.62, tz - 5.6, Mat.pavers, rgb(0.36, 0.34, 0.31))
        // Hall: tall arched windows between stone piers, slate roof with a glazed lantern.
        f.box(-hw / 2 - 0.2, hw / 2 + 0.2, 0.1, 1.0, cz - hd / 2 - 0.2, cz + hd / 2 + 0.2, Mat.castle, s * 0.75); f.walls(hw, hd, 0.1, h, [6, 6, 6, 6], Mat.brick, b, sd, cz: cz)
        f.band(hw, hd, h - 0.6, h + 0.25, 0.32, Mat.sandstone, s, cz: cz); f.band(hw, hd, 1.0, 1.25, 0.15, Mat.sandstone, s, cz: cz)
        f.hip(hw, hd, h + 0.2, 4.6, over: 0.35, Mat.slate, Self.slateC, inset: hd * 0.40, cz: cz, flat: Mat.glass, flatCol: rgb(0.10, 0.12, 0.13)); f.gable(hw - hd * 0.7, hd * 0.24, h + 4.7, 1.1, over: 0.1, alongX: true, Mat.glass, rgb(0.10, 0.12, 0.13), wall: Mat.metal, wallCol: rgb(0.1, 0.12, 0.12), seed: sd, cz: cz)
        let n = max(5, Int(hw / 4) | 1)
        for sg in [Float(1), -1] { for k in 0..<n { let x = -hw / 2 + hw * (Float(k) + 0.5) / Float(n), z = cz + sg * (hd / 2 + 0.03), door = k == n / 2 || (n >= 7 && abs(k - n / 2) == 1)
            arch(at: SIMD3(x, door ? 0.12 : 1.6, z), w: 2.0, h: door ? 6.2 : 4.9, dir: SIMD3(0, 0, sg)); if door { f.box(x - 0.85, x + 0.85, 0.12, 2.6, z + sg * 0.05 - 0.05, z + sg * 0.05 + 0.05, Mat.planks, rgb(0.13, 0.07, 0.04)); f.box(x - 0.95, x + 0.95, 2.6, 2.75, z + sg * 0.05 - 0.1, z + sg * 0.05 + 0.1, Mat.sandstone, s) } }
            for k in 0...n { let x = -hw / 2 + hw * Float(k) / Float(n), z = cz + sg * (hd / 2 + 0.12); f.box(x - 0.32, x + 0.32, 0.1, h - 0.5, z - 0.16, z + 0.16, Mat.sandstone, s) } }
        for sg in [Float(1), -1] { for k in 0..<3 { arch(at: SIMD3(sg * (hw / 2 + 0.03), 1.6, cz + hd * (Float(k) - 1) * 0.3), w: 1.7, h: 4.9, dir: SIMD3(sg, 0, 0)) } }
        // Clock tower at the town side.
        let t: Float = 4.6, tx = hw / 2 - 1.2, z0 = cz - hd / 2 - 0.4, th: Float = 21
        f.walls(t, t, 0.1, th, [6, 6, 6, 6], Mat.brick, b, r(), cx: tx, cz: z0); for y in [Float(8.4), 14.2, th - 0.1] { f.band(t, t, y, y + 0.5, 0.25, Mat.sandstone, s, cx: tx, cz: z0) }
        for sx in [Float(-1), 1] { for sz in [Float(-1), 1] { f.box(tx + sx * t / 2 - 0.35, tx + sx * t / 2 + 0.35, 0.1, th + 0.9, z0 + sz * t / 2 - 0.35, z0 + sz * t / 2 + 0.35, Mat.sandstone, s) } }
        for (o, u) in [(SIMD3<Float>(0, 0, 1), SIMD3<Float>(1, 0, 0)), (SIMD3(0, 0, -1), SIMD3(1, 0, 0)), (SIMD3(1, 0, 0), SIMD3(0, 0, 1)), (SIMD3(-1, 0, 0), SIMD3(0, 0, 1))] {
            let c = SIMD3(tx, 17.6, z0) + o * (t / 2 + 0.06), up = SIMD3<Float>(0, 1, 0); func q(_ a: Float, _ R: Float, _ e: Float) -> SIMD3<Float> { c + o * e + (u * cosf(a) + up * sinf(a)) * R }
            let s0 = f.out.count; for i in 0..<32 { let a = Float(i) / 32 * 2 * .pi, e = Float(i + 1) / 32 * 2 * .pi; f.tri(c, q(a, 1.45, 0), q(e, 1.45, 0), Mat.emissive, rgb(0.72, 0.68, 0.56), hint: o); f.quad(q(a, 1.42, 0.08), q(e, 1.42, 0.08), q(e, 1.68, 0.08), q(a, 1.68, 0.08), Mat.metal, rgb(0.05, 0.055, 0.05), hint: o) }
            for i in s0..<f.out.count where Int(f.out[i].normal.w) == Mat.emissive { f.out[i].color.w = 1.6 }
            for i in 0..<12 { let a = Float(i) / 12 * 2 * .pi; f.beam(q(a, 1.12, 0.03), q(a, 1.36, 0.03), 0.09, Mat.paint, rgb(0.02, 0.02, 0.02)) }; for (a, l) in [(Float(2.4), Float(0.8)), (0.6, 1.2)] { f.beam(q(0, 0, 0.05), q(a, l, 0.05), 0.09, Mat.paint, rgb(0.02, 0.02, 0.02)) }
            arch(at: SIMD3(tx, 10.0, z0) + o * (t / 2 + 0.03), w: 1.3, h: 3.4, dir: o)
        }
        f.hip(t, t, th + 0.4, 6.5, over: 0.35, Mat.slate, Self.slateC, cx: tx, cz: z0); f.cylinder(tx, z0, th + 6.8, th + 9, 0.08, 0.02, 6, Mat.metal, rgb(0.6, 0.45, 0.15))
        // Platform with yellow edge, lamps, seats, signs and canopy.
        let py = ry + 0.92, e = tz - 1.62, i = tz - 5.6, L = pl / 2; f.box(-L, L, -0.4, py, i, e, Mat.concreteWorn, rgb(0.34, 0.33, 0.31), top: Mat.paving, topCol: rgb(0.40, 0.39, 0.37)); f.box(-L, L, py, py + 0.012, e - 0.95, e - 0.75, Mat.paint, rgb(0.62, 0.42, 0.04)); f.box(-L, L, py - 0.02, py + 0.014, e - 0.28, e + 0.03, Mat.concrete, rgb(0.55, 0.54, 0.51))
        for k in 0..<3 { let q = Float(k); f.box(-3, 3, 0, py * (3 - q) / 4, i - 0.35 * (q + 1), i - 0.35 * q, Mat.concrete, rgb(0.42, 0.41, 0.39)) }
        let cy = py + (modern ? 4.1 : 3.9), iron = modern ? rgb(0.40, 0.42, 0.43) : rgb(0.035, 0.09, 0.065), C = L * 0.80, m = max(4, Int(C / 4)); var x = -C
        for _ in 0...m {
            let zc = i + 1.2; f.cylinder(x, zc, py, cy, 0.11, 0.09, 12, Mat.metal, iron); f.cylinder(x, zc, py, py + 0.35, 0.18, 0.15, 12, Mat.metal, iron)
            f.beam(SIMD3(x, cy, i - 0.6), SIMD3(x, cy + 0.25, e - 0.1), 0.12, Mat.metal, iron); f.beam(SIMD3(x, cy - 1.0, zc), SIMD3(x, cy + 0.12, zc + 1.4), 0.07, Mat.metal, iron); f.beam(SIMD3(x, cy - 1.0, zc), SIMD3(x, cy, zc - 1.0), 0.07, Mat.metal, iron); x += 2 * C / Float(m)
        }
        func roof(_ za: Float, _ zb: Float, _ ya: Float, _ yb: Float, _ mt: Int, _ c: SIMD3<Float>) { f.quad(SIMD3(-C - 0.5, ya, za), SIMD3(C + 0.5, ya, za), SIMD3(C + 0.5, yb, zb), SIMD3(-C - 0.5, yb, zb), mt, c, hint: SIMD3(0, 1, 0)); f.quad(SIMD3(-C - 0.5, ya - 0.06, za), SIMD3(C + 0.5, ya - 0.06, za), SIMD3(C + 0.5, yb - 0.06, zb), SIMD3(-C - 0.5, yb - 0.06, zb), Mat.paint, rgb(0.5, 0.5, 0.48), hint: SIMD3(0, -1, 0)) }
        let zm = (i - 0.7 + e) / 2; roof(i - 0.7, zm - 0.5, cy + 0.10, cy + 0.22, modern ? Mat.metalPlate : Mat.iron, modern ? rgb(0.36, 0.38, 0.39) : rgb(0.16, 0.17, 0.17)); roof(zm - 0.5, zm + 0.5, cy + 0.22, cy + 0.26, Mat.glass, rgb(0.10, 0.13, 0.14)); roof(zm + 0.5, e, cy + 0.26, cy + 0.34, modern ? Mat.metalPlate : Mat.iron, modern ? rgb(0.36, 0.38, 0.39) : rgb(0.16, 0.17, 0.17))
        f.box(-C - 0.5, C + 0.5, cy + 0.02, cy + 0.38, e - 0.03, e + 0.04, Mat.paint, modern ? rgb(0.20, 0.22, 0.24) : rgb(0.42, 0.36, 0.24), bottom: true)
        if !modern { var v = -C; while v < C { f.tri(SIMD3(v, cy + 0.04, e + 0.05), SIMD3(v + 0.4, cy + 0.04, e + 0.05), SIMD3(v + 0.2, cy - 0.22, e + 0.05), Mat.paint, rgb(0.42, 0.36, 0.24), hint: SIMD3(0, 0, 1)); v += 0.4 } }
        for k in 0..<m { let x = -C + 2 * C * (Float(k) + 0.5) / Float(m), zc = i + 1.2
            f.box(x - 0.5, x + 0.5, cy - 0.25, cy - 0.18, zm - 0.08, zm + 0.08, Mat.emissive, rgb(1, 0.93, 0.78), e: 2.5, bottom: true)
            if k % 2 == 0 { f.box(x - 0.9, x + 0.9, py + 0.42, py + 0.48, zc - 0.25, zc + 0.25, Mat.planks, rgb(0.24, 0.14, 0.07), bottom: true); f.box(x - 0.9, x + 0.9, py + 0.55, py + 0.95, zc - 0.29, zc - 0.24, Mat.planks, rgb(0.24, 0.14, 0.07)); for q in [Float(-0.7), 0.7] { f.box(x + q - 0.04, x + q + 0.04, py, py + 0.45, zc - 0.22, zc + 0.22, Mat.metal, iron) } }
            else { f.box(x - 1.2, x + 1.2, py + 2.6, py + 3.05, zc - 0.05, zc + 0.05, Mat.paint, modern ? rgb(0.03, 0.09, 0.26) : rgb(0.05, 0.12, 0.08), bottom: true); f.box(x - 1.05, x + 1.05, py + 2.78, py + 2.87, zc - 0.06, zc + 0.06, Mat.paint, rgb(0.75, 0.74, 0.70)); f.cylinder(x + 1.6, zc, py, py + 0.9, 0.24, 0.27, 14, Mat.paint, rgb(0.05, 0.07, 0.06), cap: Mat.paint, capCol: rgb(0.01, 0.01, 0.01)) } }
    }

    /// Airfield: runway along z, apron, glass terminal with jet bridges, control tower and hangars.
    mutating func airport(_ W: Float, _ D: Float) {
        let len = D * 0.94, rx = -W * 0.16, rw = W * 0.42, tx = rx + rw * 0.5 + 3.0, ax = tx + 6.4, aw = min(9.6, W * 0.34), white = rgb(0.74, 0.74, 0.72), yellow = rgb(0.68, 0.46, 0.04), tar = rgb(0.115, 0.115, 0.12), con = rgb(0.22, 0.215, 0.205)
        func pave(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float, _ y: Float, _ m: Int, _ c: SIMD3<Float>) { f.box(x0, x1, -0.3, y, z0, z1, m, c) }
        func mark(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float, _ c: SIMD3<Float>, _ y: Float = 0.265) { f.quad(SIMD3(x0, y, z1), SIMD3(x1, y, z1), SIMD3(x1, y, z0), SIMD3(x0, y, z0), Mat.line, c, hint: SIMD3(0, 1, 0)) }
        pave(rx - rw / 2 - 1.4, rx + rw / 2 + 1.4, -len / 2 - 2, len / 2 + 2, 0.225, Mat.asphalt, tar * 1.5); pave(rx - rw / 2, rx + rw / 2, -len / 2, len / 2, 0.25, Mat.asphalt, tar)
        pave(tx - 1.7, tx + 1.7, -len * 0.45, len * 0.45, 0.235, Mat.asphalt, tar * 1.3); for z in [-len * 0.432, -len * 0.264, 0, len * 0.264, len * 0.432] { pave(rx + rw / 2, tx, z - 1.6, z + 1.6, 0.24, Mat.asphalt, tar * 1.3); mark(rx + rw / 2 + 0.6, tx, z - 0.06, z + 0.06, yellow, 0.255); for k in 0..<2 { mark(rx + rw / 2 + 0.45 + Float(k) * 0.25, rx + rw / 2 + 0.57 + Float(k) * 0.25, z - 1.5, z + 1.5, yellow, 0.256) } }
        pave(ax - aw / 2 - 1.5, W / 2 + 1, -len * 0.42, len * 0.47, 0.23, Mat.concrete, con)
        // Paint: centreline, edges, piano keys, touchdown bars, taxi lines, stands.
        var z = -len * 0.43; while z < len * 0.41 { mark(rx - 0.16, rx + 0.16, z, z + 3.2, white); z += 5.6 }
        for s in [Float(-1), 1] { mark(rx + s * (rw / 2 - 0.5) - 0.12, rx + s * (rw / 2 - 0.5) + 0.12, -len / 2, len / 2, white); for k in 0..<4 { for q in [Float(-1), 1] { let x = rx + q * (0.75 + Float(k) * rw * 0.095); mark(x - rw * 0.028, x + rw * 0.028, s * len * 0.482 - 2.4, s * len * 0.482 + 2.4, white) } }
            for q in [Float(-1), 1] { mark(rx + q * rw * 0.2 - 0.5, rx + q * rw * 0.2 + 0.5, s * len * 0.36 - 2.6, s * len * 0.36 + 2.6, white); for k in 0..<2 { mark(rx + q * (rw * 0.2 + Float(k) * 0.7) - 0.22, rx + q * (rw * 0.2 + Float(k) * 0.7) + 0.22, s * len * 0.28 - 1.6, s * len * 0.28 + 1.6, white) } } }
        mark(tx - 0.07, tx + 0.07, -len * 0.45, len * 0.45, yellow, 0.25); for g in [Float(-0.24), -0.077, 0.086, 0.24] { let gz = g * len; mark(ax - 0.06, ax + 0.06, gz - 9, gz + 3, yellow, 0.245); mark(tx, ax, gz - 5.7, gz - 5.58, yellow, 0.246); mark(ax - 0.9, ax + 0.9, gz + 2.9, gz + 3.05, yellow, 0.246); mark(ax - 4.4, ax - 4.3, gz - 5, gz + 5, rgb(0.5, 0.05, 0.03), 0.245) }
        z = -len / 2; while z <= len / 2 { for s in [Float(-1), 1] { f.dome(rx + s * (rw / 2 + 0.6), 0.25, z, SIMD3(0.12, 0.16, 0.12), 0, 1.57, 8, 3, Mat.emissive, rgb(1, 0.9, 0.65), e: 3) }; f.dome(tx - 1.9, 0.24, z * 0.88, SIMD3(0.10, 0.14, 0.10), 0, 1.57, 8, 3, Mat.emissive, rgb(0.08, 0.2, 1), e: 3); z += 7 }
        for k in 0..<4 { let x = rx - rw / 2 - 2.6 - Float(k) * 0.8; f.box(x - 0.25, x + 0.25, 0.1, 0.55, len * 0.33, len * 0.33 + 0.5, Mat.emissive, k < 2 ? rgb(1, 0.05, 0.03) : rgb(1, 0.95, 0.85), e: 3) }
        // Terminal: curtain wall between slim steel trees under a long curved roof.
        let x0 = W / 2 - 7.4, x1 = W / 2 + 1.6, tl = len * 0.26, h: Float = 7.4; let q = [SIMD2(x0, -tl), SIMD2(x0, tl), SIMD2(x1, tl), SIMD2(x1, -tl)]
        for k in 0..<4 { f.wall(q[k], q[(k + 1) % 4], 0.2, h, 2, Mat.concrete, rgb(0.42, 0.43, 0.44), r(), bay: 1.8, floor: 3.7) }
        var roof: [[SIMD3<Float>]] = []; for zz in [-tl - 1.6, -tl * 0.5, 0, tl * 0.5, tl + 1.6] { var a: [SIMD3<Float>] = [], b: [SIMD3<Float>] = []; for k in 0...16 { let u = Float(k) / 16, x = x0 - 2.6 + (x1 - x0 + 4.4) * u, y = h + 0.3 + sinf(.pi * (0.10 + 0.75 * u)) * 2.0; a.append(SIMD3(x, y + 0.28, zz)); b.append(SIMD3(x, y, zz)) }; roof.append(a + [a[16]] + [b[16]] + b.reversed() + [b[0], a[0]]) }
        f.loft(roof, { _, j in (Mat.paint, j < 16 ? rgb(0.36, 0.38, 0.40) : rgb(0.42, 0.33, 0.23)) })
        for sg in [Float(-1), 1] { var pts: [SIMD3<Float>] = []; for k in 3...14 { let u = Float(k) / 16, x = x0 - 2.6 + (x1 - x0 + 4.4) * u; pts.append(SIMD3(min(max(x, x0), x1), h + 0.32 + sinf(.pi * (0.10 + 0.75 * u)) * 2.0, sg * tl)) }; for k in 0..<(pts.count - 1) { f.quad(SIMD3(pts[k].x, h, sg * tl), SIMD3(pts[k + 1].x, h, sg * tl), pts[k + 1], pts[k], Mat.glass, rgb(0.08, 0.10, 0.11), hint: SIMD3(0, 0, sg)) } }
        for x in [x0, x1] { f.box(x - 0.05, x + 0.05, h, h + 1.6 + (x == x1 ? -0.9 : 0.3), -tl, tl, Mat.glass, rgb(0.08, 0.10, 0.11), e: 0.6) }
        z = -tl; while z <= tl + 0.1 { let x = x0 - 1.7; f.cylinder(x, z, 0.2, 5.2, 0.13, 0.11, 10, Mat.metal, rgb(0.55, 0.56, 0.57)); for (dx, dz) in [(Float(-0.7), Float(-1.3)), (-0.7, 1.3), (1.4, -1.3), (1.4, 1.3)] { f.beam(SIMD3(x, 5.1, z), SIMD3(x + dx, h + 1.05 + dx * 0.35, z + dz), 0.09, Mat.metal, rgb(0.55, 0.56, 0.57)) }; z += tl / 4 }
        for g in [Float(-0.077), 0.086, -0.20, 0.20] { let gz = g * len + 3.6; f.box(ax + 2.0, x0 + 0.2, 2.7, 4.9, gz - 0.9, gz + 0.9, Mat.metalPlate, rgb(0.46, 0.47, 0.48), bottom: true); for s in [Float(-1), 1] { f.box(ax + 2.6, x0 - 0.2, 3.5, 4.4, gz + s * 0.92 - 0.02, gz + s * 0.92 + 0.02, Mat.glass, rgb(0.05, 0.06, 0.07), e: 0.8) }; f.cylinder(ax + 3.0, gz, 0.2, 2.8, 0.22, 0.22, 12, Mat.metal, rgb(0.4, 0.41, 0.42)); f.box(ax + 1.6, ax + 2.1, 2.5, 5.0, gz - 1.05, gz + 1.05, Mat.paint, rgb(0.05, 0.05, 0.055), bottom: true) }
        // Control tower.
        let cx = W / 2 - 3.6, cz = -len * 0.345; f.cylinder(cx, cz, 0.2, 21, 2.0, 1.5, 24, Mat.concrete, rgb(0.38, 0.37, 0.355)); f.cylinder(cx, cz, 21, 23.2, 1.5, 3.3, 24, Mat.paint, rgb(0.42, 0.43, 0.43)); f.cylinder(cx, cz, 23.2, 24.0, 3.45, 3.45, 24, Mat.paint, rgb(0.50, 0.51, 0.52)); f.cylinder(cx, cz, 24.0, 26.8, 3.0, 3.6, 12, Mat.glass, rgb(0.05, 0.08, 0.085), e: 0.7); f.cylinder(cx, cz, 26.8, 27.4, 3.95, 3.95, 24, Mat.paint, rgb(0.56, 0.57, 0.57))
        for k in 0..<12 { let a = Float(k) / 12 * 2 * .pi; f.beam(SIMD3(cx + cosf(a) * 3.02, 24, cz + sinf(a) * 3.02), SIMD3(cx + cosf(a) * 3.62, 26.8, cz + sinf(a) * 3.62), 0.09, Mat.paint, rgb(0.5, 0.51, 0.52)); f.beam(SIMD3(cx + cosf(a) * 3.35, 24, cz + sinf(a) * 3.35), SIMD3(cx + cosf(a) * 3.35, 24.9, cz + sinf(a) * 3.35), 0.05, Mat.metal, rgb(0.5, 0.5, 0.5)) }
        f.cylinder(cx, cz, 27.4, 29.2, 0.5, 0.4, 12, Mat.paint, rgb(0.5, 0.51, 0.52)); f.box(cx - 1.6, cx + 1.6, 29.2, 29.8, cz - 0.15, cz + 0.15, Mat.paint, rgb(0.55, 0.12, 0.05), bottom: true); f.cylinder(cx + 1.2, cz + 1.0, 27.4, 32, 0.05, 0.03, 6, Mat.metal, rgb(0.6, 0.6, 0.6)); f.dome(cx + 1.2, 32, cz + 1.0, SIMD3(repeating: 0.16), 0, .pi, 8, 5, Mat.emissive, rgb(1, 0.03, 0.02), e: 5)
        // Barrel-roofed hangars and fuel tanks.
        for hz in [len * 0.335, len * 0.425] { let hx = W / 2 - 6.2, r: Float = 4.2, dep: Float = 4.6, n = 16; let c = rgb(0.38, 0.42, 0.45)
            for k in 0..<n { let a = Float(k) / Float(n) * .pi, b = Float(k + 1) / Float(n) * .pi; func p(_ t: Float, _ x: Float, _ R: Float) -> SIMD3<Float> { SIMD3(x, 0.2 + 1.4 + sinf(t) * R * 0.95, hz + cosf(t) * R) }
                f.quad(p(a, hx - dep, r), p(b, hx - dep, r), p(b, hx + dep, r), p(a, hx + dep, r), Mat.iron, c, hint: SIMD3(0, sinf((a + b) / 2), cosf((a + b) / 2)))
                f.tri(p(a, hx - dep + 0.3, r), p(b, hx - dep + 0.3, r), SIMD3(hx - dep + 0.3, 1.6, hz), Mat.metalPlate, c * 0.7, hint: SIMD3(-1, 0, 0)); f.tri(p(a, hx + dep, r), p(b, hx + dep, r), SIMD3(hx + dep, 1.6, hz), Mat.iron, c, hint: SIMD3(1, 0, 0)) }
            f.box(hx - dep + 0.3, hx + dep, 0.2, 1.6, hz - r, hz + r, Mat.metalPlate, c * 0.8); for k in 0..<4 { let z = hz - r * 0.8 + Float(k) * r * 0.4; f.box(hx - dep + 0.12, hx - dep + 0.22, 0.2, 4.0, z + 0.03, z + r * 0.4 - 0.03, Mat.metalPlate, rgb(0.30, 0.33, 0.36)) } }
        for k in 0..<2 { let x = W / 2 - 2.6, z = -len * 0.40 + 0.0 - Float(k) * 5; f.cylinder(x, z, 0.2, 3.8, 1.8, 1.8, 26, Mat.paint, rgb(0.62, 0.62, 0.60)); f.cylinder(x, z, 3.8, 4.3, 1.8, 0.1, 26, Mat.paint, rgb(0.55, 0.55, 0.53)); f.box(x - 0.1, x + 0.1, 0.2, 4.3, z + 1.78, z + 1.9, Mat.metal, rgb(0.4, 0.4, 0.4)) }
    }
}
