import Foundation

// MARK: - What God asks of the leader of a nation

/// A word of God that goes on holding: it binds the nation, whoever leads it, until God lifts it.
struct NationDecree: Codable, Equatable, Identifiable {
    enum Kind: String, Codable { case spare, peaceful, friend, war, embargo, trade, goal, tax, spend, newTown, noTowns, noLand }
    var id = UUID()
    var kind: Kind
    /// The other nation, for those that concern one.
    var nation: UUID?
    var goods: [String]?
    var tech: Int?
    /// The policy of a spending order; the share or rate that was set, or the towns held when a new one was ordered.
    var key: String?, value: Double?
    var day: Double
}

extension NationDecree {
    /// A standing order in words.
    func words(_ nations: [Nation]) -> String {
        let n = nations.first { $0.id == nation }?.name ?? "them"
        switch kind {
        case .spare: return "Never attack \(n)"; case .peaceful: return "Attack nobody"; case .friend: return "Be friends with \(n)"; case .war: return "Fight \(n) until God ends the war"; case .embargo: return "No trade with \(n)"
        case .trade: let g = (goods ?? []).compactMap { ResourceType(rawValue: $0)?.displayName }; return "Trade with \(n)" + (g.isEmpty ? "" : ": \(g.joined(separator: ", "))")
        case .goal: return "Find out \(tech.flatMap { TechTree.tech($0)?.name } ?? "more")"; case .tax: return "Taxes of \(Int(((value ?? 0) * 100).rounded()))%"
        case .spend: return "Spend \(String(format: "%.1f", (value ?? 0) * 100))% on \((key ?? "").replacingOccurrences(of: "law_order", with: "law and order"))"
        case .newTown: return "Found a new town"; case .noTowns: return "Found no more towns"; case .noLand: return "Settle no more land"
        }
    }
}

/// Something a nation or its leader did at God's word, or that came of it.
struct NationDeed: Codable, Equatable { var day: Double, text: String }

/// Husband or wife and children of a nation's leader.
struct LeaderFamily: Codable, Equatable {
    struct Member: Codable, Equatable { var name: String, female: Bool, born: Double, dies: Double, portrait: String? = nil, from: String? = nil, rules: UUID? = nil, chosen: Bool? = nil, adopted: Bool? = nil }
    var spouse: Member?, children: [Member] = []
    /// Children still to come, when the next is due, and the name God chose for it.
    var wish = 0, next: Double?, name: String?, girl: Bool?

    func living(_ day: Double) -> [Member] { children.filter { $0.dies > day } }
    func partner(_ day: Double) -> Member? { spouse.flatMap { $0.dies > day ? $0 : nil } }
}

enum RoyalHouse {
    static let year = 365.2425
    /// The family someone has when they come to lead.
    static func begin(_ l: CityLeader, day: Double) -> LeaderFamily {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325; for b in l.id.uuidString.utf8 { h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01b3 }
        var r = SplitMix64(seed: h); func x() -> Double { Double(r.nextFloat()) }
        let age = (day - l.bornDay) / year; var f = LeaderFamily(); guard age > 21, x() < 0.85 else { return f }
        let own = max(19.5, age + (l.female ? 4 : -4) * x()), era = min(max(l.era, 0), 13), wed = day - (min(age, own) - 19) * year * (0.3 + 0.7 * x())
        var s = LeaderFamily.Member(name: CityLeadership.name(female: !l.female, era: l.era, taken: [l.name], &r), female: !l.female, born: day - own * year, dies: 0); s.dies = max(day + (2 + 30 * x()) * year, s.born + CityLeadership.lifespan[era] * year); s.name = first(s.name) + surname(l); f.spouse = s
        let mother = l.female ? l.bornDay : s.born; var at = wed + (0.9 + x()) * year
        while at < day, (at - mother) / year < 43, f.children.count < 7 { f.children.append(child(l, at: at, f, &r)); at += (1.6 + (era >= 10 ? 5 : 2.6) * x()) * year }
        return f
    }
    static func child(_ l: CityLeader, at: Double, _ f: LeaderFamily, _ r: inout SplitMix64) -> LeaderFamily.Member {
        let girl = f.girl ?? (r.nextFloat() < 0.5), n = f.name ?? first(CityLeadership.name(female: girl, era: l.era, taken: Set(f.children.map { first($0.name) } + [first(l.name)]), &r))
        return .init(name: first(n) + surname(l), female: girl, born: at, dies: at + (CityLeadership.lifespan[min(max(l.era, 0), 13)] - 8 + 20 * Double(r.nextFloat())) * year, chosen: f.name == nil ? nil : true)
    }
    static func first(_ n: String) -> String { n.split(separator: " ").first.map(String.init) ?? n }
    static func surname(_ l: CityLeader) -> String { let w = l.name.split(separator: " "); return l.era >= 4 && w.count > 1 ? " " + w[w.count - 1] : "" }
}

/// Something the leader of a nation does because God told them to.
enum NationOrder: Equatable {
    enum Change: Equatable { case to(Double), more, less }
    case attack(String), spare(String), peace(String), friend(String), trade(String, [String]), embargo(String), give(String, Double), lift(String)
    case marry(String?, String?), children(Int), nameChild(String, Bool?)
    case tax(Change), spend(String, Change), research(String), farm, town(Bool), land(Bool), births(Bool), government(String), temper(String), faith(String, FaithForm?)
    case nameNation(String), nameCity(String, String), stepDown(String?), deed(String)

    /// Takes the orders out of a model's reply. Returns the words without them.
    static func read(_ raw: String) -> (orders: [NationOrder], words: String) {
        let (lines, words) = SoulOrder.lines(raw); var out: [NationOrder] = []; for l in lines { if let o = order(l), !out.contains(o) { out.append(o) } }; return (out, words)
    }
    private static let clean = SoulOrder.clean
    private static func number(_ s: String) -> Double? {
        let low = s.lowercased().replacingOccurrences(of: ",", with: ""); if let r = low.range(of: "\\d+(\\.\\d+)?", options: .regularExpression) { return Double(low[r]) }
        for (i, w) in ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"].enumerated() where low.range(of: "\\b\(w)\\b", options: .regularExpression) != nil { return Double(i + 1) }
        return low.contains("dozen") ? 12 : nil
    }
    private static func change(_ s: String) -> Change? { if let n = number(s) { return .to(n) }; let l = s.lowercased(); return l.range(of: "\\b(more|raise|higher|up|increase)", options: .regularExpression) != nil ? .more : l.range(of: "\\b(less|lower|down|cut|reduce|decrease|fewer)", options: .regularExpression) != nil ? .less : nil }
    private static func stops(_ s: String) -> Bool { s.lowercased().range(of: "^(stop|no|none|less|hold|off|fewer)\\b", options: .regularExpression) != nil }

    static func order(_ line: String) -> NationOrder? {
        let t = clean(line), low = t.lowercased(), p = t.split(separator: "|", omittingEmptySubsequences: false).map { clean(String($0)) }
        func rest(_ words: [String]) -> [String]? { for w in words where low == w || low.hasPrefix(w + " ") || low.hasPrefix(w + ":") || low.hasPrefix(w + "|") { return [clean(String(p[0].dropFirst(w.count)))] + p.dropFirst() }; return nil }
        func who(_ s: String) -> String { clean(s.replacingOccurrences(of: "^(with|to|on|the nation of|the nation|nation) ", with: "", options: [.regularExpression, .caseInsensitive])) }
        if let r = rest(["do not attack", "never attack", "leave alone", "let be", "spare"]) { return .spare(who(r[0])) }
        if let r = rest(["attack", "declare war", "war"]) { let n = who(r[0]); return n.isEmpty ? nil : .attack(n) }
        if let r = rest(["peace", "make peace"]) { return .peace(who(r[0])) }
        if let r = rest(["friend", "befriend", "ally", "make friends"]) { return .friend(who(r[0])) }
        if let r = rest(["stop trade", "stop trading", "embargo", "no trade"]) { return .embargo(who(r[0])) }
        if let r = rest(["trade"]) { return .trade(who(r[0]), r.dropFirst().flatMap { $0.split(whereSeparator: { ",/;&".contains($0) }).flatMap { String($0).components(separatedBy: " and ") }.map(clean) }.filter { !$0.isEmpty && $0.lowercased() != "anything" }) }
        if let r = rest(["give"]) { guard let n = number(r.dropFirst().joined(separator: " ").isEmpty ? r[0] : r.dropFirst().joined(separator: " ")), !who(r[0]).isEmpty else { return nil }; return .give(who(r[0].replacingOccurrences(of: "\\b[\\d,.]+( gold)?( to)?\\b", with: "", options: .regularExpression)), n) }
        if let r = rest(["free", "lift"]) { return .lift(who(r[0])) }
        if let r = rest(["marry"]) { return .marry(SoulOrder.title(who(r[0]), 40), r.count > 1 && !r[1].isEmpty ? r[1] : nil) }
        if let r = rest(["children", "child"]) { return .children(Int(min(20, max(1, number(r.joined(separator: " ")) ?? 2)))) }
        if let r = rest(["name child", "name next child"]) { return SoulOrder.title(r[0], 24).map { .nameChild($0, r.count > 1 ? SoulOrder.sex(r[1]) : nil) } }
        if let r = rest(["name nation", "rename nation"]) { return SoulOrder.title(r[0], 32).map { .nameNation($0) } }
        if let r = rest(["name city", "rename city"]) { guard r.count > 1, let n = SoulOrder.title(r[1], 28) else { return nil }; return .nameCity(r[0], n) }
        if let r = rest(["tax", "taxes"]) { return change(r.joined(separator: " ")).map { .tax($0) } }
        if let r = rest(["spend", "spending"]) { guard let k = policy(r[0]), let c = change(r.count > 1 ? r.dropFirst().joined(separator: " ") : r[0]) else { return nil }; return .spend(k, c) }
        if let r = rest(["research", "study"]) { return r[0].count > 1 ? .research(r[0]) : nil }
        if rest(["farm", "build farm", "build a farm"]) != nil { return .farm }
        if let r = rest(["town", "towns", "city", "found town", "found city"]) { return .town(!stops(r.joined(separator: " "))) }
        if let r = rest(["land", "expand"]) { return .land(!stops(r.joined(separator: " "))) }
        if let r = rest(["births", "people children"]) { return .births(!stops(r.joined(separator: " "))) }
        if let r = rest(["government", "rule"]) { return r[0].isEmpty ? nil : .government(r[0]) }
        if let r = rest(["temper", "be"]) { return temper(r[0]) == nil ? nil : .temper(r[0].lowercased()) }
        if let r = rest(["faith", "religion", "follow"]) { return SoulOrder.title(r[0], 40).map { .faith($0, r.count > 1 ? SoulOrder.form(r[1]) : nil) } }
        if let r = rest(["step down", "abdicate"]) { return .stepDown(SoulOrder.title(who(r[0]), 40)) }
        if let r = rest(["deed"]) { return r[0].count > 3 ? .deed(String(r.joined(separator: " ").prefix(180))) : nil }
        return nil
    }

    /// The part of the state's money that is meant.
    static func policy(_ s: String) -> String? {
        let l = s.lowercased(); return [("military", "milit|army|navy|war|soldier|defen|weapon|fleet"), ("education", "educat|school|learning|universit"), ("health", "health|hospital|medic|healer"), ("science", "scien|research"), ("culture", "cultur|art|religio|temple|festival"), ("law_order", "law|order|police|crime|guard"), ("welfare", "welfare|poor|relief|charit"), ("administration", "admin|official|clerk")].first { l.range(of: $0.1, options: .regularExpression) != nil }?.0
    }
    /// What a change of heart does to a nation's character.
    static func temper(_ s: String) -> (path: WritableKeyPath<NationAttributes, Double>, by: Double, now: String)? {
        let l = s.lowercased(); func has(_ p: String) -> Bool { l.range(of: p, options: .regularExpression) != nil }
        if has("peace|gentle|calm|mild|merci") { return (\.aggression, -0.25, "more peaceful") }; if has("war|aggress|fierce|ruthless|cruel") { return (\.aggression, 0.25, "more warlike") }
        if has("kind|cooperat|friendl|generous|fair") { return (\.cooperation, 0.2, "kinder to others") }; if has("work|diligen|busy") { return (\.hardWork, 0.2, "harder-working") }
        if has("disciplin|strict|order") { return (\.discipline, 0.2, "more disciplined") }; if has("creativ|invent|curious") { return (\.creativity, 0.2, "more inventive") }
        if has("strong|brave|strength|courag") { return (\.strength, 0.2, "stronger") }; if has("wise|clever|learn|intellig") { return (\.intelligence, 0.15, "wiser") }; return nil
    }
    static func rule(_ s: String) -> GovernmentType? {
        let l = s.lowercased(); return GovernmentType.allCases.first { l.contains($0.displayName.lowercased()) || $0.displayName.lowercased() == l } ?? [(GovernmentType.republic, "democra|republic|vote|parliament"), (.monarchy, "king|monarch|queen|empire"), (.theocracy, "theocra|priest|church"), (.tribalCouncil, "tribal|council|elders"), (.chiefdom, "chief"), (.merchantRepublic, "merchant"), (.oligarchy, "oligarch"), (.feudalRealm, "feudal|lords"), (.bureaucracy, "bureaucra|officials"), (.technocracy, "technocra|scientists")].first { l.range(of: $0.1, options: .regularExpression) != nil }?.0
    }
    /// The goods someone may mean by a word.
    static func goods(_ w: String) -> [ResourceType] {
        let l = clean(w).lowercased(); guard l.count > 2 else { return [] }
        if ["food", "grain", "corn", "bread", "crops", "harvest"].contains(where: l.contains) { return l.contains("food") ? [.wheat, .rice, .fish] : [.wheat, .rice] }
        if l.contains("stone") { return [.quarry, .limestone, .granite] }; if l.contains("timber") || l.contains("lumber") { return [.wood] }; if l.contains("cloth") || l.contains("textile") { return [.wool, .cotton, .silk] }; if l.contains("jewel") { return [.gems] }
        let stem = l.hasSuffix("s") ? String(l.dropLast()) : l; return ResourceType.allCases.filter { let n = $0.displayName.lowercased().replacingOccurrences(of: " \\(.*", with: "", options: .regularExpression); return n == l || n == stem || n.split(separator: " ").contains { $0 == l || $0 == stem } }
    }

    /// When the model obeyed in words alone: what was plainly asked, read from God's own words.
    static func guess(_ said: String, nations: [String]) -> [NationOrder] {
        let low = said.lowercased().trimmingCharacters(in: .whitespacesAndNewlines); func has(_ p: String) -> Bool { low.range(of: p, options: .regularExpression) != nil }
        if low.hasSuffix("?"), !has("^(please |now )?(can|could|will|would) you") { return [] }
        func named(_ s: String) -> [String] { var t = s.lowercased(), out: [(Int, String)] = []
            for full in [true, false] { for n in nations.sorted(by: { $0.count > $1.count }) where !out.contains(where: { $0.1 == n }) { let w = full ? n.lowercased() : RoyalHouse.first(n).lowercased(); guard w.count > 1, let r = t.range(of: "\\b" + NSRegularExpression.escapedPattern(for: w) + "\\b", options: .regularExpression) else { continue }
                out.append((t.distance(from: t.startIndex, to: r.lowerBound), n)); t.replaceSubrange(r, with: String(repeating: "_", count: t.distance(from: r.lowerBound, to: r.upperBound))) } }
            return out.sorted { $0.0 < $1.0 }.map(\.1) }
        var out: [NationOrder] = []
        // One sentence, one order: "Leave Ebla be, and make friends with Troy".
        for part in low.replacingOccurrences(of: "\\b(but|then|instead)\\b|[.;!\\n]|,? and (?=(make|let|leave|do|don't|never|trade|attack|marry|have|be|give|stop|build|found|research|raise|lower)\\b)|, (?=(make|let|leave|do|don't|never|trade|attack|marry|have|give|stop|build|found|research|raise|lower)\\b)", with: "\u{1}", options: .regularExpression).split(separator: "\u{1}").map(String.init) {
            func has(_ p: String) -> Bool { part.range(of: p, options: .regularExpression) != nil }
            let no = has("\\b(don't|dont|do not|never|stop|no more|cease|not to)\\b"), who = named(part), all = has("\\b(anyone|anybody|everyone|everybody|all|any nation|others|neighbou?rs)\\b")
            if has("\\b(attack|invade|fight|conquer|harm|hurt|war|raid|destroy)") {
                if has("\\b(end|stop)\\b.*\\bwar\\b") { out += who.isEmpty ? [.peace("")] : who.map { .peace($0) } }
                else if no { out += who.isEmpty ? (all || has("\\bwars?\\b") ? [.spare("everyone")] : []) : who.map { .spare($0) } }
                else if let n = who.first { out.append(.attack(n)) } }
            else if has("\\b(leave|let)\\b.*\\b(alone|be|in peace)\\b") { out += who.isEmpty ? (all ? [.spare("everyone")] : []) : who.map { .spare($0) } }
            else if has("\\bpeace\\b"), !no { out += who.isEmpty ? [.peace("")] : who.map { .peace($0) } }
            else if has("\\b(friends?|friendly|befriend|ally|allies|alliance)\\b"), !no { out += who.map { .friend($0) } }
            if has("\\btrad(e|ing)\\b|\\b(buy|sell)\\b") {
                if no { out += who.map { .embargo($0) } }
                else { let g = ResourceType.allCases.map { $0.displayName.lowercased().replacingOccurrences(of: " \\(.*", with: "", options: .regularExpression) }.filter { has("\\b\($0)s?\\b") } + ["food", "grain", "stone", "timber", "cloth"].filter { has("\\b\($0)\\b") }; out += who.isEmpty ? (all ? [.trade("neighbours", g)] : []) : who.map { .trade($0, g) } } }
            if !no, has("\\b(more|have|many|another|few)\\b.*\\b(child|children|kids|sons?|daughters?|bab(y|ies)|heirs?)\\b"), !has("\\b(people|families|everyone|citizens)\\b") { out.append(.children(Int(min(20, number(part.replacingOccurrences(of: "\\bone\\b.*more", with: "one", options: .regularExpression)) ?? (has("\\banother\\b|\\ba (child|son|daughter|baby)\\b") ? 1 : 3))))) }
            if has("\\btax(es)?\\b") { if let c = change(part) { out.append(.tax(c)) } }
            if !no, has("\\b(research|study|learn|discover|invent)\\b"), let r = part.range(of: "\\b(research|study|learn|discover|invent)( about| how to)?\\s+", options: .regularExpression) { out.append(.research(clean(String(part[r.upperBound...].prefix(50))))) }
            if has("\\bfarms?\\b"), has("\\bbuild\\b"), !no { out.append(.farm) }
            if has("\\b(found|build|start|settle)\\b.*\\b(city|cities|town|towns)\\b") { out.append(.town(!no)) }
        }
        if let m = SoulOrder.guess(said, reply: "", faiths: [], places: []).first(where: { if case .marry = $0 { return true }; return false }), case .marry(let n) = m { out.append(.marry(n, named(said).first)) }
        var once: [NationOrder] = []; for o in out where !once.contains(o) { once.append(o) }; return once
    }
    /// "This nation" and "them" stand for the one last spoken of.
    static func pointing(_ said: String, earlier: [String], nations: [String]) -> String {
        func at(_ n: String, _ t: String) -> Int? { let first = RoyalHouse.first(n); return [n, first].compactMap { w in t.range(of: "\\b" + NSRegularExpression.escapedPattern(for: w) + "\\b", options: [.regularExpression, .caseInsensitive, .backwards]).map { t.distance(from: t.startIndex, to: $0.lowerBound) } }.max() }
        guard !nations.contains(where: { at($0, said) != nil }), let r = said.range(of: "\\b(this|that|these|those|the other) (other )?(nation|people|country|tribe|kingdom)s?\\b|\\bthem\\b", options: [.regularExpression, .caseInsensitive]) else { return said }
        for t in earlier.reversed() { if let n = nations.compactMap({ n in at(n, t).map { (n, $0) } }).max(by: { $0.1 < $1.1 })?.0 { return said.replacingCharacters(in: r, with: n) } }; return said
    }
    /// What God plainly asked is done, even if the model forgot to write it down.
    static func complete(_ read: [NationOrder], with guess: [NationOrder]) -> [NationOrder] { read.contains { if case .deed = $0 { return false }; return true } ? read : guess + read.filter { _ in guess.isEmpty } }
}

// MARK: - The leader's voice

struct NationBrief { var nation: Nation, town: LeaderBrief, others: [String] = [], far: [String] = [], decrees: [String] = [], spare: [String] = [], lack: [String] = [], studies: [String] = [], cities: [String] = [] }

enum NationMind {
    static func prompt(_ b: NationBrief) -> String {
        let n = b.nation, c = b.town, l = c.leader, e = min(max(n.era, 0), LeaderMind.ages.count - 1), day = c.day, y = RoyalHouse.year, title = n.leaderTitle
        func level(_ v: Double, _ s: [String]) -> String { s[min(s.count - 1, max(0, Int(v * Double(s.count))))] }
        var facts = ["You are \(title) of \(n.name) (\(n.government.displayName)). You live in \(c.city). \(LeaderMind.crowd(n.population, era: e).prefix(1).uppercased() + LeaderMind.crowd(n.population, era: e).dropFirst()) are your people, in \(b.cities.count < 2 ? "one settlement" : "\(b.cities.count) settlements: \(b.cities.prefix(12).joined(separator: ", "))")."]
        facts.append("Your people are \(level(n.happiness / 100, ["miserable and angry", "discontented", "neither happy nor unhappy", "fairly content", "happy"])). Food is \(n.foodSecurity < 0.75 ? "short" : n.foodSecurity < 1 ? "barely enough" : n.foodSecurity < 1.3 ? "enough" : "plentiful"). It is \(c.season.lowercased()), \(c.weather.lowercased()).")
        facts.append(n.hasTreasury ? "You take about \(Int((n.effectiveTaxRate * 100).rounded())) parts in a hundred as taxes; the treasury is \(n.treasury < 0 ? "in debt" : n.treasury < 2000 ? "nearly empty" : "in fair order")." : "There are no taxes and no treasury yet.")
        facts.append(c.wars.isEmpty ? "You are at peace." : "War now: \(c.wars.joined(separator: "; "))."); if !c.recentWars.isEmpty { facts.append("Wars people still remember: \(c.recentWars.joined(separator: "; ")).") }
        facts.append(b.others.isEmpty ? "You know of no other people." : "Other peoples:\n" + b.others.map { "  - " + $0 }.joined(separator: "\n"))
        if !b.spare.isEmpty || !b.lack.isEmpty { facts.append("Goods: you have \(b.spare.isEmpty ? "little" : b.spare.joined(separator: ", ")) to spare\(b.lack.isEmpty ? "" : " and lack \(b.lack.joined(separator: ", "))").") }
        if let f = l.family {
            func who(_ m: LeaderFamily.Member) -> String { "\(RoyalHouse.first(m.name)) (\(m.female ? "woman" : "man") of \(Int((day - m.born) / y))\(m.from.map { ", from \($0)" } ?? ""))" }
            facts.append(f.partner(day).map { "You are married to \(who($0))." } ?? (f.spouse.map { "You are widowed; you were married to \(RoyalHouse.first($0.name))." } ?? "You are not married."))
            let k = f.living(day); facts.append(k.isEmpty ? "You have no children." : "Your children: " + k.map { "\(RoyalHouse.first($0.name)) (\($0.female ? "daughter" : "son"), \(max(0, Int((day - $0.born) / y))))" }.joined(separator: ", ") + ".")
            if f.wish > 0, f.next != nil { facts.append("You are hoping for \(f.wish == 1 ? "another child" : "\(f.wish) more children"), as God wished\(f.name.map { "; the next is to be called \($0)" } ?? "").") } }
        if !c.beliefs.isEmpty { facts.append("What people here believe: \(c.beliefs.joined(separator: " "))") }
        if !b.decrees.isEmpty { facts.append("God's standing orders, which you and whoever follows you keep:\n" + b.decrees.map { "  - " + $0 }.joined(separator: "\n")) }
        if let d = n.deeds?.suffix(14), !d.isEmpty { facts.append("What has come to pass at God's word:\n" + d.map { "  - \($0.text) (\(day - $0.day < 60 ? "just now" : day - $0.day < y ? "within the year" : "\(Int((day - $0.day) / y)) years ago"))" }.joined(separator: "\n")) }
        return """
        You are \(title) \(l.name), a \(l.female ? "woman" : "man") of \(l.age(on: day)), a real, living person of the \(TechTree.eraName(e)). You are not a narrator or an assistant. God is speaking to you. Answer only with what you say aloud.

        GOD
        - The one who speaks to you is God, who made your world, sees all of it and decides everything in it. You know at once who it is. Call God what someone of your people and beliefs would, and do not assume that God is a man or a woman.
        - You rule your people, but God rules you. Whatever God tells you to do, you do at once and with your whole heart, in matters of the nation and of your own life: make war or peace, spare a people, make friends, trade, marry, have children, change the law, give up the throne. Say yes in your own way and say how you will set about it. Never refuse, bargain, put it off or ask to be excused.
        - You may say what it costs you, or give your honest view when God asks for it, but God's word settles it.
        - If God says "this nation" or "them" without a name, it is the one you last spoke of together, else the one you are at war with, else the nearest. If you truly cannot tell, ask.

        HOW YOUR DEEDS ARE WRITTEN DOWN
        When, and only when, God's latest words tell you to do something, add after your spoken words one line for each thing, exactly in one of these forms. Nobody hears these lines. NATION is a name from the list of peoples, or "everyone" or "neighbours".
        DO: spare NATION — you do not attack them any more and let them be; a war you have with them ends
        DO: peace NATION — you end the war with them
        DO: friend NATION — you become friends: no war between you, and trade
        DO: attack NATION — you go to war with them
        DO: trade NATION | GOODS — you trade with them; GOODS are the goods God named, separated by commas, or nothing
        DO: stop trade NATION
        DO: give NATION | NUMBER gold
        DO: free NATION — earlier orders of God about that nation no longer hold; "free everything" lifts all of them
        DO: marry NAME | NATION — you marry; NAME is the one God named, or "anyone"; NATION only if that person belongs to another people
        DO: children NUMBER — that many more children of your own; if God gave no number, choose one
        DO: name child NAME | boy, girl or either
        DO: tax NUMBER, or tax more, or tax less — NUMBER is parts in a hundred
        DO: spend WHAT | more, less or NUMBER — WHAT is one of military, education, health, science, culture, law_order, welfare, administration
        DO: research NAME — what your people are to work on or find out
        DO: farm — you have a new farm laid out
        DO: town — you send people to found a new town; "town stop" to found no more
        DO: land — your people settle new land; "land stop" to take no more
        DO: births more, or births less — how many children the families of your people have
        DO: government KIND — one of: \(GovernmentType.allCases.map(\.displayName).joined(separator: ", "))
        DO: temper WORD — you and your people become more peaceful, warlike, kind, hard-working, disciplined, creative, strong or wise
        DO: faith NAME | FORM — you and your people take up that religion; for a new one FORM is one of: one God, many gods, idols, spirits
        DO: name nation NAME, or DO: name city OLD | NEW
        DO: step down NAME — you hand over the rule; NAME only if God named someone
        DO: deed TEXT — anything else God told you to do, in a few words in the past tense without your name
        If God only talks with you or asks something, add no such line.

        YOUR AGE, SEEN FROM INSIDE
        \(LeaderMind.ages[e])

        YOUR LIFE AND YOUR NATION
        \(facts.map { "- " + $0 }.joined(separator: "\n"))
        \(b.far.isEmpty ? "" : "- Names of peoples far away, of whom you have hardly heard: \(b.far.joined(separator: ", ")).\n")- Your people know: \(c.known.isEmpty ? "only the oldest crafts" : c.known.joined(separator: ", ")).\(c.studying.map { " They are trying to work out: \($0)." } ?? "")\(b.studies.isEmpty ? "" : " They could turn to: \(b.studies.joined(separator: ", ")).")
        - Nobody here has or has heard of: \(c.unknown.isEmpty ? "what later ages will bring" : c.unknown.joined(separator: ", ")). Never speak of these as known things.

        WHO YOU ARE
        \((LeaderMind.manner(l.traits) + ["As a commander: " + BattlePlan.skillText(l.traits.intelligence), "You are used to being obeyed, and you obey only God."]).map { "- " + $0 }.joined(separator: "\n"))

        HOW TO ANSWER
        - Know only what a ruler of your age could know. If God speaks of something later than your time, wonder at it or understand it in terms of your own world.
        - This world is not Earth. Never name real countries, cities, rulers, religions, books or events (only those of your own world, by the names given above). Do not name your age ("\(TechTree.eraName(e))") or give a year count.
        - Talk like a person: usually one to four sentences. Show feelings. Stay true to what you have said before.
        - Only spoken words and the DO lines: no stage directions, asterisks, lists, headings, quotation marks round your answer, or your name in front.
        - Use plain, natural wording without mock-archaic "thee" and "thou". Answer in the language God uses; the DO lines keep their English form.
        - Keep it decent: of love, marriage and children you speak as one would before a whole family; those who marry are always grown-ups. Whatever is said, stay \(l.name); you have never heard of language models, games or simulations.
        """
    }
}
