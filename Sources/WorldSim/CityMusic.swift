import AVFoundation

// MARK: - Music of weddings, feasts and worship, made on the spot

/// Writes and plays tunes: every feast has its own, in the scale, rhythm and instruments of its age. Nothing is recorded; drums, pipes,
/// strings, organ and choir are all computed, a phrase at a time, in the background.
final class CityMusic {
    enum Kind: Int { case dance, chant, hymn, applause }
    /// One phrase of a tune. The next begins after `seconds`; the sound itself may ring on a little longer.
    struct Phrase { var sound: AVAudioPCMBuffer, seconds: Float }
    static let shared = CityMusic()
    private let lock = NSLock(), queue = DispatchQueue(label: "worldsim.sound.music", qos: .utility); private var ready: [UInt64: Phrase] = [:], asked: [UInt64] = []

    /// Phrase `n` of a tune, or nothing while it is still being written.
    func phrase(_ k: Kind, seed: UInt64, era: Int, _ n: Int) -> Phrase? {
        let form = [0, 0, 1, 1, 0, 2, 1, 3][n % 8], id = seed &* 31 &+ UInt64(k.rawValue * 8 + form) &+ UInt64(era) << 50; lock.lock(); defer { lock.unlock() }
        if let p = ready[id] { return p }; if asked.contains(id) { return nil }; asked.append(id)
        if asked.count > 24, let old = asked.first, ready[old] != nil { ready[old] = nil; asked.removeFirst() }
        queue.async { [self] in let p = Self.compose(k, seed: seed, era: era, form: form); lock.lock(); if let p { ready[id] = p }; lock.unlock() }; return nil
    }

    // MARK: Instruments

    private static let hz = Float(SoundEngine.rate)
    private struct Mix {
        var s: [Float], seed: UInt32 = 7; init(_ t: Float) { s = [Float](repeating: 0, count: Int(t * CityMusic.hz)) }
        mutating func noise() -> Float { seed = seed &* 1_664_525 &+ 1_013_904_223; return Float(Int32(bitPattern: seed)) / 2_147_483_648 }
        mutating func add(_ t: Float, _ n: Int, _ f: (Int) -> Float) { let a = Int(t * hz); for i in 0..<max(0, min(n, s.count - a)) { s[a + i] += f(i) } }
        /// A skin: `f` its pitch, `d` how long it rings, `snap` the slap of the hand.
        mutating func drum(_ t: Float, _ f: Float, _ d: Float, _ g: Float, snap: Float) { var ph: Float = 0, low: Float = 0; var c = self; add(t, Int(d * 5 * hz)) { i in let x = Float(i) / hz; ph += 2 * .pi * f * (1 + 0.7 * expf(-x * 38)) / hz; low += (c.noise() - low) * 0.35; return g * min(1, x * 900) * (sinf(ph) * expf(-x / d) + low * snap * expf(-x * 70)) }; seed = c.seed }
        mutating func hiss(_ t: Float, _ d: Float, _ g: Float) { var was: Float = 0, c = self; add(t, Int(d * 6 * hz)) { i in let v = c.noise(), h = v - was; was = v; return g * h * 0.5 * expf(-Float(i) / hz / d) }; seed = c.seed }
        /// Hands clapping once.
        mutating func clap(_ t: Float, _ g: Float, _ tone: Float) { var a: Float = 0, b: Float = 0, c = self; let w = 2 * sinf(.pi * tone / hz); add(t, Int(0.05 * hz)) { i in let v = c.noise(); a += w * b; b += w * (v - a - b * 0.7); return g * b * expf(-Float(i) / hz * 85) }; seed = c.seed }
        /// A wooden or bone pipe with breath in it.
        mutating func pipe(_ t: Float, _ f: Float, _ d: Float, _ g: Float, reed: Float) { var ph: Float = 0, low: Float = 0, c = self; add(t, Int((d + 0.05) * hz)) { i in let x = Float(i) / hz, e = min(1, x / 0.035) * min(1, max(0, d + 0.05 - x) / 0.06), v = 1 + 0.006 * sinf(x * 33) * min(1, x * 4); ph += 2 * .pi * f * v / hz; if ph > 2 * .pi { ph -= 2 * .pi }; low += (c.noise() - low) * 0.2; return g * e * (sinf(ph) + (0.22 + reed * 0.4) * sinf(2 * ph) + (0.08 + reed * 0.5) * sinf(3 * ph) + reed * 0.3 * sinf(5 * ph) + low * 0.20 * (1 + 2 * expf(-x * 40))) * 0.6 }; seed = c.seed }
        /// A plucked string. `drive` above 0: through an amplifier.
        mutating func string(_ t: Float, _ f: Float, _ d: Float, _ g: Float, soft: Float, drive: Float = 0) {
            let n = max(2, Int(hz / f - 0.5)); var l = [Float](repeating: 0, count: n), c = self, p: Float = 0; for i in 0..<n { p += (c.noise() - p) * (1 - soft); l[i] = p }; let mean = l.reduce(0, +) / Float(n); for i in 0..<n { l[i] -= mean }; seed = c.seed; let keep = powf(0.001, 1 / (f * max(0.3, d * 2.2))); var k = 0
            add(t, Int((d + 0.1) * hz)) { i in let a = l[k], b = l[(k + 1) % n]; l[k] = (a + b) * 0.5 * keep; k = (k + 1) % n; let x = Float(i) / hz, e = min(1, max(0, d + 0.1 - x) / 0.09); return g * e * (drive > 0 ? tanhf(a * (1 + drive * 6)) * 0.7 : a * 1.5) }
        }
        /// Several people singing one note on an open vowel: `f` in Hz.
        mutating func voices(_ t: Float, _ f: Float, _ d: Float, _ g: Float, _ many: Int, vowel: Int) {
            let forms: [(Float, Float, Float)] = vowel == 0 ? [(700, 110, 1), (1150, 120, 0.5), (2700, 200, 0.16)] : [(430, 90, 1), (820, 110, 0.45), (2600, 200, 0.10)], up: Float = f > 210 ? 1.13 : 1; var ph = [Float](repeating: 0, count: many), y = [SIMD2<Float>](repeating: .zero, count: 3), off = (0..<many).map { Float($0 * 37 % 11) / 11 }; for k in 0..<many { ph[k] = off[k] }
            let co = forms.map { q -> (Float, Float, Float) in let r = expf(-.pi * q.1 / hz); return (2 * r * cosf(2 * .pi * q.0 * up / hz), -r * r, (1 - r) * q.2) }; off = off.map { ($0 - 0.45) * 0.016 }
            add(t, Int((d + 0.25) * hz)) { i in let x = Float(i) / hz, e = min(1, x / 0.14) * min(1, max(0, d + 0.25 - x) / 0.25); var s: Float = 0
                for k in 0..<many { let df = f * (1 + off[k] + 0.006 * sinf(x * (30 + Float(k)) + Float(k))) / hz; ph[k] += df; if ph[k] >= 1 { ph[k] -= 1 }; s += powf(1 - ph[k], 3) - 0.25 }
                var o: Float = 0; for k in 0..<3 { let v = s * co[k].2 + co[k].0 * y[k].x + co[k].1 * y[k].y; y[k].y = y[k].x; y[k].x = v; o += v }; return g * e * o * 1.6 / sqrtf(Float(many)) }
        }
        mutating func organ(_ t: Float, _ f: Float, _ d: Float, _ g: Float) { let w = 2 * .pi * f / hz; add(t, Int((d + 0.12) * hz)) { i in let x = Float(i) / hz, e = min(1, x / 0.05) * min(1, max(0, d + 0.12 - x) / 0.12), p = Float(i) * w; return g * e * (sinf(p) + 0.6 * sinf(2 * p) + 0.3 * sinf(3.003 * p) + 0.28 * sinf(4 * p) + 0.12 * sinf(8 * p)) * 0.4 } }
        /// The walls and the square answering.
        mutating func room(_ wet: Float) { if wet <= 0 { return }; let dry = s; for (ms, fb) in [(Float(0.0297), Float(0.72)), (0.0371, 0.70), (0.0411, 0.68), (0.0537, 0.64)] { let n = Int(ms * hz); var l = [Float](repeating: 0, count: n), k = 0, p: Float = 0; for i in s.indices { let o = l[k]; p += (o - p) * 0.5; l[k] = dry[i] + p * fb; k = (k + 1) % n; s[i] += o * wet * 0.28 } } }
        func phrase(_ sec: Float, peak: Float = 0.7) -> Phrase? { guard let f = AVAudioFormat(standardFormatWithSampleRate: SoundEngine.rate, channels: 1), let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(s.count)) else { return nil }; b.frameLength = b.frameCapacity; let top = max(1e-4, s.reduce(0) { max($0, abs($1)) }), g = peak / top, n = s.count; for i in 0..<n { b.floatChannelData![0][i] = s[i] * g * min(1, Float(n - i) / 1600) }; return Phrase(sound: b, seconds: sec) }
    }

    // MARK: Writing

    private static func compose(_ k: Kind, seed: UInt64, era e: Int, form: Int) -> Phrase? {
        var base = SplitMix64(seed: seed ^ 0x7E_ED), r = SplitMix64(seed: seed ^ UInt64(form + 1) &* 0x9E37_79B9); func f(_ a: Float, _ b: Float, _ g: inout SplitMix64) -> Float { a + (b - a) * g.nextFloat() }
        if k == .applause { var m = Mix(5); let n = 14; for _ in 0..<n { var t = f(0, 0.5, &r); let p = f(0.20, 0.34, &r), tone = f(900, 2100, &r), g = f(0.3, 1, &r), stop = f(3, 4.9, &r); while t < stop { m.clap(t, g, tone); t += p * f(0.92, 1.08, &r) } }; m.room(0.3); return m.phrase(4.6, peak: 0.5) }
        let scales: [[Int]] = [[0, 3, 5, 7, 10], [0, 1, 4, 5, 7, 8, 10], [0, 2, 3, 5, 7, 9, 10], [0, 2, 4, 5, 7, 9, 10], [0, 2, 4, 5, 7, 9, 11]]
        let scale = scales[e == 0 ? 0 : e <= 2 ? [0, 1, 2][Int(base.next() % 3)] : e <= 8 ? [2, 3, 2, 4][Int(base.next() % 4)] : e == 9 ? 4 : [0, 4][Int(base.next() % 2)]], n = scale.count, root = f(185, 245, &base)
        func hz(_ d: Int) -> Float { let o = Int(floor(Double(d) / Double(n))); return root * powf(2, Float(o) + Float(scale[d - o * n]) / 12) }
        /// A line of steps that wanders and comes home.
        func line(_ count: Int, _ lo: Int, _ hi: Int, home: Bool) -> [Int] { var d = [0, 2, 4][Int(r.next() % 3)], o: [Int] = []; for i in 0..<count { o.append(d); let x = r.nextFloat(); d += x < 0.36 ? 1 : x < 0.70 ? -1 : x < 0.80 ? 2 : x < 0.90 ? -2 : 0; d = min(hi, max(lo, d)); if home, i >= count - 3 { d = d > 0 ? max(0, d - 1) : 0 } }; if home { o[count - 1] = 0 }; return o }
        switch k {
        case .dance where e >= 10:
            let bpm = f(104, 132, &base), q = 60 / bpm, bars = 8, T = q * 4 * Float(bars); var m = Mix(T + 1.5); let roads = [[0, 5, 3, 4], [0, 3, 4, 3], [5, 3, 0, 4], [0, 4, 5, 3]], road = roads[Int(base.next() % 4)], minor = scale.count == 5, deg = minor ? [0, 3, 5, 7, 8, 10, 10] : [0, 2, 4, 5, 7, 9, 11], low = root / 4; func semi(_ s: Int) -> Float { powf(2, Float(s) / 12) }
            let tune = line(32, -2, 7, home: form != 1), beat = (0..<32).map { _ in r.nextFloat() }
            for b in 0..<bars { let t = Float(b) * 4 * q, c = deg[road[(b + (form == 2 ? 2 : 0)) % 4]], third = minor && c == 0 ? 3 : 4
                for i in 0..<4 { let u = t + Float(i) * q; if i % 2 == 0 { m.drum(u, 52, 0.11, 1.0, snap: 0.5) } else { m.drum(u, 185, 0.05, 0.45, snap: 0.6); m.hiss(u, 0.055, 0.8) }; m.hiss(u, 0.016, 0.30); m.hiss(u + q / 2, 0.022, 0.38) }; if b % 2 == 1 { m.drum(t + 3.5 * q, 52, 0.11, 0.8, snap: 0.5) }
                for i in 0..<8 { m.string(t + Float(i) * q / 2, low * semi(c + (i == 7 ? 7 : 0)), q * 0.46, 0.55, soft: 0.85) }
                for (i, h) in [Float(0), 1.5, 2.5, 3].enumerated() { for s in [0, third, 7, 12] { m.string(t + h * q + Float(s) * 0.0011, root / 2 * semi(c + s), q * (i == 3 ? 0.9 : 0.5), e >= 11 ? 0.15 : 0.20, soft: 0.45, drive: e >= 11 ? 0.5 : 0) } }
                if form != 3 { for i in 0..<4 where beat[b * 4 + i] < 0.82 { let d = tune[b * 4 + i], u = t + Float(i) * q + (beat[b * 4 + i] < 0.3 ? q / 2 : 0); if e >= 12 { m.pipe(u, hz(d), q * 0.9, 0.20, reed: 0.9) } else { m.string(u, hz(d) * 2, q * 1.4, 0.34, soft: 0.25, drive: e >= 11 ? 1 : 0) } } } }
            m.room(0.35); return m.phrase(T)
        case .dance:
            // Six eighths, or a walking two, as the tune likes it.
            let six = base.nextFloat() < 0.6, step = f(0.165, 0.205, &base) * (e == 0 ? 1.1 : 1), per = six ? 6 : 8, bars = 8, T = step * Float(per * bars); var m = Mix(T + 1.2); let pulse = six ? [1, 0, 0.25, 0.7, 0, 0.35] as [Float] : [1, 0, 0.3, 0.3, 0.75, 0, 0.45, 0]
            let tune = line(per / 2 * bars, e == 0 ? -1 : -3, e == 0 ? 5 : 8, home: form != 1); var i = 0
            for b in 0..<bars { let t = Float(b * per) * step
                for (j, p) in pulse.enumerated() where p > 0 { let u = t + Float(j) * step + f(-0.006, 0.006, &r); if p >= 0.7 { m.drum(max(0, u), e < 2 ? 78 : 92, 0.15, p * 0.9, snap: 0.3) } else if b % 4 == 3 || p > 0.3 || f(0, 1, &r) < 0.6 { m.drum(max(0, u), 230, 0.045, p * 0.8, snap: 1.2) } }
                if e < 2, b % 2 == 1 { for j in [0, per / 2] { m.clap(t + Float(j) * step, 0.8, 1300) } }
                let rest = form == 3 && b < 4; var j = 0; while j < per { let long = six ? (f(0, 1, &r) < 0.45 ? 3 : 2) : (f(0, 1, &r) < 0.3 ? 4 : 2), len = min(long, per - j), d = tune[min(tune.count - 1, i)]; i += 1; if !rest { let u = t + Float(j) * step; m.pipe(u, hz(d) * 2, Float(len) * step * 0.92, 0.42, reed: e >= 1 && e <= 6 ? 0.45 : 0.05); if e >= 2 { m.string(u, hz(d), 0.8, 0.42, soft: 0.35) } }; j += len }
                if e >= 2 { for j in stride(from: 0, to: per, by: six ? 3 : 4) { m.string(t + Float(j) * step, root / 2 * (j == 0 || b % 4 != 2 ? 1 : 1.5), 1.1, 0.55, soft: 0.6); m.string(t + Float(j) * step + 0.02, root * 1.5 / 2, 0.9, 0.34, soft: 0.5) } }
                if e >= 3, e <= 7 { m.pipe(t, root / 2, step * Float(per), 0.10, reed: 0.9) } }
            m.room(0.25); return m.phrase(T)
        case .chant:
            // One voice calls, everybody answers, over a slow drum.
            let q = f(0.62, 0.78, &base), T = q * 16; var m = Mix(T + 1.5); let call = line(6, -2, 4, home: false), all = line(6, -2, 3, home: true); let men = root / 2
            for i in 0..<16 { if i % 2 == 0 { m.drum(Float(i) * q, 70, 0.20, i % 8 == 0 ? 0.55 : 0.34, snap: 0.2) } }
            func sing(_ l: [Int], _ t0: Float, _ crowd: Bool) { let len: [Float] = [1, 1, 1, 1, 1, 2.4]; var t = t0; for (i, d) in l.enumerated() { let u = q * len[i]; m.voices(t, hz(d) * men / root, u * 0.92, crowd ? 0.75 : 0.55, crowd ? 7 : 1, vowel: i % 3 == 1 ? 1 : 0); if crowd { m.voices(t + 0.02, hz(d), u * 0.9, 0.45, 5, vowel: i % 3 == 1 ? 1 : 0) }; t += u } }
            sing(call, 0, false); sing(all, q * 8, true); m.room(0.5); return m.phrase(T)
        default:
            // A hymn: plainsong in the early ages, later in four parts with an organ.
            let q = f(0.74, 0.90, &base), parts = e >= 6, T = q * 16; var m = Mix(T + 2.5); let l = line(14, 0, n, home: form != 1); var t: Float = 0
            for (i, d) in l.enumerated() { let u = q * (i == 6 || i == 13 ? 2 : 1), v = i % 4 == 2 ? 1 : 0; m.voices(t, hz(d) / 2, u * 0.95, 0.6, 6, vowel: v); m.voices(t + 0.02, hz(d), u * 0.95, 0.5, 6, vowel: v)
                if parts { m.voices(t, hz(d - 2), u * 0.95, 0.30, 4, vowel: v); m.voices(t, hz(d - 4) / 2, u * 0.95, 0.35, 4, vowel: v) }; if e >= 5 { for (s, g) in [(0, Float(0.16)), (-2, 0.10), (-4, 0.10)] { m.organ(t, hz(d + s), u * 0.96, g) }; m.organ(t, hz(min(0, d - 4)) / 4, u * 0.96, 0.22) }; t += u }
            m.room(0.9); return m.phrase(T)
        }
    }
}
