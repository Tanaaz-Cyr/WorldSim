import Foundation

/// When someone in the street was born and when they die, in days of civil history. Their place in town
/// passes to someone new when they die, are too old for it, or have outgrown it.
struct CityBorn {
    var key: UInt64, born: Double, dies: Double, leaves: Double, turn: Int
    static let year = 365.2425
    /// People who have left a city for good, and when. Their place in town is taken by the next one from that day on.
    private static let lock = NSLock()
    private static var away: [UInt64: Double] = [:]
    static func set(away a: [UInt64: Double]) { lock.lock(); away = a; lock.unlock() }
    private static func left(_ k: UInt64) -> Double { lock.lock(); defer { lock.unlock() }; return away[k] ?? .infinity }
    /// Dev tool: everyone grown is this old.
    static var all: Double?
    func age(_ day: Double) -> Double { Self.all ?? (day - born) / Self.year }

    private static func lot(_ k: UInt64, _ salt: UInt64) -> Double { var s = SplitMix64(seed: k ^ (salt &* 0xD1B5_4A32_D192_ED03)); var t = SplitMix64(seed: s.next()); return Double(t.nextFloat()) }
    /// Mortality rises steeply with age: the age at death of someone who has come as far as `age`.
    private static func lasts(_ age: Double, era: Int, _ r: Double) -> Double { let m = CityLeadership.lifespan[era], s = 9.0; return max(age + 0.3, m + s * log(-log(max(1e-6, 1 - r * 0.999)) + exp((age - m) / s))) }

    /// What a place in town asks for: the age at which someone takes it, and by which they have given it up.
    struct Place { var from: Double, to: Double
        static let child = Place(from: 5.2, to: 14)
        static func grown(era: Int, parent: Bool, heavy: Bool) -> Place { Place(from: parent ? 33 : era < 9 ? 16 : 18, to: heavy ? 61 : 200) }
    }
    private static func one(_ slot: UInt64, _ turn: Int, at day: Double, _ p: Place, era: Int) -> CityBorn {
        let k = (slot ^ UInt64(turn) &* 0x9E37_79B9_7F4A_7C15) &* 0xBF58_476D_1CE4_E5B9, a = p.from + lot(k, 1) * (p.to > 20 ? 3 : 0.6), d = lasts(a, era: era, lot(k, 2)), b = day - a * year
        return CityBorn(key: k, born: b, dies: b + d * year, leaves: max(day + 1, min(b + min(d, p.to) * year, left(k))), turn: turn)
    }
    /// Whoever holds a place on a given day, the same whenever one looks.
    static func holder(_ slot: UInt64, on day: Double, _ p: Place, era: Int) -> CityBorn {
        var q = one(slot, 0, at: -70 * year * lot(slot, 3) - 20 * year, p, era: era); while q.leaves <= day { q = one(slot, q.turn + 1, at: q.leaves, p, era: era) }; return q
    }
    func next(_ slot: UInt64, on day: Double, _ p: Place, era: Int) -> CityBorn { var q = self; q.leaves = min(q.leaves, Self.left(key)); while q.leaves <= day { q = Self.one(slot, q.turn + 1, at: q.leaves, p, era: era) }; return q }

    /// How grey the hair and how lined the face is (0…1).
    func looks(_ day: Double) -> (grey: Float, lined: Float) {
        func ss(_ a: Double, _ b: Double, _ x: Double) -> Float { let t = Float(min(1, max(0, (x - a) / (b - a)))); return t * t * (3 - 2 * t) }
        let a = age(day), on = 36 + 16 * Self.lot(key, 4); return (ss(on, on + 20, a) * Float(0.82 + 0.18 * Self.lot(key, 5)), ss(34, 78, a))
    }
}
