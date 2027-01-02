import SwiftUI
import simd

// MARK: - Someone in the street to whom God has spoken

/// A person of a city who is remembered because the player has talked with them: their life, what was said, and what they did about it.
struct CitySoul: Codable {
    var key: UInt64, life: CityLife
    var talk: [LeaderWord] = []
    /// The religion they were brought up in or came to, and since when they have been spreading it.
    var faith: UUID?, preaches: Double?, won = 0.0
    /// What they have told God about themselves.
    var secret: String?
    /// The name God chose for a child that is not expected yet.
    var nextChild: ChildName?
    var journey: Journey?
    /// True for those who came from another city.
    var moved = false
    /// Grows with every change to their life.
    var stamp = 0

    struct ChildName: Codable, Equatable { var name: String, female: Bool? }
    /// Away from home: on the road to another city, or gone into the wild for good.
    struct Journey: Codable, Equatable { var day: Double, from: String, to: UUID?, place: String, people: String, arrives: Double, ran: Bool, party = 1 }

    var persuasion: Double { var r = SplitMix64(seed: key ^ 0x5065_7273); return 0.25 + 0.35 * Double(r.nextFloat()) + (life.traits.contains("talkative") || life.traits.contains("witty") ? 0.12 : 0) + (life.traits.contains("shy") ? -0.12 : 0) + (life.traits.contains("kind") || life.traits.contains("brave") ? 0.08 : 0) }
    func preaching(_ day: Double) -> Bool { preaches != nil && journey == nil && day < life.dies }
    func wild(_ day: Double) -> Bool { journey.map { $0.to == nil } ?? false }
}

/// A place in a city that someone has left for good.
struct CityGone: Codable, Equatable { var key: UInt64, day: Double }

/// Someone who came from another city, as the streets need them.
struct CityGuest: Equatable { var key: UInt64, born: Double, dies: Double, female: Bool, child: Bool, scan: String, skin: SIMD4<Float>, hair: SIMD4<Float>, build: Float }

// MARK: - What God asks

/// Something a person does because God told them to.
enum SoulOrder: Equatable {
    case leave, join(String), preach(String, FaithForm?), secret(String), nameChild(String, Bool?), marry(String?), act(String), deed(String), wear(String), takeOff(String), gather(String), centre

    /// What can be seen at once: the word the model uses, the movements, and what it is called.
    static let acts: [String: (clips: [String], doing: String, seconds: Float)] = [
        "kneel": (["Kneel"], "kneeling before God", 40), "pray": (["Pray", "Kneel"], "praying", 60), "bow": (["Bow"], "bowing to God", 24), "praise": (["Hail", "Pray"], "praising God with raised arms", 40),
        "dance": (["Jig"], "dancing for God", 45), "clap": (["Clap"], "clapping", 25), "cheer": (["Hooray", "Cheer"], "cheering", 25), "sit": (["Sit"], "sitting down as God asked", 60),
        "wait": (["Idle", "Look"], "waiting where God told them to", 90), "look": (["Look"], "looking around", 30), "bless": (["Bless"], "blessing the people", 40)]

    /// Takes the orders out of a model's reply: lines of the form `DO: …`. Returns the words without them.
    static func read(_ raw: String) -> (orders: [SoulOrder], words: String) { let (l, words) = lines(raw); var out: [SoulOrder] = []; for x in l { if let o = order(x), !out.contains(o) { out.append(o) } }; return (out, words) }
    static func lines(_ raw: String) -> (lines: [String], words: String) {
        var out: [String] = [], s = raw
        s = s.replacingOccurrences(of: "(?s)<think(ing)?>.*?</think(ing)?>", with: "", options: [.regularExpression, .caseInsensitive]); if let r = s.range(of: "</think>", options: .caseInsensitive) { s = String(s[r.upperBound...]) }
        let pattern = "[\\[\\(`*_#\\-• \\t]*\\bDO[*_]*[ \\t]*[:：][*_]*[ \\t]*([^\\n]+)"
        while let r = s.range(of: pattern, options: .regularExpression) {
            let line = String(s[r]), body = line.drop { $0 != ":" && $0 != "：" }.dropFirst(); out.append(String(body)); s.removeSubrange(r)
        }
        return (out, s.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    static func clean(_ s: String) -> String { s.trimmingCharacters(in: CharacterSet(charactersIn: " \t\"“”'‘’`*_[]().,;:<>|")) }
    private static func order(_ line: String) -> SoulOrder? {
        let t = clean(line), low = t.lowercased(); func rest(_ words: [String]) -> String? { for w in words where low == w || low.hasPrefix(w + " ") || low.hasPrefix(w + ":") { return clean(String(t.dropFirst(w.count))) }; return nil }
        if rest(["leave", "run away", "flee"]) != nil { return .leave }
        if let r = rest(["join"]) { return .join(r) }
        if let r = rest(["preach", "spread"]) { let p = r.split(separator: "|", maxSplits: 1).map { clean(String($0)) }; guard let n = p.first, let name = title(n, 40) else { return nil }; return .preach(name, p.count > 1 ? form(p[1]) : nil) }
        if let r = rest(["secret", "reveal"]) { return r.count > 3 ? .secret(String(r.prefix(300))) : nil }
        if let r = rest(["name child", "name the child", "name next child", "name"]) { let p = r.split(separator: "|", maxSplits: 1).map { clean(String($0)) }; guard let n = p.first, let name = title(n, 24) else { return nil }; return .nameChild(name, p.count > 1 ? sex(p[1]) : nil) }
        if let r = rest(["wear", "put on", "change into", "change clothes", "dress in"]) { return .wear(String(r.prefix(120))) }
        if let r = rest(["take off", "remove"]) { return .takeOff(String(r.prefix(120))) }
        if let r = rest(["marry"]) { return .marry(title(r.replacingOccurrences(of: "^(with|to) ", with: "", options: [.regularExpression, .caseInsensitive]), 24)) }
        if rest(["go to the middle", "go to middle", "go to the center", "go to the centre", "go to center", "go to centre", "go to the square"]) != nil { return .centre }
        if let r = rest(["gather", "call together", "invite"]) { return .gather(subject(r)) }
        if let r = rest(["act"]) { let w = r.lowercased(); return acts.keys.first { w.hasPrefix($0) }.map { .act($0) } }
        if let r = rest(["deed"]) { return r.count > 3 ? .deed(String(r.prefix(160))) : nil }
        return acts[low] != nil ? .act(low) : nil
    }
    static func form(_ s: String) -> FaithForm? { let w = s.lowercased(); return w.range(of: "\\bone\\b", options: .regularExpression) != nil ? .one : w.contains("many") || w.contains("gods") ? .gods : w.contains("idol") ? .idols : w.contains("spirit") || w.contains("nature") ? .spirits : nil }
    static func sex(_ s: String) -> Bool? { let w = s.lowercased(); return w.contains("girl") || w.contains("daughter") || w.contains("female") ? true : w.contains("boy") || w.contains("son") || w == "male" ? false : nil }
    /// A name that can stand in a book: letters only, not too long.
    static func title(_ s: String, _ most: Int) -> String? {
        let l = String(s.unicodeScalars.filter { CharacterSet.letters.contains($0) || CharacterSet.nonBaseCharacters.contains($0) || " -'’".unicodeScalars.contains($0) }).split(separator: " ").joined(separator: " ").prefix(most).trimmingCharacters(in: .whitespaces)
        guard l.count > 1, !["none", "nobody", "anyone", "someone", "unknown", "any", "the name", "name"].contains(l.lowercased()) else { return nil }; return l.prefix(1).uppercased() + l.dropFirst()
    }

    /// What is to be spoken about, in a few words; God, if nothing else was said.
    static func subject(_ s: String) -> String { let t = clean(s).replacingOccurrences(of: "^((the )?(people|everyone|everybody|others)( |$))?(and )?(to )?((talk|speak|tell them) )?(about )?", with: "", options: [.regularExpression, .caseInsensitive]); let c = clean(String(t.prefix(60))); return ["", "me", "him", "her", "it", "them", "topic", "god", "the lord"].contains(c.lowercased()) ? "God" : c }
    /// What God plainly asked is done, even if the model forgot to write it down.
    static func complete(_ read: [SoulOrder], with guess: [SoulOrder]) -> [SoulOrder] {
        if read.isEmpty { return guess }; var out = read
        for g in guess { switch g {
            case .gather: if !out.contains(where: { if case .gather = $0 { return true }; return false }) { out.removeAll { $0 == .centre }; out.append(g) }
            case .centre: if !out.contains(where: { switch $0 { case .gather, .centre, .leave, .join: return true; default: return false } }) { out.append(g) }
            case .marry(let n): if let k = out.firstIndex(where: { if case .marry = $0 { return true }; return false }) { if out[k] == .marry(nil), n != nil { out[k] = g } } else { out.append(g) }
            default: break } }
        return out
    }

    /// When the model obeyed in words alone: what was asked, read from God's own words.
    static func guess(_ said: String, reply: String, faiths: [String], places: [String]) -> [SoulOrder] {
        let low = said.lowercased().trimmingCharacters(in: .whitespacesAndNewlines); func has(_ p: String) -> Bool { low.range(of: p, options: .regularExpression) != nil }
        func after(_ p: String) -> String? { guard let r = said.range(of: p, options: [.regularExpression, .caseInsensitive]) else { return nil }; return String(said[r.upperBound...]) }
        // A question is no order, unless it is a polite one; nor is "do not".
        if low.hasSuffix("?"), !has("^(please |now )?(can|could|will|would) you|what is your (deepest |darkest |biggest )?secret|(do|have) you .*secret") { return [] }; if has("\\b(don't|do not|never|stop)\\b") { return [] }
        var out: [SoulOrder] = []
        // Calling others together, or going where everyone can be met.
        let many = "(people|everyone|everybody|others|neighbou?rs|them|all|crowd|friends|folk|townsfolk|villagers|citizens|men and women|as many)", calls = has("\\b(gather|assemble|invite|summon|bring|call)\\b[a-z ,']*\\b\(many)\\b"), middle = has("\\b(city|town|village|camp|tribe)?('s)? ?(cent(er|re)|square|market ?place)\\b|\\b(middle|heart) of (the |your )?(city|town|village|camp)"), speaks = has("\\b(talk|speak|preach|tell|teach)\\b[a-z ,']*\\b(to|\(many))\\b|\\b(talk|speak|preach) (about|of)\\b")
        if calls || middle && speaks { let t = after("\\b(about|preach|word of)\\s+")?.split(whereSeparator: { ".,!?;\n".contains($0) }).first.map(String.init) ?? "God"; out.append(.gather(subject(t.replacingOccurrences(of: " (to|in|at|and|so|until|then|there|everywhere)\\b.*$", with: "", options: [.regularExpression, .caseInsensitive])))) }
        else if middle, has("\\b(go|walk|run|come|head|stand|wait)\\b") { out.append(.centre) }
        let together = !out.isEmpty
        if has("\\b(marry|wed)\\b|\\bget married\\b|\\btake\\b.*\\b(wife|husband)\\b") {
            let skip: Set<String> = ["the", "a", "an", "someone", "somebody", "another", "her", "him", "them", "your", "that", "this", "any", "anyone", "whoever", "now", "today", "at", "as", "to", "with", "i", "god", "me", "my"]
            let n = after("\\b(marry|wed|married to|take)\\s+")?.split(whereSeparator: { ".,!?;\n ".contains($0) }).map(String.init) ?? []; out.append(.marry(n.first.flatMap { skip.contains($0.lowercased()) ? n.first?.lowercased() == "the" && n.count > 1 ? title(n[1], 24) : nil : title($0, 24) }))
        }
        if !together, has("\\bjoin\\b.*\\b(tribe|people|nation|city|clan|village|town)\\b") || places.contains(where: { has("\\b(join|go to|move to|live with|live in)\\b.*" + NSRegularExpression.escapedPattern(for: $0.lowercased())) }) { out.append(.join(places.first { low.contains($0.lowercased()) } ?? "")) }
        else if !together, has("\\brun away\\b|\\bflee\\b|\\bleave (this|the|your) (city|town|village|tribe|place|people)\\b") { out.append(.leave) }
        if has("\\b(spread|preach)\\b") { if let f = faiths.first(where: { low.contains($0.lowercased()) }) { out.append(.preach(f, nil)) } else if let r = after("(religion|faith|belief)( of| called| named)?\\s+"), let n = r.split(whereSeparator: { ",.!?;\n".contains($0) }).first.flatMap({ title(String($0).replacingOccurrences(of: "^(of|called|named) ", with: "", options: .regularExpression).replacingOccurrences(of: " (to|in|among|across|everywhere|around|throughout|from|and)\\b.*$", with: "", options: .regularExpression), 30) }), n.split(separator: " ").count < 5 { out.append(.preach(n, form(low))) } else if !together, let f = faiths.first { out.append(.preach(f, nil)) } }
        if has("\\bsecret"), !reply.isEmpty { out.append(.secret(String(reply.prefix(240)))) }
        if has("\\b(name|call)\\b.*\\b(child|baby|son|daughter|boy|girl)\\b|\\b(child|baby|son|daughter)\\b.*\\b(name|named|call|called)\\b") {
            let skip: Set<String> = ["Name", "Call", "Your", "The", "Next", "Child", "Son", "Daughter", "Baby", "God", "You", "When", "If", "Boy", "Girl", "It", "Him", "Her", "And", "Must", "Shall", "Will", "Please", "My"]
            let words = said.split { !$0.isLetter && $0 != "-" && $0 != "'" }.map(String.init), n = words.enumerated().last { $0.element.first?.isUppercase == true && !skip.contains($0.element) }?.element ?? after("(call|name)( (him|her|it|them)| your next (child|son|daughter|baby)| the (child|baby))?\\s+")?.split(whereSeparator: { !$0.isLetter }).first.map(String.init)
            if let n = n.flatMap({ title($0, 24) }), !skip.contains(n) { out.append(.nameChild(n, has("daughter|girl") ? true : has("\\b(son|boy)\\b") ? false : nil)) }
        }
        // Clothes: what to take off, and what to put on.
        func list(_ p: String) -> String? { guard let r = low.range(of: p, options: .regularExpression), let t = low[r.upperBound...].split(whereSeparator: { ".!?;\n".contains($0) }).first else { return nil }; return String(t).replacingOccurrences(of: ",?\\s*\\b(and |then )*(then|put on|wear|take off|remove|change into|dress in|show|tell|come|go|so that|because|for me|before|when|if|as)\\b.*$", with: "", options: .regularExpression) }
        if has("\\b(take|taking) (your |the |that |all your )?[a-z \\-]{2,40} off\\b"), let r = low.range(of: "\\btake [a-z \\-]{2,50}? off\\b", options: .regularExpression) { out.append(.takeOff(String(low[r].dropFirst(5).dropLast(4)))) }
        else if let t = list("\\b(take off|remove|get rid of)\\s+"), !t.isEmpty, !t.contains("secret") { out.append(.takeOff(t)) }
        if let r = low.range(of: "\\bput (your|the|that|a|an|some) [a-z \\-]{2,40}? on\\b", options: .regularExpression) { out.append(.wear(String(low[r].dropFirst(4).dropLast(3)))) }
        else if let t = list("\\b(put on|wear|dress (yourself )?in|change (in)?to|get (dressed )?into|change your (clothes|outfit|dress|garments) (in)?to)\\s+"), !t.isEmpty { out.append(.wear(t)) }
        else if has("\\b(change|switch|swap)\\b.*\\b(clothes|clothing|outfit|dress|garments|attire)\\b|\\bget changed\\b|\\bchange yourself\\b") { out.append(.wear("something else")) }
        for (w, p) in [("dance", "\\bdance\\b"), ("kneel", "\\bkneel\\b"), ("pray", "\\bpray\\b"), ("bow", "\\bbow\\b"), ("sit", "\\bsit\\b"), ("clap", "\\bclap\\b"), ("cheer", "\\bcheer\\b")] where has(p) { out.append(.act(w)); break }
        return out
    }
}

/// What the streets show of an order.
enum SoulTask: Equatable { case go(run: Bool, doing: String), act([String], String, Float), speak(Float), dress(CityCloset), lacks(String), gather(SoulGathering), wed(SoulWedding) }

/// What is being typed to someone in the street, whose answer is awaited, and what they have been told to do before the eyes of the player.
final class SoulTalk: ObservableObject {
    static let shared = SoulTalk()
    @Published var draft = ""
    @Published var waiting: Set<UInt64> = []
    @Published var trouble: [UInt64: String] = [:]
    /// True while the conversation is open: whoever is followed stands still and listens.
    @Published var open = false
    /// For the city view: things to do, in turn, and someone to look for.
    var tasks: [(UInt64, SoulTask)] = [], wanted: (key: UInt64, until: Double)?
    /// Who was picked from the list of people: the conversation opens as soon as they are followed.
    var greet: UInt64?
    /// Gatherings and weddings, which go on whether or not anyone is followed; what the city window tells of them; and the wish to be there.
    var calls: [(UInt64, SoulTask)] = [], attend = false
    @Published var happening: CityHappening?
    /// True while one of those who take part is followed: time goes at its natural pace then.
    @Published var watching = false
    /// Everyone in the streets of the open city, the nearest to someone first; and where news from the streets goes.
    var near: ((UInt64) -> [CitySomeone])?, tell: (([SoulReport], [SoulMemory]) -> Void)?
}

// MARK: - Their voice

struct SoulBrief { var soul: CitySoul, place: LeaderBrief, faith: Faith?, faiths: [String] = [], peoples: [(people: String, place: String)] = [], singles: [String] = [], doing = "", at = "" }

enum SoulMind {
    private static let hidden = ["You once took food from a neighbour's store in a hungry time, and let someone else be blamed.", "You are afraid of the dark, and have never told anyone.", "You buried something precious near your home and can no longer find the place.", "You sing when nobody is near, and dream of singing before everyone.", "You once got lost for two days and told everyone it had been a long errand.",
        "You cannot stand your best friend's cooking and have praised it for years.", "You broke an heirloom of the family and said the wind had done it.", "You once saw a stranger in need on the road and walked on; it still keeps you awake.", "You have been putting a little aside, and nobody at home knows of it.", "You are not sure that you are good at your work, and live in fear of being found out.",
        "You let your brother take the punishment for something you did.", "You have always wanted to leave and see what lies beyond the horizon.", "You talk to someone who has died, every evening, when you are alone.", "You found something valuable on the road, and never looked for its owner.", "You won a contest long ago by cheating, and are still praised for it.", "You once wished aloud that a rival would fall ill, and then it happened."]
    private static let small = ["You have a hiding place nobody knows, with your best finds in it.", "You let the animals out and said that they had got out by themselves.", "You are afraid of the big dog down the lane.", "You gave your supper to a stray animal for many days.", "You broke a pot and hid the pieces.", "You cannot swim, and told your friends that you can."]
    static func secret(_ s: CitySoul) -> String { var r = SplitMix64(seed: s.key ^ 0x5EC2E7); let l = s.life.who.child ? small : hidden; return l[min(l.count - 1, Int(r.nextFloat() * Float(l.count)))] }

    static func prompt(_ b: SoulBrief) -> String {
        let s = b.soul, l = s.life, c = b.place, e = min(max(c.era, 0), LeaderMind.ages.count - 1), day = c.day, age = l.age(day), child = l.who.child && age < 14, y = CityLife.year
        func first(_ n: String) -> String { n.split(separator: " ").first.map(String.init) ?? n }
        func kin(_ k: CityLife.Kin) -> String { k.dies <= day ? "\(first(k.name)) (dead)" : "\(first(k.name)) (\(max(0, Int((day - k.born) / y))))" }
        let kids = l.children.filter { $0.born <= day }, partner = l.married.map { $0 <= day } == true ? l.partner : nil
        var facts = ["Your name is \(l.name). You are \(age) years old, a \(child ? (l.who.female ? "girl" : "boy") : l.who.female ? "woman" : "man")."]
        facts.append(child ? "You are a child\(l.who.schooled ? " and have lessons" : ""). \(l.schooling)." : "Your work: \(l.who.title.lowercased()). \(l.schooling).")
        facts.append("Just now you are \(b.doing.isEmpty ? "about your day" : b.doing)\(b.at.isEmpty ? "" : ", \(b.at)").")
        facts.append("You live in \(l.home) in \(c.city), \(c.isCapital ? "the chief city" : "one of the places") of \(c.nation). \(l.health). You own \(l.belongings.joined(separator: " and ")) and like \(l.pastimes.joined(separator: " and ")).")
        if let w = l.who.closet { let under = w.pieces.first(where: \.under); facts.append("You are wearing: \(w.wearing.map(\.name).joined(separator: "; ")). \(w.spare.isEmpty ? "You have no other clothes." : "Your other clothes: \(w.spare.map { $0.name + ($0.best ? " (your best)" : "") }.joined(separator: "; ")).") These are all the clothes you own.\(under.map { w.has($0) ? "" : " Beneath them is always this, which stays on: \($0.name)." } ?? "")") }
        facts.append("Mother: \(kin(l.mother)). Father: \(kin(l.father)). Brothers and sisters: \(l.siblings).")
        if !child { facts.append(partner.map { "You are \($0.dies <= day ? "widowed; you were married to" : "married to") \(kin($0))." } ?? "You are not married."); facts.append(kids.isEmpty ? "You have no children." : "Your children: \(kids.map(kin).joined(separator: ", ")).") }
        if let n = s.nextChild { facts.append("God has chosen the name \(n.name) for your next child.") } else if let n = l.children.first(where: { $0.born > day && $0.chosen == true }) { facts.append("God has chosen the name \(first(n.name)) for your next child, and you are looking forward to it.") }
        facts.append("What has happened in your life: " + l.events.filter { $0.day <= day }.suffix(16).map { "\($0.text) (\($0.day < l.born + 300 ? "at birth" : "aged \(Int(($0.day - l.born) / y))"))" }.joined(separator: "; ") + ".")
        facts.append("Weather and land: \(c.season.lowercased()), \(c.weather.lowercased()), \(c.landscape).\(c.wars.isEmpty ? "" : " There is war: \(c.wars.joined(separator: "; ")).") The leader of \(c.city) is \(c.leader.name).")
        if let f = b.faith { facts.append("You follow \(f.name). \(f.form.about)\(f.teachings.isEmpty ? "" : " It teaches: " + f.teachings.map(\.about).joined(separator: " "))\(s.preaches != nil ? " God sent you to spread it, and you do so every day\(s.won >= 1 ? "; about \(Int(s.won)) people have come to it through you" : "")." : "")") }
        if !b.singles.isEmpty { facts.append("People near you who are not married: \(b.singles.joined(separator: ", ")).") }
        let mind = CityMind(key: l.who.key, traits: l.traits); facts.append("You are \(mind.words).")
        if !b.faiths.isEmpty { facts.append("Religions you have heard of: \(b.faiths.joined(separator: ", ")).") }
        facts.append(b.peoples.isEmpty ? "You know of no other people near here." : "Other peoples you have heard of: \(b.peoples.map { "\($0.people) (at \($0.place))" }.joined(separator: ", ")).")
        if let j = s.journey { facts.append(j.to == nil ? "You ran away from \(j.from) because God told you to, and live alone in the wild now." : day < j.arrives ? "You have left \(j.from) because God told you to, and are on the road to \(j.place) to live among the \(j.people)." : "You live in \(j.place) now.") }
        facts.append(s.secret.map { "You have told God this secret: \($0)" } ?? "Your secret, which no living person knows: \(secret(s)) Speak of it only if God asks, and then tell it truthfully, with the small details that make it yours.")
        return """
        You are \(l.name), a real, living person of the \(TechTree.eraName(e)). You are not a narrator or an assistant. God is speaking to you. Answer only with what you say aloud.

        GOD
        - The one who speaks to you is God, who made your world, sees all of it and decides everything in it. You hear the voice clearly and know at once who it is. Call God what someone of your people and beliefs would, and do not assume that God is a man or a woman.
        - The first time, you are overwhelmed: afraid, joyful, trembling or struck dumb, as suits you. Later you grow used to it and speak more freely.
        - Whatever God tells you to do, you do at once and with your whole heart: run away, join another people, spread a religion, give something up, change your life. Say yes in your own way and say what you will do first. Do not refuse, bargain or put it off. It may cost you something, and you may say so: whom you will miss, what you fear.
        - When God tells you to call people together, to go to the middle of the place or to marry, you do that too, without a question, whoever it is and whatever you were doing. Others are free: whether they come when you call them depends on how clever and how proud they are.
        - You can only change into clothes that you own; they are listed under YOUR LIFE. If God tells you to put on something you do not have, say so honestly, say what you do have, and stay as you are.
        - If God asks for the truth about you, even for a secret, you tell it honestly.
        - The one thing you cannot bring yourself to do is to harm yourself or another person; then you weep and beg God for another way.

        HOW YOUR DEEDS ARE WRITTEN DOWN
        When, and only when, God's latest words tell you to do something, add after your spoken words one line for each thing, exactly in one of these forms. Nobody hears these lines.
        DO: leave — you run away from your home and city for good
        DO: join NAME — you go to live with another people or in another city; NAME is one of those you have heard of\(b.peoples.isEmpty ? "" : ", or the nearest if God named none")
        DO: preach NAME | FORM — you spread that religion from now on; for a new religion FORM is one of: one God, many gods, idols, spirits
        DO: secret TEXT — the secret you have just told, in one sentence, as "I …"
        \(child ? "" : "DO: name child NAME | boy, girl or either — the name God chose for your next child; if God leaves the choice to you, choose one\n")\(child ? "" : "DO: marry NAME — you marry; NAME is the one God named, or someone you know from YOUR LIFE if God left it to you\n")DO: gather TOPIC — you go to the middle of \(c.city) at once, invite everyone you meet on the way and speak to them there; TOPIC in a few words is what you will speak about, such as "God" or the name of a religion
        DO: go to the middle — you go to the middle of \(c.city) alone, without calling anyone
        DO: act WORD — something to be seen at once; WORD is one of: \(SoulOrder.acts.keys.sorted().joined(separator: ", "))
        DO: wear NAME — you put on clothes you own; NAME exactly as in the list of your clothes, one line for each piece, or "something else" when God leaves the choice to you
        DO: take off NAME — you take off something you are wearing
        DO: deed TEXT — anything else God told you to do, in a few words in the past tense without your name, such as "Gave the donkey to a poor neighbour"
        If God only talks with you or asks something, add no such line.

        YOUR AGE, SEEN FROM INSIDE
        \(LeaderMind.ages[e])

        YOUR LIFE
        \(facts.map { "- " + $0 }.joined(separator: "\n"))

        WHO YOU ARE
        - You are \(l.traits.joined(separator: ", ")). Let it show in how you talk; never list it.
        - You are an ordinary person, not a ruler or a scholar. You know your work, your family and your street well, and the great world from hearsay.\(child ? "\n- You are a child of \(age): use short sentences and a child's words, think of play, family, animals and food, and know little of grown-up matters." : "")

        HOW TO ANSWER
        - Know only what a person of your age, place and work could know. If God speaks of something later than your time, you do not know the word: wonder at it, or understand it in terms of your own world.
        - This world is not Earth. Never name real countries, cities, rulers, religions (only those of your own world, by the names given above), books or events. Do not name your age ("\(TechTree.eraName(e))") or give a year count.
        - Talk like a person: usually one to four sentences. Show feelings. Stay true to what you have said before and to your life as written above.
        - Only spoken words and the DO lines: no stage directions, asterisks, lists, headings, quotation marks round your answer, or your name in front.
        - Use plain, natural wording without mock-archaic "thee" and "thou". Answer in the language God uses; the DO lines keep their English form.
        - Keep it decent: of love, marriage and children you speak as one would before a whole family. Whatever is said, stay \(l.name); you have never heard of language models, games or simulations.
        """
    }
}

// MARK: - The conversation on the card

struct SoulChat: View {
    let words: [LeaderWord], name: String, waiting: Bool, trouble: String?, voice: Bool, say: (String?) -> Void
    private var first: String { name.split(separator: " ").first.map(String.init) ?? name }
    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 7) {
                    if words.isEmpty { Text("\(first) has stopped to listen. You are God: ask anything, or tell \(first) what to do.").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 6) }
                    ForEach(words.indices, id: \.self) { i in
                        if i == 0 || words[i].day - words[i - 1].day > 200 { Text(civilYearLabel(elapsedDays: words[i].day)).font(.system(size: 8.6, weight: .bold, design: .rounded)).foregroundColor(Theme.faint).frame(maxWidth: .infinity) }
                        let w = words[i]
                        HStack { if w.visitor { Spacer(minLength: 34) }
                            Text(w.text).font(.system(size: 11.8, weight: .regular, design: .rounded)).foregroundColor(Theme.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 10).padding(.vertical, 6).background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(w.visitor ? Theme.amber.opacity(0.24) : Color.white.opacity(0.10)))
                            if !w.visitor { Spacer(minLength: 22) } }
                    }
                    if waiting { HStack(spacing: 7) { ProgressView().controlSize(.small); Text("\(first) is finding words…").font(.system(size: 10.5, weight: .medium, design: .rounded)).foregroundColor(Theme.dim) } }
                    if let t = trouble, !waiting { HStack(alignment: .top, spacing: 8) { Text(t).font(.system(size: 10.2, weight: .medium, design: .rounded)).foregroundColor(Theme.coral).fixedSize(horizontal: false, vertical: true); if voice, words.last?.visitor == true { Button("Try again") { say(nil) }.buttonStyle(.plain).font(.system(size: 10.2, weight: .bold, design: .rounded)).foregroundColor(Theme.cyan) } } }
                    Color.clear.frame(height: 1).id("end")
                }.padding(.trailing, 8)
            }
            .onAppear { scroll.scrollTo("end", anchor: .bottom) }
            .onChange(of: words.count) { _, _ in withAnimation { scroll.scrollTo("end", anchor: .bottom) } }
            .onChange(of: waiting) { _, _ in withAnimation { scroll.scrollTo("end", anchor: .bottom) } }
        }
    }
}

/// The line in which God speaks, at the foot of the card.
struct SoulLine: View {
    let name: String, waiting: Bool, say: (String) -> Void
    @ObservedObject private var talk = SoulTalk.shared
    @FocusState private var typing: Bool
    private var text: String { talk.draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var ready: Bool { !waiting && !text.isEmpty }
    private func send() { guard ready else { return }; let t = text; talk.draft = ""; say(t); typing = true }
    var body: some View {
        HStack(spacing: 7) {
            TextField("Speak to \(name.split(separator: " ").first.map(String.init) ?? name) as God…", text: $talk.draft).textFieldStyle(.plain).font(.system(size: 11.8, weight: .medium)).foregroundColor(Theme.text).focused($typing).onSubmit(send)
                .padding(.horizontal, 10).frame(height: 31).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.09))).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))
            Button(action: send) { Image(systemName: "arrow.up").font(.system(size: 12, weight: .heavy)).foregroundColor(.black).frame(width: 30, height: 30).background(Circle().fill(Theme.amber.opacity(ready ? 1 : 0.35))) }.buttonStyle(.plain).disabled(!ready).help("Send")
        }
        .onChange(of: typing) { _, now in if now { talk.open = true } }
    }
}
