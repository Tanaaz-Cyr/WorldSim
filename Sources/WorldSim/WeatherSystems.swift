import Foundation

/// Passing weather. The climate model says how wet and how cloudy a place is on the whole; this says when. Lows and
/// fronts the size of a country form, travel with the prevailing wind, and fade, and it rains where the middle of one
/// passes over. How much of a system is rain depends on the place and the month, so that every place gets as many
/// days of rain as the table of its year tells, in spells, with dry days between.
///
/// It all follows from the date alone: nothing has to be saved, and the same day has the same weather again.
struct WeatherSystems {
    /// Days in which a generation of systems forms, crosses the map and fades. Two overlap at any time.
    static let life = 5.0
    private let w: Int, h: Int, seed: UInt64, perDay: [Float]
    private var maps: [(generation: Int, map: [Float])] = []
    /// How deep inside a system every cell is now: spread like the normal distribution, 0 on average.
    private(set) var depth: [Float]

    init(w: Int, h: Int, seed: UInt64) {
        self.w = w; self.h = h; self.seed = seed; depth = [Float](repeating: 0, count: w * h)
        // Cells eastward a day, with the wind of each latitude.
        perDay = (0..<h).map { r in
            let lat = 90 - (Float(r) + 0.5) * 180 / Float(h)
            return ClimateModel.zonalWind(lat) * 86400 / 111320 / max(0.3, cosf(lat * .pi / 180)) * Float(w) / 360
        }
    }

    /// The depth beyond which it is raining, for a latitude where it is to rain on this share of all days. Measured with
    /// `--rain-check shape`: where the wind is strong more systems pass in a day, so that each of them must bring less.
    func limit(row: Int, days p: Float) -> Float { 0.375 + 0.026 * abs(perDay[row]) - 0.93 * Self.spread(p) }
    /// The point of the normal distribution below which the share `p` lies.
    static func spread(_ p: Float) -> Float {
        let q = clampf(p, 0.0005, 0.9995), t = sqrtf(-2 * logf(min(q, 1 - q))), x = t - (2.30753 + 0.27061 * t) / (1 + 0.99229 * t + 0.04481 * t * t); return q < 0.5 ? -x : x
    }

    /// The shapes of one generation: many waves laid over each other in all directions.
    private func shapes(_ generation: Int) -> [Float] {
        var rng = SplitMix64(seed: seed ^ (UInt64(bitPattern: Int64(generation)) &* 0x9E37_79B9_7F4A_7C15))
        let ring = (0..<w).map { c -> SIMD2<Float> in let a = (Float(c) + 0.5) / Float(w) * 2 * .pi; return SIMD2(cosf(a), sinf(a)) }
        var out = [Float](repeating: 0, count: w * h), power: Float = 0; let count = 40
        for j in 0..<count {
            let n = 8 * powf(10, (Float(j) + rng.range(0, 1)) / Float(count)), size = powf(n, -0.2)      // from 5,000 km down to 500 km
            let y = rng.range(-1, 1), turn = rng.range(0, 2 * .pi), flat = sqrtf(1 - y * y) * n, phase = rng.range(0, 2 * .pi); power += size * size / 2
            let east = SIMD2(flat * cosf(turn), flat * sinf(turn))
            for r in 0..<h {
                let lat = (90 - (Float(r) + 0.5) * 180 / Float(h)) * .pi / 180, across = east * cosf(lat), up = sinf(lat) * y * n + phase
                for c in 0..<w { out[r * w + c] += size * cosf(ring[c].x * across.x + ring[c].y * across.y + up) }
            }
        }
        let even = 1 / sqrtf(power); for i in out.indices { out[i] *= even }
        return out
    }

    mutating func move(to day: Double) {
        let at = day / Self.life; var parts: [(Int, Float, Float)] = []      // generation, share, days from the middle of its life
        for j in 0..<2 {
            let t = at + Double(j) / 2, k = Int(floor(t)), f = t - floor(t); parts.append((2 * k + j, Float(sin(.pi * f)), Float((f - 0.5) * Self.life)))
        }
        maps.removeAll { m in !parts.contains { $0.0 == m.generation } }
        for p in parts where !maps.contains(where: { $0.generation == p.0 }) { maps.append((p.0, shapes(p.0))) }
        for (n, p) in parts.enumerated() {
            guard let map = maps.first(where: { $0.generation == p.0 })?.map else { continue }
            for r in 0..<h {
                let gone = perDay[r] * p.2, whole = floorf(gone), part = gone - whole, base = r * w; var from = (-Int(whole)) % w; if from < 0 { from += w }
                for c in 0..<w {
                    var a = c + from; if a >= w { a -= w }; let b = a == 0 ? w - 1 : a - 1
                    let v = (map[base + a] * (1 - part) + map[base + b] * part) * p.1; if n == 0 { depth[base + c] = v } else { depth[base + c] += v }
                }
            }
        }
    }
}
