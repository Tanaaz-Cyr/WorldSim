import Foundation
import simd

/// One hunter's stretch of the hunting ground. A deer comes out of the open country to graze; the hunter watches it from
/// the edge, creeps up, throws a spear or looses an arrow, and runs after the deer, kneels by it and carries it back; or
/// misses, and sees it run off. Everything follows from the hunter's own hours at work.
/// Places are in metres from where the deer grazes: y ahead of the hunter (away from town), x to the hunter's right hand of `yaw`.
struct CityHunt {
    var at: SIMD2<Float>, yaw: Float, bow: Bool, open: Bool, seed: Float
    typealias P = SIMD2<Float>
    /// A stretch of the hunter's round: from `a` to `b`, turning from `y0` to `y1`, `from` seconds into the motion (running backwards if `back`).
    struct Beat { var start: Float; var span: Float; var a: P; var b: P; var y0: Float; var y1: Float; var act: CityAct; var from: Float = 0; var back: Bool = false; var walked: Float = 0 }
    struct Script { var beats: [Beat], hide: P, throwAt: Float, release: Float, impact: Float, bolt: Float, laid: Float, wary: (Float, Float), busy: Float, missed: P }
    struct Deer { var id: Int, pos: P, yaw: Float, graze: Float, walked: Float, gallop: Float = 0, roll: Float = 0, struck = false }

    /// How long one hunt lasts, in seconds, and where things happen.
    static let span: Float = 84, beside: Float = 0.74, loop: Float = 6
    /// From the grip (or the string) to the point.
    var tip: Float { bow ? 0.79 : 1.34 }
    func place(_ v: P) -> SIMD2<Float> { let c = cosf(yaw), s = sinf(yaw); return at + SIMD2(v.x * c + v.y * s, -v.x * s + v.y * c) * cityMetre }

    private static let scripts: [[Script]] = [false, true].map { bow in [false, true].map { make(bow: bow, hit: $0) } }
    private func hit(_ n: Int) -> Bool { CityGround.hash(Float(n % 997) * 0.731 + seed, 11) < 0.72 }
    func script(_ n: Int) -> Script { Self.scripts[bow ? 1 : 0][hit(n) ? 1 : 0] }
    private func round(_ clock: Float) -> (Int, Float) { let n = floorf(clock / Self.span); return (Int(n), clock - n * Self.span) }
    private static func way(_ a: P, _ b: P) -> Float { atan2f(b.x - a.x, b.y - a.y) }

    private static func make(bow: Bool, hit: Bool) -> Script {
        var b: [Beat] = [], t: Float = 0, at = P(0, bow ? -19.5 : -17), h: Float = 0, feet: Float = 0; let hide = at, stand = P(0, bow ? -14 : -9), arm: CityTool = bow ? .bow : .spear, sfx = bow ? "Bow" : ""
        func act(_ c: String, _ d: String, tool: CityTool?, load: CityTool?) -> CityAct { CityAct(clip: c, tool: tool, load: load, color: .one, doing: d) }
        func ready(_ c: String, _ d: String) -> CityAct { act(c + sfx, d, tool: bow ? .arrow : .spear, load: bow ? .bow : nil) }
        func stay(_ s: Float, _ a: CityAct, from: Float = 0, back: Bool = false) { b.append(Beat(start: t, span: s, a: at, b: at, y0: h, y1: h, act: a, from: from, back: back, walked: feet)); t += s }
        func turn(_ y: Float, _ a: CityAct, _ s: Float = 1.1) { var d = (y - h).truncatingRemainder(dividingBy: 2 * .pi); if d > .pi { d -= 2 * .pi }; if d < -.pi { d += 2 * .pi }; b.append(Beat(start: t, span: s, a: at, b: at, y0: h, y1: h + d, act: a, walked: feet)); h += d; t += s; feet += abs(d) * 0.22 }
        func go(_ q: P, _ v: Float, _ a: CityAct) { let L = simd_distance(at, q); b.append(Beat(start: t, span: L / v, a: at, b: q, y0: way(at, q), y1: way(at, q), act: a, walked: feet)); h = way(at, q); at = q; t += L / v; feet += L }
        stay(1, ready("Lurk", "watching a deer from the grass")); let half = (hide + stand) / 2
        go(half, 0.46, ready("WalkStalk", "stalking a deer")); let w0 = t; stay(2.6, ready("Lurk", "keeping still while the deer looks up")); let w1 = t; go(stand, 0.46, ready("WalkStalk", "stalking a deer")); stay(0.9, ready("Lurk", "stalking a deer"))
        let cast = t, loose = t + (bow ? 2.08 : 1.245), fly: Float = bow ? 0.36 : 0.52, strike = loose + fly, aim = bow ? "shooting at a deer" : "throwing a spear at a deer", clip = bow ? "Shoot" : "Hurl"
        stay(loose - cast, act(clip, aim, tool: bow ? .arrow : .spear, load: bow ? .bow : nil)); stay((bow ? 3.2 : 2.2) - (loose - cast), act(clip, aim, tool: nil, load: bow ? .bow : nil), from: loose - cast)
        var laid: Float = .infinity; let fallen = P(0, 2 * loop), missed = bow ? P(-0.9, 9) : P(-0.9, 4.5)
        if hit {
            go(fallen - P(0, beside), 3.7, act("WalkChase" + sfx, "running after the wounded deer", tool: nil, load: bow ? .bow : nil)); h = 0
            let draw: Float = 0.36 * 5.5; stay(draw, act("Dress", "kneeling by the fallen deer", tool: bow ? nil : .spear, load: bow ? .bow : nil)); stay(5.5 - draw, act("Dress", "kneeling by the fallen deer", tool: nil, load: arm), from: draw)
            stay(2.8, act("Hoist", "lifting a deer on to the shoulder", tool: .game, load: arm)); let home = P(1.9, hide.y + 0.4), carry = act("WalkGame", "carrying a deer", tool: .game, load: arm)
            turn(way(at, home), carry, 1.5); go(home, 1.32, carry); turn(.pi, carry, 0.5); stay(2.8, act("Hoist", "laying down the deer", tool: .game, load: arm), back: true); laid = t; turn(way(at, hide), ready("WalkStalk", "going back to watch"), 1.2); go(hide, 0.7, ready("WalkStalk", "going back to watch"))
        } else if bow {
            stay(2.6, act("LurkBow", "watching the deer get away", tool: nil, load: .bow)); turn(.pi, ready("WalkStalk", "going back to watch")); go(hide, 0.75, ready("WalkStalk", "going back to watch"))
        } else {
            stay(1.6, act("Look", "watching the deer get away", tool: nil, load: nil)); go(missed + P(0.16, -1.40), 1.35, act("Walk", "going to fetch the spear", tool: nil, load: nil)); h = 0; stay(2.0, act("Pluck", "pulling the spear out of the ground", tool: .spear, load: nil))
            let staff = act("WalkStaff", "going back to watch", tool: .spear, load: nil); turn(way(at, hide), staff); go(hide, 1.3, staff)
        }
        turn(0, ready("Lurk", "watching for game"), 1); let busy = t; stay(max(0.1, span - t), ready("Lurk", "watching for game"))
        return Script(beats: b, hide: hide, throwAt: cast, release: loose, impact: strike, bolt: hit ? strike : strike - 0.28, laid: laid, wary: (w0 + 0.3, w1 - 0.3), busy: busy, missed: missed)
    }

    /// The hunter at a moment: where, which way, doing what, how far into the motion and how far the feet have come.
    func now(_ clock: Float) -> (pos: P, yaw: Float, act: CityAct, time: Float, walked: Float) {
        let (n, t) = round(clock), s = script(n), q = s.beats.last { $0.start <= t } ?? s.beats[0], f = min(1, max(0, (t - q.start) / max(q.span, 0.01))), e = f * f * (3 - 2 * f), L = simd_distance(q.a, q.b)
        let once: Float? = ["Hurl": 2.2, "Shoot": 3.2, "Dress": 5.5, "Hoist": 2.8, "Pluck": 2.0][q.act.clip], x = q.from + t - q.start; var time = q.act.clip == "Look" ? t : clock
        if let T = once { time = min(T * 0.975, max(0, q.back ? T - x : x)) }      // played once, not round and round
        return (q.a + (q.b - q.a) * f, q.y0 + (q.y1 - q.y0) * e, q.act, time, q.walked + (L > 0 ? L * f : abs(q.y1 - q.y0) * 0.22 * f))
    }
    /// Waiting for the next deer: the time to go home.
    func resting(_ clock: Float) -> Bool { let (n, t) = round(clock); return t >= script(n).busy || t < 1 }
    /// The moment a day's hunting starts: the beginning of the next round.
    func fresh(_ clock: Float) -> Float { (floorf(clock / Self.span) + 1) * Self.span + 0.01 }
    /// Whether game lies at the edge of the clearing.
    func pile(_ clock: Float) -> Bool { let (n, t) = round(clock); return t >= script(n).laid || hit(n - 1) || hit(n - 2) }

    // ---- the deer ----
    private struct Path { var p: [P] = [], cum: [Float] = [0]; var length: Float { cum[cum.count - 1] }
        init(_ a: P, _ b: P, _ c: P, _ d: P) { for i in 0...40 { let t = Float(i) / 40, s = 1 - t, q = a * (s * s * s) + b * (3 * s * s * t) + c * (3 * s * t * t) + d * (t * t * t); if let l = p.last { cum.append(cum[cum.count - 1] + simd_distance(l, q)) }; p.append(q) } }
        func at(_ d: Float) -> (P, Float) { let i = min(p.count - 2, max(0, (cum.firstIndex { $0 > d } ?? cum.count) - 1)), f = (d - cum[i]) / max(cum[i + 1] - cum[i], 1e-4), v = p[i + 1] - p[i], w = i + 2 < p.count ? p[i + 2] - p[i + 1] : v, h = v + (w - v) * max(0, min(1, f)); return (p[i] + v * f, atan2f(h.x, h.y)) } }
    private static let coming = Path(P(-7, 27), P(-6, 13), P(-6, 0), P(0, 0)), short = Path(P(-7, 17), P(-7, 8), P(-5, 0), P(0, 0)), fleeing = Path(P(0, 0), P(9, 0), P(14, 12), P(7, 46))
    private static let stroll: Float = 1.05
    /// Every deer of this stretch: the one of this round, the next on its way, and the one laid down earlier.
    func deer(_ clock: Float) -> [Deer] {
        let (n, t) = round(clock); var out: [Deer] = []; if let d = game(n, t) { out.append(d) }; if let d = game(n + 1, t - Self.span) { out.append(d) }
        if pile(clock) { let s = script(n); out.append(Deer(id: (t >= s.laid ? n : hit(n - 1) ? n - 1 : n - 2), pos: P(1.9, s.hide.y + 0.4 - Self.beside), yaw: .pi / 2, graze: 0.5, walked: 0, roll: 1)) }; return out
    }
    private func game(_ n: Int, _ t: Float) -> Deer? {
        let s = script(n), way = open ? Self.coming : Self.short, here: Float = -2, set = here - way.length / Self.stroll; if t < set { return nil }; func ease(_ a: Float, _ b: Float, _ x: Float) -> Float { let u = min(1, max(0, (x - a) / (b - a))); return u * u * (3 - 2 * u) }
        if t < here { let d = (t - set) * Self.stroll, (p, y) = way.at(d); return Deer(id: n, pos: p, yaw: y, graze: 0.06, walked: max(0.001, d)) }
        if t < s.bolt {      // grazing, now and then a look round; head up at a sound, and again at the last moment
            let look = ease(s.wary.0, s.wary.0 + 0.25, t) * (1 - ease(s.wary.1, s.wary.1 + 0.8, t)), last = hit(n) ? 0 : ease(s.release - 0.1, s.release + 0.1, t); return Deer(id: n, pos: .zero, yaw: .pi / 2, graze: ease(here, here + 1.2, t) * (1 - max(look, last)) * (0.94 + 0.06 * sinf(t * 1.3)), walked: 0) }
        let x = t - s.bolt
        if hit(n) {      // off in a half circle, slower and slower, and down on its side
            let T: Float = 3.3, L = Float.pi * Self.loop, u = min(1, x / T), d = L * (u * 0.35 + 0.65 * u * u * (3 - 2 * u)), a = d / Self.loop, lift = s.beats.first { $0.act.clip == "Hoist" }!.start; if t >= lift { return nil }
            let fall = ease(T * 0.86, T * 0.86 + 0.75, x), pulled = s.beats.first { $0.act.clip == "Dress" }!.start + (bow ? 1.2 : 0); return Deer(id: n, pos: P(sinf(a), 1 - cosf(a)) * Self.loop, yaw: .pi / 2 - a, graze: -0.08 + 0.58 * fall, walked: d + 0.001, gallop: min(1, x * 4) * (1 - fall), roll: fall, struck: t < pulled)
        }
        let d = x < 0.5 ? 8 * x * x : 2 + 8 * (x - 0.5); if d > Self.fleeing.length { return nil }; let (p, y) = Self.fleeing.at(d); return Deer(id: n, pos: p, yaw: y, graze: -0.08, walked: d + 0.001, gallop: min(1, x * 4))
    }
    /// The spear or arrow in the air, or standing in the ground: how far on its way, from where to where (x, height, y), the way the shaft leans (away, up), and whether it has landed.
    func flight(_ clock: Float) -> (Float, SIMD3<Float>, SIMD3<Float>, SIMD2<Float>, Bool)? {
        let (n, t) = round(clock), s = script(n); if t < s.release { return nil }; let from = bow ? SIMD3<Float>(0.09, 1.47, -14 + 0.72) : SIMD3(-0.24, 1.75, -9 + 2.05), lean = bow ? SIMD2<Float>(-0.9, 0.42) : SIMD2(-0.78, 0.62)
        if hit(n) { return t < s.impact ? ((t - s.release) / (s.impact - s.release), from, SIMD3(0, 0.82, -0.05), lean, false) : nil }
        let to = SIMD3(s.missed.x, -0.06, s.missed.y), end = s.impact + (bow ? 0.25 : 0.24); if t < end { return ((t - s.release) / (end - s.release), from, to, lean, false) }
        let taken = s.beats.first { $0.act.clip == "Pluck" }?.start ?? s.busy; return t < taken ? (1, from, to, lean, true) : nil
    }
    func sounds(_ a: Float, _ b: Float) -> [(String, P, Float)] {
        let (n, t) = round(b), s = script(n), w = t - (b - a); var out: [(String, P, Float)] = []; func at(_ x: Float, _ k: String, _ p: P, _ g: Float) { if w < x, t >= x { out.append((k, p, g)) } }
        let stand = P(0, bow ? -14 : -9); at(s.release, bow ? "bow" : "whip", stand, bow ? 0.5 : 0.10); at(s.impact + (hit(n) ? 0 : 0.24), hit(n) ? "arrowhit" : "stab", hit(n) ? .zero : s.missed, 0.45); at(s.bolt + 0.15, "gallop", P(3, 3), 0.35); if hit(n) { at(s.bolt + 3.2, "bodyfall", P(0, 2 * Self.loop), 0.45); at(s.laid - 0.4, "bodyfall", P(1.9, s.hide.y), 0.20) }
        return out
    }
}
