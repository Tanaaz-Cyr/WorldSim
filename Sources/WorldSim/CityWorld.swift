import Foundation
import simd

struct CityTreeInstance { var posScale: SIMD4<Float>; var rot: SIMD4<Float> }
struct CityPropInstance { var posScale: SIMD4<Float>; var rot: SIMD4<Float>; var color: SIMD4<Float> }

/// Everything the realistic renderer needs to draw one settlement at one moment in history.
final class CityWorld {
    struct Input {
        var layout: CityMapLayout
        var development: Double
        var previousDevelopment: Double?
        var population: Double
        var trade: Float
        var season: CitySeason
        var seasonStrength: Float
        /// Day of the year as the northern hemisphere would count it, running on from year to year.
        var growDay: Double = 197
        /// Open country for a battle: no town, a natural shore, and camps at (x, z).
        var field = false, camps: [SIMD2<Float>] = []
    }
    struct Chunk { var center: SIMD3<Float>; var radius: Float; var start: Int; var count: Int; var low = SIMD3<Float>(repeating: 1e9), high = SIMD3<Float>(repeating: -1e9) }
    struct Spot { var pos: SIMD2<Float>; var yaw: Float; var kind: Int; var lift: Float = 0; var note = ""; /// Taken before others, so that a new hall or arena is not left empty.
        var first = false }          // 0 stand, 1 talk, 2 sit, 3 pray, 4 kneel, 5 bow

    let input: Input
    private(set) var vertices: [CityVertex] = []
    private(set) var chunks: [Chunk] = []
    private(set) var terrain: [CityVertex] = []
    private(set) var terrainIndex: [UInt32] = []
    private(set) var trees: [[CityTreeInstance]] = Array(repeating: [], count: CityTreeKind.allCases.count)
    private(set) var props: [[CityPropInstance]] = Array(repeating: [], count: CityProp.allCases.count)
    private(set) var segs: [SIMD4<Float>] = []
    private(set) var rects: [SIMD4<Float>] = []
    private(set) var lamps: [SIMD4<Float>] = []
    private(set) var spots: [Spot] = []
    /// Where people work and live: workshops, pastures, stalls and doors.
    private(set) var plan = CityWorkplan()
    /// Sidewalk width (units), road half-width scale and overall paving.
    private(set) var sidewalk: Float = 0, roadScale: Float = 1
    let mapHalf: Float, ground: CityGround
    private(set) var railway: CityRailway?, airfield: Float = 0       // rail line; surface height of the runway
    var growing = false

    var cells: [SIMD2<Int32>: [CityVertex]] = [:]
    /// Dev tool: whether to look for things that hang in the air, and what was found.
    static var checks = false
    private(set) var afloat: [String] = []
    private var legacyCache: [SIMD3<Float>: (Float, SIMD4<Float>)] = [:]

    init(_ i: Input) {
        input = i
        mapHalf = i.layout.radius * 1.22 + 0.6
        ground = CityGround(i.layout, development: i.development, field: i.field)
        build()
    }

    // MARK: Occupied ground

    private struct Plot { var c: SIMD2<Float>; var h: SIMD2<Float>; var cs: Float; var sn: Float }
    private var plots: [Plot] = [], plotGrid: [SIMD2<Int32>: [Int]] = [:]
    private func cell(_ p: SIMD2<Float>) -> SIMD2<Int32> { SIMD2(Int32(floorf(p.x)), Int32(floorf(p.y))) }
    private func axes(_ p: Plot) -> (SIMD2<Float>, SIMD2<Float>) { (SIMD2(p.cs, -p.sn), SIMD2(p.sn, p.cs)) }
    private func overlaps(_ a: Plot, _ b: Plot) -> Bool {
        let d = b.c - a.c, (ax, az) = axes(a), (bx, bz) = axes(b)
        for n in [ax, az, bx, bz] {
            let ra = abs(simd_dot(ax, n)) * a.h.x + abs(simd_dot(az, n)) * a.h.y, rb = abs(simd_dot(bx, n)) * b.h.x + abs(simd_dot(bz, n)) * b.h.y
            if abs(simd_dot(d, n)) > ra + rb - 0.0025 { return false }
        }
        return true
    }
    private func free(_ p: Plot) -> Bool {
        let c = cell(p.c)
        for x in -1...1 { for z in -1...1 { for i in plotGrid[c &+ SIMD2(Int32(x), Int32(z))] ?? [] where overlaps(p, plots[i]) { return false } } }
        for p2 in bigPlots where overlaps(p, p2) { return false }
        return true
    }
    private var bigPlots: [Plot] = [], strip: Plot?
    private func plot(_ x: Float, _ z: Float, _ hw: Float, _ hd: Float, _ yaw: Float) -> Plot { Plot(c: SIMD2(x, z), h: SIMD2(hw, hd), cs: cosf(yaw), sn: sinf(yaw)) }
    private func add(_ p: Plot, paved: Bool = true) {
        if max(p.h.x, p.h.y) > 0.9 { bigPlots.append(p) } else { plots.append(p); plotGrid[cell(p.c), default: []].append(plots.count - 1) }
        if paved { rects.append(SIMD4(p.c.x, p.c.y, p.h.x, p.h.y)); rects.append(SIMD4(p.cs, p.sn, 0, 0)) }
    }
    private var roads: [(SIMD2<Float>, SIMD2<Float>, Float)] = [], roadGrid: [SIMD2<Int32>: [Int]] = [:]
    /// Distance from the nearest road edge (large when far away).
    func roadDistance(_ p: SIMD2<Float>) -> Float {
        var best: Float = 9
        for i in roadGrid[cell(p)] ?? [] {
            let (a, b, h) = roads[i], ab = b - a, t = min(max(simd_dot(p - a, ab) / max(simd_length_squared(ab), 1e-9), 0), 1)
            best = min(best, simd_distance(p, a + ab * t) - h)
        }
        return best
    }
    func inWater(_ p: SIMD2<Float>, margin: Float) -> Bool {
        let l = input.layout; guard l.waterKind > 0 else { return false }
        if let s = l.shore { return s.distance(p) > -margin }
        let d = simd_dot(p, ground.outward); return d > l.shoreDistance - margin
    }

    // MARK: Build

    /// A stretch of country with nothing on it but what grows there.
    private func openField() {
        let l = input.layout; var rng = SplitMix64(seed: l.seed ^ 0x4649_454C_44); buildTerrain()
        lamps = input.camps.map { SIMD4($0.x, $0.y, 1.3, 0) }
        nature(rng: &rng)
    }

    private func build() {
        if input.field { openField(); return }
        let l = input.layout, dev = input.development, pop = input.population, cls = l.settlementClass
        var rng = SplitMix64(seed: l.seed ^ 0x574F_524C_4432)
        func rnd(_ a: Float = 0, _ b: Float = 1) -> Float { a + (b - a) * rng.nextFloat() }
        let paved = cls == .city ? dev >= 6 : dev >= 9
        roadScale = cls == .village ? 0.62 : cls == .town ? 0.9 : 1.05
        sidewalk = (cls == .village ? 1.2 : dev >= 9 ? 3.0 : 2.1) * cityMetre
        var streetLevel: [Int] = []
        for s in l.streets {
            let level = s.surfaceLevel(development: dev), h = s.width * roadScale * 0.5; streetLevel.append(level)
            let n = s.points.count; for i in 0..<(s.closed ? n : n - 1) {
                let a = s.points[i], b = s.points[(i + 1) % n]
                segs.append(SIMD4(a.x, a.y, b.x, b.y)); segs.append(SIMD4(h, Float(level), 0, 0)); roads.append((a, b, h))
                let lo = cell(simd_min(a, b) - 0.75), hi = cell(simd_max(a, b) + 0.75)
                for x in lo.x...hi.x { for z in lo.y...hi.y { roadGrid[SIMD2(x, z), default: []].append(roads.count - 1) } }
            }
        }
        for f in l.farms { bigPlots.append(plot(f.x, f.z, f.halfW + 0.03, f.halfD + 0.03, f.yaw)) }
        buildTerrain()

        // Parcels of the saved layout keep their purpose and place.
        let bucketNow = CitySceneBuilder.bucket(for: Int(floor(dev)))
        let airport = !l.airportBlocks.isEmpty && l.airportBlocks.allSatisfy { $0 < l.blocks.count && CityMapLayout.styleEra(for: l.blocks[$0], development: dev, foundingEra: l.foundingEra) >= 10 }
        if let si = l.stationBlock, l.blocks.indices.contains(si), CityMapLayout.styleEra(for: l.blocks[si], development: dev, foundingEra: l.foundingEra) >= 9 { buildRailway(l.blocks[si], modern: bucketNow >= 4) }
        sacred = l.blocks.indices.filter { l.blocks[$0].kind == .temple && l.blocks[$0].transport == 0 && !inWater(SIMD2(l.blocks[$0].x, l.blocks[$0].z), margin: 0) }; faithful = l.worship.isEmpty ? [usualFaith()] : l.worship
        book.look(input.growDay); hall = nextHall()
        for (i, b) in l.blocks.enumerated() {
            let se = CityMapLayout.styleEra(for: b, development: dev, foundingEra: l.foundingEra)
            let grow = input.previousDevelopment.map { CitySceneBuilder.bucket(for: CityMapLayout.styleEra(for: b, development: $0, foundingEra: l.foundingEra)) != CitySceneBuilder.bucket(for: se) } ?? false
            if b.transport == 2 {
                add(plot(b.x, b.z, b.halfW, b.halfD, b.yaw), paved: false)
                if airport { let P = plot(b.x, b.z, b.halfW, b.halfD, b.yaw), y = level(P); airfield = y + 0.25 * cityMetre; strip = P; var a = arch(era: se, hash(i, 3, 9)); a.f.place(x: b.x, y: y, z: b.z, yaw: b.yaw); let field = CityAirfield(W: b.halfW * 80, D: b.halfD * 80); a.airport(field, dev); commit(a, at: P.c, grow: false); parkAt(field, b, y)
                    let (ax, az) = axes(P); for i in 0..<CityAirfield.stands { let q = P.c + az * ((field.gate(i) + 36) * cityMetre) + ax * (field.noseX * cityMetre); lamps.append(SIMD4(q.x, q.y, 1.6, 0)) } }
                continue
            }
            if b.transport == 1, l.stationBlock == i, se >= 9 {
                add(plot(b.x, b.z, b.halfW, b.halfD, b.yaw)); buildStation(b, modern: bucketNow >= 4)
                continue
            }
            if inWater(SIMD2(b.x, b.z), margin: 0) || (b.kind == .dwellings && onRailway(plot(b.x, b.z, b.halfW, b.halfD, b.yaw))) { continue }
            parcel(b, se: se, grow: grow, index: i, rng: &rng)
        }
        // The waterfront takes its places along the shore before houses fill the gaps.
        let rail = railway
        harbour = CityHarbour(layout: l, ground: ground, development: dev, population: pop, trade: input.trade) { [unowned self] p, m in
            if let r = rail, abs(simd_dot(p - r.origin, SIMD2(r.dir.y, -r.dir.x))) < 0.18 + m, abs(r.along(p)) < r.half { return true }
            return self.insidePlot(p, margin: m)
        }
        for (c, half, yaw) in harbour?.plots ?? [] { add(Plot(c: c, h: half, cs: cosf(yaw), sn: sinf(yaw)), paved: false) }
        holyPlaces(); greens(); venuePlaces(); waysides(); worksites()
        housing(); book.keep(Set(works.map(\.job.key)), standing); book.open(); doorsteps()
        streetFurniture(streetLevel: streetLevel, paved: paved, rng: &rng)

        waterfront(rng: &rng)
        farms(); grow(day: input.growDay)
        openAir()
        nature(rng: &rng)

        if Self.checks { afloat = floating() }
        for (_, vs) in cells {
            var ch = Chunk(center: .zero, radius: 0, start: vertices.count, count: vs.count)
            for v in vs { let p = SIMD3(v.pos.x, v.pos.y, v.pos.z); ch.low = simd_min(ch.low, p); ch.high = simd_max(ch.high, p) }
            ch.center = (ch.low + ch.high) * 0.5; ch.radius = simd_distance(ch.low, ch.high) * 0.5
            vertices += vs; chunks.append(ch)
        }
        cells = [:]
    }

    private func buildTerrain() {
        let g = ground, n = g.axis.count; terrain.reserveCapacity(n * n); terrainIndex.reserveCapacity(n * n * 6)
        let shore = input.layout.shore, off = shore.map { s in g.edge.isEmpty ? (0..<(n * n)).map { s.distance(SIMD2(g.axis[$0 % n], g.axis[$0 / n])) } : g.edge } ?? []
        for iz in 0..<n { for ix in 0..<n {
            let i = iz * n + ix, nn = g.normal(ix, iz); terrain.append(CityVertex(pos: SIMD4(g.axis[ix], g.h[i], g.axis[iz], 1), normal: SIMD4(nn, Float(Mat.ground)), color: SIMD4(1, 1, 1, 0), uv: shore == nil ? .zero : SIMD4(min(max(off[i] / cityMetre, -400), 400), 0, 0, 1)))
        } }
        let lv = shore?.level ?? -9
        for z in 0..<(n - 1) { for x in 0..<(n - 1) { let a = UInt32(z * n + x), b = a + 1, c = a + UInt32(n), d = c + 1
            if shore != nil, max(g.h[Int(a)], g.h[Int(b)], g.h[Int(c)], g.h[Int(d)]) < lv - 0.004 { continue }      // out of sight under water
            terrainIndex += [a, c, b, b, c, d] } }
        guard let s = shore else { return }
        // The water lies level and the land cuts its edge. Every point knows how far from the bank it is, and where along the river.
        var at = [UInt32](repeating: .max, count: n * n)
        func water(_ p: SIMD2<Float>, _ e: Float) -> CityVertex { let u = simd_dot(p, s.along); return CityVertex(pos: SIMD4(p.x, lv, p.y, 1), normal: SIMD4(0, 1, 0, Float(Mat.water)), color: SIMD4(0.05, 0.12, 0.16, 0), uv: SIMD4(e / cityMetre, u / cityMetre, (simd_dot(p, s.outward) - s.near(u)) / cityMetre, 1)) }
        func w(_ i: Int) -> UInt32 { if at[i] == .max { at[i] = UInt32(terrain.count); terrain.append(water(SIMD2(g.axis[i % n], g.axis[i / n]), off[i])) }; return at[i] }
        for z in 0..<(n - 1) { for x in 0..<(n - 1) { let a = z * n + x, b = a + 1, c = a + n, d = c + 1; if min(g.h[a], g.h[b], g.h[c], g.h[d]) > lv + 0.002 { continue }; terrainIndex += [w(a), w(c), w(b), w(b), w(c), w(d)] } }
        // Beyond the drawn land the water runs on to the horizon.
        for k in 0..<(n - 1) { for (i, j) in [(k + 1, k), (n * (n - 1) + k, n * (n - 1) + k + 1), (k * n, (k + 1) * n), ((k + 1) * n + n - 1, k * n + n - 1)] where g.h[i] < lv || g.h[j] < lv {
            let a = w(i), b = w(j), o = UInt32(terrain.count); for q in [a, b] { var v = terrain[Int(q)]; v.pos.x *= 6; v.pos.z *= 6; terrain.append(v) }; terrainIndex += [a, b, o, b, o + 1, o] } }
    }

    private var standing: Set<UInt64> = []
    /// The one great building a town has in hand: a temple, a hall or a landmark.
    private func nextHall() -> UInt64? {
        let l = input.layout; guard input.population >= 120 else { return nil }; let keys = l.blocks.enumerated().filter { [.civic, .temple, .landmark].contains($0.element.kind) && $0.offset != sacred.first && !inWater(SIMD2($0.element.x, $0.element.z), margin: 0) }.map { ($0.offset, hash($0.offset, 7, 1)) }
        if let k = keys.first(where: { book.job($0.1) != nil }) { return k.1 }; guard book.wantsHall(input.growDay), !keys.isEmpty else { return nil }; return keys[(book.version + Int(l.seed % 97)) % keys.count].1
    }
    private func arch(era: Int, _ seed: UInt64) -> CityArchitect {
        var a = CityArchitect(); a.trad = .of(input.layout.biome); a.era = era; a.rng = SplitMix64(seed: seed); let g = ground; a.soil = { g.height($0) }; return a
    }
    private func commit(_ a: CityArchitect, at p: SIMD2<Float>, grow: Bool) {
        if grow { growing = true }
        cells[cell(p) / 2, default: []] += a.f.out
        // Remember how tall the building on this plot is, for the camera.
        if let i = plotGrid[cell(p)]?.last(where: { plots[$0].c == p }) { var y: Float = 0; for v in a.f.out { y = max(y, v.pos.y) }; tops[i] = y }
    }
    private var tops: [Int: Float] = [:]
    private(set) var harbour: CityHarbour?
    private func waterfront(rng: inout SplitMix64) {
        guard let q = harbour else { return }
        for p in q.pieces { cells[cell(p.at) / 2, default: []] += p.mesh }
        for p in q.loose where !insidePlot(p.at, margin: 0.02) { cells[cell(p.at) / 2, default: []] += p.mesh }
        for (k, i) in q.props { props[k.rawValue].append(i) }
        lamps += q.lamps; spots += q.spots
        for p in q.reeds where !insidePlot(p, margin: 0.03) && roadDistance(p) > 0.05 { plant(.grass, p, 1.5 + 1.3 * rng.nextFloat(), &rng) }
    }
    /// How far a camera can back away from `t` along `d` before a building is in the way.
    func clearance(from t: SIMD3<Float>, along d: SIMD3<Float>, upTo far: Float) -> Float {
        var gap: Float = 0.012
        func inside(_ q: SIMD3<Float>) -> Bool { let p = SIMD2(q.x, q.z); for i in plotGrid[cell(p)] ?? [] { guard let y = tops[i], q.y < y + 0.01 else { continue }; let o = plots[i], (ax, az) = axes(o), v = p - o.c; if abs(simd_dot(v, ax)) < o.h.x + gap, abs(simd_dot(v, az)) < o.h.y + gap { return true } }; return false }
        // Someone close to a wall has the wall behind them all the same.
        if inside(t) { gap = 0.002; if inside(t) { return far } }; var s: Float = 0.004; while s < far { if inside(t + d * s) { return max(s - 0.006, 0.01) }; s += 0.008 }; return far
    }
    /// Whether a point on the ground is inside a building.
    /// How far a path runs over the plot it starts on, whose paving may lie higher than the ground about it.
    func terrace(_ path: [SIMD2<Float>]) -> Float {
        guard let a = path.first else { return 0 }; func on(_ i: Int, _ q: SIMD2<Float>) -> Bool { let o = plots[i], (ax, az) = axes(o), v = q - o.c; return abs(simd_dot(v, ax)) < o.h.x + 0.003 && abs(simd_dot(v, az)) < o.h.y + 0.003 }
        let mine = (plotGrid[cell(a)] ?? []).filter { on($0, a) }; if mine.isEmpty { return 0 }; var d: Float = 0; for k in 1..<max(1, path.count) { let v = path[k] - path[k - 1], L = simd_length(v); var s: Float = 0; while s < L { if !mine.contains(where: { on($0, path[k - 1] + v * (s / L)) }) { return d + s }; s += 0.01 }; d += L }; return d
    }
    func indoors(_ q: SIMD2<Float>) -> Bool { for i in plotGrid[cell(q)] ?? [] where tops[i] != nil { let o = plots[i], (ax, az) = axes(o), v = q - o.c; if abs(simd_dot(v, ax)) < o.h.x - 0.01, abs(simd_dot(v, az)) < o.h.y - 0.01 { return true } }; return false }
    /// Whether a point is in a building or a working yard, where nobody walks through.
    func solid(_ q: SIMD2<Float>) -> Bool { for i in plotGrid[cell(q)] ?? [] where tops[i] != nil || yards.contains(i) { let o = plots[i], (ax, az) = axes(o), v = q - o.c; if abs(simd_dot(v, ax)) < o.h.x + 0.004, abs(simd_dot(v, az)) < o.h.y + 0.004 { return true } }; return false }
    private var yards: Set<Int> = []
    /// What is being built at the moment.
    private(set) var works: [CityWorks.Site] = []
    private lazy var book = CityWorks.book(input.layout.seed)
    private var hall: UInt64?
    /// Fences off a building that is going up on `p`, where houses or halls would have been finished.
    private func raise(_ job: CityWorks.Job, _ a: CityArchitect, on p: Plot, yaw: Float, kind: CityWorks.Kind, what: String) {
        let era = min(13, max(input.layout.foundingEra, Int(input.development)))      // old styles, but the tools of the day
        var X: Float = 1, Z: Float = 1, top: Float = 0; for v in a.f.out where v.pos.y > 0.5 * cityMetre { X = max(X, abs(v.pos.x) / cityMetre); Z = max(Z, abs(v.pos.z) / cityMetre); top = max(top, v.pos.y) }
        let (ax, az) = axes(p), W = p.h.x / cityMetre, D = p.h.y / cityMetre, y = level(p); X = min(X, W); Z = min(Z, D); let big = max(W, D) > 15
        /// Free ground beyond the walls, up to the road or the next house.
        func clear(_ dir: SIMD2<Float>, _ from: Float, _ most: Float) -> Float { var g: Float = 0.3; while g < most { let q = p.c + dir * (from + g + 0.25) * cityMetre; if roadDistance(q) < 0.004 || (from + g > (simd_dot(dir, az) > 0.5 ? D : W) + 0.1 && insidePlot(q, margin: 0)) || inWater(q, margin: 0) { break }; g += 0.25 }; return g }
        let front = clear(az, Z, kind == .pyramid ? 18 : big ? 9 : 5.5), side = min(clear(ax, X, 3), clear(-ax, X, 3)); let s = CityWorks.Site(id: works.count, job: job, mesh: a.f.out, pos: p.c, y: y, yaw: yaw, w: X * 2, d: Z * 2, era: era, kind: kind, front: front, side: side, what: what, ground: ground); works.append(s)
        if let i = plotGrid[cell(p.c)]?.last(where: { plots[$0].c == p.c }) { yards.insert(i) }; if kind != .stones { add(Plot(c: p.c, h: SIMD2(X, Z) * cityMetre, cs: p.cs, sn: p.sn), paved: false); tops[plots.count - 1] = y + top }; let deep = min(front, 6) * 0.5 * cityMetre, c = p.c + az * (Z * cityMetre + deep); add(Plot(c: c, h: SIMD2(X * cityMetre, deep), cs: p.cs, sn: p.sn), paved: false); yards.insert(plots.count - 1)
    }
    /// Lowest ground under a plot, so walls always reach the soil.
    private func level(_ p: Plot) -> Float {
        let (ax, az) = axes(p); var h = ground.height(p.c)
        for (u, v) in [(Float(1), Float(1)), (-1, 1), (1, -1), (-1, -1), (0, 1)] { h = max(h, ground.height(p.c + ax * p.h.x * u + az * p.h.y * v)) }
        return h
    }
    private func hash(_ a: Int, _ b: Int, _ c: Int) -> UInt64 { var r = SplitMix64(seed: input.layout.seed ^ UInt64(bitPattern: Int64(a &* 73_856_093 ^ b &* 19_349_663 ^ c &* 83_492_791))); return r.next() }

    /// Floors allowed at a distance from the centre: a skyline that rises towards downtown.
    private func floors(_ p: SIMD2<Float>, bucket b: Int, roll: Float) -> Int {
        let c = max(0, 1 - simd_length(p) / max(input.layout.radius * 0.95, 0.5)), pop = input.population, big = Float(min(1, max(0, (log10(max(pop, 1)) - 3.9) / 2.1)))
        if pop < 500 { return roll > 0.75 && b > 0 ? 2 : 1 }
        if pop < 3000 { return b == 0 ? 1 : 2 + (roll > 0.6 && b > 1 ? 1 : 0) }
        switch b {
        case 0: return roll > 0.6 ? 2 : 1
        case 1: return 2 + Int(roll * 1.4 + c * 1.1)
        case 2: return 3 + Int(roll * 1.5 + c * 1.6)
        case 3: return 3 + Int(roll * 1.6 + c * 2.4)
        case 4: return 4 + Int(c * c * (8 + 26 * big) * (0.4 + roll * 0.9) + roll * 2)
        default: return 4 + Int(c * c * (12 + 38 * big) * (0.35 + roll) + roll * 3)
        }
    }

    /// The kinds of home, and how many people live in one.
    private enum Home: Int { case hut, roundHut, farmhouse, medieval, villa, townhouse, factory, apartment, tower }
    /// Homes built so far, and the people they hold.
    private(set) var homes = 0, beds = 0
    /// Household sizes: up to ten people under the roof of a hut or small farmhouse; in towns by floor space, from nine square metres a head
    /// in the Middle Ages to twenty-two today; about seven to a detached house of 1500–1950 and five since. A shop takes the ground floor.
    private static func people(_ h: Home, w: Float, d: Float, floors n: Int, shop: Bool, bucket b: Int) -> Int {
        let floor = w * d * 0.75, up = Float(max(1, n - (shop ? 1 : 0)))
        switch h {
        case .hut, .roundHut: return 10
        case .farmhouse: return 10 * n
        case .medieval: return max(8, Int(floor * up / 9))
        case .villa: return b >= 4 ? 5 : 7
        case .townhouse: return max(b >= 4 ? 5 : 8, Int(floor * up / (b <= 2 ? 10 : b == 3 ? 8 : 22)))
        case .factory: return 0
        case .apartment: return Int(floor * up / 22)
        case .tower: return Int(floor * 0.72 * Float(n) / 22)
        }
    }
    /// What goes up on a w × d metre plot. Draws the same lots whatever the height, so a building keeps its face as it grows.
    private func choose(_ a: inout CityArchitect, w: Float, d: Float, floors n: Int, bucket b: Int, center c: Float) -> (home: Home, shop: Bool, floors: Int) {
        let shop = input.population > 2500 && a.chance(0.25 + c * 0.7), small = input.population < 3000
        switch b {
        case 0 where a.era == 0: return (.hut, false, 1)
        case 0: return a.era <= 1 && w < 9.5 && a.trad != .arid && n == 1 && a.chance(0.7) ? (.roundHut, false, 1) : (.farmhouse, false, n)
        case 1: return (.medieval, shop, n)
        case 2: return input.population < 1500 && w > 8 ? (.villa, false, n) : (.townhouse, shop, n)
        case 3: return w > 19 && a.chance(0.55) ? (.factory, false, n) : (.townhouse, shop, n)
        default: if small { return w > 8 && a.chance(0.7) ? (.villa, false, n) : (.townhouse, shop, n) }; return n >= 10 && w > 17 ? (.tower, false, n) : (.apartment, shop, min(n, 9))
        }
    }
    @discardableResult private func building(_ a: inout CityArchitect, w: Float, d: Float, floors n: Int, bucket b: Int, center c: Float, site: Bool = false) -> Home {
        let q = choose(&a, w: w, d: d, floors: n, bucket: b, center: c), live = Self.people(q.home, w: w, d: d, floors: q.floors, shop: q.shop, bucket: b); if live > 0 { homes += 1; beds += live }
        switch q.home {
        case .hut: a.stoneAgeHome(w, d, fine: site || input.population < 1500 && homes <= 45, yard: !site)
        case .roundHut: a.roundHut(min(w, d) * 0.36)
        case .farmhouse: a.farmhouse(w, min(d, 8), floors: q.floors)
        case .medieval: a.medieval(w, d, floors: q.floors, shop: q.shop)
        case .villa: a.villa(min(w, 12), min(d, 10))
        case .townhouse: a.townhouse(w, d, floors: q.floors, shop: q.shop)
        case .factory: a.factory(w, d)
        case .apartment: a.apartment(w, d, floors: q.floors, shop: q.shop)
        case .tower: a.tower(w, d, floors: q.floors)
        }
        return q.home
    }

    private func parcel(_ b: CityBlock, se: Int, grow: Bool, index: Int, rng: inout SplitMix64) {
        let bk = CitySceneBuilder.bucket(for: se), W = b.halfW * 80, D = b.halfD * 80, P = plot(b.x, b.z, b.halfW, b.halfD, b.yaw), p = SIMD2(b.x, b.z), c = max(0, 1 - simd_length(p) / input.layout.radius)
        let h0 = hash(index, 7, 1), roll = Float(h0 % 1000) / 1000, big = input.population >= 3000
        func one(_ body: (inout CityArchitect) -> Void) {
            if h0 == hall {
                var a = arch(era: se, h0); a.soil = nil; a.f.place(x: 0, y: 0, z: 0, yaw: 0); body(&a); let old = b.kind != .civic && (se <= 1 || se <= 3 && b.kind == .temple || bk == 0), dry = a.trad == .arid || a.trad == .tropical, kind: CityWorks.Kind = old && se <= 1 ? .stones : old && dry ? .pyramid : b.kind == .civic && se == 0 ? .hut : bk >= 4 && big && b.kind == .landmark ? .frame : .house
                let what = b.kind == .temple ? "the \(faithful[0].place(era: se))" : kind == .stones ? "the stone circle" : b.kind == .civic ? "the town hall" : b.kind == .landmark ? (kind == .pyramid ? "the great pyramid" : bk == 1 ? "the keep" : bk >= 4 && big ? "the tower" : bk >= 3 ? "the clock tower" : "the great hall") : old ? "the temple" : a.trad == .arid || a.trad == .savanna ? "the mosque" : a.trad == .tropical ? "the pagoda" : "the church"
                let job = book.job(h0) ?? book.begin(h0, day: input.growDay, length: kind == .hut ? 60 : se < 9 ? 1500 : 800, hall: true); raise(job, a, on: P, yaw: b.yaw, kind: kind, what: what); return
            }
            var a = arch(era: se, h0); a.f.place(x: b.x, y: level(P), z: b.z, yaw: b.yaw, growing: grow); body(&a); commit(a, at: p, grow: grow) }
        func local(_ x: Float, _ z: Float) -> SIMD2<Float> { SIMD2(b.x + (x * P.cs + z * P.sn) * cityMetre, b.z + (-x * P.sn + z * P.cs) * cityMetre) }
        if [.civic, .temple, .landmark].contains(b.kind) { plan.halls.append((local(0, D * 0.5 + 0.8), b.yaw)) }; if b.kind == .park { plan.parks.append((p, min(b.halfW, b.halfD), b.yaw)) }
        func spot(_ x: Float, _ z: Float, _ y: Float, _ k: Int) { spots.append(Spot(pos: local(x, z), yaw: b.yaw + y, kind: k)) }
        switch b.kind {
        case .park, .plaza:
            add(P, paved: b.kind == .plaza)
            let green = b.kind == .park
            if big || bk > 0 { var a = arch(era: se, h0); a.f.place(x: b.x, y: level(P), z: b.z, yaw: b.yaw)
                if se >= 3 { a.fountain(green ? 2.6 : min(4.2, W * 0.16)) } else { a.well() }; commit(a, at: p, grow: false) }
            var r = SplitMix64(seed: h0); func q(_ a: Float, _ b: Float) -> Float { a + (b - a) * r.nextFloat() }
            for k in 0..<(green ? 26 : 6) {
                let a = green ? q(0, 6.28) : Float(k) / 6 * 6.28, R = green ? q(0.34, 0.98) : 0.86; tree(local(cosf(a) * R * W * 0.48, sinf(a) * R * D * 0.48), street: !green, q(0.75, 1.15), &r)
            }
            if green { for _ in 0..<240 { plant(.grass, local(q(-W, W) * 0.5, q(-D, D) * 0.5), q(0.7, 1.3), &r) }; for _ in 0..<14 { plant(.bush, local(q(-W, W) * 0.48, q(-D, D) * 0.48), q(0.7, 1.4), &r) } }
            for k in 0..<4 { let a = Float(k) * .pi / 2 + 0.78, R = min(W, D) * 0.30, lp = local(sinf(a) * R, cosf(a) * R); if se >= 5, R > 3 || k == 0 { prop(.bench, lp, b.yaw + a + .pi); if k % 2 == 0 || big { spots.append(Spot(pos: lp, yaw: b.yaw + a + .pi, kind: 2)) } } }
            for k in 0..<5 { let a = Float(k) * 1.26, R = min(W, D) * q(0.36, 0.44); spot(sinf(a) * R, cosf(a) * R, a + .pi, 0); if k < 3 { spot(sinf(a) * R + cosf(a) * 0.9, cosf(a) * R - sinf(a) * 0.9, a - .pi / 2, 1); spot(sinf(a) * R - cosf(a) * 0.1, cosf(a) * R + sinf(a) * 0.1, a + .pi / 2, 1) } }
        case .market where !input.layout.markets: add(P, paved: false)      // open grass, kept free for the market to come
        case .market where bk <= 2 || !big:
            add(P); var r = SplitMix64(seed: h0); let cols = [rgb(0.42, 0.06, 0.04), rgb(0.10, 0.20, 0.10), rgb(0.08, 0.14, 0.26), rgb(0.50, 0.34, 0.08), rgb(0.30, 0.10, 0.20)]
            let rows = max(1, Int(D / 7)), n = max(2, Int(W / 4.2))
            for i in 0..<rows { for k in 0..<n where r.nextFloat() < 0.88 {
                let x = -W / 2 + W * (Float(k) + 0.5) / Float(n), z = -D / 2 + D * (Float(i) + 0.5) / Float(rows), f: Float = i % 2 == 0 ? 0 : .pi
                prop(se >= 4 ? .stall : .stallOld, local(x, z), b.yaw + f, color: se >= 4 ? cols[Int(r.next() % 5)] : [rgb(0.30, 0.21, 0.13), rgb(0.40, 0.32, 0.21), rgb(0.22, 0.15, 0.09)][Int(r.next() % 3)]); if r.nextFloat() < 0.6 { prop(se == 0 ? .basket : r.nextFloat() < 0.5 ? .crate : .barrel, local(x + 1.9, z - cosf(f) * 0.9), b.yaw + r.nextFloat()) }
                plan.posts.append(.init(pos: local(x, z - cosf(f) * 1.7), yaw: b.yaw + f, trade: .trader, act: CityAct(clip: "Talk", doing: "selling at the stall"))); plan.stalls.append((local(x - 0.5, z + cosf(f) * 2.3), b.yaw + f + .pi)); if r.nextFloat() < 0.8 { spot(x + 0.4, z + cosf(f) * 1.9, f + .pi, 1) }; if r.nextFloat() < 0.5 { spot(x - 0.7, z + cosf(f) * 2.0, f + .pi + 0.3, 0) }
            } }
        case .civic: add(P); one { a in if se == 0 { a.stoneAgeHome(W * 0.8, D * 0.8, grand: true, fine: !big) } else if bk == 0 { a.farmhouse(W * 0.75, D * 0.6, floors: big ? 2 : 1) } else if bk >= 5, a.chance(0.4) { a.apartment(W * 0.9, D * 0.8, floors: 5, shop: false) } else if input.population < 500 { a.villa(min(W, 14), min(D, 10)) } else { a.classical(min(W, 26), min(D, 26), dome: c > 0.5) } }
        case .temple:
            // Each faith has one of these places; what is left over belongs to the oldest, in the style of an earlier age.
            add(P); let n = sacred.firstIndex(of: index) ?? 0; if n < faithful.count { sanctuary(faithful[n], P, yaw: b.yaw, W, D, era: n == 0 && big && se >= 9 && h0 % 3 != 0 ? max(4 + Int(h0 % 4), input.layout.foundingEra) : se, key: h0, grow: grow) }
            else if h0 == hall { one { a in _ = a.sanctuary(faithful[0].form, faithful[0].house, W, D) } } else { sanctuary(faithful[0], P, yaw: b.yaw, W, D, era: max(min(input.layout.foundingEra, se), se - 3 - Int(h0 % 3)), key: h0, grow: grow, old: true) }
        case .landmark: add(P); one { a in
            switch bk { case 0: if se <= 1 { a.stoneCircle(min(W, D) * 0.4) } else if a.trad == .arid || a.trad == .tropical { a.stepPyramid(min(W, D) * 0.95) } else { a.classical(W * 0.9, D * 0.95, dome: false) }
            case 1: a.keep(W, D); case 2: a.classical(W * 0.95, D * 0.95, dome: true); case 3: a.clockTower(min(W, D)); default: if big { a.tower(W * 0.9, D * 0.9, floors: floors(p, bucket: bk, roll: 0.8) + 4, spire: true) } else { a.clockTower(min(W, D)) } } }
        default:
            if big, bk >= 3 { add(P); one { a in building(&a, w: W * 0.94, d: D * 0.92, floors: floors(p, bucket: bk, roll: roll), bucket: bk, center: c) }; plan.doors.append((local(0, D * 0.5 + 0.5), b.yaw)); return }
            // Smaller houses share the parcel, with yards between them.
            let cols = big ? max(1, Int(W / (bk >= 2 ? 10 : 8))) : max(1, Int(W / 13)), rows = big ? 2 : max(1, Int(D / 13)), cw = W / Float(cols), cd = D / Float(rows)
            for i in 0..<cols { for j in 0..<rows {
                var a = arch(era: se, hash(index, i, j + 10)); if !big, a.chance(0.18) { continue }
                let w = big ? cw * 0.99 : min(cw * 0.72, a.r(6.5, 9.5)), d = min(cd * (big ? 0.86 : 0.66), a.r(7, 11)), q = local(-W / 2 + (Float(i) + 0.5) * cw + (big ? 0 : a.r(-1, 1)), -D / 2 + (Float(j) + 0.5) * cd), yaw = b.yaw + (j == 0 && rows > 1 ? .pi : 0) + (big ? 0 : a.r(-0.22, 0.22))
                let pl = plot(q.x, q.y, w / 2 * cityMetre, d / 2 * cityMetre, yaw); add(pl); a.f.place(x: q.x, y: level(pl), z: q.y, yaw: yaw, growing: grow)
                building(&a, w: w, d: d, floors: floors(q, bucket: bk, roll: a.r()), bucket: bk, center: c); commit(a, at: q, grow: grow); plan.doors.append((door(pl), yaw))
                if !big { var r = SplitMix64(seed: h0 &+ UInt64(i * 7 + j)); let e = local(-W / 2 + (Float(i) + 0.95) * cw, -D / 2 + (Float(j) + 0.2) * cd); if r.nextFloat() < 0.6, roadDistance(e) > 0.05 { tree(e, street: false, 0.6 + 0.3 * r.nextFloat(), &r) }; spot(-W / 2 + (Float(i) + 0.5) * cw, -D / 2 + (Float(j) + 0.98) * cd, 0, r.nextFloat() < 0.5 ? 0 : 1)
                    if r.nextFloat() < 0.5 { prop(se == 0 ? (r.nextFloat() < 0.5 ? .firewood : .basket) : [.barrel, .crate, .cart][Int(r.next() % (se >= 3 && se < 10 ? 3 : 2))], local(-W / 2 + (Float(i) + 0.12) * cw, -D / 2 + (Float(j) + 0.85) * cd), r.nextFloat() * 6) } }
            } }
        }
    }

    private struct Lot { var plot: Plot, yaw: Float, w: Float, d: Float, floors: Int, bucket: Int, era: Int, center: Float, key: UInt64, grow: Bool, front = false }
    /// Homes until everyone who lives here has a bed: street fronts first, then the yards and lanes behind them, from the centre outwards.
    /// Where the land runs out, storeys are added. The order never changes, so a growing town adds houses at its edge.
    private func housing() {
        let l = input.layout, dev = input.development, pop = input.population, big = pop >= 3000, village = pop < 500; guard pop >= 1 else { return }
        let need = Int(pop.rounded(.up)); struct Slot { var s: Int, side: Float, row: Int, pass: Int, k: Int, mid: Float, w: Float, d: Float, gap: Float, score: Float, bucket: Int, era: Int, grow: Bool, key: UInt64, set: Float }
        var lots: [Lot] = [], held = beds
        func natural(_ q: Lot, _ n: Int) -> Int { var a = arch(era: q.era, q.key); _ = a.r(); let h = choose(&a, w: q.w, d: q.d, floors: n, bucket: q.bucket, center: q.center); return Self.people(h.home, w: q.w, d: q.d, floors: h.floors, shop: h.shop, bucket: q.bucket) }
        // The next homes in the row are going up already, beyond what today's people need; in a town some old ones are pulled down and built anew.
        let want = CityWorks.want(pop), fresh = pop < 3000 ? want : want / 2, most0 = 2 + need / 120; var sites: Set<UInt64> = [], spare = book.keys, extras = 0
        for pass in 0..<4 where held < need || (pass == 0 || !spare.isEmpty || sites.count < fresh) {
            var slots: [Slot] = []
            for (si, s) in l.streets.enumerated() where s.length > 0.2 { let h = s.width * roadScale * 0.5; for side in [Float(1), -1] { for row in 0..<(big ? 2 : 4) {
                var t: Float = 0.05 + 0.11 * Float(pass), k = 0
                while t < s.length - 0.05 {
                    k += 1; let key = hash(si * 8 + pass, k * 8 + row, side > 0 ? 1 : 2); var r = SplitMix64(seed: key); let (q0, _) = s.sample(t / s.length), c = max(0, 1 - simd_length(q0) / l.radius), variant = r.nextFloat()
                    func era(_ d: Double) -> Int { min(TechTree.eras.count - 1, max(l.foundingEra, Int(floor(d + 0.25 - 0.75 * Double(variant))))) }
                    // Old fabric survives into later ages, less so downtown.
                    let keepOld = r.nextFloat(), older = Int(r.next() % 3)
                    func styled(_ d: Double) -> Int { let e = era(d); if e >= 10, keepOld < 0.52 - c * 0.42 { return max(min(6 + older, e), l.foundingEra) }; if e >= 6, e < 10, keepOld < 0.22 { return max(4, l.foundingEra) }; return e }
                    let se = styled(dev), b = CitySceneBuilder.bucket(for: se), grow = input.previousDevelopment.map { CitySceneBuilder.bucket(for: styled($0)) != b } ?? false; var w: Float, d: Float
                    switch b { case 0: w = 7 + r.nextFloat() * 3; d = 8; case 1: w = 6 + r.nextFloat() * 4; d = 9 + r.nextFloat() * 3; case 2: w = 7.5 + r.nextFloat() * 6; d = 11 + r.nextFloat() * 3; case 3: w = 9 + r.nextFloat() * 14; d = 13 + r.nextFloat() * 4
                    default: w = 15 + r.nextFloat() * (10 + 10 * c); d = 15 + r.nextFloat() * 7 }
                    if b >= 4, pop > 80_000 { w = max(w, 17.5) }      // wide enough for a tower
                    if !big { w = min(w, 11); d = min(d, 10) }
                    let tight: Float = pass > 1 ? 0.4 : 1, gap: Float = (b == 0 || !big ? 3 + r.nextFloat() * (village ? 7 : 4) : b >= 4 ? 1.5 + r.nextFloat() * 4 : 0.04) * tight, deep: Float = big ? (b >= 4 ? 21 : b == 3 ? 17 : 13.5) : 11
                    let set = h + sidewalk + (big ? 0.012 : (1 + (b == 0 ? 2.2 : 0.8) * r.nextFloat()) * cityMetre) + Float(row) * (deep + (big ? 5 : 3.2)) * cityMetre
                    if t + w * cityMetre > s.length - 0.03 { break }
                    slots.append(Slot(s: si, side: side, row: row, pass: pass, k: k, mid: t + w * 0.5 * cityMetre, w: w, d: d, gap: gap, score: simd_length(q0) + Float(row) * (big ? 0.55 : 0.16) + r.nextFloat() * (village ? 0.45 : 0.25), bucket: b, era: se, grow: grow, key: key, set: set)); t += (w + gap) * cityMetre
                } } } }
            slots.sort { $0.score < $1.score }
            for q in slots { spare.remove(q.key); if held >= need { guard sites.count < fresh || book.done(q.key) || book.job(q.key) != nil else { if sites.count >= fresh, spare.isEmpty { break }; continue } }; let s = l.streets[q.s], full = held >= need
                for shrink in [Float(1), 0.72, 0.5] {
                    let w = max(5.5, q.w * (shrink == 1 ? 1 : shrink + 0.1)), d = max(6.5, q.d * shrink), (p, tan) = s.sample(q.mid / s.length), n = SIMD2(-tan.y, tan.x) * q.side, at = p + n * (q.set + d * 0.5 * cityMetre)
                    if simd_length(at) > l.radius * 1.04 || inWater(at, margin: 0.22) || l.waterKind > 0 && simd_dot(at, ground.outward) > l.shoreDistance - 0.10 { break }
                    var v = SplitMix64(seed: q.key ^ 0x5941_57); let yaw = atan2f(-n.x, -n.y) + (big ? 0 : (v.nextFloat() - 0.5) * (q.bucket == 0 ? 0.6 : 0.2)), P = plot(at.x, at.y, w * 0.5 * cityMetre, d * 0.5 * cityMetre, yaw), (ax, az) = axes(P)
                    // Yards keep a way through between neighbours.
                    if !free(big && q.row == 0 ? P : plot(at.x, at.y, P.h.x + 0.018, P.h.y + 0.018, yaw)) { continue }
                    var ok = true; for (u, v) in [(Float(-1), Float(1)), (0, 1), (1, 1), (-1, -1), (0, -1), (1, -1), (1, 0), (-1, 0)] where roadDistance(at + ax * P.h.x * u + az * P.h.y * v) < sidewalk * 0.72 { ok = false; break }; if !ok { continue }
                    add(P); let c = max(0, 1 - simd_length(at) / l.radius); var a = arch(era: q.era, q.key); let lot = Lot(plot: P, yaw: yaw, w: w, d: d, floors: floors(at, bucket: q.bucket, roll: a.r()), bucket: q.bucket, era: q.era, center: c, key: q.key, grow: q.grow, front: q.row == 0)
                    lots.append(lot); if book.job(q.key) != nil || full && (!book.done(q.key) || extras >= most0 && sites.count < fresh) { sites.insert(q.key) } else if full { extras += 1 } else { held += natural(lot, lot.floors) }; break
                }
            }
        }
        // Not enough land: build higher, most of all towards the centre, as far as each age knew how.
        if held < need, big, !lots.isEmpty {
            let most = [3, 5, 7, 10, 34, 42]; func raised(_ q: Lot, _ f: Float) -> Int { max(q.floors, min(most[q.bucket], Int(Float(q.floors) * (1 + (f - 1) * (0.55 + 0.6 * q.center)) + 0.5))) }
            var lo: Float = 1, hi: Float = 16; for _ in 0..<9 { let m = (lo + hi) / 2, sum = beds + lots.reduce(0) { $0 + natural($1, raised($1, m)) }; if sum < need { lo = m } else { hi = m } }; for i in lots.indices { lots[i].floors = raised(lots[i], hi) }
        }
        if sites.count < want, pop >= 400 { for q in lots.filter({ !sites.contains($0.key) && !book.done($0.key) && $0.front && $0.center < 0.9 }).sorted(by: { $0.key &* 0x9E37_79B9_7F4A_7C15 < $1.key &* 0x9E37_79B9_7F4A_7C15 }).prefix(want - sites.count) { sites.insert(q.key) } }
        standing = Set(lots.map(\.key))
        for (i, q) in lots.enumerated() {
            if sites.contains(q.key) {      // not a house yet
                var a = arch(era: q.era, q.key); a.soil = nil; a.f.place(x: 0, y: 0, z: 0, yaw: 0); _ = a.r(); let was = (homes, beds), h = building(&a, w: q.w, d: q.d, floors: q.floors, bucket: q.bucket, center: q.center, site: true); (homes, beds) = was
                let tall = h == .tower || (h == .apartment && q.era >= 9 && q.floors > 3), kind: CityWorks.Kind = h == .hut || h == .roundHut ? .hut : tall ? .frame : .house, name = ["a hut", "a roundhouse", "a farmhouse", "a town house", "a house", "a house", "a factory", "a block of flats", "a tower"][h.rawValue]
                let job = book.job(q.key) ?? book.begin(q.key, day: input.growDay, length: kind == .hut ? 24 : kind == .frame ? 420 + Double(q.floors) * 14 : 130 + Double(q.key % 90), hall: false); raise(job, a, on: q.plot, yaw: q.yaw, kind: kind, what: name); continue
            }
            var a = arch(era: q.era, q.key); a.f.place(x: q.plot.c.x, y: level(q.plot), z: q.plot.c.y, yaw: q.yaw, growing: q.grow); _ = a.r(); a.plain = i > 500
            building(&a, w: q.w, d: q.d, floors: q.floors, bucket: q.bucket, center: q.center); commit(a, at: q.plot.c, grow: q.grow); plan.doors.append((door(q.plot), q.yaw))
            if village, i % 3 == 0 { let (ax, az) = axes(q.plot), p = q.plot.c + az * (q.plot.h.y + 0.035) + ax * 0.03; if !insidePlot(p) { spots.append(Spot(pos: p, yaw: q.yaw, kind: 0)) } }
        }
    }

    // MARK: Worship and play

    private var sacred: [Int] = [], faithful: [CityWorship] = []
    /// What people of this land would believe, for towns shown without a history.
    private func usualFaith() -> CityWorship {
        let l = input.layout, e = min(13, max(l.foundingEra, Int(input.development))); var r = SplitMix64(seed: l.seed ^ 0xFA17); let f = FaithHistory.first(era: e, biome: l.biome, city: "", day: 0, &r); return CityWorship(faith: UUID(), name: f.name, form: f.form, house: f.worship, teachings: f.teachings, share: 1, begun: -1e6)
    }
    /// Builds the house of a faith on a plot, or sets out the building site while it is going up.
    private func sanctuary(_ g: CityWorship, _ P: Plot, yaw: Float, _ W: Float, _ D: Float, era e: Int, key: UInt64, grow: Bool, old: Bool = false) {
        var a = arch(era: e, key); let length: Double = W < 15 ? (e == 0 ? 40 : 200) : e == 0 ? 80 : 420
        if !old, input.growDay - g.begun < length, input.growDay >= g.begun - 2 {
            a.soil = nil; a.f.place(x: 0, y: 0, z: 0, yaw: 0); _ = a.sanctuary(g.form, g.house, W, D); let k = hash(Int(truncatingIfNeeded: g.faith.uuidString.utf8.reduce(UInt64(5381)) { $0 &* 33 ^ UInt64($1) }), 3, 77)
            let kind: CityWorks.Kind = e == 0 && g.form == .one ? .hut : e <= 2 && g.form == .spirits || e == 0 ? .stones : g.form == .gods && (e <= 2 && (a.trad == .arid || a.trad == .savanna) || e <= 3 && a.trad == .tropical) ? .pyramid : .house
            raise(book.job(k) ?? book.begin(k, day: input.growDay, length: length, hall: true, from: g.begun), a, on: P, yaw: yaw, kind: kind, what: "the \(g.place(era: e))"); return
        }
        a.f.place(x: P.c.x, y: level(P), z: P.c.y, yaw: yaw, growing: grow); let s = a.sanctuary(g.form, g.house, W, D); commit(a, at: P.c, grow: grow); stand(s.gods, at: P.c, yaw: yaw, level: e == 0 ? nil : level(P))
        // People may walk over the forecourt; only the house itself is in the way.
        if let i = plotGrid[cell(P.c)]?.last(where: { plots[$0].c == P.c }), let y = tops[i] { tops[i] = nil; let back = -D / 2, front = s.court.y - 1.3; if g.form != .spirits, front - back > 1 { let (_, az) = axes(P), c = P.c + az * ((back + front) / 2 * cityMetre); add(Plot(c: c, h: SIMD2(W / 2 * 0.9, (front - back) / 2) * cityMetre, cs: P.cs, sn: P.sn), paved: false); tops[plots.count - 1] = y } }
        let q = CityWorkplan.Shrine(worship: g, pos: P.c, yaw: yaw, shape: s, name: g.place(era: e), y: level(P)); if !old { plan.shrines.append(q) }; plan.halls.append((q.at(s.door.x, s.door.y + 0.6), yaw))
        var r = SplitMix64(seed: key ^ 0x7EE); for t in s.trees { tree(q.at(t.x, t.y), street: false, t.z * 1.15, &r) }; for f in s.fires { let p = q.at(f.x, f.z); lamps.append(SIMD4(p.x, p.y, 0.5, 0)) }
    }
    /// Sets up images of gods, in metres of their own plot.
    private func stand(_ gods: [CityShrine.God], at p: SIMD2<Float>, yaw: Float, level: Float?) {
        let c = cosf(yaw), s = sinf(yaw); for g in gods { let q = p + SIMD2(g.pos.x * c + g.pos.z * s, -g.pos.x * s + g.pos.z * c) * cityMetre, y = (level ?? ground.height(q)) + g.pos.y * cityMetre, a = yaw + g.yaw; props[g.kind.prop.rawValue].append(CityPropInstance(posScale: SIMD4(q.x, y, q.y, g.high / 0.92 * cityMetre), rot: SIMD4(cosf(a), sinf(a), 0, 1), color: g.finish.color)) }
    }
    /// How much of the town brings offerings to images of gods.
    private var idolatry: Float { faithful.reduce(0) { $0 + ($1.form == .idols ? Float($1.share) : $1.form == .gods ? 0.75 * Float($1.share) : 0) } }
    /// Where idols are worshipped they stand all over town: under canopies by the road, round old trees, and one that is seen from afar.
    private func waysides() {
        let pop = input.population, e = min(13, max(input.layout.foundingEra, Int(input.development))), zeal = idolatry; guard pop >= 12, zeal > 0.08, input.layout.biome != .seaIce else { return }; var r = SplitMix64(seed: hash(83, 11, 5)), placed = plan.shrines.map(\.pos)
        let most: Float = pop < 150 ? 3 : pop < 500 ? 5 : pop < 3000 ? 9 : pop < 40_000 ? 15 : 20, n = max(1, Int((most * min(1, zeal * 1.25)).rounded())), leafy = ![Biome.iceCap, .tundra].contains(input.layout.biome)
        for k in 0..<n {
            let size = k == 0 && pop >= 2500 ? 2 : k % 3 == 1 && leafy ? 1 : 0, half: SIMD2<Float> = size == 2 ? SIMD2(5.9, 5.6) : size == 1 ? SIMD2(2.3, 2.8) : SIMD2(1.45, 1.45); guard let (p, yaw) = freePlot(half, target: size == 2 ? 0.25 : 0.12 + 0.85 * Float(k) / Float(n), slope: size == 2 ? 2.2 : 1.1, &r, apart: placed) else { continue }
            placed.append(p); plan.waysides.append((p, yaw)); let P = plot(p.x, p.y, half.x * cityMetre, half.y * cityMetre, yaw); add(P, paved: false); var a = arch(era: e, hash(k, 97, 6)); let y = level(P); a.f.place(x: p.x, y: y, z: p.y, yaw: yaw); let land = a.soil; if e == 0 { a.soil = nil }; let s = a.wayside(size); if e == 0 { a.soil = land; a.drape() }; cells[cell(p) / 2, default: []] += a.f.out; stand(s.gods, at: p, yaw: yaw, level: e == 0 ? nil : y)
            let c = cosf(yaw), sn = sinf(yaw); func at(_ x: Float, _ z: Float) -> SIMD2<Float> { p + SIMD2(x * c + z * sn, -x * sn + z * c) * cityMetre }
            for t in s.trees { tree(at(t.x, t.y), street: false, t.z, &r) }; for f in s.fires { let q = at(f.x, f.z); lamps.append(SIMD4(q.x, q.y, 0.35, 0)) }
            // Two or three people who have stopped to pray.
            let who = s.gods.first { $0.kind != .bull }?.kind.title ?? "the gods"; for j in 0..<(size == 2 ? 5 : 2) { let x = (Float(j) - (size == 2 ? 2 : 0.5)) * 0.95, q = at(x, s.door.y + 0.25 + 0.3 * r.nextFloat()); if inWater(q, margin: 0) { continue }; spots.append(Spot(pos: q, yaw: yaw + .pi + 0.12 * x, kind: 3 + Int(r.next() % 3), note: ["praying to ", "kneeling before ", "bringing an offering to "][Int(r.next() % 3)] + who)) }
        }
    }
    /// Household gods beside the doors of those who keep them.
    private func doorsteps() {
        let zeal = idolatry, e = min(13, max(input.layout.foundingEra, Int(input.development))); guard zeal > 0.08 else { return }; var r = SplitMix64(seed: hash(89, 3, 1)), left = 70
        for (p, yaw) in plan.doors where left > 0 && r.nextFloat() < 0.30 * zeal { let n = SIMD2(cosf(yaw), -sinf(yaw)), q = p + n * (r.nextFloat() < 0.5 ? 1.35 : -1.35) * cityMetre - SIMD2(sinf(yaw), cosf(yaw)) * 0.05 * cityMetre; if insidePlot(q) || roadDistance(q) < 0.012 || inWater(q, margin: 0.02) { continue }
            left -= 1; var a = arch(era: e, hash(left, 101, 2)); let y = ground.height(q); a.f.place(x: q.x, y: y, z: q.y, yaw: yaw); let s = a.doorstep(); cells[cell(q) / 2, default: []] += a.f.out; stand(s.gods, at: q, yaw: yaw, level: y) }
    }
    /// The best free plot beside a street, `target` of the way out to the edge of town. Half sizes in metres.
    private func freePlot(_ s0: SIMD2<Float>, target: Float, slope: Float, _ r: inout SplitMix64, apart: [SIMD2<Float>] = []) -> (SIMD2<Float>, Float)? {
        let l = input.layout, s = s0 * cityMetre, R = l.radius * max(0.5, l.builtExtentFraction), lengths = l.streets.map(\.length), total = max(lengths.reduce(0, +), 0.01); guard !l.streets.isEmpty else { return nil }; var best: (Float, SIMD2<Float>, Float)?
        for _ in 0..<260 {
            var x = r.nextFloat() * total, i = 0; while i < lengths.count - 1, x > lengths[i] { x -= lengths[i]; i += 1 }; let st = l.streets[i], (q, tan) = st.sample(min(0.995, x / max(st.length, 0.01))), sd: Float = r.nextFloat() < 0.5 ? 1 : -1, nrm = SIMD2(-tan.y, tan.x) * sd
            let p = q + nrm * (st.width * roadScale * 0.5 + sidewalk + 0.03 + s.y), yaw = atan2f(-nrm.x, -nrm.y), P = plot(p.x, p.y, s.x + 0.012, s.y + 0.012, yaw), (ax, az) = axes(P), far = simd_length(p); if far > R * 1.25 || inWater(p, margin: 0.15) || !free(P) { continue }
            var ok = true, lo: Float = 9, hi: Float = -9; for u in [Float(-1), -0.5, 0, 0.5, 1] { for v in [Float(-1), -0.5, 0, 0.5, 1] { let c = p + ax * P.h.x * u + az * P.h.y * v; if roadDistance(c) < sidewalk * 0.5 || inWater(c, margin: 0.03) { ok = false }; let y = ground.height(c); lo = min(lo, y); hi = max(hi, y) } }; if !ok || hi - lo > slope * cityMetre { continue }
            let same = apart.map { simd_distance($0, p) }.min() ?? 9, score = -abs(far / R - target) - (hi - lo) / cityMetre * 0.12 + min(same, 1.5) * 0.4 + r.nextFloat() * 0.15; if best == nil || score > best!.0 { best = (score, p, yaw) }
        }
        return best.map { ($0.1, $0.2) }
    }
    /// Villages, and faiths for which the town kept no place, build where there is room.
    private func holyPlaces() {
        let pop = input.population, e = min(13, max(input.layout.foundingEra, Int(input.development))); guard pop >= 12, input.layout.biome != .seaIce else { return }; var r = SplitMix64(seed: hash(61, 7, 3))
        for (k, g) in faithful.enumerated().dropFirst(sacred.count) {
            let sizes: [SIMD2<Float>] = pop < 150 ? [[6, 8]] : pop < 500 ? [[7.5, 9.5], [6, 8]] : pop < 3000 ? [[8.5, 11], [6.5, 8.5]] : [[10.5, 12.5], [8.5, 10], [6.5, 8.5]]
            for s in sizes { if let (p, yaw) = freePlot(s, target: 0.35 + 0.25 * Float(k), slope: 2.2, &r, apart: plan.shrines.map(\.pos)) { let P = plot(p.x, p.y, s.x * cityMetre, s.y * cityMetre, yaw); add(P, paved: false); sanctuary(g, P, yaw: yaw, s.x * 2, s.y * 2, era: e, key: hash(k, 91, 2), grow: false); break } }
        }
    }
    /// Meadows and playgrounds, and the middle of the place, kept open for feasts.
    private func greens() {
        let l = input.layout, pop = input.population, e = min(13, max(l.foundingEra, Int(input.development))), city = pop >= 3000; guard pop >= 12, l.biome != .seaIce else { return }; var r = SplitMix64(seed: hash(67, 5, 9))
        for s in pop >= 1500 ? [Float(9.5), 8, 6.5] : [8, 6.5] { if let (p, yaw) = freePlot(SIMD2(s, s), target: 0.15, slope: 1.6, &r) { add(plot(p.x, p.y, s * cityMetre, s * cityMetre, yaw), paved: true); plan.square = (p, s, yaw); break } }
        if plan.square == nil, let b = l.blocks.first(where: { [.plaza, .park].contains($0.kind) && $0.transport == 0 && !inWater(SIMD2($0.x, $0.z), margin: 0) }) { plan.square = (SIMD2(b.x, b.z), min(b.halfW, b.halfD) / cityMetre, b.yaw) }
        for k in 0..<(city ? 3 : pop < 400 ? 1 : 2) { for s in [SIMD2<Float>(9, 7.5), SIMD2(7.5, 6)] { guard let (p, yaw) = freePlot(s, target: 0.55 + 0.2 * Float(k), slope: 1.5, &r, apart: plan.greens.map(\.pos)) else { continue }
            let P = plot(p.x, p.y, s.x * cityMetre, s.y * cityMetre, yaw); add(P, paved: false); var a = arch(era: e, hash(k, 71, 4)); a.f.place(x: p.x, y: ground.height(p), z: p.y, yaw: yaw); let y = ground.height(p), c = cosf(yaw), sn = sinf(yaw)
            var g = a.playground(s.x * 2, s.y * 2) { x, z in (self.ground.height(p + SIMD2(x * c + z * sn, -x * sn + z * c) * cityMetre) - y) / cityMetre }; g.pos = p; g.yaw = yaw; cells[cell(p) / 2, default: []] += a.f.out; plan.greens.append(g)
            for _ in 0..<(city ? 40 : 90) { let q = SIMD2(r.nextFloat() * 2 - 1, r.nextFloat() * 2 - 1) * s * 0.96; if g.swings.contains(where: { simd_distance($0, q) < 2.6 }) { continue }; plant(.grass, g.at(q), 0.4 + 0.5 * r.nextFloat(), &r) }; break } }
    }

    // MARK: Graveyards, halls, arenas and the rest

    /// Where each of them is, and the way it faces.
    private(set) var venues: [(kind: VenueKind, pos: SIMD2<Float>, yaw: Float, half: SIMD2<Float>)] = []
    /// Open ground for something large, in the outer quarters or just beyond the last houses. Half sizes in metres.
    private func outskirts(_ s0: SIMD2<Float>, _ r: inout SplitMix64, out: Float = 0) -> (SIMD2<Float>, Float)? {
        let l = input.layout, h = s0 * cityMetre, edge = max(l.radius * l.builtExtentFraction, 0.6), m = simd_length(h), step: Float = 0.2, n = Int((h.x * 2 / step).rounded(.up)), q = Int((h.y * 2 / step).rounded(.up)); var best: (Float, SIMD2<Float>, Float)?
        for t in 0..<420 {
            let g = r.nextFloat() * 6.2832, far = edge * (0.55 + 0.6 * r.nextFloat()) + (t > 120 ? m : m * 0.5) * (0.4 + 1.2 * r.nextFloat()) + out, p = SIMD2(cosf(g), sinf(g)) * far, yaw = atan2f(-p.x, -p.y) + (r.nextFloat() - 0.5) * 0.5, P = plot(p.x, p.y, h.x + 0.05, h.y + 0.05, yaw), (ax, az) = axes(P)
            if inWater(p, margin: 0.2) || roadDistance(p) < 0.1 || bigPlots.contains(where: { overlaps(P, $0) }) { continue }; var ok = true, lo: Float = 9, hi: Float = -9
            search: for i in 0...n { for j in 0...q { let c = p + ax * P.h.x * (Float(i) / Float(n) * 2 - 1) + az * P.h.y * (Float(j) / Float(q) * 2 - 1); if inWater(c, margin: 0.06) || roadDistance(c) < sidewalk * 0.6 || insidePlot(c, margin: step * 0.55) { ok = false; break search }; let y = ground.height(c); lo = min(lo, y); hi = max(hi, y) } }; if !ok || hi - lo > 6.5 * cityMetre { continue }
            let score = -(hi - lo) / cityMetre * 0.25 - far * 0.35 + r.nextFloat() * 0.2; if best == nil || score > best!.0 { best = (score, p, yaw) }
        }
        return best.map { ($0.1, $0.2) }
    }
    private func venuePlaces() {
        let l = input.layout, pop = input.population, e = min(13, max(l.foundingEra, Int(input.development))); guard !l.venues.isEmpty, l.biome != .seaIce else { return }
        for v in l.venues {
            let n = VenueKind.allCases.firstIndex(of: v.kind)!, key = hash(n, 113, 9), half = v.kind.half(pop), far = max(half.x, half.y) * cityMetre, target: Float = v.kind == .graveyard ? 0.95 : [.fountain, .monument, .clock, .hall, .library, .museum, .theatre].contains(v.kind) ? 0.25 : 0.55; var r = SplitMix64(seed: key)
            func find(_ s: SIMD2<Float>) -> (SIMD2<Float>, Float)? { (far < 0.45 ? freePlot(s, target: target, slope: 2.4, &r, apart: venues.map(\.pos)) : nil) ?? outskirts(s, &r) }
            var s = half, place = find(s); if place == nil { s = half * 0.8; place = find(s) }; if place == nil { s = half; place = outskirts(s, &r, out: 1.2) }; guard let (p, yaw) = place else { continue }
            let P = plot(p.x, p.y, s.x * cityMetre, s.y * cityMetre, yaw), y = level(P), c = cosf(yaw), sn = sinf(yaw), age = input.growDay - v.begun, days = v.kind.facts.days, rising = age < days && age >= -2; func at(_ x: Float, _ z: Float) -> SIMD2<Float> { p + SIMD2(x * c + z * sn, -x * sn + z * c) * cityMetre }
            venues.append((v.kind, p, yaw, s)); var a = arch(era: e, key)
            if rising, !v.kind.open {
                add(P, paved: false); a.soil = nil; a.f.place(x: 0, y: 0, z: 0, yaw: 0); _ = a.venue(v.kind, s.x * 2, s.y * 2, people: pop); let old = e <= 1, kind: CityWorks.Kind = old && v.kind != .hall || [.fountain, .monument].contains(v.kind) ? .stones : .house
                raise(book.job(key) ?? book.begin(key, day: input.growDay, length: days, hall: true, from: v.begun), a, on: P, yaw: yaw, kind: kind, what: "the \(v.kind.name(era: e))"); continue
            }
            a.f.place(x: p.x, y: y, z: p.y, yaw: yaw); let o = a.venue(v.kind, s.x * 2, s.y * 2, people: pop)
            add(P, paved: false)
            if rising {      // laid out bit by bit by a gang with spades and barrows
                let k = Int(Float(a.f.out.count / 3) * (0.06 + 0.9 * Float((max(0, age / days) * 5).rounded(.down) / 5))) * 3; cells[cell(p) / 2, default: []] += a.f.out.prefix(k); let what = "the \(v.kind.name(era: e))"
                for j in 0..<4 { let x = (Float(j) - 1.5) * s.x * 0.42, z = s.y * (j % 2 == 0 ? 0.55 : 0.72); plan.posts.append(.init(pos: at(x, z), yaw: yaw + .pi + Float(j) * 0.5, trade: .builder, act: j % 2 == 0 ? CityAct(clip: "Dig", tool: .spade, doing: "digging the ground for \(what)") : CityAct(clip: "Strike", tool: e == 0 ? .hammerStone : .mallet, doing: "building \(what)"), rank: -1)) }
                plan.rows.append(.init(a: at(-s.x * 0.8, s.y * 0.9), b: at(s.x * 0.4, s.y * 0.85), trade: .builder, walk: CityAct(clip: "WalkCarry", load: e == 0 ? .basket : .planks, doing: "carrying what is needed for \(what)"), work: nil, pace: 0.9)); for j in 0..<5 { prop(e < 5 ? (j % 2 == 0 ? .firewood : .basket) : .crate, at(s.x * (0.5 + 0.08 * Float(j % 3)), s.y * (0.85 - 0.08 * Float(j / 3))), yaw + Float(j)) }; continue
            }
            if v.worn { for i in a.f.out.indices { let q = a.f.out[i].color; a.f.out[i].color = SIMD4(q.x * 0.70, q.y * 0.69, q.z * 0.62, q.w) }; for _ in 0..<Int(s.x * s.y * 0.35) { plant(.grass, at((r.nextFloat() * 2 - 1) * s.x * 0.95, (r.nextFloat() * 2 - 1) * s.y * 0.95), 0.5 + 0.8 * r.nextFloat(), &r) } }
            cells[cell(p) / 2, default: []] += a.f.out; var top: Float = y; for q in a.f.out { top = max(top, q.pos.y) }
            for q in o.solid where max(q.z, q.w) > 0.2 { let m = at(q.x, q.y); add(plot(m.x, m.y, min(0.9, q.z * cityMetre), min(0.9, q.w * cityMetre), yaw), paved: false); tops[plots.count - 1] = top }
            if let d = o.door { plan.halls.append((at(d.x, d.y), yaw)) }; if v.kind == .garden { plan.parks.append((p, min(P.h.x, P.h.y), yaw)) }
            let lead = max(2, min(4, o.seats.count / 3)), skip = max(1, o.seats.count / lead); for (j, q) in o.seats.enumerated() { let w = at(q.x, q.z); spots.append(Spot(pos: w, yaw: yaw + q.yaw, kind: q.kind, lift: q.y.map { max(0.0001, y + $0 * cityMetre - ground.height(w)) } ?? 0, note: q.note, first: j % skip == 0 && j / skip < lead)) }
            for q in o.hands { plan.posts.append(.init(pos: at(q.x, q.z), yaw: yaw + q.yaw, trade: q.trade, act: q.act, rank: -1)) }; for q in o.runs { plan.rows.append(.init(a: at(q.a.x, q.a.y), b: at(q.b.x, q.b.y), trade: .entertainer, walk: CityAct(clip: q.clip, doing: q.doing), work: nil, pace: q.pace)) }
            for (q, k, size) in o.trees { if let k { plant(k, at(q.x, q.y), size, &r) } else { tree(at(q.x, q.y), street: false, size, &r) } }; for q in o.lamps { let w = at(q.x, q.z); lamps.append(SIMD4(w.x, w.y, 0.5, 0)) }; for (k, q, t, col) in o.props { prop(k, at(q.x, q.y), yaw + t, color: col) }
            for (q, R, kinds, n) in o.beasts { var h = CityWorkplan.Herd(center: at(q.x, q.y), radius: R * cityMetre, beasts: [], penned: true); for j in 0..<n { let b = kinds[j % kinds.count], g = Float(j) / Float(n) * 6.28 + r.nextFloat(), w = at(q.x + cosf(g) * R * 0.7, q.y + sinf(g) * R * 0.7), coats = b.build.coats; h.beasts.append((b, w, r.nextFloat() * 6.28, coats[Int(r.next() % UInt64(coats.count))] * (0.85 + 0.3 * r.nextFloat()))) }; plan.herds.append(h) }
        }
    }

    /// Just outside the front of a building.
    private func door(_ p: Plot) -> SIMD2<Float> { p.c + axes(p).1 * (p.h.y + 0.5 * cityMetre) }

    // MARK: Workplaces

    /// Sets out one workplace on a plot that is free.
    private func workplace(_ k: CityWorkplan.Kind, _ p: SIMD2<Float>, _ yaw: Float, _ seed: UInt64) {
        let e = min(13, max(input.layout.foundingEra, Int(input.development))); var w = CityWorkshop(era: e, seed: seed, biome: input.layout.biome, ground: ground, at: p, yaw: yaw); w.build(k)
        cells[cell(p) / 2, default: []] += w.a.f.out; plan.posts += w.posts; if let h = w.herd { plan.herds.append(h) }; lamps += w.lamps
        let s = CityWorkplan.size(k); plan.sites.append(.init(kind: k, pos: w.at(0, s.y + 0.9), yaw: yaw))
    }
    /// Workshops along the streets, chosen for the age, before houses fill the gaps.
    private func worksites() {
        let l = input.layout, pop = input.population, e = min(13, max(l.foundingEra, Int(input.development))); var r = SplitMix64(seed: hash(11, 23, 5))
        guard pop >= 20, !l.streets.isEmpty, l.biome != .seaIce else { return }
        let want = pop < 80 ? 3 : pop < 500 ? 7 : pop < 3000 ? 10 : pop < 40_000 ? 14 : 18; var kinds = CityWorkplan.workshops(era: e, layout: l); if pop < 500, e >= 10 { kinds = [.garage, .pen, .kiosk, .building] }
        var list: [CityWorkplan.Kind] = []; while list.count < want, !kinds.isEmpty, pop >= 3000 || list.count < kinds.count { list.append(kinds[list.count % kinds.count]) }
        let R = l.radius * max(0.5, l.builtExtentFraction), lengths = l.streets.map(\.length), total = max(lengths.reduce(0, +), 0.01)
        for (n, k) in list.enumerated() {
            let s = CityWorkplan.size(k) * cityMetre; var best: (Float, SIMD2<Float>, Float)?
            for _ in 0..<150 {
                var x = r.nextFloat() * total, i = 0; while i < lengths.count - 1, x > lengths[i] { x -= lengths[i]; i += 1 }; let st = l.streets[i], (q, tan) = st.sample(min(0.995, x / max(st.length, 0.01))), sd: Float = r.nextFloat() < 0.5 ? 1 : -1, nrm = SIMD2(-tan.y, tan.x) * sd
                let p = q + nrm * (st.width * roadScale * 0.5 + sidewalk + 0.03 + s.y), yaw = atan2f(-nrm.x, -nrm.y), P = plot(p.x, p.y, s.x + 0.012, s.y + 0.012, yaw), (ax, az) = axes(P), far = simd_length(p)
                if far > R * 1.12 || inWater(p, margin: 0.15) || !free(P) { continue }; var ok = true, lo: Float = 9, hi: Float = -9
                for u in [Float(-1), 0, 1] { for v in [Float(-1), 0, 1] { let c = p + ax * P.h.x * u + az * P.h.y * v; if roadDistance(c) < sidewalk * 0.5 || inWater(c, margin: 0.03) { ok = false }; let y = ground.height(c); lo = min(lo, y); hi = max(hi, y) } }; if !ok || hi - lo > 1.3 * cityMetre { continue }
                let out = [.pen, .hides, .pottery, .woodpile].contains(k), same = plan.sites.filter { $0.kind == k }.map { simd_distance($0.pos, p) }.min() ?? 9
                let score = (out ? -abs(far / R - 0.85) : -abs(far / R - 0.40)) + min(same, 1.5) * 0.35 + r.nextFloat() * 0.35; if best == nil || score > best!.0 { best = (score, p, yaw) }
            }
            if let (_, p, yaw) = best { add(plot(p.x, p.y, s.x, s.y, yaw), paved: e < 9); yards.insert(plots.count - 1); workplace(k, p, yaw, hash(n, 41, k.rawValue)) }
        }
    }
    /// Work out of doors: pastures, hunting grounds, the wood's edge, the shore, parks and the pavement.
    private func openAir() {
        let l = input.layout, pop = input.population, e = min(13, max(l.foundingEra, Int(input.development))), city = pop >= 3000, R = l.radius, edge = max(R * l.builtExtentFraction, 0.8), m = cityMetre
        guard pop >= 20 else { return }; var r = SplitMix64(seed: hash(29, 3, 8)); func rnd(_ a: Float = 0, _ b: Float = 1) -> Float { a + (b - a) * r.nextFloat() }
        /// A clear round place between two distances from the centre.
        func clearing(_ lo: Float, _ hi: Float, _ size: Float, flat: Float = 2.5) -> SIMD2<Float>? {
            for _ in 0..<160 { let g = rnd(0, 6.2832), p = SIMD2(cosf(g), sinf(g)) * rnd(lo, hi), P = plot(p.x, p.y, size, size, 0); if inWater(p, margin: size + 0.05) || !free(P) || roadDistance(p) < size * 0.8 { continue }
                var a: Float = 9, b: Float = -9; for u in [Float(-1), 0, 1] { for v in [Float(-1), 0, 1] { let y = ground.height(p + SIMD2(u, v) * size); a = min(a, y); b = max(b, y) } }; if b - a < flat * m { return p } }
            return nil
        }
        func beast(_ b: CityBeast, _ p: SIMD2<Float>) -> (CityBeast, SIMD2<Float>, Float, SIMD3<Float>) { let c = b.build.coats; return (b, p, rnd(0, 6.28), c[Int(r.next() % UInt64(c.count))] * rnd(0.85, 1.15)) }
        func herd(_ kinds: [CityBeast], _ n: Int, _ c: SIMD2<Float>, _ size: Float, gap: Float) -> CityWorkplan.Herd {
            var h = CityWorkplan.Herd(center: c, radius: size, beasts: [], penned: false); for i in 0..<(n * 8) where h.beasts.count < n { let g = rnd(0, 6.28), p = c + SIMD2(cosf(g), sinf(g)) * size * sqrtf(rnd()); if h.beasts.contains(where: { simd_distance($0.1, p) < gap * m }) { continue }; h.beasts.append(beast(kinds[(i + h.beasts.count) % kinds.count], p)) }; return h }

        // Grazing land with a herder and a dog.
        let dry = [Biome.desert, .tundra, .savanna, .alpine].contains(l.biome)
        if l.biome != .iceCap, l.biome != .seaIce, e > 0 || l.farming || dry { for _ in 0..<(pop < 120 ? 1 : 2) {
            let kinds = CityWorkplan.beasts(l.biome, era: e, penned: false) { rnd() }, large = [.cattle, .camel, .deer, .stag].contains(kinds[0]), size: Float = large ? 0.42 : 0.30; guard let c = clearing(edge * 1.02 + 0.25, edge * 1.25 + 1.4, size + 0.12) else { continue }
            add(plot(c.x, c.y, size + 0.10, size + 0.10, 0), paved: false); var h = herd(kinds, large ? 9 : 14, c, size, gap: large ? 3.4 : 1.7); let g = atan2f(-c.x, -c.y) + rnd(-0.5, 0.5), p = c + SIMD2(sinf(g), cosf(g)) * (size + 0.055)
            plan.posts.append(.init(pos: p, yaw: g + .pi, trade: .herder, act: CityAct(clip: "Staff", tool: .crook, doing: "minding the \(["cattle", "sheep", "goats", "pigs", "camels", "reindeer", "reindeer", "", ""][kinds[0].rawValue])")))
            var dog = beast(.dog, p + SIMD2(cosf(g), -sinf(g)) * 1.3 * m); dog.2 = g + .pi + 100; h.beasts.append(dog); plan.herds.append(h); plan.pastures.append(p + SIMD2(cosf(g), -sinf(g)) * 3 * m)
        } }
        // Deer in the open country and the hunters stalking them.
        if e <= 5, l.biome != .seaIce, pop < 20_000 {
            // Behind the clearing there should be open land for the deer to come from.
            var best: SIMD2<Float>?, open = false; func back(_ c: SIMD2<Float>) -> SIMD2<Float> { c + simd_normalize(c) * 27 * m }
            for k in 0..<12 where !open { guard let c = k < 8 ? clearing(edge * 1.08 + 0.60, edge * 1.3 + 1.6, 0.42) : clearing(edge * 1.25 + 0.7, edge * 1.6 + 2.2, 0.42) else { continue }; let b = back(c); open = !inWater(b, margin: 0.25) && free(plot(b.x, b.y, 0.17, 0.17, 0)); if best == nil || open { best = c } }
            if let c = best {
                let f = simd_normalize(c), yaw = atan2f(f.x, f.y), side = SIMD2(f.y, -f.x); add(plot(c.x, c.y, 0.40, 0.40, 0), paved: false)
                if open { let b = back(c); add(plot(b.x, b.y, 0.17, 0.17, 0), paved: false); plan.herds.append(herd([.deer, .deer, .stag, .deer], 5, b, 0.15, gap: 2.6)) }
                plan.hunting = c - f * 0.56; for (k, x) in (e == 0 ? [Float(-10), -1, 8] : [-7, 3]).enumerated() { plan.hunts.append(CityHunt(at: c + (f * 4 + side * x) * m, yaw: yaw, bow: (k + (e >= 2 ? 1 : 0)) % 2 == 1, open: open, seed: Float(k) * 7.3)) }
            }
        }
        // The wood's edge: felling, chopping, and gathering what grows wild.
        let trees = ![Biome.desert, .tundra, .iceCap, .seaIce].contains(l.biome)
        if trees, let c = clearing(edge * 1.0 + 0.1, edge * 1.25 + 0.9, 0.12) {
            add(plot(c.x, c.y, 0.10, 0.10, 0), paved: false); workplace(.woodpile, c, atan2f(-c.x, -c.y), hash(7, 7, 7)); plan.forest = c - simd_normalize(c) * 0.12
            for k in 0..<2 { let g = rnd(0, 6.28), p = c + SIMD2(cosf(g), sinf(g)) * 0.15, y = rnd(0, 6.28), t = p + SIMD2(sinf(y), cosf(y)) * 0.95 * m; if insidePlot(t) || roadDistance(t) < 0.05 || inWater(t, margin: 0.03) { continue }; tree(t, street: false, 0.95, &r); add(plot(p.x, p.y, 0.02, 0.02, 0), paved: false); plan.posts.append(.init(pos: p, yaw: y, trade: .woodcutter, act: CityAct(clip: "Fell", tool: e == 0 ? .axeStone : .axe, doing: "felling a tree"))) }
        }
        if e <= 6, l.biome != .iceCap, l.biome != .seaIce { for k in 0..<(e == 0 ? 6 : 3) { guard let c = clearing(edge * 0.9, edge * 1.2 + 0.6, 0.05) else { continue }; let y = rnd(0, 6.28), f = SIMD2(sinf(y), cosf(y)), low = k % 2 == 0
            add(plot(c.x, c.y, 0.04, 0.04, 0), paved: false); for q in 0..<3 { let g = y + Float(q - 1) * 0.75, t = c + SIMD2(sinf(g), cosf(g)) * (low ? 0.85 : 0.95) * m; plant(low ? .grass : .bush, t, low ? 1.1 : 1.35, &r) }; if !low { prop(.basket, c + SIMD2(f.y, -f.x) * 0.55 * m, y) }
            plan.posts.append(.init(pos: c, yaw: y, trade: .gatherer, act: CityAct(clip: low ? "Gather" : "Pick", load: low ? .basket : nil, doing: low ? "gathering roots and herbs" : "picking berries"))) } }
        // Along the water.
        if let s = l.shore, l.biome != .iceCap, l.biome != .seaIce {
            func bank(_ out: Float) -> (SIMD2<Float>, Float)? { for _ in 0..<40 { let u = rnd(-1, 1) * max(l.shoreHalfSpan * 0.9, 1), p = s.point(u, out: out), f = s.facing(u); if insidePlot(p, margin: 0.03) || roadDistance(p) < 0.02 || plan.posts.contains(where: { simd_distance($0.pos, p) < 0.07 }) { continue }; return (p, atan2f(f.x, f.y)) }; return nil }
            for _ in 0..<(city ? 6 : pop < 500 ? 4 : 5) { if let (p, y) = bank(-0.035) { plan.posts.append(.init(pos: p, yaw: y, trade: .fisher, act: CityAct(clip: "Rod", tool: .rod, doing: "fishing with a rod"))); if r.nextFloat() < 0.7 { prop(e < 6 ? .basket : .crate, p + SIMD2(cosf(y), -sinf(y)) * 0.8 * m, y) } } }
            if e >= 1, e < 10 { for _ in 0..<2 { if let (p, y) = bank(-0.03) { plan.posts.append(.init(pos: p, yaw: y, trade: .fisher, act: CityAct(clip: "Haul", tool: .rope, doing: "hauling in a net"))) } } }
            if e <= 9 { for _ in 0..<(city ? 4 : 2) { if let (p, y) = bank(-0.022) { plan.posts.append(.init(pos: p, yaw: y, trade: .washer, act: CityAct(clip: "Grind", tool: .washing, color: [SIMD3(0.36, 0.30, 0.21), SIMD3(0.28, 0.08, 0.05), SIMD3(0.10, 0.14, 0.24)][Int(r.next() % 3)], doing: "washing clothes in the \(s.kind == 1 ? "river" : "shallows")"))) } } }
            if let (p, _) = bank(-0.05) { plan.water = p }
        }
        if plan.water == nil, let w = l.blocks.first(where: { ($0.kind == .plaza || $0.kind == .park) && $0.transport == 0 }) { plan.water = SIMD2(w.x, w.z) + SIMD2(sinf(w.yaw), cosf(w.yaw)) * 0.10 }
        // Streets, parks and public doors.
        for (k, h) in plan.halls.prefix(city ? 5 : 1).enumerated() where e >= 1 { let n = SIMD2(cosf(h.1), -sinf(h.1)); plan.posts.append(.init(pos: h.0 + n * (k % 2 == 0 ? 1.7 : -1.7) * m, yaw: h.1, trade: .guardian, act: e >= 8 ? CityAct(clip: "Look", doing: "on guard at the door") : CityAct(clip: "Staff", tool: .spear, doing: "standing guard"))) }
        if e >= 5 { for (c, size, y) in plan.parks.prefix(4) { let g = rnd(0, 6.28), p = c + SIMD2(cosf(g), sinf(g)) * size * 0.62; for q in 0..<3 { let a = y + Float(q - 1) * 0.6; plant(.bush, p + SIMD2(sinf(a), cosf(a)) * 1.15 * m, 0.7, &r) }; plan.posts.append(.init(pos: p, yaw: y, trade: .gardener, act: r.nextFloat() < 0.5 ? CityAct(clip: "Hoe", tool: .hoe, doing: "tending the flower beds") : CityAct(clip: "Rake", tool: .rake, doing: "tending the flower beds"))) } }
        if e >= 2, pop >= 500 { var n = 0; for s in l.streets.shuffledStably(hash(5, 5, 5)) where s.length > 0.8 && n < (city ? 5 : 2) { n += 1; let f = rnd(0.15, 0.7), (p, t) = s.sample(f), (q, _) = s.sample(min(0.98, f + 0.35 / s.length)), o = SIMD2(-t.y, t.x) * (s.width * roadScale * 0.5 + sidewalk * 0.35); if insidePlot(p + o) || insidePlot(q + o) { continue }; plan.rows.append(.init(a: p + o, b: q + o, trade: .sweeper, walk: CityAct(clip: "WalkStaff", tool: .broom, doing: "sweeping the street"), work: CityAct(clip: "Sweep", tool: .broom, doing: "sweeping the street"), pace: 0.8, stride: 1.1, dwell: 5.6)) } }
        // Lessons in the open: elders and teachers with children round them.
        if e <= 9, let l0 = lesson(&r) { let old = e < 3; plan.posts.append(.init(pos: l0.0, yaw: l0.1, trade: old ? .entertainer : .teacher, act: CityAct(clip: "Talk", doing: old ? "telling the children a story" : "teaching a class"))); for k in 0..<6 { let a = l0.1 + (Float(k % 3) - 1) * 0.55 + (k > 2 ? 0.27 : 0), d = (k < 3 ? 1.9 : 2.9) * m; plan.pupils.append((l0.0 + SIMD2(sinf(a), cosf(a)) * d, a + .pi)) } }
    }
    private func lesson(_ r: inout SplitMix64) -> (SIMD2<Float>, Float)? {
        let R = input.layout.radius * input.layout.builtExtentFraction * 0.7; for _ in 0..<200 { let g = r.nextFloat() * 6.2832, p = SIMD2(cosf(g), sinf(g)) * R * sqrtf(r.nextFloat()), P = plot(p.x, p.y, 0.09, 0.09, 0); if roadDistance(p) < 0.10 || inWater(p, margin: 0.2) || !free(P) { continue }; add(P, paved: false); let y = r.nextFloat() * 6.28; return (p - SIMD2(sinf(y), cosf(y)) * 0.045, y) }; return nil
    }
    func field(_ i: Int) -> CityCropField? { cropFields.indices.contains(i) ? cropFields[i] : nil }

    // MARK: Streets

    private func prop(_ k: CityProp, _ p: SIMD2<Float>, _ yaw: Float, scale: Float = 1, color: SIMD3<Float> = rgb(0.5, 0.5, 0.5)) {
        props[k.rawValue].append(CityPropInstance(posScale: SIMD4(p.x, ground.height(p), p.y, scale * cityMetre), rot: SIMD4(cosf(yaw), sinf(yaw), 0, 0), color: SIMD4(color, 1)))
    }
    /// Cars before the terminal, vehicles about the aircraft, and machines at rest on the quiet apron.
    private func parkAt(_ a: CityAirfield, _ b: CityBlock, _ y: Float) {
        let dev = input.development, seed = Int(truncatingIfNeeded: input.layout.seed & 0xFFFF), top = y + 0.24 * cityMetre
        func put(_ k: CityProp, _ x: Float, _ z: Float, _ turn: Float, _ c: SIMD3<Float>, up: Float = 0) { let p = SIMD2(x, z) * cityMetre, c0 = cosf(b.yaw), s0 = sinf(b.yaw), yaw = b.yaw + turn; props[k.rawValue].append(CityPropInstance(posScale: SIMD4(b.x + p.x * c0 + p.y * s0, top + up * cityMetre, b.z - p.x * s0 + p.y * c0, cityMetre), rot: SIMD4(cosf(yaw), sinf(yaw), 0, 0), color: SIMD4(c, 1))) }
        var n = 0; for row in 0..<3 { let x = a.backX + 14 + Float(row) * 6.2 - (row == 2 ? 0.8 : 0); var z = a.gate(0) - 20; while z < a.gate(4) + 20 { n += 1; let h = CityFleet.mix(seed, n, 3); if h % 100 < 62 { let k = CityFleet.car(dev, h >> 9); put(k, x, z, (h >> 7) % 4 == 0 ? .pi / 2 : -.pi / 2, CityFleet.paint(k, h >> 30)) }; z += 2.75 } }
        for i in 0..<4 { let h = CityFleet.mix(seed, i, 5), k: CityProp = dev < 10.85 ? .oldBus : h % 2 == 0 ? .taxi : .coach; put(k, a.backX + 5.5, a.gate(1) + Float(i) * 21, .pi, CityFleet.paint(k, h)) }
        for (i, k) in CityFleet.resting(dev).enumerated() { let s = CityFleet.shared.size(k), q = a.quiet, z = q.lowerBound + (q.upperBound - q.lowerBound) * [0.20, 0.50, 0.80, 0.42][i], x = i == 3 ? a.txX + 24 + s.z / 2 : a.noseX - 34 - Float(i) * 3; put(k, min(x, a.noseX - 40), z, i == 3 ? .pi / 2 : .pi / 2 + 0.5, CityFleet.liveries[Int(CityFleet.mix(seed, i, 7) % UInt64(CityFleet.liveries.count))]) }
        // Service vehicles stand between the stands.
        for i in 0..<CityAirfield.stands { let z = a.gate(i) - CityAirfield.gap / 2, l: [CityProp] = dev < 10.85 ? [.oldLorry, .oldVan] : [.tanker, .van, .boxlorry, .minibus]; for j in 0..<2 { let k = l[(i * 2 + j) % l.count]; put(k, a.noseX - 9 - Float(j) * 5, z + 2, j == 0 ? 0 : .pi, CityFleet.paint(k, CityFleet.mix(seed, i, 11 + j))) } }
        if dev >= 10.85 { for j in 0..<2 { put(.fireengine, a.noseX + 14, a.quiet.upperBound - 14 - Float(j) * 5, -.pi / 2, CityFleet.paint(.fireengine, 0)) } }
    }

    private func streetFurniture(streetLevel: [Int], paved: Bool, rng: inout SplitMix64) {
        let l = input.layout, dev = input.development, big = input.population >= 3000, lampKind: CityProp? = dev >= 10.6 ? .lampModern : dev >= 7.2 ? .lampOld : (big || input.population > 900) && dev >= 1 ? .lampTorch : nil
        for (si, s) in l.streets.enumerated() where s.length > 0.3 {
            var standing: [SIMD2<Float>] = []
            let h = s.width * roadScale * 0.5, main = s.kind >= 2, step: Float = (lampKind == .lampModern ? 27 : 19) * cityMetre
            if let lk = lampKind, main || dev >= 9 || s.kind == 1 {
                var t = step * 0.5, k = 0
                while t < s.length { let (p, tan) = s.sample(t / s.length), sd: Float = k % 2 == 0 ? 1 : -1, n = SIMD2(-tan.y, tan.x) * sd, q = p + n * (h + 0.013); t += step; k += 1
                    if roadDistance(q) < 0.008 || inWater(q, margin: 0) || insidePlot(q) { continue }
                    prop(lk, q, atan2f(-n.x, -n.y)); standing.append(q); let head = q - n * (lk == .lampModern ? 0.042 : 0); lamps.append(SIMD4(head.x, head.y, lk == .lampModern ? 1.0 : lk == .lampOld ? 0.55 : 0.4, 0)) }
            }
            // Street trees, benches, bins and parked cars.
            if big, dev >= 6 { var t: Float = 0.12 + rng.nextFloat() * 0.1; let leafy = main || rng.nextFloat() < 0.6
                while t < s.length { let (p, tan) = s.sample(t / s.length); for sd in [Float(1), -1] { let n = SIMD2(-tan.y, tan.x) * sd, q = p + n * (h + 0.017), roll = rng.nextFloat()
                    if roadDistance(q) < 0.012 || inWater(q, margin: 0) || insidePlot(q) { continue }
                    if roll < 0.90 { standing.append(q) }; if leafy, roll < 0.72 { tree(q, street: true, 0.62 + 0.3 * rng.nextFloat(), &rng) } else if roll < 0.80, dev >= 9 { prop(.bin, q, 0) } else if roll < 0.90, dev >= 8 { let y = atan2f(-n.x, -n.y); prop(.bench, q + n * 0.012, y); spots.append(Spot(pos: q + n * 0.012, yaw: y, kind: 2)) } }
                    t += (9 + 5 * rng.nextFloat()) * cityMetre } }
            if dev >= 9.6, streetLevel[si] == 2, s.width * roadScale > 0.11 || !main { var t: Float = 0.2; while t < s.length - 0.2 { let (p, tan) = s.sample(t / s.length); t += (6.6 + 4 * rng.nextFloat()) * cityMetre; let sd: Float = rng.nextFloat() < 0.5 ? 1 : -1; if rng.nextFloat() > (big ? 0.42 : 0.12) { continue }
                let n = SIMD2(-tan.y, tan.x) * sd, q = p + n * (h + 0.004); if roadDistance(q) < -0.004 || standing.contains(where: { simd_distance($0, q) < 0.075 }) { continue }; standing.append(q)
                let f = tan * (sd > 0 ? -1 : 1), h = rng.next(), k: CityProp = h % 11 == 0 ? (dev < 10.85 ? .oldVan : .van) : CityFleet.car(dev, h >> 8); prop(k, q, atan2f(f.x, f.y), color: CityFleet.paint(k, rng.next())) } }
            if dev < 9.6, dev >= 1.5, rng.nextFloat() < 0.5 { let (p, tan) = s.sample(rng.nextFloat()), n = SIMD2(-tan.y, tan.x), q = p + n * (h + 0.03); if roadDistance(q) > 0.02, !insidePlot(q) { prop(.cart, q, atan2f(tan.x, tan.y)) } }
            // People who linger on the pavement.
            var t: Float = 0.1; while t < s.length { let (p, tan) = s.sample(t / s.length), n = SIMD2(-tan.y, tan.x) * (rng.nextFloat() < 0.5 ? 1 : -1), q = p + n * (h + sidewalk * 0.78); t += (big ? 11 : 26) * cityMetre * (0.6 + rng.nextFloat()); if roadDistance(q) < 0.02 || insidePlot(q) || inWater(q, margin: 0) { continue }
                let y = atan2f(-n.x, -n.y); if rng.nextFloat() < 0.55 { let o = SIMD2(tan.x, tan.y) * 0.011, a = atan2f(o.x, o.y); spots.append(Spot(pos: q - o, yaw: a + 0.15, kind: 1)); spots.append(Spot(pos: q + o, yaw: a + .pi - 0.1, kind: 1)); if rng.nextFloat() < 0.35 { spots.append(Spot(pos: q + n * 0.014, yaw: y, kind: 0)) } } else { spots.append(Spot(pos: q, yaw: y + rng.nextFloat() - 0.5, kind: 0)) } }
        }
    }
    func insidePlot(_ q: SIMD2<Float>, margin: Float = 0.006) -> Bool {
        let p = Plot(c: q, h: SIMD2(margin, margin), cs: 1, sn: 0); return !free(p)
    }

    // MARK: Nature

    private func plant(_ k: CityTreeKind, _ p: SIMD2<Float>, _ s: Float, _ r: inout SplitMix64) {
        if let s = strip, k != .grass { let (ax, az) = axes(s), d = p - s.c; if abs(simd_dot(d, ax)) < s.h.x + 1.1, abs(simd_dot(d, az)) < s.h.y + 1.6 { return } }      // nothing tall beside the runway
        let a = r.nextFloat() * 6.2832; trees[k.rawValue].append(CityTreeInstance(posScale: SIMD4(p.x, ground.height(p), p.y, s * cityMetre), rot: SIMD4(cosf(a), sinf(a), r.nextFloat(), r.nextFloat())))
    }
    private func tree(_ p: SIMD2<Float>, street: Bool, _ s: Float, _ r: inout SplitMix64) {
        let v = r.nextFloat(); let k: CityTreeKind
        switch input.layout.biome {
        case .desert: k = .palm
        case .savanna: k = v < 0.7 ? .acacia : .palm
        case .rainforest: k = v < 0.5 ? .palm : .broadC
        case .borealForest, .tundra, .alpine: k = v < (street ? 0.5 : 0.85) ? .firB : .broadA
        case .iceCap, .seaIce: return
        default: k = v < 0.4 ? .broadA : v < 0.75 ? .broadB : .broadC
        }
        plant(k, p, k.rawValue >= CityTreeKind.palm.rawValue ? s * 1.15 : s, &r)
    }
    private func nature(rng: inout SplitMix64) {
        let l = input.layout, R = l.radius, built = l.builtExtentFraction * R, city = input.population >= 3000
        // Gardens and courtyards behind the street fronts.
        if !input.field { for _ in 0..<Int(R * R * (city ? 26 : 12)) { let a = rng.nextFloat() * 6.2832, q = SIMD2(cosf(a), sinf(a)) * R * sqrtf(rng.nextFloat()); if roadDistance(q) < 0.09 || insidePlot(q, margin: 0.055) || inWater(q, margin: 0.05) { continue }; if rng.nextFloat() < 0.6 { tree(q, street: false, 0.6 + 0.4 * rng.nextFloat(), &rng) } else { plant(.bush, q, 0.7 + rng.nextFloat() * 0.8, &rng) } } }
        let kinds: [(CityTreeKind, Float)], cover: Float
        switch l.biome {
        case .desert: kinds = [(.bush, 0.8), (.palm, 0.2)]; cover = 0.10
        case .savanna: kinds = [(.acacia, 0.55), (.bush, 0.45)]; cover = 0.20
        case .rainforest: kinds = [(.broadC, 0.5), (.broadB, 0.25), (.palm, 0.25)]; cover = 1
        case .borealForest: kinds = [(.firA, 0.6), (.firB, 0.32), (.broadA, 0.08)]; cover = 0.95
        case .alpine: kinds = [(.firA, 0.6), (.firB, 0.4)]; cover = 0.45
        case .tundra: kinds = [(.bush, 0.75), (.firB, 0.25)]; cover = 0.12
        case .temperateForest: kinds = [(.broadA, 0.34), (.broadB, 0.30), (.broadC, 0.20), (.firA, 0.16)]; cover = 0.85
        case .iceCap, .seaIce, .ocean: kinds = []; cover = 0
        case .grassland: kinds = [(.broadA, 0.45), (.broadB, 0.25), (.bush, 0.30)]; cover = 0.32
        }
        if !kinds.isEmpty {
            let cover = input.field && cover > 0.15 ? max(cover, 0.5) : cover
            for i in 0..<(input.field ? 13000 : 9000) {
                let u = rng.nextFloat(), rr = input.field ? 0.4 + (R * 4.6 + 6) * powf(u, 1.25) : built * 0.9 + (R * 4.2 + 6) * powf(u, 1.5), a = rng.nextFloat() * 6.2832, q = SIMD2(cosf(a), sinf(a)) * rr, roll = rng.nextFloat(), size = rng.nextFloat(), pickv = rng.nextFloat()
                let wood = CityGround.noise(q * 0.42 + 9) * 0.65 + CityGround.noise(q * 1.3 + 31) * 0.35
                if wood < 1 - cover * 0.86 + (rr < R * 1.15 && !input.field ? 0.16 : 0) || roll > 0.25 + cover { continue }
                if input.field, abs(q.x) < 6.2, q.y > (l.waterKind == 2 ? -99 : -2.05), q.y < 2.9 { continue }      // room for two armies
                if roadDistance(q) < 0.07 || inWater(q, margin: 0.08) || l.nearFarm(q.x, q.y, margin: 0.06) || insidePlot(q, margin: 0.05) || ground.height(q) > 3.2 { continue }
                var x = pickv, k = kinds[0].0; for (kk, p) in kinds { if x < p { k = kk; break }; x -= p }
                plant(k, q, (0.75 + 0.55 * size) * (rr > R * 2.4 ? 1.25 : 1), &rng); _ = i
            }
        }
        if ![Biome.desert, .iceCap, .seaIce].contains(l.biome) { let n = city ? 2500 : input.field ? 30000 : 5000
            for _ in 0..<n { let a = rng.nextFloat() * 6.2832, q = SIMD2(cosf(a), sinf(a)) * (city ? R : input.field ? R * 0.9 : built * 1.5) * sqrtf(rng.nextFloat()); if roadDistance(q) < 0.045 || insidePlot(q, margin: 0.03) || inWater(q, margin: input.field ? 0.4 : 0.02) { continue }
                if input.field { let clump = CityGround.noise(q * 2.6 + 5) * 0.6 + CityGround.noise(q * 8 + 71) * 0.4; if clump < 0.46 { continue }; plant(.grass, q, 0.35 + 0.75 * rng.nextFloat() * clump * 1.6, &rng); continue }      // tussocks stand together
                plant(.grass, q, 0.7 + rng.nextFloat(), &rng) }
            if input.field { for _ in 0..<420 { let q = SIMD2((rng.nextFloat() * 2 - 1) * 7, rng.nextFloat() < 0.6 ? -1.75 - 1.2 * rng.nextFloat() : 1.9 + 1.4 * rng.nextFloat()); if inWater(q, margin: 0.45) || CityGround.noise(q * 1.7 + 13) < 0.45 { continue }; plant(.bush, q, 0.35 + 0.8 * rng.nextFloat(), &rng) } } }
    }

    // MARK: Fields

    /// The outline of every farm plot, in the order of the layout.
    private(set) lazy var fieldShapes: [CityFieldShape] = { let l = input.layout, era = min(13, max(l.foundingEra, Int(input.development))); return l.farms.map { CityFieldShape($0, era: era, seasons: input.seasonStrength) } }()
    private var cropFields: [CityCropField] = [], grownDay = -Double.infinity
    /// Ages the crops to a day of the year. Cheap enough to follow the calendar at any speed.
    func grow(day: Double) {
        guard !cropFields.isEmpty, abs(day - grownDay) >= 0.5 else { return }; grownDay = day
        for f in cropFields { f.grow(&trees[f.look.kind.rawValue], day: day, strength: input.seasonStrength) }
    }

    /// Ploughed plots with real rows of whatever this settlement grows, set out in full.
    private func farms() {
        let l = input.layout; guard !l.farms.isEmpty else { return }; let m = 1 / cityMetre
        for (fi, f) in l.farms.enumerated() {
            let P = plot(f.x, f.z, f.halfW, f.halfD, f.yaw), (ax, az) = axes(P), W = f.halfW * m, D = f.halfD * m, look = CityCropLook.of(l.crops.isEmpty ? "Wheat" : l.crops[f.crop % l.crops.count]); var r = SplitMix64(seed: hash(fi, 77, 3))
            func at(_ x: Float, _ z: Float) -> SIMD2<Float> { P.c + ax * (x * cityMetre) + az * (z * cityMetre) }
            var a = arch(era: 5, hash(fi, 9, 9)); let y0 = ground.height(P.c); a.f.place(x: f.x, y: y0, z: f.z, yaw: f.yaw); func h(_ x: Float, _ z: Float) -> Float { (ground.height(at(x, z)) - y0) * m }
            let roll = r.nextFloat(), sh = fieldShapes[fi], rough = sh.uneven > 0
            /// Height of the land at a place in furrow space, and that place on the ground.
            func hb(_ x: Float, _ z: Float) -> Float { let q = sh.bent(x, z); return h(q.x, q.y) }
            func on(_ x: Float, _ z: Float, _ up: Float) -> SIMD3<Float> { let q = sh.bent(x, z); return SIMD3(q.x, h(q.x, q.y) + up, q.y) }
            // Soil, following the land, with a trodden edge.
            let soil = rgb(0.105, 0.070, 0.042), wide = sh.right - sh.left, nx = max(2, Int(wide / (rough ? 1.5 : 3))), nz = max(2, Int(D * 2 / 3))
            for i in 0..<nx { let x0 = sh.left + wide * Float(i) / Float(nx), x1 = sh.left + wide * Float(i + 1) / Float(nx), l0 = sh.low(x0), l1 = sh.low(x1), h0 = sh.high(x0), h1 = sh.high(x1)
                for j in 0..<nz { let t0 = Float(j) / Float(nz), t1 = Float(j + 1) / Float(nz), a0 = on(x0, l0 + (h0 - l0) * t0, 0.10), b0 = on(x0, l0 + (h0 - l0) * t1, 0.10), a1 = on(x1, l1 + (h1 - l1) * t0, 0.10), b1 = on(x1, l1 + (h1 - l1) * t1, 0.10)
                    a.f.tri(a0, b0, a1, Mat.soil, soil, hint: SIMD3(0, 1, 0)); a.f.tri(a1, b0, b1, Mat.soil, soil, hint: SIMD3(0, 1, 0)) } }
            // Ridges between the furrows.
            let ridge: Float = 0.67; var rx = sh.left + 0.6; while look.ridged && rx < sh.right - 0.5 { defer { rx += ridge }
                let lo = max(sh.low(rx), rough ? max(sh.low(rx - 0.3), sh.low(rx + 0.3)) + 0.25 : -D), hi = min(sh.high(rx), rough ? min(sh.high(rx - 0.3), sh.high(rx + 0.3)) - 0.25 : D); if hi - lo < 1 { continue }; let n = rough ? max(1, Int((hi - lo) / 1.4)) : nz
                for j in 0..<n { let z0 = lo + (hi - lo) * Float(j) / Float(n), z1 = lo + (hi - lo) * Float(j + 1) / Float(n)
                    for sg in [Float(-1), 1] { a.f.quad(on(rx + sg * 0.22, z0, 0.09), on(rx + sg * 0.22, z1, 0.09), on(rx, z1, 0.22), on(rx, z0, 0.22), Mat.soil, soil * 1.12, hint: SIMD3(sg, 1.2, 0)) } } }
            // Flooded paddies: level basins of shallow water held by low earth banks, which wander where the field does.
            if look.paddy { let bank = rgb(0.13, 0.105, 0.055), cx = max(1, Int((wide / 11).rounded())), cz = max(1, Int((2 * D / 9).rounded())), fx = Float(cx), fz = Float(cz), sway = 0.30 * sh.uneven, ph = f.variant * 40
                func node(_ u: Float, _ v: Float) -> SIMD2<Float> { sh.share((u + (u > 0 && u < fx ? sway * sinf(v * 1.9 + u * 2.4 + ph) : 0)) / fx, (v + (v > 0 && v < fz ? sway * sinf(u * 2.3 + v * 1.7 + ph) : 0)) / fz) }
                func ridge(_ p: SIMD2<Float>, _ q: SIMD2<Float>) { let L = simd_distance(p, q); if L < 0.02 { return }; let d = (q - p) / L, n = SIMD2(-d.y, d.x), s = max(1, Int(L / 2)); for i in 0..<s { let a0 = p + d * L * Float(i) / Float(s), a1 = p + d * L * Float(i + 1) / Float(s), y0 = h(a0.x, a0.y), y1 = h(a1.x, a1.y)
                    func v(_ a: SIMD2<Float>, _ y: Float, _ o: Float, _ up: Float) -> SIMD3<Float> { SIMD3(a.x + n.x * o, y + up, a.y + n.y * o) }
                    a.f.quad(v(a0, y0, -0.17, 0.42), v(a1, y1, -0.17, 0.42), v(a1, y1, 0.17, 0.42), v(a0, y0, 0.17, 0.42), Mat.forest, bank * 1.5, hint: SIMD3(0, 1, 0)); for sg in [Float(-1), 1] { a.f.quad(v(a0, y0, sg * 0.17, 0.42), v(a1, y1, sg * 0.17, 0.42), v(a1, y1, sg * 0.45, 0), v(a0, y0, sg * 0.45, 0), Mat.soil, bank, hint: SIMD3(n.x * sg, 0.5, n.y * sg)) } } }
                let fine = rough ? 6 : 1, g = Float(fine)
                func corner(_ i: Int, _ j: Int) -> SIMD2<Float> { node(Float(i), Float(j)) }
                func side(_ i: Int, _ j: Int, alongX: Bool, _ t: Float) -> SIMD2<Float> {
                    let p = corner(i, j), q = alongX ? corner(i + 1, j) : corner(i, j + 1)
                    if rough, alongX ? (j == 0 || j == cz) : (i == 0 || i == cx) { let (u0, u1) = alongX ? (i, i + 1) : (j, j + 1), n = alongX ? cx : cz, ends = [u0, u1].map { k -> Float in let o = Float(alongX ? j : i); return Float(k) + (k > 0 && k < n ? sway * (alongX ? sinf(o * 1.9 + Float(k) * 2.4 + ph) : sinf(o * 2.3 + Float(k) * 1.7 + ph)) : 0) }, w = (ends[0] + (ends[1] - ends[0]) * t) / Float(n)
                        return alongX ? sh.share(w, j == 0 ? 0 : 1) : sh.share(i == 0 ? 0 : 1, w) }
                    return p + (q - p) * t }
                for i in 0...cx { for j in 0..<cz { for k in 0..<fine { ridge(side(i, j, alongX: false, Float(k) / g), side(i, j, alongX: false, Float(k + 1) / g)) } } }
                for j in 0...cz { for i in 0..<cx { for k in 0..<fine { ridge(side(i, j, alongX: true, Float(k) / g), side(i, j, alongX: true, Float(k + 1) / g)) } } }
                for i in 0..<cx { for j in 0..<cz { let cs = [corner(i, j), corner(i + 1, j), corner(i, j + 1), corner(i + 1, j + 1)], y = cs.map { h($0.x, $0.y) }.max()! + 0.17
                    func inside(_ s: Int, _ t: Int) -> SIMD3<Float> { let s = Float(s) / g, t = Float(t) / g, e = side(i, j, alongX: true, s) * (1 - t) + side(i, j + 1, alongX: true, s) * t + side(i, j, alongX: false, t) * (1 - s) + side(i + 1, j, alongX: false, t) * s, c = (cs[0] * (1 - s) + cs[1] * s) * (1 - t) + (cs[2] * (1 - s) + cs[3] * s) * t, q = e - c; return SIMD3(q.x, y, q.y) }
                    for s in 0..<fine { for t in 0..<fine { a.f.quad(inside(s, t), inside(s, t + 1), inside(s + 1, t + 1), inside(s + 1, t), Mat.paddy, rgb(0.055, 0.045, 0.026), hint: SIMD3(0, 1, 0)) } } } } }
            let shed = f.variant > 0.60 && W > 5 && D > 5
            if f.fence || shed { let wood = rgb(0.21, 0.155, 0.10), e: Float = 0.7
                func line(_ x0: Float, _ z0: Float, _ x1: Float, _ z1: Float) { let L = hypotf(x1 - x0, z1 - z0), n = max(1, Int(L / 2.6)); var q = SIMD3<Float>.zero
                    for i in 0...n { let t = Float(i) / Float(n), x = x0 + (x1 - x0) * t, z = z0 + (z1 - z0) * t, y = h(x, z); a.f.box(x - 0.07, x + 0.07, y - 0.3, y + 1.15 + 0.08 * a.r(), z - 0.07, z + 0.07, Mat.weathered, wood); let c = SIMD3(x, y, z); if i > 0 { for dy in [Float(0.45), 0.95] { a.f.beam(q + SIMD3(0, dy, 0), c + SIMD3(0, dy + 0.05 * (a.r() - 0.5), 0), 0.08, Mat.weathered, wood) } }; q = c } }
                if f.fence, rough {      // posts and rails round the bounds, broken by the gateway and the shed
                    let p = sh.rim(e, gap: 1.6); var last: SIMD2<Float>?, run: Float = 0, prev: SIMD2<Float>?
                    for (i, q) in p.enumerated() { if shed, q.x > W - 6, q.y < -D + 5 { last = nil; prev = nil; continue }; if let v = prev { run += simd_distance(v, q) }; prev = q
                        guard let u = last else { last = q; run = 0; continue }; if run > 2.5 || i == p.count - 1 { if simd_distance(u, q) < 4 { line(u.x, u.y, q.x, q.y) }; last = q; run = 0 } } }
                else if f.fence { line(-W - e, -D - e, W + e, -D - e); line(W + e, -D - e, W + e, D + e); line(-W - e, D + e, -1.6, D + e); line(1.6, D + e, W + e, D + e); line(-W - e, -D - e, -W - e, D + e) } }
            if shed, input.development < 1 { let q = at(W - 3, -D + 2.6); var g = arch(era: 0, hash(fi, 5, 1)); g.f.place(x: q.x, y: ground.height(q), z: q.y, yaw: f.yaw); g.stoneAgeHome(5, 5, fine: input.population < 1500, yard: false); commit(g, at: q, grow: false) }
            else if shed { let sx = W - 3, sz = -D + 2.6, y = max(h(sx - 2, sz), h(sx + 2, sz)); a.f.box(sx - 2.4, sx + 2.4, y - 1, y + 2.5, sz - 1.7, sz + 1.7, Mat.weathered, rgb(0.23, 0.16, 0.10)); a.f.gable(4.8, 3.4, y + 2.5, 1.5, over: 0.4, alongX: true, input.development >= 9 ? Mat.iron : Mat.thatch, input.development >= 9 ? rgb(0.20, 0.17, 0.15) : rgb(0.36, 0.27, 0.12), wall: Mat.weathered, wallCol: rgb(0.23, 0.16, 0.10), seed: 0.3, cx: sx, cz: sz); a.f.box(sx - 0.7, sx + 0.7, y - 0.2, y + 2, sz + 1.68, sz + 1.76, Mat.planks, rgb(0.10, 0.065, 0.04)) }
            commit(a, at: P.c, grow: false)
            func clear(_ x: Float, _ z: Float, _ e: Float) -> Bool { let q = sh.bent(x, z); return sh.holds(x, z, e) && !(shed && q.x > W - 6.2 && q.y < -D + 5.4) }
            // Every plant of the crop is set out once; `grow` then ages them with the calendar.
            let gap = look.step, nx2 = max(1, Int((rough ? wide : 2 * W) / gap.x)), nz2 = max(1, Int(2 * D / gap.y)), k0 = look.kind.rawValue, first = trees[k0].count; var vary: [SIMD2<Float>] = []
            for i in 0..<nx2 { let row = (Float(i) + 0.5 - Float(nx2) / 2) * gap.x + (rough ? (sh.left + sh.right) / 2 : 0), e = gap.x * 0.42, lo = max(sh.low(row - e), sh.low(row), sh.low(row + e)), hi = min(sh.high(row - e), sh.high(row), sh.high(row + e)), fit = rough ? Int((hi - lo) / gap.y) : nz2
                for j in 0..<max(0, fit) {      // whole rows, centred on the plot; in an uneven field each fills its own length
                var x = row, z = (Float(j) + 0.5 - Float(fit) / 2) * gap.y + (rough ? (lo + hi) / 2 : 0); if look.single { x += (r.nextFloat() - 0.5) * 0.5; z += (r.nextFloat() - 0.5) * 0.5 }
                if !clear(x, z, look.single ? 1.2 : gap.x * 0.42) { continue }
                let g = sh.bent(x, z), q = at(g.x, g.y), yaw = f.yaw + sh.turn(z), patch = CityGround.noise(q * 5 + 31), turn: Float = r.nextFloat() < 0.5 ? 1 : -1, spin = r.nextFloat() * 6.2832
                vary.append(SIMD2((patch - 0.5) * 12 + (r.nextFloat() - 0.5) * 4, 0.80 + 0.4 * (CityGround.noise(q * 9) * 0.6 + r.nextFloat() * 0.4)))
                trees[k0].append(CityTreeInstance(posScale: SIMD4(q.x, ground.height(q) + 0.10 * cityMetre, q.y, (look.kind == .vine ? 1 : 0.93 + 0.14 * r.nextFloat()) * cityMetre),
                                                  rot: SIMD4(look.single ? cosf(spin) : cosf(yaw) * turn, look.single ? sinf(spin) : sinf(yaw) * turn, 2, 0.98 * r.nextFloat()))) } }
            cropFields.append(CityCropField(look: look, first: first, count: trees[k0].count - first, roll: roll, vary: vary))
            // Rough grass and a few bushes along the bounds of an uneven field.
            if rough, ![Biome.desert, .iceCap, .seaIce].contains(l.biome) { var v = SplitMix64(seed: hash(fi, 41, 7)); for q in sh.rim(0, gap: 2) { if v.nextFloat() > 0.55 { continue }; let g = q + simd_normalize(q + 0.001) * (0.25 + 1.7 * v.nextFloat()); if shed, g.x > W - 6, g.y < -D + 5 { continue }
                let w = at(g.x, g.y); if roadDistance(w) < 0.03 || inWater(w, margin: 0.02) { continue }; if !f.fence, v.nextFloat() < 0.05 { plant(.bush, w, 0.4 + 0.5 * v.nextFloat(), &v) } else { plant(.grass, w, 0.5 + 0.7 * v.nextFloat(), &v) } } }
        }
    }

    // MARK: Railway and station

    private func onRailway(_ p: Plot) -> Bool {
        guard let r = railway else { return false }; let q = Plot(c: r.origin, h: SIMD2(r.half, 0.09), cs: r.dir.x, sn: -r.dir.y); return overlaps(p, q)
    }
    private func buildRailway(_ b: CityBlock, modern: Bool) {
        let r = CityRailway(station: b, radius: input.layout.radius, ground: ground); railway = r; let seg: Float = 0.2, n = Int(r.half * 2 / seg), m = 1 / cityMetre
        for i in 0..<n {
            let s0 = -r.half + Float(i) * seg, p = r.origin + r.dir * s0, q = p + r.dir * seg, mid = (p + q) * 0.5, base = min(ground.height(p), ground.height(q)), wet = inWater(mid, margin: 0)
            if simd_length(mid) < input.layout.radius * 1.3 { add(plot(mid.x, mid.y, seg * 0.5, 0.09, b.yaw), paved: false) }
            var a = arch(era: 10, UInt64(i)); a.f.place(x: p.x, y: base, z: p.y, yaw: b.yaw)
            let cross = !wet && min(roadDistance(p + r.dir * seg * 0.25), roadDistance(mid), roadDistance(q - r.dir * seg * 0.25)) < 0.03
            a.track(seg * m, (r.height(s0) - base) * m, (r.height(s0 + seg) - base) * m, ground: ((ground.height(p) - base) * m, (ground.height(q) - base) * m), modern: modern, crossing: cross, water: wet, mast: i % 5 == 0); commit(a, at: mid, grow: false)
        }
    }
    private func buildStation(_ b: CityBlock, modern: Bool) {
        guard let rl = railway else { return }; let P = plot(b.x, b.z, b.halfW, b.halfD, b.yaw), wet = inWater(P.c, margin: 0.2), y = wet ? max(level(P), 0.012) : level(P), tz = (b.halfD + 0.20) / cityMetre, ry = (rl.height(0) - y) / cityMetre, len: Float = 70
        let Q = Plot(c: rl.origin - axes(P).1 * 0.12, h: SIMD2(len * 0.5 * cityMetre, 0.07), cs: P.cs, sn: P.sn); add(Q, paved: false)
        var a = arch(era: 9, hash(3, 11, 5)); a.f.place(x: b.x, y: y, z: b.z, yaw: b.yaw); a.station(b.halfW * 80, b.halfD * 80, tz: tz, rail: ry, platform: len, modern: modern)
        if wet { let w = b.halfW * 80, d = b.halfD * 80; a.f.box(-w * 0.75, w * 0.75, -4, 0.05, -d * 0.62 - 26, tz - 5.6, Mat.concreteWorn, rgb(0.30, 0.29, 0.27), top: Mat.pavers, topCol: rgb(0.34, 0.32, 0.29)) }     // stands on a quay
        commit(a, at: P.c, grow: false)
        for k in -2...2 { let q = rl.origin + rl.dir * Float(k) * 0.32 - axes(P).1 * 0.09; lamps.append(SIMD4(q.x, q.y, modern ? 1.0 : 0.5, 0)) }
        var r = SplitMix64(seed: hash(5, 17, 2)); for k in 0..<16 { let x = (Float(k) - 7.5) * 3.6 + r.nextFloat() * 2, z = tz - 2.9 - r.nextFloat() * 1.0, p = SIMD2(b.x + (x * P.cs + z * P.sn) * cityMetre, b.z + (-x * P.sn + z * P.cs) * cityMetre)
            spots.append(Spot(pos: p, yaw: b.yaw + (r.nextFloat() - 0.5) * 2.4, kind: k % 3 == 0 ? 1 : 0, lift: y + (ry + 0.92) * cityMetre - ground.height(p))) }
    }

    // MARK: Older models

    private func legacy(_ b: CityBlock, _ body: (inout CityMeshBuilder, Float) -> Void) {
        var mb = CityMeshBuilder(capacity: 8000); body(&mb, ground.height(SIMD2(b.x, b.z)) + 0.006); CitySceneBuilder.transformRange(&mb, from: 0, yaw: b.yaw, tx: b.x, tz: b.z)
        cells[cell(SIMD2(b.x, b.z)) / 2, default: []] += convert(mb.vertices)
    }
    /// Gives the older flat-coloured models a scanned material that suits their colour.
    static func classify(_ c: SIMD3<Float>) -> (Float, SIMD3<Float>) {
        let lin = SIMD3(powf(max(c.x, 0), 2.2), powf(max(c.y, 0), 2.2), powf(max(c.z, 0), 2.2)), mx = max(c.x, c.y, c.z), mn = min(c.x, c.y, c.z), sat = (mx - mn) / max(mx, 0.01), l = lin
        let warm = c.x >= c.y && c.y >= c.z, green = c.y > c.x * 1.06 && c.y > c.z * 1.06, blue = c.z > c.x * 1.12
        func near(_ p: SIMD3<Float>) -> Bool { simd_distance(p, c) < 0.03 }
        if near(CityPalette.thatch) || near(CityPalette.thatchDark) { return (Float(Mat.thatch), l) }
        if near(CityPalette.glassBlue) || near(CityPalette.glassTeal) || near(CityPalette.glassDark) || near(CityPalette.glassLight) || near(CityPalette.glassWarm) { return (Float(Mat.glass), l * 0.5) }
        if near(CityPalette.brick) || near(CityPalette.brickDark) { return (Float(Mat.brick), l) }
        if near(CityPalette.clayRoof) || near(CityPalette.terracotta) || near(CityPalette.roofRed) { return (Float(Mat.clayTiles), l) }
        if near(CityPalette.steel) || near(CityPalette.steelDark) { return (Float(Mat.metalPlate), l) }
        if near(CityPalette.asphalt) || near(CityPalette.asphaltLight) { return (Float(Mat.asphalt), l) }
        if near(CityPalette.sand) || near(CityPalette.sandBeach) || near(CityPalette.sandDark) { return (Float(Mat.sand), l) }
        if green { return (Float(mx < 0.62 ? Mat.foliage : Mat.paint), l * 0.8) }
        if warm, sat > 0.30, mx < 0.62 { return (Float(Mat.planks), l) }
        if sat < 0.14 { return (Float(mx > 0.80 ? Mat.stucco : mx < 0.2 ? Mat.paint : Mat.concreteWorn), l * (mx > 0.80 ? 0.72 : 1)) }
        if blue { return (Float(Mat.paint), l) }
        return (Float(warm && sat < 0.35 ? Mat.stucco : Mat.paint), l)
    }
    private func convert(_ v: [CitySceneVertex]) -> [CityVertex] { Self.convert(v, &legacyCache) }
    static func convert(_ v: [CitySceneVertex], _ cache: inout [SIMD3<Float>: (Float, SIMD4<Float>)]) -> [CityVertex] {
        var out: [CityVertex] = []; out.reserveCapacity(v.count); var last = SIMD3<Float>(repeating: -9), hit: (Float, SIMD4<Float>) = (0, .zero)
        for q in v {
            let c = SIMD3(q.color.x, q.color.y, q.color.z)
            if c != last { last = c; if let h = cache[c] { hit = h } else { let (m, l) = classify(c); hit = (m, SIMD4(l, 0)); cache[c] = hit } }
            var m = hit.0, k = hit.1
            if q.color.w < -0.5 { m = Float(Mat.water) } else if q.color.w > 0.35 { m = Float(Mat.emissive); k.w = q.color.w * 1.1 }
            out.append(CityVertex(pos: q.pos, normal: SIMD4(q.normal.x, q.normal.y, q.normal.z, m), color: k, uv: .zero))
        }
        return out
    }
}

/// Height of the land, shared by the terrain mesh and everything standing on it.
final class CityGround {
    let axis: [Float], h: [Float], outward: SIMD2<Float>
    /// Signed distance of every grid point from the water's edge (empty inland).
    let edge: [Float]
    private let core: Float, coreStep: Float, coreN: Int, side: Int

    static func hash(_ x: Float, _ y: Float) -> Float { let a = sinf(x * 127.1 + y * 311.7) * 43758.547; return a - floorf(a) }
    static func noise(_ p: SIMD2<Float>) -> Float {
        let i = SIMD2(floorf(p.x), floorf(p.y)), f = p - i, u = f * f * (3 - 2 * f), a = hash(i.x, i.y), b = hash(i.x + 1, i.y), c = hash(i.x, i.y + 1), d = hash(i.x + 1, i.y + 1)
        return (a + (b - a) * u.x) + ((c + (d - c) * u.x) - (a + (b - a) * u.x)) * u.y
    }
    static func ridged(_ p: SIMD2<Float>) -> Float { var q = p, a: Float = 0.55, s: Float = 0; for _ in 0..<6 { let n = 1 - abs(noise(q) * 2 - 1); s += n * n * a; q = SIMD2(q.x * 1.7 - q.y * 1.1, q.x * 1.1 + q.y * 1.7) + 7.7; a *= 0.48 }; return s }

    init(_ l: CityMapLayout, development: Double, field: Bool = false) {
        outward = [SIMD2<Float>(0, 1), SIMD2(1, 0), SIMD2(0, -1), SIMD2(-1, 0)][((l.waterSide % 4) + 4) % 4]
        core = l.radius * 1.2 + 0.5; coreN = max(230, min(420, Int(core * 2 / 0.112))); coreStep = core * 2 / Float(coreN)
        var ax: [Float] = [], far: [Float] = []; var s = coreStep, x = core
        while x < 420 { s *= l.waterKind == 1 && s > 0.6 && x < 62 ? 1.004 : 1.085;      // fine enough to carry a river out of sight
            x += s; far.append(x) }
        ax = far.reversed().map { -$0 }; side = far.count; for i in 0...coreN { ax.append(-core + Float(i) * coreStep) }; ax += far; axis = ax
        let n = ax.count, R = l.radius; var out = [Float](repeating: 0, count: n * n), rim = [Float](repeating: 0, count: l.shore == nil ? 0 : n * n)
        let peaks = l.mountains.enumerated().map { (i, m) -> (SIMD2<Float>, Float, Float) in
            var d = SIMD2(m.dirX, m.dirZ); let len = simd_length(d); d = len > 0.01 ? d / len : SIMD2(0, -1)
            return (d * (R * 1.5 + m.radius * 2.6 + 2.5 + Float(i) * 1.6), (2.6 + 5.5 * m.elevation), m.radius * 1.4 + 3.2) }
        let hilly = CitySceneBuilder.terrainHilliness(l), sd = Float(l.seed & 1023) * 0.37
        out.withUnsafeMutableBufferPointer { buf in rim.withUnsafeMutableBufferPointer { rbuf in
            let b = UnsafeMutableBufferPointer(rebasing: buf[...]), eb = UnsafeMutableBufferPointer(rebasing: rbuf[...])
            DispatchQueue.concurrentPerform(iterations: n) { iz in for ix in 0..<n {
                let p = SIMD2(ax[ix], ax[iz]), r = simd_length(p), e = l.shore?.distance(p) ?? -1e6; var h = abs(p.x) < 60 && abs(p.y) < 60 ? CitySceneBuilder.terrainHeight(x: p.x, z: p.y, layout: l) : 0
                if r > R * 1.12 {
                    let e = min(1, max(0, (r - R * 1.12) / (R * 1.6))), k = e * e * (3 - 2 * e); var land: Float = 1
                    if l.shore != nil { land = min(1, max(0, (-e - 0.5) / 4)) }
                    var clear: Float = 1; for f in l.farms { let d = simd_distance(p, SIMD2(f.x, f.z)) - max(f.halfW, f.halfD) * 1.4; clear = min(clear, min(1, max(0, d / 1.5))) }; for i in l.airportBlocks where i < l.blocks.count { let a = l.blocks[i]; clear = min(clear, min(1, max(0, (simd_distance(p, SIMD2(a.x, a.z)) - max(a.halfW, a.halfD) * 1.3) / 2.5))) }
                    let roll = Self.noise(p * 0.11 + sd) * 0.62 + Self.noise(p * 0.27 + sd * 2) * 0.28 + Self.noise(p * 0.8 + sd) * 0.10
                    h += k * land * clear * max(0, roll - 0.30) * (1.5 + 4.2 * hilly) * min(1.6, 0.6 + r / 60)
                    for (c, H, rad) in peaks { let d = simd_distance(p, c) / (rad * 1.9); if d < 1 { let g = (1 - d * d); h += land * clear * k * H * g * g * (0.30 + 0.95 * Self.ridged(p * 0.32 + sd)) } }
                }
                if let s = l.shore {
                    if field { let k = min(1, max(0, -e / 1.5)); h = e < 0 ? h * k * k * (3 - 2 * k) + min(0.03, -e * 0.05) + s.level * max(0, 1 + e / 0.2) : s.level + max(-0.5, -e * 0.12) }
                    else {
                        // A bank that climbs from the water to the land, here a beach and there a step, and a bed that falls away.
                        // Far out, where the grid is coarse, both sides are kept alike so the drawn edge stays smooth.
                        let c = max(ix > 0 ? ax[ix] - ax[ix - 1] : 9, iz > 0 ? ax[iz] - ax[iz - 1] : 9), k = s.slopes(p), up = 0.021 / c
                        if e < 0 { let t = min(1, -e / k.bank), rise = s.level + (h - s.level) * t * t * (3 - 2 * t); h = c < 0.12 ? rise : min(h, max(s.level - e * up, s.level + (h - s.level) * min(1, max(0, (-e - c) / (3 * c))))) }
                        else { h = s.level - min(c < 0.12 ? 0.3 : 0.032, e * (c < 0.12 ? k.bed : up)) }
                    }
                    eb[iz * n + ix] = e
                }
                b[iz * n + ix] = h
            } }
        } }
        h = out; edge = rim
    }
    private func locate(_ v: Float) -> (Int, Float) {
        if abs(v) < core { let t = (v + core) / coreStep, i = min(coreN - 1, Int(t)); return (side + i, t - Float(i)) }
        var lo = 0, hi = axis.count - 1; while hi - lo > 1 { let m = (lo + hi) / 2; if axis[m] <= v { lo = m } else { hi = m } }
        return (lo, min(1, max(0, (v - axis[lo]) / (axis[lo + 1] - axis[lo]))))
    }
    /// Exact height of the drawn surface (same triangle split as the mesh).
    func height(_ p: SIMD2<Float>) -> Float {
        let n = axis.count, (x, u) = locate(p.x), (z, v) = locate(p.y), a = h[z * n + x], b = h[z * n + x + 1], c = h[(z + 1) * n + x], d = h[(z + 1) * n + x + 1]
        return u + v <= 1 ? a + (b - a) * u + (c - a) * v : d + (c - d) * (1 - u) + (b - d) * (1 - v)
    }
    func normal(_ x: Int, _ z: Int) -> SIMD3<Float> {
        let n = axis.count, x0 = max(0, x - 1), x1 = min(n - 1, x + 1), z0 = max(0, z - 1), z1 = min(n - 1, z + 1)
        return simd_normalize(SIMD3(-(h[z * n + x1] - h[z * n + x0]) / (axis[x1] - axis[x0]), 1, -(h[z1 * n + x] - h[z0 * n + x]) / (axis[z1] - axis[z0])))
    }
}
