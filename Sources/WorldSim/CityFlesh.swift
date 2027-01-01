import Foundation
import simd

// MARK: - A body under few clothes

/// The skin of a body as one unbroken surface from the neck to the wrists and the ankles, for those who wear little.
///
/// The scans were taken in shirts and trousers, so what is under them has to be made. Trunk, limbs, muscles and bones
/// are described as rounded forms round the scan's own joints and melted into each other, and the surface round all of
/// them is then cut into small even pieces. There are no seams at the shoulders, the armpits or the hips.
struct CityFlesh {
    typealias V = SIMD3<Float>
    struct Frame {
        var height: Float, female: Bool, shoulder: [V], elbow: [V], wrist: [V], kneeX: Float, kneeY: Float, kneeZ: Float, ankleX: Float, neckY: Float
        /// The middle of the trunk at a height, how far the scan reaches from there in a direction, and the scanned neck: in every direction how far down its skin goes, and how far out it is in steps of a centimetre from there up.
        var centre: (Float) -> Float, reach: (Float, Float) -> Float, neck: [(low: Float, r: [Float])]
    }
    private let f: Frame, k: Float, H: Float
    private var limbs: [Limb] = [], forms: [Form] = [], mids: [Float] = [], caps: [[Float]] = []
    private static let cell: Float = 0.02, turn = 48

    /// A limb along two bones; `r` is its thickness at even steps from the first joint to the last, `flat` how much narrower it is across `axis`.
    private struct Limb { var a: V, b: V, c: V, r: [Float], back: [Float], low: V, high: V }
    /// A muscle or bone: an ellipsoid that is melted into what lies round it.
    private struct Form { var at: V, size: V, x: V, y: V, z: V, melt: Float, cut: Bool, reach: Float }

    private static func ss(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
    private static func melt(_ a: Float, _ b: Float, _ k: Float) -> Float { let h = max(k - abs(a - b), 0) / k; return min(a, b) - h * h * h * k / 6 }
    private static func along(_ t: [Float], _ x: Float) -> Float {
        let n = t.count - 1, p = min(max(x, 0), 1) * Float(n), i = min(Int(p), n - 1), u = p - Float(i), a = t[max(0, i - 1)], b = t[i], c = t[i + 1], d = t[min(n, i + 2)]; return b + 0.5 * u * (c - a + u * (2 * a - 5 * b + 4 * c - d + u * (3 * (b - c) + d - a)))
    }
    /// Half width, depth in front and depth behind of the trunk, by height.
    private static let man: [(y: Float, w: Float, f: Float, b: Float)] = [(0.44, 0.140, 0.085, 0.100), (0.48, 0.166, 0.098, 0.118), (0.52, 0.166, 0.100, 0.116), (0.56, 0.154, 0.100, 0.098), (0.60, 0.146, 0.099, 0.090), (0.64, 0.147, 0.103, 0.092), (0.68, 0.155, 0.110, 0.100), (0.72, 0.168, 0.114, 0.110), (0.76, 0.170, 0.108, 0.114), (0.79, 0.160, 0.092, 0.108), (0.82, 0.118, 0.070, 0.090), (0.85, 0.066, 0.056, 0.066), (0.90, 0.054, 0.052, 0.056)]
    private static let woman: [(y: Float, w: Float, f: Float, b: Float)] = [(0.44, 0.150, 0.086, 0.106), (0.48, 0.174, 0.098, 0.124), (0.52, 0.168, 0.099, 0.116), (0.56, 0.146, 0.095, 0.094), (0.60, 0.126, 0.088, 0.082), (0.64, 0.126, 0.090, 0.083), (0.68, 0.133, 0.097, 0.090), (0.72, 0.140, 0.104, 0.098), (0.76, 0.139, 0.096, 0.100), (0.79, 0.131, 0.080, 0.096), (0.82, 0.104, 0.062, 0.082), (0.85, 0.056, 0.050, 0.060), (0.90, 0.047, 0.047, 0.050)]

    init(_ f: Frame) {
        self.f = f; H = f.height; k = f.height / 1.8; let s: Float = f.female ? 0.89 : 1, k = k
        let n = Int(H / Self.cell) + 2; mids = (0..<n).map { f.centre(Float($0) * Self.cell) }; for _ in 0..<4 { let m = mids; for i in 1..<(n - 1) { mids[i] = (m[i - 1] + m[i] * 2 + m[i + 1]) / 4 } }
        caps = (0..<n).map { i in (0..<Self.turn).map { f.reach(Float(i) * Self.cell, Float($0) / Float(Self.turn) * 2 * .pi) } }
        // Muscles lie on the trunk as it is: how far its surface is in front of or behind the middle, beside the middle line.
        func on(_ x: Float, _ y: Float, back: Bool = false) -> Float { var z: Float = 0.08; for _ in 0..<5 { let r = trunk(y, atan2f(x, back ? -z : z)); z = sqrtf(max(r * r - x * x, 0.0009)) }; return back ? mid(y) - z : mid(y) + z }
        for i in 0..<2 {
            let S = f.shoulder[i], E = f.elbow[i], W = f.wrist[i], side: Float = E.x > 0 ? 1 : -1, d = simd_normalize(E - S), l = simd_normalize(W - E)
            limb(S - d * 0.012 * k, E, W + l * 0.026 * k, [0.050, 0.0505, 0.0475, 0.045, 0.0405, 0.0435, 0.0410, 0.0325, 0.0215].map { $0 * k * s }, back: [])
            let hip = V(side * 0.088 * k * (f.female ? 1.04 : 1), 0.495 * H, mid(0.49 * H) - 0.004 * k), knee = V(side * f.kneeX, f.kneeY, f.kneeZ), ankle = V(side * f.ankleX, 0.078, f.kneeZ - 0.040 * k)
            limb(hip, knee, ankle, [0.083, 0.083, 0.076, 0.065, 0.0535, 0.0535, 0.0500, 0.0395, 0.0345].map { $0 * k * (f.female ? 0.955 : 1) }, back: [0, 0, 0, 0, 0.002, 0.010, 0.011, 0.005, 0].map { $0 * k })
            let front = simd_normalize(V(0, 0, 1) - d * d.z), out = simd_normalize(simd_cross(front, d)), up = out.y > 0 ? out : -out
            // Shoulder cap, the two sides of the upper arm, and the thick part of the forearm.
            form(S + d * 0.030 * k + up * 0.006 * k, V(0.066, 0.045, 0.050) * k * s, x: d, y: up, melt: 0.030)
            if !f.female {
                form(S + (E - S) * 0.58 + front * 0.016 * k, V(0.070, 0.030, 0.034) * k, x: d, y: up, melt: 0.018)
                form(S + (E - S) * 0.50 - front * 0.016 * k, V(0.085, 0.032, 0.035) * k, x: d, y: up, melt: 0.020)
            }
            form(E - d * 0.002 * k - front * 0.026 * k * s, V(0.022, 0.018, 0.017) * k * s, x: d, y: up, melt: 0.020)      // the point of the elbow
            form(E + (W - E) * 0.24 + up * 0.011 * k * s, V(0.070, 0.031, 0.033) * k * s, x: l, y: simd_normalize(up - l * simd_dot(up, l)), melt: 0.020)
            // From the neck to the shoulder, collarbone and shoulder blade.
            let m = mid(0.80 * H), base = V(side * 0.030 * k, 0.858 * H, mid(0.85 * H) - 0.014 * k), tip = V(S.x - side * 0.012 * k, S.y + 0.028 * k * s, S.z * 0.6 + m * 0.4), rope = tip - base
            form(base + rope * 0.50 - V(0, 0.016, 0) * k, V(simd_length(rope) * 0.66, 0.030 * k * s, 0.040 * k * s), x: simd_normalize(rope), y: V(0, 1, 0), melt: 0.045)
            let inner = V(side * 0.020 * k, 0.812 * H, mid(0.81 * H) + (f.female ? 0.066 : 0.074) * k), outer = V(S.x - side * 0.008 * k, S.y + 0.026 * k, S.z * 0.5 + m * 0.5 + 0.030 * k), bone = outer - inner
            form((inner + outer) / 2, V(simd_length(bone) * 0.54, 0.0085 * k, 0.0085 * k), x: simd_normalize(bone), y: V(0, 1, 0), melt: 0.016)
            form(V(side * 0.082 * k * s, 0.748 * H, on(0.082 * k * s, 0.748 * H, back: true) + 0.010 * k), V(0.056, 0.084, 0.018) * k * s, x: V(1, 0, 0), y: simd_normalize(V(-side * 0.14, 1, 0)), melt: 0.058)
            if f.female {
                form(V(side * 0.062 * k, 0.708 * H, on(0.062 * k, 0.708 * H) - 0.030 * k), V(0.070, 0.070, 0.042) * k, x: V(1, 0, 0), y: V(0, 1, 0), melt: 0.070)      // always under the wrap
            } else {
                form(V(side * 0.076 * k, 0.742 * H, on(0.076 * k, 0.742 * H) - 0.018 * k), V(0.086, 0.054, 0.029) * k, x: simd_normalize(V(1, side * 0.20, -side * 0.32)), y: V(0, 1, 0), melt: 0.044)
                form(V(side * 0.118 * k, 0.720 * H, mid(0.72 * H) - 0.040 * k), V(0.040, 0.100, 0.056) * k, x: V(1, 0, 0), y: V(0, 1, 0), melt: 0.040)
                for q in 0..<3 { form(V(side * 0.033 * k, (0.688 - 0.030 * Float(q)) * H, on(0.033 * k, (0.688 - 0.030 * Float(q)) * H) - 0.008 * k), V(0.030, 0.024, 0.012) * k, x: V(1, 0, 0), y: V(0, 1, 0), melt: 0.020) }
            }
            // Kneecap, shin and the two heads of the calf.
            form(knee + V(0, 0.004, 0.040) * k * s, V(0.026, 0.032, 0.018) * k * s, x: V(1, 0, 0), y: V(0, 1, 0), melt: 0.022)
            let shin = ankle - knee, dir = simd_normalize(shin); form(knee + shin * 0.42 + V(-side * 0.008, 0, 0.026) * k * s, V(0.013 * k, simd_length(shin) * 0.38, 0.016 * k), x: V(1, 0, 0), y: dir, melt: 0.022)
            for (o, drop) in [(Float(-1), Float(0.33)), (1, 0.27)] { form(knee + shin * drop + V(o * side * 0.019, 0, -0.030) * k * s, V(0.026, 0.078, 0.027) * k * s, x: V(1, 0, 0), y: dir, melt: 0.024) }
        }
        // The hollows: along the spine, down the breastbone and the belly, and above the breastbone.
        form(V(0, 0.690 * H, on(0, 0.69 * H, back: true) - 0.010 * k), V(0.014, 0.150, 0.016) * k, x: V(1, 0, 0), y: V(0, 1, 0), melt: 0.022, cut: true)
        form(V(0, 0.838 * H, mid(0.84 * H) + 0.074 * k), V(0.012, 0.010, 0.012) * k, x: V(1, 0, 0), y: V(0, 1, 0), melt: 0.014, cut: true)
        if !f.female { form(V(0, 0.680 * H, on(0, 0.68 * H) + 0.010 * k), V(0.007, 0.120, 0.012) * k, x: V(1, 0, 0), y: V(0, 1, 0), melt: 0.014, cut: true) }
    }
    private mutating func limb(_ a: V, _ b: V, _ c: V, _ r: [Float], back: [Float]) { let m = (r.max() ?? 0) + 0.06; limbs.append(Limb(a: a, b: b, c: c, r: r, back: back, low: simd_min(simd_min(a, b), c) - m, high: simd_max(simd_max(a, b), c) + m)) }
    private mutating func form(_ at: V, _ size: V, x: V, y: V, melt: Float, cut: Bool = false) { let yy = simd_normalize(y - x * simd_dot(y, x)); forms.append(Form(at: at, size: size, x: x, y: yy, z: simd_cross(x, yy), melt: melt * k, cut: cut, reach: size.max() + 0.06)) }

    private func mid(_ y: Float) -> Float { let p = min(max(y / Self.cell, 0), Float(mids.count) - 1.01), i = Int(p); return mids[i] + (mids[i + 1] - mids[i]) * (p - Float(i)) }
    private func cap(_ y: Float, _ a: Float) -> Float {
        let p = min(max(y / Self.cell, 0), Float(caps.count) - 1.01), i = Int(p), u = p - Float(i), q = (a / (2 * .pi) + 2) * Float(Self.turn), j = Int(q), v = q - Float(j), n = Self.turn
        return (caps[i][j % n] * (1 - v) + caps[i][(j + 1) % n] * v) * (1 - u) + (caps[i + 1][j % n] * (1 - v) + caps[i + 1][(j + 1) % n] * v) * u
    }
    /// How far the trunk reaches at a height in a direction.
    private func trunk(_ y: Float, _ a: Float) -> Float {
        let t = f.female ? Self.woman : Self.man, h = y / H; var i = 0; while i < t.count - 2, t[i + 1].y < h { i += 1 }; let u = min(1.2, max(-0.5, (h - t[i].y) / (t[i + 1].y - t[i].y))), p = t[max(0, i - 1)], q = t[i], r = t[i + 1], s = t[min(t.count - 1, i + 2)]
        func c(_ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float { b + 0.5 * u * (c - a + u * (2 * a - 5 * b + 4 * c - d + u * (3 * (b - c) + d - a))) }
        let w = c(p.w, q.w, r.w, s.w) * k, x = sinf(a), z = cosf(a), d = (z > 0 ? c(p.f, q.f, r.f, s.f) : c(p.b, q.b, r.b, s.b)) * k, e: Float = 2.35; var R = powf(powf(abs(x) / w, e) + powf(abs(z) / d, e), -1 / e)
        // Never wider than the scan in its clothes, and at the neck just inside the scanned skin.
        let low = Self.ss(0.80, 0.76, h); if low > 0 { let most = cap(y, a) - 0.007; if R > most { R += (max(most, R * 0.80) - R) * low } }
        let (low1, r1) = throat(y, a), high = Self.ss(low1 - 0.040, low1 + 0.002, y); if high > 0 { R += (r1 - 0.0032 - R) * high }
        return R
    }
    /// How far down the scanned skin of the neck goes in a direction, and how far out it is at a height.
    private func throat(_ y: Float, _ a: Float) -> (Float, Float) {
        let n = f.neck.count, q = (a / (2 * .pi) + 2) * Float(n), j = Int(q), v = q - Float(j)
        func one(_ t: (low: Float, r: [Float])) -> Float { let p = min(max((y - t.low) / 0.01, 0), Float(t.r.count) - 1.01), i = Int(p); return t.r[i] + (t.r[i + 1] - t.r[i]) * (p - Float(i)) }
        let s = f.neck[j % n], t = f.neck[(j + 1) % n]; return (s.low * (1 - v) + t.low * v, one(s) * (1 - v) + one(t) * v)
    }
    /// A slanting cut through the neck above the lip that the scan's collar pulls out: height in the middle, and how much it rises per metre forwards.
    func cut() -> SIMD2<Float> {
        let n = f.neck.count, q = (0..<n).map { k -> SIMD2<Float> in let a = Float(k) / Float(n) * 2 * .pi; return SIMD2(mid(f.neck[k].low) + cosf(a) * f.neck[k].r[0], f.neck[k].low) }, m = q.reduce(.zero, +) / Float(n)
        var u: Float = 0, v: Float = 1e-6; for p in q { u += (p.x - m.x) * (p.y - m.y); v += (p.x - m.x) * (p.x - m.x) }; let b = min(0.9, max(-0.9, u / v)), a = m.y - b * m.x; return SIMD2(a + 0.034 + (q.map { $0.y - a - b * $0.x }.max() ?? 0), b)
    }
    /// How low the scanned skin reaches in a direction.
    func lip(_ a: Float) -> Float { let n = f.neck.count, k = Int(((a / (2 * .pi) + 2) * Float(n)).rounded()); return max(f.neck[k % n].low, f.neck[(k + 1) % n].low, f.neck[(k + n - 1) % n].low) }
    /// The middle of the neck at a height.
    func axis(_ y: Float) -> Float { mid(y) }
    /// The distance of a point from the trunk alone, which a wrap round the chest lies on.
    func chest(_ p: V, forms all: Bool = true) -> Float {
        let z = p.z - mid(p.y), r = simd_length(SIMD2(p.x, z)), end = max(0.452 * H - p.y, p.y - f.neckY - 0.016); var d = (r - trunk(p.y, atan2f(p.x, z))) * 0.92; if end > 0 { d = max(d, 0) + end }; if all { d = add(d, p) { abs($0.at.x) < abs(f.shoulder[0].x) * 0.66 } }; return d
    }
    private func add(_ d0: Float, _ p: V, _ which: (Form) -> Bool = { _ in true }) -> Float {
        var d = d0; for q in forms { let v = p - q.at; if simd_length_squared(v) > q.reach * q.reach || !which(q) { continue }
            let l = V(simd_dot(v, q.x), simd_dot(v, q.y), simd_dot(v, q.z)), a = simd_length(l / q.size), b = simd_length(l / (q.size * q.size)), e = b > 1e-6 ? a * (a - 1) / b : -q.size.min(); d = q.cut ? -Self.melt(-d, e, q.melt) : Self.melt(d, e, q.melt) }
        return d
    }
    func distance(_ p: V) -> Float {
        var d = chest(p, forms: false)
        for (i, l) in limbs.enumerated() where all(p .> l.low) && all(p .< l.high) {
            func part(_ a: V, _ b: V, _ base: Float) -> Float { let e = b - a, t = min(1, max(0, simd_dot(p - a, e) / simd_length_squared(e))); var q = a + e * t; let u = base + t / 2; if !l.back.isEmpty { q.z -= Self.along(l.back, u) }; return simd_distance(p, q) - Self.along(l.r, u) }
            let e = min(part(l.a, l.b, 0), part(l.b, l.c, 0.5)); d = Self.melt(d, e, (i % 2 == 0 ? 0.050 : 0.040) * k)
        }
        d = add(d, p); if p.y > f.neckY - 0.20 * k, abs(p.x) < 0.16 {      // under the scanned skin of the neck, never through it
            let z = p.z - mid(p.y), r = simd_length(SIMD2(p.x, z)), (low, out) = throat(p.y, atan2f(p.x, z)), e = (r - out + 0.0032) * 0.9, on = Self.ss(low - 0.012, low + 0.003, p.y) * Self.ss(0.15, 0.10, abs(p.x)); if on > 0, e > d { d += (e - d) * on }
        }; return d
    }
    private func slope(_ p: V, _ h: Float = 0.0012) -> V {
        let a = V(1, -1, -1), b = V(-1, -1, 1), c = V(-1, 1, -1), d = V(1, 1, 1), n = a * distance(p + a * h) + b * distance(p + b * h) + c * distance(p + c * h) + d * distance(p + d * h); return n / (4 * h)
    }

    /// The nearest point that lies `off` above the skin.
    func above(_ p0: V, off: Float) -> V? {
        var p = p0; for _ in 0..<4 { let g = slope(p, 0.004), l = simd_length_squared(g); if l < 0.05 { return nil }; p -= g / l * (distance(p) - off) }; return abs(distance(p) - off) < 0.006 && simd_distance(p, p0) < 0.12 ? p : nil
    }
    /// How far from the middle of an arm its skin lies in a direction, if anything else of the body is not in the way.
    func out(_ q: V, _ way: V, off: Float) -> Float? {
        var r: Float = 0.012; if distance(q + way * r) > off { return nil }; for _ in 0..<40 { let d = distance(q + way * r) - off; if abs(d) < 0.0004 { return r }; r += max(-d, 0.0006) * 0.9; if r > 0.095 { return nil } }; return r
    }

    struct Mesh { var p: [V] = [], n: [V] = [], index: [UInt32] = [] }
    /// The surface in pieces of about `step` metres.
    func mesh(_ step: Float) -> Mesh {
        let reach = abs(f.wrist[0].x) + 0.05, low = V(-reach, 0.060, -0.34), high = V(reach, f.neckY + 0.05, 0.34), n = SIMD3<Int>(Int((high.x - low.x) / step) + 2, Int((high.y - low.y) / step) + 2, Int((high.z - low.z) / step) + 2), (X, Y, Z) = (n.x, n.y, n.z)
        func at(_ x: Int, _ y: Int, _ z: Int) -> Int { (z * Y + y) * X + x }; var d = [Float](repeating: 1, count: X * Y * Z); let B = 4, far = step * Float(B) * 1.05
        // Only blocks that the surface can pass through are worked out point by point.
        d.withUnsafeMutableBufferPointer { q in let out = UncheckedBox(q)
            DispatchQueue.concurrentPerform(iterations: (Z + B - 1) / B) { bz in let q = out.value; for by in 0..<((Y + B - 1) / B) { for bx in 0..<((X + B - 1) / B) {
                let c = low + V(Float(bx * B) + 1.5, Float(by * B) + 1.5, Float(bz * B) + 1.5) * step, e = distance(c), skip = abs(e) > far * 1.25
                for z in (bz * B)..<min(Z, bz * B + B) { for y in (by * B)..<min(Y, by * B + B) { for x in (bx * B)..<min(X, bx * B + B) { q[at(x, y, z)] = skip ? e : distance(low + V(Float(x), Float(y), Float(z)) * step) } } } } } } }
        var m = Mesh(), id = [Int32](repeating: -1, count: d.count)
        for z in 0..<(Z - 1) { for y in 0..<(Y - 1) { for x in 0..<(X - 1) {
            var neg = 0, c = V.zero, k: Float = 0; for i in 0..<8 where d[at(x + (i & 1), y + (i >> 1 & 1), z + (i >> 2))] < 0 { neg += 1 }; if neg == 0 || neg == 8 { continue }
            for (i, j) in Self.edges { let a = d[at(x + (i & 1), y + (i >> 1 & 1), z + (i >> 2))], b = d[at(x + (j & 1), y + (j >> 1 & 1), z + (j >> 2))]; if (a < 0) == (b < 0) { continue }; let t = a / (a - b), u = V(Float(i & 1), Float(i >> 1 & 1), Float(i >> 2)), v = V(Float(j & 1), Float(j >> 1 & 1), Float(j >> 2)); c += u + (v - u) * t; k += 1 }
            id[at(x, y, z)] = Int32(m.p.count); m.p.append(low + (V(Float(x), Float(y), Float(z)) + c / k) * step) } } }
        for z in 1..<(Z - 1) { for y in 1..<(Y - 1) { for x in 1..<(X - 1) { let a = d[at(x, y, z)] < 0
            func quad(_ i: Int, _ j: Int, _ k: Int, _ l: Int, _ flip: Bool) { let q = [id[i], id[j], id[k], id[l]]; if q.contains(-1) { return }; let o = (flip ? [0, 2, 1, 0, 3, 2] : [0, 1, 2, 0, 2, 3]).map { UInt32(q[$0]) }; m.index += o }
            if a != (d[at(x + 1, y, z)] < 0) { quad(at(x, y - 1, z - 1), at(x, y, z - 1), at(x, y, z), at(x, y - 1, z), !a) }
            if a != (d[at(x, y + 1, z)] < 0) { quad(at(x - 1, y, z - 1), at(x - 1, y, z), at(x, y, z), at(x, y, z - 1), !a) }
            if a != (d[at(x, y, z + 1)] < 0) { quad(at(x - 1, y - 1, z), at(x, y - 1, z), at(x, y, z), at(x - 1, y, z), !a) } } } }
        // Every point is set on the surface itself.
        m.n = m.p; let count = m.p.count; m.p.withUnsafeMutableBufferPointer { a in m.n.withUnsafeMutableBufferPointer { b in let p = UncheckedBox(a), n = UncheckedBox(b)
            DispatchQueue.concurrentPerform(iterations: (count + 255) / 256) { j in for i in (j * 256)..<min(count, j * 256 + 256) { var q = p.value[i]; for _ in 0..<2 { let g = slope(q), l = max(simd_length(g), 0.3); q -= g / l * min(step, max(-step, distance(q) / l)) }; p.value[i] = q; let g = slope(q); n.value[i] = simd_length(g) > 1e-5 ? simd_normalize(g) : V(0, 1, 0) } } } }
        return m
    }
    private struct UncheckedBox<T>: @unchecked Sendable { let value: T; init(_ v: T) { value = v } }
    private static let edges = [(0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), (4, 6), (5, 7), (0, 4), (1, 5), (2, 6), (3, 7)]
}
