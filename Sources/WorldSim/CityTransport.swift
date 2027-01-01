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
            f.box(x - 0.5, x + 0.5, cy - 0.25, cy - 0.18, zm - 0.08, zm + 0.08, Mat.emissive, rgb(1, 0.93, 0.78), e: 2.5, bottom: true); for q in [Float(-0.4), 0.4] { f.cylinder(x + q, zm, cy - 0.2, cy + 0.20, 0.02, 0.02, 6, Mat.metal, iron) }
            if k % 2 == 0 { f.box(x - 0.9, x + 0.9, py + 0.42, py + 0.48, zc - 0.25, zc + 0.25, Mat.planks, rgb(0.24, 0.14, 0.07), bottom: true); f.box(x - 0.9, x + 0.9, py + 0.55, py + 0.95, zc - 0.29, zc - 0.24, Mat.planks, rgb(0.24, 0.14, 0.07)); for q in [Float(-0.7), 0.7] { f.box(x + q - 0.04, x + q + 0.04, py, py + 0.45, zc - 0.22, zc + 0.22, Mat.metal, iron) } }
            else { for q in [Float(-1), 1] { f.cylinder(x + q, zc, py + 3.0, cy + 0.14, 0.025, 0.025, 6, Mat.metal, iron) }; f.box(x - 1.2, x + 1.2, py + 2.6, py + 3.05, zc - 0.05, zc + 0.05, Mat.paint, modern ? rgb(0.03, 0.09, 0.26) : rgb(0.05, 0.12, 0.08), bottom: true); f.box(x - 1.05, x + 1.05, py + 2.78, py + 2.87, zc - 0.06, zc + 0.06, Mat.paint, rgb(0.75, 0.74, 0.70)); f.cylinder(x + 1.6, zc, py, py + 0.9, 0.24, 0.27, 14, Mat.paint, rgb(0.05, 0.07, 0.06), cap: Mat.paint, capCol: rgb(0.01, 0.01, 0.01)) } }
    }

    /// Airfield, true to size: runway along z, parallel taxiway, five stands with jet bridges, terminal, tower, hangars and car park.
    mutating func airport(_ A: CityAirfield, _ dev: Double) {
        let hr = A.half, rx = A.rwX, tx = A.txX, rw = CityAirfield.rwW, tw = CityAirfield.txW, W = A.W, D = A.D, white = rgb(0.74, 0.74, 0.72), yellow = rgb(0.68, 0.46, 0.04), tar = rgb(0.115, 0.115, 0.12), con = rgb(0.25, 0.245, 0.235), steel = rgb(0.55, 0.56, 0.57), jets = dev >= 10.85
        func pave(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float, _ y: Float, _ m: Int, _ c: SIMD3<Float>) { f.box(x0, x1, -1.2, y, z0, z1, m, c) }
        func mark(_ x0: Float, _ x1: Float, _ z0: Float, _ z1: Float, _ c: SIMD3<Float>, _ y: Float = 0.256) { f.quad(SIMD3(x0, y, z1), SIMD3(x1, y, z1), SIMD3(x1, y, z0), SIMD3(x0, y, z0), Mat.line, c, hint: SIMD3(0, 1, 0)) }
        /// A painted line along a path.
        func stripe(_ w: CityAirfield.Way, _ y: Float, _ half: Float = 0.11) { for i in 1..<w.pts.count { let a = w.pts[i - 1], b = w.pts[i]; if simd_distance(a, b) < 0.05 { continue }; let d = simd_normalize(b - a) * 0.02, n = simd_normalize(SIMD2(b.y - a.y, a.x - b.x)) * half, p = a - d, q = b + d; f.quad(SIMD3(p.x - n.x, y, p.y - n.y), SIMD3(p.x + n.x, y, p.y + n.y), SIMD3(q.x + n.x, y, q.y + n.y), SIMD3(q.x - n.x, y, q.y - n.y), Mat.line, yellow, hint: SIMD3(0, 1, 0)) } }
        func lamp(_ x: Float, _ z: Float, _ c: SIMD3<Float>, _ s: Float = 0.16) { f.dome(x, 0.25, z, SIMD3(s, s * 1.2, s), 0, 1.57, 6, 2, Mat.emissive, c, e: 4) }
        // Runway with shoulders, taxiway and its links, apron, road and car park.
        pave(rx - rw / 2 - 4, rx + rw / 2 + 4, -hr - 6, hr + 6, 0.215, Mat.asphalt, tar * 1.5); pave(rx - rw / 2, rx + rw / 2, -hr, hr, 0.25, Mat.asphalt, tar)
        pave(tx - tw / 2, tx + tw / 2, -hr, hr, 0.235, Mat.asphalt, tar * 1.3)
        for z in [-hr + 8, -hr * 0.42, hr * 0.22, hr - 8] { pave(rx + rw / 2, tx - tw / 2, z - 8, z + 8, 0.235, Mat.asphalt, tar * 1.3); for k in 0..<4 { let x = tx - 24 - Float(k) * 0.9; if k < 2 { mark(x - 0.15, x + 0.15, z - 8, z + 8, yellow, 0.241) } else { var q = z - 8; while q < z + 8 { mark(x - 0.15, x + 0.15, q, q + 1, yellow, 0.241); q += 2 } } } }
        let q0 = A.quiet.lowerBound, last = A.gate(4) + 40, edge = tx + tw / 2; pave(edge, A.hallX + 4, A.quiet.upperBound, last, 0.235, Mat.concrete, con); pave(edge + 6, A.noseX + 6, q0, A.quiet.upperBound, 0.235, Mat.concrete, con * 0.94)
        pave(edge, edge + 6, q0 + 10, q0 + 26, 0.233, Mat.asphalt, tar * 1.3); pave(A.backX, A.backX + 9, q0 - 4, D / 2 - 2, 0.235, Mat.asphalt, tar * 1.1); pave(A.backX + 9.6, W / 2, A.gate(0) - 24, A.gate(4) + 24, 0.235, Mat.asphalt, tar * 1.25)
        var z = A.gate(0) - 21.4; while z < A.gate(4) + 20 { for row in 0..<3 { let x = A.backX + 14 + Float(row) * 6.2 - (row == 2 ? 0.8 : 0); mark(x - 2.4, x + 2.4, z - 0.05, z + 0.05, white, 0.25) }; z += 2.75 }
        z = q0; while z < D / 2 - 6 { mark(A.backX + 4.4, A.backX + 4.55, z, z + 2.2, white, 0.25); z += 6 }
        // Paint on the runway: centreline, edges, piano keys, aiming and touchdown marks.
        z = -hr + 46; while z < hr - 46 { mark(rx - 0.45, rx + 0.45, z, z + 15, white); z += 26 }
        for s in [Float(-1), 1] { mark(rx + s * (rw / 2 - 1.2) - 0.45, rx + s * (rw / 2 - 1.2) + 0.45, -hr, hr, white); mark(rx - rw / 2 + 1, rx + rw / 2 - 1, s * hr - 0.9, s * hr + 0.9, white)
            for k in 0..<5 { for q in [Float(-1), 1] { let x = rx + q * (2.6 + Float(k) * 3.2); mark(x - 0.9, x + 0.9, s * (hr - 21) - 13, s * (hr - 21) + 13, white) } }
            for q in [Float(-1), 1] { mark(rx + q * 8 - 2.2, rx + q * 8 + 2.2, s * (hr - 88) - 16, s * (hr - 88) + 16, white); for r0 in [Float(54), 134] { for k in 0..<(r0 < 100 ? 3 : 2) { let x = rx + q * (6 + Float(k) * 2.6); mark(x - 0.8, x + 0.8, s * (hr - r0) - 8, s * (hr - r0) + 8, white) } } } }
        // Rubber left by the wheels where they touch.
        for q in [Float(-3.4), 3.4] { mark(rx + q - 1.1, rx + q + 1.1, -hr + 52, -hr + 150, rgb(0.03, 0.03, 0.032), 0.258) }
        stripe(CityAirfield.Way([SIMD2(rx + 1, -hr + 40), SIMD2(rx + 1, -hr + 8), SIMD2(tx, -hr + 8), SIMD2(tx, 0)], round: 30), 0.243); stripe(CityAirfield.Way([SIMD2(tx, 0), SIMD2(tx, hr - 8), SIMD2(rx + 1, hr - 8), SIMD2(rx + 1, hr - 40)], round: 30), 0.243)
        for s in [Float(-1), 1] { z = -hr; while z < hr { if !((z > -hr - 1 && z < -hr + 20) || z > hr - 20) || s > 0 { mark(tx + s * (tw / 2 - 0.6) - 0.1, tx + s * (tw / 2 - 0.6) + 0.1, z, z + 9.8, yellow, 0.241) }; z += 10 } }
        for g in 0..<CityAirfield.stands { let gz = A.gate(g); stripe(CityAirfield.Way([SIMD2(tx, gz + 42), SIMD2(tx, gz), SIMD2(A.noseX - 3, gz)], round: 30), 0.243); mark(A.noseX - 8, A.noseX - 7.5, gz - 3, gz + 3, yellow, 0.241)
            for s in [Float(-1), 1] { var x = tx + tw / 2 + 12; while x < A.noseX + 4 { mark(x, x + 4, gz + s * 35.7 - 0.14, gz + s * 35.7 + 0.14, rgb(0.5, 0.05, 0.03), 0.241); x += 6 } } }
        // Lights: white along the runway, green and red across its ends, blue by the taxiway, a lit path for those coming in.
        z = -hr; while z <= hr { for s in [Float(-1), 1] { lamp(rx + s * (rw / 2 + 1), z, rgb(1, 0.9, 0.65), 0.2) }; z += 20 }; z = -hr + 30; while z <= hr - 30 { for s in [Float(-1), 1] { lamp(tx + s * (tw / 2 + 0.8), z, rgb(0.05, 0.15, 1)) }; z += 18 }
        for q in stride(from: -rw / 2, through: rw / 2, by: 3.2) { lamp(rx + q, -hr - 1.5, rgb(0.05, 1, 0.25), 0.2); lamp(rx + q, hr + 1.5, rgb(1, 0.03, 0.02), 0.2) }
        for j in 0..<4 { let x = rx - rw / 2 - 9 - Float(j) * 3; for q in [Float(-0.5), 0.5] { f.box(x + q - 0.06, x + q + 0.06, -5, 0.5, -hr + 76, -hr + 76.3, Mat.metal, rgb(0.5, 0.35, 0.05)) }; f.box(x - 0.8, x + 0.8, 0.45, 0.95, -hr + 75.8, -hr + 76.5, Mat.emissive, j < 2 ? rgb(1, 0.05, 0.03) : rgb(1, 0.95, 0.85), e: 3) }
        // Windsock.
        f.cylinder(rx - 32, -hr + 110, -6, 6, 0.07, 0.05, 8, Mat.metal, steel); for j in 0..<5 { f.beam(SIMD3(rx - 32 - Float(j) * 0.7, 5.8 - Float(j) * 0.14, -hr + 110), SIMD3(rx - 32.7 - Float(j) * 0.7, 5.66 - Float(j) * 0.14, -hr + 110), 0.72 - Float(j) * 0.09, Mat.linen, j % 2 == 0 ? rgb(0.55, 0.12, 0.01) : white) }

        let x0 = A.hallX, x1 = A.backX - 4, z0 = A.gate(0) - 30, z1 = A.gate(4) + 24
        if jets {
            // Terminal: a long glass hall under a curved roof on slim steel trees, a road-side canopy, and a jet bridge to every stand.
            let h: Float = 13.5, q = [SIMD2(x0, z0), SIMD2(x0, z1), SIMD2(x1, z1), SIMD2(x1, z0)]
            for k in 0..<4 { f.wall(q[k], q[(k + 1) % 4], 0.2, h, 2, Mat.concrete, rgb(0.42, 0.43, 0.44), r(), bay: 3.0, floor: 4.4) }
            func top(_ u: Float) -> Float { h + 0.5 + sinf(.pi * (0.10 + 0.72 * u)) * 4.2 }; let xa = x0 - 5, xb = x1 + 8
            var roof: [[SIMD3<Float>]] = []; for zz in [z0 - 4, z0, (z0 + z1) / 2, z1, z1 + 4] { var a: [SIMD3<Float>] = [], b: [SIMD3<Float>] = []; for k in 0...18 { let u = Float(k) / 18, x = xa + (xb - xa) * u; a.append(SIMD3(x, top(u) + 0.55, zz)); b.append(SIMD3(x, top(u), zz)) }; roof.append(a + [a[18]] + [b[18]] + b.reversed() + [b[0], a[0]]) }
            f.loft(roof, { _, j in (Mat.paint, j < 18 ? rgb(0.44, 0.45, 0.46) : rgb(0.42, 0.33, 0.23)) })
            z = z0 + 8; while z < z1 - 6 { for u in [Float(0.30), 0.62] { let x = xa + (xb - xa) * u; f.box(x - 1.6, x + 1.6, top(u) + 0.5, top(u) + 1.1, z - 3, z + 3, Mat.glass, rgb(0.05, 0.06, 0.07), e: 0.8) }; z += 14 }
            for zz in [z0, z1] { for k in 2...15 { let u0 = Float(k) / 18, u1 = Float(k + 1) / 18, a = min(max(xa + (xb - xa) * u0, x0), x1), b = min(max(xa + (xb - xa) * u1, x0), x1); if b - a > 0.01 { f.quad(SIMD3(a, h, zz), SIMD3(b, h, zz), SIMD3(b, top(u1), zz), SIMD3(a, top(u0), zz), Mat.glass, rgb(0.08, 0.10, 0.11), hint: SIMD3(0, 0, zz < 0 ? -1 : 1)) } } }
            for (x, u) in [(x0, (x0 - xa) / (xb - xa)), (x1, (x1 - xa) / (xb - xa))] { f.box(x - 0.08, x + 0.08, h, top(u) + 0.1, z0, z1, Mat.glass, rgb(0.08, 0.10, 0.11), e: 0.6) }
            z = z0 + 6; while z <= z1 { for (x, lean) in [(x0 - 2.6, Float(-1)), (x1 + 5, 1)] { f.cylinder(x, z, 0.2, 9, 0.24, 0.19, 10, Mat.metal, steel); for (dx, dz) in [(Float(-1.6), Float(-3)), (-1.6, 3), (1.8, -3), (1.8, 3)] { let u = (x + dx - xa) / (xb - xa); f.beam(SIMD3(x, 8.8, z), SIMD3(x + dx, top(u), z + dz), 0.17, Mat.metal, steel) }; _ = lean }; z += 18 }
            for g in 0..<CityAirfield.stands { let gz = A.gate(g), nose = A.noseX, side: Float = gz + 15, doorX = nose - 8.5      // a fixed arm, then the telescope to the forward door
                f.box(nose + 3, x0 + 0.3, 4.2, 7.2, side - 1.5, side + 1.5, Mat.paint, rgb(0.56, 0.57, 0.58), bottom: true); for s in [Float(-1), 1] { f.box(nose + 3.6, x0 - 0.2, 5.1, 6.5, side + s * 1.53 - 0.03, side + s * 1.53 + 0.03, Mat.glass, rgb(0.05, 0.06, 0.07), e: 0.8) }
                f.cylinder(nose + 3, side, 0.2, 7.6, 2.3, 2.3, 20, Mat.paint, rgb(0.52, 0.53, 0.54)); f.cylinder(nose + 3, side, 0.2, 4.2, 0.7, 0.7, 14, Mat.concrete, rgb(0.4, 0.4, 0.39))
                let a = SIMD3<Float>(nose + 3, 5.4, side), b = SIMD3<Float>(doorX, 4.9, gz + 5.4), m = a + (b - a) * 0.5; f.beam(a, m, 2.9, Mat.paint, rgb(0.56, 0.57, 0.58)); f.beam(m, b, 2.55, Mat.paint, rgb(0.50, 0.51, 0.53)); f.beam(SIMD3(m.x - 1.5, 0.2, m.z - 1.3), SIMD3(m.x - 1.5, 4.0, m.z - 1.3), 0.4, Mat.metal, steel); for s in [Float(-1), 1] { f.beam(SIMD3(m.x - 1.5 + s * 1.5, 0.7, m.z - 1.3 - 0.25), SIMD3(m.x - 1.5 + s * 1.5, 0.7, m.z - 1.3 + 0.25), 1.1, Mat.paint, rgb(0.02, 0.02, 0.02)) }
                f.cylinder(b.x, b.z, 3.3, 6.6, 1.9, 1.9, 18, Mat.paint, rgb(0.05, 0.05, 0.055))
                f.box(x0 - 0.3, x0 - 0.1, 8.5, 10.1, gz - 1.6, gz + 1.6, Mat.emissive, rgb(0.9, 0.62, 0.08), e: 2) }
        } else {
            // The first air age: a cream hall with rounded ends, its control room on the roof.
            let c = rgb(0.58, 0.54, 0.44), m: Float = 36, hl: Float = 46; let q = [SIMD2(x0 + 4, m - hl), SIMD2(x0 + 4, m + hl), SIMD2(x1, m + hl), SIMD2(x1, m - hl)]
            for (q, y0, y1) in [(q, Float(0.2), Float(8.4)), ([SIMD2(x0 + 6, m - 20), SIMD2(x0 + 6, m + 20), SIMD2(x1 - 2, m + 20), SIMD2(x1 - 2, m - 20)], 8.4, 12.6)] { for k in 0..<4 { f.wall(q[k], q[(k + 1) % 4], y0, y1, 1, Mat.stucco, c, r(), bay: 3.2, floor: 4.1) }; f.box(q[0].x - 0.5, q[2].x + 0.5, y1, y1 + 0.7, q[0].y - 0.5, q[2].y + 0.5, Mat.stucco, c * 1.1, bottom: true) }
            for s in [Float(-1), 1] { f.cylinder((x0 + 4 + x1) / 2, m + s * hl, 0.2, 7.6, (x1 - x0 - 4) / 2, (x1 - x0 - 4) / 2, 28, Mat.stucco, c * 0.96) }; f.cylinder(x0 + 12, m, 13.3, 16.2, 3.6, 4.1, 16, Mat.glass, rgb(0.05, 0.08, 0.085), e: 0.7); f.cylinder(x0 + 12, m, 16.2, 16.8, 4.5, 4.5, 20, Mat.stucco, c * 1.1); f.cylinder(x0 + 12, m, 16.8, 23, 0.07, 0.04, 6, Mat.metal, steel)
            f.box(x0 - 2, x0 + 4, 4.4, 4.8, m - 24, m + 24, Mat.stucco, c * 1.1, bottom: true); for j in 0..<7 { f.cylinder(x0 - 1, m - 22.5 + Float(j) * 7.5, 0.2, 4.4, 0.2, 0.2, 12, Mat.stucco, c) }
        }
        // Control tower.
        if jets { let cx = A.hallX + 10, cz = A.quiet.upperBound - 2, H: Float = 44; f.cylinder(cx, cz, 0.2, H - 6, 3.6, 2.5, 28, Mat.concrete, rgb(0.42, 0.41, 0.395)); f.cylinder(cx, cz, H - 6, H - 1.5, 2.5, 5.6, 28, Mat.paint, rgb(0.46, 0.47, 0.47)); f.cylinder(cx, cz, H - 1.5, H, 5.9, 5.9, 28, Mat.paint, rgb(0.54, 0.55, 0.56)); f.cylinder(cx, cz, H, H + 4.2, 4.9, 6.0, 16, Mat.glass, rgb(0.05, 0.08, 0.085), e: 0.7); f.cylinder(cx, cz, H + 4.2, H + 5.1, 6.6, 6.6, 28, Mat.paint, rgb(0.58, 0.59, 0.59))
            for k in 0..<16 { let a = Float(k) / 16 * 2 * .pi; f.beam(SIMD3(cx + cosf(a) * 4.93, H, cz + sinf(a) * 4.93), SIMD3(cx + cosf(a) * 6.03, H + 4.2, cz + sinf(a) * 6.03), 0.14, Mat.paint, rgb(0.5, 0.51, 0.52)) }
            f.cylinder(cx, cz, H + 5.1, H + 8.4, 0.9, 0.7, 14, Mat.paint, rgb(0.5, 0.51, 0.52)); f.box(cx - 3.2, cx + 3.2, H + 8.4, H + 9.6, cz - 0.3, cz + 0.3, Mat.paint, rgb(0.55, 0.12, 0.05), bottom: true); f.cylinder(cx + 3, cz + 2, H + 5, H + 13, 0.09, 0.05, 6, Mat.metal, steel); f.dome(cx + 3, H + 13, cz + 2, SIMD3(repeating: 0.28), 0, .pi, 8, 5, Mat.emissive, rgb(1, 0.03, 0.02), e: 5)
            f.box(cx - 8, cx + 8, 0.2, 7, cz - 7, cz + 7, Mat.concrete, rgb(0.44, 0.43, 0.42)) }
        // Arched hangars behind the quiet apron, their doors part open, and the fuel tanks.
        let span = A.quiet.upperBound - A.quiet.lowerBound - 14, n = max(1, Int(span / 38)); for j in 0..<n { let hz = A.quiet.lowerBound + 20 + Float(j) * 38, hx = A.noseX + 28, r0: Float = 16.5, dep: Float = 19, c = [rgb(0.38, 0.42, 0.45), rgb(0.34, 0.37, 0.33)][j % 2], m = 22, rise: Float = 0.72, base: Float = 4
            func p(_ t: Float, _ x: Float, _ R: Float) -> SIMD3<Float> { SIMD3(x, 0.2 + base + sinf(t) * R * rise, hz + cosf(t) * R) }
            for k in 0..<m { let a = Float(k) / Float(m) * .pi, b = Float(k + 1) / Float(m) * .pi, o = SIMD3(0, sinf((a + b) / 2), cosf((a + b) / 2)); f.quad(p(a, hx - dep, r0), p(b, hx - dep, r0), p(b, hx + dep, r0), p(a, hx + dep, r0), Mat.iron, c, hint: o); f.quad(p(a, hx - dep, r0 - 0.4), p(b, hx - dep, r0 - 0.4), p(b, hx + dep, r0 - 0.4), p(a, hx + dep, r0 - 0.4), Mat.iron, c * 0.5, hint: -o); f.quad(p(a, hx - dep, r0 - 0.4), p(b, hx - dep, r0 - 0.4), p(b, hx - dep, r0), p(a, hx - dep, r0), Mat.paint, c * 1.2, hint: SIMD3(-1, 0, 0)); f.tri(p(a, hx + dep, r0), p(b, hx + dep, r0), SIMD3(hx + dep, 1.6, hz), Mat.iron, c, hint: SIMD3(1, 0, 0)) }
            for s in [Float(-1), 1] { f.box(hx - dep, hx + dep, 0.2, 0.2 + base, hz + s * r0 - 0.3, hz + s * r0 + 0.3, Mat.metalPlate, c * 0.8) }; f.box(hx + dep - 0.3, hx + dep, 0.2, 0.3 + base, hz - r0, hz + r0, Mat.iron, c)
            for (k, zz) in [Float(-0.98), -0.72, 0.46, 0.72].enumerated() { let a = hz + zz * r0, b = a + r0 * 0.26, top = 0.2 + base + sqrtf(max(0, 1 - pow(max(abs(a - hz), abs(b - hz)) / r0, 2))) * r0 * rise * 0.96; f.box(hx - dep + 0.3 + Float(k % 2) * 0.35, hx - dep + 0.5 + Float(k % 2) * 0.35, 0.2, top, a, b, Mat.metalPlate, rgb(0.46, 0.47, 0.48)) }
            f.box(hx - dep + 1, hx + dep - 0.4, 0.2, 0.26, hz - r0 + 0.3, hz + r0 - 0.3, Mat.concrete, con); f.box(hx - 8, hx + 8, 0.2 + base + r0 * rise - 1.0, 0.2 + base + r0 * rise - 0.8, hz - 0.3, hz + 0.3, Mat.emissive, rgb(1, 0.93, 0.8), e: 3, bottom: true) }
        for j in 0..<3 { let x = W / 2 - 9, z = A.quiet.lowerBound + 12 + Float(j) * 15; f.cylinder(x, z, 0.2, 9, 5.5, 5.5, 32, Mat.paint, rgb(0.62, 0.62, 0.60)); f.cylinder(x, z, 9, 10, 5.5, 0.2, 32, Mat.paint, rgb(0.55, 0.55, 0.53)); f.box(x - 0.3, x + 0.3, 0.2, 9.6, z + 5.45, z + 5.75, Mat.metal, rgb(0.4, 0.4, 0.4)) }
        // Tall floodlights along the stands.
        for g in 0..<CityAirfield.stands { let x = A.noseX + 2, z = A.gate(g) + 36; f.cylinder(x, z, 0.2, 21, 0.32, 0.16, 10, Mat.metal, steel); f.box(x - 0.5, x + 0.1, 20.6, 21.4, z - 2.2, z + 2.2, Mat.paint, rgb(0.1, 0.1, 0.11)); f.box(x - 0.56, x - 0.5, 20.7, 21.3, z - 2.1, z + 2.1, Mat.emissive, rgb(1, 0.95, 0.85), e: 6) }
    }
}
