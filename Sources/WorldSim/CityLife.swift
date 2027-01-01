import Foundation
import SwiftUI

// MARK: - The life of anyone in the street

/// What the city knows about someone who has been clicked on.
struct CitySomeone: Equatable {
    var key: UInt64, female: Bool, child: Bool, elder: Bool, era: Int
    /// Metres from head to foot, and how far along childhood a child is (0…1).
    var height: Float, growth: Float
    var trade: CityTrade?, title: String
    var schooled = false, umbrella = false
    /// From the front door to work, in metres; 0 when they work about the town.
    var walk: Float = 0
    var hours = ""
    /// The parent a child is out with, or the children who go about with a grown-up.
    var parent: UInt64?, parentFemale = false, parentTrade: CityTrade?
    var children: [Child] = []
    /// What others around here do for a living: a partner, both parents, an earlier job.
    var around: [CityTrade] = []
    struct Child: Equatable { var key: UInt64, female: Bool, growth: Float }
}

/// What has happened in the city and its country, for the lives of its people.
struct CityPlace {
    struct War { var enemy: String, start: Double, end: Double?, won: Bool? }
    var id = UUID(), name = "", nation = "", founded = 0.0, era = 0, wealth = 2.0, taxed = false, schools = false, water = false
    var leader: String?, leaderSince: Double?, captured: Double?, wars: [War] = [], expectancy: Double?
}

struct CityLife {
    struct Event: Identifiable, Equatable { var id = 0; var day: Double, text: String, mark: String }
    struct Kin { var name: String, female: Bool, born: Double, dies: Double, trade: CityTrade? }
    private(set) var who: CitySomeone
    let name: String, born: Double, dies: Double
    let mother: Kin, father: Kin, siblings: Int
    private(set) var partner: Kin?, married: Double?, children: [Kin] = []
    let traits: [String], pastimes: [String], belongings: [String], health: String, schooling: String, home: String
    private(set) var events: [Event] = []
    static let year = 365.2425

    func age(_ day: Double) -> Int { max(0, Int((min(day, dies) - born) / Self.year)) }

    // MARK: Words of each age

    private static func bucket(_ e: Int) -> Int { e == 0 ? 0 : e <= 3 ? 1 : e <= 6 ? 2 : e <= 8 ? 3 : e <= 10 ? 4 : 5 }
    private static let pastime: [[String]] = [
        ["carving bone", "telling stories by the fire", "painting with ochre", "playing a bone flute", "collecting shells", "wrestling", "swimming", "tracking animals", "threading beads"],
        ["playing the lyre", "board games", "wrestling", "listening to storytellers", "festival dances", "fishing", "keeping bees", "singing", "dice", "growing herbs"],
        ["dancing at fairs", "playing the fiddle", "archery", "chess", "singing in the choir", "embroidery", "skittles", "dice at the inn", "keeping pigeons", "walking to other towns"],
        ["reading aloud", "playing the violin", "card games", "theatre", "letter writing", "gardening", "horse races", "sketching", "country dances", "coffee houses"],
        ["football", "the cinema", "knitting", "cycling", "reading novels", "listening to the radio", "brass band music", "gardening", "dance halls", "photography"],
        ["running", "video games", "cooking", "football", "travel photography", "hiking", "streaming series", "yoga", "cycling", "playing the guitar", "restoring old furniture", "gardening"]]
    private static let games: [[String]] = [
        ["climbing trees", "throwing stones at a mark", "swimming", "catching lizards", "listening to stories by the fire"], ["knucklebones", "hide and seek", "swimming", "racing in the lanes", "minding the lambs"], ["tag around the well", "climbing trees", "leapfrog", "feeding the hens", "paddling in the stream"],
        ["marbles", "rolling a hoop", "flying kites", "skipping", "hide and seek"], ["football in the street", "comics", "skipping", "collecting cards", "the Saturday matinée"], ["football", "drawing", "building bricks", "swimming", "computer games", "dinosaurs"]]
    private static let owned: [[String]] = [
        ["a flint knife", "a fur blanket", "a necklace of shells", "a carved bone needle", "a waterskin", "a fire drill", "a basket", "an amulet"],
        ["a bronze brooch", "an oil lamp", "a loom", "two goats", "a clay storage jar", "a wool cloak", "a household shrine", "a set of scales", "a donkey"],
        ["a pewter cup", "a feather bed", "a carved chest", "a cow", "an iron pot", "a silver ring", "a good knife", "a spinning wheel", "a dozen hens"],
        ["a pocket watch", "a shelf of books", "a teapot of fine china", "a writing desk", "a horse", "a framed portrait", "a clock", "a fiddle"],
        ["a bicycle", "a radio set", "a sewing machine", "a wristwatch", "a gramophone", "a camera", "a Sunday suit", "an allotment"],
        ["a mobile phone", "a bicycle", "a small car", "a laptop", "a cat", "a dog", "a coffee machine", "a record collection"]]
    private static let character = ["patient", "stubborn", "generous", "quick-tempered", "cheerful", "shy", "curious", "proud", "careful", "restless", "witty", "loyal", "talkative", "thrifty", "dreamy", "brave", "tidy", "superstitious", "kind", "ambitious"]
    private static let homes: [[String]] = [
        ["a hut shared with kin", "a round hut by the path", "a hut of hides and branches"], ["a mud-brick house", "two rooms around a courtyard", "a small stone house"], ["a timber-framed house", "a cottage with a garden", "a room above the workshop"],
        ["a town house", "rented rooms on the second floor", "a brick cottage"], ["a terraced house", "a flat near the works", "a tenement flat"], ["a flat", "a small family house", "a shared flat", "a flat with a balcony"]]
    private static func times(_ b: Int) -> [(from: Double, to: Double, text: String, mark: String)] {
        switch b {
        case 0: return [(7, 12, "Learned to make fire without help", "flame"), (9, 16, "Walked for nine days to trade shells for flint", "figure.walk"), (14, 30, "Came through a fever that took several neighbours", "cross.case"), (16, 40, "Faced a wolf at the edge of the camp, and has the scar to show for it", "pawprint"), (18, 50, "Went hungry through a long winter", "snowflake"), (20, 55, "Helped to raise a new hut for a young family", "house"), (30, 60, "Is asked to settle quarrels between families", "person.3")]
        case 1: return [(6, 12, "Nearly drowned, and was pulled out by a passer-by", "drop"), (10, 20, "Saw a great festival procession for the first time", "sparkles"), (16, 40, "Travelled to a neighbouring city with a pack train", "figure.walk"), (18, 50, "Lost most of the household's stores in a fire", "flame"), (20, 50, "Recovered from a long illness and gave thanks at the temple", "cross.case"), (25, 60, "Added a room to the house", "house"), (22, 55, "Won a dispute over a boundary wall", "building.columns")]
        case 2: return [(6, 12, "Broke an arm falling out of an apple tree", "bandage"), (12, 25, "Went on a pilgrimage", "figure.walk"), (16, 45, "Survived a sickness that closed the market for a season", "cross.case"), (18, 50, "Lived through a year of failed harvests", "leaf"), (20, 50, "Was admitted to the guild fellowship", "person.3"), (25, 60, "Bought a strip of land outside the town", "map"), (20, 55, "Lost a month's earnings to thieves on the road", "exclamationmark.triangle")]
        case 3: return [(6, 12, "Was given a first book", "book"), (12, 25, "Saw a travelling theatre and talked of nothing else for weeks", "theatermasks"), (16, 45, "Recovered from smallpox", "cross.case"), (18, 50, "Moved to better rooms", "house"), (20, 50, "Travelled by coach to a distant city", "figure.walk"), (25, 60, "Paid off an old family debt", "checkmark.seal"), (20, 55, "Spoke up at a meeting about the price of bread", "megaphone")]
        case 4: return [(6, 12, "Had a first ride on a train", "tram"), (12, 25, "Won a medal at the school sports day", "medal"), (16, 45, "Was off work for a month with pneumonia", "cross.case"), (18, 50, "Joined a strike for shorter hours", "megaphone"), (20, 50, "Spent a week by the sea", "beach.umbrella"), (25, 60, "Had electric light put in", "lightbulb"), (20, 55, "Moved to a house with running water", "house")]
        default: return [(6, 12, "Learned to swim", "figure.pool.swim"), (12, 20, "Played in a school band", "music.note"), (18, 30, "Spent a summer travelling with friends", "airplane"), (18, 45, "Ran a first half-marathon", "figure.run"), (20, 50, "Recovered from a knee operation", "cross.case"), (25, 60, "Moved to a bigger flat", "house"), (22, 55, "Took an evening course and passed with distinction", "graduationcap"), (20, 60, "Adopted a stray cat", "pawprint")]
        }
    }
    private static let marries: [Double] = [18, 18, 18, 18, 19, 20, 21, 22, 22, 22, 22, 23, 27, 29], families: [Double] = [5.5, 5.5, 5.2, 5, 5.2, 5, 5, 5, 4.8, 4.2, 2.8, 2.2, 1.7, 1.5], early: [Double] = [0.42, 0.40, 0.38, 0.36, 0.36, 0.34, 0.32, 0.32, 0.30, 0.22, 0.10, 0.03, 0.007, 0.004]

    // MARK: Made from the person

    private static func roll(_ key: UInt64, _ salt: UInt64) -> SplitMix64 { var s = SplitMix64(seed: key ^ (salt &* 0xD1B5_4A32_D192_ED03)); return SplitMix64(seed: s.next()) }
    private static func childAge(_ growth: Float, _ key: UInt64) -> Double { var r = roll(key, 7); return 5.2 + Double(growth) * 6.6 + Double(r.nextFloat()) * 0.8 }
    private static func given(_ female: Bool, _ era: Int, _ key: UInt64, _ family: String) -> String { var r = roll(key, 3); let first = CityLeadership.name(female: female, era: 0, taken: [], &r); return family.isEmpty ? first : first + " " + family }
    private static func family(_ era: Int, _ key: UInt64) -> String { guard era >= 4 else { return "" }; var r = roll(key, 5); return String(CityLeadership.name(female: true, era: era, taken: [], &r).split(separator: " ").last ?? "") }
    private static func lasts(_ era: Int, from age: Double, _ r: Double, _ p: CityPlace) -> Double { let m = max(CityLeadership.lifespan[era], (p.expectancy ?? 0) * 0.9), s = 9.0; return max(age + 0.3, m + s * log(-log(max(1e-6, 1 - r * 0.999)) + exp((age - m) / s))) }
    private static func craft(_ t: CityTrade) -> Bool { [.knapper, .tanner, .basketMaker, .potter, .weaver, .dyer, .miller, .baker, .smith, .carpenter, .mason, .cobbler, .printer, .mechanic].contains(t) }
    private static func study(_ t: CityTrade) -> Bool { [.teacher, .clerk, .scientist, .healer, .technician, .scribe, .priest].contains(t) }
    private static func an(_ s: String) -> String { ("aeiou".contains(s.lowercased().first ?? "x") ? "an " : "a ") + s.lowercased() }

    init(_ w: CitySomeone, _ place: CityPlace, day: Double) {
        who = w; let e = min(13, max(0, w.era)), b = Self.bucket(e), y = Self.year; var rng = Self.roll(w.key, 1); func r() -> Double { Double(rng.nextFloat()) }
        func pick(_ l: [String], _ n: Int) -> [String] { var l = l, o: [String] = []; for _ in 0..<min(n, l.count) { o.append(l.remove(at: min(l.count - 1, Int(r() * Double(l.count))))) }; return o }
        let oldest = w.children.map { Self.childAge($0.growth, $0.key) }.max() ?? 0
        let age = w.child ? Self.childAge(w.growth, w.key) : max(oldest + Self.marries[e] + 1 + 6 * r(), w.elder ? 51 + 13 * r() : 18.5 + 27 * pow(r(), 1.2)); let b0 = day - age * y; born = b0
        let out = Self.lasts(e, from: age, r(), place); dies = b0 + out * y
        // A child out with a parent has that parent's name.
        let own = w.parent ?? w.key, line = Self.family(e, own); name = Self.given(w.female, e, w.key, line)
        func kin(_ f: Bool, _ key: UInt64, older: Double, trade: CityTrade?) -> Kin { let a = age + older; return Kin(name: Self.given(f, e, key, line), female: f, born: b0 - older * y, dies: b0 - older * y + Self.lasts(e, from: max(older + 0.8, 0), Double(SplitMix64.first(key)), place) * y, trade: trade ?? (a > 12 ? w.around.first : nil)) }
        let mk = w.parent != nil && w.parentFemale ? w.parent! : own &+ 0x51, fk = w.parent != nil && !w.parentFemale ? w.parent! : own &+ 0x52, ma = 19 + 12 * r(), pa = ma + 6 * r()
        var m = kin(true, mk, older: ma, trade: w.parent != nil && w.parentFemale ? w.parentTrade : w.around.first), f = kin(false, fk, older: pa, trade: w.parent != nil && !w.parentFemale ? w.parentTrade : w.around.dropFirst().first)
        if w.parent != nil { m.dies = max(m.dies, day + 9 * y); f.dies = max(f.dies, day + 9 * y) }; mother = m; father = f
        siblings = max(0, Int(Self.families[e] * (0.4 + 1.1 * r()) - 0.6))
        traits = pick(Self.character, 3); pastimes = pick(w.child ? Self.games[b] : Self.pastime[b], 2); home = pick(Self.homes[b], 1)[0]
        belongings = (w.umbrella ? ["an umbrella"] : []) + pick(w.child ? [["a carved animal", "a clay marble", "a rag doll"], ["knucklebones", "a wooden horse", "a clay doll"], ["a spinning top", "a hobby horse", "a rag doll"], ["a hoop and stick", "a set of marbles", "a wooden doll"], ["a tin soldier", "a skipping rope", "a teddy bear"], ["a football", "a tablet", "a box of building bricks"]][b] : Self.owned[b], w.umbrella ? 1 : 2)
        health = pick(age < 14 ? ["In good health", "Small for the age, but never ill", "Always has a cold", "Full of energy"] : age < 45 ? ["In good health", "Strong and rarely ill", "Aching back from work", "Weak chest in winter", "Limps slightly since a fall"] : ["Stiff knees, otherwise well", "Failing eyesight", "In good health for the age", "Short of breath", "Sleeps badly"], 1)[0]
        let t = w.trade, learned = t.map(Self.study) ?? false
        schooling = w.child ? (w.schooled ? (e < 9 ? "Goes to lessons, nine to two" : "At school, nine to two") : (e == 0 ? "Learns by watching the grown-ups" : "No lessons; helps at home"))
            : e == 0 ? "Taught by the elders" : e < 9 ? (learned ? (e < 4 ? "Trained in the temple school" : "Latin school and college") : e < 6 ? "Cannot read" : r() < 0.35 + 0.1 * Double(e - 6) ? "Learned to read at home" : "Signs with a cross") : e < 11 ? (learned ? "Training college" : "Elementary school, left at \(e == 9 ? 11 : 14)") : learned ? "University degree" : r() < 0.5 ? "Secondary school" : "Vocational school"

        // Family of their own.
        var log: [Event] = []; func add(_ at: Double, _ text: String, _ mark: String) { if at > b0 - 1, at < dies || mark == "leaf.fill" { log.append(Event(day: at, text: text, mark: mark)) } }; func on(_ a: Double) -> Double { b0 + a * y }
        let partnerKey = w.key &+ 0x91; var wed = Self.marries[e] + r() * (e < 10 ? 7 : 9); if oldest > 0 { wed = min(wed, age - oldest - 1) }
        if oldest > 0 || r() < 0.87, wed < out {
            let pf = !w.female, older = (pf ? -1.0 : 1) * r() * 5; var p = Kin(name: Self.given(pf, e, partnerKey, line), female: pf, born: b0 - older * y, dies: 0, trade: w.around.dropFirst(2).first); p.dies = p.born + Self.lasts(e, from: wed + max(older, 0) + 2, r(), place) * y; partner = p; married = on(wed)
            let maiden = e >= 4 ? Self.given(pf, e, partnerKey, Self.family(e, partnerKey)) : p.name
            add(on(wed), "Married \(maiden)" + (p.trade.map { ", \(Self.an($0.title(era: e)))" } ?? ""), "heart.fill")
            var at = wed + 0.9 + r(), n = Int(Self.families[e] * (0.5 + r()) + 0.3); let fixed = w.children.map { (Self.childAge($0.growth, $0.key), $0) }; let end = min(out, (w.female ? 41 : 41 + older), (p.dies - b0) / y)
            for (a, c) in fixed { children.append(Kin(name: Self.given(c.female, e, c.key, line), female: c.female, born: day - a * y, dies: day + 60 * y, trade: nil)) }
            while n > 0, at < end { n -= 1; let bd = on(at); if !children.contains(where: { abs($0.born - bd) < 1.3 * y }) { let k = w.key &+ UInt64(0x200 + n), girl = r() < 0.5, lost = r() < Self.early[e]; children.append(Kin(name: Self.given(girl, e, k, line), female: girl, born: bd, dies: bd + (lost ? 0.1 + 4 * r() * r() : Self.lasts(e, from: 6, r(), place)) * y, trade: nil)) }; at += 1.6 + 2.6 * r() }
            children.sort { $0.born < $1.born }
            for (i, c) in children.enumerated() { let first = c.name.split(separator: " ").first.map(String.init) ?? c.name; add(c.born, "\(c.female ? "Daughter" : "Son") \(first) born" + (i == 0 ? ", the first child" : ""), "figure.and.child.holdinghands"); if c.dies < c.born + 6 * y { add(c.dies, "Lost \(first), aged \(max(0, Int((c.dies - c.born) / y)) == 0 ? "under a year" : "\(Int((c.dies - c.born) / y))")", "leaf.fill") } }
            if p.dies < dies { add(p.dies, "\(p.name.split(separator: " ").first ?? "") died after \(max(1, Int((p.dies - on(wed)) / y))) years of marriage", "leaf.fill") }
        }
        // Birth, parents, learning and work.
        let here = b0 >= place.founded, newcomer = here && !w.child && w.parent == nil && r() < (e > 8 ? 0.35 : 0.15), came = 15 + 12 * r()
        add(b0, here && !newcomer ? "Born in \(place.name), \(siblings == 0 ? "an only child" : siblings == 1 ? "one of two children" : "one of \(siblings + 1) children")" : newcomer ? "Born in a village some days' walk from \(place.name)" : "Born before \(place.name) was founded", "star.fill")
        if newcomer, came < age { add(on(came), "Came to \(place.name) to look for work", "figure.walk") } else if !here { add(place.founded, "Came with the founders of \(place.name)", "flag.fill") }
        for p in [m, f] where p.dies < dies && p.dies > b0 { add(p.dies, "\(p.female ? "Mother" : "Father") \(p.name.split(separator: " ").first ?? "") died", "leaf.fill") }
        let school = e >= 9 || (w.child ? w.schooled : learned); if school { add(on(e >= 9 ? 6 : 7), e < 9 ? "Sent to lessons" : "Started school", "book") }
        if let t {
            let job = w.title, start: Double
            if e == 0 { start = 11 + 3 * r(); add(on(6 + 2 * r()), "Began to help the family find food", "basket"); add(on(start), "Counted among the grown-ups, and known since as \(Self.an(job))", "hammer.fill") }
            else if learned, e >= 9 { start = e >= 11 ? 21 + 3 * r() : 18 + 2 * r(); add(on(18), e >= 11 ? "Went to university" : "Won a place at the training college", "graduationcap.fill"); add(on(start), "First post as \(Self.an(job))", "briefcase.fill") }
            else if Self.craft(t) { start = 13 + 2 * r(); let master = Self.given(r() < 0.3, e, w.key &+ 0x77, e >= 4 ? Self.family(e, w.key &+ 0x77) : ""); add(on(start), "Apprenticed to \(master)", "hammer"); add(on(start + 5 + 2 * r()), e >= 10 ? "Qualified as \(Self.an(job))" : "Finished the apprenticeship and began to work as \(Self.an(job))", "hammer.fill") }
            else { start = e >= 11 ? 17 + 2 * r() : 13 + 2 * r(); let before = w.around.last.map { $0 == t ? nil : $0 } ?? nil; if let q = before, r() < 0.5, age > start + 4 { add(on(start), "First work, helping \(Self.an(q.title(era: e)))", "hammer"); add(on(start + 2 + 3 * r()), "Became \(Self.an(job))", "briefcase.fill") } else { add(on(start), "Started work as \(Self.an(job))", "briefcase.fill") } }
            if r() < 0.45 { add(on(start + 12 + 10 * r()), e == 0 ? "Began to teach the young what there is to know of the work" : Self.craft(t) ? (e < 10 ? "Opened a workshop of their own" : "Was put in charge of the workshop") : t == .farmer || t == .herder ? "Took over the family's land" : "Was put in charge of others at work", "arrow.up.circle.fill") }
        }
        // What the times brought.
        var lot = Self.times(b); for _ in 0..<(w.child ? 2 : 4) { let q = lot.remove(at: min(lot.count - 1, Int(r() * Double(lot.count)))), a = q.from + (q.to - q.from) * r(); add(on(a), q.text, q.mark) }
        for q in place.wars { let a = (q.start - b0) / y; guard a > 4, q.start < dies else { continue }
            let served = !w.child && a > 17 && a < 45 && r() < (w.female ? 0.08 : 0.35); add(q.start, served ? "Called up when war broke out with \(q.enemy)" : "War broke out with \(q.enemy)", "shield.fill")
            if let end = q.end, end > q.start { add(end, served ? (q.won == true ? "Came home from the war, victorious" : "Came home from the war") : "The war with \(q.enemy) ended" + (q.won.map { $0 ? " in victory" : " in defeat" } ?? ""), "shield") } }
        if let c = place.captured, c > on(4) { add(c, "\(place.name) was taken, and came under the rule of \(place.nation)", "flag.fill") }
        if let l = place.leader, let s = place.leaderSince, s > on(5) { add(s, "\(l) became leader of \(place.name)", "person.crop.circle.badge.checkmark") }
        if out > 20 { add(dies, "Died, aged \(Int(out))", "leaf.fill") } else { add(dies, "Died young, aged \(Int(out))", "leaf.fill") }
        settle(log)
    }
    private mutating func settle(_ l: [Event]) { events = l.filter { $0.day <= dies }.sorted { $0.day < $1.day }; for i in events.indices { events[i].id = i } }

    /// The same person in the city as it has become: grown up, or in other work.
    mutating func carry(on w: CitySomeone, day: Double) {
        let old = who; who = w; who.key = old.key; who.parent = old.parent; who.parentFemale = old.parentFemale; who.parentTrade = old.parentTrade; who.children = old.children; who.around = old.around; who.schooled = old.schooled; if old.child, w.child { who.height = max(old.height, w.height) }
        if let t = w.trade, t != old.trade { settle(events + [Event(day: day, text: "\(old.child ? "Started work as" : "Took up work as") \(Self.an(w.title))", mark: "briefcase.fill")]) }
    }
}
private extension SplitMix64 { static func first(_ k: UInt64) -> Float { var s = SplitMix64(seed: k), t = SplitMix64(seed: s.next()); return t.nextFloat() } }

/// Who is being followed, shared by the city view (which knows where they are) and the card beside them (which knows the date).
final class CityFollowed: ObservableObject {
    static let shared = CityFollowed()
    struct Now: Equatable { var title: String, doing: String, place: String }
    @Published private(set) var who: CitySomeone?
    @Published private(set) var now = Now(title: "", doing: "", place: "")
    private(set) var life: CityLife?
    /// Asked of the city view: to let go, or to show someone who has grown up as a grown-up.
    var letGo = false, grownUp = false
    private var known: [UInt64: CityLife] = [:], city: UUID?

    func begin(_ w: CitySomeone, _ n: Now) { letGo = false; grownUp = false; life = nil; now = n; who = w }
    func update(_ n: Now) { if n != now { now = n } }
    func carry(on w: CitySomeone, _ n: Now) { grownUp = false; pending = w; now = n }
    private var pending: CitySomeone?
    func end() { letGo = false; grownUp = false; pending = nil; if who != nil { who = nil; life = nil } }
    /// The life of whoever is followed, as of today.
    func story(_ place: CityPlace, day: Double) -> CityLife? {
        guard let w = who else { return nil }; if city != place.id || known.count > 400 { known = [:]; city = place.id }
        // Someone met again is the same person, unless their time has passed.
        if life == nil { if let l = known[w.key], day < l.dies, l.who.child == w.child, !l.who.child || l.age(day) < 14 { life = l } else { let n = known[w.key] == nil ? w : { var q = w; q.key = w.key &+ UInt64(max(0, day)); return q }(); life = CityLife(n, place, day: day) } }
        if let p = pending { life?.carry(on: p, day: day); pending = nil }
        if let l = life { known[w.key] = l; if day >= l.dies { letGo = true } else if l.who.child, l.age(day) >= 14 { grownUp = true } }
        return life
    }
}

// MARK: - The card beside them

struct CityPersonCard: View {
    let place: CityPlace, day: Double, clock: String
    @ObservedObject var followed = CityFollowed.shared

    var body: some View {
        if followed.who != nil, let l = followed.story(place, day: day) { card(l) }
    }
    private func label(_ s: String) -> some View { Text(s).font(.system(size: 8.2, weight: .bold, design: .rounded)).tracking(1.25).foregroundColor(Theme.faint) }
    private func line(_ k: String, _ v: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) { Text(k).font(.system(size: 9.6, weight: .semibold, design: .rounded)).foregroundColor(Theme.faint).frame(width: 66, alignment: .leading); Text(v).font(.system(size: 10.6, weight: .semibold, design: .rounded)).foregroundColor(Theme.text).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 0) }
    }
    private func up(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
    private func kin(_ p: CityLife.Kin, _ e: Int) -> String { let a = Int((min(day, p.dies) - p.born) / CityLife.year); return p.name + (p.dies <= day ? ", died aged \(a)" : ", \(a)" + (p.trade.map { a > 13 ? " · \($0.title(era: e).lowercased())" : "" } ?? "")) }

    private func card(_ l: CityLife) -> some View {
        let e = l.who.era, dead = day >= l.dies, age = l.age(day), sex = l.who.child ? (l.who.female ? "girl" : "boy") : l.who.female ? "woman" : "man", kids = l.children.filter { $0.born <= day }, past = l.events.filter { $0.day <= day }
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l.name).font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                    Text("\(up(sex)) · \(age) years old · \(l.who.child ? (l.who.schooled ? "pupil" : "child") : l.who.title.lowercased())").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundColor(Theme.cyan).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 2)
                Button { followed.end(); followed.letGo = true } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .heavy)).foregroundColor(Theme.dim).frame(width: 22, height: 22).background(Circle().fill(Color.white.opacity(0.10))).contentShape(Circle()) }.buttonStyle(.plain).help("Stop following")
            }
            HStack(alignment: .top, spacing: 7) {
                Circle().fill(dead ? Theme.faint : Theme.green).frame(width: 7, height: 7).padding(.top, 4)
                VStack(alignment: .leading, spacing: 1) { Text(dead ? "Died in \(civilYearLabel(elapsedDays: l.dies)), aged \(age)" : up(followed.now.doing)).font(.system(size: 11.5, weight: .bold, design: .rounded)).foregroundColor(Theme.text).fixedSize(horizontal: false, vertical: true)
                    if !dead { Text("\(clock) · \(followed.now.place)").font(.system(size: 9.4, weight: .medium, design: .rounded)).foregroundColor(Theme.dim) } }
                Spacer(minLength: 0)
            }.padding(8).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
            ScrollView(.vertical, showsIndicators: true) { details(l, e, age, kids, past).padding(.trailing, 6) }
        }
        .padding(11).frame(width: 292).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(red: 0.03, green: 0.045, blue: 0.08).opacity(0.86))).overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
    }
    func details(_ l: CityLife, _ e: Int, _ age: Int, _ kids: [CityLife.Kin], _ past: [CityLife.Event]) -> some View {
        VStack(alignment: .leading, spacing: 4.5) {
            label("ABOUT")
            line("Born", "\(civilYearLabel(elapsedDays: l.born)), \(age) years ago")
            if let t = l.who.trade { line("Work", l.who.title + (l.who.walk > 5 ? ", \(Int((l.who.walk / 10).rounded()) * 10) m from home" : ", all over town")); if !l.who.hours.isEmpty { line("Hours", l.who.hours) }; line("Earns", String(format: "about %.1f gold a day", place.wealth * CityPersonCard.pay(t))) }
            line("Schooling", l.schooling); line("Home", up(l.home)); line("Height", String(format: "%.0f cm", l.who.height * 100)); line("Health", l.health)
            line("Character", up(l.traits.joined(separator: ", "))); line("Likes", up(l.pastimes.joined(separator: ", "))); line("Owns", up(l.belongings.joined(separator: ", ")))
            label("FAMILY").padding(.top, 5)
            if let p = l.partner, let m = l.married, m <= day { line(p.female ? "Wife" : "Husband", kin(p, e)) } else if !l.who.child { line("Partner", "Not married") }
            ForEach(Array(kids.enumerated()), id: \.offset) { _, c in line(c.female ? "Daughter" : "Son", kin(c, e)) }
            line("Mother", kin(l.mother, e)); line("Father", kin(l.father, e)); line("Siblings", l.siblings == 0 ? "None" : "\(l.siblings)")
            label("LIFE SO FAR").padding(.top, 5)
            ForEach(past.reversed()) { v in
                HStack(alignment: .top, spacing: 7) { Image(systemName: v.mark).font(.system(size: 9.5)).foregroundColor(Theme.amber).frame(width: 15, height: 14)
                    VStack(alignment: .leading, spacing: 0) { Text(v.text).font(.system(size: 10.6, weight: .semibold, design: .rounded)).foregroundColor(Theme.text).fixedSize(horizontal: false, vertical: true); Text(civilYearLabel(elapsedDays: v.day) + (v.day > l.born + 300 ? " · aged \(Int((v.day - l.born) / CityLife.year))" : "")).font(.system(size: 9, weight: .medium, design: .rounded)).foregroundColor(Theme.faint) }; Spacer(minLength: 0) }
            }
        }
    }
    /// What a trade brings in against the average.
    static func pay(_ t: CityTrade) -> Double {
        switch t { case .trader, .shopkeeper: return 1.5; case .scientist, .healer, .technician: return 1.7; case .scribe, .priest, .clerk, .teacher, .printer: return 1.35; case .smith, .mason, .carpenter, .mechanic, .police: return 1.2; case .farmer, .herder, .gatherer, .fisher, .hunter, .woodcutter: return 0.8; case .porter, .waterCarrier, .washer, .sweeper, .courier: return 0.65; default: return 1 }
    }
}

extension CityPlace {
    init(city c: City, nation n: Nation?, layout: CityMapLayout, wars history: [CivWarRecord], era e: Int, wealth w: Double) {
        id = c.id; name = c.name; nation = n?.name ?? "its people"; founded = c.foundedDay; era = e; wealth = max(0.2, w); taxed = n?.hasTreasury ?? false; water = layout.waterKind > 0; leader = c.leader?.name; leaderSince = c.leader?.tookOfficeDay; captured = c.lastCapturedDay; expectancy = n?.lifeExpectancy
        let i = c.ownerIndex; wars = history.filter { $0.attackerIndex == i || $0.defenderIndex == i }.suffix(40).map { War(enemy: $0.attackerIndex == i ? $0.defenderName : $0.attackerName, start: $0.startDay, end: $0.endDay, won: $0.winnerIndex.map { $0 == i }) }
    }
}
