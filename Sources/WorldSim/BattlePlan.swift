import Foundation
import simd

/// The one who leads a nation in war, as the battlefield knows them.
struct BattleLeader { var name = "", title = "", intelligence: Float = 0.65, person: CityLeader? = nil }

/// Where one unit is drawn up (metres behind the middle of the field, and along the front), how long it is held back after the
/// armies set off, and a point it rides or drives to first (metres beyond the middle, and along the front).
struct BattlePost { var troop: Int, back: Float, z: Float, wait: Float = 0, via: SIMD2<Float>? = nil }

/// How an army is drawn up and used. The cleverer its nation's leader, the better: from a crowd without order, over a plain line and a
/// proper battle line with wings and a reserve, to manoeuvres chosen for the troops at hand and the enemy opposite.
struct BattlePlan {
    enum Skill: Int { case none, plain, able, master }
    var name = "", about = "", posts: [BattlePost] = []

    static func skill(_ intelligence: Float) -> Skill { intelligence < 0.40 ? .none : intelligence < 0.56 ? .plain : intelligence < 0.72 ? .able : .master }
    static func skillText(_ intelligence: Double) -> String {
        switch skill(Float(intelligence)) {
        case .none: return "Goes to war without a plan: units stand anywhere and set off one by one."
        case .plain: return "Draws up a plain line with archers behind it, and little more."
        case .able: return "Draws up a proper battle line: wings, guns on high ground and a reserve."
        case .master: return "Chooses a manoeuvre to suit the troops and the enemy: flanking, encirclement, breakthrough."
        }
    }

    /// `counts` is how many units there are of every troop; `height` is the ground at (back, along the front).
    static func draw(troops: [BattleTroop], counts: [Int], own: BattleSide, foe: BattleSide, attacks: Bool, seed: UInt64, height: (Float, Float) -> Float) -> BattlePlan {
        var rng = SplitMix64(seed: seed); func r(_ a: Float = 0, _ b: Float = 1) -> Float { a + (b - a) * rng.nextFloat() }
        let skill = skill(own.leader.intelligence), half: Float = 68; var plan = BattlePlan()
        func units(_ roles: [BattleTroop.Role]) -> [Int] { troops.indices.filter { roles.contains(troops[$0].role) }.flatMap { Array(repeating: $0, count: counts[$0]) } }
        /// Troops of different kinds along one line take turns, so that no stretch of it is without spears.
        func mixed(_ u: [Int]) -> [Int] { var by = Dictionary(grouping: u) { $0 }.sorted { $0.value.count > $1.value.count }.map { ($0.value, Float($0.value.count), Float(0)) }; var out: [Int] = []
            while out.count < u.count { for i in by.indices { by[i].2 += by[i].1 }; let k = by.indices.filter { !by[$0].0.isEmpty }.max { by[$0].2 < by[$1].2 }!; out.append(by[k].0.removeLast()); by[k].2 -= Float(u.count) }; return out }
        func wide(_ k: Int) -> Float { let t = troops[k]; return Float((t.count + t.rows - 1) / t.rows) * t.gap + 1.5 }
        /// Units side by side between two points of the front, and in a further rank behind when there is no more room.
        @discardableResult func rank(_ u: [Int], _ back: Float, _ lo: Float, _ hi: Float, deep: Float = 11, wait: Float = 0, via: SIMD2<Float>? = nil) -> Float {
            var rest = u[...], b = back; while !rest.isEmpty { var row: [Int] = [], w: Float = 0; while let k = rest.first, row.isEmpty || w + wide(k) <= hi - lo { row.append(k); w += wide(k); rest = rest.dropFirst() }
                let gap = row.count > 1 ? min(7, max(0, (hi - lo - w) / Float(row.count - 1))) : 0; var z = (lo + hi) / 2 - (w + gap * Float(row.count - 1)) / 2
                for k in row { plan.posts.append(BattlePost(troop: k, back: b, z: z + wide(k) / 2, wait: wait, via: via)); z += wide(k) + gap }; b += deep }
            return b }
        func split(_ u: [Int], _ part: Float) -> ([Int], [Int]) { let n = min(u.count, max(0, Int((Float(u.count) * part).rounded()))); return (Array(u.prefix(n)), Array(u.dropFirst(n))) }
        func halves(_ u: [Int]) -> ([Int], [Int]) { (u.enumerated().filter { $0.offset % 2 == 0 }.map(\.element), u.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)) }

        let foot = mixed(units([.infantry])), bows = mixed(units([.missile])), horse = units([.cavalry]), guns = units([.guns]), tanks = units([.armour]), flak = units([.antiAir])
        let shooting = troops.contains { $0.role == .infantry && ![.none, .javelin].contains($0.shot) }, front: Float = (own.era <= 5 ? 42 : 58) + (shooting ? 14 : 0)
        /// Guns spread along the rear, each on the highest ground near its place.
        func battery(_ back: Float) { for (i, k) in guns.enumerated() { let z = guns.count == 1 ? 0 : (Float(i) / Float(guns.count - 1) - 0.5) * 2 * 56, best = [-9, -4.5, 0, 4.5, 9].map { z + Float($0) }.max { height(back, $0) < height(back, $1) }!; plan.posts.append(BattlePost(troop: k, back: back, z: best)) }; for (i, k) in flak.enumerated() { plan.posts.append(BattlePost(troop: k, back: 114, z: flak.count == 1 ? 0 : (Float(i) / Float(flak.count - 1) - 0.5) * 90)) } }
        func wings(_ u: [Int], _ back: Float, wait: Float = 0, via: SIMD2<Float>? = nil) { let (a, b) = halves(u); rank(a, back, 56, 86, deep: 9, wait: wait, via: via); rank(b, back, -86, -56, deep: 9, wait: wait, via: via.map { SIMD2($0.x, -$0.y) }) }

        switch skill {
        case .none:
            (plan.name, plan.about) = ("No plan", "units stand anywhere and set off one by one")
            let crowds = [SIMD2(front + 12, r(-46, -14)), SIMD2(front + 20, r(14, 46))]      // against guns and shells, standing in heaps is the worst of it
            for k in foot + bows + horse + guns + tanks + flak {
                var best = SIMD2<Float>.zero, room: Float = -1; for _ in 0..<5 { let h = crowds[r() < 0.5 ? 0 : 1], p = own.era >= 9 ? SIMD2(max(front, h.x + r(-16, 16)), h.y + r(-17, 17)) : SIMD2(front + r(0, 52), r(-half, half)), d = plan.posts.map { simd_distance(SIMD2($0.back, $0.z), p) }.min() ?? 99; if d > room { room = d; best = p } }
                plan.posts.append(BattlePost(troop: k, back: best.x, z: best.y, wait: r() < 0.55 ? r(3, 20) : 0)) }
        case .plain:
            (plan.name, plan.about) = ("Plain line", bows.isEmpty ? "everyone in one line, with nobody held back" : "foot in front, archers behind, horse in the crowd behind them")
            let b = rank(foot, front, -half, half), c = rank(bows, b + 3, -half, half); rank(tanks, front + 14, -50, 50); rank(horse, c + 3, -34, 34)
            for (i, k) in (guns + flak).enumerated() { plan.posts.append(BattlePost(troop: k, back: 98 + Float(i % 2) * 9, z: 20 + Float(i) * 7 - Float(guns.count) * 3)) }
            for i in plan.posts.indices { plan.posts[i].wait = r(0, 5) }
        case .able:
            (plan.name, plan.about) = ("Battle line", "a firm centre, \(horse.isEmpty ? tanks.isEmpty ? "guns" : "armour between the infantry" : "horse on both wings") and a reserve")
            let (line, held) = split(foot, 0.88), b = rank(line, front, -62, 62), c = rank(bows, b + 2, -62, 62); rank(held, c + 2, -30, 30, wait: 5); rank(tanks, front + 8, -56, 56); wings(horse, front + 8); battery(98)
        case .master:
            let shots = foe.missile + foe.guns, manoeuvre: Int
            if !tanks.isEmpty { manoeuvre = own.era == 13 || r() < 0.5 ? 4 : 5 } else if !attacks, own.era <= 5, own.missile >= 0.2, r() < 0.45 { manoeuvre = 0 } else if own.cavalry >= 0.12, shots >= 0.2, r() < 0.6 { manoeuvre = 1 } else { manoeuvre = r() < 0.5 ? 2 : 3 }
            let side: Float = r() < 0.5 ? 1 : -1; battery(98)
            switch manoeuvre {
            case 0:
                (plan.name, plan.about) = ("Stand and shoot", "the foot holds its ground while the archers wear the enemy down; horse waits on the wings")
                let b = rank(foot, front, -52, 52, wait: 24); rank(bows, b + 1, -52, 52); wings(horse, front + 14, wait: 18)
            case 1:
                (plan.name, plan.about) = ("Hammer and anvil", "the foot pins the enemy while the horse rides round both wings into the archers and guns behind")
                let b = rank(foot, front, -48, 48); rank(bows, b + 2, -48, 48); wings(horse, front + 4, wait: 3, via: SIMD2(40, 82))
            case 2:
                (plan.name, plan.about) = ("Oblique order", "most of the army falls on one wing of the enemy while the other is held back")
                let (strong, weak) = split(foot, 0.68), (near, far) = split(bows, 0.65); func flank(_ a: Float, _ b: Float) -> (Float, Float) { side > 0 ? (a, b) : (-b, -a) }
                let s = flank(2, 58), w = flank(-62, -6), h = flank(58, 88); let b = rank(strong, front, s.0, s.1), c = rank(weak, front + 20, w.0, w.1, wait: 7); rank(near, b + 2, s.0, s.1); rank(far, c + 2, w.0, w.1, wait: 3); rank(horse, front + 4, h.0, h.1, deep: 9, wait: 2, via: SIMD2(34, 80 * side))
            case 3:
                (plan.name, plan.about) = ("Encirclement", "the centre gives the enemy room while both wings close round them")
                let (mid, out) = split(foot, 0.40), (l, rt) = halves(out); let b = rank(mid, front + 12, -28, 28, wait: 5); rank(l, front, 30, 70); rank(rt, front, -70, -30); rank(bows, b + 2, -52, 52); wings(horse, front + 12, wait: 2, via: SIMD2(36, 82))
            case 4:
                (plan.name, plan.about) = ("Breakthrough", "the armour strikes together at one point, with infantry close behind")
                let z = side * 22, (behind, rest) = split(foot, 0.55); rank(behind, front, z - 34, z + 34); rank(tanks, front + 9, z - 42, z + 42, deep: 14); rank(rest, front + 4, side > 0 ? -66 : 14, side > 0 ? -14 : 66); wings(horse, front + 20, wait: 12)
            default:
                (plan.name, plan.about) = ("Pincers", "infantry holds the middle while the armour drives round both flanks")
                rank(foot, front, -62, 62); wings(tanks, front + 2, via: SIMD2(4, 72)); wings(horse, front + 24, wait: 12)
            }
        }
        return plan
    }
}

/// Before there was electric light nobody fought at night: armies waited for the day.
enum BattleHours {
    static let nightFighting = 10
    private static func declination(_ day: Int) -> Double { 23.44 * .pi / 180 * sin(2 * .pi * (Double(((day - 1) % 365 + 365) % 365) - 80) / 365) }
    static func elevation(latitude: Double, day: Int, seconds: Double) -> Double { let a = latitude * .pi / 180, d = declination(day); return asin(clampd(sin(a) * sin(d) + cos(a) * cos(d) * cos((seconds / 86400 - 0.5) * 2 * .pi), -1, 1)) * 180 / .pi }
    /// When the sun climbs above 4° and sinks below it again; both noon where it never gets that high, the whole day where it never sets.
    static func light(latitude: Double, day: Int) -> (from: Double, to: Double) {
        let a = latitude * .pi / 180, d = declination(day), c = (sin(4 * .pi / 180) - sin(a) * sin(d)) / max(1e-6, cos(a) * cos(d)); if c >= 1 { return (43200, 43200) }; if c <= -1 { return (0, 86400) }
        let h = acos(c) / (2 * .pi) * 86400; return (43200 - h, 43200 + h)
    }
    /// The hour a battle begins for armies of this age: now, or on the next morning when it is dark or the day is nearly over. Nil when they fight at any hour.
    static func begins(era: Int, latitude: Double, day: Int, seconds: Double) -> Double? {
        guard era < nightFighting else { return nil }; let l = light(latitude: latitude, day: day); if l.to - l.from > 86000 { return seconds }
        return seconds >= l.from && seconds < l.to - min(5400, (l.to - l.from) * 0.3) ? seconds : min(43200, l.from + 1500)
    }
    /// The hour on the field after so many seconds of fighting; the light does not go before the armies do.
    static func hour(from start: Double, after t: Double, latitude: Double, day: Int) -> Double { let l = light(latitude: latitude, day: day); return l.to - l.from > 86000 ? (start + t).truncatingRemainder(dividingBy: 86400) : max(start, min(start + t, l.to)) }
}
