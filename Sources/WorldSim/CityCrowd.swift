import Foundation
import Metal
import QuartzCore
import simd

/// The people of one city: who they are, what they wear and where they are right now.
final class CityCrowd {
    private enum Role {
        /// At a post, along a line, or in a field; on a round from home; at work behind a door; at ease in the street; a child at play, or beside its parent.
        case site(Int, Int), post(CityWorkplan.Post), row(CityWorkplan.Row), hunt(CityHunt), field(Int, Int), round(CityTrip), indoors(SIMD2<Float>), spot(CityWorld.Spot), play(center: SIMD2<Float>, along: SIMD2<Float>, size: SIMD2<Float>, phase: Float), beside(Int, Float)
        /// On a swing, in a ring of children, or throwing a ball about: which green, which place, out of how many.
        case swing(Int, Int), ring(Int, Int, Int), ball(Int, Int, Int)
    }
    private struct Person {
        var role: Role; var avatar: Int; var speed: Float; var scale: Float; var seed: Float; var skin: SIMD4<Float>; var hair: SIMD4<Float>; var cloth: SIMD4<Float>; var cloth2: SIMD4<Float>; var look: CityFashion.Look? = nil; var child = false; var cheer = false; var nerve: Float = 0; var umbrella: [SIMD4<Float>]? = nil
        /// Birth and death, and how big they are once grown.
        var life = CityBorn(key: 0, born: 0, dies: .infinity, leaves: .infinity, turn: 0), build: Float = 1, sits = false
        var identity: UInt64? = nil, trade: CityTrade? = nil, winter: CityTrip? = nil, helmet: SIMD3<Float>? = nil
        /// What sets this person's day, and the lot that shares people out between shifts.
        var day = Day.work, roll: Float = 0, shifts: [CityHours.Shift] = []
        /// The front door, and the walk from there to work.
        var home = SIMD2<Float>.zero, way: [SIMD2<Float>] = [], cum: [Float] = [0], pace: Float = 0.032
        /// Where in the day they are: how far along the walk, the place it leads to, and how long they have been at it.
        var phase = Phase.home, d: Float = 0, goal = SIMD2<Float>.zero, clock: Float = 0, walked: Float = 0, face: Float = 0, twist: Float = 0, onRound = false
        /// The feast they go to today.
        var rite: CityRite?
        var total: Float { cum[cum.count - 1] + simd_distance(way.last ?? goal, goal) }
    }
    private enum Day { case work, leisure, school, play(schooled: Bool), with(Int, schooled: Bool) }
    private enum Phase { case home, going, working, leaving }
    struct Draw { var avatar: CityAvatar; var lod: Int; var first: Int; var count: Int; var wear: CityGarment? = nil; var bareArms = false; var palette: MTLBuffer? = nil }
    private struct Worn: Hashable { var what: ObjectIdentifier, raised: Bool }
    struct State { var pos: SIMD3<Float>; var yaw: Float; var clip: String; var time: Float; var travelled: Float; var act: CityAct? = nil; var inside = false; var ox: (SIMD3<Float>, Float)? = nil; var tractor: Float? = nil; var tilt: Float = 0 }

    let cast: [String]
    private var people: [Person] = [], pose: String?
    private let world: CityWorld, layout: CityMapLayout
    var count: Int { people.count }
    /// How hard it rains as the town feels it (0 dry … 1 downpour), trailing the sky a little so that nobody comes or goes in a crowd.
    private var rain: Float = -1, umbrellaKind: CityUmbrella?
    private(set) var outside = 0, sheltered = 0
    var coarse = false      // dev tool: without the close-up detail
    private var era = 0, today = 197.0, latitude = 0.0, hot = false, sun = CityHours.Sun(rise: 0, set: 0), hour: Float = 12, stamp = -Double.infinity,  fields: [CityFieldCrew] = [], crews: [Int] = []
    /// What they hold, wear and herd this frame, by model.
    private(set) var items: [BattleScene.Item] = []

    /// Everyone's birth and death, to carry over into the rebuilt city.
    var lives: [[CityBorn]] { [people.filter { !$0.child }.map(\.life), people.filter(\.child).map(\.life)] }

    init(world w: CityWorld, climate: CityWardrobe.Climate, civil: Double = 0, lives: [[CityBorn]] = []) {
        world = w; layout = w.input.layout; latitude = Double(climate.latitude); hot = climate.temperature > 26
        let pop = w.input.population, seed = layout.seed
        let grown = CityWardrobe.cast(climate, seed: seed), kids = climate.lineup ? [] : CityWardrobe.children(climate); cast = grown + kids; let east = CityWardrobe.east(climate)
        var rng = SplitMix64(seed: seed ^ 0x4352_4F57_44)
        let limit = Int(min(420, 38 + powf(Float(max(pop, 20)), 0.56)))
        var hands: [(Role, CityTrade, CityTrip?)] = []; func r01() -> Float { rng.nextFloat() }
        era = min(13, max(layout.foundingEra, Int(w.input.development))); let smith = CityRoundsmith(w), census = CityJobs.census(layout: layout, era: era, population: pop); var have: [CityTrade: Int] = [:], homes: [Int: SIMD2<Float>] = [:], off: Set<Int> = []
        func take(_ r: Role, _ t: CityTrade, _ o: CityTrip? = nil) { hands.append((r, t, o)); have[t, default: 0] += 1 }
        func pace() -> Float { 0.0285 + 0.0085 * rng.nextFloat() }
        if climate.lineup { hands = (0..<8).map { _ in (.spot(.init(pos: .zero, yaw: 0, kind: 0)), .clerk, nil) } }
        else {
            // Every workplace is manned first, then the fields; the rest go about their trade on foot, and some take their ease.
            var stallsLeft = max(3, limit * 7 / 100), left = limit * 40 / 100
            for (k, q) in w.works.enumerated() { let n = min(q.hands, max(2, left * 2 / 3)); for j in 0..<n where left > 0 { let h = j == n - 1 ? q.hands - 1 : j; take(.site(k, h), q.trade(h)); left -= 1 } }
            for p in w.plan.posts.shuffledStably(seed).enumerated().sorted(by: { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }).map(\.element) where left > 0 { if p.trade == .trader { if stallsLeft == 0 { continue }; stallsLeft -= 1 }; left -= 1; take(.post(p), p.trade) }; for q in w.plan.rows { take(.row(q), q.trade) }; for q in w.plan.hunts { take(.hunt(q), .hunter) }
            fields = zip(layout.farms, w.fieldShapes).map { CityFieldCrew(farm: $0, crop: layout.crops.isEmpty ? "Wheat" : layout.crops[$0.crop % layout.crops.count], era: era, shape: $1) }
            crews = layout.farms.map { min(CityFieldCrew.size($0, era: era), max(1, limit * 26 / 100 / max(1, layout.farms.count))) }
            for (i, n) in crews.enumerated() { for j in 0..<n { take(.field(i, j), .farmer, j == 0 ? nil : smith.trip(for: r01() < 0.5 ? .woodcutter : .farmer, home: smith.home(r01), farm: i, speed: pace(), r01)) } }
            var spots = w.spots; for i in stride(from: spots.count - 1, to: 0, by: -1) { spots.swapAt(i, Int(rng.next() % UInt64(i + 1))) }; let holy = Array(spots.filter { $0.kind >= 3 }.prefix(max(2, limit / 12))); let lead = spots.filter(\.first).prefix(limit / 4), led = Set(lead.map(\.pos)); spots = spots.filter { !led.contains($0.pos) }; let high = spots.filter { $0.lift > 0 }; spots = lead + high.prefix(max(3, limit / 7)) + holy + spots.filter { $0.lift <= 0 && $0.kind < 3 } + high.dropFirst(max(3, limit / 7))     // someone is always waiting for the train
            let ease = min(spots.count, max(4, limit * (era < 9 ? 18 : 32) / 100, lead.count + limit * 8 / 100)), total = Float(limit)
            var tries = 0; while hands.count < limit - ease, tries < limit * 4 {      // the trade furthest below its share is next
                tries += 1; guard let t = census.max(by: { $0.share * total - Float(have[$0.trade] ?? 0) < $1.share * total - Float(have[$1.trade] ?? 0) })?.trade else { break }
                let farm = layout.farms.isEmpty ? nil : Int(r01() * Float(layout.farms.count) * 0.999); if CityRoundsmith.indoors(t, era: era), r01() > (era < 9 ? 0.15 : 0.34) { let h = smith.home(r01).0; if let q = smith.workplace(t, near: h, r01) { homes[hands.count] = h; take(.indoors(q), t); continue } }
                if CityRoundsmith.indoors(t, era: era), let q = smith.errand(home: smith.home(r01), speed: pace(), r01) { off.insert(hands.count); take(.round(q), t); continue }
                if let q = smith.trip(for: t, home: smith.home(r01), farm: farm, speed: pace(), r01) { take(.round(q), t) } else { have[t, default: 0] += max(1, limit / 40) } }
            for q in spots.prefix(max(4, limit - hands.count)) { var x = r01(); let t = census.first { x -= $0.share; return x <= 0 }?.trade ?? census[0].trade; hands.append((.spot(q), t, nil)) }
        }
        guard !grown.isEmpty else { return }
        var deck: [Int] = []
        for (n, (r, trade, winter)) in hands.enumerated() {
            if deck.isEmpty { deck = Array(grown.indices); for i in stride(from: deck.count - 1, to: 0, by: -1) { deck.swapAt(i, Int(rng.next() % UInt64(i + 1))) } }
            // Building was nearly always men's work until lately.
            if case .site = r, era < 12 || n % 6 != 0, let m = deck.lastIndex(where: { !cast[$0].contains("Female") }) { deck.swapAt(m, deck.count - 1) } else if case .site = r, era < 12, let m = grown.indices.filter({ !cast[$0].contains("Female") }).randomElement(using: &rng) { deck.append(m) }
            let a = deck.removeLast(), look = CityWardrobe.dress(cast[a], climate, &rng)
            var worn = CityWardrobe.fashion(cast[a], climate, east, skin: look.skin, &rng); CityJobs.dress(trade, era: era, &worn)
            let low = ["Sit", "Tap", "Craft", "Grind", "Drive"]; var sits = false; switch r { case .spot(let q): sits = q.kind == 2; case .post(let q): sits = low.contains(q.act.clip); case .field(_, let j): sits = j == 0 && era >= 10; default: break }
            if sits { worn?.wear.seated = true; worn?.wear.cloak = 0; if worn?.wear.shells.isEmpty == true { worn?.wear.seated = false } }
            people.append(Person(role: r, avatar: a, speed: 0.0285 + 0.0085 * rng.nextFloat(), scale: 0.94 + 0.10 * rng.nextFloat(), seed: rng.nextFloat() * 60, skin: look.skin, hair: look.hair, cloth: look.cloth, cloth2: look.cloth2, look: worn, trade: trade, winter: winter, helmet: CityJobs.helmet(trade, era: era))); people[n].sits = sits; if case .spot = r { people[n].day = .leisure } else if off.contains(n) { people[n].day = .leisure }; if let h = homes[n] { people[n].home = h }
        }
        defer { populate(civil, lives); prepareForRain(climate, east); settle(smith) }
        guard !kids.isEmpty else { return }
        // Children: some walk beside a parent, some stand with grown-ups who talk, the rest run about together.
        func child(_ role: Role, speed: Float, seed: Float, like parent: Person? = nil, cheer: Bool = false, day: Day) {
            var k = grown.count + Int(rng.nextFloat() * Float(kids.count)); k = min(k, cast.count - 1); var o = CityWardrobe.dress(cast[k], climate, &rng); if let q = parent { o.skin = CityWardrobe.tint(cast[k], like: q.skin, of: cast[q.avatar]) }
            people.append(Person(role: role, avatar: k, speed: speed, scale: 0.68 + 0.30 * rng.nextFloat(), seed: seed, skin: o.skin, hair: o.hair, cloth: o.cloth, cloth2: o.cloth2, look: CityWardrobe.fashion(cast[k], climate, east, skin: o.skin, &rng), child: true, cheer: cheer, day: day))
        }
        /// Few children had lessons before the presses came; later nearly all do.
        let schooling: Float = era < 3 ? 0 : era < 6 ? 0.15 : era < 9 ? 0.40 : 0.95
        let young = Int(Float(people.count) * (climate.era < 9 ? 0.34 : climate.era < 11 ? 0.28 : 0.20) + 0.5), parents = people; var left = young
        for i in parents.indices where left > young / 2 {
            guard case .round = parents[i].role, let t = parents[i].trade, ![.guardian, .police, .hunter, .porter, .courier].contains(t), rng.nextFloat() < 0.45 else { continue }
            child(.beside(i, rng.nextFloat() < 0.5 ? 1 : -1), speed: parents[i].speed, seed: rng.nextFloat() * 60, like: parents[i], day: .with(i, schooled: rng.nextFloat() < schooling)); left -= 1
        }
        for i in parents.indices where left > young / 3 { if case .spot(let s) = parents[i].role, s.kind == 1, s.lift <= 0, rng.nextFloat() < 0.5 { let y = s.yaw + 1.25, q = s.pos + SIMD2(sinf(y), cosf(y)) * 0.013; child(.spot(.init(pos: q, yaw: s.yaw + 0.5, kind: 0)), speed: 0, seed: rng.nextFloat() * 60, like: parents[i], day: .with(i, schooled: false)); left -= 1 } }
        for q in w.plan.pupils where left > 0 { child(.spot(.init(pos: q.0, yaw: q.1, kind: 0)), speed: 0, seed: rng.nextFloat() * 60, day: .school); left -= 1 }
        // Behind the school door from nine to two.
        for _ in 0..<Int(Float(left) * schooling * 0.45) { let h = smith.home(r01).0; if let q = smith.workplace(.teacher, near: h, r01) { child(.indoors(q), speed: 0, seed: rng.nextFloat() * 60, day: .school); people[people.count - 1].home = h; left -= 1 } }
        // On the meadow or the playground: swings, a ring, a ball, and a chase; then the parks and the edge of the pasture.
        func playday() -> Day { .play(schooled: rng.nextFloat() < schooling) }
        func chase(_ c: SIMD2<Float>, _ along: SIMD2<Float>, _ size: SIMD2<Float>, _ n: Int) { let t0 = rng.nextFloat() * 6, d = playday(); for k in 0..<min(n, left) { child(.play(center: c, along: along, size: size, phase: t0 - Float(k) * 0.55), speed: 0.056, seed: rng.nextFloat() * 60, day: d); left -= 1 } }
        for (i, g) in w.plan.greens.enumerated() where left > 2 {
            for k in g.swings.indices where left > 0 { child(.swing(i, k), speed: 0, seed: rng.nextFloat() * 60, day: playday()); left -= 1 }
            if g.ball != nil, left >= 4 { let n = min(left, 4 + Int(rng.nextFloat() * 2)), d = playday(); for k in 0..<n { child(.ball(i, k, n), speed: 0, seed: rng.nextFloat() * 60, day: d); left -= 1 } }
            if g.ring != nil, left >= 5 { let n = min(left, 5 + Int(rng.nextFloat() * 3)), d = playday(); for k in 0..<n { child(.ring(i, k, n), speed: 0, seed: rng.nextFloat() * 60, day: d); left -= 1 } }
            if let (c, s) = g.run { chase(g.at(c), SIMD2(cosf(g.yaw), -sinf(g.yaw)), s * cityMetre, 3) }
        }
        for (c, size, y) in w.plan.parks.prefix(2) where left > 3 { let g = rng.nextFloat() * 6.28, q = c + SIMD2(cosf(g), sinf(g)) * size * 0.45; _ = y; chase(q, SIMD2(-sinf(g), cosf(g)), SIMD2(min(0.12, size * 0.3), 0.03), 4) }
        for p in w.plan.pastures.prefix(1) where left > 3 { let d = simd_normalize(SIMD2(-p.y, p.x)); chase(p, d, SIMD2(0.12, 0.04), 4) }
        let streets = layout.streets.indices.filter { layout.streets[$0].length > 0.5 && layout.streets[$0].kind < 2 }, open = streets.isEmpty ? layout.streets.indices.filter { layout.streets[$0].length > 0.5 } : streets
        while left > 0, !open.isEmpty {
            // On the pavement, or in the road itself where it is still a dirt lane.
            let s = layout.streets[open[min(open.count - 1, Int(rng.nextFloat() * Float(open.count)))]], a = s.sample(0.2 + 0.6 * rng.nextFloat()), n = SIMD2(-a.tangent.y, a.tangent.x) * (rng.nextFloat() < 0.5 ? 1 : -1), mud = s.surfaceLevel(development: w.input.development) == 0
            let off = mud ? edge(s) * 0.35 : edge(s) + w.sidewalk * 0.60, wide = mud ? edge(s) * 0.40 : w.sidewalk * 0.22, c = a.pos + n * off, size = SIMD2(0.07 + 0.05 * rng.nextFloat(), max(wide, 0.012)), group = min(left, 2 + Int(rng.nextFloat() * 4)), t0 = rng.nextFloat() * 6, day = Day.play(schooled: rng.nextFloat() < schooling)
            for k in 0..<group { if k == 3 || (k == 2 && rng.nextFloat() < 0.4) { let q = c + a.tangent * size.x * 1.35; child(.spot(.init(pos: q, yaw: atan2f(-a.tangent.x, -a.tangent.y), kind: 0)), speed: 0, seed: rng.nextFloat() * 60, cheer: true, day: day) } else { child(.play(center: c, along: a.tangent, size: size, phase: t0 - Float(k) * 0.55), speed: 0.056, seed: rng.nextFloat() * 60, day: day) } }
            left -= group
        }
    }

    // MARK: Growing up, growing old

    private struct Outfit { var avatar: Int, skin: SIMD4<Float>, hair: SIMD4<Float>, cloth: SIMD4<Float>, cloth2: SIMD4<Float>, look: CityFashion.Look?, old: Bool }
    private var outfits: [String: [Outfit]] = [:], turnOf: [(String, Int)] = [], civil = 0.0, aged = -Double.infinity
    private func slot(_ i: Int) -> UInt64 { let first = people.firstIndex(where: \.child) ?? people.count; return layout.seed &* 0x2545_F491_4F6C_DD1D ^ UInt64(i < first ? i : 100_000 + i - first) }
    private func place(of i: Int) -> CityBorn.Place {
        if people[i].child { return .child }; var heavy = false; if case .site = people[i].role { heavy = true }
        return .grown(era: era, parent: parents.contains(i), heavy: heavy)
    }
    private var parents: Set<Int> = []
    /// Gives everyone an age, and the looks that go with it.
    private func populate(_ day: Double, _ before: [[CityBorn]]) {
        civil = day; var n = [0, 0], count: [String: Int] = [:]; for p in people { if case .with(let q, _) = p.day { parents.insert(q) } }
        for i in people.indices {
            let p = people[i], k = p.child ? 1 : 0; people[i].build = p.scale
            people[i].life = before.count == 2 && n[k] < before[k].count ? before[k][n[k]].next(slot(i), on: day, place(of: i), era: era) : CityBorn.holder(slot(i), on: day, place(of: i), era: era); n[k] += 1
            var site = false; if case .site = p.role { site = true }; let g = p.child ? "child" : "\(p.trade.map { "\($0)" } ?? "")\(p.sits)\(site)"; turnOf.append((g, count[g, default: 0])); count[g, default: 0] += 1
            outfits[g, default: []].append(Outfit(avatar: p.avatar, skin: p.skin, hair: p.hair, cloth: p.cloth, cloth2: p.cloth2, look: p.look, old: CityAvatar.look[cast[p.avatar]]?.tags.contains("o") ?? false))
        }
        for i in people.indices { clothe(i); grow(i) }
    }
    /// Newcomers look like themselves: they take the next set of looks there is for the work they do, grey-haired ones only when they are old enough.
    private func clothe(_ i: Int) {
        let (g, n) = turnOf[i], all = outfits[g]!, ripe = people[i].life.age(civil) >= 50; var o = all[(n + people[i].life.turn) % all.count]
        for k in 0..<all.count { let q = all[(n + people[i].life.turn + k) % all.count]; if !q.old || ripe { o = q; break } }
        people[i].avatar = o.avatar; people[i].skin = o.skin; people[i].hair = o.hair; people[i].cloth = o.cloth; people[i].cloth2 = o.cloth2; people[i].look = o.look; people[i].identity = nil
        if case .with(let q, _) = people[i].day { people[i].skin = CityWardrobe.tint(cast[o.avatar], like: people[q].skin, of: cast[people[q].avatar]) }
    }
    private func grow(_ i: Int) {
        let a = Float(people[i].life.age(civil)); if people[i].child { people[i].scale = 0.68 + 0.30 * min(1.15, max(-0.05, (a - 5.6) / 6.6)); return }
        func ss(_ x: Float, _ y: Float) -> Float { let t = min(1, max(0, (a - x) / (y - x))); return t * t * (3 - 2 * t) }
        people[i].scale = people[i].build * (0.965 + 0.035 * ss(15, 19)) * (1 - 0.035 * ss(48, 82))
    }
    /// Everyone as old as they are today. Who has died, grown up or given up their work makes room for someone else; whoever is followed is let go only by death.
    private func age(to day: Double, held: Int?) {
        civil = day; guard abs(day - aged) > 0.5 else { return }; aged = day
        for i in people.indices {
            if day >= people[i].life.leaves, i != held { people[i].life = people[i].life.next(slot(i), on: day, place(of: i), era: era); clothe(i); for k in people.indices { if case .with(let q, _) = people[k].day, q == i { people[k].skin = CityWardrobe.tint(cast[people[k].avatar], like: people[i].skin, of: cast[people[i].avatar]) } } }
            grow(i)
        }
    }
    /// Dev tool: who lives here, by age.
    var census: String { let a = people.map { $0.life.age(civil) }, kids = zip(people, a).filter(\.0.child).map(\.1), old = zip(people, a).filter { !$0.0.child }.map(\.1).sorted(); return String(format: "%d grown %.0f…%.0f, half under %.0f, over 60: %d · %d children %.1f…%.1f · keys %llx", old.count, old.first ?? 0, old.last ?? 0, old.isEmpty ? 0 : old[old.count / 2], old.filter { $0 > 60 }.count, kids.count, kids.min() ?? 0, kids.max() ?? 0, people.reduce(0 as UInt64) { $0 &+ $1.life.key }) }
    func dead(_ i: Int) -> Bool { people.indices.contains(i) && civil >= people[i].life.dies }
    func tall(_ i: Int) -> Float? { guard people.indices.contains(i), let a = CityAvatarStore.shared.ready(cast[people[i].avatar]) else { return nil }; return a.height * people[i].scale }

    /// Decides who stays in when it rains and who owns an umbrella. Draws its own lots, so the town is the same people as ever.
    private func prepareForRain(_ c: CityWardrobe.Climate, _ east: Bool) {
        var rng = SplitMix64(seed: layout.seed ^ 0x5241_494E); func r() -> Float { rng.nextFloat() }
        umbrellaKind = CityUmbrella.kind(era: c.era, east: east); let share = CityUmbrella.share(era: c.era, east: east, wealth: c.wealth); var talkers: [(SIMD2<Float>, Float, Int)] = []
        for i in people.indices {
            let p = people[i]; var luck = r(), nerve = r(), seated = false, playing = p.cheer
            switch p.role {
            case .spot(let s):
                seated = s.kind == 2
                if s.kind == 1 || p.child { if let t = talkers.first(where: { simd_distance($0.0, s.pos) < 0.035 }) { nerve = t.1; if case .leisure = p.day { company[i] = t.2 } } else { talkers.append((s.pos, nerve, i)) } }      // people who talk come and go together
            case .play: playing = true
            default: break
            }
            if case .beside(let q, _) = p.role { nerve = people[q].nerve }      // a child goes where its parent goes
            else {
                // Top hats and full skirts have money; caps, aprons and straw hats have less.
                if let w = p.look?.wear { if [.topHat, .bowler, .fedora, .tricorne, .cloche].contains(w.hat) { luck *= 0.45 } else if [.flatCap, .straw, .cone].contains(w.hat) || w.apron > 0 { luck = min(1, luck * 1.5 + 0.12) } }
                if p.child { luck = min(1, luck * 1.25 + (c.era < 10 ? 0.5 : 0.1)) }
            }
            if playing { nerve = 0.72 + 0.28 * nerve } else if seated { nerve = 0.55 + 0.45 * nerve }
            if let k = umbrellaKind, luck < share, !seated, !playing, p.helmet == nil, p.look?.wear.wrapOnly != true { people[i].umbrella = k.colours(era: c.era, r); if !p.child { nerve *= 0.80 } }
            people[i].nerve = nerve
        }
    }
    /// The part of the people who stay out, from a dry day to a downpour.
    private static func hardy(_ rain: Float) -> Float { let t: [(Float, Float)] = [(0, 1), (0.35, 0.58), (0.70, 0.34), (1, 0.16)]; for i in 1..<4 where rain <= t[i].0 { let (a, b) = (t[i - 1], t[i]); return a.1 + (b.1 - a.1) * max(0, rain - a.0) / (b.0 - a.0) }; return 0.16 }
    private var company: [Int: Int] = [:]
    /// Gives everyone a front door near their work and the walk between the two. Draws its own lots, so the town is the same people as ever.
    private func settle(_ smith: CityRoundsmith) {
        routes = smith.routes
        var rng = SplitMix64(seed: layout.seed ^ 0x484F_4D45); func r() -> Float { rng.nextFloat() }
        for i in people.indices {
            let roll = r(), lane = r(); people[i].roll = roll; people[i].seed = max(people[i].seed, 0.01); people[i].pace = max(0.0275, people[i].child ? 0.030 : people[i].speed)
            var p = people[i], anchor: SIMD2<Float>
            switch p.role {
            case .site(let k, let j): let q = site(k, j, 1); anchor = SIMD2(q.pos.x, q.pos.z); case .post(let q): anchor = q.pos; case .row(let q): anchor = q.a; case .hunt(let q): anchor = q.place(q.script(0).hide); case .field(let f, _): anchor = smith.gate(ofFarm: f); case .indoors(let q): anchor = q; case .spot(let q): anchor = q.pos; case .play(let c, _, _, _): anchor = c; case .swing(let g, let k): let q = world.plan.greens[g]; anchor = q.at(q.swings[k] + SIMD2(0, 1.4)); case .ring(let g, let k, let n), .ball(let g, let k, let n): let q = world.plan.greens[g], a = Float(k) / Float(n) * 6.283; var c = q.ring; if case .ball = p.role { c = q.ball }; anchor = q.at((c ?? .zero) + SIMD2(cosf(a), sinf(a)) * 2); case .round, .beside: continue
            }
            // The nearest of a few front doors from which there is a way there.
            let set = p.home != .zero ? [p.home] : company[i].map { [people[$0].home] } ?? [], doors = set + (0..<10).map { _ in smith.home(r).0 }.sorted { simd_distance($0, anchor) < simd_distance($1, anchor) }
            var w: [SIMD2<Float>] = []; for h in doors { w = smith.routes.walk(h, anchor, lane: lane); if w.count > 1 { break } }; if w.isEmpty { w = [anchor] }
            p.home = w[0]; p.way = w; for k in 1..<max(1, w.count) { p.cum.append(p.cum[k - 1] + simd_distance(w[k - 1], w[k])) }; p.goal = anchor; people[i] = p
        }
        for (i, q) in company { people[i].roll = people[q].roll; people[i].pace = people[q].pace }
    }
    private func plan(_ i: Int) -> [CityHours.Shift] {
        let p = people[i]
        switch people[company[i] ?? i].day {
        case .work: return p.trade.map { CityHours.work($0, era: era, sun, roll: p.roll) } ?? []
        case .leisure: return CityHours.leisure(era: era, sun, roll: p.roll)
        case .school: return CityHours.school
        case .play(let s): return CityHours.play(schooled: s, sun, roll: p.roll)
        case .with: return []
        }
    }
    private func isOut(_ i: Int) -> Bool { people[i].phase != .home }
    private var night: Bool { !sun.up(hour) }
    /// How long, in hours of the sky's clock, the walk to work takes.
    private func lead(_ p: Person) -> Float { p.onRound ? 0 : min(0.75, p.total / p.pace / 3600) }
    /// Hours into the shift this person should be at, or nil when they belong at home.
    private func due(_ i: Int) -> Float? {
        let p = people[i]; if let q = p.rite { let t = since(q.feast); if t > q.begin - 3600, t < q.end { return nil } }; if case .indoors = p.role {} else if p.nerve > Self.hardy(rain) { return nil }; let l = lead(p); for s in p.shifts { if let k = s.on(hour, lead: l) { return k } }; return nil
    }
    // MARK: Feasts

    private var routes: CityRoutes?, feastKey = Int.min, paths: [String: [Int: [SIMD2<Float>]]] = [:]
    /// What is on today, and the ground it is held on.
    private(set) var feasts: [CityFeast] = []
    private var grounds: [CityFeast.Ground] = [], feastClock: Float?
    /// Seconds since a feast began.
    func since(_ f: Int) -> Float { feastClock ?? (hour - feasts[f].hour) * 3600 }
    private func venue(_ f: CityFeast) -> (String, CityFeast.Ground)? {
        let s = f.faith.flatMap { g in world.plan.shrines.first { $0.worship.faith == g.faith } }, rows = f.kind == .worship && f.faith?.form == .one && f.faith?.house == .mosque
        if f.kind != .party, f.kind != .sermon, let s { var g = CityFeast.ground(s, rows: rows)
            // Before an open front, people stand as far out as the street lets them.
            if !rows, f.faith?.form != .spirits { while g.to - g.from < 8, world.roadDistance(g.at(SIMD2(0, g.to + 1.4))) > 0.012, !world.solid(g.at(SIMD2(0, g.to + 1))), !world.solid(g.at(SIMD2(-g.half, g.to + 0.6))), !world.solid(g.at(SIMD2(g.half, g.to + 0.6))) { g.to += 0.5 }; g.gate.y = g.to + 1.2 }
            if f.kind == .worship || f.room(g) >= 12 && g.ring >= 1.8 { return (s.worship.faith.uuidString, g) } }
        return f.kind == .worship ? nil : world.plan.square.map { ("square", CityFeast.ground(square: $0)) }
    }
    /// Invites people to what the calendar has for a day. With `only`, a single feast is picked, for days that fly by.
    private func arrange(_ day: Double, only: Int?, without f: Int?) {
        for i in people.indices where people[i].rite != nil { if people[i].rite!.joined { people[i].phase = .home; people[i].onRound = false }; people[i].rite = nil }
        feasts = []; grounds = []; guard let routes, pose == nil else { return }; let worship = world.plan.shrines.map(\.worship); var names: [String] = []
        func calendar(_ d: Double) -> [CityFeast] { CityFeast.calendar(day: d, worship: worship, population: world.input.population, era: era, sun: sun, seed: layout.seed, preacher: layout.preacher) }
        var list = calendar(day); if let n = only { list = []; for k in 0..<40 where list.isEmpty { list = calendar(floor(day) + Double(k)).filter { $0.kind.rawValue == (layout.preacher == nil ? n % 3 : [0, 3, 1, 3, 2][n % 5]) } }; list = Array(list.prefix(1)) } else if let t = CityFeast.always { list = []; for k in 0..<400 where list.isEmpty { list = calendar(floor(day) + Double(k)).filter { "\($0.kind)" == t } }; list = Array(list.prefix(1)) }
        for q in list { if let (n, g) = venue(q) { feasts.append(q); grounds.append(g); names.append(n) } }
        guard !feasts.isEmpty else { return }; var taken: Set<Int> = []; if let f { taken.insert(f) }
        /// The way from someone's front door, or nil for whoever cannot get there.
        func way(_ i: Int, _ f: Int) -> [SIMD2<Float>]? {
            let q = people[i], g = grounds[f]; var w: [SIMD2<Float>]; if let c = paths[names[f]]?[i] { w = c } else { let h = q.home != .zero ? q.home : trip(q)?.path.first ?? q.way.first ?? .zero; w = h == .zero ? [] : routes.walk(h, g.at(g.gate), lane: Float(i % 7) / 7); paths[names[f], default: [:]][i] = w }; return w.count > 1 ? w : nil
        }
        func invite(_ i: Int, _ f: Int, _ p: CityFeast.Part, _ n: Int, _ r: inout SplitMix64) -> Bool {
            guard let w = way(i, f) else { return false }; let q = people[i], g = grounds[f]
            let u = r.nextFloat(), x = r.nextFloat(), L = feasts[f].span, host: Bool; switch p { case .priest, .music, .groom: host = true; default: host = false }
            var t = CityRite(feast: f, part: p, ground: g, scenes: feasts[f].scenes(p, g, guests: n), way: w, pace: max(0.0275, q.child ? 0.030 : q.speed > 0 ? min(q.speed, 0.037) : 0.031), early: host ? -1100 - 200 * u : p == .bride ? -150 : -90 - 800 * u, late: L * (host || p == .bride ? 1 : feasts[f].kind == .worship ? 1 : 0.86 + 0.14 * x) + 30 + 260 * x)
            costume(i, p, feasts[f], &t, &r); people[i].rite = t; taken.insert(i); return true
        }
        for f in feasts.indices {
            let q = feasts[f]; var r = SplitMix64(seed: q.seed); func age(_ i: Int) -> Double { people[i].life.age(civil) }
            var who = people.indices.filter { i in if taken.contains(i) || parents.contains(i) || people[i].child { return false }; switch people[i].role { case .site, .beside, .indoors: return people[i].trade == .priest; case .post(let p): return p.trade != .guardian; default: return true } }; for k in stride(from: who.count - 1, to: 0, by: -1) { who.swapAt(k, Int(r.next() % UInt64(k + 1))) }
            func first(_ ok: (Int) -> Bool) -> Int? { who.firstIndex { ok($0) && way($0, f) != nil }.map { who.remove(at: $0) } }; func lady(_ i: Int) -> Bool { cast[people[i].avatar].contains("Female") }
            let n = min(q.room(grounds[f]), max(10, Int(Float(who.count) * min(0.7, q.draw * 1.5))))
            if q.kind == .sermon { if let p = first({ lady($0) == (layout.preacher?.female ?? false) && age($0) > 24 }) { _ = invite(p, f, .priest, n, &r) } else { continue } }
            if q.kind != .party, q.kind != .sermon, let p = first({ people[$0].trade == .priest }) ?? first({ age($0) > 40 && !(people[$0].look?.wear.wrapOnly ?? false) }) ?? first({ age($0) > 30 }) { _ = invite(p, f, .priest, n, &r) }
            if q.kind == .wedding { guard let b = first({ lady($0) && age($0) >= 18 && age($0) < 32 }) ?? first({ lady($0) && age($0) >= 18 && age($0) < 45 }), let g = first({ !lady($0) && age($0) >= 18 && age($0) < 36 }) ?? first({ !lady($0) && age($0) >= 18 && age($0) < 50 }) else { for i in people.indices where people[i].rite?.feast == f { people[i].rite = nil }; continue }; if !invite(b, f, .bride, n, &r) || !invite(g, f, .groom, n, &r) { continue } }
            for k in 0..<q.musicians { if let m = first({ _ in true }) { _ = invite(m, f, .music(k), n, &r) } }; var k = 0; for i in who where k < n { if invite(i, f, .guest(k), n, &r) { k += 1 } }
            var kids = people.indices.filter { i in if !people[i].child || taken.contains(i) { return false }; switch people[i].day { case .play: return true; default: return false } }; for k in stride(from: kids.count - 1, to: 0, by: -1) { kids.swapAt(k, Int(r.next() % UInt64(k + 1))) }; let m = q.kind == .party ? min(7, kids.count / 2) : min(5, kids.count / 4), room = q.room(grounds[f]) - n; for (j, i) in kids.prefix(q.kind == .party ? m : min(m, max(0, room))).enumerated() { _ = invite(i, f, .kid(j), n, &r) }
        }
    }
    /// Dev tool: who is expected where today.
    var guestList: String { feasts.enumerated().map { f, q in let a = people.filter { $0.rite?.feast == f }; return String(format: "%@ at %@ %.1f h, room %d: ", q.title, q.place, q.hour, q.room(grounds[f])) + a.map { "\($0.rite!.part)" }.joined(separator: " ") + " ring \(grounds[f].ring) depth \(grounds[f].to - grounds[f].from)" }.joined(separator: "\n") }
    /// Priests, brides and grooms wear their own clothes in other colours.
    private func costume(_ i: Int, _ p: CityFeast.Part, _ f: CityFeast, _ t: inout CityRite, _ r: inout SplitMix64) {
        var c: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)?; switch p {
        case .bride: c = era >= 8 ? (rgb(0.72, 0.70, 0.66), rgb(0.72, 0.70, 0.66), rgb(0.60, 0.55, 0.45)) : hot ? (rgb(0.50, 0.045, 0.03), rgb(0.50, 0.045, 0.03), rgb(0.58, 0.38, 0.06)) : (rgb(0.56, 0.52, 0.42), rgb(0.46, 0.10, 0.06), rgb(0.50, 0.34, 0.06)); t.garland = true
        case .groom: c = era >= 8 ? (rgb(0.02, 0.02, 0.024), rgb(0.02, 0.02, 0.024), rgb(0.55, 0.54, 0.52)) : (rgb(0.10, 0.15, 0.30), rgb(0.30, 0.25, 0.17), rgb(0.50, 0.34, 0.06)); t.garland = era < 6
        case .priest: switch f.faith?.form ?? .gods { case .spirits: c = (rgb(0.36, 0.38, 0.27), rgb(0.26, 0.29, 0.18), rgb(0.14, 0.22, 0.08)); t.garland = true; case .idols: c = (rgb(0.55, 0.26, 0.03), rgb(0.55, 0.26, 0.03), rgb(0.42, 0.06, 0.03)); case .gods: c = (rgb(0.60, 0.57, 0.50), rgb(0.60, 0.57, 0.50), rgb(0.34, 0.03, 0.06)); case .one: c = f.faith?.house == .church ? (rgb(0.025, 0.024, 0.026), rgb(0.025, 0.024, 0.026), rgb(0.62, 0.60, 0.56)) : f.faith?.house == .mosque ? (rgb(0.62, 0.60, 0.55), rgb(0.62, 0.60, 0.55), rgb(0.09, 0.22, 0.12)) : (rgb(0.52, 0.52, 0.52), rgb(0.07, 0.12, 0.28), rgb(0.50, 0.36, 0.08)) }
        default: return }
        guard let (a, b, d) = c else { return }; if var l = people[i].look { l.second = SIMD4(b, l.second.w); if !l.wear.wrapOnly { l.main = SIMD4(a, 0); l.top = SIMD4(d, l.top.w); if !l.bareArms { l.sleeve = a } }; l.trim = SIMD4(d, l.trim.w); t.look = l } else { t.cloth = SIMD4(a, 0.95) }
    }
    /// Sends people off to a feast and home again. Returns whether this one is taken care of.
    private func attend(_ i: Int, leap: Bool) -> Bool {
        guard let q = people[i].rite else { return false }; let t = since(q.feast)
        if t >= q.begin, t <= q.end { if q.joined || leap || people[i].phase == .home || feastClock != nil { people[i].rite!.joined = true; people[i].phase = .working; people[i].onRound = false; people[i].twist = 0; return true } }
        else if q.joined { people[i].rite!.joined = false; people[i].phase = .home }
        return false
    }
    private func feasting(_ p: Person, _ i: Int) -> State? {
        guard let q = p.rite, q.joined else { return nil }; let t = since(q.feast), n = q.now(t); var o = ground(n.pos, n.yaw, n.clip, t + (n.scene?.clip == "Bow" ? p.seed * 0.008 : p.seed), n.walked); let f = feasts[q.feast]
        if let s = n.scene { o.act = CityAct(clip: n.clip, tool: p.child ? nil : s.tool, doing: s.doing); o.inside = s.inside; o.pos.y += s.lift * cityMetre }
        else { let what = f.kind == .wedding ? "a wedding" : f.kind == .party ? f.title.lowercased() : f.kind == .sermon ? "the sermon of \(f.speaker)" : f.place; o.act = CityAct(clip: "Walk", doing: n.leaving ? "going home from \(what)" : "going to \(what)") }
        if let s = f.faith.flatMap({ g in world.plan.shrines.first { $0.worship.faith == g.faith } }), q.ground.pos == s.pos, let y = s.shape.floor {      // up onto the paved court
            let d = n.pos - s.pos, c = cosf(s.yaw), e = sinf(s.yaw), x = (d.x * c - d.y * e) / cityMetre, z = (d.x * e + d.y * c) / cityMetre, k = min(1, max(0, (q.ground.to + 1 - z) / 0.5)) * (abs(x) < q.ground.half + 2 ? 1 : 0); o.pos.y += max(0, s.y + y * cityMetre - o.pos.y) * k }
        return o
    }

    private func trip(_ p: Person) -> CityTrip? { if case .round(let t) = p.role { return t }; return p.onRound ? p.winter : nil }
    /// Whether this field has anything for this hand to do today.
    private func idleField(_ p: Person) -> Bool { if case .field(let i, let j) = p.role { return crew(p, i, j) == nil }; return false }
    private func crew(_ p: Person, _ i: Int, _ j: Int) -> CityFieldCrew.Now? {
        let c = fields[i], look = CityCropLook.of(c.crop); return c.now(j, of: crews[i], p.clock, look: look, work: look.work(day: today, strength: world.input.seasonStrength, roll: world.field(i)?.roll ?? 0), seed: p.seed / 60)
    }
    /// Out of the house and on the way, or straight into a round of errands. False when there is nothing to go out for.
    private func rise(_ i: Int) -> Bool {
        people[i].onRound = false; if case .round = people[i].role { people[i].onRound = true } else if idleField(people[i]) { if people[i].winter == nil { return false }; people[i].onRound = true }
        if let t = trip(people[i]) { people[i].clock = t.morning(0.35 + 0.6 * people[i].roll); people[i].phase = .working; people[i].twist = 0 } else { aim(i); people[i].d = 0; people[i].phase = .going; let w = people[i].way; if w.count > 1 { people[i].face = atan2f(w[1].x - w[0].x, w[1].y - w[0].y) } }
        return true
    }
    /// Notes where exactly the work is waiting.
    private func aim(_ i: Int) { if case .hunt(let q) = people[i].role, people[i].phase != .working { people[i].clock = q.fresh(people[i].clock) }; let s = role(people[i], 0); people[i].goal = SIMD2(s.pos.x, s.pos.z) }

    /// Whoever is followed while time flies: kept in sight at a walking pace, with a clock of their own, so that they can be watched growing older.
    private var held: Set<Int> = [], heldTime: Float = 0
    private func hold(_ i: Int, _ real: Float, always: Bool) {
        guard always || due(i) != nil else { people[i].phase = .home; return }
        let first = !held.contains(i); held.insert(i); people[i].twist = 0; if case .beside = people[i].role { return }
        if first || people[i].phase == .home {
            people[i].onRound = false; if case .round = people[i].role { people[i].onRound = true } else if idleField(people[i]) { people[i].onRound = people[i].winter != nil }
            if let t = trip(people[i]) { var c = t.morning(0.9); for _ in 0..<240 { let n = t.now(c); if !n.walking, !n.inside { break }; c += 20 }; people[i].clock = c } else { aim(i) }
        } else { people[i].clock += real }
        people[i].phase = .working
    }

    /// Moves everyone on by `dt` simulated seconds: the same clock says who is due where and how far their feet have come.
    /// `dt` < 0, a jump of the clock, or steps too long to walk in puts everyone straight where they belong at this hour.
    /// `dayless`: whole days go by in a moment; only the light of them is seen, and what people do in it.
    func weather(rain now: Float, hour h0: Float, day: Double, time: Float, dt: Float, civil c: Double? = nil, follow: Int? = nil, real: Float = 0, dayless: Bool = false) {
        let s = CityHours.sun(latitude: latitude, day: day, hot: hot), h = dayless ? s.rise + 0.4 + h0 / 24 * max(1, s.set - s.rise - 0.9) : h0
        today = day; hour = h; if let c { age(to: c, held: follow) }; let fresh = abs(s.rise - sun.rise) > 0.05 || abs(s.set - sun.set) > 0.05 || s.hot != sun.hot; if fresh { sun = s; for i in people.indices { people[i].shifts = plan(i) } }
        let passed = (day - stamp) * 86400, leap = dt < 0 || dt > 20 || rain < 0 || passed < -5 || passed > Double(dt) + 60; stamp = day; var keep: [Int] = []
        if dt > 20, let f = follow, people.indices.contains(f) { keep = [f]; if case .beside(let q, _) = people[f].role { keep.append(q) } } else if !held.isEmpty { held = [] }
        heldTime += real
        rain = leap ? now : rain + simd_clamp(now - rain, -dt / 14, dt / 14)
        // Days that fly by show one feast after another, each for a quarter of a minute in the thick of it.
        let block = dayless ? Int(heldTime / 15) : 0, key = dayless ? -1 - block : Int(floor(day)); if key != feastKey || fresh { feastKey = key; arrange(day, only: dayless ? block : nil, without: dayless ? follow : nil) }
        feastClock = dayless ? feasts.first.map { $0.span * ($0.kind == .worship || $0.kind == .sermon ? 0.3 : 0.55) + heldTime - Float(block) * 15 } : CityFeast.clock
        if leap { for i in people.indices where !keep.contains(i) { if !attend(i, leap: true) { place(i, time) } }; for i in keep { if !attend(i, leap: true) { hold(i, real, always: dayless) } } } else { for i in people.indices { if !attend(i, leap: false) { step(i, dt) } } }
        for i in people.indices { guard case .beside(let q, _) = people[i].role else { continue }; if held.contains(i) { people[i].onRound = true; people[i].phase = .working; continue }
            // Children set out with a parent from the house, and are at school while the parent works.
            let n = trip(people[q])?.now(people[q].clock), away = people[q].phase == .home || n?.home != false; if away || leap { var busy = false; if case .with(_, let s) = people[i].day, s { busy = h > 8.6 && h < 14 }; people[i].onRound = !busy }
            people[i].phase = people[q].phase != .home && people[i].onRound && n?.inside != true ? .working : .home }
    }
    /// Where someone belongs at this hour, without having seen them walk there.
    private func place(_ i: Int, _ time: Float) {
        if case .beside = people[i].role { return }; people[i].twist = 0; people[i].phase = .home; people[i].walked = 0; if let t = people[i].winter, idleField(people[i]) { people[i].clock = 0; _ = t }
        if let k = due(i) {
            guard rise(i) else { return }; if people[i].onRound { people[i].clock += k * 3600; return }
            people[i].clock = time + people[i].seed; aim(i); let far = k * 3600 * people[i].pace; if far < people[i].total { people[i].d = far; people[i].face = heading(people[i], 1) } else { people[i].clock = time + people[i].seed; people[i].phase = .working }
        } else if !people[i].shifts.isEmpty, rain <= 0.02 {
            people[i].onRound = false; if case .round = people[i].role { return }; if idleField(people[i]) { return }
            people[i].clock = time + people[i].seed; aim(i); let since = people[i].shifts.map { $0.since(hour) }.min()!, far = people[i].total - since * 3600 * people[i].pace; if far > 0 { people[i].d = far; people[i].phase = .leaving; people[i].face = heading(people[i], -1) }
        }
    }
    private func step(_ i: Int, _ dt: Float) {
        if case .beside = people[i].role { return }; let wanted = due(i) != nil; people[i].twist *= expf(-dt * 5)
        func turn(_ dir: Float) { let a = Self.wrap(heading(people[i], dir) - people[i].face); people[i].face += a * (1 - expf(-dt * 7)) }
        switch people[i].phase {
        case .home: if wanted { _ = rise(i) }
        case .going:
            if !wanted { people[i].phase = .leaving; return }; people[i].d += people[i].pace * dt; people[i].walked += people[i].pace * dt; turn(1)
            if people[i].d >= people[i].total { people[i].d = people[i].total; people[i].phase = .working; people[i].twist = Self.wrap(people[i].face - role(people[i], 0).yaw) }
        case .working:
            if let t = trip(people[i]) {      // the last errand is finished at a good pace, then home for the night
                let n = t.now(people[i].clock); if !wanted, n.home { people[i].phase = .home; return }; people[i].clock += dt * (wanted ? 1 : n.walking ? 1.12 : n.inside ? 12 : 2); return
            }
            if wanted, !idleField(people[i]) { people[i].clock += dt; return }
            if case .hunt(let q) = people[i].role, !q.resting(people[i].clock) { people[i].clock += dt; return }      // nobody goes home in the middle of a hunt
            let s = role(people[i], 0); if !s.inside { people[i].goal = SIMD2(s.pos.x, s.pos.z) }; people[i].d = people[i].total; people[i].face = s.yaw + people[i].twist; people[i].phase = .leaving
        case .leaving:
            if wanted, !idleField(people[i]) { people[i].phase = .going; return }; people[i].d -= people[i].pace * dt * 1.08; people[i].walked += people[i].pace * dt * 1.08; turn(-1); if people[i].d <= 0 { people[i].d = 0; people[i].phase = .home }
        }
    }
    private static func wrap(_ a: Float) -> Float { var x = a.truncatingRemainder(dividingBy: 2 * .pi); if x > .pi { x -= 2 * .pi }; if x < -.pi { x += 2 * .pi }; return x }
    /// A point of the walk to work.
    private func along(_ p: Person, _ d: Float) -> SIMD2<Float> {
        let L = p.cum[p.cum.count - 1]; guard let end = p.way.last else { return p.goal }; if d >= L { let v = p.goal - end, m = simd_length(v); return m < 1e-5 ? end : end + v * min(1, (d - L) / m) }
        var lo = 0, hi = p.cum.count - 1; while hi - lo > 1 { let m = (lo + hi) / 2; if p.cum[m] <= d { lo = m } else { hi = m } }; return p.way[lo] + (p.way[hi] - p.way[lo]) * min(1, max(0, (d - p.cum[lo]) / max(p.cum[hi] - p.cum[lo], 1e-6)))
    }
    private func heading(_ p: Person, _ dir: Float) -> Float { let v = (along(p, min(p.total, p.d + 0.014)) - along(p, max(0, p.d - 0.014))) * dir; return simd_length(v) > 1e-5 ? atan2f(v.x, v.y) : p.face }

    /// What people carry between home and work.
    private func commute(_ p: Person, out: Bool) -> CityAct {
        func a(_ clip: String, _ t: CityTool?, _ go: String, _ back: String, load: CityTool? = nil) -> CityAct { CityAct(clip: clip, tool: t, load: load, doing: out ? go : back) }
        switch p.day {
        case .school: return a("Walk", nil, "going to school", "coming home from school")
        case .play, .with: return a("Walk", nil, "going out to play", "going home")
        case .leisure: return a("Walk", nil, "out for a walk", "going home")
        case .work: break
        }
        let last = p.shifts.allSatisfy { $0.from < hour }, home = last ? "going home from work" : "going home to eat and rest"
        switch p.trade {
        case .farmer where era < 10: return a("WalkShoulder", era == 0 ? .hoeStone : .hoe, "going to the fields", last ? "coming home from the fields" : home)
        case .hunter:
            var bow = false, got = true; if case .hunt(let q) = p.role { bow = q.bow; got = q.pile(p.clock) }; if !out, got { return CityAct(clip: "WalkGame", tool: .game, load: bow ? .bow : .spear, color: .one, doing: "bringing home a deer") }
            return bow ? CityAct(clip: "WalkStaffLeft", load: .bow, color: .one, doing: out ? "going out to hunt" : "coming home from the hunt") : a("WalkStaff", .spear, "going out to hunt", "coming home from the hunt")
        case .herder: return a("WalkStaff", .crook, "going to the herd", last ? "leaving the herd for the night" : home)
        case .woodcutter where era < 10: return a("WalkShoulder", era == 0 ? .axeStone : .axe, "going to the wood", home)
        case .fisher: return out ? a("WalkShoulder", .rod, "going down to the water", "") : a("WalkCarry", nil, "", "bringing the catch home", load: .fishBasket)
        case .guardian where era < 9: return a("WalkStaff", .spear, "going on watch", "coming off watch")
        case .gatherer: return a("WalkCarry", nil, "going out to gather", "bringing home what was gathered", load: .basket)
        default: return a("Walk", nil, "going to work", home)
        }
    }
    /// Someone's place, pose and work at this moment.
    private func state(_ i: Int, _ now: Float) -> State {
        let p = people[i], time = held.contains(i) ? heldTime : now; if let f = feasting(p, i) { return f }; if case .beside = p.role { return role(p, time) }
        switch p.phase {
        case .home: var o = ground(p.way.first ?? trip(p)?.path.first ?? p.goal, p.face, "Idle", time + p.seed, 0); o.inside = true; return o
        case .working: var o = role(p, time); o.yaw += p.twist; return o
        case .going, .leaving:
            let act = commute(p, out: p.phase == .going); var o = ground(along(p, p.d), p.face, act.clip, time + p.seed, p.walked); o.act = act; var up: Float = 0; if case .spot(let s) = p.role { up = s.lift } else if case .post(let q) = p.role { up = q.lift } else if case .site(let k, let j) = p.role { let q = site(k, j, p.clock + p.seed); up = q.pos.y - world.ground.height(SIMD2(q.pos.x, q.pos.z)) - 0.0002 }
            if up > 0 { let t = min(1, max(0, 1 - (p.total - p.d) / max(0.09, up * 0.8))); o.pos.y += up * t }; return o      // up the ladder no faster than legs can climb
        }
    }

    private func edge(_ s: CityStreet) -> Float { s.width * world.roadScale * 0.5 }
    private func ground(_ p: SIMD2<Float>, _ yaw: Float, _ clip: String, _ t: Float, _ d: Float) -> State { State(pos: SIMD3(p.x, world.ground.height(p) + 0.0002, p.y), yaw: yaw, clip: clip, time: t, travelled: d) }

    /// The work itself. Whatever moves goes by the person's own hours at it, so it waits for them overnight.
    private func role(_ p: Person, _ time: Float) -> State {
        switch p.role {
        case .play(let c, let d, let size, let phase):      // chasing round and round
            // A long loop with round ends, run at an even pace.
            let n = SIMD2(-d.y, d.x), h = size.x, r = size.y, bend = Float.pi * r, loop = 4 * h + 2 * bend, walked = p.clock * p.speed; var a = (walked + phase * 0.09).truncatingRemainder(dividingBy: loop); if a < 0 { a += loop }
            let back = a >= loop / 2, f: Float = back ? -1 : 1; if back { a -= loop / 2 }; let q: SIMD2<Float>, v: SIMD2<Float>
            if a < 2 * h { q = d * (a - h) - n * r; v = d } else { let t = (a - 2 * h) / r; q = d * (h + sinf(t) * r) - n * cosf(t) * r; v = d * cosf(t) + n * sinf(t) }
            return ground(c + q * f, atan2f(v.x * f, v.y * f), "Run", 0, walked)
        case .swing(let g, let k):
            let q = world.plan.greens[g], w = swing(g, k, p.clock), s = q.swings[k], h: Float = 2.28, z = s.y + sinf(w) * h * -1, flat = q.at(SIMD2(s.x, z)), base = world.ground.height(q.at(.zero)); var o = ground(flat, q.yaw, "Sit", p.clock * 0.3, 0); o.pos.y = base + (q.pivot - cosf(w) * h) * cityMetre; o.tilt = w; o.act = CityAct(clip: "Sit", doing: "on the swing"); return o
        case .ring(let g, let k, let n):
            let q = world.plan.greens[g], r = Float(n) * 0.9 / 6.283 + 0.25, d = p.clock * 0.72, a = Float(k) / Float(n) * 6.283 + d / r, u = SIMD2(cosf(a), sinf(a)); var o = ground(q.at((q.ring ?? .zero) + u * r), q.yaw + atan2f(-u.x, -u.y), "WalkRing", 0, d * cityMetre); o.act = CityAct(clip: "WalkRing", doing: "dancing in a ring"); return o
        case .ball(let g, let k, let n):
            let q = world.plan.greens[g], a = Float(k) / Float(n) * 6.283, u = SIMD2(cosf(a), sinf(a)) * 1.9; var o = ground(q.at((q.ball ?? .zero) + u), q.yaw + atan2f(-u.x, -u.y), Self.holder(time, n) == k ? "Hands" : p.seed > 30 ? "Hands" : "Cheer", time + p.seed, 0); o.act = CityAct(clip: o.clip, doing: "playing ball"); return o
        case .spot(let s): var q = ground(s.pos, s.yaw, p.cheer ? "Cheer" : s.kind >= 3 ? ["Pray", "Kneel", "Bow"][s.kind - 3] : s.kind == 2 ? "Sit" : s.kind == 1 ? "Talk" : (p.seed > 30 ? "Look" : "Idle"), time + p.seed, 0); q.pos.y += s.lift; if !s.note.isEmpty, !p.cheer { q.act = CityAct(clip: q.clip, doing: s.note) }; return q
        case .site(let k, let j): var o = site(k, j, p.clock + p.seed); if !o.clip.hasPrefix("Walk") { o.time = time * (0.92 + 0.16 * p.seed / 60) + p.seed }; return o
        case .post(let q): var o = ground(q.pos, q.yaw, q.act.clip, time * (0.92 + 0.16 * p.seed / 60) + p.seed, 0); o.pos.y += q.lift; o.act = q.act; return o
        case .row(let q):
            // To and fro, turning on the spot at each end.
            let d = q.b - q.a, L = max(simd_length(d), 0.01), v = q.pace * cityMetre, hop = q.stride * cityMetre, n = q.work == nil ? 1 : max(1, Int(L / hop)), one = (L / Float(n)) / v + (q.work == nil ? 0 : q.dwell), turn: Float = 1.4, half = one * Float(n) + turn; var t = (p.clock + p.seed * 9).truncatingRemainder(dividingBy: half * 2); let back = t >= half; if back { t -= half }
            let y = atan2f(d.x, d.y) + (back ? .pi : 0), k = min(n - 1, Int(t / one)), f = t - Float(k) * one, w = q.work == nil ? 0 : q.dwell, go = min(1, max(0, (f - w) * v * Float(n) / L)), s = (Float(k) + go) / Float(n), rest = t > half - turn, e = rest ? max(0, (t - half + turn) / turn) : 0
            let a = f < w && !rest ? q.work! : q.walk; var o = ground(q.a + d * (back ? 1 - s : s), y + e * .pi, a.clip, p.clock + p.seed, s * L + e * 0.02); if q.lift > 0 { o.pos.y = q.lift + 0.0002 }; o.act = a; return o
        case .hunt(let q):
            let n = q.now(p.clock); var o = ground(q.place(n.pos), q.yaw + n.yaw, n.act.clip, n.time, n.walked * cityMetre); o.act = n.act; return o
        case .field(let i, let j):
            if p.onRound, let t = p.winter { return round(t, p, time) }
            guard let q = crew(p, i, j) else { var o = ground(layoutGate(i), 0, "Idle", time, 0); o.inside = true; return o }; let c = fields[i]
            let f = c.farm, cs = cosf(f.yaw), sn = sinf(f.yaw); func at(_ x: Float, _ z: Float) -> SIMD2<Float> { SIMD2(f.x, f.z) + SIMD2(x * cs + z * sn, -x * sn + z * cs) * cityMetre }
            var o = ground(at(q.x, q.z), f.yaw + q.yaw, q.act.clip, q.time + (q.act.clip == "Drive" ? p.seed : 0), q.walked); o.pos.y += 0.12 * cityMetre; o.act = q.act
            if let x = q.ox { let g = at(x.x, x.z); o.ox = (SIMD3(g.x, world.ground.height(g) + 0.10 * cityMetre, g.y), f.yaw + x.yaw) }; if q.tractor { o.tractor = o.pos.y; o.pos.y += 0.53 * cityMetre }; return o
        case .round(let t): return round(t, p, time)
        case .indoors(let q): var o = ground(q, p.face, "Idle", time, 0); o.inside = true; return o
        case .beside(let i, let side):
            var o = state(i, time); let n = SIMD2(cosf(o.yaw), -sinf(o.yaw)) * side * 0.62 * cityMetre, q = SIMD2(o.pos.x, o.pos.z) + n; let going = o.clip.hasPrefix("Walk"); o.pos = SIMD3(q.x, world.ground.height(q) + 0.0002, q.y); o.clip = going ? "Walk" : "Look"; o.act = nil; o.ox = nil; if !going { o.time = time + p.seed }; return o
        }
    }
    private func swing(_ g: Int, _ k: Int, _ t: Float) -> Float { sinf(t * 2.05 + Float(k) * 1.9 + Float(g)) * 0.52 * min(1, t / 8 + 0.1) }
    /// Whose turn it is with the ball.
    private static func holder(_ t: Float, _ n: Int) -> Int { Int(CityGround.hash(floorf(t / 1.6), 4) * Float(n) * 0.999) }
    /// Swings, balls, and what stands about at a feast.
    private func toys(_ time: Float, _ seen: (SIMD3<Float>, Float, Float) -> Bool, _ put: (CityTool, simd_float4x4, SIMD3<Float>) -> Void) {
        func m(_ p: SIMD3<Float>, _ yaw: Float, _ tilt: Float = 0) -> simd_float4x4 { let g = cityMetre, c = cosf(yaw) * g, s = sinf(yaw) * g; return simd_float4x4(columns: (SIMD4(c, 0, -s, 0), SIMD4(0, g, 0, 0), SIMD4(s, 0, c, 0), SIMD4(p, 1))) * simd_float4x4(simd_quatf(angle: tilt, axis: SIMD3(1, 0, 0))) }
        for (i, g) in world.plan.greens.enumerated() {
            let y = world.ground.height(g.pos); if !seen(SIMD3(g.pos.x, y, g.pos.y), 0.3, 9) { continue }
            for (k, s) in g.swings.enumerated() { var a: Float = 0; for p in people where p.child && p.phase == .working { if case .swing(i, k) = p.role, p.rite?.joined != true { a = swing(i, k, p.clock) } }; let q = g.at(s); put(.swing, m(SIMD3(q.x, y + g.pivot * cityMetre, q.y), g.yaw, a), .one) }
            let team = people.filter { if case .ball(i, _, _) = $0.role { return $0.phase == .working && $0.rite?.joined != true }; return false }; if team.count > 1, case .ball(_, _, let n) = team[0].role {
                func hands(_ k: Int) -> SIMD3<Float> { let a = Float(k) / Float(n) * 6.283, q = g.at((g.ball ?? .zero) + SIMD2(cosf(a), sinf(a)) * 1.5); return SIMD3(q.x, world.ground.height(q) + 0.82 * cityMetre, q.y) }
                let t = time / 1.6, f = t - floorf(t), a = hands(Self.holder(time, n)), b = hands(Self.holder(time + 1.6, n)), u = max(0, (f - 0.45) / 0.55); var p = a + (b - a) * u; if simd_distance(a, b) > 0.001 { p.y += sinf(u * .pi) * 0.022 } else { p.y += sinf(u * .pi) * 0.030 }; put(.ball, m(p, 0, time * 3), era < 9 ? rgb(0.22, 0.12, 0.06) : rgb(0.52, 0.10, 0.06)) }
        }
        for (i, f) in feasts.enumerated() { let t = since(i); guard t > -1500, t < f.span + 600 else { continue }; let g = grounds[i]; for (k, p, y) in f.things(g) { let q = g.at(p), c = SIMD3(q.x, world.ground.height(q), q.y); if seen(c, 0.2, 12) { put(k, m(c, g.yaw + y), .one) } } }
    }
    /// The next thing on today and where, for the city window and for the camera.
    func feast(_ i: Int) -> (CityFeast, SIMD3<Float>, Float)? { guard feasts.indices.contains(i) else { return nil }; let g = grounds[i], q = g.at(g.middle); return (feasts[i], SIMD3(q.x, world.ground.height(q), q.y), g.yaw) }
    /// Feasts now going on, for the ear: what, where, and how long since they began.
    var celebrations: [(feast: CityFeast, at: SIMD3<Float>, since: Float, index: Int)] { feasts.indices.compactMap { let t = since($0); guard t > -900, t < feasts[$0].span + 300, let f = feast($0) else { return nil }; return (f.0, f.1, t, $0) } }
    /// One of a building crew, at whatever the work has come to today.
    private func site(_ k: Int, _ j: Int, _ t: Float) -> State {
        let q = world.works[k], h = q.hand(j, q.progress(today), t), g = q.at(h.x, h.z); return State(pos: SIMD3(g.x, q.y + h.up * cityMetre + 0.0002, g.y), yaw: q.yaw + h.yaw, clip: h.act.clip, time: t, travelled: h.walked, act: h.act)
    }
    /// How many are at work on a site.
    func crew(onSite k: Int) -> Int { people.indices.reduce(0) { if case .site(k, _) = people[$1].role, people[$1].phase == .working { return $0 + 1 }; return $0 } }
    private func layoutGate(_ i: Int) -> SIMD2<Float> { let f = fields[i].farm; return SIMD2(f.x, f.z) }
    private func round(_ t: CityTrip, _ p: Person, _ time: Float) -> State { let n = t.now(p.clock); var o = ground(n.pos, n.yaw, n.act.clip, time + p.seed, n.walked); o.act = n.act; o.inside = n.inside; return o }
    /// Who this is and what they are doing, for the label over the city.
    func about(_ i: Int, time: Float) -> (title: String, doing: String)? {
        guard people.indices.contains(i) else { return nil }; let p = people[i], s = state(i, time), late = hour > 21.5 || hour < min(sun.rise, 6)
        if let q = p.rite, q.joined { let d = s.act?.doing ?? ""; return (p.child ? "Child" : q.part == .bride ? "Bride" : q.part == .groom ? "Groom" : q.part == .priest ? (feasts[q.feast].kind == .sermon ? feasts[q.feast].speaker : "Priest") : p.trade?.title(era: era, crop: p.trade == .farmer ? layout.grown.first : nil) ?? "", d) }
        let asleep = late ? "asleep at home" : p.trade == .smith && hour >= 13.5 && hour < 16.5 ? "sleeping through the afternoon" : "at home"
        if p.child { var d = "playing"; if p.phase == .home { if case .with(_, let k) = p.day, k, hour > 8.6, hour < 14 { d = "at school" } else { d = asleep } } else if let a = s.act, !s.inside { d = a.doing } else if case .indoors = p.role { d = "at school" } else if case .beside = p.role { d = "out with a parent" } else if case .spot = p.role { d = p.cheer ? "watching the others play" : world.plan.pupils.contains { simd_distance($0.0, SIMD2(s.pos.x, s.pos.z)) < 0.002 } ? "listening" : "beside the grown-ups" }; return ("Child", d) }
        guard let t = p.trade else { return nil }; if p.phase == .home { return (t.title(era: era, crop: t == .farmer ? layout.grown.first : nil), asleep) }
        if case .indoors = p.role, p.phase == .working { return (t.title(era: era), t == .priest ? "at prayer" : t == .teacher ? "teaching indoors" : t == .shopkeeper ? "serving in the shop" : t == .factoryHand ? "at the machines" : t == .driver ? "out driving" : "working indoors") }
        var crop: String?; if case .field(let i, _) = p.role { crop = fields[i].crop } else if t == .farmer { crop = layout.grown.first }
        let rest = s.clip == "Sit" ? "resting" : s.clip == "Talk" ? "talking with friends" : "taking a break"; return (t.title(era: era, crop: crop), s.act.map { $0.doing.isEmpty ? rest : $0.doing } ?? rest)
    }
    /// Everything known about someone, for the story of their life.
    func someone(_ i: Int, time: Float) -> CitySomeone? {
        guard people.indices.contains(i) else { return nil }; let p = people[i], scan = cast[p.avatar], tall = CityAvatarStore.shared.ready(scan)?.height ?? (p.child ? 1.35 : 1.75)
        func key(_ q: Person) -> UInt64 { q.identity ?? q.life.key }
        func growth(_ q: Person) -> Float { min(1, max(0, (q.scale - 0.68) / 0.30)) }
        func female(_ q: Person) -> Bool { cast[q.avatar].contains("Female") }
        var w = CitySomeone(key: key(p), female: female(p), child: p.child, elder: p.life.age(civil) >= 55, era: era, born: p.life.born, dies: p.life.dies, height: tall * p.scale, growth: growth(p), trade: p.child ? nil : p.trade, title: about(i, time: time)?.title ?? "")
        switch p.day { case .with(let q, let s): w.parent = key(people[q]); w.parentFemale = female(people[q]); w.parentTrade = people[q].trade; w.schooled = s; case .school: w.schooled = true; case .play(let s): w.schooled = s; default: break }
        if !p.child { w.children = people.filter { if case .with(let q, _) = $0.day { return q == i }; return false }.map { .init(key: key($0), female: female($0), growth: growth($0), born: $0.life.born) } }
        w.umbrella = p.umbrella != nil && umbrellaKind != nil; if case .round = p.role {} else if p.way.count > 1 { w.walk = p.total / cityMetre }
        func clock(_ h: Float) -> String { let m = (Int((h * 4).rounded()) * 15 + 1440 * 2) % 1440; return String(format: "%d:%02d", m / 60, m % 60) }
        if let t = p.trade { w.hours = CityHours.work(t, era: era, sun, roll: p.roll).map { clock($0.from) + "–" + clock($0.to) }.joined(separator: " and ") }
        let grown = people.filter { !$0.child && $0.trade != nil }; var r = SplitMix64(seed: w.key ^ 0x41); if !grown.isEmpty { w.around = (0..<4).map { _ in grown[min(grown.count - 1, Int(r.nextFloat() * Float(grown.count)))].trade! } }
        return w
    }
    func scan(_ i: Int) -> String { people.indices.contains(i) ? cast[people[i].avatar] : "" }
    /// In words: where someone is.
    func whereabouts(_ i: Int, time: Float) -> String {
        guard people.indices.contains(i) else { return "" }; let p = people[i], s = state(i, time); if p.phase == .home { return "at home" }; if let q = p.rite, q.joined { return s.act?.doing.hasPrefix("going") == true ? "on the way" : "at \(feasts[q.feast].place)" }; if p.phase == .going || p.phase == .leaving { return "on the way" }; if s.inside { return "indoors" }
        if case .field = p.role, !p.onRound { return "in the fields" }; if case .row = p.role { return "at work" }; if case .hunt = p.role { return "at the hunting ground" }; if case .post = p.role { return "at work" }; if case .site(let k, _) = p.role { return "at the building site of \(world.works[k].what)" }; return "in the street"
    }
    /// After the city was rebuilt: finds the place in this crowd that suits someone from the last one best, and puts them there as they were.
    func takeIn(_ old: CityCrowd, _ j: Int, at: SIMD3<Float>, time: Float, key: UInt64, grown: Bool = false) -> Int? {
        guard old.people.indices.contains(j) else { return nil }; let p = old.people[j], scan = old.cast[p.avatar], child = p.child && !grown; var best: (Int, Float)?
        for (i, q) in people.enumerated() where q.child == child { var c = simd_distance(state(i, time).pos, at); if q.life.key == p.life.key { c -= 300 } else if q.seed == p.seed, q.trade == p.trade { c -= 100 }; if q.trade != p.trade { c += 50 }; if cast[q.avatar].contains("Female") != scan.contains("Female") { c += 1000 }; if case .beside = q.role { c += 30 }; if c < best?.1 ?? .infinity { best = (i, c) } }
        guard let i = best?.0, cast[people[i].avatar].contains("Female") == scan.contains("Female") else { return nil }
        people[i].identity = key; people[i].life = p.life; people[i].life.leaves = p.life.dies; if grown { return i }
        if let a = cast.firstIndex(of: scan), old.era == era { people[i].avatar = a; people[i].skin = p.skin; people[i].hair = p.hair; people[i].cloth = p.cloth; people[i].cloth2 = p.cloth2; people[i].look = p.look; people[i].scale = p.scale; people[i].build = p.build; people[i].umbrella = p.umbrella }
        return i
    }
    /// Dev tool: the first person at a trade, or whose activity mentions `what`.
    func find(_ what: String, time: Float, skip: Int = 0) -> Int? { people.indices.filter { !people[$0].child && isOut($0) && !state($0, time).inside && ("\(people[$0].trade!)" == what || (about($0, time: time)?.doing.contains(what) ?? false)) }.dropFirst(skip).first }
    /// Dev tool: lives through a whole day at `speed` times the clock and counts jumps, wet feet, walks through walls and who is out when.
    func audit(speed: Float, from day0: Double) -> String {
        var jumps: [String: Int] = [:], far: [String: SIMD2<Float>] = [:], wet = 0, walls = 0, steps = 0, log = "", at = -1; let dt = max(1, speed / 20), n = Int(86400 / dt), first = floor(day0); var last: [State] = []
        weather(rain: 0, hour: 0, day: first, time: 0, dt: -1)
        for k in 1...n {
            let t = Float(k) * dt, day = first + Double(k) * Double(dt) / 86400 * 0.9999, h = Float(day - floor(day)) * 24; weather(rain: 0, hour: h, day: day, time: t, dt: dt)
            let now = people.indices.map { i -> State in var s = state(i, t); if !isOut(i) { s.inside = true }; return s }; defer { last = now }
            if Int(h * 2) != at { at = Int(h * 2); var c: [String: Int] = [:]; for i in people.indices { let who = people[i].child ? "child" : { if case .leisure = people[i].day { return "ease" }; return "\(people[i].trade!)" }(); switch people[i].phase { case .home: break; case .going: c[who + ">", default: 0] += 1; case .leaving: c[who + "<", default: 0] += 1; case .working: c[who + (now[i].inside ? "#" : ""), default: 0] += 1 } }
                log += String(format: "%04.1f visible %d · ", h, now.filter { !$0.inside }.count) + c.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ") + "\n" }
            if last.isEmpty { continue }
            for i in people.indices where !now[i].inside && !last[i].inside { steps += 1; let d = simd_distance(now[i].pos, last[i].pos) / cityMetre; if d > 0.4 + 2.6 * dt || !d.isFinite { let what = "\(people[i].trade.map { "\($0)" } ?? "child")/\(Mirror(reflecting: people[i].role).children.first?.label ?? "")/\(people[i].phase)", v = (now[i].pos - last[i].pos) / cityMetre; jumps[what, default: 0] += 1; far[what] = simd_max(far[what] ?? .zero, SIMD2(simd_length(SIMD2(v.x, v.z)), abs(v.y))) }
                if now[i].clip.hasPrefix("Walk"), k % 5 == 0 { let q = SIMD2(now[i].pos.x, now[i].pos.z); if let s = layout.shore, s.distance(q) > 0.004 { wet += 1 }; if world.indoors(q) { walls += 1 } } }
        }
        return String(format: "sun %.1f–%.1f people %d steps %d", sun.rise, sun.set, people.count, steps) + " jumps \(jumps) metres along and up \(far) wet \(wet) walls \(walls)\n" + log
    }
    func roll(time: Float) -> String { var n: [String: Int] = [:]; for i in people.indices { let s = state(i, time), a = about(i, time: time); n["\(a?.title ?? "?"): \(s.inside ? "(indoors)" : a?.doing ?? "")", default: 0] += 1 }; return n.sorted { $0.key < $1.key }.map { "\($0.value) \($0.key)" }.joined(separator: "\n") }

    /// Person nearest to a point, within `reach`.
    func nearest(_ p: SIMD3<Float>, reach: Float, time: Float) -> Int? {
        var best: Int?, d = reach; for i in people.indices where isOut(i) { let v = state(i, time); if v.inside { continue }; let q = v.pos + SIMD3(0, 0.022, 0), k = simd_distance(q, p); if k < d { d = k; best = i } }; return best
    }
    /// Person closest to a view ray (for zooming onto someone).
    func pick(origin: SIMD3<Float>, dir: SIMD3<Float>, time: Float, slack: Float, seen: (SIMD3<Float>) -> Bool = { _ in true }) -> (Int, SIMD3<Float>)? {
        var best: (Int, SIMD3<Float>)?, score: Float = 1
        for i in people.indices where isOut(i) { let v = state(i, time); if v.inside { continue }; let q = v.pos + SIMD3(0, 0.024, 0), t = simd_dot(q - origin, dir); if t <= 0 { continue }; let off = simd_distance(q, origin + dir * t) / (0.014 + t * slack); if off < score, seen(q) { score = off; best = (i, q) } }
        return best
    }
    func head(_ i: Int, time: Float) -> (SIMD3<Float>, Float)? { guard people.indices.contains(i) else { return nil }; let s = state(i, time), h: Float = (["Kneel": 0.98, "Bow": 0.80, "Sit": 1.12, "Tap": 1.12, "Craft": 1.12, "Drive": 1.22, "Grind": 0.95, "Dig": 1.30, "Lurk": 1.18, "LurkBow": 1.18, "Dress": 0.95, "Hoist": 1.25, "WalkStalk": 1.42, "WalkStalkBow": 1.42, "Reap": 1.05, "Gather": 1.05, "Hoe": 1.45, "Chop": 1.42, "Fell": 1.50, "Rake": 1.45, "Mow": 1.45][s.clip] ?? 1.58) * (people[i].child ? 0.80 : 1); return (s.pos + SIMD3(0, h * people[i].scale * cityMetre, 0), s.yaw) }

    /// Someone as the ear knows them: where they are, and how far through their step or stroke (`turn` counts whole rounds of the motion).
    struct Heard { var id: Int, key: UInt64, pos: SIMD3<Float>, yaw: Float, clip: String, turn: Double, seconds: Float, act: CityAct?, trade: CityTrade?, child: Bool, female: Bool, elder: Bool, inside: Bool, home: Bool, cheer: Bool, pupils: Bool, ox: SIMD3<Float>?, tractor: Bool }
    func heard(_ i: Int, time: Float) -> Heard? {
        guard people.indices.contains(i) else { return nil }; let p = people[i], s = state(i, time), name = cast[p.avatar], a = CityAvatarStore.shared.ready(name), c = a?.clips[s.clip] ?? a?.clips["Idle"], walk = s.clip.hasPrefix("Walk") || s.clip == "Run"
        let turn = c.map { walk ? Double(s.travelled) / Double(max($0.stride * p.scale * cityMetre, 0.001)) + Double(p.seed) : Double(s.time) / Double(max($0.seconds, 0.1)) } ?? 0
        return Heard(id: i, key: UInt64(p.seed.bitPattern) &* 0x9E37_79B9_7F4A_7C15 ^ UInt64(p.avatar), pos: s.pos, yaw: s.yaw, clip: s.clip, turn: turn, seconds: c?.seconds ?? 1, act: s.act, trade: p.trade, child: p.child, female: name.contains("Female"), elder: p.life.age(civil) >= 55, inside: s.inside, home: p.phase == .home, cheer: p.cheer, pupils: p.trade == .teacher && !world.plan.pupils.isEmpty && world.plan.pupils.contains { simd_distance($0.0, SIMD2(s.pos.x, s.pos.z)) < 0.2 }, ox: s.ox?.0, tractor: s.tractor != nil)
    }
    func beats(_ h: Heard) -> [Float] { people.indices.contains(h.id) ? CityAvatarStore.shared.ready(cast[people[h.id].avatar])?.beats(h.clip) ?? [] : [] }
    /// Everyone out of doors within `reach`, nearest first.
    func around(_ p: SIMD3<Float>, _ reach: Float, time: Float) -> [Heard] {
        var near: [(Float, Int)] = []; for i in people.indices where isOut(i) { let s = state(i, time); if s.inside { continue }; let d = simd_distance(s.pos, p); if d < reach { near.append((d, i)) } }; return near.sorted { $0.0 < $1.0 }.compactMap { heard($0.1, time: time) }
    }

    /// What someone was last seen doing, so that a change of movement can be eased.
    private struct Move { var who: Float, clip: String, frame: Int, from: Int, since: Double }
    private var moves: [Int: Move] = [:]
    /// Fills `out` with this frame's visible people, grouped by avatar and detail level.
    func collect(time: Float, eye: SIMD3<Float>, planes: [SIMD4<Float>], materials: CityMaterials, wait: Bool, sharpness: Float, keep: Int? = nil, focus: Int? = nil, into out: inout [CityPersonInstance], held: inout [BattleItemInstance]) -> [Draw] {
        out.removeAll(keepingCapacity: true); held.removeAll(keepingCapacity: true); items = []; outside = 0; sheltered = 0; if people.isEmpty { return [] }; let avatars = cast.map { CityAvatarStore.shared.avatar($0, materials: materials, wait: wait) }
        let now = CACurrentMediaTime(); var groups: [[CityPersonInstance]] = Array(repeating: [], count: cast.count * 10), dressed: [Worn: (CityAvatar, CityGarment, [[CityPersonInstance]], MTLBuffer?)] = [:]
        var things: [[BattleItemInstance]] = Array(repeating: [], count: CityTool.allCases.count); func put(_ t: CityTool, _ m: simd_float4x4, _ c: SIMD3<Float>) { things[t.rawValue].append(BattleItemInstance(m: m, color: SIMD4(c, 1), misc: .zero)) }
        func seen(_ c: SIMD3<Float>, _ r: Float, _ far: Float) -> Bool { simd_distance(c, eye) * sharpness < far && !planes.contains { simd_dot($0, SIMD4(c, 1)) < -r } }
        herds(time, seen, put); toys(time, seen, put); prey(seen, put)
        // The fourteen people nearest the camera get the full detail.
        var near: [(Float, Int)] = []; if !coarse { for (i, p) in people.enumerated() where isOut(i) { let v = state(i, time); if v.inside { continue }; let c = v.pos + SIMD3(0, 0.022, 0), d = simd_distance(c, eye) * sharpness; if d < 0.40, !planes.contains(where: { simd_dot($0, SIMD4(c, 1)) < -0.045 }) { near.append((d, i)) } } }
        let fine = Set(near.sorted { $0.0 < $1.0 }.prefix(14).map(\.1))
        for (i, p0) in people.enumerated() {
            var p = p0; if let q = p.rite, q.joined { if let l = q.look { p.look = l }; if let c = q.cloth { p.cloth = c; p.cloth2 = SIMD4(SIMD3(c.x, c.y, c.z) * 0.9, 0.98) }; p.helmet = nil }
            if case .field = p.role, p.phase != .working, !p.onRound { parked(role(p, time), i, seen, put) }
            guard isOut(i) || i == keep else { continue }; let s0 = state(i, time); if s0.inside && i != keep { continue }; outside += 1; let raised = p.umbrella != nil && rain > 0.06 + 0.24 * p.seed / 60; if raised { sheltered += 1 }
            guard let a = avatars[p.avatar] else { continue }; var s = s0; if let pose { s.clip = pose }; let c = s.pos + SIMD3(0, 0.022, 0)
            if let o = s.ox, seen(o.0, 0.09, 14) { animal(.cattle, at: o.0, yaw: o.1, coat: CityBeast.cattle.build.coats[i % 5], graze: 0.12, walked: s.travelled, scale: 1, put) }
            if planes.contains(where: { simd_dot($0, SIMD4(c, 1)) < (s.tractor == nil ? -0.045 : -0.10) }) { continue }
            let d = simd_distance(c, eye) * sharpness; if d > 11 { continue }; var lod = d < 0.42 ? 0 : d < 1.5 ? 1 : 2
            guard let clip = a.clips[s.clip] ?? a.clips["Idle"] else { continue }
            var worn: CityGarment?; if var l = p.look { if pose == "Sit", !l.wear.shells.isEmpty { l.wear.seated = true }; guard let g = a.garment(l.wear, wait: wait) else { continue }; worn = g }
            // The few who stand right before the camera are drawn with sixteen times the detail as soon as it is ready.
            if !coarse, fine.contains(i) || ((i == keep || i == focus) && d < 0.40), a.closeUp(bareArms: p.look?.bareArms == true, wait: wait) != nil, worn == nil || a.closeUp(worn!, p.look!.wear, wait: wait) { lod = 3 }
            let k = p.scale * cityMetre; var u: Float
            if s.clip.hasPrefix("Walk") || s.clip == "Run" { u = s.travelled / max(clip.stride * k, 0.001) + p.seed } else { u = s.time / max(clip.seconds, 0.1) }; u -= floorf(u)
            let f = u * Float(clip.frames), i0 = min(Int(f), clip.frames - 1), i1 = (i0 + 1) % clip.frames, cs = cosf(s.yaw) * k, sn = sinf(s.yaw) * k
            var m = simd_float4x4(columns: (SIMD4(cs, 0, -sn, 0), SIMD4(0, k, 0, 0), SIMD4(sn, 0, cs, 0), SIMD4(s.pos, 1))); if s.tilt != 0 { m = m * simd_float4x4(simd_quatf(angle: s.tilt, axis: SIMD3(1, 0, 0))) }
            // Umbrellas go up one after another as it starts to rain.
            var hold: CityUmbrellaHold?; if raised, ["Walk", "Idle", "Talk", "Look"].contains(s.clip) { hold = a.umbrellas(wait: wait) }
            var i0f = clip.start + i0, i1f = clip.start + i1, part = f - Float(i0), easing = false
            // Somebody who stops walking and sets to work passes from the one movement into the other.
            if d < 5 { var b = moves[i] ?? Move(who: p.seed, clip: s.clip, frame: i0f, from: i0f, since: -1); if b.who != p.seed { b = Move(who: p.seed, clip: s.clip, frame: i0f, from: i0f, since: -1) }; if b.clip != s.clip { b.from = b.frame; b.clip = s.clip; b.since = now }; b.frame = i0f; moves[i] = b; let w = Float(now - b.since) / 0.32; if w < 1, hold == nil { easing = true; i1f = i0f; i0f = b.from; part = w * w * (3 - 2 * w) } } else { moves[i] = nil }
            func held(_ k: Int) -> simd_float4x4? { a.hold(k, i0f, i1f, part) ?? (easing && part > 0.5 ? a.hold(k, clip.start + i0, clip.start + i1, f - Float(i0)) : nil) }
            if d < 7 {      // what the hands hold, and what the head wears
                if let q = s.act { if q.tool == .game { if let h = held(0) { animal(.deer, at: s.pos, yaw: 0, coat: CityBeast.deer.build.coats[0], graze: 0.5, walked: s.travelled, scale: 1, slung: m * h, put) } } else if let t = q.tool, let h = held(0) { put(t == .spear && night && era >= 2 && p.trade == .guardian ? .lantern : t, m * h, q.color) }; if let t = q.load, let h = held(1) { put(t, m * h, q.color)
                    if t == .bow {      // the string, drawn back as far as the arrow is
                        let M = m * h; func at(_ y: Float, _ z: Float) -> SIMD3<Float> { let v = M * SIMD4(0, y, z, 1); return SIMD3(v.x, v.y, v.z) }; var mid = at(0, -0.22); if q.tool == .arrow, let g = held(0) { let v = (m * g).columns.3; mid = SIMD3(v.x, v.y, v.z) }
                        for s in [Float(0.74), -0.74] { let a = at(s, -0.22), y = mid - a, u = simd_normalize(y), x = simd_normalize(simd_cross(u, SIMD3(0.31, 0.2, 0.93))) * cityMetre, z = simd_cross(x, u); put(.bowString, simd_float4x4(columns: (SIMD4(x, 0), SIMD4(y, 0), SIMD4(z, 0), SIMD4(a, 1))), .one) }
                    } } }
                if let y = s.tractor { let g = cityMetre, x = cosf(s.yaw) * g, z = sinf(s.yaw) * g; put(.tractor, simd_float4x4(columns: (SIMD4(x, 0, -z, 0), SIMD4(0, g, 0, 0), SIMD4(z, 0, x, 0), SIMD4(s.pos.x, y, s.pos.z, 1))), s.act?.color ?? rgb(0.3, 0.03, 0.02)) }
                if let q = p.rite, q.joined { if q.garland, [.none, .band].contains(p.look?.wear.hat ?? .none), let h = a.headFrame(i0f, i1f, part) { put(.garland, m * h, .one) }; if q.ground.rows, ["Bow", "Pray", "Kneel"].contains(s.clip) { put(.prayerMat, m, [rgb(0.30, 0.05, 0.04), rgb(0.06, 0.12, 0.22), rgb(0.08, 0.18, 0.09), rgb(0.28, 0.18, 0.08)][i % 4]) } }
                if let c = p.helmet, let h = a.headFrame(i0f, i1f, part) { put(.hardHat, m * h, c) }
            }
            let slot = p.avatar * 10 + (hold == nil ? 0 : 5) + lod + (lod == 3 && p.look?.bareArms == true ? 1 : 0)
            var it = CityPersonInstance(model: m, skin: p.skin, hair: p.hair, cloth: p.cloth, cloth2: p.cloth2, anim: SIMD4(Float(i0f), Float(i1f), part, a.clothLuminance)); let old = p.child ? (0, 0) : p.life.looks(civil); it.age = SIMD4(old.0, old.1, p.seed, 0)
            if let g = worn, let l = p.look {
                it.cover = g.cover; it.age.w = g.cut; if a.capped, g.cover.z > 1, g.cover.x > 0 { it.cover.z = 0.01 }; if l.tight { it.legs = g.legs }; if !l.wear.shells.isEmpty { it.cloth = SIMD4(l.wear.wrapOnly ? l.bare : l.sleeve, 0.95 + (l.bareArms ? 2 : 0) + (l.bareLegs ? 4 : 0) + (l.wear.wrapOnly || l.bareArms ? 32 : 0)); it.cloth2 = SIMD4(l.legs, l.wear.wrapOnly ? 0.0 : (l.split == nil ? g.cover.x + 0.12 : g.knee)) }
                groups[slot].append(it)
                it.cloth = l.main; it.cloth2 = l.second; it.skin = l.trim; it.hair = l.top; it.cover = .zero; it.legs = .zero; it.age = SIMD4(l.bare, 9)
                dressed[Worn(what: ObjectIdentifier(g), raised: hold != nil), default: (a, g, [[], [], [], []], hold?.palette)].2[lod].append(it)
            } else { groups[slot].append(it); it.cover = .zero; it.legs = .zero; it.age = .zero }
            if let h = hold, let c = p.umbrella, let k = umbrellaKind {
                (it.cloth, it.cloth2, it.skin, it.hair) = (c[0], c[1], c[2], c[3]); let g = h.meshes[k.rawValue]
                dressed[Worn(what: ObjectIdentifier(g), raised: true), default: (a, g, [[], [], [], []], h.palette)].2[lod].append(it)
            }
        }
        var draws: [Draw] = []; for (g, list) in groups.enumerated() where !list.isEmpty { let a = avatars[g / 10]!; draws.append(Draw(avatar: a, lod: min(3, g % 5), first: out.count, count: list.count, bareArms: g % 5 == 4, palette: g % 10 >= 5 ? a.umbrellas(wait: false)?.palette : nil)); out += list }
        for (k, list) in things.enumerated() where !list.isEmpty { items.append(.init(mesh: k, first: held.count, count: list.count, small: CityTool(rawValue: k)!.small)); held += list }
        for (_, d) in dressed { for (l, list) in d.2.enumerated() where !list.isEmpty { draws.append(Draw(avatar: d.0, lod: l, first: out.count, count: list.count, wear: d.1, palette: d.3)); out += list } }
        return draws
    }
    /// The ox at grass and the tractor at the edge of its last furrow, while the driver is at home.
    private func parked(_ s: State, _ i: Int, _ seen: (SIMD3<Float>, Float, Float) -> Bool, _ put: (CityTool, simd_float4x4, SIMD3<Float>) -> Void) {
        if let o = s.ox, seen(o.0, 0.09, 14) { animal(.cattle, at: o.0, yaw: o.1, coat: CityBeast.cattle.build.coats[i % 5], graze: 1, walked: 0, scale: 1, put) }
        if let y = s.tractor, seen(s.pos, 0.1, 14) { let g = cityMetre, x = cosf(s.yaw) * g, z = sinf(s.yaw) * g; put(.tractor, simd_float4x4(columns: (SIMD4(x, 0, -z, 0), SIMD4(0, g, 0, 0), SIMD4(z, 0, x, 0), SIMD4(s.pos.x, y, s.pos.z, 1))), s.act?.color ?? rgb(0.3, 0.03, 0.02)) }
    }
    /// How an animal moves besides walking: galloping, and lying on its side (`roll` from 0 to 1).
    struct Gait { var gallop: Float = 0, roll: Float = 0, lift: Float = 0 }
    /// One animal: body, a neck that lowers to graze, and four legs that swing as it walks.
    @discardableResult private func animal(_ k: CityBeast, at p: SIMD3<Float>, yaw: Float, coat: SIMD3<Float>, graze: Float, walked: Float, scale: Float, gait: Gait = Gait(), slung: simd_float4x4? = nil, _ put: (CityTool, simd_float4x4, SIMD3<Float>) -> Void) -> simd_float4x4 {
        let b = k.build, g = cityMetre * b.size * scale, cs = cosf(yaw) * g, sn = sinf(yaw) * g, run = gait.gallop, step = walked / (b.stride * (1 + 1.6 * run) * g) * 2 * .pi, swing: Float = walked == 0 ? 0 : 0.42 + 0.40 * run
        var M = simd_float4x4(columns: (SIMD4(cs, 0, -sn, 0), SIMD4(0, g, 0, 0), SIMD4(sn, 0, cs, 0), SIMD4(p, 1)))
        func move(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 { var t = matrix_identity_float4x4; t.columns.3 = SIMD4(x, y, z, 1); return t }; func turn(_ a: Float, _ v: SIMD3<Float>) -> simd_float4x4 { simd_float4x4(simd_quatf(angle: a, axis: v)) }
        if run > 0 || gait.roll > 0 { let r = gait.roll; M = M * move(0, 0.80 * (1 - r) + 0.17 * r + run * 0.09 * (1 + sinf(step + 0.9)) + gait.lift, 0) * turn(r * .pi / 2, SIMD3(0, 0, 1)) * turn(-0.13 * run * sinf(step), SIMD3(1, 0, 0)) * move(0, -0.80, 0) }
        var hang: Float = 0, droop: Float = 0      // carried, the legs and the head hang down whichever way the body lies
        if let s = slung { let y = simd_normalize(s.columns.2).y, z = simd_normalize(s.columns.1).y; droop = min(1, sqrtf(y * y + z * z)); hang = atan2f(z, y); hang = min(1.0, max(-1.0, hang)); M = s * move(0, 0.40 - 0.14 * droop, 0.23 - 0.07 * droop) * simd_float4x4(columns: (SIMD4(-1, 0, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 0, 1))) * move(0, -0.80, 0) }
        put(b.body, M, coat)
        func joint(_ at: SIMD3<Float>, _ a: Float) -> simd_float4x4 { let c = cosf(a), s = sinf(a); return M * simd_float4x4(columns: (SIMD4(1, 0, 0, 0), SIMD4(0, c, s, 0), SIMD4(0, -s, c, 0), SIMD4(at, 1))) }
        put(b.neck, joint(b.neckAt, b.graze * (graze + 1.0 * droop) + sinf(step * 2) * swing * 0.06), coat)
        for (q, t, f) in [(b.foreAt, b.fore, Float(0)), (b.hindAt, b.hind, 1.6)] { for s in [Float(1), -1] {
            let walk = sinf(step + f + (s > 0 ? 0 : .pi)), leap = sinf(step + (f == 0 ? 0 : 2.5) + s * 0.30), rest = (f == 0 ? -0.35 : 0.30) + s * 0.16, a = (walk * (1 - run) + leap * run) * swing * (1 - gait.roll) + rest * (slung == nil ? gait.roll : 1 - droop) + hang * droop + (slung == nil ? 0 : sinf(walked / cityMetre * 4) * 0.05); put(t, joint(SIMD3(q.x * s, q.y, q.z), a), coat) } }
        return M
    }
    /// The deer that are being hunted, and the spear or arrow on its way.
    private func prey(_ seen: (SIMD3<Float>, Float, Float) -> Bool, _ put: (CityTool, simd_float4x4, SIMD3<Float>) -> Void) {
        for p in people where p.phase == .working && p.rite?.joined != true {
            guard case .hunt(let q) = p.role, seen(SIMD3(q.at.x, world.ground.height(q.at), q.at.y), 1.1, 14) else { continue }; func spot(_ v: SIMD2<Float>, _ up: Float = 0) -> SIMD3<Float> { let g = q.place(v); return SIMD3(g.x, world.ground.height(g) + up * cityMetre, g.y) }
            func shaft(_ tip: SIMD3<Float>, _ dir: SIMD3<Float>, _ g: Float) -> simd_float4x4 {      // `dir` runs from the point back along the shaft
                let y = -simd_normalize(dir), x = simd_normalize(simd_cross(y, abs(y.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0))), z = simd_cross(x, y), long = q.tip; return simd_float4x4(columns: (SIMD4(x * g, 0), SIMD4(y * g, 0), SIMD4(z * g, 0), SIMD4(tip - y * long * g, 1))) }
            let coats = CityBeast.deer.build.coats; for d in q.deer(p.clock) {
                let c = spot(d.pos); if !seen(c + SIMD3(0, 0.02, 0), 0.08, 11) { continue }
                let M = animal(.deer, at: c, yaw: q.yaw + d.yaw, coat: coats[abs(d.id) % coats.count] * (0.9 + 0.2 * CityGround.hash(Float(d.id % 97), 3)), graze: d.graze, walked: d.walked * cityMetre, scale: 1, gait: Gait(gallop: d.gallop, roll: d.roll), put)
                if d.struck { put(q.bow ? .arrow : .spear, M * shaft(SIMD3(0.04, 0.84, 0), SIMD3(1, 0.22 * (q.bow ? 0.4 : 1), 0), 1), .one) }
            }
            if let (u, a, b, dir, stuck) = q.flight(p.clock) {
                let w = SIMD3(sinf(q.yaw) * dir.x, dir.y, cosf(q.yaw) * dir.x), A = spot(SIMD2(a.x, a.z), a.y), B = spot(SIMD2(b.x, b.z), b.y), chord = B - A, rise = (q.bow ? 0.25 : 0.55) * cityMetre
                if stuck { put(q.bow ? .arrow : .spear, shaft(B, w, cityMetre), .one) } else { let tip = A + chord * u + SIMD3(0, rise * 4 * u * (1 - u), 0), v = chord + SIMD3(0, rise * 4 * (1 - 2 * u), 0); put(q.bow ? .arrow : .spear, shaft(tip, -v, cityMetre), .one) }
            }
        }
    }
    /// What can be heard of the hunts between two moments: the sound, where, and how loud.
    func hunted(_ since: inout [Int: Float]) -> [(String, SIMD3<Float>, Float)] {
        var out: [(String, SIMD3<Float>, Float)] = []; for (i, p) in people.enumerated() where p.phase == .working && p.rite?.joined != true { guard case .hunt(let q) = p.role else { continue }; let was = since[i] ?? p.clock; since[i] = p.clock; if p.clock > was, p.clock - was < 1 { for (s, v, g) in q.sounds(was, p.clock) { let c = q.place(v); out.append((s, SIMD3(c.x, world.ground.height(c) + 0.02, c.y), g)) } } }; return out
    }
    /// Where one of a herd is at this moment, which way it looks, how far it has stepped and how low it holds its head.
    private func beast(_ hi: Int, _ h: CityWorkplan.Herd, _ i: Int, _ time: Float) -> (SIMD2<Float>, Float, Float, Float, Float) {
        let b = h.beasts[i]
        let still = b.2 > 50, id = Float(hi * 37 + i), k = b.0, hen = k == .hen; func hash(_ n: Float, _ s: Float) -> Float { CityGround.hash(n * 0.371 + id * 1.93, s + id * 0.77) }
        var p = b.1, yaw = b.2 - (still ? 100 : 0), walked: Float = 0, head: Float = still ? (k == .dog ? 0 : 0.25) : 1
        if !still {
            let T: Float = hen ? 5 : 26 + 14 * hash(1, 5), q = time / T + hash(2, 9), n = floorf(q), f = q - n, roam: Float = (h.penned ? 0.55 : k == .sheep || k == .goat ? 0.9 : 1.5) * (hen ? 0.9 : 1) * cityMetre
            func place(_ n: Float) -> SIMD2<Float> { let a = hash(n, 1) * 6.283; return b.1 + SIMD2(cosf(a), sinf(a)) * roam * sqrtf(hash(n, 2)) }
            let u = place(n), v = place(n + 1), before = place(n - 1), d = v - u, L = simd_length(d), pace = k.build.pace * cityMetre * 0.6, go = min(0.6, L / pace / T), t = min(1, max(0, (f - (1 - go)) / max(go, 0.001)))
            func way(_ d: SIMD2<Float>) -> Float { atan2f(d.x, d.y) }; let y0 = way(u - before); var dy = (way(d) - y0).truncatingRemainder(dividingBy: 2 * .pi); if dy > .pi { dy -= 2 * .pi }; if dy < -.pi { dy += 2 * .pi }
            let lead: Float = min(0.14, 1 - go), turn = min(1, max(0, (f - (1 - go - lead)) / max(lead, 0.01))), e = turn * turn * (3 - 2 * turn); p = u + d * t; yaw = y0 + dy * e; walked = t > 0 && t < 1 ? max(0.0001, L * t) : 0
            let up = hash(n, 7) < (k == .stag || k == .deer ? 0.55 : 0.25); func s(_ a: Float, _ b: Float) -> Float { let x = min(1, max(0, (f - a) / (b - a))); return x * x * (3 - 2 * x) }; head = s(0, 0.06) * (1 - s(1 - go - 0.10, 1 - go)) * (up ? 1 - s(0.25, 0.32) + s(0.55, 0.62) : 1); if hen { head = max(0, sinf(time * 5 + id)) * (hash(floorf(time * 0.8), 3) < 0.6 ? 1 : 0) * (walked > 0 ? 0 : 1) } else { head = head * (0.94 + 0.06 * sinf(time * 1.3 + id)) }
        }
        return (p, yaw, walked, head, 0.92 + 0.16 * hash(4, 4))
    }
    /// The animals within `reach`, nearest first.
    func beasts(near q: SIMD3<Float>, _ reach: Float, time: Float) -> [(kind: CityBeast, pos: SIMD3<Float>, id: Int, penned: Bool)] {
        var out: [(Float, CityBeast, SIMD3<Float>, Int, Bool)] = []; for (hi, h) in world.plan.herds.enumerated() where simd_distance(h.center, SIMD2(q.x, q.z)) < reach + h.radius { for (i, b) in h.beasts.enumerated() { let p = beast(hi, h, i, time).0, v = SIMD3(p.x, world.ground.height(p) + 0.02, p.y), d = simd_distance(v, q); if d < reach { out.append((d, b.0, v, hi * 37 + i, h.penned)) } } }
        return out.sorted { $0.0 < $1.0 }.map { ($0.1, $0.2, $0.3, $0.4) }
    }
    /// Livestock and deer: heads down most of the time, now and then a few steps to fresh grass.
    private func herds(_ time: Float, _ seen: (SIMD3<Float>, Float, Float) -> Bool, _ put: (CityTool, simd_float4x4, SIMD3<Float>) -> Void) {
        for (hi, h) in world.plan.herds.enumerated() {
            if !seen(SIMD3(h.center.x, world.ground.height(h.center), h.center.y), h.radius + 0.25, 16) { continue }
            for (i, b) in h.beasts.enumerated() {
                let (p, yaw, walked, head, size) = beast(hi, h, i, time), k = b.0, hen = k == .hen
                let y = world.ground.height(p); if !seen(SIMD3(p.x, y + 0.02, p.y), 0.07, hen ? 3 : 11) { continue }; animal(k, at: SIMD3(p.x, y, p.y), yaw: yaw, coat: b.3, graze: head, walked: walked, scale: size, put)
            }
        }
    }
    /// Dev tool: every avatar in a row, as scanned or in the clothes of this city's age.
    func lineup(at o: SIMD2<Float>, dressed: Bool = false, clip: String? = nil, only: String? = nil) {
        func place(_ i: Int) -> Role { .spot(.init(pos: o + SIMD2(Float(i % 10) * 0.024 - 0.108, -Float(i / 10) * 0.05), yaw: 0, kind: 0)) }
        pose = clip
        if let w = only, let n = Int(w.dropFirst()) { let l = people.filter { w.first == "k" ? $0.child : !$0.child && cast[$0.avatar].contains("Female") == (w.first == "w") }; if n < l.count { var p = l[n]; p.nerve = 0; p.phase = .working; p.role = .spot(.init(pos: o, yaw: 0, kind: 0)); people = [p] }; return }      // who=w2: the third woman alone
        if dressed { let men = people.filter { !$0.child && !cast[$0.avatar].contains("Female") }, women = people.filter { !$0.child && cast[$0.avatar].contains("Female") }, kids = people.filter(\.child); people = (Array(kids.prefix(7)) + men.prefix(10) + women.prefix(13)).enumerated().map { var p = $1; p.nerve = 0; p.phase = .working; p.role = place($0 < 7 ? $0 : $0 < 17 ? $0 + 3 : $0 + 3); return p }; return }
        people = cast.indices.map { i in Person(role: place(i), avatar: i, speed: 0, scale: 1, seed: 0, skin: SIMD4(1, 1, 1, 0.2), hair: SIMD4(1, 1, 1, 1), cloth: .zero, cloth2: .zero, phase: .working) }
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
    /// Period dress for a scan.
    static func fashion(_ name: String, _ c: Climate, _ east: Bool, skin: SIMD4<Float>, _ rng: inout SplitMix64) -> CityFashion.Look? {
        guard !c.lineup, let l = CityAvatar.look[name] else { return nil }; if l.tags.contains("r"), l.tags.contains("h"), c.era == 12 { return nil }
        guard var o = CityFashion.look(era: c.era, female: name.contains("Female"), child: l.tags.contains("y"), headscarf: l.tags.contains("h") && l.tags.contains("y"), climate: c, east: east, rng: &rng) else { return nil }
        let own = CityAvatar.skin[name] ?? .one, bare = (own * 0.4 + (CityAvatar.neckSkin[name] ?? own) * 0.6) * SIMD3(skin.x, skin.y, skin.z); if o.bareLegs { o.legs = bare; o.tight = true }; if o.bareArms { o.sleeve = bare }; if !o.wear.shells.isEmpty { o.wear.bareArms = o.bareArms; o.wear.bareLegs = o.bareLegs }; o.bare = bare
        if o.wear.wrapOnly {
            o.main = SIMD4(bare, 9)      // the skin itself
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
            if c.era != 12 { w = t("r") && t("h") ? 0 : n == "Gardener_Male_01" ? 0 : t("h") || n == "Wood_Male_01" ? 0.4 : t("b") && c.era > 9 ? 6 : 3 }      // period clothes go over any scan with a bare head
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
