import Foundation
import simd

/// Where the riches of a world lie, and why. The land is read as a geologist would: mountain belts (volcanic ones
/// along a coast, folded ones inland), old worn-down shields, and basins filled with sediment, together with rain,
/// warmth and rivers. Every resource forms in a few great provinces of the right kind, one or two of which hold
/// most of it, as the Persian Gulf does with oil or the Andes with copper; what is left over is thinly scattered.
/// Stone, clay and timber are common wherever their ground is.
struct ResourceGeology {
    /// What a land cell is like. Everything runs from 0 to 1 except the distances (km).
    struct Ground {
        var mountain: Float = 0, arc: Float = 0, fold: Float = 0, shield: Float = 0, basin: Float = 0
        var high: Float = 0, coast: Float = 0, range: Float = 0
        var arid: Float = 0, wetTropic: Float = 0, forest: Float = 0, bog: Float = 0, river: Float = 0
        /// Low ground in front of a mountain belt, and the sinking edge of a continent.
        var foreland: Float { basin * exp(-powf(range / 900, 2)) }
        var margin: Float { basin * exp(-powf(coast / 450, 2)) }
    }

    /// How a group of resources lies: they share their provinces.
    private struct Habit {
        var types: [ResourceType], provinces: Int, radius: Float, scatter: Double
        var suits: (Ground) -> Float
        /// 0: provinces of like size; higher: the first holds ever more of the whole.
        var lead: Double = 1.1
    }

    private let seed: UInt64
    private(set) var cells: [Int] = []
    private(set) var ground: [Ground] = []
    private var at: [SIMD3<Float>] = [], share: [Float] = []
    private static let earth: Float = 6371

    // MARK: Reading the land

    init(seed: UInt64, terrain: TerrainData) {
        self.seed = seed
        let W = SimConst.W, H = SimConst.H, N = SimConst.N
        func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
        var dir = [SIMD3<Float>](repeating: .zero, count: N), row = [Float](repeating: 0, count: H)
        for r in 0..<H { let la = (90 - (Float(r) + 0.5) * 180 / Float(H)) * .pi / 180; row[r] = cosf(la); for c in 0..<W { let lo = (-180 + (Float(c) + 0.5) * 360 / Float(W)) * .pi / 180; dir[r * W + c] = SIMD3(cosf(la) * sinf(lo), sinf(la), cosf(la) * cosf(lo)) } }
        func biome(_ i: Int) -> Biome { Biome(rawValue: terrain.gridBiome[i]) ?? .ocean }
        // The ice sheets hide whatever is under them.
        let land = (0..<N).filter { terrain.gridOcean[$0] < 0.5 && ![Biome.ocean, .seaIce, .iceCap].contains(biome($0)) }
        guard !land.isEmpty else { return }
        /// Place of every cell in the order of a quantity, so that each world has its highlands and its plains.
        func ranks(_ v: [Float]) -> [Float] { var out = [Float](repeating: 0, count: v.count); for (k, j) in v.indices.sorted(by: { (v[$0], $0) < (v[$1], $1) }).enumerated() { out[j] = Float(k) / Float(max(1, v.count - 1)) }; return out }
        /// Kilometres to the nearest of some cells.
        func distance(from start: [Int]) -> [Float] {
            var d = [Float](repeating: 20_000, count: N), queue = start, head = 0, waiting = [Bool](repeating: false, count: N); for i in start { d[i] = 0; waiting[i] = true }
            while head < queue.count { let i = queue[head]; head += 1; waiting[i] = false; let r = i / W, c = i % W
                for dr in -1...1 { let rr = r + dr; if rr < 0 || rr >= H { continue }; for dc in -1...1 where dr != 0 || dc != 0 { let j = rr * W + (c + dc + W) % W, n = d[i] + simd_length(dir[i] - dir[j]) * Self.earth; if n < d[j] - 0.5 { d[j] = n; if !waiting[j] { waiting[j] = true; queue.append(j) } } } } }
            return d
        }
        // Height, and how far a place stands above the country around it.
        let relief: [Float] = land.map { i in let r = i / W, c = i % W, reach = min(24, Int(3 / max(0.12, row[r]))); var s: Float = 0, n: Float = 0
            for dr in -3...3 { let rr = r + dr; if rr < 0 || rr >= H { continue }; for dc in stride(from: -reach, through: reach, by: max(1, reach / 3)) { s += max(0, terrain.gridElevation[rr * W + (c + dc + W) % W]); n += 1 } }
            return terrain.gridElevation[i] - s / n }
        let high = ranks(land.map { terrain.gridElevation[$0] }), above = ranks(relief)
        let mountain = land.indices.map { k in max(smooth(0.80, 0.93, high[k]), smooth(0.84, 0.95, above[k]) * smooth(0.35, 0.60, high[k])) }
        let coast = distance(from: (0..<N).filter { terrain.gridOcean[$0] >= 0.5 }), range = distance(from: land.indices.filter { mountain[$0] > 0.6 }.map { land[$0] })
        // The age of the crust has nothing to do with today's hills: it varies over thousands of kilometres.
        let crust = SimplexNoise3D(seed: seed ^ 0x4352_5553_54), sink = SimplexNoise3D(seed: seed ^ 0x4241_5349_4E)
        let old = ranks(land.map { let p = dir[$0]; return crust.fbm(p.x * 1.7, p.y * 1.7, p.z * 1.7, octaves: 2) }), sunk = ranks(land.map { let p = dir[$0]; return sink.fbm(p.x * 2.3, p.y * 2.3, p.z * 2.3, octaves: 2) })
        cells = land; at = land.map { dir[$0] }; share = land.map { max(0.02, row[$0 / W]) }
        for (k, i) in land.enumerated() {
            var g = Ground(); let b = biome(i), warm = smooth(17, 23, terrain.gridTemp[i])
            g.high = high[k]; g.coast = coast[i]; g.range = range[i]; g.mountain = mountain[k]
            let near = exp(-powf(coast[i] / 700, 2)); g.arc = g.mountain * near; g.fold = g.mountain * (1 - near)
            g.shield = (1 - g.mountain) * smooth(0.50, 0.68, old[k]) * smooth(0.15, 0.40, high[k])
            g.basin = (1 - g.mountain) * (1 - smooth(0.45, 0.75, high[k])) * (1 - 0.9 * g.shield) * (0.15 + 0.85 * smooth(0.35, 0.65, sunk[k]))
            g.arid = b == .desert ? 1 : b == .savanna ? 0.25 : b == .grassland ? 0.12 : 0
            g.wetTropic = warm * (b == .rainforest ? 1 : b == .savanna ? 0.55 : 0.05)
            g.forest = b == .rainforest || b == .temperateForest ? 1 : b == .borealForest ? 0.9 : b == .savanna ? 0.10 : b == .grassland ? 0.04 : 0
            g.bog = (b == .borealForest ? 1 : b == .tundra ? 0.7 : b == .temperateForest ? 0.35 : b == .rainforest ? 0.25 : 0) * (1 - smooth(0.4, 0.7, high[k]))
            g.river = min(1, terrain.gridRiver[i]); ground.append(g)
        }
    }

    // MARK: What forms where

    private static let habits: [Habit] = [
        // Sea life buried in sinking basins, along the feet of young ranges and at the edges of continents.
        Habit(types: [.oil, .naturalGas], provinces: 5, radius: 850, scatter: 0.06, suits: { ($0.foreland + 0.8 * $0.margin) * (1 + 0.6 * $0.arid) }, lead: 1.4),
        Habit(types: [.tarSands], provinces: 2, radius: 500, scatter: 0.03, suits: { $0.foreland }, lead: 1.6),
        Habit(types: [.oilShale], provinces: 3, radius: 600, scatter: 0.05, suits: { $0.basin * (0.4 + 0.6 * exp(-$0.range / 1200)) }),
        // Swamp forests of old, in broad basins before the ranges.
        Habit(types: [.coal], provinces: 6, radius: 950, scatter: 0.08, suits: { $0.foreland + 0.35 * $0.basin }, lead: 0.8),
        // Hot fluids over a sinking sea floor: copper, silver, gold and sulfur of the coastal volcanoes.
        Habit(types: [.copper], provinces: 4, radius: 1000, scatter: 0.08, suits: { $0.arc + 0.10 * $0.fold }, lead: 1.2),
        Habit(types: [.silver], provinces: 4, radius: 900, scatter: 0.06, suits: { $0.arc + 0.25 * $0.fold }),
        Habit(types: [.sulfur], provinces: 5, radius: 700, scatter: 0.05, suits: { $0.arc + 0.12 * $0.basin * $0.arid }, lead: 0.7),
        Habit(types: [.gold], provinces: 5, radius: 650, scatter: 0.12, suits: { 0.8 * $0.shield + 0.7 * $0.arc + 0.2 * $0.fold }, lead: 1.0),
        // Granites and folded rocks of inland ranges.
        Habit(types: [.tin, .tungsten], provinces: 3, radius: 800, scatter: 0.05, suits: { $0.fold + 0.25 * $0.arc }, lead: 1.3),
        Habit(types: [.lead, .zinc], provinces: 5, radius: 700, scatter: 0.08, suits: { 0.8 * $0.fold + 0.4 * $0.foreland + 0.2 * $0.arc }, lead: 0.8),
        Habit(types: [.graphite], provinces: 3, radius: 600, scatter: 0.06, suits: { 0.6 * $0.fold + 0.6 * $0.shield }),
        // The ancient shields: banded iron, layered intrusions, diamonds.
        Habit(types: [.iron], provinces: 5, radius: 900, scatter: 0.10, suits: { $0.shield + 0.08 * $0.mountain }, lead: 0.9),
        Habit(types: [.manganese], provinces: 2, radius: 600, scatter: 0.05, suits: { $0.shield }, lead: 1.4),
        Habit(types: [.platinum, .chromium], provinces: 2, radius: 450, scatter: 0.03, suits: { $0.shield }, lead: 2.2),
        Habit(types: [.nickel], provinces: 4, radius: 600, scatter: 0.06, suits: { $0.shield + 0.35 * $0.wetTropic * ($0.mountain + 0.2) }),
        Habit(types: [.cobalt], provinces: 2, radius: 500, scatter: 0.05, suits: { $0.shield * (0.4 + $0.wetTropic) }, lead: 2.0),
        Habit(types: [.gems], provinces: 4, radius: 500, scatter: 0.06, suits: { $0.shield + 0.4 * $0.fold }),
        Habit(types: [.uranium, .thorium], provinces: 3, radius: 700, scatter: 0.06, suits: { $0.shield * (0.6 + 0.4 * $0.arid) + 0.15 * $0.basin * $0.arid }),
        Habit(types: [.rareEarths], provinces: 2, radius: 500, scatter: 0.06, suits: { 0.7 * $0.shield + 0.4 * $0.fold }, lead: 2.0),
        // Weathered out by warm rain, or washed together on the shore.
        Habit(types: [.aluminum], provinces: 5, radius: 850, scatter: 0.04, suits: { $0.wetTropic * (1 - 0.8 * $0.mountain) * (0.5 + 0.5 * $0.shield) }, lead: 0.9),
        Habit(types: [.titanium], provinces: 4, radius: 700, scatter: 0.06, suits: { (1 - $0.mountain) * exp(-powf($0.coast / 220, 2)) + 0.12 * $0.shield }),
        // Seas that dried up.
        Habit(types: [.salt], provinces: 7, radius: 700, scatter: 0.22, suits: { $0.basin * (0.15 + $0.arid) + 0.05 * exp(-powf($0.coast / 150, 2)) }, lead: 0.5),
        Habit(types: [.gypsum], provinces: 5, radius: 700, scatter: 0.12, suits: { $0.basin * (0.10 + $0.arid) }, lead: 0.6),
        Habit(types: [.potash], provinces: 2, radius: 600, scatter: 0.04, suits: { $0.basin * (0.35 + 0.65 * $0.arid) * smoothstepf(300, 900, $0.coast) }, lead: 1.5),
        Habit(types: [.phosphate], provinces: 3, radius: 600, scatter: 0.05, suits: { $0.margin * (0.2 + $0.arid) }, lead: 2.0),
        Habit(types: [.peat], provinces: 5, radius: 900, scatter: 0.10, suits: { $0.bog * (0.4 + 0.6 * $0.basin) }, lead: 0.6),
        // Common wherever the ground is right.
        Habit(types: [.limestone], provinces: 0, radius: 0, scatter: 1, suits: { $0.basin + 0.25 * $0.fold }),
        Habit(types: [.clay], provinces: 0, radius: 0, scatter: 1, suits: { (1 - $0.high) * (0.10 + $0.river + 0.3 * $0.basin) }),
        Habit(types: [.quarry], provinces: 0, radius: 0, scatter: 1, suits: { 0.25 + $0.mountain + 0.4 * $0.shield }),
        Habit(types: [.granite], provinces: 0, radius: 0, scatter: 1, suits: { $0.mountain + 0.7 * $0.shield + 0.02 }),
        Habit(types: [.marble], provinces: 4, radius: 500, scatter: 0.15, suits: { $0.fold + 0.2 * $0.arc }, lead: 0.6),
        Habit(types: [.slate], provinces: 5, radius: 600, scatter: 0.15, suits: { $0.fold + 0.15 * $0.arc }, lead: 0.5),
        Habit(types: [.wood], provinces: 0, radius: 0, scatter: 1, suits: { $0.forest * (1 - 0.7 * $0.mountain) }),
    ]

    // MARK: Laying them out

    func place(_ wanted: [(type: ResourceType, count: Int)]) -> [ResourceDeposit] {
        guard !cells.isEmpty else { return [] }
        let n = cells.count, W = SimConst.W, H = SimConst.H; var used = [Bool](repeating: false, count: n), out: [ResourceDeposit] = []
        // Resources of few and small provinces choose their ground first.
        func extent(_ h: Int) -> Float { let q = Self.habits[h]; return q.provinces == 0 ? .greatestFiniteMagnitude : q.radius * sqrtf(Float(q.provinces)) }
        let order = Self.habits.indices.sorted { let a = extent($0), b = extent($1); return a == b ? $0 < $1 : a < b }
        for h in order {
            let habit = Self.habits[h]; var rng = SplitMix64(seed: seed ^ 0x5245_534F_5552_4345 ^ (UInt64(h + 1) &* 0x9E37_79B9_7F4A_7C15))
            var suit = ground.indices.map { max(0, habit.suits(ground[$0])) * share[$0] }; let top = suit.max() ?? 0
            if top < 0.02 { suit = share } else { for k in suit.indices where suit[k] < top * 0.01 { suit[k] = 0 } }      // a world without such ground still has a little of everything
            func pick(_ w: [Float], _ sum: Double) -> Int? { guard sum > 0 else { return nil }; var r = rng.nextDouble() * sum, last: Int?; for k in w.indices where w[k] > 0 { last = k; r -= Double(w[k]); if r <= 0 { return k } }; return last }
            // Provinces: the best of many candidate places, well apart from each other.
            func pull(_ c: Int) -> [Float] { let m = -Self.earth * Self.earth / (habit.radius * habit.radius); return at.map { let d = simd_length_squared($0 - at[c]) * m; return d < -9 ? 0 : expf(d) } }
            var centres: [Int] = [], pulls: [[Float]] = []
            if habit.provinces > 0 {
                let sum = suit.reduce(0.0) { $0 + Double($1) }; var found: [(k: Int, rich: Double)] = []
                for _ in 0..<70 { if let k = pick(suit, sum) { let p = pull(k); var s = 0.0; for j in suit.indices { s += Double(p[j] * suit[j]) }; found.append((k, s * (0.55 + 0.9 * rng.nextDouble()))) } }
                found.sort { $0.rich == $1.rich ? $0.k < $1.k : $0.rich > $1.rich }
                for apart in [Float(2.8), 1.9, 1.3] { for f in found where centres.count < habit.provinces { if centres.allSatisfy({ simd_length(at[$0] - at[f.k]) * Self.earth > habit.radius * apart }) { centres.append(f.k) } } }
                pulls = centres.map(pull)
            }
            // How much of the whole each province holds.
            let part = centres.indices.map { pow(Double($0 + 1), -habit.lead) * (0.8 + 0.4 * rng.nextDouble()) }, all = part.reduce(0, +)
            for type in habit.types {
                let count = wanted.first { $0.type == type }?.count ?? 0; if count == 0 { continue }
                let loose = centres.isEmpty ? count : Int((Double(count) * habit.scatter).rounded()); var left = count
                func lay(_ m: Int, _ p: [Float]?) {
                    var w = [Float](repeating: 0, count: n), sum = 0.0; for k in 0..<n where !used[k] { w[k] = suit[k] * (p?[k] ?? 1); sum += Double(w[k]) }
                    for _ in 0..<max(0, m) { guard sum > 1e-9, let k = pick(w, sum) else { return }; sum -= Double(w[k]); w[k] = 0; used[k] = true; left -= 1
                        // Richest at the heart of a province, poor where it is only a stray find.
                        let u = rng.nextDouble(), rich: Double
                        if let p { let x = 0.6 * Double(p[k]) + 0.4 * u; rich = 0.12 + 0.84 * x * x } else if centres.isEmpty { rich = max(0.20, 0.65 * pow(u, 0.85)) } else { rich = 0.12 + 0.18 * u }
                        let c = (rich * 100).rounded() / 100, i = cells[k]
                        let lat = 90 - (Double(i / W) + 0.5) * 180 / Double(H), lon = -180 + (Double(i % W) + 0.5) * 360 / Double(W)
                        out.append(ResourceDeposit(type: type, lat: lat, lon: lon, concentration: c, auto: true, remaining: ResourceDeposit.baseUnits * c, survey: ResourceGenerator.survey)) }
                }
                for (q, p) in pulls.enumerated().reversed() where q > 0 { lay(min(left - loose, Int((Double(count - loose) * part[q] / all).rounded())), p) }
                if let p = pulls.first { lay(left - loose, p) }
                lay(left, nil); if left > 0 { suit = share; lay(left, nil) }
            }
        }
        return out
    }
}
