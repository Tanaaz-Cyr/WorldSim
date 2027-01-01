import Foundation
import simd

/// The street network as people on foot use it.
final class CityRoutes {
    private var pos: [SIMD2<Float>] = [], half: [Float] = [], mud: [Bool] = [], next: [[(Int32, Float)]] = [], grid: [SIMD2<Int32>: [Int]] = [:]
    private var trees: [Int: [Int32]] = [:]
    private let world: CityWorld
    private func cell(_ p: SIMD2<Float>) -> SIMD2<Int32> { SIMD2(Int32(floorf(p.x * 4)), Int32(floorf(p.y * 4))) }

    init(_ w: CityWorld) {
        world = w; let l = w.input.layout; var street: [Int] = []
        for (si, s) in l.streets.enumerated() where s.length > 0.02 {
            let n = max(2, Int(ceilf(s.length / 0.13)) + 1), first = pos.count, h = s.width * w.roadScale * 0.5, m = s.surfaceLevel(development: w.input.development) == 0
            for i in 0..<n { let p = s.sample(s.closed ? Float(i) / Float(n) : min(0.9999, Float(i) / Float(n - 1))).pos; grid[cell(p), default: []].append(pos.count); pos.append(p); half.append(h); mud.append(m); next.append([]); street.append(si); if i > 0 { link(pos.count - 1, pos.count - 2) } }
            if s.closed { link(first, pos.count - 1) }
        }
        for i in pos.indices { let c = cell(pos[i]); for x in Int32(-1)...1 { for z in Int32(-1)...1 { for j in grid[c &+ SIMD2(x, z)] ?? [] where j > i && street[j] != street[i] && simd_distance(pos[i], pos[j]) < 0.125 { link(i, j) } } } }
        // Streets that meet no other are joined to the rest by a footpath over open ground.
        var group = [Int](repeating: -1, count: pos.count), sizes: [Int] = []; for s in pos.indices where group[s] < 0 { var todo = [s], n = 0; group[s] = sizes.count; while let i = todo.popLast() { n += 1; for (j, _) in next[i] where group[Int(j)] < 0 { group[Int(j)] = sizes.count; todo.append(Int(j)) } }; sizes.append(n) }
        guard sizes.count > 1, let main = sizes.indices.max(by: { sizes[$0] < sizes[$1] }) else { return }
        for c in sizes.indices.sorted(by: { sizes[$0] > sizes[$1] }).dropFirst() {
            let mine = pos.indices.filter { group[$0] == c }, rest = pos.indices.filter { group[$0] == main }; var near: [(Float, Int, Int)] = []; for i in mine { var b: (Float, Int, Int)?; for j in rest { let d = simd_distance(pos[i], pos[j]); if d < b?.0 ?? 2.5 { b = (d, i, j) } }; if let b { near.append(b) } }
            if let (_, i, j) = near.sorted(by: { $0.0 < $1.0 }).first(where: { !blocked(pos[$0.1], pos[$0.2]) }) { link(i, j); for k in mine { group[k] = main } }
        }
    }
    private func link(_ a: Int, _ b: Int) { let d = simd_distance(pos[a], pos[b]) + 0.004; next[a].append((Int32(b), d)); next[b].append((Int32(a), d)) }

    /// Whether a straight walk between two points runs into a house, a yard or the water.
    private func blocked(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Bool {
        let d = simd_distance(a, b), n = Int(d / 0.03); if n < 2 { return false }; for i in 1..<n { let p = a + (b - a) * (Float(i) / Float(n)); if min(Float(i), Float(n - i)) * 0.03 > 0.035, world.solid(p) { return true }; if let s = world.input.layout.shore, s.distance(p) > -0.01 { return true } }; return false
    }
    /// The street point from which `p` is best reached.
    private func gate(_ p: SIMD2<Float>) -> Int? {
        guard !pos.isEmpty else { return nil }; let near = pos.indices.map { ($0, simd_distance_squared(pos[$0], p)) }.sorted { $0.1 < $1.1 }
        for (i, _) in near.prefix(3) where !blocked(pos[i], p) { return i }; for (i, _) in stride(from: 3, to: min(60, near.count), by: 4).map({ near[$0] }) where !blocked(pos[i], p) { return i }; return nil
    }
    private func tree(from s: Int) -> [Int32] {
        if let t = trees[s] { return t }; var dist = [Float](repeating: .infinity, count: pos.count), prev = [Int32](repeating: -1, count: pos.count), heap: [(Float, Int32)] = [(0, Int32(s))]; dist[s] = 0
        func push(_ e: (Float, Int32)) { heap.append(e); var i = heap.count - 1; while i > 0 { let p = (i - 1) / 2; if heap[p].0 <= heap[i].0 { break }; heap.swapAt(i, p); i = p } }
        func pop() -> (Float, Int32) { let top = heap[0], last = heap.removeLast(); if !heap.isEmpty { heap[0] = last; var i = 0; while true { var c = 2 * i + 1; if c >= heap.count { break }; if c + 1 < heap.count, heap[c + 1].0 < heap[c].0 { c += 1 }; if heap[i].0 <= heap[c].0 { break }; heap.swapAt(i, c); i = c } }; return top }
        while !heap.isEmpty { let (d, u) = pop(); if d > dist[Int(u)] { continue }; for (v, w) in next[Int(u)] where d + w < dist[Int(v)] { dist[Int(v)] = d + w; prev[Int(v)] = u; push((d + w, v)) } }
        trees[s] = prev; return prev
    }
    private var gates: [SIMD2<Float>: Int] = [:]
    /// A walk from a to b: straight to the street, along its right-hand side, and straight to the goal.
    func walk(_ a: SIMD2<Float>, _ b: SIMD2<Float>, lane: Float) -> [SIMD2<Float>] {
        func g(_ p: SIMD2<Float>) -> Int? { if let q = gates[p] { return q }; let q = gate(p); gates[p] = q; return q }
        if simd_distance(a, b) < 0.35, !blocked(a, b) { return [a, b] }
        guard let i = g(a), let j = g(b) else { return blocked(a, b) ? [] : [a, b] }; let t = tree(from: j); var n = [i], k = i; while k != j, t[k] >= 0, n.count < 4000 { k = Int(t[k]); n.append(k) }; if k != j { return blocked(a, b) ? [] : [a, b] }
        var out = [a]; for (q, c) in n.enumerated() {
            let u = pos[n[max(0, q - 1)]], v = pos[n[min(n.count - 1, q + 1)]], d = v - u, m = simd_length(d); if m < 1e-5 { if n.count == 1 { out.append(pos[c]) }; continue }; let r = SIMD2(-d.y, d.x) / m, off = mud[c] ? half[c] * (0.15 + 0.7 * lane) : half[c] + world.sidewalk * (0.36 + 0.42 * lane); var p = pos[c] + r * off
            for f in [Float(0.6), 0.25, 0] where world.solid(p) { p = pos[c] + r * off * f }; out.append(p) }
        out.append(b)
        // Leave out points that would mean doubling back, then round the corners.
        var i2 = 1; while i2 < out.count - 1 { let u = out[i2] - out[i2 - 1], v = out[i2 + 1] - out[i2]; if simd_length(u) < 0.012 || (simd_dot(u, v) < -0.35 * simd_length(u) * simd_length(v)) { out.remove(at: i2); i2 = max(1, i2 - 1) } else { i2 += 1 } }
        guard out.count > 2 else { return out }; var s = [out[0]]; for q in 1..<(out.count - 1) { s.append(out[q] * 0.78 + out[q - 1] * 0.22); s.append(out[q] * 0.78 + out[q + 1] * 0.22) }; s.append(out[out.count - 1]); return s
    }
}

/// One person's round: out of the door, to work or to market, and home again, for ever. Where they are is a pure function of time.
struct CityTrip {
    struct Stop { var at: Float, dwell: Float, yaw: Float, act: CityAct, inside: Bool }
    private(set) var path: [SIMD2<Float>] = [], cum: [Float] = [0], stops: [Stop] = [], legs: [CityAct] = []
    var speed: Float, phase: Float
    private var cycle: Float = 1

    init(speed s: Float, phase p: Float) { speed = s; phase = p }
    var length: Float { cum.last ?? 0 }
    /// Adds the wait at the start of a leg.
    mutating func wait(_ dwell: Float, yaw: Float, _ act: CityAct, inside: Bool) { stops.append(.init(at: length, dwell: dwell, yaw: yaw, act: act, inside: inside)) }
    /// Walks on; returns false when there is no way.
    mutating func go(_ p: [SIMD2<Float>], _ act: CityAct) -> Bool {
        guard p.count > 1 else { return false }; if path.isEmpty { path = [p[0]] }; for q in p.dropFirst() { cum.append(cum[cum.count - 1] + simd_distance(path[path.count - 1], q)); path.append(q) }; legs.append(act); return true
    }
    mutating func close() { cycle = max(1, length / max(speed, 0.004) + stops.reduce(0) { $0 + $1.dwell }) }

    private func at(_ d: Float) -> SIMD2<Float> { var lo = 0, hi = cum.count - 1; while hi - lo > 1 { let m = (lo + hi) / 2; if cum[m] <= d { lo = m } else { hi = m } }; if hi == lo { return path[0] }; return path[lo] + (path[hi] - path[lo]) * min(1, max(0, (d - cum[lo]) / max(cum[hi] - cum[lo], 1e-6))) }
    /// A moment at which this person is about to leave the house.
    func morning(_ k: Float) -> Float { (stops.first?.dwell ?? 0) * k - phase * cycle }
    struct Now { var pos: SIMD2<Float>, yaw: Float, act: CityAct, walked: Float, time: Float, walking: Bool, inside: Bool, home = false }
    /// Turns round over a moment on arriving, and again before setting off.
    private func turned(_ s: Stop, _ d: Float, _ t: Float) -> Float {
        let e: Float = 0.016, m = min(1.1, s.dwell * 0.4); func way(_ a: Float, _ b: Float) -> Float? { let v = at(min(length, b)) - at(max(0, a)); return simd_length(v) > 1e-5 ? atan2f(v.x, v.y) : nil }
        func mix(_ a: Float, _ b: Float, _ k: Float) -> Float { var x = (b - a).truncatingRemainder(dividingBy: 2 * .pi); if x > .pi { x -= 2 * .pi }; if x < -.pi { x += 2 * .pi }; let q = min(1, max(0, k)); return a + x * q * q * (3 - 2 * q) }
        if t < m, let a = way(d - e, d) { return mix(a, s.yaw, t / m) }; if t > s.dwell - m, let b = way(d, d + e) { return mix(s.yaw, b, 1 - (s.dwell - t) / m) }; return s.yaw
    }
    func now(_ time: Float) -> Now {
        var t = (time + phase * cycle).truncatingRemainder(dividingBy: cycle); if t < 0 { t += cycle }; var d: Float = 0, leg = 0
        for (i, s) in stops.enumerated() {
            let arrive = (s.at - d) / speed; if t < arrive { break }; t -= arrive; d = s.at; leg = i
            if t < s.dwell { return Now(pos: at(d), yaw: turned(s, d, t), act: s.act, walked: d, time: t, walking: false, inside: s.inside, home: i == 0) }; t -= s.dwell
        }
        d = min(length, d + t * speed); let e: Float = 0.016
        // Look along the stretch between two stops only, so that nobody walks backwards into a turn.
        let from = leg < stops.count ? stops[leg].at : 0, to = leg + 1 < stops.count ? stops[leg + 1].at : length, v = at(min(to, d + e)) - at(max(from, d - e)); return Now(pos: at(d), yaw: atan2f(v.x, v.y), act: legs[min(leg, legs.count - 1)], walked: d, time: t, walking: true, inside: false)
    }
}

/// Plans rounds that suit a trade.
struct CityRoundsmith {
    let world: CityWorld, routes: CityRoutes, era: Int
    private let plan: CityWorkplan, layout: CityMapLayout
    init(_ w: CityWorld) { world = w; routes = CityRoutes(w); plan = w.plan; layout = w.input.layout; era = min(13, max(layout.foundingEra, Int(w.input.development))) }

    private typealias Goal = (SIMD2<Float>, Float)      // a place and which way one faces there
    func gate(ofFarm i: Int) -> SIMD2<Float> { let f = layout.farms[i], q = world.fieldShapes[i].gate(0.035 / cityMetre) * cityMetre, c = cosf(f.yaw), s = sinf(f.yaw); return SIMD2(f.x + q.x * c + q.y * s, f.z - q.x * s + q.y * c) }
    func home(_ r: () -> Float) -> (SIMD2<Float>, Float) { if !plan.doors.isEmpty { return plan.doors[min(plan.doors.count - 1, Int(r() * Float(plan.doors.count)))] }; let s = layout.streets.randomStreet(r); return (s.0, s.1) }

    /// Where people of an indoor trade spend their working day.
    func workplace(_ t: CityTrade, near h: SIMD2<Float>, _ r: () -> Float) -> SIMD2<Float>? {
        if [.teacher, .priest, .scribe].contains(t) || (era < 6 && t == .clerk), let q = plan.halls.min(by: { simd_distance($0.0, h) < simd_distance($1.0, h) }) { return q.0 }
        guard plan.doors.count > 1 else { return nil }; return (0..<5).map { _ in home(r).0 }.filter { simd_distance($0, h) > 0.5 }.min { simd_distance($0, h) < simd_distance($1, h) }
    }
    static func indoors(_ t: CityTrade, era: Int) -> Bool { [.scribe, .priest, .clerk, .teacher, .printer, .scientist, .factoryHand, .shopkeeper, .technician].contains(t) || (t == .driver && era >= 9) }
    /// A day off: to the market or the shops, to a friend or the park, and home.
    func errand(home h: (SIMD2<Float>, Float), speed: Float, _ r: () -> Float) -> CityTrip? {
        var trip = CityTrip(speed: speed, phase: r()), here = h.0; let lane = r(), stroll = CityAct(clip: "Walk", doing: "out for a walk"); trip.wait(14 + 26 * r(), yaw: h.1, CityAct(clip: "Idle", doing: "at home"), inside: true); var bag = false
        for _ in 0..<2 {
            let k = r(); var g: (SIMD2<Float>, Float), act: CityAct, out = stroll, inside = false
            if k < 0.45, !plan.stalls.isEmpty { g = plan.stalls[min(plan.stalls.count - 1, Int(r() * Float(plan.stalls.count)))]; act = CityAct(clip: "Talk", doing: "shopping at the market"); out.doing = "going shopping"; bag = true }
            else if k < 0.6, let p = plan.parks.min(by: { simd_distance($0.0, h.0) < simd_distance($1.0, h.0) }) { g = (p.0 + SIMD2(r() - 0.5, r() - 0.5) * p.1, r() * 6); act = CityAct(clip: "Look", doing: "enjoying the park") }
            else { let d = (0..<4).map { _ in home(r) }.min { simd_distance($0.0, here) < simd_distance($1.0, here) }!; g = (d.0, d.1 + .pi); inside = true; act = CityAct(clip: "Idle", doing: r() < 0.5 ? "visiting a friend" : "in a shop"); out.doing = "going to see a friend" }
            if !trip.go(routes.walk(here, g.0, lane: lane), out) { return nil }; trip.wait(18 + 26 * r(), yaw: g.1, act, inside: inside); here = g.0
        }
        if !trip.go(routes.walk(here, h.0, lane: lane), bag ? CityAct(clip: "WalkCarry", load: .basket, doing: "taking the shopping home") : CityAct(clip: "Walk", doing: "walking home")) || trip.length < 0.05 { return nil }; trip.close(); return trip
    }

    func trip(for t: CityTrade, home h: (SIMD2<Float>, Float), farm: Int?, speed: Float, _ r: () -> Float) -> CityTrip? {
        func any<T>(_ a: [T]) -> T? { a.isEmpty ? nil : a[min(a.count - 1, Int(r() * Float(a.count)))] }
        func toward(_ p: SIMD2<Float>, _ c: SIMD2<Float>) -> Goal { (p, atan2f(c.x - p.x, c.y - p.y)) }
        func site(_ k: [CityWorkplan.Kind]) -> Goal? { any(plan.sites.filter { k.contains($0.kind) }).map { ($0.pos, $0.yaw + .pi) } }
        func door() -> Goal { let d = home(r); return (d.0, d.1 + .pi) }
        func hall() -> Goal? { any(plan.halls).map { ($0.0, $0.1 + .pi) } }
        func jitter(_ g: Goal, _ m: Float) -> Goal { (g.0 + SIMD2(r() - 0.5, r() - 0.5) * 2 * m * cityMetre, g.1) }
        func market() -> Goal? { any(plan.stalls) }; func back() -> Goal { market().map { jitter($0, 0.4) } ?? door() }; let old = era <= 2
        let walk = CityAct(clip: "Walk", doing: "walking home"), idle = CityAct(clip: "Idle", doing: "waiting"), look = CityAct(clip: "Look", doing: "looking round"), talk = CityAct(clip: "Talk", doing: market().map { _ in "bargaining at the market" } ?? "talking with a neighbour")
        func load(_ l: CityTool, _ d: String, _ clip: String = "WalkCarry", _ c: SIMD3<Float> = SIMD3(0.40, 0.33, 0.24)) -> CityAct { CityAct(clip: clip, load: l, color: c, doing: d) }
        func tool(_ l: CityTool, _ d: String, _ clip: String = "WalkStaff") -> CityAct { CityAct(clip: clip, tool: l, doing: d) }
        /// Goals in turn, each with the walk there, what is done there, and for how long; and the walk home.
        var goals: [(Goal, CityAct, CityAct, Float, Bool)] = [], last = walk, rest = 6 + 16 * r()
        func to(_ g: Goal?, _ out: CityAct, _ there: CityAct, _ s: Float, inside: Bool = false) { if let g { goals.append((g, out, there, s * (0.7 + 0.6 * r()), inside)) } }
        func into(_ g: Goal?, _ out: CityAct, _ what: String, _ s: Float = 26) { to(g, out, CityAct(clip: "Idle", doing: what), s, inside: true) }
        let head = era <= 5 && r() < 0.5
        switch t {
        case .hunter:
            guard let g = plan.hunting else { return nil }; to(jitter((g, r() * 6), 6), tool(.spear, "going out to hunt"), tool(.spear, "watching for game", "Staff"), 22); last = CityAct(clip: "WalkShoulder", tool: .game, doing: "bringing home a deer")
        case .gatherer:
            guard let g = plan.forest ?? plan.pastures.first else { return nil }; to(jitter((g, r() * 6), 8), load(.weaving, "going out to gather"), CityAct(clip: "Gather", load: .basket, doing: "gathering roots and herbs"), 30); last = head ? load(.basketHead, "bringing home what was gathered", "WalkHead") : load(.basket, "bringing home what was gathered")
        case .woodcutter:
            guard let g = plan.forest else { return nil }; to(jitter((g, r() * 6), 3), tool(old && era == 0 ? .axeStone : .axe, "going to the wood", "WalkShoulder"), look, 8); last = load(.firewood, "carrying firewood home")
        case .farmer:
            guard let i = farm, layout.farms.indices.contains(i) else { return nil }; let f = layout.farms[i], g = toward(gate(ofFarm: i), SIMD2(f.x, f.z))
            to(jitter(g, 0.8), tool(era == 0 ? .hoeStone : .hoe, "going to the fields", "WalkShoulder"), tool(era == 0 ? .hoeStone : .hoe, "looking over the crop", "Staff"), 12); last = era >= 2 && r() < 0.4 ? load(.barrow, "wheeling a load from the fields", "WalkPush", CityTool.straw * 0.7) : load(r() < 0.5 ? .grainBasket : .sack, "carrying food from the fields")
        case .herder:
            guard let g = any(plan.pastures) else { return nil }; to(jitter((g, r() * 6), 2), tool(.crook, "going to the herd"), tool(.crook, "minding the herd", "Staff"), 24); last = load(.bucket, "carrying milk home", "WalkCarry", SIMD3(0.62, 0.60, 0.54))
        case .fisher:
            guard let w = plan.water else { return nil }; let g: Goal = layout.shore.map { s in let u = simd_dot(w, s.along) + (r() - 0.5) * 0.6, f = s.facing(u); return (s.point(u, out: -0.05), atan2f(f.x, f.y)) } ?? (w, 0); to(g, walk, CityAct(clip: "Look", doing: "looking over the catch"), 8); goals[0].1.doing = "going down to the water"; to(back(), load(.fishBasket, "carrying the catch"), talk, 14)
        case .waterCarrier:
            guard let w = plan.water else { return nil }; let g = layout.shore.map { s in let u = simd_dot(w, s.along) + (r() - 0.5) * 0.5; return s.point(u, out: -0.045) } ?? w; to(jitter((g, r() * 6), 0.5), head ? load(.jarHead, "going for water", "WalkHead") : load(.bucket, "going for water"), CityAct(clip: "Look", doing: "filling up with water"), 9); last = head ? load(.jarHead, "carrying water home", "WalkHead") : load(.bucket, "carrying water home", "WalkCarry", rgb(0.05, 0.07, 0.08))
        case .washer: guard let w = plan.water else { return nil }; to(jitter((w, r() * 6), 1.5), head ? load(.basketHead, "taking washing to the water", "WalkHead") : load(.cloth, "taking washing to the water"), talk, 14); goals[0].2.doing = "talking at the water"; last = load(.cloth, "bringing clean washing home", "WalkCarry", rgb(0.46, 0.43, 0.37))
        case .porter:
            let far = site(CityWorkplan.Kind.all) ?? door(); if era >= 9 { to(far, load(.handTruck, "moving goods", "WalkPush"), look, 9); to(door(), load(.handTruck, "moving goods", "WalkPush"), idle, 8) } else { to(far, walk, look, 8); goals[0].1.doing = "going for a load"; to(back(), load([.sack, .crate, .jar, .sack][Int(r() * 3.99)], "carrying goods"), idle, 8) }
        case .driver where era < 9: let c = [rgb(0.20, 0.14, 0.085), CityTool.straw * 0.8, rgb(0.28, 0.25, 0.20)][Int(r() * 2.99)]; to(site(CityWorkplan.Kind.all) ?? door(), load(.barrow, "wheeling a load", "WalkPush", c), look, 9); to(back(), load(.barrow, "wheeling a load", "WalkPush", c), idle, 9)
        case .trader:
            let g = head ? load(r() < 0.5 ? .basketHead : .jarHead, "taking goods to market", "WalkHead") : load([.basket, .crate, .cloth, .sack][Int(r() * 3.99)], era == 0 ? "carrying goods to barter" : "taking goods to market", "WalkCarry", SIMD3(0.10 + 0.4 * r(), 0.09 + 0.2 * r(), 0.08 + 0.2 * r())); to(back(), g, talk, 26); if r() < 0.5 { to(door(), walk, talk, 14); goals[goals.count - 1].1.doing = "calling on a customer"; goals[goals.count - 1].2.doing = "talking with a customer" }
        case .potter: to(back(), load(.pot, "taking pots to market"), talk, 20)
        case .weaver, .dyer: to(back(), load(.cloth, "delivering cloth", "WalkCarry", SIMD3(0.12 + 0.35 * r(), 0.06 + 0.25 * r(), 0.05 + 0.25 * r())), talk, 18)
        case .tanner, .cobbler: to(site([.hides, .cobbler]) ?? back(), load(.hides, "carrying hides"), look, 12); to(back(), load(.leather, "delivering leather"), talk, 14)
        case .basketMaker: to(back(), load(.weaving, "taking baskets to market"), talk, 18)
        case .miller: to(site([.bakery]) ?? door(), load(.sack, "carrying flour"), idle, 10)
        case .baker, .cook: to(door(), load(.breadTray, "delivering bread"), idle, 7); to(back(), load(.breadTray, "delivering bread"), talk, 9)
        case .smith, .mechanic: to(site([.woodpile, .smithy, .garage]) ?? door(), walk, look, 9); goals[0].1.doing = "going to the workshop"; to(door(), load(.crate, "delivering tools"), idle, 9)
        case .carpenter: to(site([.building, .carpentry]) ?? door(), CityAct(clip: "WalkShoulder", tool: .planks, doing: "carrying timber"), look, 12)
        case .mason, .builder: to(site([.building, .masonry]) ?? door(), era == 0 ? load(.firewood, "carrying poles for a hut") : load(era < 3 ? .crate : .bricks, "carrying building materials"), look, 12); goals.append((door(), walk, look, 12, false)); goals[1].1.doing = "going to a building job"; goals[1].2.doing = "measuring up a job"
        case .scribe, .priest, .clerk, .teacher, .printer, .scientist:
            let books = era >= 1 && r() < (era < 10 ? 0.6 : 0.2); into(t == .teacher || t == .scribe || t == .priest || era < 6 ? hall() ?? door() : door(), books ? load(era <= 2 ? .clayTablet : .books, "going to work") : walk, t == .priest ? "at prayer" : t == .teacher ? "teaching indoors" : "working indoors", 34); goals[0].1.doing = "going to work"
        case .healer: into(door(), load(.basket, "visiting the sick"), "with a patient", 16); into(door(), load(.basket, "visiting the sick"), "with a patient", 16)
        case .courier: for _ in 0..<3 { to(door(), load(era >= 3 && era < 9 ? .books : .parcel, "delivering"), idle, 6) }
        case .police, .guardian: for _ in 0..<3 { let s = layout.streets.randomStreet(r); to((s.0, s.1 + 1.57), t == .police || era >= 9 ? walk : tool(era < 6 ? .spear : .lantern, "on patrol"), t == .police || era >= 9 ? look : tool(era < 6 ? .spear : .lantern, "keeping watch", "Staff"), 12) }; for i in goals.indices { goals[i].1.doing = "on patrol"; goals[i].2.doing = "keeping watch" }; last = goals[0].1; rest = 3
        case .gardener: guard let g = any(plan.parks) else { return nil }; to((g.0, g.2), load(.barrow, "wheeling soil to the park", "WalkPush", rgb(0.08, 0.055, 0.035)), look, 10); last = load(.barrow, "wheeling cuttings", "WalkPush", rgb(0.10, 0.17, 0.04))
        case .boatman: guard let s = any(world.harbour?.spots.filter { $0.lift <= 0 } ?? []) else { return nil }; to((s.pos, s.yaw), walk, look, 12); goals[0].1.doing = "going to the harbour"; to(back(), load(era >= 9 ? .crate : .sack, "carrying cargo"), idle, 9)
        case .entertainer, .sweeper: return nil
        case .knapper: to(back(), load(.weaving, "trading flint blades"), talk, 16)
        case .factoryHand, .shopkeeper, .technician, .driver: into(door(), r() < 0.2 ? load(.parcel, "going to work") : walk, t == .shopkeeper ? "serving in the shop" : t == .driver ? "out driving" : t == .factoryHand ? "at the machines" : "at work indoors", 32); goals[0].1.doing = "going to work"
            if r() < 0.4, let m = market() { to(m, walk, talk, 12); goals[goals.count - 1].1.doing = "going shopping"; last = load(.basket, "taking the shopping home") }
        }
        guard !goals.isEmpty else { return nil }
        var trip = CityTrip(speed: speed, phase: r()); let lane = r(); trip.wait(rest, yaw: h.1, CityAct(clip: "Idle", doing: "at home"), inside: true); var here = h.0
        for g in goals { if !trip.go(routes.walk(here, g.0.0, lane: lane), g.1) { return nil }; trip.wait(g.3, yaw: g.0.1, g.2, inside: g.4); here = g.0.0 }
        if !trip.go(routes.walk(here, h.0, lane: lane), last) || trip.length < 0.05 { return nil }; trip.close(); return trip
    }
}
extension CityWorkplan.Kind { static let all: [CityWorkplan.Kind] = [.hides, .knapping, .baskets, .pottery, .weaving, .bakery, .smithy, .carpentry, .masonry, .woodpile, .cobbler, .pen, .cooking, .building, .garage, .kiosk, .printing, .servers] }
extension [CityStreet] {
    func randomStreet(_ r: () -> Float) -> (SIMD2<Float>, Float) { guard !isEmpty else { return (.zero, 0) }; let s = self[Swift.min(count - 1, Int(r() * Float(count)))], a = s.sample(0.05 + 0.9 * r()), n = SIMD2(-a.tangent.y, a.tangent.x) * (r() < 0.5 ? 1 : -1); return (a.pos + n * s.width * 0.55, atan2f(a.tangent.x, a.tangent.y)) }
}

/// The hands of one field: who does what, from ploughing to harvest, worked out from the state of the crop.
struct CityFieldCrew {
    let farm: CityFarm, crop: String, era: Int, shape: CityFieldShape
    struct Now { var x: Float, z: Float, yaw: Float, act: CityAct, walked: Float, time: Float, ox: (x: Float, z: Float, yaw: Float)?, tractor: Bool }
    private static let grain: Set<String> = ["Wheat", "Rye", "Barley", "Oats", "Millet", "Sorghum", "Rice", "Flax", "Maize", "Sugarcane"]

    static func size(_ f: CityFarm, era: Int) -> Int { let a = f.halfW * f.halfD * 6400; return max(2, min(era <= 8 ? 6 : era == 9 ? 4 : 2, Int(a / (era <= 8 ? 110 : 200)))) }

    /// Metres and seconds in the field's own frame; nil when there is nothing for this hand to do.
    func now(_ j: Int, of n: Int, _ time: Float, look: CityCropLook, work: CityCropLook.Work, seed: Float) -> Now? {
        let W = farm.halfW / cityMetre - 0.9, D = farm.halfD / cityMetre - 0.9; guard W > 1, D > 1 else { return nil }; let stone = era == 0, modern = era >= 10, grain = Self.grain.contains(crop), orchard = look.single || look.kind == .vine, name = crop.lowercased()
        let hoe: CityTool = stone ? .hoeStone : .hoe
        /// Round and round a long loop, as with a plough, in the straight-sided heart of the field.
        func loop(_ act: CityAct, r: Float, pace: Float, ahead: Float = 0, tractor: Bool = false) -> Now {
            let W = max(1, shape.heart.h.x - 0.9), D = max(1, shape.heart.h.y - 0.9); func lay(_ p: (Float, Float, Float)) -> (Float, Float, Float) { let z = p.1 + shape.heart.c.y, q = shape.bent(p.0 + shape.heart.c.x, z); return (q.x, q.y, p.2 + shape.turn(z) * abs(cosf(p.2))) }
            let R = min(r, W * 0.9, max(0.8, D * 0.6)), h = max(0.2, D - R), L = 4 * h + 2 * .pi * R, laps = max(1, Int((W - R) / max(R * 0.8, 1))), walked = time * pace + seed * 7
            func at(_ q: Float) -> (Float, Float, Float) { var a = q.truncatingRemainder(dividingBy: L); if a < 0 { a += L }; let lap = Int(floorf(q / L)); func c(_ k: Int) -> Float { let m = 2 * laps, i = ((k % m) + m) % m; return (Float(i < laps ? i : m - i) / Float(laps) * 2 - 1) * max(0, W - R) }
                let x0 = c(lap) + (c(lap + 1) - c(lap)) * min(1, max(0, (a - (L - 2 * h)) / (2 * h))), y: Float
                if a < 2 * h { return (x0 - R, a - h, 0) }; if a < 2 * h + .pi * R { let t = (a - 2 * h) / R; y = t; return (x0 - cosf(t) * R, h + sinf(t) * R, y) }; if a < 4 * h + .pi * R { return (x0 + R, h - (a - 2 * h - .pi * R), .pi) }; let t = (a - 4 * h - .pi * R) / R; return (x0 + cosf(t) * R, -h - sinf(t) * R, .pi + t) }
            let p = lay(at(walked)); var o = Now(x: p.0, z: p.1, yaw: p.2, act: act, walked: walked * cityMetre, time: time, ox: nil, tractor: tractor); if ahead > 0 { let q = lay(at(walked + ahead)); o.ox = (q.0, q.1, q.2) }; return o
        }
        /// A place in the plot brought inside the bounds. Among trees it moves by whole gaps, to stay beside one.
        func lay(_ x0: Float, _ z0: Float, _ yaw: Float) -> (Float, Float, Float) {
            if shape.uneven == 0 { return (x0, z0, yaw) }; var x = x0, z = z0; let a = max(shape.left + 2.5, shape.span.0), b = min(shape.right - 2.5, shape.span.1); guard b > a else { let q = shape.bent(shape.heart.c.x, shape.heart.c.y); return (q.x, q.y, yaw) }
            func ends(_ x: Float, _ e: Float) -> (Float, Float) { (max(shape.low(x - e), shape.low(x), shape.low(x + e)), min(shape.high(x - e), shape.high(x), shape.high(x + e))) }
            if orchard, work != .rest {      // the trees stand as `CityWorld.farms` sets them out
                let g = look.step, n = max(1, Int((shape.right - shape.left) / g.x)), off = x0 - ((x0 / g.x - 0.5 * Float(Int(2 * (W + 0.9) / g.x) % 2 == 0 ? 1 : 0)).rounded() + 0.5 * Float(Int(2 * (W + 0.9) / g.x) % 2 == 0 ? 1 : 0)) * g.x
                let i = min(n - 1, max(0, Int((x0 + W) / (2 * W) * Float(n)))), row = (Float(i) + 0.5 - Float(n) / 2) * g.x + (shape.left + shape.right) / 2, (lo, hi) = ends(row, g.x * 0.42), fit = max(1, Int((hi - lo) / g.y))
                let k = min(fit - 1, max(0, Int((z0 + D) / (2 * D) * Float(fit)))); x = min(shape.right - 0.5, max(shape.left + 0.5, row + off)); z = (Float(k) + 0.5 - Float(fit) / 2) * g.y + (lo + hi) / 2
            } else { x = a + (b - a) * (x + W) / (2 * W); let (l, h) = ends(x, 0.8), lo = l + 0.9, hi = max(lo, h - 0.9); z = lo + (hi - lo) * (z + D) / (2 * D) }
            let q = shape.bent(x, z); return (q.x, q.y, yaw + shape.turn(z))
        }
        /// Along the rows, stopping to work every few steps.
        func rows(_ act: CityAct, _ carry: CityAct, dwell: Float, gap: SIMD2<Float>, beside: Float = 0) -> Now {
            let nz = max(1, Int(2 * D / gap.y)), nx = max(1, Int(2 * W / gap.x / Float(n))), lane = -W + 2 * W * (Float(j) + 0.5) / Float(n), step: Float = 0.75, one = dwell + gap.y / step
            let k0 = (time + seed * 40) / one, k = Int(k0), f = (k0 - Float(k)) * one, total = nz * nx * 2; func spot(_ k: Int) -> (Float, Float, Float) { var i = k % total; if i >= nz * nx { i = total - 1 - i }; let row = i / nz, m = i % nz, up = row % 2 == 0; let fx = (Float(row) + 0.5 - Float(nx) / 2) * gap.x, fz = (Float(m) + 0.5 - Float(nz) / 2) * gap.y; let snap = orchard ? (floorf((lane + fx) / gap.x) + 0.5 * Float(Int(2 * (W + 0.9) / gap.x) % 2 == 0 ? 1 : 0)) * gap.x : lane + fx; return lay(min(W, max(-W, snap + beside)), up ? fz : -fz, up ? 0 : .pi) }
            let a = spot(k), b = spot(k + 1), go = min(one * 0.9, max(one - dwell, simd_distance(SIMD2(a.0, a.1), SIMD2(b.0, b.1)) / 1.3)), dwell = one - go; if f < dwell {      // a longer way to the next row takes longer
                return Now(x: a.0, z: a.1, yaw: beside != 0 ? -.pi / 2 : a.2, act: act, walked: 0, time: f, ox: nil, tractor: false) }
            let t = (f - dwell) / (one - dwell), d = SIMD2(b.0 - a.0, b.1 - a.1), L = simd_length(d); return Now(x: a.0 + d.x * t, z: a.1 + d.y * t, yaw: L > 0.01 ? atan2f(d.x, d.y) : a.2, act: carry, walked: L * t * cityMetre, time: f, ox: nil, tractor: false)
        }
        func with(_ t: CityTool, _ s: String) -> CityAct { CityAct(clip: "WalkStaff", tool: t, doing: s) }
        func carrying(_ t: CityTool, _ s: String) -> CityAct { CityAct(clip: "WalkCarry", load: t, doing: s) }
        let drive = CityAct(clip: "Drive", color: rgb(0.34, 0.035, 0.025), doing: "")
        switch work {
        case .plough:
            if modern { if j == 0 { var a = drive; a.doing = "ploughing with a tractor"; return loop(a, r: 4.2, pace: 1.7, tractor: true) }; return nil }
            if era >= 1, j == 0, D > 4, shape.heart.h.y > 5 { return loop(CityAct(clip: "WalkPush", load: .plough, doing: "ploughing with an ox"), r: 2.4, pace: 0.72, ahead: 4.0) }
            let d = j % 2 == 0 ? "breaking the ground" : "turning the soil"; return rows(CityAct(clip: j % 2 == 0 || stone ? "Hoe" : "Dig", tool: j % 2 == 0 || stone ? hoe : .spade, doing: d), with(j % 2 == 0 || stone ? hoe : .spade, d), dwell: 13.2, gap: [1.4, 0.9])
        case .sow:
            if modern, j == 0 { var a = drive; a.doing = "sowing \(name) with a tractor"; return loop(a, r: 4.2, pace: 1.7, tractor: true) }
            if look.paddy || ["Vegetables", "Taro", "Sugarcane", "Potatoes", "Bananas"].contains(crop) { let s = "planting out \(name)"; return rows(CityAct(clip: "Gather", load: .basket, doing: s), carrying(.basket, s), dwell: 6.0, gap: [1.2, 0.8]) }
            if j % 3 == 2 { return rows(CityAct(clip: "Rake", tool: .rake, doing: "covering the seed"), with(.rake, "covering the seed"), dwell: 6.4, gap: [1.4, 0.9]) }
            return loop(CityAct(clip: "WalkSow", load: .seedbag, doing: "sowing \(name) by hand"), r: 1.4 + Float(j) * 0.9, pace: 0.95)
        case .tend:
            if orchard { if j > 1 { return nil }; return rows(CityAct(clip: "Hoe", tool: hoe, doing: "hoeing between the \(name)"), with(hoe, "hoeing between the \(name)"), dwell: 13.2, gap: [max(2.3, look.step.x), 2.0], beside: look.step.x * 0.5) }
            if j >= max(2, (n + 1) / 2) { return nil }; if j % 2 == 1 { let s = "pulling weeds from the \(name)"; return rows(CityAct(clip: "Gather", load: .basket, doing: s), carrying(.basket, s), dwell: 6.0, gap: [1.4, 0.9]) }
            return rows(CityAct(clip: "Hoe", tool: hoe, doing: "hoeing the \(name)"), with(hoe, "hoeing the \(name)"), dwell: 6.6, gap: [1.4, 0.9])
        case .harvest:
            if modern, j == 0, grain || !look.single { var a = drive; a.doing = "harvesting \(name)"; return loop(a, r: 4.2, pace: 1.5, tractor: true) }
            if !grain { let s = "harvesting \(name)", dig = ["Potatoes", "Turnips", "Taro"].contains(crop) && j % 2 == 0; return dig ? rows(CityAct(clip: "Dig", tool: stone ? .paddle : .spade, doing: "digging up \(name)"), with(stone ? .paddle : .spade, s), dwell: 5.4, gap: [1.3, 0.8]) : rows(CityAct(clip: "Gather", load: .basket, doing: s), carrying(.basket, s), dwell: 6.0, gap: [1.3, 0.8]) }
            if j == n - 1, n > 2 { return loop(carrying(.sheaf, "carrying in the \(name)"), r: 1.8, pace: 1.05) }
            if era >= 5, era < 10, !["Maize", "Sugarcane", "Sorghum", "Rice"].contains(crop) { return rows(CityAct(clip: "Mow", tool: .scythe, doing: "mowing \(name) with a scythe"), with(.scythe, "mowing \(name) with a scythe"), dwell: 6.0, gap: [1.9, 0.6]) }
            let k: CityTool = stone ? .sickleFlint : .sickle, s = "cutting \(name) with a \(stone ? "flint " : "")sickle"; return rows(CityAct(clip: "Reap", tool: k, load: .sheaf, doing: s), carrying(.sheaf, s), dwell: 5.6, gap: [1.3, 0.7])
        case .clear:
            if j == 0 { return loop(carrying(.sheaf, "carrying in the \(name)"), r: 2, pace: 1.05) }; if j % 2 == 0 { return rows(CityAct(clip: "Gather", load: .basket, doing: "gleaning the stubble"), carrying(.basket, "gleaning the stubble"), dwell: 6.0, gap: [1.6, 1.2]) }; return rows(CityAct(clip: "Rake", tool: .rake, doing: "raking up the straw"), with(.rake, "raking up the straw"), dwell: 6.4, gap: [1.7, 0.9])
        case .pick: let s = "picking \(name)"; return rows(CityAct(clip: "Pick", doing: s), carrying(.basket, s), dwell: 14.4, gap: look.kind == .vine ? [look.step.x, 1.3] : look.step, beside: look.kind == .vine ? 0.75 : 1.0)
        case .prune: if j > 2 { return nil }; return rows(CityAct(clip: "Pick", doing: "pruning the \(name)"), with(era < 1 ? .axeStone : .axe, "pruning the \(name)"), dwell: 14.4, gap: look.kind == .vine ? [look.step.x, 1.3] : look.step, beside: look.kind == .vine ? 0.75 : 1.0)
        case .rest: if j > 0 { return nil }; return rows(CityAct(clip: "Dig", tool: stone ? .paddle : .spade, doing: "clearing the ditch"), with(stone ? .paddle : .spade, "clearing the ditch"), dwell: 16.2, gap: [2 * W, 1.0], beside: W)
        }
    }
}
