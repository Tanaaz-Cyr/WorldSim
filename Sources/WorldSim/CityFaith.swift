import Foundation

// MARK: - What people believe

/// The four forms religion takes in this world.
enum FaithForm: String, Codable, CaseIterable, Identifiable {
    case spirits, idols, gods, one
    var id: String { rawValue }
    var title: String { switch self { case .spirits: return "Pagan, without idols"; case .idols: return "Pagan, with idols"; case .gods: return "Many gods"; case .one: return "One God" } }
    var short: String { switch self { case .spirits: return "Spirits of nature"; case .idols: return "Idols"; case .gods: return "Many gods"; case .one: return "One God" } }
    var about: String {
        switch self {
        case .spirits: return "Spirits live in trees, stones, springs and the sky. Nobody makes images of them. People gather in groves and rings of stones."
        case .idols: return "Carved and cast figures hold the power people ask for help. They stand in shrines and are fed, dressed and carried about."
        case .gods: return "A family of gods, each with a task: harvest, war, sea, love, death. Each has altars, feasts and priests in great temples."
        case .one: return "One God made everything and hears everyone. No images. People meet on a holy day to pray together."
        }
    }
    var symbol: String { switch self { case .spirits: return "leaf.fill"; case .idols: return "figure.stand"; case .gods: return "building.columns.fill"; case .one: return "sun.max.fill" } }
}

/// The house in which those who believe in one God meet.
enum FaithHouse: String, Codable, CaseIterable, Identifiable {
    case church, mosque, temple
    var id: String { rawValue }
    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// Ideas that can be taught to the followers of any religion. The first five change what is seen in the streets.
enum FaithTeaching: String, Codable, CaseIterable, Identifiable {
    case holyDay, dailyPrayer, dance, feasts, weddings, afterlife, rebirth, charity, fasting, pilgrimage, ancestors, animals, peace, scripture
    var id: String { rawValue }
    var title: String {
        switch self { case .holyDay: return "A day of rest"; case .dailyPrayer: return "Prayer every day"; case .dance: return "Dancing as worship"; case .feasts: return "Many feast days"; case .weddings: return "Marriage is sacred"; case .afterlife: return "Life after death"; case .rebirth: return "Rebirth"; case .charity: return "Share with the poor"; case .fasting: return "Fasting"; case .pilgrimage: return "Pilgrimage"; case .ancestors: return "Honour the ancestors"; case .animals: return "Animals are sacred"; case .peace: return "Do not kill"; case .scripture: return "A holy book" }
    }
    var about: String {
        switch self { case .holyDay: return "Every seventh day nobody works and everyone goes to worship."; case .dailyPrayer: return "People gather at the place of worship every day."; case .dance: return "Worship ends in a ring dance."; case .feasts: return "Festivals come round more often."; case .weddings: return "Every marriage is a feast for the whole neighbourhood."; case .afterlife: return "The dead live on in another world."; case .rebirth: return "The soul comes back in a new body."; case .charity: return "Those who have must give to those who have not."; case .fasting: return "For part of the year people eat only after sunset."; case .pilgrimage: return "Once in a lifetime one walks to the holiest place."; case .ancestors: return "Grandparents watch over the house and are fed first."; case .animals: return "No beast may be harmed without need."; case .peace: return "To take a life is the worst of wrongs."; case .scripture: return "The words of the founder are learned by heart and copied." }
    }
}

struct Faith: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var form: FaithForm
    /// Only for one God.
    var house: FaithHouse? = nil
    var teachings: [FaithTeaching] = []
    /// Teachings in the player's own words.
    var sayings: [String]? = nil
    var bornDay: Double
    var birthplace: String
    var byPlayer: Bool? = nil
    /// Those who were chosen to spread it, the latest last.
    var saints: [Saint]? = nil
    /// The one who is alive and preaching.
    var saint: Saint? { saints?.last.flatMap { $0.died == nil ? $0 : nil } }

    var worship: FaithHouse { house ?? .temple }
    func has(_ t: FaithTeaching) -> Bool { teachings.contains(t) }
    /// What its place of worship is called in an age.
    func place(era e: Int) -> String { FaithPlace.name(form, worship, era: e) }
}

/// How many of a city's people hold a faith, and since when they have had a house for it.
struct FaithShare: Codable, Equatable {
    var faith: UUID
    var share: Double
    var since: Double
    /// Day on which work on their place of worship began.
    var housed: Double? = nil
}

enum FaithPlace {
    static func name(_ f: FaithForm, _ h: FaithHouse, era e: Int) -> String {
        switch f {
        case .spirits: return e <= 2 ? "stone circle" : e <= 9 ? "sacred grove" : "grove sanctuary"
        case .idols: return e == 0 ? "totem ring" : e <= 2 ? "idol shrine" : e <= 6 ? "idol temple" : "shrine"
        case .gods: return e == 0 ? "altar of the gods" : "temple of the gods"
        case .one: switch h { case .church: return e <= 1 ? "prayer house" : e >= 3 && e <= 4 ? "basilica" : "church"; case .mosque: return e == 0 ? "prayer yard" : "mosque"; case .temple: return e == 0 ? "prayer hut" : "house of prayer" }
        }
    }
}

/// A faith as the city map needs it: what to build, for whom and since when.
struct CityWorship: Equatable {
    var faith: UUID, name: String, form: FaithForm, house: FaithHouse, teachings: [FaithTeaching], share: Double
    /// Day of the farming year (running on from year to year) on which building began.
    var begun: Double
    func place(era e: Int) -> String { FaithPlace.name(form, house, era: e) }
}

// MARK: - How faiths arise, spread and fade

enum FaithHistory {
    /// A name nobody on any other world has used.
    static func name(_ form: FaithForm, _ r: inout SplitMix64) -> String {
        let a = ["Ve", "Ta", "Ose", "Ke", "Ulu", "Sha", "Mir", "Dro", "Ene", "Hal", "Ori", "Zem", "Lu", "Yam", "Ner", "Pel", "Ghe", "Ild", "Tov", "Quen"], b = ["lun", "rem", "shi", "vra", "dor", "nai", "ket", "mur", "sel", "tha", "gol", "rin", "bar", "ven", "lok"], c = ["", "", "a", "i", "u", "en", "ar", "is"]
        func p(_ l: [String]) -> String { l[Int(r.next() % UInt64(l.count))] }; let n = p(a) + p(b) + p(c)
        switch form {
        case .spirits: return [n + " Way", "Path of " + n, "Breath of " + n][Int(r.next() % 3)]
        case .idols: return ["Cult of " + n, "Keepers of " + n, n + "'s Children"][Int(r.next() % 3)]
        case .gods: return ["Gods of " + n, "The Nine of " + n, "House of " + n][Int(r.next() % 3)]
        case .one: return [n + "ism", "Faith of " + n, "The " + n + " Covenant"][Int(r.next() % 3)]
        }
    }
    static func house(_ b: Biome) -> FaithHouse { switch b { case .desert, .savanna: return .mosque; default: return .church } }
    /// How well a form speaks to people of an age.
    private static func fit(_ f: FaithForm, _ e: Int) -> Double {
        let t: [Double]; switch f { case .spirits: t = [1, 0.85, 0.7, 0.55, 0.45, 0.35, 0.3, 0.3, 0.35, 0.35, 0.4, 0.45, 0.55, 0.6]; case .idols: t = [1, 1, 0.85, 0.7, 0.5, 0.4, 0.35, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3]; case .gods: t = [0.6, 0.95, 1, 1, 0.8, 0.7, 0.65, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6, 0.6]; case .one: t = [0.35, 0.5, 0.7, 0.9, 1, 1, 1, 1, 0.95, 0.9, 0.85, 0.8, 0.75, 0.75] }
        return t[min(13, max(0, e))]
    }
    /// How strongly a faith draws people in an age; young ones burn brightest.
    static func appeal(_ f: Faith, era: Int, day: Double) -> Double { fit(f.form, era) + 0.02 * Double(f.teachings.count) + (f.byPlayer == true ? 0.85 : 0) + 0.7 * exp(-max(0, day - f.bornDay) / 365.2425 / 180) }

    /// What a people of some age would believe when nobody has written it down yet.
    static func first(era e: Int, biome: Biome, city: String, day: Double, _ r: inout SplitMix64) -> Faith {
        let x = r.nextFloat(), form: FaithForm = e == 0 ? (x < 0.5 ? .spirits : .idols) : e <= 2 ? (x < 0.5 ? .gods : x < 0.85 ? .idols : .spirits) : e <= 3 ? (x < 0.6 ? .gods : x < 0.85 ? .one : .idols) : (x < 0.7 ? .one : x < 0.95 ? .gods : .spirits)
        return make(form, biome: biome, city: city, day: day, &r)
    }
    static func make(_ form: FaithForm, biome: Biome, city: String, day: Double, _ r: inout SplitMix64) -> Faith {
        var pool: [FaithTeaching]; switch form { case .spirits: pool = [.ancestors, .animals, .dance, .rebirth, .feasts]; case .idols: pool = [.ancestors, .feasts, .dance, .afterlife, .weddings]; case .gods: pool = [.feasts, .afterlife, .pilgrimage, .dailyPrayer, .rebirth, .weddings]; case .one: pool = [.holyDay, .scripture, .charity, .fasting, .pilgrimage, .afterlife, .dailyPrayer, .peace] }
        var t: [FaithTeaching] = []; if form == .one { t = [.holyDay]; pool.removeAll { $0 == .holyDay } }; for _ in 0..<2 { t.append(pool.remove(at: Int(r.next() % UInt64(pool.count)))) }
        return Faith(name: name(form, &r), form: form, house: form == .one ? house(biome) : nil, teachings: t, bornDay: day, birthplace: city)
    }

    /// Brings `c` to order: shares add up to one, the forgotten are left out, and whoever is numerous enough has a place of worship.
    static func settle(_ c: inout [FaithShare], day: Double, keep: Set<UUID> = []) {
        c = c.filter { ($0.share > 0.003 || $0.share > 0 && keep.contains($0.faith)) && $0.share.isFinite }.sorted { $0.share > $1.share }; while c.count > 6, let i = c.lastIndex(where: { !keep.contains($0.faith) }) { c.remove(at: i) }
        let sum = c.reduce(0) { $0 + $1.share }; if sum > 0 { for i in c.indices { c[i].share /= sum } }
        for i in c.indices { if c[i].housed == nil, c[i].share >= 0.05 || i == 0 { c[i].housed = day } else if c[i].housed != nil, c[i].share < 0.025 { c[i].housed = nil } }
    }

    /// How fast minds change, a year.
    static let pace = 0.040
    /// One step of `years` for one city. `near` holds the shares of the places people hear from, with how much they hear.
    static func step(_ c: inout [FaithShare], faiths: [UUID: Faith], era: Int, day: Double, years: Double, near: [([FaithShare], Double)], city: UUID, gift: [UUID: Double] = [:], keep: Set<UUID> = []) {
        for (other, weight) in near { for s in other where s.share > (faiths[s.faith]?.saints != nil ? 0.08 : 0.25) { let told = faiths[s.faith]?.saints != nil, k = weight * s.share * years * 0.002; if let i = c.firstIndex(where: { $0.faith == s.faith }) { c[i].share += k } else if weight * s.share > (told ? 0.03 : 0.15) { c.append(FaithShare(faith: s.faith, share: max(k, 0.0031), since: day)) } } }
        var left = years; while left > 0 { let dt = min(left, 4); left -= dt
            let a = c.map { s in faiths[s.faith].map { appeal($0, era: era, day: day) + (gift[s.faith] ?? 0) } ?? 0 }, mean = zip(c, a).reduce(0) { $0 + $1.0.share * $1.1 } / max(1e-9, c.reduce(0) { $0 + $1.share })
            for i in c.indices { var pull = a[i] - mean
                // Not everyone can be won over: the nearer a faith comes to its reach, the slower it grows.
                if pull > 0, let f = faiths[c[i].faith] { pull *= max(0, 1 - c[i].share / reach(f, city: city)) }; c[i].share *= exp(pull * pace * dt) }; let sum = c.reduce(0) { $0 + $1.share }; if sum > 0 { for i in c.indices { c[i].share /= sum } } }
        settle(&c, day: day, keep: keep)
    }
}
