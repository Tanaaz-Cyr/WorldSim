import simd
import Foundation

/// The lie of an airfield and the comings and goings on it, in metres: the runway runs along z, the terminal stands at +x.
struct CityAirfield {
    let W: Float, D: Float
    /// Runway, taxiway, where noses stop before the terminal, and the terminal's near and far walls.
    var rwX: Float { -W / 2 + 32 }
    var txX: Float { -W / 2 + 100 }
    var noseX: Float { W / 2 - 66 }
    var hallX: Float { W / 2 - 58 }
    var backX: Float { W / 2 - 34 }
    static let rwW: Float = 38, txW: Float = 17, stands = 5, gap: Float = 72
    var half: Float { D * 0.475 }
    func gate(_ i: Int) -> Float { 36 + (Float(i) - 2) * Self.gap }
    /// The apron for small and freight aircraft lies beyond the last stand.
    var quiet: ClosedRange<Float> { -D / 2 + 10 ... gate(0) - 40 }

    struct Pose { var at: SIMD2<Float>, up: Float = 0, yaw: Float, pitch: Float = 0, gear = true, running = true }

    /// A path with its corners rounded, and the way along it.
    struct Way {
        var pts: [SIMD2<Float>] = [], run: [Float] = [0]
        init(_ q: [SIMD2<Float>], round r: Float) {
            pts = [q[0]]; for i in 1..<(q.count - 1) { let a = simd_normalize(q[i - 1] - q[i]), b = simd_normalize(q[i + 1] - q[i]), k = min(r, simd_distance(q[i - 1], q[i]) * 0.48, simd_distance(q[i + 1], q[i]) * 0.48); for j in 0...10 { let t = Float(j) / 10; pts.append(q[i] + a * k * (1 - t) * (1 - t) + b * k * t * t) } }; pts.append(q[q.count - 1])
            for i in 1..<pts.count { run.append(run[i - 1] + simd_distance(pts[i - 1], pts[i])) }
        }
        var length: Float { run.last! }
        func at(_ s: Float) -> SIMD2<Float> { if s <= 0 { return pts[0] + simd_normalize(pts[1] - pts[0]) * s }; let n = pts.count; if s >= length { return pts[n - 1] + simd_normalize(pts[n - 1] - pts[n - 2]) * (s - length) }; var i = 1; while run[i] < s { i += 1 }; return simd_mix(pts[i - 1], pts[i], SIMD2(repeating: (s - run[i - 1]) / max(1e-4, run[i] - run[i - 1]))) }
        func pose(_ s: Float, _ L: Float) -> Pose { let a = at(s - L * 0.18), b = at(s + L * 0.32), d = b - a; return Pose(at: a + d * 0.36, yaw: atan2f(d.x, d.y)) }
    }

    static let slot: Float = 72, turns: Float = 5, down: Float = 192
    static var round: Float { slot * turns }
    /// Which turn of its timetable stand `i` is in: a new aircraft comes with every turn.
    static func turn(_ i: Int, _ time: Float) -> (n: Int, t: Float) { let x = time + Float(i) * slot + 20, n = floorf(x / round); return (Int(n), x - n * round) }
    /// Where the aircraft of stand `i` is, `t` seconds into its turn; nil while it is away. `L` is its length.
    func pose(_ i: Int, _ t: Float, _ L: Float) -> Pose? {
        let gz = gate(i), gx = noseX - L / 2, hr = half, start = -hr + 24 + L * 0.3
        func ease(_ x: Float) -> Float { let q = min(max(x, 0), 1); return q * q * (3 - 2 * q) }
        /// Time-and-way for a run at speed `v` with a gentle start and stop.
        func along(_ t: Float, _ length: Float, _ v: Float) -> Float { let a: Float = 1.6, ramp = v / a; if t < ramp { return 0.5 * a * t * t }; let total = length / v + ramp; if t > total - ramp { let q = max(0, total - t); return length - 0.5 * a * q * q }; return v * (t - ramp / 2) }
        let out = Way([SIMD2(txX, gz + 10), SIMD2(txX, -hr + 8), SIMD2(rwX, -hr + 8), SIMD2(rwX, start)], round: 30), vt: Float = 15, tOut = out.length / vt + vt / 1.6, roll: Float = 100, go = roll - 2 - tOut, push = go - 20
        if t < push { return Pose(at: SIMD2(gx, gz), yaw: .pi / 2, running: false) }
        if t < go { let u = ease((t - push) / 16), w = ease((t - push - 6) / 10); return Pose(at: SIMD2(gx + (txX - gx) * u, gz + 10 * w), yaw: .pi / 2 + .pi / 2 * w) }
        if t < roll { return out.pose(along(t - go, out.length, vt), L) }
        if t < 160 {      // the run, the lift and the climb
            let u = t - roll, a: Float = 4.6, lift: Float = 11.7; if u < lift { let n = ease((u - lift + 2.6) / 3.2); return Pose(at: SIMD2(rwX, start + 0.5 * a * u * u), yaw: 0, pitch: 0.14 * n) }
            let q = u - lift, z = start + 0.5 * a * lift * lift + a * lift * q + 0.8 * q * q; if z > 3200 { return nil }; let e = min(q, 5); return Pose(at: SIMD2(rwX, z), up: 54 * 0.17 * (e * e / 10 + max(0, q - 5)), yaw: 0, pitch: 0.14 + 0.06 * ease(q / 4), gear: q < 4.5)
        }
        let v: Float = 62, hit = -hr + 60, before = t - Self.down
        if before < -30 { return nil }
        if before < 0 { let d = -before, fl = ease((5 - d) / 5); return Pose(at: SIMD2(rwX, hit - v * d), up: max(0, v * d * 0.056 - 3.4 * (1 - expf(-d * 0.7)) * 1.0), yaw: 0, pitch: 0.035 + 0.05 * fl, gear: d < 24) }
        let way = Way([SIMD2(rwX, hit), SIMD2(rwX, hr - 8), SIMD2(txX, hr - 8), SIMD2(txX, gz), SIMD2(gx, gz)], round: 30), stop = hr - 40 - hit, slow: Float = 13, dec = (v * v - slow * slow) / (2 * stop), tr = (v - slow) / dec
        if before < tr { return { var p = way.pose(v * before - 0.5 * dec * before * before, L); p.pitch = 0.085 * (1 - ease(before / 3)); return p }() }
        let q = before - tr, rest = way.length - stop, a: Float = 1.3, brake = slow / a, total = rest / slow + brake / 2
        if q < total { let s = q < total - brake ? slow * q : rest - 0.5 * a * (total - q) * (total - q); return way.pose(stop + s, L) }
        return Pose(at: SIMD2(gx, gz), yaw: .pi / 2, running: q < total + 8)
    }
}
