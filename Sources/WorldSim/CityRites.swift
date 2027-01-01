import Foundation
import Metal
import simd

/// Motions nobody was recorded in: praying, kneeling, bowing, blessing, clapping, cheering, dancing in a ring, and making music.
/// They are worked out on each scan's own skeleton, limb by limb, so hands meet and feet stay on the ground whoever wears them.
extension CityAvatar {
    private typealias V = SIMD3<Float>
    private typealias M3 = simd_float3x3
    /// A moment of a motion, in the frame of someone 1.75 m tall who looks along +z with +x to their left.
    private struct Pose {
        var hips = V(0, 0, 0), tilt: Float = 0, twist: Float = 0, lean: Float = 0, roll: Float = 0, nod: Float = 0
        /// Wrists (left, right) with the way fingers and thumbs point; ankles with the pitch of the foot; where knees and elbows point.
        var hand = [V(0.25, 0.86, 0.10), V(-0.25, 0.86, 0.10)], finger = [V(0.05, -1, 0.1), V(-0.05, -1, 0.1)], thumb = [V(0, 0, 1), V(0, 0, 1)]
        var foot = [V(0.11, 0.10, -0.05), V(-0.11, 0.10, -0.05)], pitch: [Float] = [0, 0], elbow = V(0.55, -0.6, -0.55), prop: V?
        /// Known only from recordings: turns of hips, waist, chest, neck and head; the way each elbow points; turns of the feet.
        var turns: [M3] = [], elbows: [V] = [], soles: [M3] = []
    }
    private static func rx(_ a: Float) -> M3 { M3(columns: (V(1, 0, 0), V(0, cosf(a), sinf(a)), V(0, -sinf(a), cosf(a)))) }
    private static func ry(_ a: Float) -> M3 { M3(columns: (V(cosf(a), 0, -sinf(a)), V(0, 1, 0), V(sinf(a), 0, cosf(a)))) }
    private static func rz(_ a: Float) -> M3 { M3(columns: (V(cosf(a), sinf(a), 0), V(-sinf(a), cosf(a), 0), V(0, 0, 1))) }
    /// Axes along `a`, with the second as near to `b` as it can be.
    private static func axes(_ a: V, _ b: V) -> M3 { let x = simd_normalize(a); var y = b - x * simd_dot(b, x); if simd_length(y) < 1e-4 { y = abs(x.y) < 0.9 ? V(0, 1, 0) - x * x.y : V(1, 0, 0) - x * x.x }; y = simd_normalize(y); return M3(columns: (x, y, simd_cross(x, y))) }

    /// A lively dance on the spot, recorded (made by scripts/assets/build_dance.py), and how long it lasts.
    private static let recorded: ([Pose], Float) = {
        guard let d = try? Data(contentsOf: CityMaterials.root.appendingPathComponent("People/dance.bin")), d.count > 12, d.prefix(4) == Data("DNC1".utf8) else { return ([], 1) }
        let n = Int(d.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }), s = d.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 8, as: Float.self) }; guard n > 0, n < 1000, d.count >= 12 + n * 384 else { return ([], 1) }
        let f = d.withUnsafeBytes { b in (0..<(n * 96)).map { b.loadUnaligned(fromByteOffset: 12 + $0 * 4, as: Float.self) } }
        return ((0..<n).map { i in
            func v(_ k: Int) -> V { V(f[i * 96 + k], f[i * 96 + k + 1], f[i * 96 + k + 2]) }; func m(_ k: Int) -> M3 { M3(rows: [v(k), v(k + 3), v(k + 6)]) }
            var p = Pose(); p.hips = v(0); p.turns = (0..<5).map { m(3 + $0 * 9) }; p.hand = [v(48), v(51)]; p.finger = [v(54), v(57)]; p.thumb = [v(60), v(63)]; p.elbows = [v(66), v(69)]; p.foot = [v(72), v(75)]; p.soles = [m(78), m(87)]; return p }, s)
    }()

    /// The motions: name, seconds, metres gone in one round, frames, and what it looks like `t` (0…1) of the way through.
    private static let rites: [(String, Float, Float, Int, (Float) -> Pose)] = {
        func wave(_ t: Float, _ n: Float = 1, _ p: Float = 0) -> Float { sinf((t * n + p) * 2 * .pi) }
        func smooth(_ t: Float, _ a: Float, _ b: Float) -> Float { let x = min(1, max(0, (t - a) / (b - a))); return x * x * (3 - 2 * x) }
        func both(_ p: inout Pose, _ h: V, _ f: V, _ t: V) { p.hand = [h, V(-h.x, h.y, h.z)]; p.finger = [f, V(-f.x, f.y, f.z)]; p.thumb = [t, V(-t.x, t.y, t.z)] }
        func kneel(_ up: Float) -> Pose { var p = Pose(); p.hips = V(0, -0.615 + 0.12 * up, 0.13 * up); p.foot = [V(0.10, 0.075, -0.07), V(-0.10, 0.075, -0.07)]; p.pitch = [2.25, 2.25]; return p }
        func stand(_ t: Float) -> Pose { var p = Pose(); p.hips = V(0.012 * wave(t), -0.012, 0); p.roll = 0.012 * wave(t, 1, 0.1); return p }
        let dance: (String, Float, Float, Int, (Float) -> Pose) = { let (d, s) = CityAvatar.recorded; if d.isEmpty { return ("Jig", 1, 0, 2, { t in stand(t) }) }; return ("Jig", s, 0, d.count, { t in d[min(d.count - 1, Int((t * Float(d.count)).rounded()))] }) }()
        return [
            ("Pray", 5, 0, 14, { t in var p = stand(t); p.lean = 0.05; p.nod = 0.34 + 0.04 * wave(t, 1, 0.3); both(&p, V(0.034, 1.17, 0.27), V(-0.05, 0.93, 0.36), V(0, 0.36, -0.93)); p.elbow = V(0.34, -1, -0.15); return p }),
            ("Hail", 6, 0, 18, { t in var p = stand(t); p.lean = -0.07; p.nod = -0.30; both(&p, V(0.34 + 0.03 * wave(t), 1.66 + 0.05 * wave(t, 1, 0.25), 0.16), V(0.16, 1, 0.05), V(-1, 0.1, 0.1)); p.elbow = V(0.9, -0.5, -0.2); return p }),
            ("Kneel", 6, 0, 14, { t in var p = kneel(0); p.lean = 0.10 + 0.012 * wave(t); p.nod = 0.34 + 0.03 * wave(t, 1, 0.3); both(&p, V(0.034, 0.56, 0.27), V(-0.05, 0.90, 0.42), V(0, 0.42, -0.90)); p.elbow = V(0.34, -1, -0.15); return p }),
            ("Bow", 9, 0, 46, { t in
                let d = smooth(t, 0.22, 0.38) - smooth(t, 0.62, 0.78); var p = kneel(d); p.tilt = 1.25 * d; p.lean = 0.08 + 0.72 * d; p.nod = 0.28 + 0.16 * d - 0.1 * sinf(d * .pi)
                let a = V(0.13, 0.36, 0.27), b = V(0.22, 0.075, 0.72), h = a + (b - a) * d + V(0, 0.07 * sinf(d * .pi), 0); both(&p, h, V(-0.1 * d, -0.32 * (1 - d), 1), V(-1, 0, 0)); p.elbow = V(0.8, 0.25 * d - 0.3, -0.6); return p }),
            ("Bless", 6, 0, 18, { t in var p = stand(t); p.nod = 0.10; p.hand = [V(0.12, 1.12, 0.25), V(-0.27 + 0.03 * wave(t), 1.44 + 0.07 * wave(t, 1, 0.25), 0.40)]; p.finger = [V(-0.6, 0.35, 0.3), V(0, 1, 0.12)]; p.thumb = [V(0, 1, 0.1), V(1, 0, 0)]; p.elbow = V(0.4, -1, -0.2); return p }),
            ("Clap", 1.1, 0, 16, { t in var p = stand(t); let o = 0.5 + 0.5 * cosf(t * 4 * .pi); p.hips.y -= 0.015 * o; both(&p, V(0.035 + 0.13 * o, 1.17 + 0.02 * o, 0.34), V(-0.22 + 0.15 * o, 0.45, 0.86), V(0.1, 0.86, -0.45)); p.elbow = V(0.4, -1, -0.2); return p }),
            ("Hooray", 1.2, 0, 16, { t in var p = Pose(); let b = abs(wave(t, 1)); p.hips = V(0, -0.03 - 0.05 * b, 0); p.lean = -0.05; p.nod = -0.16; both(&p, V(0.33, 1.95 - 0.15 * b, 0.10), V(0.05, 1, 0.1), V(-1, 0, 0)); p.elbow = V(0.9, -0.2, 0.1); return p }),
            ("Undress", 3.2, 0, 30, { t in      // pulls something over the head: down to the hem, up, and off
                var p = stand(t); let a = smooth(t, 0.04, 0.20) - smooth(t, 0.84, 0.98), b = smooth(t, 0.22, 0.50) - smooth(t, 0.56, 0.82), x = 0.25 - 0.10 * a - 0.02 * b + 0.10 * sinf(b * .pi), y = 0.86 + 0.02 * a + 0.94 * b, z = 0.10 + 0.10 * a + 0.10 * sinf(b * .pi) - 0.02 * b
                p.nod = 0.28 * a - 0.10 * b + 0.16 * sinf(b * .pi); p.lean = 0.07 * a - 0.03 * b; both(&p, V(x, y, z), V(-0.35 * a - 0.55 * b, -1 + 1.9 * b, 0.25), V(-0.3, 0.1, 1)); p.elbow = V(1, -0.35 + 0.35 * b, -0.25); return p }),
            ("Wind", 2.4, 0, 24, { t in      // winds something round the hips, and ties it in front
                var p = stand(t); let a = smooth(t, 0.04, 0.22) - smooth(t, 0.80, 0.98), w = smooth(t, 0.25, 0.68); p.nod = 0.34 * a; p.lean = 0.06 * a; both(&p, V(0.25 - 0.03 * a - 0.12 * a * w, 0.86 + 0.14 * a, 0.10 - 0.16 * a + 0.30 * a * w), V(-0.5 * a, -1 + 0.7 * a, 0.1 + 0.5 * a), V(-0.2, 0.3, 1)); p.elbow = V(0.9, -0.3, -0.6); return p }),
            ("Don", 2.4, 0, 24, { t in      // both hands to the shoulders and the head, and down again
                var p = stand(t); let a = smooth(t, 0.05, 0.42) - smooth(t, 0.60, 0.95), m = sinf(a * .pi); both(&p, V(0.25 - 0.13 * a + 0.10 * m, 0.86 + 0.80 * a, 0.10 + 0.05 * a + 0.16 * m), V(-0.45 * a, -1 + 1.8 * a, 0.1), V(-0.2, 0.1, 1)); p.nod = 0.16 * a; p.elbow = V(0.9, -0.6, 0.05); return p }),
            ("Hands", 5, 0, 14, { t in var p = stand(t); p.nod = 0.05; both(&p, V(0.13, 1.02, 0.36), V(-0.25, 0.1, 1), V(0, 1, 0)); p.elbow = V(0.6, -0.9, -0.1); return p }),
            ("WalkRing", 0.9, 0.72, 20, { t in      // to the left, hand in hand
                var p = Pose(); let s: Float = 0.36; func leg(_ f: Float) -> (Float, Float) { let u = f - floorf(f); return u < 0.5 ? (s / 2 - s * u * 2, 0) : (-s / 2 + s * smooth(u, 0.5, 1), sinf((u - 0.5) * 2 * .pi)) }
                let l = leg(t), r = leg(t + 0.5); p.foot = [V(0.15 + l.0 * 0.9, 0.10 + 0.10 * l.1, -0.04), V(-0.15 + r.0 * 0.9, 0.10 + 0.10 * r.1, -0.04)]; p.pitch = [0.25 * l.1, 0.25 * r.1]; let b = abs(wave(t, 1)); p.hips = V(0.02 * wave(t), -0.055 + 0.035 * b, 0); p.roll = 0.035 * wave(t, 1, 0.2)
                both(&p, V(0.50, 1.06 + 0.05 * wave(t, 1), 0.06), V(0.8, -0.5, 0.1), V(0, 0.2, 1)); p.elbow = V(0.2, -1, -0.3); return p }),
            ("WalkRun", 0.6, 2.5, 24, { t in      // as fast as the legs will carry them
                var p = Pose(); func leg(_ f: Float) -> (z: Float, y: Float, pitch: Float) {
                    let u = f - floorf(f), on: Float = 0.32; if u < on { let k = u / on; return (0.30 - 0.80 * k, 0.085 + 0.10 * smooth(k, 0.6, 1), -0.12 * (1 - smooth(k, 0, 0.25)) + 0.75 * smooth(k, 0.6, 1)) }
                    let k = (u - on) / (1 - on), up = sinf(.pi * powf(k, 0.75)); return (-0.50 + 0.84 * smooth(k, 0.05, 0.92) - 0.04 * smooth(k, 0.92, 1), 0.185 + 0.30 * up - 0.10 * smooth(k, 0.6, 1), 0.75 + 0.55 * smooth(k, 0, 0.35) - 1.42 * smooth(k, 0.35, 0.95)) }
                let l = leg(t), r = leg(t + 0.5), s = wave(t, 1, 0.16); p.foot = [V(0.085, l.y, l.z), V(-0.085, r.y, r.z)]; p.pitch = [l.pitch, r.pitch]
                p.hips = V(0, -0.075 + 0.03 * wave(t, 2, 0.62), 0); p.tilt = 0.10; p.lean = 0.12; p.nod = -0.10; p.roll = 0.02 * wave(t, 1, 0.1)
                p.hand = [V(0.23 - 0.07 * max(0, -s), 1.06 - 0.13 * s, 0.10 - 0.26 * s), V(-0.23 + 0.07 * max(0, s), 1.06 + 0.13 * s, 0.10 + 0.26 * s)]; p.finger = [V(-0.15, 0.25 - 0.45 * s, 0.9), V(0.15, 0.25 + 0.45 * s, 0.9)]; p.thumb = [V(-0.3, 1, 0), V(0.3, 1, 0)]; p.elbow = V(0.35, -0.55, -1); return p }),
            dance,
            ("Drum", 0.8, 0, 16, { t in var p = stand(t); p.nod = 0.22 + 0.05 * abs(wave(t)); let l = max(0, wave(t)), r = max(0, -wave(t)); p.hips.y -= 0.02 * abs(wave(t)); p.hand = [V(0.13, 1.05 + 0.15 * l, 0.30), V(-0.13, 1.05 + 0.15 * r, 0.30)]; p.finger = [V(-0.2, -0.1 + 0.5 * l, 1), V(0.2, -0.1 + 0.5 * r, 1)]; p.thumb = [V(-1, 0, 0), V(1, 0, 0)]; p.elbow = V(0.45, -0.8, -0.6); p.prop = V(0, 1.02, 0.40); return p }),
            ("Pipe", 2.4, 0, 16, { t in var p = stand(t); p.nod = 0.06 + 0.05 * wave(t); p.roll = 0.03 * wave(t); let m = V(0, 1.535, 0.125); p.hand = [V(0.085, 1.36, 0.235), V(-0.085, 1.30, 0.30)]; p.finger = [V(-0.9, 0.25, 0.3), V(0.9, 0.25, 0.3)]; p.thumb = [V(-0.2, -0.5, -0.9), V(0.2, -0.5, -0.9)]; p.elbow = V(0.9, -0.6, 0.1); p.prop = m; return p }),
            ("Lute", 0.9, 0, 16, { t in var p = stand(t); p.nod = 0.16; p.roll = 0.025 * wave(t); p.hand = [V(0.44, 1.24, 0.24), V(-0.16, 1.06 + 0.045 * wave(t, 2), 0.29)]; p.finger = [V(-0.3, 0.75, 0.5), V(0.9, -0.3, 0.1)]; p.thumb = [V(-0.5, 0.5, -0.3), V(0, 0.9, 0.3)]; p.elbow = V(0.45, -1, -0.2); p.prop = V(-0.10, 1.07, 0.235); return p })
        ]
    }()

    /// The beaten on a battlefield: running with empty hands, hands in the air, going down, and on the knees with hands behind the head.
    private static let beaten: [(String, Float, Float, Int, (Float) -> Pose)] = {
        func up(_ t: Float) -> Pose { var p = Pose(); let w = sinf(t * 2 * .pi); p.hips = V(0.01 * w, -0.02, 0); p.nod = 0.16 + 0.03 * w; p.lean = 0.03; let y = 1.70 + 0.012 * sinf(t * 6 * .pi); p.hand = [V(0.33, y, 0.14), V(-0.33, y, 0.14)]; p.finger = [V(0.1, 1, 0.05), V(-0.1, 1, 0.05)]; p.thumb = [V(-1, 0.1, 0.1), V(1, 0.1, 0.1)]; p.elbow = V(0.95, -0.5, 0.05); return p }
        func down(_ t: Float) -> Pose { var p = Pose(); let w = sinf(t * 2 * .pi); p.hips = V(0, -0.615 + 0.004 * w, 0); p.foot = [V(0.10, 0.075, -0.07), V(-0.10, 0.075, -0.07)]; p.pitch = [2.25, 2.25]; p.lean = 0.08 + 0.012 * w; p.nod = 0.34 + 0.02 * w; p.hand = [V(0.155, 0.975, -0.015), V(-0.155, 0.975, -0.015)]; p.finger = [V(-0.85, 0.15, -0.5), V(0.85, 0.15, -0.5)]; p.thumb = [V(-0.2, -1, 0), V(0.2, -1, 0)]; p.elbow = V(1, 0.10, 0.25); return p }
        func mix(_ a: Pose, _ b: Pose, _ k: Float, _ late: Float) -> Pose { var p = a; func m(_ x: V, _ y: V, _ k: Float) -> V { x + (y - x) * k }; func f(_ x: Float, _ y: Float) -> Float { x + (y - x) * k }
            p.hips = m(a.hips, b.hips, k); p.lean = f(a.lean, b.lean) + 0.22 * sinf(k * .pi); p.nod = f(a.nod, b.nod); p.elbow = m(a.elbow, b.elbow, late); for i in 0..<2 { p.hand[i] = m(a.hand[i] + (b.hips - a.hips) * k * (1 - late), b.hand[i], late); p.finger[i] = m(a.finger[i], b.finger[i], late); p.thumb[i] = m(a.thumb[i], b.thumb[i], late); p.foot[i] = m(a.foot[i], b.foot[i], k); p.pitch[i] = f(a.pitch[i], b.pitch[i]) }; return p }
        func smooth(_ x: Float) -> Float { let x = min(1, max(0, x)); return x * x * (3 - 2 * x) }
        let run = rites.first { $0.0 == "WalkRun" }!
        return [("Flee", run.1, run.2, run.3, run.4), ("Yield", 2.6, 0, 20, up), ("YieldDown", 1.5, 0, 30, { t in mix(up(0), down(0), smooth(t / 0.72), smooth((t - 0.45) / 0.55)) }), ("YieldKneel", 4, 0, 14, down)]
    }()
    /// Gives a soldier these motions, with where head, chest and hips are, so that helmets and tunics stay on.
    func addYielding(_ url: URL) {
        struct W: Decodable { var rest: [Float] }
        guard bones == 80, let (parents, like) = Self.pattern, parents.count == bones, !tracks.isEmpty else { return }; let base = palette.length / (bones * 48); var J: [V] = []
        if let d = try? Data(contentsOf: url, options: .mappedIfSafe), d.count > 8 { let k = Int(d.subdata(in: 4..<8).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }); if d.count >= 8 + k, let w = try? JSONDecoder().decode(W.self, from: d.subdata(in: 8..<(8 + k))), w.rest.count == bones * 3 { J = (0..<bones).map { V(w.rest[$0 * 3], w.rest[$0 * 3 + 1], w.rest[$0 * 3 + 2]) } } }
        if J.isEmpty { J = findJoints(parents, like, frames: base) }; guard J[72].y > 0.2 else { return }
        let total = Self.beaten.reduce(0) { $0 + $1.3 }; guard let p = palette.device.makeBuffer(length: (base + total) * bones * 48, options: .storageModeShared) else { return }
        memcpy(p.contents(), palette.contents(), base * bones * 48); let rows = p.contents().bindMemory(to: SIMD4<Float>.self, capacity: (base + total) * bones * 3); var f = base; tracks += [SIMD4<Float>](repeating: .zero, count: max(0, (base + total - trackStart) * 15 - tracks.count))
        for (name, seconds, stride, n, pose) in Self.beaten {
            for i in 0..<n { let o = (f + i) * bones * 3; lay(pose(Float(i) / Float(n)), J, parents, rows + o)
                for (slot, b) in [(2, 5), (3, 3), (4, 0)] { for c in 0..<3 { let r = rows[o + b * 3 + c]; tracks[(f + i - trackStart) * 15 + slot * 3 + c] = SIMD4(r.x, r.y, r.z, simd_dot(r, SIMD4(J[b], 1))) } } }
            clips[name] = Clip(name: name, start: f, frames: n, seconds: seconds, stride: stride * J[0].y / 0.923, hit: nil); f += n
        }
        palette = p
    }

    /// A skeleton shared by all scans, for those (the children) whose own was not kept: parents, and resting joints of a grown-up.
    private static let pattern: ([Int], [V])? = {
        struct W: Decodable { var parents: [Int], rest: [Float] }; let dir = CityMaterials.root.appendingPathComponent("People")
        guard let n = all.first(where: { $0.hasPrefix("Male_Adult") }), let d = try? Data(contentsOf: dir.appendingPathComponent(n + ".wsw"), options: .mappedIfSafe), d.count > 8 else { return nil }
        let k = Int(d.subdata(in: 4..<8).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }); guard d.count >= 8 + k, let w = try? JSONDecoder().decode(W.self, from: d.subdata(in: 8..<(8 + k))), w.rest.count == w.parents.count * 3 else { return nil }
        return (w.parents, w.parents.indices.map { V(w.rest[$0 * 3], w.rest[$0 * 3 + 1], w.rest[$0 * 3 + 2]) })
    }()
    /// The joints of a scan at rest, found as the points on which neighbouring bones agree in every frame.
    private func findJoints(_ parents: [Int], _ like: [V], frames: Int) -> [V] {
        let r = palette.contents().assumingMemoryBound(to: SIMD4<Float>.self), k = height / 1.80, step = max(1, frames / 60)
        return parents.indices.map { b in
            let u = parents[b], guess = like[b] * k; if u < 0 { return guess }; var A = M3(diagonal: V(repeating: 0.02)), y = V.zero      // x = guess + d; every frame: (Rb − Ru)·x = tu − tb
            for f in stride(from: 0, to: frames, by: step) { let i = (f * bones + b) * 3, j = (f * bones + u) * 3; for c in 0..<3 { let v = r[i + c] - r[j + c], n = V(v.x, v.y, v.z), e = -v.w - simd_dot(n, guess); A += M3(columns: (n * n.x, n * n.y, n * n.z)); y += n * e } }
            return guess + A.inverse * y }
    }

    func addRites(frames base: Int, child: Bool) {
        guard bones == 80, let (parents, like) = Self.pattern, parents.count == bones else { return }; let J = child ? findJoints(parents, like, frames: base) : joints; guard J.count == bones, J[72].y > 0.2 else { return }
        let total = Self.rites.reduce(0) { $0 + $1.3 }; guard let p = palette.device.makeBuffer(length: (base + total) * bones * 48, options: .storageModeShared) else { return }
        memcpy(p.contents(), palette.contents(), base * bones * 48); let rows = p.contents().bindMemory(to: SIMD4<Float>.self, capacity: (base + total) * bones * 3); var f = base; if !child { held += [SIMD4<Float>](repeating: .zero, count: total * 4) }
        for (name, seconds, stride, n, pose) in Self.rites {
            for i in 0..<n { let q = pose(Float(i) / Float(n)); lay(q, J, parents, rows + (f + i) * bones * 3); if !child, let at = q.prop { let o = (f + i - workStart) * 4, k = J[0].y / 0.923; held[o] = SIMD4(at * k, 1); held[o + 1] = SIMD4(0, 0, 0, 1) } }
            clips[name] = Clip(name: name, start: f, frames: n, seconds: seconds, stride: stride * J[0].y / 0.923, hit: nil); f += n
        }
        palette = p
    }

    private func lay(_ p: Pose, _ J: [V], _ parents: [Int], _ out: UnsafeMutablePointer<SIMD4<Float>>) {
        let k = J[0].y / 0.923; var R = [M3](repeating: matrix_identity_float3x3, count: bones), at = J, done = [Bool](repeating: false, count: bones)
        func put(_ b: Int, _ r: M3, _ o: V? = nil) { R[b] = r; let u = parents[b]; at[b] = o ?? (u < 0 ? J[b] : at[u] + R[u] * (J[b] - J[u])); done[b] = true }
        let T = p.turns, hips = T.count == 5 ? T[0] : Self.ry(p.twist) * Self.rz(p.roll) * Self.rx(p.tilt), chest = T.count == 5 ? T[2] : Self.ry(p.twist) * Self.rz(p.roll * 0.3) * Self.rx(p.tilt + p.lean), mid = T.count == 5 ? T[1] : Self.ry(p.twist) * Self.rz(p.roll * 0.6) * Self.rx(p.tilt + p.lean * 0.5)
        put(0, hips, J[0] + p.hips * k); put(1, hips); put(2, mid); put(3, chest); put(4, T.count == 5 ? T[3] : chest * Self.rx(p.nod * 0.4)); put(5, T.count == 5 ? T[4] : chest * Self.rx(p.nod))
        /// Two bones that reach from a joint to `goal`, bent towards `pole`.
        func reach(_ a: Int, _ b: Int, _ c: Int, _ goal: V, _ pole: V) {
            let s = at[a], l1 = simd_distance(J[a], J[b]), l2 = simd_distance(J[b], J[c]); var v = goal - s; let d = min(simd_length(v), (l1 + l2) * 0.998); v = simd_normalize(v); var n = pole - v * simd_dot(pole, v); n = simd_normalize(n)
            let x = (l1 * l1 - l2 * l2 + d * d) / (2 * d), h = sqrtf(max(0, l1 * l1 - x * x)), m = s + v * x + n * h, e = s + v * d, rest = J[b] - (J[a] + J[c]) / 2, hinge = simd_length(rest) > 0.004 ? rest : pole
            R[a] = Self.axes(m - s, n) * Self.axes(J[b] - J[a], hinge).transpose; R[b] = Self.axes(e - m, n) * Self.axes(J[c] - J[b], hinge).transpose; at[b] = m; at[c] = e; done[b] = true
        }
        for (s, o) in [(Float(1), 0), (-1, 19)] {
            let i = s > 0 ? 0 : 1, c = 34 + o, up = 35 + o, fore = 36 + o, hand = 37 + o, rise = max(0, (p.hand[i].y - 1.35) * 0.5); R[c] = chest * Self.rz(s * rise); at[c] = at[4] + chest * (J[c] - J[4]); done[c] = true
            R[up] = R[c]; at[up] = at[c] + R[c] * (J[up] - J[c]); done[up] = true; reach(up, fore, hand, p.hand[i] * k, p.elbows.count == 2 ? p.elbows[i] : V(p.elbow.x * s, p.elbow.y, p.elbow.z))
            let mid = J[44 + o] - J[hand], th = J[40 + o] - J[hand]; R[hand] = Self.axes(p.finger[i], p.thumb[i]) * Self.axes(mid, th).transpose; done[hand] = true
            let g = s > 0 ? 72 : 76, sole = p.soles.count == 2 ? p.soles[i] : Self.rx(p.pitch[i]), ahead = p.soles.count == 2 ? sole * V(0, 0.2, 1) : V(s * 0.12, 0.05, 1); at[g] = at[1] + R[1] * (J[g] - J[1]); done[g] = true; reach(g, g + 1, g + 2, p.foot[i] * k, ahead); R[g + 2] = sole; done[g + 2] = true
        }
        for b in 0..<bones where !done[b] { put(b, R[max(0, parents[b])]) }
        for b in 0..<bones { let t = at[b] - R[b] * J[b], m = R[b]; for i in 0..<3 { out[b * 3 + i] = SIMD4(m[0][i], m[1][i], m[2][i], t[i]) } }
    }
}
