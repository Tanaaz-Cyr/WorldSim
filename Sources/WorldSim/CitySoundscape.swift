import Foundation
import simd

/// Decides, moment by moment, what can be heard at one spot of a city: from what the people, animals, weather, water and traffic
/// nearest to the ear are really doing in the scene. With someone selected, the ear is theirs.
final class CitySoundscape {
    struct View {
        var world: CityWorld, crowd: CityCrowd, snap: CityMapSnapshot, biome: Biome
        var time: Float, dt: Float, target: SIMD3<Float>, eye: SIMD3<Float>, yaw: Float, distance: Float
        var follow: Int?, moving: [[CityPropInstance]], works: [CityWorks.Noise] = []
    }
    private typealias Bed = SoundEngine.Bed; private typealias Shot = SoundEngine.Shot
    private var rng = SplitMix64(seed: UInt64(Date().timeIntervalSince1970 * 1000)), turns: [Int: Double] = [:], quiet: [UInt64: Float] = [:], ears = SoundEngine.Ears(), started = false
    private var slow: Float = 0, near: [CityCrowd.Heard] = [], beasts: [(kind: CityBeast, pos: SIMD3<Float>, id: Int, penned: Bool)] = [], woods: [(SIMD3<Float>, Bool)] = [], beds: [Bed] = [], hourWas = -1, passed: Set<Int> = [], storm: Float = 6, hunts: [Int: Float] = [:], placeWas = SIMD3<Float>(repeating: 1e9)
    private weak var was: CityWorld?
    private func r(_ a: Float = 0, _ b: Float = 1) -> Float { a + (b - a) * rng.nextFloat() }
    private func pick<T>(_ a: [T]) -> T? { a.isEmpty ? nil : a[min(a.count - 1, Int(r() * Float(a.count)))] }
    private func m(_ p: SIMD3<Float>) -> SIMD3<Float> { p / cityMetre }

    /// Listens for one frame.
    func hear(_ v: View) -> (ears: SoundEngine.Ears, beds: [SoundEngine.Bed], shots: [SoundEngine.Shot], voices: [UInt64: SIMD3<Float>]) {
        var shots: [Shot] = []; let w = v.world, l = w.input.layout, e = min(13, max(l.foundingEra, Int(w.input.development))), dt = v.dt, hour = Float((v.snap.localSeconds / 3600).truncatingRemainder(dividingBy: 24)), t = v.time
        if was !== w { was = w; turns = [:]; hunts = [:]; near = []; beasts = []; woods = []; slow = 0; CityTongue.shared.speak(of: l.seed) }
        let sun = CityHours.sun(latitude: v.snap.latitude, day: v.snap.growDay, hot: v.snap.temperatureC > 26), day = hour > sun.rise - 0.6 && hour < sun.set + 0.4, dark = hour < sun.rise - 0.8 || hour > sun.set + 0.9
        let wet: Float = [.lightRain: 0.35, .rain: 0.7, .heavyRain: 1, .thunderstorm: 1, .cyclone: 1][v.snap.condition] ?? 0, snowy = v.snap.condition == .snow || v.snap.condition == .blizzard || v.snap.temperatureC < -3

        // ---- where the ear is
        let who = v.follow.flatMap { v.crowd.heard($0, time: t) }, within = who?.inside == true; var at: SIMD3<Float>, face: Float
        if let h = who { let q = v.crowd.head(h.id, time: t); at = m(q?.0 ?? h.pos); face = within ? v.yaw + .pi : h.yaw } else { let back = v.eye - v.target, d = max(simd_length(back), 1e-4); at = m(v.target + back / d * min(d * 0.35, 1.5)); face = v.yaw + .pi }
        if !started || simd_distance(at, ears.at) > 60 { ears.at = at; ears.yaw = face; started = true } else { let k = min(1, dt * 9); ears.at += (at - ears.at) * k; var a = (face - ears.yaw).truncatingRemainder(dividingBy: 2 * .pi); if a > .pi { a -= 2 * .pi }; if a < -.pi { a += 2 * .pi }; ears.yaw += a * min(1, dt * 6) }
        ears.open += ((within ? 0.24 : 1) - ears.open) * min(1, dt * 4); ears.room = within; ears.reach = who != nil ? 1 : 1 + min(6, v.distance * 0.45); let here = ears.at * cityMetre, flat = SIMD2(here.x, here.z), high = who == nil ? min(1, v.distance / 9) : 0
        func shot(_ s: String, _ p: SIMD3<Float>, _ g: Float, _ near: Float = 3, rate: Float = 1, wobble: Float = 0.06, late: Float = 0, dull: Float = 0) { shots.append(Shot(sound: s, at: p, gain: g * r(0.8, 1.1), near: near, rate: rate * r(1 - wobble, 1 + wobble), late: late, dull: dull)) }
        func room(_ s: String, _ g: Float, _ off: SIMD3<Float>, rate: Float = 1, late: Float = 0) { shots.append(Shot(sound: s, at: ears.at + off, gain: g * r(0.8, 1.1), near: 3, rate: rate * r(0.95, 1.05), late: late, pair: true)) }
        /// Happens `n` times a minute on average.
        func now(_ n: Float) -> Bool { r() < n / 60 * dt }

        // ---- the surroundings, looked at four times a second
        slow -= dt; if slow <= 0 || simd_distance(here, placeWas) > 0.3 {
            slow = 0.25; placeWas = here; near = v.crowd.around(here, (40 + 60 * high) * ears.reach * 0.6 * cityMetre, time: t); beasts = Array(v.crowd.beasts(near: here, 90 * cityMetre * min(3, ears.reach), time: t).prefix(40)); woods = trees(w, flat, min(3, ears.reach)); beds = surroundings(v, e, hour: hour, sun: sun, day: day, dark: dark, wet: wet, snowy: snowy, here: here, high: high, who: who)
        }
        var all = beds

        // ---- people: footsteps, tools and voices, in time with what they do
        var voices: [UInt64: SIMD3<Float>] = [:]; var list = near.prefix(26).compactMap { v.crowd.heard($0.id, time: t) }; if let h = who, !list.contains(where: { $0.id == h.id }), !h.inside { list.insert(h, at: 0) }
        var steps = 0, work = 0; let lowest: Float = 0.25
        for h in list where !h.inside {
            let own = h.id == v.follow, d = simd_distance(m(h.pos), ears.at), old = turns[h.id]; turns[h.id] = h.turn; if d > 70 * ears.reach { continue }
            let walks = h.clip.hasPrefix("Walk") || h.clip == "Run"; if own || (walks ? steps < 6 && d < 22 * ears.reach : work < 9) { } else { continue }; if walks { steps += 1 }
            if let o = old, h.turn > o, h.turn - o < 0.6 { for b in v.crowd.beats(h) { let n = floor(h.turn - Double(b)), q = floor(o - Double(b)); if n == q { continue }
                if walks { let run = h.clip == "Run" || h.clip == "WalkRun"; shot(ground(w, h.pos, e: e, wet: wet, snowy: snowy), m(h.pos), (own ? 0.085 : 0.05) * (run ? 1.3 : 1) * (h.child ? 0.55 : 1), own ? 2.4 : 1.8, rate: h.child ? 1.25 : h.female ? 1.08 : 1, wobble: 0.09)
                    if own, h.act?.load != nil, r() < 0.25 { shot("woodcreak", m(h.pos) + SIMD3(0, 1, 0), 0.05, 1.5, rate: 1.4) } }
                else if let (s, g, k) = blow(h, e) { work += 1; shot(s, m(h.pos) + SIMD3(0, 1, 0), g, 4, rate: k); if s == "anvil", r() < 0.3 { shot("anvil", m(h.pos) + SIMD3(0, 1, 0), g * 0.4, 4, rate: k * 1.02, late: 0.16) } } } }
            if !walks, v.crowd.beats(h).isEmpty, let (s, g, n, k) = busy(h, e), now(n) { shot(s, m(h.pos) + SIMD3(0, 1, 0), g, 3, rate: k) }
            if h.act?.load == .barrow || h.act?.load == .handTruck { if now(50) { shot(h.act?.load == .barrow ? "woodcreak" : "clank", m(h.pos), 0.10, 2.5, rate: 1.3) } }
            if h.trade == .herder, now(7) { shot("cowbell", m(h.pos) + SIMD3(r(-3, 3), 0.8, r(-3, 3)), 0.14, 5) }
            if let o = h.ox, now(4) { shot(r() < 0.6 ? "snort" : "cow", m(o) + SIMD3(0, 1, 0), 0.25, 6) }
            if h.tractor { all.append(Bed(id: "tractor\(h.id)", sound: "truck", at: m(h.pos), gain: 0.38, rate: 0.78, near: 9)) }
        }
        for (s, p, g) in v.crowd.hunted(&hunts) where simd_distance(m(p), ears.at) < 60 * ears.reach { shot(s, m(p), g, 4) }
        speak(v, who, list, e, hour, dt, &shots, &voices, now: now)
        if let h = who, h.inside { indoors(v, h, e, hour, cold: v.snap.temperatureC < 12, dark: dark, &all, room, now) }

        // ---- animals
        func cry(_ s: String, _ n: Float, _ g: Float, _ near: Float, _ kinds: [CityBeast]) { let c = beasts.filter { kinds.contains($0.kind) }; if !c.isEmpty, now(n * min(4, Float(c.count) * 0.5 + 0.5) * (dark ? 0.12 : 1)), let b = pick(Array(c.prefix(14))) { shot(s, m(b.pos), g, near, wobble: 0.10) } }
        cry("sheep", 7, 0.30, 6, [.sheep]); cry("goat", 6, 0.30, 6, [.goat]); cry("cow", 4, 0.40, 9, [.cattle]); cry("pig", 9, 0.22, 4, [.pig]); cry("hen", 16, 0.20, 4, [.hen]); cry("camel", 3, 0.35, 8, [.camel]); cry("dog", 3, 0.30, 9, [.dog])
        if beasts.contains(where: { $0.kind == .hen }), hour > sun.rise - 1, hour < sun.rise + 3, now(5), let b = pick(beasts.filter { $0.kind == .hen }) { shot("rooster", m(b.pos), 0.34, 14) }
        let houses = w.plan.doors; func somewhere(_ a: Float, _ b: Float) -> SIMD3<Float> { let g = r(0, 6.283), q = r(a, b); return ears.at + SIMD3(cosf(g) * q, 2, sinf(g) * q) }
        if !houses.isEmpty, now(dark ? 1.6 : 1.1) { let p = somewhere(40, 160), n = 1 + Int(r(0, 4)); for k in 0..<n { shot("dog", p, 0.5, 14, rate: 0.95, wobble: 0.03, late: Float(k) * r(0.35, 0.5)) } }
        if e >= 1, e < 10, l.farming, now(0.5), !dark { shot("donkey", somewhere(50, 140), 0.4, 16) }

        // ---- birds and wild things
        let mild = v.snap.temperatureC > 2, leafy = woods.filter(\.1), calm = 1 - min(0.9, wet * 0.9), spring: Float = v.snap.season == .spring ? 1.6 : v.snap.season == .summer ? 1 : v.snap.season == .autumn ? 0.6 : 0.25
        if day, calm > 0.15, !woods.isEmpty { let tropic = v.biome == .rainforest, dawn: Float = abs(hour - sun.rise) < 1.5 ? 2 : 1
            if mild, now(min(26, 5 + Float(leafy.count) * 1.4) * spring * calm * dawn), let b = pick(woods) { shot(tropic && r() < 0.4 ? "parrot" : "song", m(b.0), 0.26, 9, wobble: 0.08) }
            if tropic, e < 9, now(1.2) { shot("monkey", somewhere(50, 130), 0.4, 20) }
            if now(1.0 * calm), let b = pick(woods) { shot("raven", m(b.0), 0.28, 14) }; if !houses.isEmpty, e >= 3, now(2.2), let d = pick(houses), simd_distance(d.0, flat) < 2 { shot("pigeon", SIMD3(d.0.x, 0, d.0.y) / cityMetre + SIMD3(0, 7, 0), 0.20, 6) }
            if now(0.35), v.biome != .rainforest { shot("hawk", ears.at + SIMD3(r(-60, 60), 50, r(-60, 60)), 0.35, 30) } }
        if dark, wet < 0.3 { if mild, woods.count > 4, now(1.4), let b = pick(woods) { shot("owl", m(b.0), 0.34, 16) }; if e < 8, [.borealForest, .temperateForest, .tundra, .alpine, .grassland].contains(v.biome), now(0.28) { shot("wolf", somewhere(260, 420), 0.5, 60) }; if e < 9, v.biome == .savanna, now(0.3) { shot("lion", somewhere(250, 400), 0.5, 60) } }
        if let s = l.shore, day { let c = s.distance(flat) / cityMetre; if s.kind == 2, c > -260, now(7 * calm) { let q = flat + s.outward * max(0, -c * cityMetre) + SIMD2(r(-0.9, 0.9), r(-0.9, 0.9)); shot("gull", SIMD3(q.x, 0, q.y) / cityMetre + SIMD3(0, r(6, 20), 0), 0.34, 18) } else if s.kind == 1, c > -60, now(1.6) { shot("duck", SIMD3(flat.x, 0, flat.y) / cityMetre + SIMD3(s.outward.x, 0, s.outward.y) * (-c + 6), 0.26, 8) } }
        if let h = w.harbour { for b in h.boats.prefix(40) { let (p, _) = h.place(b, t), q = SIMD3(p.x, h.shore.level, p.y); if simd_distance(q, here) > 60 * cityMetre * ears.reach { continue }; if [.steamer, .liner, .boxShip, .tug].contains(b.kind) { if now(0.25) { shot("shiphorn", m(q) + SIMD3(0, 8, 0), 0.6, 50) } } else if now(1.5) { shot("splash", m(q), 0.14, 5) } } }

        // ---- the sky
        if v.snap.condition == .thunderstorm || v.snap.condition == .cyclone { storm -= dt; if storm <= 0 { storm = r(5, 22); shots.append(Shot(sound: "thunder", at: ears.at + SIMD3(r(-300, 300), 200, r(-300, 300)), gain: r(0.5, 1), near: 260, rate: r(0.85, 1.05))) } }

        rites(v, e, dt, &shots, now: now)

        // ---- bells and clocks
        let hr = Int(hour); if hr != hourWas { let first = hourWas < 0 || abs(hr - hourWas) > 1 && !(hr == 0 && hourWas == 23); hourWas = hr
            let church = w.plan.shrines.filter { $0.worship.form == .one && $0.worship.house == .church }.min { simd_distance($0.pos, flat) < simd_distance($1.pos, flat) }
            if !first, v.snap.population > 150, e >= 4, e <= 11, let (from, high) = church.map({ ($0.pos, $0.shape.voice) }) ?? (e >= 7 ? w.plan.halls.min(by: { simd_distance($0.0, flat) < simd_distance($1.0, flat) }).map { ($0.0, Float(22)) } : nil), abs(hour - sun.rise) < 1 || hr == 12 || abs(hour - sun.set) < 1 || (e >= 7 && !dark) {
                let p = SIMD3(from.x, 0, from.y) / cityMetre + SIMD3(0, high, 0), n = e >= 7 ? (hr % 12 == 0 ? 12 : hr % 12) : hr == 12 ? 6 : 4; for k in 0..<n { shots.append(Shot(sound: "churchbell", at: p, gain: 0.55, near: 70, rate: e >= 7 ? 1 : 0.92, late: 0.3 + Float(k) * 2.1)) } } }

        // ---- wheels, rails and wings
        for (k, a) in v.moving.enumerated() where !a.isEmpty { guard let kind = CityProp(rawValue: k) else { continue }
            func each(_ s: String, _ g: Float, _ near: Float, rate: Float = 1, most: Int = 2) { for (i, p) in a.enumerated().map({ ($0.offset, SIMD3($0.element.posScale.x, $0.element.posScale.y, $0.element.posScale.z)) }).filter({ simd_distance($0.1, here) < near * 20 * cityMetre * ears.reach }).sorted(by: { simd_distance($0.1, here) < simd_distance($1.1, here) }).prefix(most) { all.append(Bed(id: "\(k).\(i)", sound: s, at: m(p) + SIMD3(0, 0.6, 0), gain: g, rate: rate * (0.94 + 0.03 * Float(i % 5)), near: near, doppler: true)) } }
            switch kind {
            case .oldCar, .oldCoupe, .oldLimo, .firstCar, .tourer, .oldVan, .oldLorry, .oldBus: each("oldcar", 0.34, 5, rate: kind == .oldLorry || kind == .oldBus ? 0.8 : 1); if now(0.5), let p = pick(a) { shot("horn", m(SIMD3(p.posScale.x, p.posScale.y, p.posScale.z)), 0.4, 9) }
            case .van, .panelvan, .minibus, .ambulance, .pickup: each("truck", 0.30, 6, rate: 1.15, most: 1)
            case .bus, .bendybus, .doubledecker, .coach, .boxlorry, .tipper, .mixer, .dustcart, .tanker, .fireengine, .artic, .container: each("truck", 0.36, 7, rate: 0.95, most: 1)
            case .electric, .pod: each("car", 0.12, 4, rate: 1.3, most: 1)
            case .saloon, .hatch, .suv, .compact, .limousine, .sports, .coupe, .city, .estate, .crossover, .offroad, .minivan, .supercar, .taxi, .police, .finned, .cruiser, .beetle, .bubble, .mini, .sixties, .eighties, .roadster, .wagon50: each("car", 0.30, 5, rate: [.suv, .finned, .cruiser, .offroad].contains(kind) ? 0.88 : [.supercar, .sports, .mini, .bubble].contains(kind) ? 1.15 : 1, most: 1)
            case .biplane, .trimotor, .twinprop, .propliner, .turboprop, .lightplane: each("oldcar", 0.5, 34, rate: kind == .turboprop ? 2.1 : 1.7, most: 1)
            case .narrowbody, .narrowlong, .narrowshort, .widebody, .widelong, .quadjet, .jumbo, .superjumbo, .freighter, .regional, .executive, .firstjet, .trijet, .supersonic, .blendedwing: each("jet", kind == .supersonic ? 0.5 : 0.34, 80, rate: [.widebody, .widelong, .jumbo, .superjumbo].contains(kind) ? 0.85 : 1, most: 1)
            case .railSteam: each("steam", 0.7, 26, most: 1); each("rails", 0.5, 16, most: 1); rail(a, "trainwhistle")
            case .railExpress: each("rails", 0.55, 20, rate: 1.35, most: 1); rail(a, "dieselhorn")
            case .steamer, .tug, .boxShip, .liner: each("engineship", 0.30, 16, rate: 0.9)
            case .trawler, .yacht, .workBoat, .barge: if e >= 9 { each("motorboat", 0.26, 10) } else { each("creak", 0.20, 6) }
            case .sailOld, .cog, .cogSail, .carrack, .carrackSail, .merchantman, .barque, .barqueSail, .longship: each("creak", 0.24, 8)
            case .canoe, .rowboat: each("oars", 0.16, 4)
            default: break } }
        func rail(_ a: [CityPropInstance], _ s: String) { guard let p = a.first else { return }; let d = simd_distance(SIMD3(p.posScale.x, p.posScale.y, p.posScale.z), here) / cityMetre; if d < 260 { if passed.insert(1).inserted { shots.append(Shot(sound: s, at: m(SIMD3(p.posScale.x, p.posScale.y, p.posScale.z)) + SIMD3(0, 4, 0), gain: 0.7, near: 60)) } } else if d > 340 { passed.remove(1) } }

        // ---- building sites
        for s in v.works { let p = m(s.pos), d = simd_distance(p, ears.at); if d > 220 * ears.reach { continue }; for b in s.beds { all.append(Bed(id: "site\(s.id)\(b.0)", sound: b.0, at: p + SIMD3(0, 2, 0), gain: b.1, near: 11)) }; for q in s.shots where now(q.1) { shot(q.0, p + SIMD3(r(-6, 6), r(0, s.height), r(-6, 6)), q.2, 8, wobble: 0.10) } }
        _ = lowest; return (ears, all, shots, voices)
    }

    // MARK: Worship, weddings and feasts

    /// When the next phrase of each feast's tune is due, and how many it has had.
    private var tunes: [Int: (due: Float, count: Int)] = [:], rang: [Int: Float] = [:], festive: [UInt64] = []
    /// Bells and calls that bring people together, prayer and song while they worship, music where they dance, clapping for the couple.
    private func rites(_ v: View, _ e: Int, _ dt: Float, _ shots: inout [SoundEngine.Shot], now: (Float) -> Bool) {
        let all = v.crowd.celebrations; if festive != all.map(\.feast.seed) { festive = all.map(\.feast.seed); tunes = [:]; rang = [:] }
        for c in all {
            let f = c.feast, i = c.index, t = c.since, L = f.span, p = m(c.at) + SIMD3(0, 1.4, 0), before = rang[i] ?? t; rang[i] = t; if simd_distance(p, ears.at) > 420 * ears.reach { continue }
            func at(_ q: Float) -> Bool { before < q && t >= q && t - before < 5 }
            let home = f.faith.flatMap { w in v.world.plan.shrines.first { $0.worship.faith == w.faith } }, tower = home.map { m(SIMD3($0.pos.x, c.at.y, $0.pos.y)) + SIMD3(0, $0.shape.voice, 0) } ?? p, one = f.faith?.form == .one, mosque = one && f.faith?.house == .mosque, church = one && f.faith?.house == .church
            func bells(_ n: Int, _ gap: Float) { for k in 0..<n { shots.append(.init(sound: "churchbell", at: tower, gain: 0.55, near: 70, rate: k % 2 == 0 ? 1 : 0.89, late: Float(k) * gap)) } }
            /// A phrase of the tune, as soon as the last one is over.
            func play(_ k: CityMusic.Kind, _ g: Float, _ near: Float, at q: SIMD3<Float>, rest: Float = 0, dull: Float = 0) {
                var s = tunes[i] ?? (0, 0); s.due -= dt; defer { tunes[i] = s }; if s.due > 0 { return }
                guard let b = CityMusic.shared.phrase(k, seed: f.seed, era: e, s.count) else { s.due = 0.2; return }
                _ = CityMusic.shared.phrase(k, seed: f.seed, era: e, s.count + 2); s.count += 1; s.due = max(0.05, b.seconds + s.due + (s.count % 8 == 0 ? max(rest, 3) : rest)); shots.append(.init(sound: "music", at: q, gain: g, near: near, dull: dull, buffer: b.sound))
            }
            func voice(_ key: UInt64, _ g: Float, _ near: Float, at q: SIMD3<Float>, pause: ClosedRange<Float>, dull: Float = 0, female: Bool = false, _ tone: CityTongue.Manner = .prayer) {
                let key = key ^ f.seed; if quiet[key] ?? 0 > 0 { return }; guard let b = CityTongue.shared.says(.init(key: key, female: female, child: false, elder: true), tone) else { quiet[key] = 0.5; return }
                quiet[key] = Float(b.frameLength) / Float(SoundEngine.rate) + r(pause.lowerBound, pause.upperBound); shots.append(.init(sound: "voice", at: q, gain: g, near: near, dull: dull, buffer: b, voice: key))
            }
            let out = home.map { m(SIMD3($0.pos.x, c.at.y, $0.pos.y)) + SIMD3(0, 2, 0) } ?? p
            switch f.kind {
            case .worship:
                let dance = f.faith?.teachings.contains(.dance) == true || f.faith?.form == .spirits, end = dance ? L * 0.55 : L
                if church, e >= 3 { if t > -360, t < -20 { var s = tunes[-i - 1] ?? (0, 0); s.due -= dt; if s.due <= 0 { bells(4, 1.9); s.due = 7.8 }; tunes[-i - 1] = s } } else if !mosque, at(-120) { for k in 0..<4 { shots.append(.init(sound: e == 0 ? "stone" : "handbell", at: p, gain: 0.3, near: 14, rate: e == 0 ? 0.6 : 0.8, late: Float(k) * 1.4)) } }
                if mosque { if t > -420, t < -60 { voice(1, 0.95, 42, at: tower, pause: 1.2...3) } else if t >= 0, t < L { voice(2, 0.55, 6, at: p, pause: 1.5...5) } }
                else if t >= 0, t < end { one ? play(.hymn, 0.60, church ? 13 : 9, at: out, rest: 14, dull: 0.45) : play(.chant, 0.55, 11, at: p, rest: 5); voice(2, 0.42, 5, at: one ? out : p, pause: 3...9, dull: one ? 0.5 : 0) }
                else if t >= end, t < L { play(.dance, 0.55, 12, at: p) }
            case .wedding:
                if t >= 0, t < L * 0.28 { voice(2, 0.5, 5, at: p, pause: 1.5...4) }
                if at(L * 0.30) { if church, e >= 3 { bells(14, 1.1) } }; if t > L * 0.30, t < L * 0.36 { cheer(p, now); if f.seed != 0 { var s = tunes[-i - 1] ?? (0, 0); s.due -= dt; if s.due <= 0, let b = CityMusic.shared.phrase(.applause, seed: f.seed, era: e, s.count) { shots.append(.init(sound: "music", at: p, gain: 0.5, near: 9, buffer: b.sound)); s.due = b.seconds; s.count += 1 }; tunes[-i - 1] = s } }
                if t >= L * 0.33, t < L { play(.dance, 0.58, 13, at: p); if now(6) { cheer(p, { _ in true }) } }
            case .sermon:
                if at(-60) { for k in 0..<3 { shots.append(.init(sound: e == 0 ? "stone" : "handbell", at: p, gain: 0.25, near: 12, rate: e == 0 ? 0.6 : 0.9, late: Float(k) * 1.2)) } }; if t >= 0, t < L { voice(3, 0.62, 7, at: p, pause: 0.8...2.6, female: v.world.input.layout.preacher?.female ?? false, .lecture); if t > L * 0.35, now(5) { voice(4 + UInt64(r(0, 5)), 0.28, 5, at: p + SIMD3(r(-3, 3), 0, r(-3, 3)), pause: 2...6) } }
            case .party:
                if t >= 0, t < L { play(.dance, e >= 10 ? 0.85 : 0.60, e >= 10 ? 26 : 14, at: p); cheer(p) { now($0 * 0.25) } }
            }
        }
        func cheer(_ p: SIMD3<Float>, _ now: (Float) -> Bool) { if now(40) { let k = r(); shots.append(.init(sound: k < 0.4 ? "laughwoman" : k < 0.75 ? "laughman" : "laughkid", at: p + SIMD3(r(-4, 4), 0, r(-4, 4)), gain: 0.32, near: 5, rate: r(0.95, 1.1))) } }
    }

    // MARK: Under foot

    private func ground(_ w: CityWorld, _ p: SIMD3<Float>, e: Int, wet: Float, snowy: Bool) -> String {
        let q = SIMD2(p.x, p.z); if let s = w.input.layout.shore, s.distance(q) > -0.01 { return "stepwater" }; if p.y - w.ground.height(q) > 0.9 * cityMetre { return "stepwood" }; if snowy { return "stepsnow" }
        let d = w.roadDistance(q); if d < w.sidewalk * 1.1 {
            let near = w.input.layout.streets.min { a, b in a.points.lazy.map { simd_distance_squared($0, q) }.min() ?? 9 < b.points.lazy.map { simd_distance_squared($0, q) }.min() ?? 9 }, k = near?.surfaceLevel(development: w.input.development) ?? 0
            return k > 0 ? "stepstone" : wet > 0.5 ? "stepwater" : e < 3 || d > 0.01 ? "stepdirt" : "stepgravel" }
        return d < 0.10 ? "stepdirt" : "stepgrass"
    }

    // MARK: Work

    /// The sound of a stroke: recording, strength, pitch.
    private func blow(_ h: CityCrowd.Heard, _ e: Int) -> (String, Float, Float)? {
        let a = h.act, doing = a?.doing ?? ""; switch h.clip {
        case "Strike": return h.trade == .smith ? ("anvil", 0.42, e == 1 ? 1.15 : 1) : h.trade == .mason ? ("chisel", 0.28, 1) : ("hammer", 0.34, 1)
        case "Tap": return h.trade == .knapper ? ("stone", 0.20, 1.7) : a?.tool == .hammer ? ("hammer", 0.16, 1.3) : ("plank", 0.14, 1.3)
        case "Chop", "Fell": return ("axe", 0.36, 1)
        case "Hoe": return a?.tool == .axe || a?.tool == .axeStone ? ("axe", 0.36, 1) : a?.tool == .pick ? ("stone", 0.28, 1.1) : ("dig", 0.22, 1.1)
        case "Dig": return doing.contains("oven") ? ("scrape", 0.14, 0.9) : doing.contains("sand") || doing.contains("mortar") || doing.contains("concrete") ? ("shovel", 0.26, 1) : ("dig", 0.26, 1)
        case "Scrape", "Plane": return h.trade == .carpenter ? ("filing", 0.20, 0.85) : ("scrape", 0.14, 1)
        case "Grind": return ("scrape", 0.15, 0.62)
        case "Reap": return ("stepgrass", 0.24, 1.5)
        case "Sweep", "Rake": return ("stepgrass", 0.16, 1.9)
        case "Mow": return ("stepgrass", 0.26, 1.2)
        case "Stir": return ("splash", 0.07, 0.8)
        case "Haul": return ("woodcreak", 0.20, 0.9)
        default: return nil }
    }
    /// Work without a stroke to go by: recording, strength, times a minute, pitch.
    private func busy(_ h: CityCrowd.Heard, _ e: Int) -> (String, Float, Float, Float)? {
        let doing = h.act?.doing ?? ""; switch h.clip {
        case "Upright": return h.trade == .weaver ? ("plank", 0.12, 40, 1.4) : h.trade == .technician ? ("clank", 0.08, 12, 1.5) : e >= 10 && h.trade == .builder ? ("ratchet", 0.16, 9, 1) : ("hammer", 0.26, 46, 1)
        case "Bench": switch h.trade { case .mason: return ("scrape", 0.16, 20, 1.3); case .smith: return ("filing", 0.18, 34, 1.2); case .carpenter: return ("filing", 0.18, 30, 0.8); case .baker: return ("plank", 0.10, 22, 0.7); case .mechanic: return ("ratchet", 0.18, 8, 1); case .printer: return ("plank", 0.08, 14, 1.3); case .shopkeeper, .cook: return ("pots", 0.14, 10, 1); default: return ("clank", 0.08, 8, 1.2) }
        case "Craft": switch h.trade { case .cook: return ("splash", 0.06, 10, 1.3); case .potter: return ("splash", 0.05, 8, 1.5); case .herder: return ("splash", 0.09, 46, 1.6); default: return doing.contains("bag") || doing.contains("leather") ? ("stepgrass", 0.06, 14, 2) : ("stepgrass", 0.05, 16, 1.9) }
        case "Rod": return ("splash", 0.08, 5, 1)
        case "Gather", "Pick": return ("stepgrass", 0.10, 26, 1.5)
        case "Drive": return nil
        default: return nil }
    }

    // MARK: Voices

    private var turnOf: [SIMD2<Int32>: Float] = [:]
    private func speak(_ v: View, _ who: CityCrowd.Heard?, _ list: [CityCrowd.Heard], _ e: Int, _ hour: Float, _ dt: Float, _ shots: inout [Shot], _ voices: inout [UInt64: SIMD3<Float>], now: (Float) -> Bool) {
        for k in quiet.keys { quiet[k]! -= dt }; for k in turnOf.keys { turnOf[k]! -= dt }; if quiet.count > 200 { quiet = quiet.filter { $0.value > 0 } }; if turnOf.count > 200 { turnOf = turnOf.filter { $0.value > 0 } }
        func say(_ h: CityCrowd.Heard, _ manner: CityTongue.Manner, _ g: Float, _ near: Float, pause: ClosedRange<Float>, at: SIMD3<Float>? = nil, room: Bool = false) -> Float {
            if quiet[h.key] ?? 0 > 0 { return 0 }; let wait = manner == .lecture && who?.id == h.id
            guard let b = CityTongue.shared.says(.init(key: h.key, female: h.female, child: h.child, elder: h.elder), manner) else { quiet[h.key] = wait ? 0.1 : 0.5; return 0 }
            let long = Float(b.frameLength) / Float(SoundEngine.rate); quiet[h.key] = long + r(pause.lowerBound, pause.upperBound); shots.append(Shot(sound: "voice", at: at ?? m(h.pos) + SIMD3(0, h.child ? 1.1 : 1.55, 0), gain: g, near: near, buffer: b, voice: h.key, pair: room)); return long
        }
        var talking = 0
        for h in ([who].compactMap { $0 } + list.filter { $0.id != who?.id }) where !h.inside {
            let d = simd_distance(m(h.pos), ears.at), mine = h.id == who?.id; voices[h.key] = m(h.pos) + SIMD3(0, h.child ? 1.1 : 1.55, 0); if d > 20 * ears.reach || talking > 6 { continue }
            let doing = h.act?.doing ?? "", teaches = h.trade == .teacher && (h.pupils || doing.contains("teach") || doing.contains("lesson"))
            if teaches { _ = say(h, .lecture, 0.62, 3.4, pause: 0.5...1.9); talking += 1; continue }
            if h.trade == .entertainer, !h.clip.hasPrefix("Walk") { _ = say(h, .lecture, 0.5, 3, pause: 0.4...1.6); talking += 1; continue }
            if h.cheer || (h.child && h.clip == "Run") { talking += 1; if r() < dt * 0.35 { if r() < 0.3 { shots.append(Shot(sound: "laughkid", at: m(h.pos) + SIMD3(0, 1, 0), gain: 0.28, near: 3.5, rate: r(0.95, 1.1))) } else { _ = say(h, .child, 0.42, 3, pause: 1...6) } }; continue }
            if h.trade == .trader, !h.clip.hasPrefix("Walk"), r() < dt * 0.30 { _ = say(h, .hawk, 0.55, 3.4, pause: 4...14); talking += 1; continue }
            // People who stand together take turns.
            if h.clip == "Talk" { let g = SIMD2<Int32>(Int32(floorf(h.pos.x / (2.2 * cityMetre))), Int32(floorf(h.pos.z / (2.2 * cityMetre)))); talking += 1; if turnOf[g] ?? 0 <= 0, r() < (mine ? dt * 2 : dt * 1.1) { let s = say(h, .chat, mine ? 0.50 : 0.42, 2.6, pause: 1.2...4); if s > 0 { turnOf[g] = s + r(0.15, 1.1) } else if r() < 0.04 { shots.append(Shot(sound: h.female ? "laughwoman" : "laughman", at: m(h.pos) + SIMD3(0, 1.5, 0), gain: 0.25, near: 2.6)) } }; continue }
            if !h.child, r() < dt * 0.008 { shots.append(Shot(sound: "cough", at: m(h.pos) + SIMD3(0, 1.5, 0), gain: 0.25, near: 2.5, rate: h.female ? 1.2 : 1)) }
            // Whoever is followed calls out a word to people they pass.
            if mine, h.clip.hasPrefix("Walk"), r() < dt * 0.25, list.contains(where: { $0.id != h.id && !$0.child && simd_distance($0.pos, h.pos) < 2.5 * cityMetre }) { _ = say(h, .order, 0.36, 2.4, pause: 8...20) }
        }
        if let h = who, h.inside, !h.home {
            if h.trade == .teacher { _ = say(h, .lecture, 0.60, 3.4, pause: 0.5...1.9, at: ears.at + SIMD3(0, -0.1, 0), room: true) }
            else if h.child { _ = say(teacher(h), .lecture, 0.50, 3.4, pause: 0.5...2.0, at: ears.at + SIMD3(sinf(ears.yaw), 0.3, cosf(ears.yaw)) * 4, room: true) }
            else if h.trade == .priest { _ = say(h, .prayer, 0.46, 3, pause: 1...3, at: ears.at + SIMD3(0, -0.1, 0), room: true) }
            else if r() < dt * 0.22 { _ = say(r() < 0.5 ? h : teacher(h), .chat, 0.40, 2.6, pause: 3...9, at: ears.at + SIMD3(r(-2, 2), 0, r(-2, 2)), room: true) }
        } else if let h = who, h.inside, hour > 6.5, hour < 21.5, r() < dt * 0.14 { var q = h; if r() < 0.5 { q = teacher(h); q.child = r() < 0.35 }; _ = say(q, q.child ? .child : .chat, 0.38, 2.4, pause: 3...10, at: ears.at + SIMD3(r(-2, 2), 0, r(-2, 2)), room: true) }
    }
    /// Another voice in the same room.
    private func teacher(_ h: CityCrowd.Heard) -> CityCrowd.Heard { var q = h; q.key = h.key ^ 0x5A5A_5A5A; q.child = false; q.female = h.key & 64 == 0; q.elder = false; return q }

    // MARK: Behind walls

    private func indoors(_ v: View, _ h: CityCrowd.Heard, _ e: Int, _ hour: Float, cold: Bool, dark: Bool, _ beds: inout [SoundEngine.Bed], _ room: (String, Float, SIMD3<Float>, Float, Float) -> Void, _ now: (Float) -> Bool) {
        func bed(_ s: String, _ g: Float, rate: Float = 1) { beds.append(Bed(id: "in:" + s, sound: s, at: ears.at + SIMD3(1.5, 0, 1.5), gain: g, rate: rate, near: 4)) }
        func one(_ s: String, _ g: Float, _ n: Float, _ k: Float = 1) { if now(n) { room(s, g, SIMD3(r(-3, 3), r(-1, 0.5), r(-3, 3)), k, 0) } }
        if h.home {
            if e < 10, cold || dark { bed("fire", 0.16) }; if hour > 22 || hour < 5.5 { one("woodcreak", 0.06, 1.5); return }; one("pots", 0.16, 5); one("woodcreak", 0.10, 4); one("stepwood", 0.035, 14); if e < 11 { one("baby", 0.16, 0.5) }; if e >= 8 { bed("clock", 0) }; return
        }
        if h.child || h.trade == .teacher { bed("class", h.trade == .teacher ? 0.09 : 0.11); one("woodcreak", 0.08, 5); one("cough", 0.10, 1.2, 1.3); if e >= 6 { one("handbell", 0.14, 0.3) }; return }
        switch h.trade {
        case .factoryHand: bed(e >= 12 ? "hum" : "factory", 0.34); one("clank", 0.24, 20); if e >= 9 { one("ratchet", 0.14, 4) }
        case .weaver: bed(e >= 9 ? "loom" : "fire", e >= 9 ? 0.30 : 0.04); one("plank", 0.16, 40, 1.4)
        case .printer: bed(e >= 7 ? "press" : "fire", e >= 7 ? 0.26 : 0.04); one("plank", 0.14, 12)
        case .priest: one("handbell", 0.18, 2); one("stepstone", 0.025, 8, 0.9)
        case .shopkeeper: bed("cafe", 0.08); one("handbell", 0.16, 2, 1.3); one("plank", 0.10, 6); one("stepwood", 0.03, 20)
        case .driver: bed(e < 11 ? "oldcar" : "car", 0.30); one("horn", 0.12, 1)
        case .cook: bed("fire", 0.12); one("pots", 0.24, 24)
        case .smith, .mechanic: bed("fire", 0.16); one("anvil", 0.34, 40)
        case .scientist, .technician: bed("hum", e >= 11 ? 0.06 : 0.03); one("pots", 0.06, 3, 1.5); one("clank", 0.06, 3, 1.4)
        default: bed("cafe", 0.05); one("stepwood", 0.025, 10); one("plank", 0.06, 5, 1.3) }
    }

    // MARK: All around

    /// Trees near the listener, where birds sit: place, and whether it is a full-grown one.
    private func trees(_ w: CityWorld, _ p: SIMD2<Float>, _ reach: Float) -> [(SIMD3<Float>, Bool)] {
        var out: [(SIMD3<Float>, Bool)] = []; for (k, all) in w.trees.enumerated() { guard let kind = CityTreeKind(rawValue: k), !kind.isCrop || kind.isOrchard, kind != .grass else { continue }; let step = max(1, all.count / 1500); for i in stride(from: 0, to: all.count, by: step) { let q = all[i].posScale; if q.w > 0, simd_distance(SIMD2(q.x, q.z), p) < 1.5 * reach { out.append((SIMD3(q.x, q.y + kind.height * 0.7, q.z), kind != .bush)); if out.count >= 60 { return out } } } }
        return out
    }
    private func surroundings(_ v: View, _ e: Int, hour: Float, sun: CityHours.Sun, day: Bool, dark: Bool, wet: Float, snowy: Bool, here: SIMD3<Float>, high: Float, who: CityCrowd.Heard?) -> [SoundEngine.Bed] {
        let w = v.world, l = w.input.layout, flat = SIMD2(here.x, here.z), pop = Float(v.snap.population), warm = v.snap.temperatureC; var out: [Bed] = []
        func bed(_ s: String, _ g: Float, at: SIMD3<Float>? = nil, near: Float = 8, rate: Float = 1, id: String? = nil, dull: Float = 0) { if g > 0.003 { out.append(Bed(id: id ?? s, sound: s, at: at, gain: g, rate: rate, near: near, dull: dull)) } }
        func place(_ p: SIMD2<Float>, _ y: Float = 1.5) -> SIMD3<Float> { SIMD3(p.x, w.ground.height(p), p.y) / cityMetre + SIMD3(0, y, 0) }
        // Wind, rain and storm.
        let c = v.snap.condition, gale: Float = c == .cyclone ? 1 : c == .blizzard ? 0.9 : c == .thunderstorm ? 0.6 : c == .heavyRain ? 0.35 : 0, open: Float = [.desert, .tundra, .alpine, .iceCap, .grassland, .savanna].contains(v.biome) ? 1 : 0.55
        bed(snowy ? "windcold" : "wind", (0.030 + 0.07 * gale) * open + 0.07 * high + 0.02 * gale); if gale > 0.5 { bed("storm", 0.16 * gale) }; if wet > 0 { bed(wet > 0.5 ? "rain" : "rainlight", 0.06 + 0.17 * wet) }
        // Birds by day, crickets and frogs by night.
        let green = min(1, Float(woods.count) / 24), mild = warm > 2, calm = 1 - min(1, wet * 1.1)
        if v.biome == .rainforest { bed(dark ? "junglenight" : "jungle", 0.13 * (0.4 + 0.6 * green) * (1 - 0.7 * wet)) }
        else { if day, mild { let s: Float = v.snap.season == .spring ? 1.3 : v.snap.season == .summer ? 1 : v.snap.season == .autumn ? 0.55 : 0.15; bed("birds", 0.10 * green * s * calm * (1 - 0.5 * high)) }; if dark || hour > sun.set - 0.5, warm > 11 { bed("crickets", 0.085 * calm * (pop > 50_000 ? 0.5 : 1) * (1 - 0.6 * high)) } }
        if let s = l.shore { let d = -s.distance(flat) / cityMetre, u = simd_dot(flat, s.along)
            var best = (SIMD2<Float>.zero, Float(1e9)); for k in -14...14 { let q = s.point(u + Float(k) * 0.18, out: 0.02), x = simd_distance(q, flat); if x < best.1 { best = (q, x) } }; let p = SIMD3(best.0.x, s.level, best.0.y) / cityMetre
            if s.kind == 2 { let wild = 1 + gale * 1.2; bed("sea", 0.28 * wild, at: p + SIMD3(s.outward.x, 0, s.outward.y) * 25, near: 45); if d < 90 { bed("seaclose", 0.26 * wild, at: p, near: 9) } } else { bed("river", 0.26, at: p, near: 13); if d < 45 { bed("brook", 0.12, at: place(s.point(u + 0.25), 0), near: 5) } }
            if s.kind == 1, dark, warm > 12, wet < 0.8 { bed("frogs", 0.13, at: p, near: 12) }
            if let h = w.harbour, let b = h.boats.min(by: { simd_distance(h.place($0, v.time).0, flat) < simd_distance(h.place($1, v.time).0, flat) }) { let q = h.place(b, v.time).0, x = SIMD3(q.x, s.level, q.y) / cityMetre; bed("lap", 0.16, at: x, near: 6); if e < 9 { bed("creak", 0.15, at: x + SIMD3(0, 2, 0), near: 6) } } }
        // The murmur of people, where they are, and as many as there are.
        let folk = near.filter { !$0.child }, kids = near.filter { $0.child && ($0.clip == "Run" || $0.cheer) }; func middle(_ a: [CityCrowd.Heard]) -> SIMD3<Float> { a.reduce(SIMD3<Float>.zero) { $0 + $1.pos } / Float(max(a.count, 1)) / cityMetre + SIMD3(0, 1.5, 0) }
        let many = Float(folk.count); if many > 3 { bed(pop > 20_000 ? "crowd" : "folk", min(0.15, 0.012 * many) * (1 - 0.4 * wet), at: middle(folk), near: 9 + many * 0.5, dull: 4) }
        if kids.count > 1 { bed("kids", min(0.16, 0.05 * Float(kids.count)), at: middle(kids), near: 7) }
        if l.markets, hour > max(7, sun.rise + 1), hour < 16, let s = w.plan.stalls.min(by: { simd_distance($0.0, flat) < simd_distance($1.0, flat) }) { bed("market", 0.20 * (1 - 0.6 * wet), at: place(s.0), near: 11) }
        if let p = w.plan.pupils.min(by: { simd_distance($0.0, flat) < simd_distance($1.0, flat) }), hour > 9, hour < 14, wet < 0.3 { bed("class", 0.06, at: place(p.0, 1), near: 4) }
        // Fires, kilns and machines at work.
        for (i, s) in w.plan.sites.enumerated() where simd_distance(s.pos, flat) < 120 * cityMetre * ears.reach { let p = place(s.pos, 1), at = hour > sun.rise && hour < 19; switch s.kind {
            case .smithy, .pottery, .bakery: if at || s.kind == .bakery { bed("fire", 0.17, at: p, near: 3, id: "fire\(i)") }
            case .cooking: bed("fire", 0.17, at: p, near: 3, id: "fire\(i)")
            case .printing where e >= 7 && at: bed("press", 0.16, at: p, near: 4, id: "press\(i)")
            case .weaving where e >= 9 && at: bed("loom", 0.14, at: p, near: 4, id: "loom\(i)")
            case .servers: bed("hum", 0.07, at: p, near: 4, id: "hum\(i)")
            case .kiosk where at: bed("cafe", 0.12, at: p, near: 5, id: "cafe\(i)")
            case .pen where !dark: bed("farmyard", 0.12, at: p, near: 7, id: "yard\(i)")
            default: break } }
        // The town as a whole.
        let busy: Float = dark ? 0.35 : 1, size = min(1, max(0, (log10f(max(pop, 1)) - 2.6) / 2.6)), street = l.streets.isEmpty ? 9 : w.roadDistance(flat), inTown = simd_length(flat) < l.radius * max(0.4, l.builtExtentFraction) * 1.1 ? Float(1) : 0.4
        if size > 0 { switch e { case 3...8: bed("oldstreet", 0.10 * size * busy * inTown); case 9: bed("oldstreet", 0.11 * size * busy * inTown); bed("factory", 0.07 * size * (dark ? 0.2 : 1) * inTown, dull: 10); case 10: bed("cars30", 0.13 * size * busy * inTown); case 11...: if v.snap.carsAllowed { bed("traffic", 0.10 * size * busy * inTown * (street < 0.3 ? 1 : 0.6)); bed("hum", 0.08 * size * inTown) }; default: break } }
        if e >= 2, e < 10, size > 0.15, !dark, street < 0.25 { bed("wagon", 0.05 * size, at: place(flat + SIMD2(1.1, 0.6), 1), near: 12) }
        // Bees over what is in flower.
        if day, warm > 17, wet == 0, let b = woods.first(where: { !$0.1 }), simd_distance(b.0, here) < 0.5 { bed("bees", 0.06, at: m(b.0), near: 2) }
        return out
    }
}
