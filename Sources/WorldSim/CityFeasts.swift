import Foundation
import simd

/// What brings people together in a town: worship, weddings and feasts, and what everyone does there minute by minute.
///
/// The calendar of a town follows from its seed and the day alone, so the city window can announce what the streets will show.
struct CityFeast {
    enum Kind: Int { case worship, wedding, party, sermon }
    /// Someone's part in it; guests and children are numbered.
    enum Part: Equatable { case priest, bride, groom, music(Int), guest(Int), kid(Int) }

    var kind: Kind, faith: CityWorship?, era: Int, seed: UInt64
    /// Hour at which it begins, and how many seconds it lasts.
    var hour: Float, span: Float
    /// What it is called, and where it is held.
    var title: String, place: String
    /// Lit by a fire or by lamps, danced round a pole.
    var evening = false, pole = false
    /// Share of those who could come.
    var draw: Float = 0.3
    /// Who preaches.
    var speaker = "", lady = false, speakerKey: UInt64? = nil

    /// What is spoken about when it is not a religion, and how the one guest this is asked for takes it: 0 believes … 1 does not.
    var topic = "", mood: Float?

    /// Dev tool: this kind of feast every day.
    static var always: String?, clock: Float?

    // MARK: The calendar

    static func calendar(day: Double, worship: [CityWorship], population pop: Double, era e: Int, sun: CityHours.Sun, seed: UInt64, preacher: CityPreacher? = nil, herald: CityPreacher? = nil) -> [CityFeast] {
        let d = Int(floor(day)), year = ((d % 365) + 365) % 365; var r = SplitMix64(seed: seed ^ UInt64(bitPattern: Int64(d)) &* 0x9E37_79B9_7F4A_7C15 ^ 0xFEA5); guard pop >= 15 else { return [] }; var out: [CityFeast] = []
        func has(_ t: FaithTeaching) -> Bool { worship.contains { $0.teachings.contains(t) } }
        for (i, w) in worship.enumerated() where day > w.begun {
            let k = ((d + i * 3) % 420 + 420) % 420, at = "the " + w.place(era: e), low = w.name, keep = w.teachings.contains(.holyDay); var q = CityFeast(kind: .worship, faith: w, era: e, seed: r.next(), hour: 10, span: 2700, title: "", place: at); q.draw = Float(0.14 + 0.28 * w.share)
            switch w.form {
            case .spirits: if k % 5 == 0 || w.teachings.contains(.dailyPrayer) { q.hour = k % 10 == 0 ? sun.set - 1.6 : sun.rise + 0.7; q.title = "Gathering of the \(low)"; out.append(q) }
            case .idols: if k % 4 == 0 || w.teachings.contains(.dailyPrayer) { q.hour = 15.5; q.title = "Offerings to the idols"; out.append(q) }
            case .gods: if k % 4 == 1 || w.teachings.contains(.dailyPrayer) { q.hour = 11; q.title = "Sacrifice to the gods"; out.append(q) }
            case .one:
                if k % 7 == 0 { q.hour = w.house == .mosque ? 12.5 : 10; q.span = 3000; q.draw *= keep ? 1.7 : 1.2; q.title = keep ? "Holy day of \(low)" : "Service of \(low)"; out.append(q) }
                else if w.house == .mosque || w.teachings.contains(.dailyPrayer) { q.hour = w.house == .mosque ? 12.5 : min(17.5, sun.set - 1); q.span = 1200; q.draw *= 0.6; q.title = "Prayers of \(low)"; out.append(q) }
            }
        }
        // Bigger places have weddings nearly every day; a hamlet has a few a year.
        let sacred = has(.weddings), chance = min(0.75, 0.045 * pow(pop / 30, 0.42)) * (sacred ? 1.3 : 1)
        if Double(r.nextFloat()) < chance {
            var x = Double(r.nextFloat()) * max(0.01, worship.reduce(0) { $0 + $1.share }); let w = worship.first { x -= $0.share; return x <= 0 } ?? worship.first; var q = CityFeast(kind: .wedding, faith: w, era: e, seed: r.next(), hour: 15, span: 5400, title: "A wedding", place: w.map { "the " + $0.place(era: e) } ?? "the square"); q.draw = sacred ? 0.34 : 0.22; out.append(q)
        }
        let more = has(.feasts), feast: String?; switch year { case 264...266: feast = "Harvest festival"; case 354...356: feast = "Midwinter feast"; case 79...80: feast = "Spring festival"; case 171...173: feast = "Midsummer festival"; case 120 where more, 226 where more, 304 where more: feast = "Feast of the \(worship.first?.name ?? "town")"; default: feast = nil }
        let week = ((d % 7) + 7) % 7 == 5, lucky = r.nextFloat() < (e >= 9 ? (week ? 0.75 : 0.06) : (week ? 0.30 : 0.07)) * (more ? 1.6 : 1)
        if feast != nil || lucky {
            var q = CityFeast(kind: .party, faith: nil, era: e, seed: r.next(), hour: feast != nil && year != 355 ? max(13, sun.set - 4.5) : max(16, sun.set - 1.2), span: feast != nil ? 9000 : 7200, title: feast ?? (e >= 10 ? "An open-air concert" : e >= 6 ? "Dancing in the square" : "Dancing round the fire"), place: pop >= 500 ? "the square" : "the middle of the village"); q.evening = q.hour > sun.set - 2.2; q.pole = e >= 3 && e <= 9 && (feast == "Spring festival" || feast == "Midsummer festival"); q.draw = feast != nil ? 0.5 : 0.3; out.append(q)
        }
        // A saint speaks to whoever will listen, in the morning and, unless there is a feast, again before the evening.
        // Whoever God sent to preach shares the day with the saint.
        if let one = preacher ?? herald { for (k, h) in [Float(9.25), 16.75].enumerated() where k == 0 || !out.contains(where: { $0.kind != .worship }) { let p = k == 0 ? one : herald ?? one; var q = CityFeast(kind: .sermon, faith: p.worship, era: e, seed: seed ^ UInt64(bitPattern: Int64(d * 2 + k)) &* 0xA24B_AED4_963E_E407, hour: h, span: 3300, title: "\(p.name) preaches", place: pop >= 500 ? "the square" : "the middle of the village"); q.speaker = p.name; q.lady = p.female; q.speakerKey = p.key; q.draw = Float(0.16 + 0.34 * p.worship.share); out.append(q) } }
        return out.sorted { $0.hour < $1.hour }
    }

    // MARK: The ground it is held on, in metres (+z is where people come from)

    struct Ground {
        var pos: SIMD2<Float>, yaw: Float
        /// Half width, and the depth people stand in: from, to.
        var half: Float, from: Float, to: Float
        /// What they look at, the door, and where they come in.
        var focus: SIMD2<Float>, door: SIMD2<Float>?, gate: SIMD2<Float>
        /// Whether they stand in straight rows on mats.
        var rows = false
        func at(_ p: SIMD2<Float>) -> SIMD2<Float> { let c = cosf(yaw), s = sinf(yaw); return pos + SIMD2(p.x * c + p.y * s, -p.x * s + p.y * c) * cityMetre }
        var middle: SIMD2<Float> { SIMD2(0, (from + to) / 2) }
        var ring: Float { max(1.5, min(half - 0.4, (to - from) / 2 - 0.2)) }
        var across: Int { max(3, Int(half * 2 / 0.95)) }
        func room(_ lead: Float) -> Int { across * max(1, Int((to - from - lead) / 1.25) + 1) }
        func slot(_ k: Int, _ lead: Float, _ seed: UInt64) -> SIMD2<Float> { let r = k / across, i = k % across, side: Float = i % 2 == 0 ? 1 : -1, x = (Float((i + 1) / 2) * side + (rows || r % 2 == 0 ? 0 : 0.5)) * 0.95; if rows { return SIMD2(x, from + lead + Float(r) * 1.35) }; let j = CityGround.hash(Float(k) * 1.7, Float(seed % 911)) - 0.5; return SIMD2(x + j * 0.25, from + lead + Float(r) * 1.25 + x * x * 0.018 + j * 0.3) }
    }
    static func ground(_ s: CityWorkplan.Shrine, rows: Bool) -> Ground { let c = s.shape.court, far = max(c.z, c.y + (rows ? 0.6 : 2)); return Ground(pos: s.pos, yaw: s.yaw, half: max(2, c.x), from: c.y, to: far, focus: s.shape.focus, door: s.shape.indoor ? s.shape.door : nil, gate: SIMD2(0, far + 1.2), rows: rows) }
    static func ground(square s: (pos: SIMD2<Float>, radius: Float, yaw: Float)) -> Ground { let R = min(s.radius, 13) - 0.6; return Ground(pos: s.pos, yaw: s.yaw, half: R, from: -R, to: R, focus: .zero, door: nil, gate: SIMD2(0, R + 0.8)) }

    // MARK: Who does what, and when

    /// From `from` seconds after the beginning someone is at a place, or goes round in a ring, doing something.
    struct Scene { var from: Float, at: SIMD2<Float>, yaw: Float = 0, clip: String, doing: String, tool: CityTool? = nil, inside = false, lift: Float = 0
        /// Radius, angle at the start and metres a second of a ring round `at`.
        var ring: SIMD3<Float>? = nil }

    var outdoors: Bool { kind != .worship || !(faith?.form == .one && faith?.house != .mosque) }
    var musicians: Int { kind == .sermon ? 0 : kind == .worship ? (faith?.teachings.contains(.dance) == true || faith?.form == .spirits ? 1 : 0) : era >= 10 ? 4 : 3 }
    /// How many guests there is room for.
    func room(_ g: Ground) -> Int { switch kind { case .worship: return min(44, g.room(0.6)); case .wedding: return min(34, max(8, g.room(2.2))); case .party: return 60; case .sermon: return 46 } }

    func scenes(_ p: Part, _ g: Ground, guests n: Int) -> [Scene] {
        func face(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float { atan2f(b.x - a.x, b.y - a.y) }
        func h(_ k: Int, _ s: Float) -> Float { CityGround.hash(Float(k) * 2.31 + s, Float(seed % 977) * 0.13) }
        let L = span, one = faith?.form == .one, church = one && faith?.house != .mosque, old = era <= 5
        /// Everyone who has a place in the dance: ring, angle.
        func ring(_ k: Int, _ r: Float, of m: Int, _ t: Float, _ c: SIMD2<Float>, _ doing: String) -> Scene { Scene(from: t, at: c, clip: "WalkRing", doing: doing, ring: SIMD3(r, Float(k) / Float(max(1, m)) * 2 * .pi, 0.80)) }
        let c = g.middle, r0 = min(g.ring, kind == .party ? 3.6 : 4.2), m0 = max(5, Int(2 * .pi * r0 / 1.0))
        func player(_ i: Int, _ at: SIMD2<Float>, _ to: SIMD2<Float>, _ t: Float, lift: Float = 0) -> Scene { let w = (["Drum", "Pipe", "Lute", "Drum"] as [String])[old ? (era < 2 ? [0, 1, 0, 1] : [0, 1, 2, 1])[i % 4] : [2, 0, 1, 2][i % 4]]; return Scene(from: t, at: at, yaw: face(at, to), clip: w, doing: w == "Drum" ? "drumming for the dance" : w == "Pipe" ? "playing the pipe" : "playing the \(era >= 9 ? "guitar" : "lute")", tool: w == "Drum" ? .drum : w == "Pipe" ? .pipe : .lute, lift: lift) }
        switch kind {
        case .worship:
            let f = faith!, dance = f.teachings.contains(.dance) || f.form == .spirits, end = dance ? L * 0.55 : L
            if case .music(let i) = p { let a = SIMD2(-g.half + 0.3 + Float(i), g.from + 0.4); return [Scene(from: -3600, at: a, yaw: face(a, c), clip: "Idle", doing: "waiting to play"), player(0, a, c, 60)] }
            if p == .priest {
                if let d = g.door { let a = d + SIMD2(0.9, 1.0); return [Scene(from: -3600, at: a, yaw: 0, clip: "Bless", doing: "welcoming people at the door")] + (church ? [Scene(from: 0, at: d, clip: "Idle", doing: "leading the service", inside: true), Scene(from: L * 0.88, at: a, yaw: 0, clip: "Bless", doing: "blessing people as they leave")] : [Scene(from: 0, at: a, yaw: .pi, clip: "Hail", doing: "calling on the gods"), Scene(from: L * 0.5, at: a, yaw: 0, clip: "Bless", doing: "blessing the people")]) }
                if g.rows { let a = SIMD2(0, g.from - 0.9); return [Scene(from: -3600, at: a, yaw: 0, clip: "Idle", doing: "waiting for people to gather"), Scene(from: 0, at: a, yaw: .pi, clip: "Pray", doing: "leading the prayer"), Scene(from: L * 0.12, at: a, yaw: .pi, clip: "Bow", doing: "leading the prayer"), Scene(from: L * 0.9, at: a, yaw: 0, clip: "Bless", doing: "blessing the people")] }
                let a = SIMD2(0.0, max(g.focus.y + 1.15, g.from - 0.9)); return [Scene(from: -3600, at: a, yaw: .pi, clip: "Idle", doing: "preparing the altar"), Scene(from: 0, at: a, yaw: .pi, clip: "Hail", doing: f.form == .spirits ? "calling the spirits" : f.form == .idols ? "feeding the idol" : "calling on the gods"), Scene(from: L * 0.25, at: a, yaw: 0, clip: "Bless", doing: "blessing the people"), Scene(from: L * 0.45, at: a, yaw: .pi, clip: "Hail", doing: "praying at the altar")]
            }
            var k = 0; if case .guest(let i) = p { k = i } else if case .kid(let i) = p { k = n + i }; let a = g.slot(k, 0.6, seed), y = g.rows ? Float.pi : face(a, g.focus), wait = Scene(from: -3600, at: a, yaw: y + (h(k, 3) - 0.5) * 1.6, clip: h(k, 1) < 0.5 ? "Talk" : "Look", doing: "waiting for the \(one ? "prayers" : "rites") to begin")
            func s(_ t: Float, _ clip: String, _ d: String) -> Scene { Scene(from: t, at: a, yaw: y, clip: clip, doing: d) }
            if let d = g.door, church || f.form == .gods {      // most go in; when the house is full the rest pray outside
                if k % 3 != 0 || !church && k % 2 == 1 { let out = Float(k % 24) * 5; return [wait, Scene(from: -40 + Float(k % 30) * 4, at: d, clip: "Idle", doing: church ? "at the service" : "before the gods", inside: true), Scene(from: L * 0.88 + out, at: a, yaw: wait.yaw, clip: "Talk", doing: "talking after the service")] }
                return [wait, s(0, "Pray", "praying outside the full house"), s(L * 0.4, h(k, 5) < 0.5 ? "Kneel" : "Pray", "praying outside the full house"), Scene(from: L * 0.88, at: a, yaw: wait.yaw, clip: "Talk", doing: "talking after the service")]
            }
            if g.rows { return [wait, s(0, "Pray", "praying"), s(L * 0.12, "Bow", "bowing in prayer"), s(L * 0.9, "Kneel", "praying silently")] }
            var o: [Scene]; switch f.form {
            case .spirits: o = [wait, s(0, "Hail", "greeting the spirits"), s(end * 0.35, "Pray", "listening to the wind in the leaves"), s(end * 0.65, "Hail", "greeting the spirits")]
            case .idols: o = [wait, s(0, "Pray", "asking the idol for help"), s(end * 0.25, "Bow", "bowing to the idol"), s(end * 0.75, "Pray", "asking the idol for help")]
            default: o = [wait, s(0, "Hail", "calling on the gods"), s(end * 0.3, "Kneel", "kneeling before the gods"), s(end * 0.7, "Hail", "calling on the gods")] }
            if dance { o.append(k < m0 ? ring(k, r0, of: min(n, m0), end, c, "dancing for \(f.form == .spirits ? "the spirits" : "the gods")") : s(end, "Clap", "clapping to the dance")) }
            return o
        case .wedding:
            let z = g.from + 0.5, cut = L * 0.30, joy = L * 0.36
            switch p {
            case .priest: let a = SIMD2(0, z - 1.15); return [Scene(from: -3600, at: a, yaw: 0, clip: "Idle", doing: "waiting for the couple"), Scene(from: 0, at: a, yaw: 0, clip: "Bless", doing: "marrying the couple"), Scene(from: joy, at: SIMD2(-g.half + 0.6, z), yaw: face(SIMD2(-g.half + 0.6, z), c), clip: "Clap", doing: "clapping for the couple")]
            case .bride, .groom: let b = p == .bride, s: Float = b ? 1 : -1, a = SIMD2(s * 0.36, z), q = c + SIMD2(s * 0.36, 0), who = b ? "the bride" : "the groom"
                return [Scene(from: -3600, at: a, yaw: .pi, clip: "Idle", doing: "\(who), waiting to be married"), Scene(from: 0, at: a, yaw: .pi, clip: "Pray", doing: "\(who), before the priest"), Scene(from: L * 0.12, at: a, yaw: -s * .pi / 2, clip: "Hands", doing: "\(who), giving their word"), Scene(from: cut, at: a, yaw: 0, clip: "Hooray", doing: "\(who), just married"), Scene(from: joy, at: q, yaw: -s * .pi / 2, clip: "Hands", doing: "\(who), dancing the first dance"), Scene(from: L * 0.5, at: q, yaw: -s * .pi / 2, clip: "Jig", doing: "\(who), dancing")]
            case .music(let i): let a = SIMD2(g.half - 0.2 - Float(i) * 0.95, g.from + 0.1); return [Scene(from: -3600, at: a, yaw: face(a, c), clip: "Look", doing: "waiting to play at the wedding"), player(i, a, c, cut)]
            case .guest(let k), .kid(let k): let kid = { if case .kid = p { return true }; return false }(), i = kid ? n + k : k, a = g.slot(i, 2.2, seed), y = face(a, SIMD2(0, z)), m = min(n, m0)
                var o = [Scene(from: -3600, at: a, yaw: y + (h(i, 3) - 0.5) * 1.4, clip: h(i, 1) < 0.6 ? "Talk" : "Look", doing: "waiting for the bride"), Scene(from: 0, at: a, yaw: y, clip: h(i, 2) < 0.4 ? "Pray" : "Idle", doing: "a guest at the wedding"), Scene(from: cut, at: a, yaw: y, clip: h(i, 4) < 0.55 ? "Hooray" : "Clap", doing: "cheering the couple")]
                o.append(!kid && k < m ? ring(k, r0, of: m, joy, c, "dancing at the wedding") : Scene(from: joy, at: a, yaw: face(a, c), clip: h(i, 6) < 0.55 ? "Clap" : "Talk", doing: "celebrating the wedding")); return o
            }
        case .sermon:
            let a = SIMD2<Float>(0, -g.half * 0.45), form = faith?.form, about = topic.isEmpty ? faith?.name ?? "God" : topic; func say(_ t: Float, _ c: String, _ d: String, _ y: Float = 0) -> Scene { Scene(from: t, at: a, yaw: y, clip: c, doing: d) }
            if p == .priest { var o = [say(-3600, "Idle", "waiting for people to come and listen")]; for k in 0..<12 { let i = k % 4; o.append(say(L * 0.9 * Float(k) / 12, ["Talk", "Bless", "Talk", "Hail"][i], ["telling people about \(about)", topic.isEmpty ? "calling people to \(about)" : "asking everyone to think about \(about)", "answering questions about \(about)", form == nil && about != "God" ? "speaking so that all can hear" : form == .one || form == nil ? "praying aloud" : "calling on \(form == .spirits ? "the spirits" : "the gods")"][i], h(k, 9) * 0.9 - 0.45)) }; o.append(say(L * 0.9, "Bless", "blessing those who believe")); return o }
            var k = 0; if case .guest(let i) = p { k = i } else if case .kid(let i) = p { k = n + i }; var row = 0, left = k, seats = 5; while left >= seats { left -= seats; row += 1; seats = 5 + row * 2 }
            let R = 2.3 + Float(row) * 1.15, turn = (Float(left) - Float(seats - 1) / 2) * 1.05 / R, at = a + SIMD2(sinf(turn), cosf(turn)) * (R + (h(k, 2) - 0.5) * 0.4), y = face(at, a), x = mood ?? h(k, 11), ready = 0.22 + 0.6 * Float(faith?.share ?? 0.2)
            func s(_ t: Float, _ c: String, _ d: String, _ q: Float = 0) -> Scene { Scene(from: t, at: at, yaw: y + q, clip: c, doing: d) }; let who = speaker, wait = s(-3600, h(k, 1) < 0.5 ? "Talk" : "Look", "waiting to hear \(who)", (h(k, 3) - 0.5) * 1.4)
            if x < ready { return [wait, s(0, "Idle", "listening to \(who)"), s(L * 0.35, h(k, 4) < 0.5 ? "Pray" : "Kneel", "praying with \(who)"), s(L * 0.9, "Hail", "thanking \(who)")] }
            if x < ready + 0.45 { return [wait, s(0, "Look", "listening to \(who)"), s(L * 0.5, h(k, 4) < 0.5 ? "Talk" : "Idle", "wondering what to believe"), s(L * 0.75, "Look", "listening to \(who)")] }
            return [wait, s(0, "Look", "listening, but not convinced"), s(L * 0.3, "Talk", "arguing with what \(who) says", (h(k, 6) - 0.5) * 0.9)]
        case .party:
            let stage = era >= 10 && !pole, top = SIMD2<Float>(0, -g.half + 1.9), what = title.lowercased()
            if case .music(let i) = p { let a = stage ? top + SIMD2((Float(i) - 1.5) * 1.35, i % 2 == 0 ? 0.3 : -0.3) : SIMD2(-g.half + 1.0, (Float(i) - 1) * 1.1); return [Scene(from: -3600, at: a, yaw: stage ? 0 : face(a, .zero), clip: "Look", doing: "tuning up", lift: stage ? 0.62 : 0), player(i, a, stage ? a + SIMD2(0, 1) : .zero, 0, lift: stage ? 0.62 : 0)] }
            if case .kid(let k) = p { return [Scene(from: -3600, at: .zero, clip: "Run", doing: "running about at the feast", ring: SIMD3(min(g.half, r0 + (stage ? 4 : 2.1)), -Float(k) * 0.28, 2.1))] }
            guard case .guest(let k) = p else { return [] }
            if stage { let w = max(3, Int(g.half * 1.5 / 1.0)), i = k % w, r = k / w, a = SIMD2((Float(i) - Float(w - 1) / 2) * 1.0 + (h(k, 1) - 0.5) * 0.5, top.y + 4.0 + Float(r) * 1.15 + (h(k, 2) - 0.5) * 0.5), y = face(a, top), way = Int(h(k, 5) * 3.99); func s(_ t: Float, _ j: Int) -> Scene { Scene(from: t, at: a, yaw: y + (h(k, 8) - 0.5) * 0.4, clip: ["Jig", "Hooray", "Clap", "Look"][(way + j) % 4], doing: "at the concert") }; return [Scene(from: -3600, at: a, yaw: y + (h(k, 3) - 0.5) * 2, clip: "Talk", doing: "waiting for the music"), s(0, 0), s(L * 0.25, 1), s(L * 0.5, 2), s(L * 0.72, 0)] }
            let in0 = min(n, m0), r1 = r0 + 1.7, fits = r1 < g.half - 0.5, m1 = fits && !pole ? min(max(0, n - in0 - 8), Int(2 * .pi * r1 / 1.0)) : 0, out = k - in0 - m1, R = min(g.half, max(r0, fits ? r1 : r0) + 1.6), g0 = Float(k) * 2.399, a = SIMD2(cosf(g0), sinf(g0)) * (k < in0 + m1 ? R - 0.3 : R + Float(out % 2) * 0.7), y = face(a, .zero)
            func s(_ t: Float, _ c: String, _ d: String) -> Scene { Scene(from: t, at: a, yaw: y + (c == "Talk" ? (h(k, 3) - 0.5) * 2 : 0), clip: c, doing: d) }; let wait = s(-3600, h(k, 1) < 0.6 ? "Talk" : "Look", "waiting for the \(what) to begin")
            if k < in0 + m1 { let i = k < in0 ? k : k - in0, r = k < in0 ? r0 : r1, m = k < in0 ? in0 : m1, d = pole ? "dancing round the maypole" : evening && era < 10 ? "dancing round the fire" : "dancing at the feast"; return [wait, ring(i, r, of: m, 0, .zero, d), s(L * 0.34, "Clap", "catching their breath"), ring(i, r, of: m, L * 0.42, .zero, d), s(L * 0.74, "Talk", "eating and drinking"), ring(i, r, of: m, L * 0.80, .zero, d)] }
            return [wait, s(0, "Clap", "clapping to the music"), s(L * 0.3, "Talk", "eating and drinking"), s(L * 0.55, "Clap", "clapping to the music"), s(L * 0.8, h(k, 7) < 0.5 ? "Jig" : "Clap", "singing along")]
        }
    }
    /// What stands about while it lasts: thing, place, direction.
    func things(_ g: Ground) -> [(CityTool, SIMD2<Float>, Float)] {
        switch kind {
        case .worship, .sermon: return []
        case .wedding: return g.half > 4 ? [(.feastTable, SIMD2(-g.half + 0.9, g.middle.y + 0.6), .pi / 2)] : []
        case .party:
            let t: [(CityTool, SIMD2<Float>, Float)] = [(.feastTable, SIMD2(g.half - 0.4, 1.6), .pi / 2), (.feastTable, SIMD2(g.half - 0.4, -1.5), .pi / 2)]
            if pole { return t + [(.maypole, .zero, 0)] }; if era >= 10 { return [(.stage, SIMD2(0, -g.half + 1.9), 0)] }; return evening || era < 6 ? t + [(.bonfire, .zero, 0)] : t
        }
    }
}

/// One person's share in a feast: the walk there, each scene in turn, and the walk home.
struct CityRite {
    var feast: Int, part: CityFeast.Part, ground: CityFeast.Ground, scenes: [CityFeast.Scene]
    /// From the front door to where people come in.
    var way: [SIMD2<Float>], cum: [Float], pace: Float, arrive: Float, leave: Float, joined = false
    private var walks: [Float] = [], from: [SIMD2<Float>] = []
    var look: CityFashion.Look?, cloth: SIMD4<Float>?, garland = false
    struct Now { var pos: SIMD2<Float>, yaw: Float, clip: String, walked: Float, scene: CityFeast.Scene?, leaving = false }

    init(feast f: Int, part p: CityFeast.Part, ground g: CityFeast.Ground, scenes s: [CityFeast.Scene], way w: [SIMD2<Float>], pace v: Float, early: Float, late: Float) {
        feast = f; part = p; ground = g; scenes = s; way = w + [g.at(g.gate)]; cum = [0]; for k in 1..<way.count { cum.append(cum[k - 1] + simd_distance(way[k - 1], way[k])) }; pace = v; arrive = early; leave = late
        // How long the walk to each scene takes, and where exactly the one before it was left.
        for i in scenes.indices { if i == 0 { walks = [0]; from = [scenes[0].at]; continue }; let o = scenes[i - 1], a = spot(o, scenes[i].from - max(o.from, arrive) - walks[i - 1]).0, gap = simd_distance(a, spot(scenes[i], 0).0); from.append(a); walks.append(gap > 0.25 ? gap * cityMetre / pace : 0) }
    }
    private func spot(_ s: CityFeast.Scene, _ t: Float) -> (SIMD2<Float>, Float, Float) {      // place and facing in the ground's frame, metres gone
        guard let r = s.ring else { return (s.at, s.yaw, 0) }; let d = max(0, t) * r.z, a = r.y + d / r.x, u = SIMD2(cosf(a), sinf(a)); return (s.at + u * r.x, s.clip == "Run" ? atan2f(-u.y, u.x) : atan2f(-u.x, -u.y), d)
    }
    var begin: Float { arrive - (cum[cum.count - 1] + simd_distance(ground.at(ground.gate), ground.at(spot(scenes[0], 0).0))) / pace }
    private var last: SIMD2<Float> { let i = scenes.lastIndex { $0.from <= leave } ?? 0; return spot(scenes[i], leave - max(scenes[i].from, arrive) - walks[i]).0 }
    var end: Float { leave + (cum[cum.count - 1] + simd_distance(ground.at(ground.gate), ground.at(last))) / pace }
    private func along(_ d: Float) -> SIMD2<Float> { var i = 0; while i < cum.count - 2, cum[i + 1] <= d { i += 1 }; return way[i] + (way[i + 1] - way[i]) * min(1, max(0, (d - cum[i]) / max(1e-6, cum[i + 1] - cum[i]))) }
    private static func mix(_ a: Float, _ b: Float, _ k: Float) -> Float { var x = (b - a).truncatingRemainder(dividingBy: 2 * .pi); if x > .pi { x -= 2 * .pi }; if x < -.pi { x += 2 * .pi }; return a + x * min(1, max(0, k)) }
    /// Where someone is `t` seconds after the beginning.
    func now(_ t: Float) -> Now {
        func walk(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ d: Float, _ gone: Float, leaving: Bool) -> Now { let v = b - a, L = max(simd_length(v), 1e-6); return Now(pos: a + v * min(1, d / L), yaw: atan2f(v.x, v.y), clip: "Walk", walked: gone, scene: nil, leaving: leaving) }
        let L = cum[cum.count - 1], gate = way[way.count - 1]
        if t < arrive { let d = max(0, (t - begin) * pace); if d >= L { return walk(gate, ground.at(spot(scenes[0], 0).0), d - L, d, leaving: false) }; let p = along(d), q = along(min(L, d + 0.014)), v = q - p; return Now(pos: p, yaw: simd_length(v) > 1e-5 ? atan2f(v.x, v.y) : 0, clip: "Walk", walked: d, scene: nil) }
        if t > leave { let e = ground.at(last), d = (t - leave) * pace, x = simd_distance(e, gate); if d < x { return walk(e, gate, d, d, leaving: true) }; let k = max(0, L - (d - x)), p = along(k), q = along(max(0, k - 0.014)), v = q - p; return Now(pos: p, yaw: simd_length(v) > 1e-5 ? atan2f(v.x, v.y) : 0, clip: "Walk", walked: d, scene: nil, leaving: true) }
        let i = scenes.lastIndex { $0.from <= t } ?? 0, s = scenes[i]; if i > 0 {
            // From the last place to the next on foot.
            let o = scenes[i - 1], a = (from[i], spot(o, max(0, s.from - max(o.from, arrive) - walks[i - 1])).1), b = spot(s, 0), time = walks[i]
            if time > 0 { if t - s.from < time { var w = walk(ground.at(a.0), ground.at(b.0), (t - s.from) * pace, (t - s.from) * pace, leaving: false); w.scene = nil; return w }; let q = spot(s, t - s.from - time); return Now(pos: ground.at(q.0), yaw: ground.yaw + q.1, clip: s.clip, walked: q.2 * cityMetre, scene: s) }
            let q = spot(s, t - s.from), k = (t - s.from) / 1.2; return Now(pos: ground.at(a.0 + (q.0 - a.0) * min(1, k)), yaw: ground.yaw + (s.ring == nil ? Self.mix(a.1, q.1, k) : q.1), clip: s.clip, walked: q.2 * cityMetre, scene: s)
        }
        let q = spot(s, t - max(s.from, arrive)); return Now(pos: ground.at(q.0), yaw: ground.yaw + q.1, clip: s.clip, walked: q.2 * cityMetre, scene: s)
    }
}
