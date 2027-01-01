import Foundation
import simd

/// The working waterfront of a settlement, set into the natural shore and rebuilt from age to age: canoes drawn up
/// on the bank, a plank jetty, landings on piles with wooden derricks, stone quays that follow the shoreline, iron
/// cranes and steamers, and only in modern cities the wide flat terminal with gantry cranes and container ships.
struct CityHarbour {
    typealias V = SIMD3<Float>
    /// Something afloat. `loop` > 0 makes it sail an oval that long (units) beside the shore.
    struct Boat { var kind: CityProp; var pos: SIMD2<Float>; var yaw: Float; var color: SIMD3<Float>; var scale: Float = 1; var u: Float = 0, out: Float = 0, loop: Float = 0, wide: Float = 0, pace: Float = 0.05, phase: Float = 0 }

    let layout: CityMapLayout, ground: CityGround, shore: CityShore, era: Int, population: Double, trade: Float
    /// 0 a hamlet without a landing, 1 village, 2 town, 3 city.
    let size: Int
    private(set) var pieces: [(at: SIMD2<Float>, mesh: [CityVertex])] = []
    private(set) var props: [(CityProp, CityPropInstance)] = []
    private(set) var boats: [Boat] = [], lamps: [SIMD4<Float>] = [], spots: [CityWorld.Spot] = [], reeds: [SIMD2<Float>] = []
    /// Ground to keep clear of houses and trees: centre, half size, yaw.
    private(set) var plots: [(SIMD2<Float>, SIMD2<Float>, Float)] = []
    private(set) var beam: SIMD3<Float>?

    private var rng: SplitMix64, a = CityArchitect(), here = Site(q: .zero, c: 1, s: 0, yaw: 0, u: 0)
    private let blocked: (SIMD2<Float>, Float) -> Bool
    private let wl: Float      // water level in metres

    /// A place on the bank: +z points out over the water, metres.
    struct Site { var q: SIMD2<Float>, c: Float, s: Float, yaw: Float, u: Float
        func at(_ x: Float, _ z: Float) -> SIMD2<Float> { q + SIMD2(x * c + z * s, -x * s + z * c) * cityMetre } }

    private static let plank = rgb(0.27, 0.195, 0.125), pile = rgb(0.135, 0.095, 0.062), grey = rgb(0.30, 0.265, 0.215), hemp = rgb(0.34, 0.27, 0.17), paints = [rgb(0.03, 0.10, 0.24), rgb(0.34, 0.035, 0.03), rgb(0.03, 0.20, 0.17), rgb(0.55, 0.56, 0.54), rgb(0.40, 0.22, 0.03)]

    init?(layout l: CityMapLayout, ground g: CityGround, development: Double, population pop: Double, trade t: Float, blocked b: @escaping (SIMD2<Float>, Float) -> Bool) {
        guard let s = l.shore else { return nil }
        layout = l; ground = g; shore = s; era = min(13, max(l.foundingEra, Int(development))); population = pop; trade = t; blocked = b; wl = s.level / cityMetre
        size = pop < 60 ? 0 : pop < 500 ? 1 : pop < 3000 ? 2 : 3; rng = SplitMix64(seed: l.seed ^ 0x4841_5242_4F55_52); a.era = era; a.trad = .of(l.biome); a.rng = SplitMix64(seed: l.seed ^ 0x5049_4552)
        natural()
        let frozen = l.biome == .iceCap || l.biome == .seaIce
        if size > 0 {
            switch era {
            case 0: stoneAge(frozen)
            case 1, 2: early(frozen)
            case 3: classical(frozen)
            case 4: northern(frozen)
            case 5: medieval(frozen)
            case 6...8: size == 1 ? medieval(frozen) : stoneHarbour(frozen)
            case 9, 10: size == 1 ? medieval(frozen) : industrial(frozen)
            default: size == 3 ? terminal(frozen) : modernSmall(frozen)
            }
        }
        if !frozen { traffic() }
        if frozen { boats = [] }
    }

    /// What the city window says about the harbour drawn for this age and size.
    static func about(layout l: CityMapLayout, development: Double, population pop: Double) -> (String, String) {
        if l.biome == .iceCap || l.biome == .seaIce { return ("Frozen shore", "The water is iced over and no boats are out.") }
        if pop < 60 { return ("Natural shore", "Too few people live here to keep a landing.") }
        let village = pop < 500, city = pop >= 3000
        switch min(13, max(l.foundingEra, Int(development))) {
        case 0: return ("Stone Age landing", "Boats are drawn up on the bare shore beside a few poles and planks.")
        case 1, 2: return ("Early landing", "Short plank jetties on driven piles, with boats pulled up on the bank.")
        case 3: return ("Classical harbour", village ? "A small landing for fishing and cargo boats." : "A stone mole and quay with merchantmen alongside.")
        case 4: return ("Early medieval landing", "Narrow jetties on piles run out from the natural bank, with longships beside them.")
        case 5: return ("Medieval wharf", "Timber platforms at several heights, with stairs, jib cranes, barrels and cargo boats.")
        case 6...8: return village ? ("Timber wharf", "Small timber platforms with stairs and cargo boats.") : ("Stone harbour", "Stone quays with sailing ships alongside.")
        case 9, 10: return village ? ("Timber wharf", "Small timber platforms with stairs and cargo boats.") : ("Industrial docks", "Quays with brick sheds, cranes and steamers.")
        default: return city ? ("Container port", "A flat concrete terminal with ship-to-shore cranes, container stacks and container ships.") : ("Small modern harbour", "A small working harbour and boats between natural banks.")
        }
    }

    // MARK: Choosing and measuring places

    private mutating func r(_ lo: Float = 0, _ hi: Float = 1) -> Float { lo + (hi - lo) * rng.nextFloat() }
    private var span: Float { layout.shoreHalfSpan * 0.78 }
    private func site(_ u: Float, over e: Float = 0.3) -> Site { let n = shore.facing(u, over: e), y = atan2f(n.x, n.y); return Site(q: shore.point(u), c: cosf(y), s: sinf(y), yaw: y, u: u) }
    /// Height of the land or the bed in metres.
    private func h(_ s: Site, _ x: Float, _ z: Float) -> Float { ground.height(s.at(x, z)) / cityMetre }
    /// The best `n` spots along the town's shore, `gap` units apart: sheltered coves close to the streets first.
    private mutating func sites(_ n: Int, gap: Float, half: Float = 0.25, reach: Float = 0.5, over e: Float = 0.3) -> [Site] {
        var c: [(Float, Float)] = []; var u = -span; while u <= span { let cove = (shore.near(u - 1) + shore.near(u + 1)) / 2 - shore.near(u)
            c.append((u, cove * 0.8 - abs(shore.near(u) - shore.base) * 0.35 - abs(u) / max(span, 1) * 0.40 + 0.25 * r())); u += 0.08 }
        var out: [Site] = []
        for (u, _) in c.sorted(by: { $0.1 > $1.1 }) where out.count < n {
            if out.contains(where: { abs($0.u - u) < gap }) { continue }; let s = site(u, over: e)
            var ok = true; for x in [-half, 0, half] { for z in [Float(-0.15), reach * 0.5, reach] where blocked(s.at(x / cityMetre, z / cityMetre), 0.04) { ok = false } }
            if ok { out.append(s) }
        }
        return out
    }
    private mutating func begin(_ s: Site) { here = s; a.f = CityForge(); a.f.place(x: s.q.x, y: 0, z: s.q.y, yaw: s.yaw) }
    private mutating func end() { if !a.f.out.isEmpty { pieces.append((here.q, a.f.out)) }; a.f = CityForge() }
    private mutating func clear(_ x: Float, _ z: Float, _ w: Float, _ d: Float) { plots.append((here.at(x, z), SIMD2(w, d) * cityMetre * 0.5, here.yaw)) }
    private mutating func put(_ k: CityProp, _ x: Float, _ y: Float, _ z: Float, _ turn: Float = 0, scale: Float = 1, tilt: Float = 0, _ col: SIMD3<Float> = rgb(0.4, 0.4, 0.4)) {
        let p = here.at(x, z), w = here.yaw + turn; props.append((k, CityPropInstance(posScale: SIMD4(p.x, y * cityMetre, p.y, scale * cityMetre), rot: SIMD4(cosf(w), sinf(w), tilt, 0), color: SIMD4(col, 1))))
    }
    /// A boat drawn up on the bank, lying with its slope.
    private mutating func beach(_ k: CityProp, _ x: Float, _ z: Float, _ turn: Float) {
        let d = SIMD2(sinf(turn), cosf(turn)) * 1.9, a = h(here, x - d.x, z - d.y), b = h(here, x + d.x, z + d.y); put(k, x, (a + b) / 2 + 0.17, z, turn, tilt: (b - a) / 3.8)
    }
    private mutating func moor(_ k: CityProp, _ x: Float, _ z: Float, _ turn: Float, scale: Float = 1) { boats.append(Boat(kind: k, pos: here.at(x, z), yaw: here.yaw + turn + r(-0.03, 0.03), color: Self.paints[Int(rng.next() % 5)], scale: scale, phase: r(0, 6))) }
    private mutating func person(_ x: Float, _ y: Float, _ z: Float, _ turn: Float, _ kind: Int = 0) { let p = here.at(x, z); spots.append(.init(pos: p, yaw: here.yaw + turn, kind: kind, lift: max(0.0005, y * cityMetre - ground.height(p)))) }

    // MARK: Small pieces

    /// Round timber driven into the bed, with a rope or iron band near the top.
    private mutating func post(_ x: Float, _ z: Float, top: Float, _ rad: Float = 0.14) {
        let y0 = min(h(here, x, z), wl) - 0.8, lean = a.r(-0.05, 0.05); a.stick([V(x - lean, y0, z), V(x, wl + 0.3, z + lean), V(x + lean, top, z)], rad * 1.08, rad * 0.92, Mat.bark, Self.pile * a.r(0.85, 1.2), sides: 8)
        a.f.cylinder(x + lean * 0.8, z, top - 0.34, top - 0.18, rad * 1.18, rad * 1.18, 8, Mat.linen, Self.hemp * 0.7, closed: false)
    }
    /// Loose boards across a run, each a little different.
    private mutating func boards(x0: Float, x1: Float, z0: Float, z1: Float, _ y: (Float) -> Float) {
        var z = z0; while z < z1 - 0.05 { let w = min(a.r(0.20, 0.30), z1 - z), e0 = a.r(-0.09, 0.06), e1 = a.r(-0.06, 0.09), dy = a.r(-0.012, 0.012), c = (a.chance(0.75) ? Self.plank : Self.grey) * a.r(0.72, 1.18), ya = y(z) + dy, yb = y(z + w) + dy, A = x0 + e0, B = x1 + e1, t: Float = 0.055, g = z + w - 0.022
            a.f.quad(V(A, ya, z), V(B, ya, z), V(B, yb, g), V(A, yb, g), Mat.weathered, c, hint: V(0, 1, 0)); a.f.quad(V(A, ya - t, z), V(B, ya - t, z), V(B, yb - t, g), V(A, yb - t, g), Mat.weathered, c * 0.5, hint: V(0, -1, 0))
            for (x, s) in [(A, Float(-1)), (B, 1)] { a.f.quad(V(x, ya - t, z), V(x, ya, z), V(x, yb, g), V(x, yb - t, g), Mat.weathered, c * 0.8, hint: V(s, 0, 0)) }; a.f.quad(V(A, ya - t, z), V(B, ya - t, z), V(B, ya, z), V(A, ya, z), Mat.weathered, c * 0.8, hint: V(0, 0, -1)); a.f.quad(V(A, yb - t, g), V(B, yb - t, g), V(B, yb, g), V(A, yb, g), Mat.weathered, c * 0.8, hint: V(0, 0, 1)); z += w }
    }
    /// A deck on piles between two lines, level or sloping with `y`.
    private mutating func deck(x0: Float, x1: Float, z0: Float, z1: Float, bay: Float = 2.6, tall: Bool = true, _ y: (Float) -> Float) {
        let n = max(1, Int(((z1 - z0) / bay).rounded())), m = max(1, Int(((x1 - x0) / 3.4).rounded()))
        for i in 0...n { let z = z0 + 0.12 + (z1 - z0 - 0.24) * Float(i) / Float(n), top = y(z); a.f.beam(V(x0 - 0.18, top - 0.20, z), V(x1 + 0.18, top - 0.20, z), 0.20, Mat.timber, Self.pile * 1.2)
            for j in 0...m { let x = x0 + (x1 - x0) * Float(j) / Float(m), edge = j == 0 || j == m; if h(here, x, z) > top - 0.15 { continue }; post(x + (j == 0 ? -0.10 : j == m ? 0.10 : 0), z, top: edge && tall && (i % 2 == 0 || i == n) ? top + a.r(0.35, 0.95) : top - 0.08) }
            if i > 0, h(here, 0, z) < wl - 0.5 { let z2 = z0 + 0.12 + (z1 - z0 - 0.24) * Float(i - 1) / Float(n); for x in [x0 - 0.05, x1 + 0.05] { a.f.beam(V(x, wl - 0.2, z2), V(x, top - 0.25, z), 0.10, Mat.timber, Self.pile * 1.1) } } }
        for j in 0...max(1, m) { let x = x0 + 0.15 + (x1 - x0 - 0.3) * Float(j) / Float(max(1, m)); var z = z0; while z < z1 - 0.1 { let e = min(z + 2, z1); a.f.beam(V(x, y(z) - 0.12, z), V(x, y(e) - 0.12, e), 0.13, Mat.timber, Self.pile * 1.2); z = e } }
        boards(x0: x0, x1: x1, z0: z0, z1: z1, y)
    }
    /// A plank jetty with a sloping gangway from the bank. Returns the outer end.
    @discardableResult private mutating func jetty(x: Float = 0, length L: Float, width w: Float, y: Float, head: Float = 0) -> Float {
        var z0: Float = -2; while z0 > -16, h(here, x, z0) < y - 0.10 { z0 -= 1 }      // from firm ground
        let g = h(here, x, z0) + 0.10, zg = min(z0 + max(3, abs(g - y) * 5), L * 0.5); func top(_ z: Float) -> Float { z < zg ? g + (y - g) * max(0, z - z0) / max(zg - z0, 0.1) : y }
        deck(x0: x - w / 2, x1: x + w / 2, z0: z0, z1: L, top); clear(x, z0 / 2 - 3, max(w, 5) + 5, -z0 + 9)
        if head > 0 { deck(x0: x - head / 2, x1: x + head / 2, z0: L, z1: L + max(2.4, w * 1.2), { _ in y }) }
        for _ in 0..<(L > 9 ? 2 : 1) { person(x + a.r(-0.3, 0.3) * w, y, a.r(L * 0.35, L * 0.92), a.r(-3, 3), 0) }; if L > 13 { person(x - 0.22, y, L * 0.55, 1.5, 1); person(x + 0.36, y, L * 0.55 + 0.1, -1.5, 1) }
        return L + (head > 0 ? max(2.4, w * 1.2) : 0)
    }
    private mutating func ladder(_ x: Float, _ z: Float, _ y: Float, _ out: Float) { for s in [Float(-0.22), 0.22] { a.f.beam(V(x + s, wl - 0.8, z + 0.25 * out), V(x + s, y + 0.5, z), 0.07, Mat.timber, Self.plank) }; var q = wl - 0.2; while q < y + 0.2 { a.f.beam(V(x - 0.24, q, z + 0.2 * out * (y - q) / max(y - wl, 0.1)), V(x + 0.24, q, z + 0.2 * out * (y - q) / max(y - wl, 0.1)), 0.05, Mat.timber, Self.plank); q += 0.3 } }
    private mutating func steps(_ x: Float, _ z0: Float, _ y0: Float, _ y1: Float, width: Float) { let n = max(2, Int(abs(y0 - y1) / 0.2)); for i in 0..<n { let t = Float(i) / Float(n), y = y0 + (y1 - y0) * t, z = z0 + Float(i) * 0.30; a.f.box(x - width / 2, x + width / 2, y - 0.06, y, z, z + 0.32, Mat.weathered, Self.plank * a.r(0.8, 1.15), bottom: true) }
        let z1 = z0 + Float(n) * 0.30; for s in [-width / 2, width / 2] { a.f.beam(V(x + s, y0 - 0.15, z0), V(x + s, y1 - 0.15, z1), 0.14, Mat.timber, Self.pile * 1.3) } }
    private mutating func coil(_ x: Float, _ y: Float, _ z: Float) { for k in 0..<3 { let R: Float = 0.30 - 0.03 * Float(k), yy = y + 0.05 + Float(k) * 0.075; a.stick((0...10).map { let t = Float($0) / 10 * 2 * .pi; return V(x + cosf(t) * R, yy, z + sinf(t) * R) }, 0.04, 0.04, Mat.linen, Self.hemp * a.r(0.8, 1.1), sides: 5) } }
    private mutating func sacks(_ x: Float, _ y: Float, _ z: Float, _ n: Int) { for i in 0..<n { let k = Float(i % 3), row = i / 3; a.f.dome(x + (k - 1) * 0.52 + Float(row) * 0.2, y + 0.16 + Float(row) * 0.27, z + a.r(-0.08, 0.08), V(0.30, 0.19, 0.42), 0, .pi, 9, 6, Mat.linen, rgb(0.40, 0.33, 0.22) * a.r(0.75, 1.1)) } }
    private mutating func jars(_ x: Float, _ y: Float, _ z: Float, _ n: Int) { for i in 0..<n { let px = x + Float(i % 4) * 0.42 + a.r(-0.04, 0.04), pz = z + Float(i / 4) * 0.42, c = rgb(0.38, 0.20, 0.105) * a.r(0.8, 1.15); a.f.cylinder(px, pz, y, y + 0.55, 0.07, 0.19, 10, Mat.clay, c, closed: false); a.f.cylinder(px, pz, y + 0.55, y + 0.80, 0.19, 0.07, 10, Mat.clay, c, closed: false); a.f.cylinder(px, pz, y + 0.80, y + 0.98, 0.06, 0.08, 10, Mat.clay, c, cap: Mat.paint, capCol: rgb(0.02, 0.015, 0.01)); for s in [Float(-1), 1] { a.f.beam(V(px + s * 0.17, y + 0.62, pz), V(px + s * 0.07, y + 0.92, pz), 0.03, Mat.clay, c) } } }
    /// Goods waiting on a deck or quay.
    private mutating func goods(_ x: Float, _ y: Float, _ z: Float, _ n: Int, spread: Float = 1.2) {
        for i in 0..<n { let q = V(x + a.r(-spread, spread), y, z + a.r(-spread, spread)), turn = a.r(0, 6)
            switch era { case 0: put(.basket, q.x, y, q.z, turn)
            case 1...3: switch i % 3 { case 0: put(.basket, q.x, y, q.z, turn); case 1: jars(q.x, y, q.z, 4 + i % 3); default: sacks(q.x, y, q.z, 3) }
            case 4...8: switch i % 4 { case 0, 1: put(.barrel, q.x, y, q.z, turn); case 2: sacks(q.x, y, q.z, 5); default: put(i % 8 == 3 ? .basket : .crate, q.x, y, q.z, turn) }
            default: put(i % 3 == 0 ? .barrel : .crate, q.x, y, q.z, turn) } }
    }
    /// Fish split and hung in rows to dry.
    private mutating func fishRack(_ x: Float, _ z: Float, _ w: Float, turn: Float = 0) {
        let y = h(here, x, z), H: Float = 2.0; func p(_ u: Float, _ yy: Float, _ v: Float) -> V { V(x + u * cosf(turn) + v * sinf(turn), y + yy, z - u * sinf(turn) + v * cosf(turn)) }
        for s in [Float(-1), 0, 1] { for k in [Float(-1), 1] { a.stick([p(s * w / 2, -0.3, k * 0.75), p(s * w / 2, H + 0.25, -k * 0.10)], 0.05, 0.035, Mat.bark, Self.pile * 1.4) } }
        for (yy, v) in [(H, Float(0)), (Float(1.25), 0.34), (1.25, -0.34)] { a.stick([p(-w / 2 - 0.3, yy, v), p(w / 2 + 0.3, yy + 0.03, v)], 0.035, 0.03, Mat.bark, Self.pile * 1.5); var u = -w / 2 + 0.15; while u < w / 2 - 0.1 { if a.chance(0.85) { let c = p(u, yy - 0.27, v); a.f.dome(c.x, c.y, c.z, V(0.045, 0.22, 0.075), 0, .pi, 6, 5, Mat.paint, [rgb(0.34, 0.27, 0.19), rgb(0.40, 0.36, 0.30), rgb(0.27, 0.19, 0.12)][Int(a.r(0, 2.99))]) }; u += 0.17 } }
    }
    /// A net hung up between poles to dry.
    private mutating func netRack(_ x: Float, _ z: Float, _ w: Float) {
        let y = h(here, x, z), H: Float = 1.75, n = 3; for i in 0...n { let u = x - w / 2 + w * Float(i) / Float(n); a.stick([V(u, y - 0.3, z), V(u + a.r(-0.06, 0.06), y + H + 0.2, z)], 0.05, 0.04, Mat.bark, Self.pile * 1.4) }
        func p(_ s: Float, _ t: Float) -> V { let sag = abs(sinf(s * Float(n) * .pi)) * 0.28; return V(x - w / 2 + w * s, y + H - sag * (1 - t * 0.4) - t * 1.35, z + 0.10 * sinf(s * 17 + t * 2) + 0.12 * t) }
        let c = rgb(0.13, 0.085, 0.05), nu = Int(w / 0.22), nv = 7; for i in 0...nu { let s = Float(i) / Float(nu); for j in 0..<nv { a.f.beam(p(s, Float(j) / Float(nv)), p(s, Float(j + 1) / Float(nv)), 0.014, Mat.linen, c) } }
        for j in 0...nv { let t = Float(j) / Float(nv); for i in stride(from: 0, to: nu, by: 2) { a.f.beam(p(Float(i) / Float(nu), t), p(min(1, Float(i + 2) / Float(nu)), t), j == 0 ? 0.035 : 0.014, Mat.linen, c * (j == 0 ? 1.8 : 1)) } }
    }
    /// Simple wooden jib crane with its load hanging over the water.
    private mutating func derrick(_ x: Float, _ y: Float, _ z: Float, turn: Float, H: Float = 4.6, reach: Float = 3.8) {
        let d = V(sinf(turn), 0, cosf(turn)), s = V(d.z, 0, -d.x), o = V(x, y, z), w = Self.pile * 1.5, foot = min(h(here, x, z), y) - 0.5
        a.f.beam(V(x, foot, z), o + V(0, H, 0), 0.30, Mat.timber, w); a.f.beam(o + V(0, H * 0.55, 0) - d * 0.8, o + V(0, H * 1.12, 0) + d * reach, 0.20, Mat.timber, w); a.f.beam(o + V(0, 0.9, 0), o + V(0, H * 0.86, 0) + d * reach * 0.52, 0.15, Mat.timber, w); for k in [Float(-1), 1] { a.f.beam(o + s * k * 1.3 - d * 0.7, o + V(0, H * 0.5, 0), 0.13, Mat.timber, w) }
        let tip = o + V(0, H * 1.12, 0) + d * reach, low = y + 1.5; a.f.beam(tip, V(tip.x, low + 0.55, tip.z), 0.035, Mat.linen, Self.hemp * 0.8); a.f.beam(tip, o + V(0, 1.1, 0) - d * 0.5, 0.030, Mat.linen, Self.hemp * 0.8); a.f.dome(tip.x, tip.y - 0.12, tip.z, V(0.13, 0.17, 0.07), 0, .pi, 8, 6, Mat.timber, w)
        for k in 0..<4 { let q = Float(k) * 1.571; a.f.beam(V(tip.x, low + 0.55, tip.z), V(tip.x + cosf(q) * 0.36, low + 0.12, tip.z + sinf(q) * 0.36), 0.02, Mat.linen, Self.hemp) }; a.f.dome(tip.x, low, tip.z, V(0.42, 0.30, 0.42), 0, .pi, 9, 6, Mat.linen, rgb(0.36, 0.29, 0.19))
        a.f.beam(o + V(0, 1.1, 0) - s * 0.5 - d * 0.5, o + V(0, 1.1, 0) + s * 0.5 - d * 0.5, 0.22, Mat.timber, w * 0.8); for k in [Float(-1), 1] { a.f.beam(o + V(0, 0.75, 0) + s * k * 0.55 - d * 0.5, o + V(0, 1.45, 0) + s * k * 0.55 - d * 0.5, 0.05, Mat.timber, w) }
    }
    /// Great crane turned by men walking inside a wheel.
    private mutating func treadwheel(_ x: Float, _ y: Float, _ z: Float) {
        let w = Self.pile * 1.6, H: Float = 9.2; for sx in [Float(-1.7), 1.7] { for sz in [Float(-1.9), 1.9] { a.f.beam(V(x + sx, y - 0.6, z + sz), V(x + sx * 0.75, y + H * 0.72, z + sz * 0.75), 0.32, Mat.timber, w) }; a.f.beam(V(x + sx, y + 0.3, z - 1.9), V(x + sx * 0.8, y + H * 0.66, z + 1.5), 0.18, Mat.timber, w) }
        a.f.box(x - 1.5, x + 1.5, y + H * 0.70, y + H * 0.94, z - 1.7, z + 1.7, Mat.planks, w * 1.1); a.f.gable(3.0, 3.4, y + H * 0.94, 1.5, over: 0.35, alongX: false, Mat.slate, CityArchitect.slateC * 1.4, wall: Mat.planks, wallCol: w, seed: 0.4, cx: x, cz: z)
        let tip = V(x, y + H * 1.22, z + 7.2); a.f.beam(V(x, y + H * 0.74, z - 1.6), tip, 0.36, Mat.timber, w); a.f.beam(V(x, y + H * 0.62, z + 1.6), V(x, y + H * 1.02, z + 4.6), 0.22, Mat.timber, w); a.f.beam(tip, V(tip.x, y + 2.1, tip.z), 0.05, Mat.linen, Self.hemp * 0.8); a.f.box(x - 0.55, x + 0.55, y + 1.2, y + 2.1, tip.z - 0.55, tip.z + 0.55, Mat.planks, Self.plank, bottom: true)
        let R: Float = 2.1, cy = y + 2.5; for sx in [Float(-2.1), -2.9] { for k in 0..<18 { let p = Float(k) / 18 * 2 * .pi, q = Float(k + 1) / 18 * 2 * .pi; a.f.beam(V(x + sx, cy + sinf(p) * R, z + cosf(p) * R), V(x + sx, cy + sinf(q) * R, z + cosf(q) * R), 0.16, Mat.timber, Self.plank); if k % 3 == 0 { a.f.beam(V(x + sx, cy, z), V(x + sx, cy + sinf(p) * R, z + cosf(p) * R), 0.10, Mat.timber, Self.plank) } } }
        for k in 0..<36 { let p = Float(k) / 36 * 2 * .pi; a.f.beam(V(x - 2.05, cy + sinf(p) * R, z + cosf(p) * R), V(x - 2.95, cy + sinf(p) * R, z + cosf(p) * R), 0.10, Mat.planks, Self.plank * 0.8) }; a.f.beam(V(x - 3.2, cy, z), V(x + 1.6, cy, z), 0.24, Mat.timber, w)
    }

    // MARK: Buildings at the waterside

    private mutating func boatShed(_ x: Float, _ z: Float, _ w: Float, _ d: Float, turf: Bool) {      // open towards the water
        var y: Float = -9; for u in [-w / 2, w / 2] { for v in [-d / 2, d / 2] { y = max(y, h(here, x + u, z + v)) } }; let H: Float = 2.3, c = rgb(0.20, 0.145, 0.095); clear(x, z, w + 1.5, d + 1.5)
        for sg in [Float(-1), 1] { a.f.box(min(sg * w / 2, sg * (w / 2 - 0.16)) + x, max(sg * w / 2, sg * (w / 2 - 0.16)) + x, y - 2, y + H, z - d / 2, z + d / 2, Mat.weathered, c); a.f.beam(V(x + sg * w / 2, y - 2, z + d / 2), V(x + sg * w / 2, y + H, z + d / 2), 0.28, Mat.timber, Self.pile * 1.4) }
        a.f.box(x - w / 2, x + w / 2, y - 2, y + H, z - d / 2, z - d / 2 + 0.16, Mat.weathered, c); a.f.box(x - w / 2 + 0.1, x + w / 2 - 0.1, y - 2, y + 0.06, z - d / 2, z + d / 2 - 0.1, Mat.mud, rgb(0.14, 0.10, 0.065)); a.f.gable(w, d, y + H, w * 0.42, over: 0.55, alongX: false, turf ? Mat.grass : a.trad == .cold ? Mat.planks : Mat.thatch, turf ? rgb(0.13, 0.17, 0.055) : a.trad == .cold ? Self.grey : rgb(0.36, 0.27, 0.13), wall: Mat.weathered, wallCol: c, seed: 0.5, cx: x, cz: z)
    }
    private mutating func warehouse(_ x: Float, _ z: Float, _ w: Float, _ d: Float) {
        var y: Float = -9; for u in [-w / 2, w / 2] { for v in [-d / 2, d / 2] { y = max(y, h(here, x + u, z + v)) } }; y += 0.1; clear(x, z, w + 0.8, d + 0.8); let seed = a.r()
        let timber = era <= 5, brick = era >= 9, floors = timber ? 2 : 3, H = Float(floors) * 3.0, mat = timber ? Mat.weathered : brick || seed > 0.5 ? Mat.brick : Mat.castle, c = timber ? rgb(0.21, 0.15, 0.095) : brick || seed > 0.5 ? a.pick(CityArchitect.brickReds) : a.pick(CityArchitect.stones)
        a.f.box(x - w / 2, x + w / 2, y - 3, y + H, z - d / 2, z + d / 2, mat, c); a.f.gable(w, d, y + H, w * 0.46, over: 0.35, alongX: false, timber ? (a.trad == .cold ? Mat.planks : Mat.thatch) : era >= 9 ? Mat.slate : Mat.clayTiles, timber ? (a.trad == .cold ? Self.grey : CityArchitect.straw) : era >= 9 ? CityArchitect.slateC : a.pick(CityArchitect.tiles), wall: mat, wallCol: c, seed: seed, cx: x, cz: z)
        // Loading doors one above the other, shuttered windows and a hoist under the ridge.
        let f = z + d / 2; for k in 0..<floors { let b = y + Float(k) * 3.0 + 0.1; a.f.box(x - 1.0, x + 1.0, b, b + 2.2, f, f + 0.06, Mat.planks, rgb(0.16, 0.095, 0.05)); a.f.box(x - 1.15, x + 1.15, b + 2.2, b + 2.42, f, f + 0.12, Mat.timber, Self.pile); for s in [Float(-1), 1] where w > 6 { let q = x + s * w * 0.32; a.f.box(q - 0.45, q + 0.45, b + 0.8, b + 1.9, f, f + 0.05, Mat.planks, rgb(0.06, 0.085, 0.07)) } }
        for s in [Float(-1), 1] { for k in 0..<floors { var v = z - d / 2 + 1.8; while v < f - 1.2 { let b = y + Float(k) * 3.0 + 0.9; a.f.box(min(x + s * w / 2, x + s * (w / 2 + 0.05)), max(x + s * w / 2, x + s * (w / 2 + 0.05)), b, b + 1.1, v, v + 0.9, Mat.planks, rgb(0.06, 0.085, 0.07)); v += 3.0 } } }
        a.f.beam(V(x, y + H + w * 0.30, f - 0.4), V(x, y + H + w * 0.30, f + 1.5), 0.24, Mat.timber, Self.pile); a.f.beam(V(x, y + H + w * 0.30, f + 1.3), V(x, y + 2.6, f + 1.3), 0.04, Mat.linen, Self.hemp * 0.8); a.f.box(x - 0.4, x + 0.4, y + 1.9, y + 2.6, f + 0.9, f + 1.7, Mat.planks, Self.plank, bottom: true)
    }
    private mutating func lighthouse(_ x: Float, _ z: Float, base y: Float, _ H: Float) {
        let old = era <= 8; a.f.box(x - 4.6, x + 4.6, y - 8, y + 1.2, z - 4.6, z + 4.6, Mat.castle, a.pick(CityArchitect.stones) * 0.9)
        if era == 3 {      // square, eight-sided and round, with a fire on top
            let c = rgb(0.52, 0.47, 0.37); a.f.box(x - 3.4, x + 3.4, y + 1.2, y + H * 0.50, z - 3.4, z + 3.4, Mat.sandstone, c); a.f.band(6.8, 6.8, y + H * 0.48, y + H * 0.52, 0.4, Mat.marble, c * 1.1, cx: x, cz: z); a.f.cylinder(x, z, y + H * 0.5, y + H * 0.80, 2.5, 2.2, 8, Mat.sandstone, c); a.f.cylinder(x, z, y + H * 0.80, y + H * 0.94, 1.5, 1.4, 14, Mat.sandstone, c); a.f.cylinder(x, z, y + H * 0.94, y + H, 0.9, 1.2, 12, Mat.metal, rgb(0.20, 0.13, 0.05)); a.f.cylinder(x, z, y + H, y + H + 1.8, 0.8, 0.05, 9, Mat.emissive, rgb(1, 0.42, 0.10), e: 9)
        } else {
            let c = old ? a.pick(CityArchitect.stones) * 1.15 : rgb(0.68, 0.67, 0.63), m = old ? Mat.castle : Mat.stucco, n = 6; for k in 0..<n { let t0 = Float(k) / Float(n), t1 = Float(k + 1) / Float(n); a.f.cylinder(x, z, y + 1.2 + (H - 5) * t0, y + 1.2 + (H - 5) * t1, 3.0 - 1.2 * t0, 3.0 - 1.2 * t1, 22, m, !old && k % 2 == 1 ? rgb(0.40, 0.045, 0.03) : c, closed: k == n - 1) }
            let t = y + H - 3.8; a.f.cylinder(x, z, t, t + 0.35, 2.7, 2.7, 22, m, c); for k in 0..<16 { let q = Float(k) / 16 * 2 * .pi, e = Float(k + 1) / 16 * 2 * .pi; a.f.beam(V(x + cosf(q) * 2.55, t + 0.3, z + sinf(q) * 2.55), V(x + cosf(q) * 2.55, t + 1.3, z + sinf(q) * 2.55), 0.06, Mat.paint, rgb(0.03, 0.03, 0.03)); a.f.beam(V(x + cosf(q) * 2.55, t + 1.3, z + sinf(q) * 2.55), V(x + cosf(e) * 2.55, t + 1.3, z + sinf(e) * 2.55), 0.06, Mat.paint, rgb(0.03, 0.03, 0.03)) }
            a.f.cylinder(x, z, t + 0.35, t + 2.7, 1.35, 1.35, 14, Mat.glass, rgb(1, 0.82, 0.5), e: 3); a.f.cylinder(x, z, t + 0.9, t + 2.1, 0.45, 0.45, 10, Mat.emissive, rgb(1, 0.85, 0.55), e: 9); a.f.dome(x, t + 2.7, z, V(1.6, 1.3, 1.6), 0, 1.57, 16, 5, Mat.metal, old ? rgb(0.16, 0.24, 0.20) : rgb(0.35, 0.05, 0.035)); for k in 0..<3 { let b = y + 5 + Float(k) * H * 0.22; a.f.box(x - 0.35, x + 0.35, b, b + 1.2, z + 2.0, z + 2.95 - Float(k) * 0.25, Mat.glass, rgb(0.8, 0.6, 0.3), e: 1) }
        }
        let p = here.at(x, z); lamps.append(SIMD4(p.x, p.y, 1.6, 0)); beam = SIMD3(p.x, (y + H) * cityMetre, p.y)
    }

    /// Past the last quay on whichever side is free.
    private func lightSpot(_ all: [Site], _ hw: Float) -> Float {
        let a = (all.map(\.u).max() ?? 0) + hw + 0.40, b = (all.map(\.u).min() ?? 0) - hw - 0.40; return blocked(site(a).at(0, 5), 0.12) || abs(b) < abs(a) && !blocked(site(b).at(0, 5), 0.12) ? b : a
    }

    // MARK: The natural bank

    /// Boulders, drift logs and reeds where nothing has been built. They fill in last around whatever the town makes of its shore.
    private mutating func natural() {
        let icy = layout.biome == .iceCap || layout.biome == .seaIce, reach = layout.shoreHalfSpan * 2.4 + 3
        var u = -reach; while u < reach { u += r(0.05, 0.30); let rocky = CityGround.noise(SIMD2(u * 0.75 + Float(layout.seed % 97), 3.1)), far = shore.kind == 1 && r() < 0.4
            func bank(_ out: Float) -> SIMD2<Float> { far ? shore.along * u + shore.outward * (shore.over(u) - out) : shore.point(u, out: out) }
            if rocky > 0.44 { let n = Int(r(2, 9)); let p = bank(r(-0.12, 0.10)); if !blocked(p, 0.02) {
                begin(Site(q: p, c: 1, s: 0, yaw: 0, u: u)); for _ in 0..<n { let x = r(-2.6, 2.6), z = r(-2.2, 2.2), s = r() < 0.16 + max(0, rocky - 0.55) ? r(0.7, 1.9) : r(0.2, 0.7), y = h(here, x, z); if y < wl - 1.4 { continue }; a.stone(x, y - s * 0.12, z, s, (icy ? rgb(0.62, 0.68, 0.74) : rgb(0.235, 0.225, 0.205)) * r(0.75, 1.15)) }; loose.append((p, a.f.out)); a.f = CityForge() } }
            else if rocky < 0.36, r() < 0.10, !icy { let p = bank(r(-0.16, -0.05)), t = r(0, 3.1); if !blocked(p, 0.02) { begin(Site(q: p, c: cosf(t), s: sinf(t), yaw: t, u: u)); let L = r(1.4, 3.4); a.stick([V(-L / 2, h(here, -L / 2, 0) + 0.12, 0), V(0, h(here, 0, 0.1) + 0.14, 0.12), V(L / 2, h(here, L / 2, 0) + 0.10, 0)], 0.17, 0.09, Mat.bark, Self.grey * 0.85, sides: 7); a.stick([V(L * 0.2, h(here, L * 0.2, 0) + 0.15, 0.05), V(L * 0.34, h(here, L * 0.3, 0) + 0.75, 0.4)], 0.06, 0.02, Mat.bark, Self.grey * 0.85); loose.append((p, a.f.out)); a.f = CityForge() } }
            if !icy, shore.kind == 1 || rocky < 0.4, CityGround.noise(SIMD2(u * 1.1 + 40, Float(layout.seed % 31))) > (shore.kind == 1 ? 0.45 : 0.72) { for _ in 0..<6 { reeds.append(bank(r(-0.09, 0.05)) + shore.along * r(-0.1, 0.1)) } }
        }
    }
    private(set) var loose: [(at: SIMD2<Float>, mesh: [CityVertex])] = []

    // MARK: The ages

    /// A couple of dugouts drawn up on the bank, tying stakes, and at most a few split logs to step out on.
    private mutating func stoneAge(_ frozen: Bool) {
        guard let s = sites(1, gap: 1).first else { return }; begin(s); clear(0, -5, 13, 14)
        let n = population < 150 ? 1 : population < 1200 ? 2 : 3; for k in 0..<n { let x = 2.6 + Float(k) * 1.9, z: Float = -3.6 - r(0, 0.8); beach(.canoe, x, z, r(-0.25, 0.25) + (k == 1 ? .pi : 0)); for d in [Float(-1.6), 1.5] { a.stick([V(x - 0.7, h(here, x - 0.7, z + d) + 0.08, z + d), V(x + 0.7, h(here, x + 0.7, z + d) + 0.08, z + d)], 0.09, 0.08, Mat.bark, Self.pile * 1.3) } }
        if !frozen { moor(.canoe, -1.6, 2.4, 0.25) }
        if population >= 150 {      // split logs laid on short forked stakes
            let y = wl + 0.42; for i in 0..<3 { let x = -0.46 + Float(i) * 0.31; a.stick([V(x - 0.02, max(h(here, x, -1.9) + 0.10, y - 0.05), -1.9), V(x, y + 0.03, 0.4), V(x + 0.03, y, 3.0)], 0.155, 0.13, Mat.bark, Self.pile * a.r(1.2, 1.7), sides: 8) }
            for z in [Float(0.6), 2.7] { a.stick([V(-0.8, y - 0.17, z), V(0.5, y - 0.17, z)], 0.07, 0.07, Mat.bark, Self.pile * 1.2); for x in [Float(-0.72), 0.40] { post(x, z, top: y + 0.18, 0.065) } }; person(-0.15, y + 0.15, 1.9, 0.1)
        }
        for x in [Float(-2.6), 0.95] { post(x, 0.5, top: wl + 1.2, 0.06) }
        // A fence of stakes and withies in the shallows, set to trap fish.
        if shore.kind == 1 || population > 200 { for s in [Float(-1), 1] { let c = V(-6.5, 0, 3.2); for i in 0..<9 { let x = c.x + s * (0.45 + Float(i) * 0.36), z = c.z - Float(i) * 0.30 + 1.2; if h(here, x, z) > wl + 0.1 { continue }; a.stick([V(x, h(here, x, z) - 0.2, z), V(x + 0.03, wl + 0.45, z)], 0.028, 0.02, Mat.bark, Self.pile * 1.4, sides: 4); if i > 0 { for k in 0..<3 { let y = wl + 0.05 + Float(k) * 0.12; a.stick([V(x - s * 0.36, y, z + 0.30), V(x, y + 0.02, z)], 0.018, 0.018, Mat.bark, Self.plank, sides: 4) } } } } }
        fishRack(-4.2, -6.2, 2.6, turn: 0.3); put(.basket, -1.9, h(here, -1.9, -3.6), -3.6, 0.8); put(.basket, 1.2, h(here, 1.2, -5.0), -5.0, 2.4); person(-3.0, h(here, -3.0, -4.6), -4.6, -0.8); end()
    }

    /// Bronze and Iron Ages: one or two short plank jetties and boats that still sleep on the beach.
    private mutating func early(_ frozen: Bool) {
        let n = size == 1 ? 1 : size == 2 ? 2 : 3; for (i, s) in sites(n, gap: 1.1, reach: 0.4).enumerated() {
            begin(s); let L: Float = (era == 1 ? 5.5 : 8) + (size == 1 ? 0 : 3) + r(0, 2), w: Float = era == 1 ? 1.3 : 1.7, y = wl + 0.75, e = jetty(length: L, width: w, y: y, head: size > 1 && i == 0 ? 4.0 : 0)
            if !frozen { moor(era == 1 ? .canoe : .workBoat, -(w / 2 + (era == 1 ? 0.9 : 1.6)), e - 4.4, 0.04); moor(i % 2 == 0 ? .rowboat : .canoe, w / 2 + 1.15, e - 3.2, .pi); if size > 1, i == 0 { moor(.workBoat, 0.4, e + 1.7, .pi / 2) } }
            let bx: Float = 5.5; beach(i % 2 == 0 ? .rowboat : .canoe, bx, -3.8, 0.2 + r(-0.2, 0.2)); if size > 1 { beach(.rowboat, bx + 2.6, -4.2, 0.1 + r(-0.3, 0.3)) }; clear(bx, -4, 5, 8); goods(0, h(here, 0, -7) + 0.02, -6.5, 2 + size); goods(0, y, e - 0.9, 2, spread: 0.4); coil(w * 0.25, y, e - 2.2); i % 2 == 0 ? netRack(-5.6, -6.0, 4.6) : fishRack(-5.4, -6.4, 3.4); clear(-5.5, -6, 6, 5); person(-3.4, h(here, -3.4, -4.8), -4.8, -0.7); end()
        }
    }

    /// Classical Age: a rough stone mole with trading ships behind it, and in a city a lighthouse and a great crane.
    private mutating func classical(_ frozen: Bool) {
        if size == 1 { early(frozen); return }; let all = sites(size == 2 ? 2 : 4, gap: 1.25, half: 0.4, reach: 0.9)
        for (i, s) in all.enumerated() { begin(s)
            if i == 0 { mole(length: size == 3 ? 46 : 26, frozen) }
            else { let y = wl + 0.95, w: Float = 2.2, L: Float = 13 + r(0, 5), e = jetty(length: L, width: w, y: y, head: i == 1 ? 6 : 0); if !frozen { moor(i == 1 && size == 3 ? .merchantman : .workBoat, -(w / 2 + (i == 1 && size == 3 ? 3.6 : 1.6)), e - (i == 1 && size == 3 ? 6 : 4.4), 0); moor(.workBoat, w / 2 + 1.7, e - 5.6, .pi); moor(.rowboat, w / 2 + 1.2, 2.4, 0.2) }; goods(0, y, e - 1, 3, spread: 0.7); goods(1.5, h(here, 1.5, -7), -7, 5); if i == 1 { derrick(-2.2, y, e - 0.9, turn: -1.2) }; netRack(6.2, -6.5, 4.4); warehouse(-6.8, -10.5, 6.4, 7.6) }
            end() }
    }
    /// Heaped boulders carrying a paved way out into the water, bent a little by the sea bed it follows.
    private mutating func mole(length L: Float, _ frozen: Bool) {
        let bend = r(5, 9) * (r() < 0.5 ? -1 : 1), top: Float = 0.25, c = a.pick(CityArchitect.stones); func mid(_ z: Float) -> Float { bend * powf(max(0, z) / L, 2) }
        let n = Int(L / 3) + 4; var prev: (V, V)?; for i in 0...n { let z = -11 + (L + 11) * Float(i) / Float(n), t = min(1, max(0, (z + 11) / 9)), w: Float = 2.7 + 0.25 * sinf(z * 0.9) + (i == n ? 0.8 : 0), y = max(h(here, mid(z), z) + 0.06, top * t); let p = V(mid(z) - w, y, z), q = V(mid(z) + w, y + a.r(-0.04, 0.04), z)
            if let (p0, q0) = prev { a.f.quad(p0, q0, q, p, Mat.paving, c * a.r(0.85, 1.05), hint: V(0, 1, 0)); for (u, v, s) in [(p0, p, Float(-1)), (q0, q, 1)] { a.f.quad(u, v, V(v.x + s * 0.5, wl - 5, v.z), V(u.x + s * 0.5, wl - 5, u.z), Mat.castle, c * 0.75, hint: V(s, 0.1, 0)); a.f.beam(u + V(0, 0.05, 0), v + V(0, 0.05, 0), 0.34, Mat.castle, c * 0.95) } }; prev = (p, q) }
        if let (p, q) = prev { a.f.quad(p, q, V(q.x, wl - 5, q.z + 0.5), V(p.x, wl - 5, p.z + 0.5), Mat.castle, c * 0.75, hint: V(0, 0, 1)) }
        let sea: Float = bend > 0 ? 1 : -1; for _ in 0..<Int(L * 3.2) { let z = r(-1, L + 3), s = r(0.5, 1.35), out = z > L ? r(-3, 3) : (r() < 0.74 ? sea : -sea) * (2.9 + r(0, 2.4)); a.stone(mid(min(z, L)) + out, wl - 0.7 + r(-0.3, 0.7) * (2.9 / max(2.9, abs(out))), z, s, rgb(0.29, 0.27, 0.235) * r(0.75, 1.15)) }
        clear(0, -9, 16, 12); let q = -sea; if !frozen { moor(.merchantman, mid(L * 0.70) + q * 6.4, L * 0.70, r() < 0.5 ? 0 : .pi); if size == 3 { moor(.merchantman, mid(L * 0.2) + q * 6.4, L * 0.19, .pi) } else { moor(.workBoat, mid(L * 0.2) + q * 4.6, L * 0.2, 0) } }
        for k in 0..<4 { let z = 5 + Float(k) * (L - 9) / 3, x = mid(z) + q * 2.3; a.f.cylinder(x, z, top, top + 0.7, 0.24, 0.20, 10, Mat.marble, c); goods(mid(z + 2) + q * 0.6, top + 0.02, z + 2, 2, spread: 0.7); person(mid(z) + a.r(-0.8, 0.8), top + 0.03, z + a.r(-1, 1), a.r(-3, 3), k % 2) }; person(mid(9) + 0.5, top + 0.03, 9, -1.5, 1)
        if size == 3 { treadwheel(mid(L * 0.42) - q * 0.4, top, L * 0.42); lighthouse(mid(L) - q * 0.2, L + 5.2, base: 0.2, 27) }; warehouse(-10.5, -11, 7.2, 8.6); if size == 3 { warehouse(10.5, -11, 7.2, 8.6) }
    }

    /// Early medieval: boulders and grass, narrow landings at odd heights, longships, turf sheds and drying racks.
    private mutating func northern(_ frozen: Bool) {
        let n = size == 1 ? 1 : size == 2 ? 3 : 5; for (i, s) in sites(n, gap: 1.0, half: 0.35, reach: 0.8).enumerated() { begin(s)
            let y = wl + [Float(1.05), 0.75, 1.25][i % 3], w: Float = i == 0 ? 2.4 : 1.7, L: Float = (size == 1 ? 9 : 14) + r(0, 5) - Float(i % 2) * 3, e = jetty(x: a.r(-0.5, 0.5), length: L, width: w, y: y, head: i == 0 && size > 1 ? 5.4 : 0), ship = i == 0 && size > 1 || i == 2
            if !frozen { moor(ship ? .longship : .workBoat, -(w / 2 + (ship ? 2.6 : 1.8)), e - (ship ? 6.5 : 4.2), 0); moor(i % 2 == 0 ? .workBoat : .rowboat, w / 2 + (i % 2 == 0 ? 1.9 : 1.4), e - 5, .pi); if i == 1, size == 3 { moor(.longship, 0.5, e + 3.2, .pi / 2) } }
            goods(0, y, e - 1.2, 3, spread: 0.6); goods(1.4, h(here, 1.4, -7.5), -7.5, 4 + size); coil(0.5, y, e - 3); if i % 2 == 0 { boatShed(7.6, -9.5, 4.6, 7.4, turf: a.trad == .cold || a.trad == .temperate) } else { netRack(6.4, -6.4, 5.2) }; fishRack(-6.6, -7.6, 4.2, turn: a.r(-0.2, 0.2)); clear(-6.6, -7.6, 6, 4)
            if i == 0 { derrick(w / 2 + 0.1, y, e - 1.0, turn: 0.9, H: 3.9, reach: 3.0); put(.firewood, 3.6, h(here, 3.6, -8.6), -8.6, 0.6) }; person(-4.4, h(here, -4.4, -5.4), -5.4, -0.6); end() }
    }

    /// High Middle Ages: landing stages on several levels joined by stairs, with jib cranes, storehouses and cogs. Villages keep to this for centuries.
    private mutating func medieval(_ frozen: Bool) {
        let n = size == 1 ? 1 : size == 2 ? 3 : 5, late = era >= 9; for (i, s) in sites(n, gap: 1.15, half: 0.4, reach: 0.8).enumerated() { begin(s)
            if size == 1 { let y = wl + 1.1, L: Float = 11 + r(0, 3), e = jetty(length: L, width: 1.9, y: y, head: 4.6); if !frozen { moor(late ? .trawler : .workBoat, -2.9, e - 5.4, 0); moor(.rowboat, 2.4, e - 5, .pi) }; goods(0, y, e - 1, 3, spread: 0.8); goods(1.5, h(here, 1.5, -6.6), -6.6, 3); coil(0.5, y, e - 3.4); netRack(-6, -6.2, 4.6); clear(-6, -6, 6, 4); boatShed(7, -8.8, 4.2, 6.4, turf: false); end(); continue }
            let hi: Float = 0.12, lo = wl + 0.62, W: Float = 9 + r(0, 4), D: Float = 6.5 + r(0, 2); var z0: Float = -3; while z0 > -14, h(here, 0, z0) < hi - 0.12 { z0 -= 1 }
            let zb = z0 + 1, yb = max(hi, h(here, 0, z0) + 0.08); deck(x0: -W / 2, x1: W / 2, z0: z0, z1: D, bay: 3) { $0 < zb ? yb : hi }; clear(0, z0 / 2 - 2, W + 3, -z0 + 7)
            let side: Float = i % 2 == 0 ? 1 : -1, x1 = side * (W / 2 - 1.6), n2 = max(2, Int((hi - lo) / 0.2)), run = Float(n2) * 0.30; steps(x1, D, hi, lo, width: 1.5); deck(x0: x1 - 2.6, x1: x1 + 2.6, z0: D + run, z1: D + run + 3.4) { _ in lo }; ladder(-x1, D + 0.05, hi, 1)
            let big = i < 2 || size == 3 && i == 3; if !frozen { if big { moor(.cog, x1 - side * 9.8, D + 4.4, .pi / 2 * side, scale: size == 2 ? 0.86 : 1) } else { moor(.workBoat, x1 - side * 6.6, D + 2.0, .pi / 2 * side) }; moor(.rowboat, x1 + side * 3.6, D + run + 1.8, 0.1); moor(.workBoat, side * (W / 2 + 2.0), 2.2, 0) }
            derrick(-x1 * 0.75, hi, D - 0.9, turn: side * -0.35, H: 5.4, reach: 4.6); if size == 3, i == 0 { treadwheel(x1 * 0.4, hi, 0.6) }
            goods(0, hi, D * 0.4, 5 + size * 2, spread: W * 0.36); goods(x1, lo, D + run + 1.6, 3, spread: 1.3); goods(2, h(here, 2, z0 - 4) + 0.02, z0 - 4, 5, spread: 2.2); coil(-1.6, hi, D - 1.4); coil(x1 + 1.8, lo, D + run + 0.8)
            warehouse(-side * (W / 2 + 4.6), z0 - 4.5, 6.6, 8.4); if i % 2 == 0 { netRack(side * (W / 2 + 4.4), z0 - 1.6, 4.6) }
            for k in 0..<5 { person(a.r(-W * 0.4, W * 0.4), hi, a.r(0, D - 0.8), a.r(-3, 3), k % 2) }; person(x1 + 0.7, lo, D + run + 2.2, 0.4); end() }
    }

    /// A quay whose wall follows the shore in uneven lengths. Returns points of its edge (metres in the frame of `here`).
    private mutating func quay(from u0: Float, to u1: Float, out o: ClosedRange<Float>, y top: Float, back: Float, wall: Int, _ wc: V, pave: Int, _ pc: V, facet: Float, bollard: Float = 7) -> [(p: SIMD2<Float>, n: SIMD2<Float>, u: Float)] {
        let n = max(2, Int((u1 - u0) / facet)), m = 5; var line: [(p: SIMD2<Float>, n: SIMD2<Float>, u: Float)] = []; let me = here
        func loc(_ w: SIMD2<Float>) -> SIMD2<Float> { let d = (w - me.q) / cityMetre; return SIMD2(d.x * me.c - d.y * me.s, d.x * me.s + d.y * me.c) }
        for i in 0...n { let u = u0 + (u1 - u0) * (Float(i) + (i == 0 || i == n ? 0 : a.r(-0.25, 0.25))) / Float(n), e = i == 0 || i == n ? Float(0.02) : a.r(o.lowerBound, o.upperBound); line.append((loc(shore.point(u, out: e)), .zero, u)) }
        for i in 0..<n { let a0 = line[i], b0 = line[i + 1], t = simd_normalize(b0.p - a0.p), nrm = SIMD2(-t.y, t.x) * (simd_dot(SIMD2(-t.y, t.x), SIMD2(0, 1)) < 0 ? -1 : 1); line[i].n = nrm; line[i + 1].n = nrm
            func top3(_ p: SIMD2<Float>, _ y: Float) -> V { V(p.x, y, p.y) }
            // Paved from the wall back to the town, meeting the ground as it comes.
            let k = max(1, Int(simd_distance(a0.p, b0.p) / 4)); for j in 0..<k { let u = a0.u + (b0.u - a0.u) * Float(j) / Float(k), v = a0.u + (b0.u - a0.u) * Float(j + 1) / Float(k), p0 = a0.p + (b0.p - a0.p) * Float(j) / Float(k), p1 = a0.p + (b0.p - a0.p) * Float(j + 1) / Float(k), q0 = loc(shore.point(u, out: -back)), q1 = loc(shore.point(v, out: -back))
                func y(_ p: SIMD2<Float>, _ s: Float) -> Float { let g = h(me, p.x, p.y); return max(g + 0.05, top * min(1, (1 - s) * 2.5) + min(g + 0.05, top) * (1 - min(1, (1 - s) * 2.5))) }
                for s in 0..<m { let s0 = Float(s) / Float(m), s1 = Float(s + 1) / Float(m), A = p0 + (q0 - p0) * s0, B = p1 + (q1 - p1) * s0, C = p1 + (q1 - p1) * s1, E = p0 + (q0 - p0) * s1; a.f.quad(top3(A, y(A, s0)), top3(B, y(B, s0)), top3(C, y(C, s1)), top3(E, y(E, s1)), pave, pc, hint: V(0, 1, 0)) } }
            let b = V(nrm.x, 0, nrm.y) * 0.35; a.f.quad(top3(a0.p, top), top3(b0.p, top), top3(b0.p, wl - 6) + b, top3(a0.p, wl - 6) + b, wall, wc, hint: V(nrm.x, 0, nrm.y)); let i2 = nrm * 0.22; a.f.beam(top3(a0.p - i2, top + 0.02), top3(b0.p - i2, top + 0.02), 0.52, wall, wc * 1.15)
            var d: Float = bollard * 0.5; let len = simd_distance(a0.p, b0.p); while d < len - 0.6 { let q = a0.p + t * d - nrm * 0.9; if era >= 9 { a.f.cylinder(q.x, q.y, top, top + 0.5, 0.22, 0.17, 10, Mat.metal, rgb(0.05, 0.05, 0.055), closed: false); a.f.dome(q.x, top + 0.52, q.y, V(0.28, 0.12, 0.28), 0, .pi, 10, 4, Mat.metal, rgb(0.05, 0.05, 0.055)) } else { a.f.cylinder(q.x, q.y, top, top + 0.7, 0.20, 0.17, 9, Mat.castle, wc * 0.8) }; d += bollard }
        }
        return line
    }
    private mutating func ironLamp(_ x: Float, _ z: Float, _ y: Float) { put(era >= 11 ? .lampModern : .lampOld, x, y, z); let p = here.at(x, z); lamps.append(SIMD4(p.x, p.y, 0.55, 0)) }

    /// Renaissance to Enlightenment: stone quays broken by stretches of open shore, tall ships, storehouses and a stone lighthouse.
    private mutating func stoneHarbour(_ frozen: Bool) {
        let n = size == 2 ? 1 : 3, all = sites(n + (size == 2 ? 2 : 2), gap: size == 2 ? 1.6 : 1.75, half: 0.6, reach: 0.7), c = a.pick(CityArchitect.stones), tall: CityProp = era == 6 ? .carrack : .barque
        for (i, s) in all.enumerated() { begin(s)
            if i >= n {      // between the quays the old timber landings live on
                let y = wl + 1.15, e = jetty(length: 13 + r(0, 4), width: 2.2, y: y, head: 5.4); if !frozen { moor(.workBoat, -3.1, e - 5, 0); moor(.rowboat, 2.6, e - 5, .pi) }; goods(0, y, e - 1, 3, spread: 0.8); netRack(5.8, -6.4, 4.6); clear(5.8, -6.4, 6, 4); end(); continue }
            let hw: Float = size == 2 ? 0.42 : 0.68, line = quay(from: s.u - hw, to: s.u + hw, out: 0.06...0.17, y: 0.42, back: 0.26, wall: Mat.castle, c * 0.82, pave: Mat.cobble, c * 0.80, facet: 0.34); clear(0, -5, hw * 80 + 1, 14)
            let k = line.count / 2, p = line[k].p, nn = line[k].n, turn = atan2f(nn.x, nn.y), side: Float = r() < 0.5 ? 1 : -1; let off: Float = size == 2 ? 6.2 : 6.8
            if !frozen { let ship: CityProp = i == 0 || size == 3 && i == 1 ? (size == 2 ? .cog : tall) : .cog; let q = p + nn * off; moor(ship, q.x, q.y, turn + side * .pi / 2, scale: shore.kind == 1 && ship == .barque ? 0.8 : 1); if let e = line.dropLast().last { let w = e.p + e.n * 2.6; moor(.workBoat, w.x, w.y, atan2f(e.n.x, e.n.y) - .pi / 2) } }
            derrick(p.x - side * 6, 0.42, p.y - 2.0, turn: turn, H: 6.2, reach: 5.4); if i == 0 { treadwheel(p.x + side * 5, 0.42, p.y - 3.0) }
            // Stone stairs down to the water.
            if let e = line.dropFirst().first { let q = e.p; for t in 0..<8 { let y = 0.42 - Float(t) * 0.22; a.f.box(q.x - 1.1, q.x + 1.1, wl - 3, y, q.y + Float(t) * 0.34, q.y + Float(t + 1) * 0.34, Mat.castle, c * 0.9) } }
            goods(p.x, 0.44, p.y - 4.2, 10 + size * 2, spread: hw * 22); for t in 0..<(size == 2 ? 1 : 3) { let q = line[min(line.count - 1, t * line.count / 3 + 1)].p; put(.cart, q.x + 1, 0.42, q.y - 6.4, 1.4); coil(q.x - 1.4, 0.42, q.y - 1.5) }
            let wn = size == 2 ? 1 : 3; for t in 0..<wn { let x = (Float(t) - Float(wn - 1) / 2) * 11.5 + a.r(-0.6, 0.6); warehouse(x, -15.5 + min(0, h(here, x, -12)), 8.6, 10) }
            for t in 0..<8 { let q = line[t % line.count].p; person(q.x + a.r(-3, 3), 0.44, q.y - a.r(2, 6), a.r(-3, 3), t % 2) }; for t in [1, line.count - 2] where era >= 7 && line.indices.contains(t) { ironLamp(line[t].p.x, line[t].p.y - 1.6, 0.42) }
            if i == 0, shore.kind == 2 { end(); begin(site(lightSpot(all, hw))); lighthouse(0, 6.5, base: 0.3, size == 2 ? 19 : 28); for _ in 0..<40 { let q = r(0, 6.28), d = r(5, 8.5); a.stone(cosf(q) * d, wl - 0.6 + r(0, 0.8), 6.5 + sinf(q) * d, r(0.6, 1.5), c * r(0.6, 0.85)) }; for t in 0..<12 { a.stone(a.r(-1.4, 1.4), wl + 0.1, -4 + Float(t) * 0.9, a.r(0.8, 1.3), c * 0.75) } }
            end() }
    }

    private mutating func steamCrane(_ x: Float, _ y: Float, _ z: Float, turn: Float, _ col: V) {      // on a legged iron base that carts pass under
        let d = V(sinf(turn), 0, cosf(turn)), s = V(d.z, 0, -d.x), iron = rgb(0.07, 0.075, 0.08), o = V(x, y, z), H: Float = 7
        for i in [Float(-1), 1] { for k in [Float(-1), 1] { a.f.beam(o + s * i * 2.6 + d * k * 2.2, o + V(0, H, 0) + s * i * 1.8 + d * k * 1.6, 0.34, Mat.metal, iron) }; a.f.beam(o + V(0, 0.8, 0) + s * i * 2.5 - d * 2.1, o + V(0, H - 0.6, 0) + s * i * 1.85 + d * 1.6, 0.14, Mat.metal, iron); a.f.beam(o + V(0, 0.8, 0) + s * i * 2.5 + d * 2.1, o + V(0, H - 0.6, 0) + s * i * 1.85 - d * 1.6, 0.14, Mat.metal, iron) }
        a.f.cylinder(x, z, y + H, y + H + 0.6, 2.4, 2.4, 18, Mat.metal, iron); let c = o + V(0, H + 0.6, 0) - d * 0.8; func box(_ w: Float, _ l: Float, _ h0: Float, _ h1: Float, _ m: Int, _ cc: V) { let e = [c + s * w + d * l, c - s * w + d * l, c - s * w - d * l, c + s * w - d * l]; for i in 0..<4 { let p = e[i], q = e[(i + 1) % 4]; a.f.quad(p + V(0, h0, 0), q + V(0, h0, 0), q + V(0, h1, 0), p + V(0, h1, 0), m, cc, hint: (p + q) * 0.5 - c) }; a.f.quad(e[0] + V(0, h1, 0), e[1] + V(0, h1, 0), e[2] + V(0, h1, 0), e[3] + V(0, h1, 0), m, cc, hint: V(0, 1, 0)) }
        box(1.5, 2.1, 0, 2.6, Mat.iron, col); box(1.7, 2.3, 2.6, 2.8, Mat.iron, iron); box(1.52, 0.7, 1.2, 2.1, Mat.glass, rgb(0.05, 0.06, 0.07))
        let foot = c + d * 1.9 + V(0, 0.6, 0), tip = foot + d * 9.5 + V(0, 9.5, 0); for (i, k) in [(Float(-1), Float(-1)), (1, -1), (-1, 1), (1, 1)] { a.f.beam(foot + s * i * 0.8 + V(0, k * 0.35, 0), tip + s * i * 0.12, 0.13, Mat.metal, col) }
        for t in 0..<9 { let u = Float(t) / 9, v = Float(t + 1) / 9; for i in [Float(-1), 1] { a.f.beam(foot + (tip - foot) * u + s * i * 0.8 * (1 - u * 0.85) - V(0, 0.35 * (1 - u), 0), foot + (tip - foot) * v + s * i * 0.8 * (1 - v * 0.85) + V(0, 0.35 * (1 - v), 0), 0.06, Mat.metal, col) } }
        a.f.beam(c + V(0, 4.8, 0) - d * 1.4, tip, 0.05, Mat.metal, iron); a.f.beam(c + V(0, 2.7, 0) - d * 1.4, c + V(0, 4.8, 0) - d * 1.4, 0.2, Mat.metal, iron); a.f.beam(tip, V(tip.x, y + 4.6, tip.z), 0.07, Mat.metal, iron); for i in [Float(-1), 1] { for k in [Float(-1), 1] { a.f.beam(V(tip.x, y + 4.6, tip.z), V(tip.x + i * 0.72, y + 3.78, tip.z + k * 0.72), 0.06, Mat.metal, iron) } }; a.f.box(tip.x - 0.8, tip.x + 0.8, y + 2.6, y + 3.8, tip.z - 0.8, tip.z + 0.8, Mat.planks, Self.plank, bottom: true)
    }
    private mutating func brickShed(_ x: Float, _ z: Float, _ w: Float, _ d: Float) {
        var y: Float = -9; for u in [-w / 2, 0, w / 2] { for v in [-d / 2, d / 2] { y = max(y, h(here, x + u, z + v)) } }; y += 0.05; let c = a.pick(CityArchitect.brickReds), H: Float = 6.2; clear(x, z, w + 0.6, d + 0.6); a.f.box(x - w / 2, x + w / 2, y - 3, y + H, z - d / 2, z + d / 2, Mat.brick, c)
        let n = max(1, Int(w / 9)); for i in 0..<n { let q = x - w / 2 + (Float(i) + 0.5) * w / Float(n); a.f.gable(w / Float(n), d, y + H, 2.6, over: 0.15, alongX: false, era == 9 ? Mat.slate : Mat.iron, era == 9 ? CityArchitect.slateC : rgb(0.22, 0.23, 0.235), wall: Mat.brick, wallCol: c, seed: 0.3, cx: q, cz: z); let f = z + d / 2; a.f.box(q - 1.9, q + 1.9, y, y + 4.2, f, f + 0.08, Mat.planks, rgb(0.05, 0.10, 0.075)); a.f.box(q - 2.2, q + 2.2, y + 4.2, y + 4.6, f, f + 0.14, Mat.sandstone, rgb(0.46, 0.42, 0.34)); a.arch(at: V(q, y + H + 0.2, f + 0.03), w: 1.2, h: 1.6, dir: V(0, 0, 1)) }
    }
    /// Industrial and Electric Ages: long granite wharves, piers on iron legs, steam cranes, brick sheds and steamers.
    private mutating func industrial(_ frozen: Bool) {
        let n = size == 2 ? 1 : 2, all = sites(n + (size == 2 ? 1 : 2), gap: size == 2 ? 1.7 : 2.0, half: 0.8, reach: 0.9), c = rgb(0.30, 0.29, 0.275)
        for (i, s) in all.enumerated() { begin(s)
            if i >= n { let y: Float = 0.15, L: Float = 17 + r(0, 5), e = jetty(length: L, width: 3.0, y: y, head: 0); if !frozen { moor(.trawler, -3.4, e - 5, 0); moor(.trawler, 3.5, e - 6, .pi); moor(.workBoat, -3.1, 3.4, 0) }; goods(0, y, e - 2, 5, spread: 1.0); netRack(6.2, -6.4, 4.8); clear(6, -6, 6, 4); ironLamp(1.1, e - 0.5, y); end(); continue }
            let hw: Float = size == 2 ? 0.55 : 0.98, line = quay(from: s.u - hw, to: s.u + hw, out: 0.12...0.20, y: 0.55, back: 0.28, wall: Mat.castle, c * 0.85, pave: Mat.cobble2, c * 0.75, facet: 0.5, bollard: 8); clear(0, -5, hw * 80 + 1, 15)
            let k = line.count / 2, p = line[k].p, nn = line[k].n, turn = atan2f(nn.x, nn.y), side: Float = r() < 0.5 ? 1 : -1
            if size == 3 {      // a finger pier on iron columns, with rails and a second berth
                let L: Float = shore.kind == 1 ? 30 : 58, w: Float = 9, x0 = p.x + side * hw * 14, y: Float = 0.5, z0 = p.y - 1; a.f.box(x0 - w / 2, x0 + w / 2, y - 0.55, y, z0, L, Mat.planks, Self.grey * 0.8, bottom: true); var z = z0 + 3; while z < L { for dx in [-w / 2 + 0.6, 0, w / 2 - 0.6] { a.f.cylinder(x0 + dx, z, wl - 6, y - 0.5, 0.24, 0.24, 9, Mat.metal, rgb(0.09, 0.075, 0.06)) }; a.f.beam(V(x0 - w / 2 + 0.6, wl - 0.2, z), V(x0 + w / 2 - 0.6, y - 0.6, z), 0.10, Mat.metal, rgb(0.09, 0.075, 0.06)); z += 4.5 }
                for dx in [Float(-0.72), 0.72] { a.f.box(x0 + dx - 0.05, x0 + dx + 0.05, y, y + 0.10, z0, L - 2, Mat.metal, rgb(0.25, 0.23, 0.21)) }; a.f.box(x0 - 2.4, x0 + 2.4, y, y + 3.6, L * 0.45, L * 0.72, Mat.weathered, rgb(0.20, 0.08, 0.05)); a.f.gable(4.8, L * 0.27, y + 3.6, 1.5, over: 0.5, alongX: false, Mat.iron, rgb(0.24, 0.24, 0.24), wall: Mat.weathered, wallCol: rgb(0.20, 0.08, 0.05), seed: 0.2, cx: x0, cz: L * 0.585); goods(x0, y, L - 6, 8, spread: 3); for q in 0..<4 { ironLamp(x0 + w / 2 - 0.6, 6 + Float(q) * L / 4.5, y); person(x0 + a.r(-3, 3), y, a.r(6, L - 3), a.r(-3, 3), q % 2) }
                if !frozen { if shore.kind == 2 { moor(.steamer, x0 + side * (w / 2 + 6.0), L * 0.52, 0) }; moor(.tug, x0 - side * (w / 2 + 4.6), L * 0.62, .pi) }
            }
            let far = size == 3 ? -side : 0, bp = p + SIMD2(nn.y, -nn.x) * far * hw * 15 + nn * (size == 3 ? 6.4 : 5.6); if !frozen { moor(i == 0 && !(shore.kind == 1 && size == 2) ? (size == 3 ? .steamer : .barque) : shore.kind == 1 ? .barge : .barque, bp.x, bp.y, turn + .pi / 2, scale: shore.kind == 1 ? 0.8 : size == 2 ? 0.75 : 1) }
            for t in 0..<(size == 2 ? 1 : 3) { let q = line[min(line.count - 1, 1 + t * max(1, (line.count - 1) / 3))].p; steamCrane(q.x + a.r(-2, 2), 0.55, q.y - 4.2, turn: turn + a.r(-0.5, 0.5), [rgb(0.05, 0.12, 0.09), rgb(0.22, 0.05, 0.03), rgb(0.09, 0.10, 0.11)][t % 3]) }
            goods(p.x, 0.57, p.y - 5.0, 12 + size * 4, spread: hw * 18); for t in line.indices where t % 2 == 1 { ironLamp(line[t].p.x + 1, line[t].p.y - 1.6, 0.55) }; if size == 3 { put(.oldLorry, p.x - 9, 0.55, p.y - 8.5, 1.5, CityFleet.paint(.oldLorry, 1)); put(.oldVan, p.x + 7, 0.55, p.y - 8.0, -1.6, CityFleet.paint(.oldVan, 2)); put(.cart, p.x + 1, 0.55, p.y - 7.6, 1.4) }
            for t in 0..<9 { let q = line[t % line.count].p; person(q.x + a.r(-4, 4), 0.57, q.y - a.r(2, 8), a.r(-3, 3), t % 2) }; let sw = hw * 80 * 0.36; for t in [Float(-1), 1] { brickShed(t * sw * 0.62, -17.5, sw, 11) }
            if i == 0, shore.kind == 2 { end(); begin(site(lightSpot(all, hw))); lighthouse(0, 6.5, base: 0.3, 26); for _ in 0..<44 { let q = r(0, 6.28), d = r(5, 8.5); a.stone(cosf(q) * d, wl - 0.6 + r(0, 0.8), 6.5 + sinf(q) * d, r(0.6, 1.5), c * r(0.6, 0.85)) }; for t in 0..<12 { a.stone(a.r(-1.4, 1.4), wl + 0.1, -4 + Float(t) * 0.9, a.r(0.8, 1.3), c * 0.75) } }
            end() }
    }

    /// A modern village or town: concrete pontoons with yachts and trawlers on an otherwise natural shore.
    private mutating func modernSmall(_ frozen: Bool) {
        for (i, s) in sites(size == 1 ? 1 : 3, gap: 1.3, half: 0.5, reach: 0.9).enumerated() { begin(s); let L: Float = (size == 1 ? 15 : 26) + r(0, 6), y: Float = -0.55, w: Float = 2.6, grey = rgb(0.42, 0.42, 0.40); var z0: Float = -2; while z0 > -14, h(here, 0, z0) < -0.12 { z0 -= 1 }
            clear(0, z0 / 2 - 3, 9, -z0 + 8); let g = h(here, 0, z0) + 0.08; a.f.quad(V(-1, g, z0), V(1, g, z0), V(1, y + 0.05, 3), V(-1, y + 0.05, 3), Mat.metalPlate, grey * 0.9, hint: V(0, 1, 0)); a.f.quad(V(-1, g - 0.15, z0), V(1, g - 0.15, z0), V(1, y - 0.1, 3), V(-1, y - 0.1, 3), Mat.metalPlate, grey * 0.4, hint: V(0, -1, 0)); for sx in [Float(-1), 1] { CityPropBuilder.rail(&a.f, [V(sx, g, z0), V(sx, (g + y) / 2, (z0 + 3) / 2), V(sx, y, 3)], 1.0, rgb(0.5, 0.5, 0.5)) }
            var z: Float = 2.4; while z < L { let e = min(z + 6.0, L); a.f.box(-w / 2, w / 2, wl - 0.4, y, z, e - 0.12, Mat.concrete, grey, top: Mat.planks, topCol: rgb(0.33, 0.28, 0.21)); for sx in [-w / 2 - 0.15, w / 2 + 0.15] { a.f.cylinder(sx, z + 0.5, wl - 6, y + 1.7, 0.17, 0.17, 10, Mat.metal, rgb(0.30, 0.30, 0.29), cap: Mat.paint, capCol: rgb(0.7, 0.7, 0.68)) }
                if z > 4 { for sx in [Float(-1), 1] { a.f.box(min(sx * w / 2, sx * (w / 2 + 6)), max(sx * w / 2, sx * (w / 2 + 6)), wl - 0.2, y - 0.04, z - 0.4, z + 0.4, Mat.concrete, grey, top: Mat.planks, topCol: rgb(0.33, 0.28, 0.21)); if !frozen, a.chance(0.85) { moor(i == 0 && a.chance(0.5) || a.chance(0.25) ? .trawler : a.chance(0.75) ? .yacht : .rowboat, sx * (w / 2 + 5.0), z + 2.9, sx * -.pi / 2) } } }; z = e }
            person(0.3, y, L * 0.5, 1.4, 1); person(0.9, y, L * 0.5 + 0.2, -1.6, 1); person(-0.4, y, L - 1.5, 0.2); ironLamp(-0.9, z0 - 1.5, h(here, -0.9, z0 - 1.5)); goods(3, h(here, 3, z0 - 3), z0 - 3, 3)
            if i == 0 { let y0 = h(here, -7.5, z0 - 6) + 0.1; clear(-7.5, z0 - 6, 9, 7); a.f.box(-11.2, -3.8, y0 - 2, y0 + 3.0, z0 - 9, z0 - 3, Mat.panels, rgb(0.62, 0.62, 0.60)); a.f.box(-11.6, -3.4, y0 + 3.0, y0 + 3.25, z0 - 9.4, z0 - 2.2, Mat.metal, rgb(0.20, 0.24, 0.27), bottom: true); a.f.box(-10.8, -4.2, y0 + 0.9, y0 + 2.4, z0 - 3.02, z0 - 2.95, Mat.glass, CityPropBuilder.glassCol, e: 0.8) }
            if i == 0, size == 2, shore.kind == 2 { end(); begin(site(s.u + (s.u > 0 ? -1 : 1) * 0.75)); lighthouse(0, 6.5, base: 0.3, 20); for _ in 0..<44 { let q = r(0, 6.28), d = r(5, 8.5); a.stone(cosf(q) * d, wl - 0.6 + r(0, 0.8), 6.5 + sinf(q) * d, r(0.6, 1.5), rgb(0.25, 0.24, 0.22) * r(0.7, 1.1)) }; for t in 0..<12 { a.stone(a.r(-1.4, 1.4), wl + 0.1, -4 + Float(t) * 0.9, a.r(0.8, 1.3), rgb(0.24, 0.23, 0.21)) } }
            end() }
    }

    // MARK: The modern port

    private mutating func gantry(_ x: Float, _ z: Float, _ y: Float, reach: Float, _ c: V) {      // ship-to-shore container crane; the ship lies towards +z
        let H: Float = 33, W: Float = 8.5, g: Float = 14; func p(_ dx: Float, _ dy: Float, _ dz: Float) -> V { V(x + dx, y + dy, z + dz) }
        for sx in [-W, W] { for dz in [Float(0), -g] { a.f.beam(p(sx, 1.4, dz), p(sx, H + (dz == 0 ? 13 : 4), dz), 1.05, Mat.paint, c); a.f.box(x + sx - 2.6, x + sx + 2.6, y + 0.15, y + 1.5, z + dz - 0.6, z + dz + 0.6, Mat.metalPlate, rgb(0.10, 0.10, 0.11)) }; a.f.beam(p(sx, 9, 0), p(sx, 9, -g), 0.9, Mat.paint, c); a.f.beam(p(sx, 9, 0), p(sx, H - 1, -g), 0.45, Mat.paint, c); a.f.beam(p(sx, H, 2), p(sx, H, -g - 9), 1.1, Mat.paint, c); a.f.beam(p(sx, H + 13, 0), p(sx, H + 1, -g - 4), 0.35, Mat.paint, c) }
        for dz in [Float(0), -g] { a.f.beam(p(-W, 9, dz), p(W, 9, dz), 0.9, Mat.paint, c); a.f.beam(p(-W, H, dz), p(W, H, dz), 1.0, Mat.paint, c) }; a.f.beam(p(-W, H + 13, 0), p(W, H + 13, 0), 0.8, Mat.paint, c)
        for sx in [Float(-2.4), 2.4] { a.f.beam(p(sx, H - 0.6, -g - 9), p(sx, H - 0.6, reach), 1.0, Mat.paint, c); a.f.beam(p(sx * 0.9, H + 12.6, 0), p(sx, H, reach * 0.92), 0.22, Mat.paint, c); a.f.beam(p(sx * 0.9, H + 12.6, 0), p(sx, H, reach * 0.5), 0.22, Mat.paint, c) }
        var q: Float = -g - 8; while q < reach { a.f.beam(p(-2.4, H - 0.6, q), p(2.4, H - 0.6, q), 0.3, Mat.paint, c); q += 5 }
        a.f.box(x - 3.6, x + 3.6, y + H + 0.2, y + H + 4.4, z - g - 7, z - g + 2, Mat.metal, rgb(0.55, 0.56, 0.56)); let t = reach * a.r(0.35, 0.75); a.f.box(x - 2.6, x + 2.6, y + H - 2.4, y + H - 1.2, z + t - 2, z + t + 2, Mat.metalPlate, rgb(0.16, 0.16, 0.17), bottom: true); a.f.box(x + 0.9, x + 2.5, y + H - 5, y + H - 2.4, z + t - 1, z + t + 1, Mat.glass, CityPropBuilder.glassCol, e: 0.8)
        let low: Float = a.r(14, 24); for sx in [Float(-1), 1] { for dz in [Float(-1), 1] { a.f.beam(p(sx, H - 2.4, t + dz * 0.6), p(sx, low + 0.4, t + dz * 0.6), 0.05, Mat.metal, rgb(0.1, 0.1, 0.1)) } }; a.f.box(x - 3, x + 3, y + low, y + low + 0.45, z + t - 1.1, z + t + 1.1, Mat.paint, rgb(0.55, 0.32, 0.02), bottom: true)
        let s0 = a.f.out.count; CityPropBuilder.container(&a.f, 0, y + low - 2.6, 0, Int(a.r(0, 90))); for i in s0..<a.f.out.count { spin(i, x, z + t) }
    }
    /// Turns a container just added about the frame's origin so it lies along x at (x, z).
    private mutating func spin(_ i: Int, _ x: Float, _ z: Float) {
        let o = V(here.q.x, 0, here.q.y), p = a.f.out[i].pos, d = V(p.x, 0, p.z) - o, e = V(d.z, 0, -d.x), w = here.at(x, z), n = a.f.out[i].normal
        a.f.out[i].pos = SIMD4(w.x + e.x, p.y, w.y + e.z, p.w); a.f.out[i].normal = SIMD4(n.z, n.y, -n.x, n.w)
    }
    private mutating func stack(_ x: Float, _ y: Float, _ z: Float, high: Int) { for k in 0..<high { let s0 = a.f.out.count; CityPropBuilder.container(&a.f, 0, y + Float(k) * 2.6, 0, Int(a.r(0, 97))); for i in s0..<a.f.out.count { spin(i, x, z) } } }

    /// Atomic Age onwards, in a city: the one waterfront that really is a flat strip.
    private mutating func terminal(_ frozen: Bool) {
        let river = shore.kind == 1, half: Float = min(span * 0.42, river ? 1.35 : 2.35) , yaw = atan2f(shore.outward.x, shore.outward.y); var best: (Float, Float)?      // the emptiest straight run in front of the town
        var u = -span + half * 0.7; while u <= span - half * 0.7 { var cost: Float = abs(u) * 0.05; var v = -half; while v <= half { for o in [Float(-0.1), 0.35, 0.8] where blocked(shore.point(u + v, out: o), 0.06) { cost += 1 }; v += 0.12 }; if best == nil || cost < best!.1 { best = (u, cost) }; u += 0.1 }
        guard let (uc, cost) = best else { return }; if cost > 5 { modernSmall(frozen); return }
        var far: Float = -99, near: Float = 99; var v = -half; while v <= half { let q = shore.near(uc + v); far = max(far, q); near = min(near, q); v += 0.05 }
        begin(Site(q: shore.along * uc + shore.outward * near, c: cosf(yaw), s: sinf(yaw), yaw: yaw, u: uc)); let X = half / cityMetre, y: Float = 0.75, edge = (far - near) / cityMetre + (river ? 9 : 20), back: Float = -max(6, (near - layout.shoreDistance) / cityMetre - 1), con = rgb(0.36, 0.36, 0.345)
        clear(0, (edge + back) / 2, 2 * X, edge - back); let deep = wl - 9
        a.f.box(-X, X, deep, y, back, edge, Mat.concreteWorn, con * 0.8, top: Mat.concrete, topCol: con); for x in [-X, X] { for _ in 0..<Int(edge - back) { a.stone(x + a.r(-0.5, 1) * (x < 0 ? -2.2 : 2.2), wl - 0.5 + a.r(-0.3, 0.9), a.r(back + 4, edge - 1), a.r(0.6, 1.4), rgb(0.24, 0.235, 0.225) * a.r(0.75, 1.1)) } }
        for x in stride(from: -X, to: X, by: 9) { a.f.box(x, x + 0.06, y, y + 0.012, back, edge, Mat.paint, con * 0.45) }; for z in [edge - 3.0, edge - 17.0] { a.f.box(-X + 2, X - 2, y, y + 0.03, z - 0.5, z + 0.5, Mat.paint, rgb(0.50, 0.40, 0.04)); a.f.box(-X + 2, X - 2, y, y + 0.09, z - 0.06, z + 0.06, Mat.metal, rgb(0.2, 0.2, 0.2)) }; a.f.box(-X, X, y, y + 0.28, edge - 0.45, edge, Mat.paint, rgb(0.52, 0.42, 0.04))
        var x = -X + 5; while x < X - 2 { a.f.cylinder(x, edge - 1.2, y, y + 0.55, 0.32, 0.26, 12, Mat.metal, rgb(0.06, 0.06, 0.065)); a.f.dome(x, y + 0.6, edge - 1.2, V(0.42, 0.16, 0.42), 0, .pi, 12, 4, Mat.metal, rgb(0.06, 0.06, 0.065)); a.f.box(x + 3.4, x + 5.0, wl + 0.2, y - 0.1, edge, edge + 0.7, Mat.paint, rgb(0.02, 0.02, 0.022)); x += 11 }
        let cols = [rgb(0.03, 0.14, 0.34), rgb(0.48, 0.10, 0.02), rgb(0.50, 0.52, 0.52), rgb(0.03, 0.26, 0.26)], n = river ? 1 : max(2, min(4, Int(X / 24))), c = cols[Int(layout.seed % 4)]
        for i in 0..<n { let gx = n == 1 ? X * 0.25 : -X * 0.72 + Float(i) * X * 1.05 / Float(n - 1); river ? steamCrane(gx, y, edge - 5, turn: 0.15, c) : gantry(gx, edge - 3, y, reach: 37, c) }
        // Rows of containers behind the cranes, with lanes for the lorries.
        let zs = edge - 24, rows = Int((zs - back - 2) / 2.6); var bx = -X + 10; while bx < X * 0.62 { for q in 0..<max(rows, 0) where q % 5 != 4 { let hgt = a.chance(0.88) ? Int(a.r(1.4, 5.2)) : 0; stack(bx, y, back + 4 + Float(q) * 2.6, high: hgt) }; bx += 13.4 }
        if rows < 3 { bx = -X + 10; while bx < X * 0.5 { stack(bx, y, max(back + 3, 1), high: Int(a.r(1, 4))); bx += 14 } }
        for i in 0..<Int(X / 14) { let q = -X + 8 + Float(i) * 27; if q > X - 6 { break }; let k: CityProp = i % 4 == 3 ? .tanker : i % 4 == 1 ? .boxlorry : .container; put(k, q, y, edge - 9.5, i % 2 == 0 ? .pi / 2 : -.pi / 2, CityFleet.paint(k, UInt64(i))) }
        for sx in [-X * 0.86, -X * 0.1, X * 0.66] { a.f.cylinder(sx, back + 2, y, y + 27, 0.38, 0.18, 10, Mat.metal, rgb(0.42, 0.43, 0.43)); a.f.cylinder(sx, back + 2, y + 26.4, y + 27.2, 1.5, 1.5, 12, Mat.metal, rgb(0.2, 0.2, 0.2)); for k in 0..<8 { let q = Float(k) * 0.785; a.f.dome(sx + cosf(q) * 1.4, y + 26.2, back + 2 + sinf(q) * 1.4, V(0.24, 0.12, 0.24), 0, .pi, 8, 4, Mat.emissive, rgb(1, 0.9, 0.72), e: 6) }; let p = here.at(sx, back + 2); lamps.append(SIMD4(p.x, p.y, 1.8, 0)) }
        // Port office and shed at the quiet end.
        let ox = X * 0.80, dw = min(16, X * 0.30), z1 = back + 5.5; a.f.box(ox - dw / 2, ox + dw / 2, y, y + 7.5, z1 - 5, z1 + 5, Mat.panels, rgb(0.58, 0.59, 0.59)); a.f.box(ox - dw / 2 - 0.4, ox + dw / 2 + 0.4, y + 7.5, y + 8.0, z1 - 5.4, z1 + 5.4, Mat.metal, c); for k in 0..<2 { a.f.box(ox - dw / 2 + 0.6, ox + dw / 2 - 0.6, y + 1 + Float(k) * 3.2, y + 2.9 + Float(k) * 3.2, z1 + 5, z1 + 5.05, Mat.glass, CityPropBuilder.glassCol, e: 0.9) }
        for k in 0..<9 { person(a.r(-X * 0.8, X * 0.8), y, edge - a.r(5, 12), a.r(-3, 3), k % 2) }
        if !frozen { if river { moor(.barge, -X * 0.25, edge + 5.2, .pi / 2); moor(.tug, X * 0.62, edge + 5.4, -.pi / 2, scale: 0.8) } else { moor(.boxShip, -X * 0.10, edge + 15.4, .pi / 2 * (layout.seed % 2 == 0 ? 1 : -1), scale: min(1, X / 74)); moor(.tug, X * 0.98 + 4, edge + 7, 0.5) } }
        end()
        // The rest of the shore stays a shore, with moorings for small craft, a passenger pier and the light.
        let spare = sites(12, gap: 0.8, half: 0.35, reach: 0.9).filter { abs($0.u - uc) > half + 0.75 }.prefix(river ? 2 : 3); for (i, s) in spare.enumerated() { begin(s); if i == 0, !river, population > 20_000, abs(s.u - uc) > half + 1.0 { cruisePier(frozen, away: (s.u > uc ? 1 : -1) * simd_dot(SIMD2(s.c, -s.s), shore.along)) } else { marina(frozen) }; end() }
        if !river { let s = site(uc + (uc > 0 ? -1 : 1) * (half + 0.45)); if !blocked(s.at(0, 7), 0.15) { begin(s); lighthouse(0, 7, base: 0.3, 24); for _ in 0..<44 { let q = r(0, 6.28), d = r(5, 8.5); a.stone(cosf(q) * d, wl - 0.6 + r(0, 0.8), 7 + sinf(q) * d, r(0.6, 1.5), rgb(0.25, 0.24, 0.22) * r(0.7, 1.1)) }; for t in 0..<12 { a.stone(a.r(-1.4, 1.4), wl + 0.1, -4 + Float(t) * 0.9, a.r(0.8, 1.3), rgb(0.24, 0.23, 0.21)) }; end() } }
    }
    private mutating func marina(_ frozen: Bool) {
        let L: Float = 24, y: Float = -0.55, w: Float = 2.6, g = rgb(0.42, 0.42, 0.40); clear(0, -5, 8, 9); let top = max(h(here, 0, -9), -0.3) + 0.06; a.f.quad(V(-1, top, -9), V(1, top, -9), V(1, y + 0.05, 3), V(-1, y + 0.05, 3), Mat.metalPlate, g * 0.9, hint: V(0, 1, 0)); for sx in [Float(-1), 1] { CityPropBuilder.rail(&a.f, [V(sx, top, -9), V(sx, (top + y) / 2, -3), V(sx, y, 3)], 1.0, rgb(0.5, 0.5, 0.5)) }
        var z: Float = 2.4; while z < L { a.f.box(-w / 2, w / 2, wl - 0.4, y, z, z + 5.9, Mat.concrete, g, top: Mat.planks, topCol: rgb(0.33, 0.28, 0.21)); for sx in [Float(-1), 1] { a.f.cylinder(sx * (w / 2 + 0.15), z + 0.5, wl - 6, y + 1.7, 0.17, 0.17, 10, Mat.metal, rgb(0.30, 0.30, 0.29)); if z > 4 { a.f.box(min(sx * w / 2, sx * (w / 2 + 6)), max(sx * w / 2, sx * (w / 2 + 6)), wl - 0.2, y - 0.04, z - 0.4, z + 0.4, Mat.concrete, g, top: Mat.planks, topCol: rgb(0.33, 0.28, 0.21)); if !frozen, a.chance(0.9) { moor(a.chance(0.7) ? .yacht : .trawler, sx * (w / 2 + 5.0), z + 2.9, sx * -.pi / 2) } } }; z += 6 }
        person(0.3, y, 12, 1.4, 1); person(0.9, y, 12.2, -1.6, 1)
    }
    private mutating func cruisePier(_ frozen: Bool, away sd: Float) {      // the liner lies on the side away from the terminal
        let sg: Float = sd < 0 ? -1 : 1
        let L: Float = 118, y: Float = 0.6, w: Float = 13, con = rgb(0.40, 0.40, 0.385); clear(0, -6, 20, 14); a.f.box(-w / 2, w / 2, y - 1.0, y, -12, L, Mat.concreteWorn, con * 0.8, top: Mat.concrete, topCol: con, bottom: true); var z: Float = 3; while z < L { for x in [-w / 2 + 1, w / 2 - 1] { a.f.cylinder(x, z, wl - 9, y - 0.9, 0.55, 0.55, 12, Mat.concreteWorn, con * 0.7) }; if Int(z) % 18 < 9 { ironLamp(-sg * (w / 2 - 0.7), z, y) }; z += 9 }
        let g = CityPropBuilder.glassCol; a.f.loft([Float(14), 22, 44, 52].enumerated().map { i, zz in let k: Float = i == 0 || i == 3 ? 0.55 : 1; return (0...10).map { j in let q = Float(j) / 10 * .pi; return V(cosf(q) * 4.8, y + sinf(q) * 7.5 * k, zz) } + [V(-4.8, y - 0.1, zz), V(4.8, y - 0.1, zz)] }, { i, j in j % 2 == 0 ? (Mat.glass, g) : (Mat.paint, rgb(0.66, 0.67, 0.67)) }); a.f.box(-1.4, 1.4, y + 4.6, y + 7.0, 52, 74, Mat.glass, g, e: 0.8, bottom: true); a.f.beam(V(sg * 1.4, y + 5.8, 72), V(sg * (w / 2 + 2.6), y + 8.0, 72), 2.2, Mat.glass, g)
        if !frozen { moor(.liner, sg * (w / 2 + 13.6), L * 0.56, 0); moor(.tug, -sg * (w / 2 + 5.6), L * 0.5, .pi) }; for k in 0..<8 { person(-sg * a.r(4.9, 5.5), y, a.r(4, L - 6), a.r(-3, 3), k % 2) }
    }

    // MARK: Under way

    /// Craft that come and go: each sails a long oval off the town.
    private mutating func traffic() {
        guard size > 0 else { return }; let river = shore.kind == 1, W = layout.riverWidth; var fleet: [(CityProp, Float)]      // kind, how far out
        switch era {
        case 0: fleet = population > 120 ? [(.canoe, 0.7)] : []
        case 1: fleet = [(.canoe, 0.8), (.sailOld, 1.8)]
        case 2, 3: fleet = [(.sailOld, 1.4), (.canoe, 0.8), (.sailOld, 2.6)]
        case 4: fleet = [(.sailOld, 1.4), (.longship, 1.9), (.sailOld, 3.0)]
        case 5: fleet = [(.sailOld, 1.4), (.cogSail, 2.6), (.sailOld, 3.4)]
        case 6: fleet = [(.sailOld, 1.5), (.cogSail, 2.6), (.carrackSail, 4.2)]
        case 7, 8: fleet = [(.sailOld, 1.5), (.barqueSail, 4.4), (.cogSail, 2.9)]
        case 9, 10: fleet = [(.trawler, 1.8), (.steamer, 5.0), (.barqueSail, 7.5)]
        default: fleet = [(.yacht, 2.2), (.trawler, 3.0), (.boxShip, 13), (.yacht, 4.2), (.tug, 5.6)]
        }
        if river { fleet = fleet.filter { ![.carrackSail, .barqueSail, .steamer, .boxShip, .tug].contains($0.0) }; if era >= 9 { fleet.append((.barge, 1)) } }
        fleet = Array(fleet.prefix(size == 1 ? 1 : size == 2 ? 3 : 5))
        for (i, f) in fleet.enumerated() { let big = [.boxShip, .steamer, .barqueSail].contains(f.0); var u = r(-0.3, 0.3) * span, loop = (river ? span * 0.55 : big ? 16 : 4) * r(0.8, 1.2)
            if river { var tries = 0; func hit() -> Bool { var v = -loop - 0.5; while v <= loop + 0.5 { for o in [W * 0.3, W * 0.5, W * 0.7] where blocked(shore.point(u + v, out: o), 0.25) { return true }; v += 0.2 }; return false }; while tries < 24, hit() { u = r(-1, 1) * (span + 1.5); loop *= 0.92; tries += 1 }; if tries >= 24 { continue } }
            boats.append(Boat(kind: f.0, pos: .zero, yaw: 0, color: Self.paints[(i * 2 + Int(layout.seed % 5)) % 5], u: u, out: river ? W * (0.45 + 0.12 * Float(i % 2)) : f.1 + 0.6, loop: loop, wide: river ? min(0.30, W * 0.10) : f.1 * 0.25, pace: big ? 0.075 : f.0 == .canoe ? 0.03 : 0.055, phase: r(0, 6))) }
    }
    /// Where a craft is at a moment, and which way it heads.
    func place(_ b: Boat, _ time: Float) -> (SIMD2<Float>, Float) {
        if b.loop <= 0 { return (b.pos, b.yaw) }
        func at(_ q: Float) -> SIMD2<Float> { let u = b.u + b.loop * cosf(q), n = (shore.near(u - 1.2) + shore.near(u - 0.5) + shore.near(u) + shore.near(u + 0.5) + shore.near(u + 1.2)) / 5; if shore.kind == 1 { let o = (shore.over(u - 1.2) + shore.over(u - 0.5) + shore.over(u) + shore.over(u + 0.5) + shore.over(u + 1.2)) / 5; return shore.along * u + shore.outward * (n + (o - n) * b.out / layout.riverWidth + b.wide * sinf(q)) }; var p = shore.along * u + shore.outward * (n + b.out + b.wide * sinf(q)); if shore.kind == 2 { let d = shore.distance(p), least = b.out * 0.55; if d < least { p += shore.outward * (least - d) } }; return p }
        let q = b.phase + time * b.pace / b.loop, p = at(q), e = at(q + 0.06 / b.loop) - p; return (p, atan2f(e.x, e.y))
    }
}
