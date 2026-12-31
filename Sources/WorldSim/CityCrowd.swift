import Foundation
import Metal
import simd

/// The people of one city: who they are, what they wear and where they are right now.
final class CityCrowd {
    private enum Role { case walker(street: Int, side: Float, dir: Float, phase: Float, lane: Float), spot(CityWorld.Spot), resident(Int), play(center: SIMD2<Float>, along: SIMD2<Float>, size: SIMD2<Float>, phase: Float) }
    private struct Person { var role: Role; var avatar: Int; var speed: Float; var scale: Float; var seed: Float; var skin: SIMD4<Float>; var hair: SIMD4<Float>; var cloth: SIMD4<Float>; var cloth2: SIMD4<Float>; var look: CityFashion.Look? = nil; var child = false; var cheer = false; var nerve: Float = 0; var umbrella: [SIMD4<Float>]? = nil }
    struct Draw { var avatar: CityAvatar; var lod: Int; var first: Int; var count: Int; var wear: CityGarment? = nil; var palette: MTLBuffer? = nil }
    private struct Worn: Hashable { var what: ObjectIdentifier, raised: Bool }
    struct State { var pos: SIMD3<Float>; var yaw: Float; var clip: String; var time: Float; var travelled: Float }

    let cast: [String]
    private var people: [Person] = [], pose: String?
    private let world: CityWorld, layout: CityMapLayout
    var count: Int { people.count }
    /// How hard it rains as the town feels it (0 dry … 1 downpour), trailing the sky a little so that nobody comes or goes in a crowd.
    private var rain: Float = -1, umbrellaKind: CityUmbrella?
    private(set) var outside = 0, sheltered = 0

    init(world w: CityWorld, climate: CityWardrobe.Climate) {
        world = w; layout = w.input.layout
        let pop = w.input.population, seed = layout.seed
        let grown = CityWardrobe.cast(climate, seed: seed), kids = climate.lineup ? [] : CityWardrobe.children(climate); cast = grown + kids; let east = CityWardrobe.east(climate)
        var rng = SplitMix64(seed: seed ^ 0x4352_4F57_44)
        let limit = Int(min(420, 26 + powf(Float(max(pop, 20)), 0.56)))
        let lengths = layout.streets.map { $0.length * ($0.kind >= 2 ? 2.0 : 1.0) }, total = max(lengths.reduce(0, +), 0.01)
        var roles: [Role] = layout.residents.indices.prefix(limit / 3).map { .resident($0) }
        var spots = w.spots; for i in stride(from: spots.count - 1, to: 0, by: -1) { spots.swapAt(i, Int(rng.next() % UInt64(i + 1))) }
        spots = spots.filter { $0.lift > 0 } + spots.filter { $0.lift <= 0 }     // someone is always waiting for the train
        roles += spots.prefix(max(6, limit * 2 / 5)).map { .spot($0) }
        while roles.count < limit, !grown.isEmpty {
            var x = rng.nextFloat() * total, si = 0; while si < lengths.count - 1, x > lengths[si] { x -= lengths[si]; si += 1 }
            if layout.streets.isEmpty { break }
            roles.append(.walker(street: si, side: rng.nextFloat() < 0.5 ? 1 : -1, dir: rng.nextFloat() < 0.5 ? 1 : -1, phase: rng.nextFloat() * 2, lane: rng.nextFloat()))
        }
        guard !grown.isEmpty else { return }
        var deck: [Int] = []
        for r in roles {
            if deck.isEmpty { deck = Array(grown.indices); for i in stride(from: deck.count - 1, to: 0, by: -1) { deck.swapAt(i, Int(rng.next() % UInt64(i + 1))) } }
            let a = deck.removeLast(), look = CityWardrobe.dress(cast[a], climate, &rng)
            var worn = CityWardrobe.fashion(cast[a], climate, east, skin: look.skin, &rng); if case .spot(let q) = r, q.kind == 2 { worn?.wear.seated = true; worn?.wear.cloak = 0; if worn?.wear.shells.isEmpty == true { worn?.wear.seated = false } }
            people.append(Person(role: r, avatar: a, speed: 0.0285 + 0.0085 * rng.nextFloat(), scale: 0.94 + 0.10 * rng.nextFloat(), seed: rng.nextFloat() * 60, skin: look.skin, hair: look.hair, cloth: look.cloth, cloth2: look.cloth2, look: worn))
        }
        defer { prepareForRain(climate, east) }
        guard !kids.isEmpty else { return }
        // Children: some walk beside a parent, some stand with grown-ups who talk, the rest run about together.
        func child(_ role: Role, speed: Float, seed: Float, like parent: Person? = nil, cheer: Bool = false) {
            var k = grown.count + Int(rng.nextFloat() * Float(kids.count)); k = min(k, cast.count - 1); var o = CityWardrobe.dress(cast[k], climate, &rng); if let q = parent { o.skin = CityWardrobe.tint(cast[k], like: q.skin, of: cast[q.avatar]) }
            people.append(Person(role: role, avatar: k, speed: speed, scale: 0.68 + 0.30 * rng.nextFloat(), seed: seed, skin: o.skin, hair: o.hair, cloth: o.cloth, cloth2: o.cloth2, look: CityWardrobe.fashion(cast[k], climate, east, skin: o.skin, &rng), child: true, cheer: cheer))
        }
        let young = Int(Float(people.count) * (climate.era < 9 ? 0.34 : climate.era < 11 ? 0.28 : 0.20) + 0.5), parents = people; var left = young
        for i in parents.indices where left > young / 2 {
            guard case .walker(let si, let side, let dir, let phase, _) = parents[i].role, rng.nextFloat() < 0.55 else { continue }
            var p = parents[i]; p.role = .walker(street: si, side: side, dir: dir, phase: phase, lane: 0.05); people[i] = p
            child(.walker(street: si, side: side, dir: dir, phase: phase + 0.004, lane: 0.95), speed: p.speed, seed: rng.nextFloat() * 60, like: p); left -= 1
        }
        for i in parents.indices where left > young / 3 { if case .spot(let s) = parents[i].role, s.kind == 1, s.lift <= 0, rng.nextFloat() < 0.5 { let y = s.yaw + 1.25, q = s.pos + SIMD2(sinf(y), cosf(y)) * 0.013; child(.spot(.init(pos: q, yaw: s.yaw + 0.5, kind: 0)), speed: 0, seed: rng.nextFloat() * 60, like: parents[i]); left -= 1 } }
        let streets = layout.streets.indices.filter { layout.streets[$0].length > 0.5 && layout.streets[$0].kind < 2 }, open = streets.isEmpty ? layout.streets.indices.filter { layout.streets[$0].length > 0.5 } : streets
        while left > 0, !open.isEmpty {
            // On the pavement, or in the road itself where it is still a dirt lane.
            let s = layout.streets[open[min(open.count - 1, Int(rng.nextFloat() * Float(open.count)))]], a = s.sample(0.2 + 0.6 * rng.nextFloat()), n = SIMD2(-a.tangent.y, a.tangent.x) * (rng.nextFloat() < 0.5 ? 1 : -1), mud = s.surfaceLevel(development: w.input.development) == 0
            let off = mud ? edge(s) * 0.35 : edge(s) + w.sidewalk * 0.60, wide = mud ? edge(s) * 0.40 : w.sidewalk * 0.22, c = a.pos + n * off, size = SIMD2(0.07 + 0.05 * rng.nextFloat(), max(wide, 0.012)), group = min(left, 2 + Int(rng.nextFloat() * 4)), t0 = rng.nextFloat() * 6
            for k in 0..<group { if k == 3 || (k == 2 && rng.nextFloat() < 0.4) { let q = c + a.tangent * size.x * 1.35; child(.spot(.init(pos: q, yaw: atan2f(-a.tangent.x, -a.tangent.y), kind: 0)), speed: 0, seed: rng.nextFloat() * 60, cheer: true) } else { child(.play(center: c, along: a.tangent, size: size, phase: t0 - Float(k) * 0.55), speed: 0.056, seed: rng.nextFloat() * 60) } }
            left -= group
        }
    }

    /// Decides who stays in when it rains and who owns an umbrella. Draws its own lots, so the town is the same people as ever.
    private func prepareForRain(_ c: CityWardrobe.Climate, _ east: Bool) {
        var rng = SplitMix64(seed: layout.seed ^ 0x5241_494E); func r() -> Float { rng.nextFloat() }
        umbrellaKind = CityUmbrella.kind(era: c.era, east: east); let share = CityUmbrella.share(era: c.era, east: east, wealth: c.wealth); var talkers: [(SIMD2<Float>, Float)] = []
        for i in people.indices {
            let p = people[i]; var luck = r(), nerve = r(), seated = false, playing = p.cheer
            switch p.role {
            case .spot(let s):
                seated = s.kind == 2
                if s.kind == 1 || p.child { if let t = talkers.first(where: { simd_distance($0.0, s.pos) < 0.035 }) { nerve = t.1 } else { talkers.append((s.pos, nerve)) } }      // people who talk go in together
            case .play: playing = true
            default: break
            }
            if case .walker(let a, let b, let d, let f, _) = p.role, p.child, let q = people.first(where: { if case .walker(a, b, d, let g, _) = $0.role { return !$0.child && abs(g - f) < 0.005 }; return false }) { people[i].nerve = q.nerve; nerve = q.nerve }      // a child goes where its parent goes
            else {
                // Top hats and full skirts have money; caps, aprons and straw hats have less.
                if let w = p.look?.wear { if [.topHat, .bowler, .fedora, .tricorne, .cloche].contains(w.hat) { luck *= 0.45 } else if [.flatCap, .straw, .cone].contains(w.hat) || w.apron > 0 { luck = min(1, luck * 1.5 + 0.12) } }
                if p.child { luck = min(1, luck * 1.25 + (c.era < 10 ? 0.5 : 0.1)) }
            }
            if playing { nerve = 0.72 + 0.28 * nerve } else if seated { nerve = 0.55 + 0.45 * nerve }
            if let k = umbrellaKind, luck < share, !seated, !playing, p.look?.wear.wrapOnly != true { people[i].umbrella = k.colours(era: c.era, r); if !p.child { nerve *= 0.80 } }
            people[i].nerve = nerve
        }
    }
    /// The part of the people who stay out, from a dry day to a downpour.
    private static func hardy(_ rain: Float) -> Float { let t: [(Float, Float)] = [(0, 1), (0.35, 0.58), (0.70, 0.34), (1, 0.16)]; for i in 1..<4 where rain <= t[i].0 { let (a, b) = (t[i - 1], t[i]); return a.1 + (b.1 - a.1) * max(0, rain - a.0) / (b.0 - a.0) }; return 0.16 }
    private func isOut(_ p: Person) -> Bool { p.nerve <= Self.hardy(rain) }
    /// Lets the rain of the sky reach the street. `dt` < 0 jumps straight to it.
    func weather(rain now: Float, dt: Float) { rain = rain < 0 || dt < 0 ? now : rain + simd_clamp(now - rain, -dt / 14, dt / 14) }

    private func edge(_ s: CityStreet) -> Float { s.width * world.roadScale * 0.5 }
    private func ground(_ p: SIMD2<Float>, _ yaw: Float, _ clip: String, _ t: Float, _ d: Float) -> State { State(pos: SIMD3(p.x, world.ground.height(p) + 0.0002, p.y), yaw: yaw, clip: clip, time: t, travelled: d) }

    private func state(_ p: Person, _ time: Float) -> State {
        switch p.role {
        case .play(let c, let d, let size, let phase):      // chasing round and round
            // A long loop with round ends, run at an even pace.
            let n = SIMD2(-d.y, d.x), h = size.x, r = size.y, bend = Float.pi * r, loop = 4 * h + 2 * bend, walked = time * p.speed; var a = (walked + phase * 0.09).truncatingRemainder(dividingBy: loop); if a < 0 { a += loop }
            let back = a >= loop / 2, f: Float = back ? -1 : 1; if back { a -= loop / 2 }; let q: SIMD2<Float>, v: SIMD2<Float>
            if a < 2 * h { q = d * (a - h) - n * r; v = d } else { let t = (a - 2 * h) / r; q = d * (h + sinf(t) * r) - n * cosf(t) * r; v = d * cosf(t) + n * sinf(t) }
            return ground(c + q * f, atan2f(v.x * f, v.y * f), "Run", 0, walked)
        case .spot(let s): var q = ground(s.pos, s.yaw, p.cheer ? "Cheer" : s.kind == 2 ? "Sit" : s.kind == 1 ? "Talk" : (p.seed > 30 ? "Look" : "Idle"), time + p.seed, 0); q.pos.y += s.lift; return q
        case .walker(let si, let side, let dir, let phase, let lane):
            // Up one pavement, round the end of the street and back down the other.
            let s = layout.streets[si], L = max(s.length, 0.05), walked = time * p.speed + phase * L; var t = walked.truncatingRemainder(dividingBy: 2 * L), d = dir, sd = side
            let mud = s.surfaceLevel(development: world.input.development) == 0, off = mud ? edge(s) * (0.2 + 0.7 * lane) : edge(s) + world.sidewalk * (0.38 + 0.42 * lane)
            let turn: Float = 0.12, back = t >= L; if back { t -= L; d = -d; sd = side }
            var cross = sd; if !s.closed { if t < turn { cross = sd } ; _ = turn } ; cross *= back ? 1 : 1
            let f = d > 0 ? t / L : 1 - t / L, e = 0.02 / L
            func at(_ f: Float) -> SIMD2<Float> { let g = s.closed ? f : min(max(f, 0.0005), 0.9995), a = s.sample(g), b = s.sample(s.closed ? g + e * 0.7 : min(0.9995, g + e * 0.7)); let tan = simd_normalize(a.tangent + b.tangent + 1e-6); return a.pos + SIMD2(-tan.y, tan.x) * off * cross }
            let q = at(f), v = at(f + (d > 0 ? e : -e)) - at(f - (d > 0 ? e : -e)); return ground(q, atan2f(v.x, v.y), "Walk", 0, walked)
        case .resident(let i):
            let r = layout.residents[i], sp = max(p.speed, 0.005), cyc = max(r.length / sp + r.dwellTotal, 1); var t = (time + r.phase * cyc).truncatingRemainder(dividingBy: cyc), before: Float = 0
            func at(_ d: Float) -> SIMD2<Float> { var k = 0; while k < r.cum.count - 2, r.cum[k + 1] < d { k += 1 }; guard k + 1 < r.path.count, k + 1 < r.cum.count else { return r.path.last ?? .zero }; return r.path[k] + (r.path[k + 1] - r.path[k]) * min(1, max(0, (d - r.cum[k]) / max(r.cum[k + 1] - r.cum[k], 1e-5))) }
            func side(_ d: Float) -> (SIMD2<Float>, Float) { let a = at(max(0, d - 0.035)), b = at(min(r.length, d + 0.035)); var v = b - a; let m = simd_length(v); v = m > 1e-5 ? v / m : SIMD2(0, 1); let c = at(d); var best: Float = 9, w: Float = 0; for s in layout.streets { let q = s.distance(to: c); if q < best { best = q; w = edge(s) } }; return (c + SIMD2(-v.y, v.x) * (best < 0.05 ? w + world.sidewalk * (0.35 + 0.4 * r.sway) : 0), atan2f(v.x, v.y)) }
            for st in r.stops { let arrive = st.distance / sp + before; if t >= arrive, t < arrive + st.dwell { let (q, y) = side(st.distance); return ground(q, y + 1.2, st.activity == 1 ? "Talk" : st.activity == 2 ? "Idle" : "Look", t - arrive, 0) }; if t >= arrive + st.dwell { before += st.dwell } }
            t -= before; let d = min(r.length, max(0, t * sp)), (q, y) = side(d); return ground(q, y, "Walk", 0, d)
        }
    }

    /// Person nearest to a point, within `reach`.
    func nearest(_ p: SIMD3<Float>, reach: Float, time: Float) -> Int? {
        var best: Int?, d = reach; for i in people.indices where isOut(people[i]) { let q = state(people[i], time).pos + SIMD3(0, 0.022, 0), k = simd_distance(q, p); if k < d { d = k; best = i } }; return best
    }
    /// Person closest to a view ray (for zooming onto someone).
    func pick(origin: SIMD3<Float>, dir: SIMD3<Float>, time: Float, slack: Float) -> (Int, SIMD3<Float>)? {
        var best: (Int, SIMD3<Float>)?, score: Float = 1
        for i in people.indices where isOut(people[i]) { let q = state(people[i], time).pos + SIMD3(0, 0.024, 0), t = simd_dot(q - origin, dir); if t <= 0 { continue }; let off = simd_distance(q, origin + dir * t) / (0.014 + t * slack); if off < score { score = off; best = (i, q) } }
        return best
    }
    func head(_ i: Int, time: Float) -> (SIMD3<Float>, Float)? { guard people.indices.contains(i) else { return nil }; let s = state(people[i], time), h: Float = (s.clip == "Sit" ? 1.12 : 1.58) * (people[i].child ? 0.80 : 1); return (s.pos + SIMD3(0, h * people[i].scale * cityMetre, 0), s.yaw) }

    /// Fills `out` with this frame's visible people, grouped by avatar and detail level.
    func collect(time: Float, eye: SIMD3<Float>, planes: [SIMD4<Float>], materials: CityMaterials, wait: Bool, sharpness: Float, keep: Int? = nil, into out: inout [CityPersonInstance]) -> [Draw] {
        out.removeAll(keepingCapacity: true); outside = 0; sheltered = 0; if people.isEmpty { return [] }; let avatars = cast.map { CityAvatarStore.shared.avatar($0, materials: materials, wait: wait) }
        var groups: [[CityPersonInstance]] = Array(repeating: [], count: cast.count * 6), dressed: [Worn: (CityAvatar, CityGarment, [[CityPersonInstance]], MTLBuffer?)] = [:]
        for (i, p) in people.enumerated() {
            guard isOut(p) || i == keep else { continue }; outside += 1; let raised = p.umbrella != nil && rain > 0.06 + 0.24 * p.seed / 60; if raised { sheltered += 1 }
            guard let a = avatars[p.avatar] else { continue }; var s = state(p, time); if let pose { s.clip = pose }; let c = s.pos + SIMD3(0, 0.022, 0)
            if planes.contains(where: { simd_dot($0, SIMD4(c, 1)) < -0.045 }) { continue }
            let d = simd_distance(c, eye) * sharpness; if d > 11 { continue }; let lod = d < 0.42 ? 0 : d < 1.5 ? 1 : 2
            guard let clip = a.clips[s.clip] ?? a.clips["Idle"] else { continue }
            var worn: CityGarment?; if var l = p.look { if pose == "Sit", !l.wear.shells.isEmpty { l.wear.seated = true }; guard let g = a.garment(l.wear, wait: wait) else { continue }; worn = g }
            let k = p.scale * cityMetre; var u: Float
            if s.clip == "Walk" || s.clip == "Run" { u = s.travelled / max(clip.stride * k, 0.001) + p.seed } else { u = s.time / max(clip.seconds, 0.1) }; u -= floorf(u)
            let f = u * Float(clip.frames), i0 = min(Int(f), clip.frames - 1), i1 = (i0 + 1) % clip.frames, cs = cosf(s.yaw) * k, sn = sinf(s.yaw) * k
            let m = simd_float4x4(columns: (SIMD4(cs, 0, -sn, 0), SIMD4(0, k, 0, 0), SIMD4(sn, 0, cs, 0), SIMD4(s.pos, 1)))
            // Umbrellas go up one after another as it starts to rain.
            var hold: CityUmbrellaHold?; if raised, s.clip != "Sit", s.clip != "Run", s.clip != "Cheer" { hold = a.umbrellas(wait: wait) }
            let slot = p.avatar * 6 + (hold == nil ? 0 : 3) + lod
            var it = CityPersonInstance(model: m, skin: p.skin, hair: p.hair, cloth: p.cloth, cloth2: p.cloth2, anim: SIMD4(Float(clip.start + i0), Float(clip.start + i1), f - Float(i0), a.clothLuminance))
            if let g = worn, let l = p.look {
                it.cover = g.cover; if a.capped, g.cover.z > 1, g.cover.x > 0 { it.cover.z = 0.01 }; if l.tight { it.legs = g.legs }; if !l.wear.shells.isEmpty { it.cloth = SIMD4(l.sleeve, 0.95 + (l.bareArms ? 2 : 0) + (l.bareLegs ? 4 : 0)); it.cloth2 = SIMD4(l.legs, l.wear.wrapOnly ? 0.0 : (l.split == nil ? g.cover.x + 0.12 : g.knee)) }
                groups[slot].append(it)
                it.cloth = l.main; it.cloth2 = l.second; it.skin = l.trim; it.hair = l.top; it.cover = .zero; it.legs = .zero
                dressed[Worn(what: ObjectIdentifier(g), raised: hold != nil), default: (a, g, [[], [], []], hold?.palette)].2[lod].append(it)
            } else { groups[slot].append(it); it.cover = .zero; it.legs = .zero }
            if let h = hold, let c = p.umbrella, let k = umbrellaKind {
                (it.cloth, it.cloth2, it.skin, it.hair) = (c[0], c[1], c[2], c[3]); let g = h.meshes[k.rawValue]
                dressed[Worn(what: ObjectIdentifier(g), raised: true), default: (a, g, [[], [], []], h.palette)].2[lod].append(it)
            }
        }
        var draws: [Draw] = []; for (g, list) in groups.enumerated() where !list.isEmpty { let a = avatars[g / 6]!; draws.append(Draw(avatar: a, lod: g % 3, first: out.count, count: list.count, palette: g % 6 >= 3 ? a.umbrellas(wait: false)?.palette : nil)); out += list }
        for (_, d) in dressed { for (l, list) in d.2.enumerated() where !list.isEmpty { draws.append(Draw(avatar: d.0, lod: l, first: out.count, count: list.count, wear: d.1, palette: d.3)); out += list } }
        return draws
    }
    /// Dev tool: every avatar in a row, as scanned or in the clothes of this city's age.
    func lineup(at o: SIMD2<Float>, dressed: Bool = false, clip: String? = nil) {
        func place(_ i: Int) -> Role { .spot(.init(pos: o + SIMD2(Float(i % 10) * 0.024 - 0.108, -Float(i / 10) * 0.05), yaw: 0, kind: 0)) }
        pose = clip
        if dressed { let men = people.filter { !$0.child && !cast[$0.avatar].contains("Female") }, women = people.filter { !$0.child && cast[$0.avatar].contains("Female") }, kids = people.filter(\.child); people = (Array(kids.prefix(7)) + men.prefix(10) + women.prefix(13)).enumerated().map { var p = $1; p.nerve = 0; p.role = place($0 < 7 ? $0 : $0 < 17 ? $0 + 3 : $0 + 3); return p }; return }
        people = cast.indices.map { i in Person(role: place(i), avatar: i, speed: 0, scale: 1, seed: 0, skin: SIMD4(1, 1, 1, 0.2), hair: SIMD4(1, 1, 1, 1), cloth: .zero, cloth2: .zero) }
    }
}

/// Who lives here and how they dress: skin and hair follow latitude, clothing follows climate and era.
enum CityWardrobe {
    struct Climate { var latitude: Float; var longitude: Float; var biome: Biome; var temperature: Float; var era: Int; var lineup = false; var wealth: Float = 2.4 }
    struct Outfit { var skin: SIMD4<Float>; var hair: SIMD4<Float>; var cloth: SIMD4<Float>; var cloth2: SIMD4<Float> }

    /// 0 = very fair … 1 = very dark, from the strength of the sun where a people has always lived.
    static func melanin(_ c: Climate) -> Float {
        var m = 1.02 - abs(c.latitude) / 56
        if c.biome == .rainforest || c.biome == .savanna { m += 0.06 }
        if c.longitude > 65 || c.longitude < -30 { m = 0.18 + m * 0.52 }      // Asia, Oceania and the Americas vary less with latitude
        return min(1, max(0.03, m))
    }
    static func east(_ c: Climate) -> Bool { c.longitude > 70 && c.longitude < 155 && abs(c.latitude) < 62 }
    static func children(_ c: Climate) -> [String] {
        let all = Set(CityAvatar.all); return ["Female_Child_01", "Female_Child_01", "Male_Child_01", c.temperature < 9 ? "Male_Child_01" : "Male_Child_02"].filter { all.contains($0) } + (c.biome == .desert && all.contains("Female_Child_02") ? ["Female_Child_02"] : [])
    }
    /// Period dress for a scan; the robes of the desert are already right and stay as they are.
    static func fashion(_ name: String, _ c: Climate, _ east: Bool, skin: SIMD4<Float>, _ rng: inout SplitMix64) -> CityFashion.Look? {
        guard !c.lineup, let l = CityAvatar.look[name] else { return nil }; if l.tags.contains("r"), l.tags.contains("h"), c.era >= 2 { return nil }
        guard var o = CityFashion.look(era: c.era, female: name.contains("Female"), child: l.tags.contains("y"), headscarf: l.tags.contains("h") && l.tags.contains("y"), suit: l.tags.contains("b"), climate: c, east: east, rng: &rng) else { return nil }
        let flesh = (CityAvatar.skin[name] ?? .one) * SIMD3(skin.x, skin.y, skin.z), grey = simd_dot(flesh, SIMD3(0.3, 0.6, 0.1)), bare = (grey + (flesh - grey) * 0.70) * 1.12; if o.bareLegs { o.legs = bare; o.tight = true }; if o.bareArms { o.sleeve = bare }
        if o.wear.wrapOnly {
            // Bare torso shell uses skin material kind 9; areolae/nipples use a darker skin slot.
            o.main = SIMD4(bare, 9)
            o.trim = SIMD4(bare.x * 0.70, bare.y * 0.48, bare.z * 0.42, 9)
            o.top = SIMD4(bare, 9)
        }
        return o
    }
    /// The same complexion on another scan.
    static func tint(_ name: String, like s: SIMD4<Float>, of other: String) -> SIMD4<Float> {
        let a = CityAvatar.skin[name] ?? SIMD3(0.45, 0.20, 0.10), b = CityAvatar.skin[other] ?? a, m = simd_clamp(SIMD3(s.x, s.y, s.z) * b / a, SIMD3(repeating: 0.12), SIMD3(4, 4, 4)); return SIMD4(m, a.x * 0.2126 + a.y * 0.7152 + a.z * 0.0722)
    }
    /// The dozen or so scans that fit this place and age.
    static func cast(_ c: Climate, seed: UInt64) -> [String] {
        if c.lineup { return CityAvatar.all }
        let dark = melanin(c), east = c.longitude > 70 && c.longitude < 155 && abs(c.latitude) < 62, dry = c.biome == .desert, cold = c.temperature < 9, hot = c.temperature > 24
        var rng = SplitMix64(seed: seed ^ 0x4341_5354); var scored: [(Float, String, Bool)] = []
        for (n, l) in CityAvatar.look.sorted(by: { $0.key < $1.key }) where CityAvatar.all.contains(n) && !l.tags.contains("y") {
            func t(_ s: Character) -> Bool { l.tags.contains(s) }; var w: Float = 1 + rng.nextFloat() * 0.8
            if c.era < 12, !(t("r") && t("h")) || (c.era < 10 && !dry) { w = t("r") && t("h") ? 0 : n == "Gardener_Male_01" ? 0 : t("h") || n == "Wood_Male_01" ? 0.4 : t("b") && c.era > 9 ? 6 : 3 }      // period clothes go over any scan with a bare head
            else if c.era < 9 {   // before ready-made clothes: the robes and headcloths of the desert
                w = t("r") ? (dry ? 5 : 0) : ["Male_Adult_18", "Gardener_Male_01", "Male_Adult_02", "Female_Adult_02", "Delivery_Male_01", "Male_Adult_08"].contains(n) ? 3 : 0
                if n == "Male_Adult_19" || n == "Male_Adult_21" || n == "Female_Adult_10" { w = dry ? 3.5 : 0 }
                if n == "Female_Adult_02", hot { w = 1 }
            } else if c.era < 10 { w = t("b") || t("w") ? 4 : n == "Female_Adult_15" ? 6 : n == "Female_Adult_02" || n == "Female_Adult_07" || n == "Female_Adult_06" ? 4 : t("r") && dry ? 4 : t("k") && !t("e") ? 1 : 0 }
            else { if t("r"), !dry { w = n == "Female_Adult_15" ? 1.6 : n == "Female_Adult_06" || n == "Male_Adult_15" ? 0.9 : 0 }; if t("r"), dry { w += 3 }; if cold, t("l") || n == "Female_Adult_02" { w = 0.05 } else if cold, n == "Female_Adult_15" { w *= 0.4 }; if hot, t("k"), !t("b") { w *= dry ? 0.1 : 0.2 } }
            if t("e") { w *= east ? 2.4 : 0.5 }
            let native: Float = n == "Male_Adult_12" || n == "Male_Adult_18" ? 0.95 : n == "Male_Adult_04" || n == "Business_Female_01" ? 0.7 : n == "Male_Adult_15" || n == "Male_Adult_19" || n == "Male_Adult_21" || n == "Wood_Male_01" || n == "Business_Male_05" ? 0.5 : 0.22
            w *= max(0.12, 1.25 - abs(native - dark) * 1.5); if l.hair > 0.1, !t("h"), dark > 0.45 { w *= 0.35 }
            scored.append((w, n, n.contains("Female")))
        }
        // Keep men and women balanced.
        let f = scored.filter { $0.2 && $0.0 > 0.1 }.sorted { $0.0 > $1.0 }.prefix(7), m = scored.filter { !$0.2 && $0.0 > 0.1 }.sorted { $0.0 > $1.0 }.prefix(7)
        return (Array(f) + Array(m)).map(\.1)
    }

    private static let tones: [SIMD3<Float>] = [SIMD3(0.62, 0.39, 0.29), SIMD3(0.52, 0.30, 0.205), SIMD3(0.40, 0.215, 0.135), SIMD3(0.27, 0.135, 0.078), SIMD3(0.155, 0.073, 0.040), SIMD3(0.105, 0.049, 0.028), SIMD3(0.074, 0.034, 0.021)]
    static func skinTone(_ m: Float) -> SIMD3<Float> { let x = min(max(m, 0), 1) * Float(tones.count - 1), i = min(Int(x), tones.count - 2); return tones[i] + (tones[i + 1] - tones[i]) * (x - Float(i)) }

    static func dress(_ name: String, _ c: Climate, _ rng: inout SplitMix64) -> Outfit {
        guard !c.lineup, let a = CityAvatar.look[name] else { return Outfit(skin: SIMD4(1, 1, 1, 0.2), hair: SIMD4(1, 1, 1, 1), cloth: .zero, cloth2: .zero) }
        func r(_ a: Float = 0, _ b: Float = 1) -> Float { a + (b - a) * rng.nextFloat() }
        func pick(_ p: [SIMD3<Float>]) -> SIMD3<Float> { p[min(p.count - 1, Int(rng.nextFloat() * Float(p.count)))] * r(0.8, 1.2) }
        func has(_ s: Character) -> Bool { a.tags.contains(s) }
        // Skin and hair.
        let migrant = c.era >= 10 && r() < 0.16, m = migrant ? r(0.05, 1) : melanin(c) + (r() + r() - 1) * 0.16, want = skinTone(m), own = CityAvatar.skin[name] ?? SIMD3(0.45, 0.20, 0.10)
        let mult = simd_clamp(want / simd_max(own, SIMD3(repeating: 0.01)), SIMD3(repeating: 0.12), SIMD3(2.3, 2.3, 2.6)), lum = own.x * 0.2126 + own.y * 0.7152 + own.z * 0.0722
        let age = r(); var hair = SIMD3<Float>(0.012, 0.009, 0.007); if m < 0.34 { let h = r(); hair = h < 0.25 ? SIMD3(0.30, 0.17, 0.075) : h < 0.55 ? SIMD3(0.075, 0.038, 0.018) : h < 0.63 ? SIMD3(0.20, 0.055, 0.018) : SIMD3(0.026, 0.015, 0.009) }; if age > 0.9 || has("o") { hair = SIMD3(0.26, 0.25, 0.24) }
        var hm = simd_min(hair / max(a.hair, 0.006) * 0.9, SIMD3(repeating: 7)); var cl = SIMD4<Float>.zero, c2 = SIMD4<Float>(-1, -1, -1, 0.98)
        let linens = [SIMD3<Float>(0.42, 0.36, 0.26), SIMD3(0.50, 0.46, 0.37), SIMD3(0.28, 0.21, 0.13), SIMD3(0.33, 0.27, 0.19)]
        let dyes: [SIMD3<Float>] = c.era <= 1 ? [SIMD3(0.20, 0.125, 0.07), SIMD3(0.27, 0.18, 0.105), SIMD3(0.13, 0.085, 0.05), SIMD3(0.34, 0.26, 0.17)]
            : c.era <= 3 ? linens + [SIMD3(0.28, 0.085, 0.045), SIMD3(0.34, 0.21, 0.06), SIMD3(0.10, 0.12, 0.15)]
            : c.era <= 5 ? linens + [SIMD3(0.055, 0.085, 0.15), SIMD3(0.22, 0.05, 0.035), SIMD3(0.09, 0.11, 0.05), SIMD3(0.16, 0.10, 0.06)]
            : [SIMD3(0.05, 0.07, 0.13), SIMD3(0.20, 0.035, 0.035), SIMD3(0.06, 0.085, 0.045), SIMD3(0.12, 0.08, 0.05), SIMD3(0.38, 0.33, 0.25), SIMD3(0.035, 0.032, 0.035), SIMD3(0.24, 0.17, 0.06)]
        if c.era < 9 {
            let top = pick(dyes), low = has("r") && r() < 0.6 ? top * r(0.8, 1) : pick(c.era <= 1 ? dyes : linens + [SIMD3(0.10, 0.07, 0.045), SIMD3(0.06, 0.055, 0.05)])
            cl = SIMD4(top, 0.94); c2 = SIMD4(low, r(0.80, 1.02)); if has("h") { hm = pick(linens + dyes) / max(a.hair, 0.01) }
        } else if c.era < 10 {
            let t = pick([SIMD3(0.045, 0.042, 0.042), SIMD3(0.10, 0.075, 0.05), SIMD3(0.05, 0.06, 0.085), SIMD3(0.14, 0.13, 0.12), SIMD3(0.13, 0.035, 0.035), SIMD3(0.07, 0.085, 0.055)]); cl = SIMD4(t, has("b") ? 0.55 : 0.88); c2 = SIMD4(pick([SIMD3(0.05, 0.045, 0.04), SIMD3(0.09, 0.07, 0.05), SIMD3(0.06, 0.06, 0.07)]), 0.98)
        } else if has("r") {
            if has("l") || name.hasPrefix("Male") { let t = pick([SIMD3(0.62, 0.61, 0.58), SIMD3(0.62, 0.61, 0.58), SIMD3(0.48, 0.41, 0.30), SIMD3(0.28, 0.33, 0.38), SIMD3(0.36, 0.34, 0.31)]); cl = SIMD4(t, 0.8); c2 = SIMD4(t, 0.98); hm = SIMD3(repeating: 1) }
            else if has("h") { let t = pick([SIMD3(0.03, 0.03, 0.032), SIMD3(0.06, 0.07, 0.12), SIMD3(0.17, 0.045, 0.06), SIMD3(0.14, 0.15, 0.07), SIMD3(0.26, 0.20, 0.14)]); cl = SIMD4(t, 0.85); c2 = SIMD4(t * 0.8, 0.6); hm = pick([SIMD3(0.03, 0.03, 0.03), SIMD3(0.55, 0.52, 0.47), SIMD3(0.30, 0.12, 0.14), SIMD3(0.12, 0.18, 0.26)]) / max(a.hair, 0.01); if name == "Female_Adult_10" { cl.w = 0; hm = SIMD3(repeating: 1) } }
            else if r() < 0.6 { cl = SIMD4(pick([SIMD3(0.30, 0.05, 0.06), SIMD3(0.10, 0.16, 0.12), SIMD3(0.45, 0.40, 0.33), SIMD3(0.30, 0.22, 0.05)]), 0.8) }
        } else if has("y"), !has("h") {
            cl = SIMD4(pick([SIMD3(0.50, 0.49, 0.47), SIMD3(0.06, 0.11, 0.24), SIMD3(0.36, 0.05, 0.05), SIMD3(0.10, 0.20, 0.12), SIMD3(0.46, 0.31, 0.08), SIMD3(0.42, 0.18, 0.20), SIMD3(0.22, 0.32, 0.42)]), name.contains("Female") ? 0.90 : r() < 0.6 ? 0.80 : 0); c2.w = 0.72
        } else if !has("b"), r() < 0.72 {
            // Same cut, many colours: only the top is re-dyed.
            cl = SIMD4(pick([SIMD3(0.55, 0.54, 0.52), SIMD3(0.045, 0.045, 0.05), SIMD3(0.05, 0.09, 0.20), SIMD3(0.33, 0.04, 0.04), SIMD3(0.10, 0.17, 0.10), SIMD3(0.42, 0.27, 0.07), SIMD3(0.24, 0.32, 0.42), SIMD3(0.20, 0.19, 0.18), SIMD3(0.40, 0.17, 0.17), SIMD3(0.32, 0.26, 0.18)]), 0.82)
            if ["Delivery_Male_01", "Female_Party_02", "Female_Adult_12", "Male_Adult_05", "Male_Adult_12"].contains(name) { cl.w = 0 }
        }
        return Outfit(skin: SIMD4(mult, lum), hair: SIMD4(hm, 1), cloth: cl, cloth2: c2)
    }
}
