import Foundation

/// What a place builds so that people like to live there and come to see it: graveyards, halls, arenas, theatres and the rest.
/// Every one of them draws people and costs its keep for as long as it stands, so a city can only hold as many as it can carry.
enum VenueKind: String, Codable, CaseIterable {
    case graveyard, hall, fountain, monument, arena, inn, baths, library, theatre, garden, clock, fire, museum, zoo, races, fair, expo

    struct Facts { var era: Int, people: Double, keep: Double, draw: Double, days: Double, size: SIMD2<Float> }
    /// First age, people needed, keep (as a share of one day's purse, see `VenueBooks.purse`), draw, days to build, half the plot in metres.
    var facts: Facts {
        switch self {
        case .graveyard: return Facts(era: 0, people: 40, keep: 0.25, draw: 5, days: 30, size: [10, 9])
        case .hall: return Facts(era: 0, people: 150, keep: 0.60, draw: 8, days: 240, size: [9, 11])
        case .fountain: return Facts(era: 0, people: 250, keep: 0.20, draw: 4, days: 60, size: [5.5, 5.5])
        case .monument: return Facts(era: 0, people: 200, keep: 0.15, draw: 6, days: 200, size: [5.5, 5.5])
        case .arena: return Facts(era: 1, people: 800, keep: 1.60, draw: 16, days: 540, size: [30, 24])
        case .inn: return Facts(era: 2, people: 500, keep: 0.30, draw: 6, days: 160, size: [10, 10])
        case .baths: return Facts(era: 2, people: 600, keep: 0.90, draw: 9, days: 300, size: [13, 11])
        case .library: return Facts(era: 2, people: 1200, keep: 0.70, draw: 8, days: 300, size: [9, 9])
        case .theatre: return Facts(era: 3, people: 900, keep: 1.00, draw: 11, days: 360, size: [12, 14])
        case .garden: return Facts(era: 3, people: 1500, keep: 0.60, draw: 8, days: 200, size: [15, 13])
        case .clock: return Facts(era: 5, people: 800, keep: 0.15, draw: 4, days: 240, size: [4.5, 4.5])
        case .fire: return Facts(era: 6, people: 1500, keep: 0.60, draw: 5, days: 180, size: [8.5, 9])
        case .museum: return Facts(era: 8, people: 3000, keep: 0.90, draw: 10, days: 420, size: [13, 12])
        case .zoo: return Facts(era: 8, people: 5000, keep: 1.20, draw: 12, days: 420, size: [22, 18])
        case .races: return Facts(era: 3, people: 6000, keep: 1.30, draw: 11, days: 360, size: [48, 27])
        case .fair: return Facts(era: 9, people: 4000, keep: 1.10, draw: 12, days: 200, size: [22, 17])
        case .expo: return Facts(era: 9, people: 8000, keep: 1.40, draw: 12, days: 480, size: [24, 18])
        }
    }
    /// Gold to build it, in days of its own keep.
    static let price = 260.0

    /// What it is called in an age.
    func name(era e: Int) -> String {
        func p(_ l: [(Int, String)]) -> String { l.last { e >= $0.0 }?.1 ?? l[0].1 }
        switch self {
        case .graveyard: return p([(0, "burial mounds"), (2, "necropolis"), (4, "graveyard"), (8, "cemetery"), (13, "memorial garden")])
        case .hall: return p([(0, "longhouse"), (2, "assembly hall"), (5, "guildhall"), (7, "assembly rooms"), (9, "concert hall")])
        case .fountain: return p([(0, "stone well"), (2, "spring house"), (3, "fountain")])
        case .monument: return p([(0, "standing stones"), (2, "obelisk"), (3, "triumphal column"), (10, "war memorial"), (12, "monument")])
        case .arena: return p([(1, "wrestling ground"), (3, "amphitheatre"), (4, "tilting ground"), (7, "bowling and ball green"), (9, "football ground"), (11, "stadium")])
        case .inn: return p([(2, "caravanserai"), (4, "inn"), (7, "coaching inn"), (9, "hotel")])
        case .baths: return p([(2, "bath house"), (9, "swimming baths"), (11, "swimming pool")])
        case .library: return p([(2, "house of scrolls"), (4, "library"), (9, "public library")])
        case .theatre: return p([(3, "open-air theatre"), (4, "players' stage"), (6, "playhouse"), (8, "opera house"), (11, "theatre")])
        case .garden: return p([(3, "pleasure garden"), (4, "herb garden"), (7, "botanical garden")])
        case .clock: return p([(5, "bell tower"), (7, "clock tower")])
        case .fire: return p([(6, "bucket house"), (9, "fire station")])
        case .museum: return p([(8, "museum"), (12, "museum of art and science")])
        case .zoo: return p([(8, "menagerie"), (9, "zoo"), (13, "wildlife park")])
        case .races: return p([(3, "hippodrome"), (4, "horse-racing meadow"), (8, "racecourse")])
        case .fair: return p([(9, "fairground"), (11, "amusement park")])
        case .expo: return p([(9, "exhibition palace"), (11, "congress centre")])
        }
    }
    func title(era e: Int) -> String { let n = name(era: e); return n.prefix(1).uppercased() + n.dropFirst() }
    var icon: String {
        switch self {
        case .graveyard: return "leaf"; case .hall: return "person.2"; case .fountain: return "drop"; case .monument: return "building.columns"; case .arena: return "sportscourt"; case .inn: return "bed.double"
        case .baths: return "figure.pool.swim"; case .library: return "books.vertical"; case .theatre: return "theatermasks"; case .garden: return "tree"; case .clock: return "clock"; case .fire: return "flame"
        case .museum: return "photo.artframe"; case .zoo: return "pawprint"; case .races: return "figure.equestrian.sports"; case .fair: return "ticket"; case .expo: return "building.2"
        }
    }
    /// The last to be given up when money is short: people must be buried and must meet.
    var needed: Bool { self == .graveyard || self == .hall }
}

/// One of them, standing or going up. `condition` is 1 when it is well kept.
struct CityVenue: Codable, Equatable {
    var kind: VenueKind, begun: Double, condition = 1.0
    func open(_ day: Double) -> Bool { day >= begun + kind.facts.days }
    func draw(_ day: Double) -> Double { open(day) ? kind.facts.draw * (0.25 + 0.75 * condition) : 0 }
}

/// What the city has of these places, and how it weighs what they bring against what they cost.
struct VenueBooks: Codable, Equatable {
    struct Lost: Codable, Equatable { var kind: VenueKind, day: Double }
    var list: [CityVenue] = []
    /// Given up because they could no longer be paid for.
    var lost: [Lost] = []
    /// What the city would build next, and whether it is still saving for it.
    var planned: VenueKind?, saving = false
    /// Day of the next decision, and days on which more was spent than the city can carry.
    var nextLook = 0.0, over = 0.0
    /// Gold the city has laid by for the next one, out of what it may spend on these places and does not.
    var saved = 0.0
    /// Gold a day: what they cost and the most the city allows for them. Before taxation both are in `hands` (shares of a purse, met by work).
    var keep = 0.0, limit = 0.0, hands = false
    /// 0 … 100: how much the place draws people; people who come to see it in a day; people who come to stay in a day.
    var attraction = 0.0, visitors = 0.0, settlers = 0.0

    /// Gold a day that a keep of 1 stands for. Almost in step with the number of people, as more of them wear a place out faster.
    static func purse(people: Double, era: Int) -> Double { 0.11 * pow(max(people, 1), 0.85) * (1 + 0.015 * Double(min(max(era, 0), 13))) }
    /// How much of the price of the next one is laid by, 0 … 1.
    func laidBy(people: Double, era: Int) -> Double { planned.map { min(1, saved / max(1e-6, $0.facts.keep * Self.purse(people: people, era: era) * VenueKind.price)) } ?? 0 }
    func weight() -> Double { list.reduce(0) { $0 + $1.kind.facts.keep } }
    /// Visitors trade, eat and sleep here; where nobody is taxed yet, the keep is paid in days of work.
    var trade: Double { (1 + 0.06 * attraction / 100) * (hands ? max(0.9, 1 - 0.012 * weight()) : 1) }

    struct Means {
        var day: Double, days: Double, era: Int, people: Double, seed: UInt64, founded: Double
        /// Gold a day: taxes of the city, and everything else it costs. `paid` is the share of its bills that was met.
        var state: Bool, tax: Double, costs: Double, paid: Double, culture: Double
    }
    private static func taste(_ k: VenueKind, _ seed: UInt64) -> Double { var r = SplitMix64(seed: seed ^ k.rawValue.utf8.reduce(0xA77) { $0 &* 31 &+ UInt64($1) }); return 0.7 + 0.6 * Double(r.nextFloat()) }
    private static func worth(_ k: VenueKind, _ seed: UInt64) -> Double { k.facts.draw / k.facts.keep * taste(k, seed) + (k.needed ? 100 : 0) }

    /// What a place that already stood for generations would have.
    static func inherited(_ m: Means) -> VenueBooks {
        var b = VenueBooks(); b.nextLook = m.day + 5; if m.day - m.founded > 40 * 365.2425 { for k in [VenueKind.graveyard, .hall] where m.people >= k.facts.people && m.era >= k.facts.era { b.list.append(CityVenue(kind: k, begun: m.founded + 3000)) } }; return b
    }

    /// Lets time pass: wear, opening, building the next one, giving one up. Lays by for it out of `gold`, which is what the treasury holds. True when something changed that can be seen.
    mutating func tend(_ m: Means, gold: inout Double, spent: inout Double) -> Bool {
        var seen = false; let one = Self.purse(people: m.people, era: m.era); hands = !m.state
        // What the city can carry. A share of its own taxes, larger where the realm cares for culture, and no more than three fifths of what its other bills leave.
        if hands { limit = 0.3 + 0.9 * log10(max(m.people, 40) / 40) } else { limit = min(m.tax * clampd(0.20 * m.culture, 0.08, 0.32), max(m.tax * 0.05, (m.tax - m.costs) * 0.6)) }
        let unit = hands ? 1 : one; keep = weight() * unit
        let paid = hands ? 1 : m.paid
        // Left unpaid, a place wears down to what it gets, and is shut when hardly anything is left of it. The dead and the meeting place are never quite forgotten.
        for i in list.indices where list[i].open(m.day) { let k = list[i].kind.needed, aim = paid > 0.985 ? 1 : clampd((paid - 0.3) / 0.6, k ? 0.3 : 0, 0.95); list[i].condition += (aim - list[i].condition) * (1 - exp(-m.days / 700)) }
        if let i = list.firstIndex(where: { $0.condition < 0.2 }) { lost = Array((lost + [Lost(kind: list[i].kind, day: m.day)]).suffix(4)); list.remove(at: i); nextLook = m.day + 1100; seen = true }
        if !hands, paid > 0.985 { let put = min(max(0, limit - keep) * m.days, gold, max(0, 1.7 * one * VenueKind.price - saved)); gold -= put; spent += put; saved += put }
        // More than it can carry, year after year: the one that brings least for its keep is given up.
        over = keep > limit * 1.3 ? over + m.days : max(0, over - m.days * 2)
        if over > 540, let k = list.filter({ !$0.kind.needed }).min(by: { Self.worth($0.kind, m.seed) < Self.worth($1.kind, m.seed) })?.kind { list.removeAll { $0.kind == k }; lost = Array((lost + [Lost(kind: k, day: m.day)]).suffix(4)); over = 270; nextLook = m.day + 1100; seen = true }
        else if m.day >= nextLook {
            var r = SplitMix64(seed: m.seed ^ UInt64(max(0, m.day))); nextLook = m.day + 50 + 110 * Double(r.nextFloat()); planned = nil; saving = false
            let busy = list.filter { !$0.open(m.day) }.count, room = limit - weight() * unit
            let can = VenueKind.allCases.filter { k in m.era >= k.facts.era && m.people >= k.facts.people && !list.contains { $0.kind == k } && !lost.contains { $0.kind == k && m.day - $0.day < 20 * 365.2425 } }.sorted { Self.worth($0, m.seed) > Self.worth($1, m.seed) }
            let free = hands, fits = can.filter { $0.facts.keep * unit <= room }, price = { (k: VenueKind) in free ? 0 : k.facts.keep * one * VenueKind.price }
            if let k = fits.first { if paid > 0.985, price(k) <= saved + 1e-6, busy < (m.people > 20_000 ? 2 : 1) { saved -= price(k); list.append(CityVenue(kind: k, begun: m.day)); seen = true } else { planned = k; saving = price(k) > saved } }
            keep = weight() * unit
        }
        if list.contains(where: { $0.open(m.day) && !$0.open(m.day - m.days) }) { seen = true }
        attraction = 100 * (1 - exp(-list.reduce(0) { $0 + $1.draw(m.day) } / 55)); visitors = (4 + 0.02 * m.people) * attraction / 100 * (1 + 0.05 * Double(m.era)); return seen
    }
}

/// One of these places as the city map shows it.
struct CityVenueSite: Equatable {
    var kind: VenueKind
    /// Day of the farming year (running on from year to year) on which building began.
    var begun: Double
    var worn = false
}
