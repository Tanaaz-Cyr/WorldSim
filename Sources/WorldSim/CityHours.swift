import Foundation

/// When people work. Before the factory age the sun sets the day; after it, the clock does.
///
/// Where the hours come from:
/// - England's Statute of Artificers (1563): work from 5 in the morning to 7 or 8 at night from March to September, from the
///   first light to dark in winter, with an hour for dinner. Bells gave the same hours in the towns of the Low Countries.
/// - Medieval bakers were among the few allowed to work at night; night work was otherwise mostly forbidden.
/// - Hadza foragers leave camp two hours or so after dawn, for four to six hours.
/// - Night watches ran from the evening curfew bell (8 or 9) to the morning bell (4 or 5).
/// - Modern trades follow the hour-by-hour table A-4 of the American Time Use Survey, 2021–24: half of all builders are at work by 7
///   and most are gone by 4; offices fill between 8 and 9 and empty at 5; a sixth of factory, transport and health workers and a fifth
///   of the police work evenings, fewer still nights; kitchens are staffed until 9 or 10.
/// - Lessons from 9 to 2, and smiths who work through the heat of the day, sleep in the afternoon and light the forge again: as the game's owner set them.
enum CityHours {
    /// Hours of the local day; `from` may lie before midnight (< 0) and `to` after it (> 24).
    struct Shift { var from: Float, to: Float
        /// People are due by the clock and set off early enough to be on time; otherwise they set off when the shift begins.
        var clock = false
        /// Hours since this shift began, or nil when it is not on. `lead`: how early to set off for it.
        func on(_ h: Float, lead: Float = 0) -> Float? { let a = clock ? from - lead : from; for k in [h, h - 24, h + 24] where k >= a && k < to { return k - a }; return nil }
        /// Hours since it last ended.
        func since(_ h: Float) -> Float { var x = (h - to).truncatingRemainder(dividingBy: 24); if x < 0 { x += 24 }; return x }
    }
    struct Sun: Equatable { var rise: Float, set: Float, hot = false
        func up(_ h: Float) -> Bool { h > rise - 0.3 && h < set + 0.3 }
    }

    /// Sunrise and sunset at a latitude; `day` is counted as in the northern hemisphere. Near the poles people keep ordinary hours whatever the sun does.
    static func sun(latitude: Double, day: Double, hot: Bool) -> Sun {
        let d = 23.44 * .pi / 180 * sin(2 * .pi * (day - 80) / 365), l = abs(latitude) * .pi / 180, c = -tan(l) * tan(d), half = Float(acos(min(1, max(-1, c))) * 12 / .pi); return Sun(rise: min(8.5, max(4.5, 12 - half)), set: max(15.5, min(20.5, 12 + half)), hot: hot)
    }

    /// The working day of a trade. `roll` (0…1) shares people out between shifts and keeps them from all moving at the same minute.
    static func work(_ t: CityTrade, era e: Int, _ s: Sun, roll: Float) -> [Shift] {
        let r = s.rise, z = s.set, j = (roll * 7.31).truncatingRemainder(dividingBy: 1) * 0.4 - 0.1      // a few minutes early to about twenty late
        func day(_ parts: (Float, Float)...) -> [Shift] { parts.filter { $0.1 - $0.0 > 0.4 }.map { Shift(from: $0.0 + j, to: $0.1 + j) } }
        func clock(_ parts: (Float, Float)...) -> [Shift] { parts.map { Shift(from: $0.0 - max(0, -j), to: $0.1 + max(0, j), clock: true) } }
        /// Three shifts round the clock, shared as `early` and `late`; the rest work nights.
        func shifts(_ start: Float, early: Float, late: Float) -> [Shift] { let k: Float = roll < early ? 0 : roll < early + late ? 8 : 16; return clock((start + k, start + k + 8)) }
        /// Light until dusk, or six in the long days of summer, with dinner at noon and a longer rest where it is hot.
        func light(_ late: Float = 0, _ early: Float = 0.5) -> [Shift] { day((r + late, 12), (s.hot ? 14.5 : 13, min(z - early, 18))) }
        switch t {
        case .teacher: return [Shift(from: 9, to: 14, clock: true)]
        case .smith: return day((max(r + 1.5, 9.5), 14), (16, min(18, max(z - 0.3, 17.5))))      // through the heat of the day, sleep, and back to the forge
        case .farmer: return light(0, 0.6)
        case .potter: return light(0, 0.8)
        case .herder: return e >= 10 ? day((r, 11), (14, min(z - 0.3, 18))) : day((r, min(z - 0.5, 18.5)))
        case .fisher: return roll < 0.65 ? day((r - 1.5, 11)) : day((r - 0.5, 10), (15, min(z - 0.4, 18.5)))
        case .hunter: return day((r + 1.5, 14.5))
        case .gatherer: return day((r + 1.5, 13.5))
        case .baker: return e >= 9 ? clock((4, 11.5)) : day((r - 3, r + 4))
        case .guardian: return roll < 0.5 ? day((r, z)) : day((z - 0.1, r + 24 + 0.1))
        case .waterCarrier: return day((r, r + 3.5), (z - 3, min(z - 0.3, 18.5)))
        case .washer: return day((r + 1, 12.5))
        case .sweeper: return e >= 9 ? clock((5, 11)) : day((r - 0.3, r + 4))
        case .priest: return day((r, 11), (15, min(z - 0.2, 18.5)))
        default: break
        }
        if e >= 9 {
            switch t {
            case .factoryHand, .weaver, .miller, .boatman, .porter: return e == 9 ? clock((6, 12), (13, 18)) : shifts(6, early: 0.78, late: 0.15)
            case .builder, .mason, .carpenter, .woodcutter: return clock((7, 12), (12.5, 15.7))
            case .mechanic, .printer: return clock((8, 12), (13, 17))
            case .clerk, .technician, .scientist, .scribe: let k: Float = roll < 0.4 ? 8 : 9; return clock((k, 12 + (k - 8) * 0.5), (13 + (k - 8) * 0.3, k + 8.5))
            case .shopkeeper: return clock((9, 18))
            case .trader: return clock((8, 16))
            case .driver: return shifts(6.5, early: 0.72, late: 0.20)
            case .healer: return shifts(7, early: 0.74, late: 0.16)
            case .police: return shifts(7, early: 0.55, late: 0.27)
            case .cook: return roll < 0.55 ? clock((10, 14.5)) : clock((16, 21.5))
            case .courier: return clock((8, 16.5))
            case .gardener: return clock((7, 15))
            case .entertainer: return roll < 0.5 ? clock((11, 15)) : clock((16.5, 21))
            default: break
            }
        }
        switch t {
        case .trader: return day((r + 1, min(15.5, z - 0.8)))      // markets are for the morning and early afternoon
        case .shopkeeper: return day((r + 1.5, min(18.5, z - 0.2)))
        case .cook: return day((r - 0.3, r + 2), (10.5, 13), (16, min(z, 18.5)))
        case .scribe, .clerk, .healer: return day((r + 1, 12), (13.5, min(17, z - 0.5)))
        case .courier: return day((r + 0.5, min(17, z - 0.3)))
        case .entertainer: return day((9, 14))      // tells the children their stories
        default: return light(0.4, 0.7)      // workshops, building sites, carrying and carting
        }
    }
    /// When someone at ease is out of doors: an outing by day, and often another towards evening.
    static func leisure(era e: Int, _ s: Sun, roll: Float) -> [Shift] {
        let u = (roll * 13.7).truncatingRemainder(dividingBy: 1), late = e >= 9 ? min(21, max(s.set + 1.5, 19.5)) : s.set - 0.2, a = max(s.rise + 1, 8) + roll * 5
        return [Shift(from: a, to: a + 1.2 + 1.8 * u)] + (u < 0.45 ? [Shift(from: max(16, late - 3.2) + 0.9 * u, to: late - 1.2 * (1 - roll))] : []) + (e >= 11 && u > 0.88 ? [Shift(from: 19, to: 23)] : [])
    }
    /// School for the children who have one.
    static let school = [Shift(from: 9, to: 14, clock: true)]
    /// Games in the street: after school, or most of the day where there is none.
    static func play(schooled: Bool, _ s: Sun, roll: Float) -> [Shift] { let end = min(19.5, s.set - 0.4) - 0.5 * roll; return schooled ? [Shift(from: 14.6 + 0.6 * roll, to: max(end, 16))] : [Shift(from: s.rise + 1.5 + roll, to: 12), Shift(from: 13.5 + roll, to: end)] }
}
