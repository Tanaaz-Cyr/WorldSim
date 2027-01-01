import Foundation
import simd

/// The clothes someone owns, piece by piece, and which of them they have on. Pieces of different outfits go together:
/// something on the body, perhaps a coat over it, a cloak or shawl, an apron, and something on the head.
struct CityCloset: Equatable, Codable {
    enum Kind: Int, Codable, CaseIterable { case body, coat, over, apron, head }
    struct Piece: Equatable, Codable, Identifiable {
        var id: Int, kind: Kind, name: String
        /// The outfits it was made for.
        var sets: [Int] = []
        /// Body: the clothes without anything over them; `nil` for what a person was scanned in, which is only dyed.
        var look: CityFashion.Look?, dyes: [SIMD4<Float>]?
        /// Coat: its cut and sleeves. Cloak and apron: the hem. Head: hat or hood.
        var shell: CityWear.Shell?, sleeve: CityWear.Sleeve?, collar = false, hem: Float = 0, drape = false, hat = CityWear.Hat.none, hood = false, hard = false
        var color = SIMD4<Float>.zero, trim = SIMD4<Float>.zero
        /// What is worn beneath everything else and stays on when the rest is taken off.
        var under = false, best = false, warm = false
    }
    var era: Int, child: Bool, female: Bool
    private(set) var pieces: [Piece] = []
    /// What they have on, at most one piece of a kind.
    private(set) var worn: [Int] = []

    func on(_ k: Kind) -> Piece? { pieces.first { $0.kind == k && worn.contains($0.id) } }
    func has(_ p: Piece) -> Bool { worn.contains(p.id) }
    var wearing: [Piece] { pieces.filter(has) }
    var spare: [Piece] { pieces.filter { !has($0) && !$0.under } }
    func fits(era e: Int, child c: Bool, female f: Bool) -> Bool { era == e && child == c && female == f }

    // MARK: What they own

    /// Takes apart what someone was seen in, and adds the other clothes that someone of this place, age and means has at home.
    init(worn first: CityFashion.Look?, dyes: [SIMD4<Float>], helmet: SIMD3<Float>?, scan: String, skin: SIMD4<Float>, climate: CityWardrobe.Climate, east: Bool, key: UInt64) {
        era = climate.era; female = scan.contains("Female"); let tags = CityAvatar.look[scan]?.tags ?? ""; child = tags.contains("y"); var rng = SplitMix64(seed: key ^ 0xC105E7)
        let wrap = first?.wear.wrapOnly == true, robed = tags.contains("r") && tags.contains("h")
        take(apart: first, dyes, set: 0, scan)
        if let c = helmet { add(Piece(id: 0, kind: .head, name: "", sets: [0], hard: true, color: SIMD4(c, 6))) }
        worn = pieces.map(\.id)
        // Nobody had much in the beginning, and the poor have little in any age.
        let most = era == 0 ? 1 : era < 4 ? 1 + Int(rng.nextFloat() * 1.6) : era < 9 ? 2 : 3, more = min(4, most + (climate.wealth > 6 && era > 0 ? 1 : 0)); var c = climate; if era == 12 { c.era = 11 }
        for s in 0..<more {
            if era == 12, robed {      // another robe of the same cut
                for _ in 0..<12 { let v = Self.dye(&rng); if add(Piece(id: 0, kind: .body, name: "", sets: [s + 1], dyes: [SIMD4(v, 0.85), SIMD4(v * 0.8, 0.6)], color: SIMD4(v, 0)), tags) { break } }; continue
            }
            for t in 0..<16 {
                guard var l = CityWardrobe.fashion(scan, c, east, skin: skin, &rng), !l.wear.shells.isEmpty else { break }
                if era == 12 { l.wear.hat = l.wear.hat == .fedora || l.wear.hat == .straw ? l.wear.hat : .none; l.wear.hood = false }
                if t > 7, !l.wear.wrapOnly, l.main.w != 3 { let v = Self.dye(&rng); if l.wear.shells.count == 2, era != 12 { l.second = SIMD4(v, l.second.w); if l.wear.sleeve?.slot == 1, !l.bareArms { l.sleeve = v } } else { l.main = SIMD4(v, l.main.w); if !l.bareArms { l.sleeve = v } } } else if t > 7 { let v = Self.hides[t % Self.hides.count]; if l.wear.wrapOnly { l.second = SIMD4(v, 3) } else { l.main = SIMD4(v, 3) } }
                if take(apart: l, [], set: s + 1, scan, fresh: true) { break }
            }
        }
        // Something for the cold, wherever there is any.
        if climate.temperature < 21, era < 10, on(.over) == nil, !pieces.contains(where: { $0.kind == .over }) { let v = era == 0 ? Self.hides[Int(rng.nextFloat() * 4.9)] : Self.dye(&rng) * 0.7; add(Piece(id: 0, kind: .over, name: "", sets: [], hem: child ? 0.36 : 0.26, color: SIMD4(v, era == 0 ? 3 : 0), trim: SIMD4(0.085, 0.045, 0.024, 0))) }
        // The best they have: something not worn every day, with a border.
        if era > 0, let i = pieces.indices.filter({ pieces[$0].kind == .body && !worn.contains(pieces[$0].id) }).max(by: { Self.gaiety(pieces[$0]) < Self.gaiety(pieces[$1]) }) { pieces[i].best = true; if era < 12 { pieces[i].look?.wear.shells[0].trim = true } }
        if !wrap { addUnder(scan, skin) }
    }
    private static let hides = [SIMD3<Float>(0.24, 0.145, 0.08), SIMD3(0.36, 0.28, 0.19), SIMD3(0.040, 0.030, 0.024), SIMD3(0.10, 0.060, 0.032), SIMD3(0.50, 0.44, 0.34)]
    private static func dye(_ r: inout SplitMix64) -> SIMD3<Float> { let l = [SIMD3<Float>(0.24, 0.035, 0.030), SIMD3(0.045, 0.075, 0.19), SIMD3(0.055, 0.115, 0.050), SIMD3(0.34, 0.20, 0.045), SIMD3(0.13, 0.045, 0.14), SIMD3(0.52, 0.48, 0.40), SIMD3(0.030, 0.029, 0.031), SIMD3(0.16, 0.10, 0.06), SIMD3(0.18, 0.18, 0.18)]; return l[min(l.count - 1, Int(r.nextFloat() * Float(l.count)))] * (0.85 + 0.3 * r.nextFloat()) }
    /// Colours that could be taken for each other.
    private static func alike(_ a: SIMD4<Float>, _ b: SIMD4<Float>) -> Bool { func g(_ x: Float) -> Float { powf(max(0, x), 1 / 2.2) }; return abs(a.w - b.w) < 0.5 && hypotf(hypotf(g(a.x) - g(b.x), g(a.y) - g(b.y)), g(a.z) - g(b.z)) < (a.w == 3 ? 0.22 : 0.12) }
    private static func gaiety(_ p: Piece) -> Float { let c = p.color, hi = max(c.x, c.y, c.z), lo = min(c.x, c.y, c.z); return (hi - lo) / max(hi, 0.02) + ((p.look?.wear.shells.first?.hem ?? 0.5) < 0.2 ? 0.4 : 0) }

    @discardableResult private mutating func add(_ q: Piece, _ tags: String = "") -> Bool {
        var q = q; q.name = name(q, tags); if let i = pieces.firstIndex(where: { $0.name == q.name }) { if q.kind != .body { pieces[i].sets += q.sets }; return false }; q.id = (pieces.map(\.id).max() ?? -1) + 1; pieces.append(q); return true
    }
    /// Takes an outfit to pieces. Returns false when `fresh` clothes were asked for and the body of it is owned already.
    @discardableResult private mutating func take(apart look: CityFashion.Look?, _ dyes: [SIMD4<Float>], set s: Int, _ scan: String, fresh: Bool = false) -> Bool {
        let tags = CityAvatar.look[scan]?.tags ?? ""; guard let l = look else { return add(Piece(id: 0, kind: .body, name: "", sets: [s], dyes: dyes, color: dyes.first ?? .zero), tags) }
        var b = l; b.wear.seated = false; b.wear.cloak = 0; b.wear.drape = false; b.wear.apron = 0; b.wear.hood = false; b.wear.hat = .none; b.over = nil; b.apron = nil; var coat: Piece?
        if era != 12, l.wear.shells.count == 2, l.wear.shells[0].slot == 1, l.wear.shells[1].slot == 0 {
            // A coat, jacket or waistcoat over something else: both can be worn without the other's company.
            let sleeved = l.wear.sleeve.map { $0.slot == 0 } ?? false; coat = Piece(id: 0, kind: .coat, name: "", sets: [s], shell: l.wear.shells[1], sleeve: sleeved ? l.wear.sleeve : nil, collar: l.wear.collar, color: l.main, trim: l.trim)
            b.wear.shells = [l.wear.shells[0]]; b.wear.shells[0].slot = 0; b.main = l.second; if sleeved { b.wear.sleeve = .init(length: l.wear.sleeve!.length, ease: 0.008, bell: 0.004) } else { b.wear.sleeve?.slot = 0 }; if !b.bareArms { b.sleeve = SIMD3(l.second.x, l.second.y, l.second.z) }; b.wear.collar = false
        }
        if l.wear.shells.isEmpty { if !add(Piece(id: 0, kind: .body, name: "", sets: [s], dyes: dyes, color: dyes.first ?? .zero), tags), fresh { return false } }
        else if fresh, pieces.contains(where: { $0.kind == .body && Self.alike($0.color, l.wear.wrapOnly ? l.second : b.main) }) { return false }
        else if !add(Piece(id: 0, kind: .body, name: "", sets: [s], look: b, color: l.wear.wrapOnly ? l.second : b.main, trim: l.trim), tags), fresh { return false }
        func few(_ k: Kind, _ n: Int) -> Bool { pieces.filter { $0.kind == k }.count < n }
        if let c = coat, few(.coat, 3) { add(c) }
        if l.wear.cloak > 0 || l.wear.drape, few(.over, 2) { add(Piece(id: 0, kind: .over, name: "", sets: [s], hem: l.wear.cloak, drape: l.wear.drape, color: l.over ?? l.second, trim: l.trim)) }
        if l.wear.apron > 0, few(.apron, 1) { add(Piece(id: 0, kind: .apron, name: "", sets: [s], hem: l.wear.apron, color: l.bib)) }
        if l.wear.hood || l.wear.hat != .none, few(.head, 3) { add(Piece(id: 0, kind: .head, name: "", sets: [s], hat: l.wear.hood ? .none : l.wear.hat, hood: l.wear.hood, color: l.top, trim: l.trim)) }
        return true
    }
    /// A shirt or a shift, or in the Stone Age a hide round the hips (and for women another round the chest): the least anyone is ever seen in.
    private mutating func addUnder(_ scan: String, _ skin: SIMD4<Float>) {
        var w = CityWear(), main = SIMD4<Float>(0.56, 0.52, 0.44, 0), legs = SIMD3<Float>(0.16, 0.12, 0.08), bareLegs = true, bareArms = true, tight = true, name = "linen shift"; let leather = SIMD4<Float>(0.085, 0.045, 0.024, 0)
        if era == 0, !child { w.wrapOnly = true; w.shells = [.init(hem: female ? 0.34 : 0.32, slot: 1, ease: 0.018, flare: 0.05, folds: 1.5, belt: true, waist: 0.98)]; main = SIMD4(0.17, 0.105, 0.06, 3); name = female ? "plain hide wraps" : "plain hide loincloth" }
        else if era == 0 { w.shells = [.init(hem: 0.34, ease: 0.016, flare: 0.05, folds: 1.5, belt: true)]; w.sleeve = .init(length: 0.25); main = SIMD4(0.19, 0.12, 0.07, 3); name = "plain hide shift" }
        else if female || child, era < 10 { w.shells = [.init(hem: child ? 0.30 : 0.20, ease: 0.012, flare: 0.05, folds: 0.8)]; w.sleeve = .init(length: 0.36) }
        else if era < 10 { w.shells = [.init(hem: 0.34, ease: 0.014, flare: 0.04, folds: 0.7)]; w.sleeve = .init(length: era < 4 ? 0.36 : 0.95); bareLegs = era < 4; bareArms = era < 4; legs = SIMD3(0.34, 0.30, 0.23); name = "long linen shirt" }
        else if era == 13 { w.shells = [.init(hem: 0.46, ease: 0.004, flare: 0.01, folds: 0.1)]; w.sleeve = .init(length: 0.97, ease: 0.003, bell: 0); main = SIMD4(0.20, 0.21, 0.23, 7); legs = SIMD3(0.13, 0.135, 0.15); bareLegs = false; bareArms = false; name = "plain grey undersuit" }
        else if female { w.shells = [.init(hem: child ? 0.34 : 0.27, ease: 0.010, flare: 0.05, folds: 0.4)]; w.sleeve = .init(length: 0.30); main = SIMD4(0.62, 0.60, 0.57, 0); name = "white slip" }
        else { w.shells = [.init(hem: 0.46, ease: 0.010, flare: 0.01, folds: 0.3)]; w.sleeve = .init(length: 0.34, ease: 0.010); main = SIMD4(0.62, 0.61, 0.58, 0); legs = SIMD3(0.07, 0.072, 0.08); bareLegs = false; tight = false; name = "white undershirt" }
        let l = CityWardrobe.flesh(CityFashion.Look(wear: w, main: main, second: main, trim: leather, top: main, sleeve: SIMD3(main.x, main.y, main.z), legs: legs, split: nil, tight: tight, bareLegs: bareLegs, bareArms: bareArms), scan, skin)
        pieces.append(Piece(id: (pieces.map(\.id).max() ?? -1) + 1, kind: .body, name: name, look: l, color: main, trim: leather, under: true))
    }

    // MARK: What it is called

    /// A plain word for a colour (linear light).
    static func colour(_ c: SIMD4<Float>) -> String {
        func g(_ x: Float) -> Float { powf(max(0, min(1, x)), 1 / 2.2) }; let r = g(c.x), a = g(c.y), b = g(c.z), v = max(r, a, b), d = v - min(r, a, b), s = d / max(v, 0.001)
        if v < 0.235 { return "black" }; if s < 0.11 { return v > 0.70 ? "white" : v > 0.40 ? "grey" : "dark grey" }; var h = v == r ? (a - b) / d : v == a ? 2 + (b - r) / d : 4 + (r - a) / d; h *= 60; if h < 0 { h += 360 }
        switch h {
        case ..<16, 345...: return s < 0.42 && v > 0.58 ? "pink" : v < 0.42 ? "dark red" : "red"
        case ..<50: return s < 0.27 && v > 0.64 ? "cream" : v < 0.36 ? "dark brown" : v < 0.60 ? "brown" : s > 0.58 ? "orange" : "tan"
        case ..<68: return v < 0.5 ? "olive" : s < 0.30 ? "cream" : "yellow"
        case ..<165: return v < 0.34 ? "dark green" : "green"
        case ..<192: return "teal"
        case ..<255: return v < 0.36 ? "dark blue" : s < 0.45 && v > 0.55 ? "light blue" : "blue"
        case ..<322: return "purple"
        default: return "pink" }
    }
    private func name(_ p: Piece, _ tags: String) -> String {
        var c = Self.colour(p.color); let k = p.kind == .body && p.look == nil ? 0 : Int(p.color.w + 0.5); c += k == 1 && p.kind != .over ? " striped" : k == 2 ? " checked" : ""
        switch p.kind {
        case .body:
            guard let l = p.look else { let n = tags.contains("y") ? "play clothes" : tags.contains("r") ? female ? "long dress" : "long robe" : tags.contains("b") ? "business suit" : tags.contains("w") ? "work clothes" : tags.contains("k") ? "warm jacket" : "light summer clothes"; return (p.dyes?.first?.w ?? 0) > 0.05 && p.color.x >= 0 ? c + " " + n : n }
            if l.wear.wrapOnly { return c + (female ? " hide wraps" : " hide loincloth") }; let h = l.wear.shells[0].hem, two = l.wear.shells.count > 1
            if era == 0 { return c + " hide tunic" }; if era == 13 { return c + (h < 0.20 ? " long coat" : " suit") }
            if female { return c + (h < 0.16 ? era < 4 ? " long dress" : era < 10 ? " gown" : " long dress" : h < 0.42 ? " dress" : " blouse") }
            if two { return c + (h < 0.35 ? " coat" : " suit") }; if h < 0.17 { return c + " robe" }; return c + (era >= 10 ? " shirt" : h > 0.45 ? era == 9 ? " shirt" : " waistcoat" : h > 0.395 ? era < 7 ? " doublet" : " waistcoat" : " tunic")
        case .coat: let h = p.shell?.hem ?? 0.4; return c + (p.sleeve == nil ? h < 0.3 ? " mantle" : " waistcoat" : h < 0.15 ? " open robe" : h < 0.36 ? " coat" : " jacket")
        case .over: return c + (p.drape ? female ? " shawl" : " draped cloth" : k == 3 ? " fur cloak" : p.hem > 0.38 ? " cape" : " cloak")
        case .apron: return c + " apron"
        case .head:
            if p.hard { return (c == "orange" ? "yellow" : c) + " hard hat" }; if p.hood { return c + (female ? era > 8 ? " headscarf" : " veil" : " hood") }
            switch p.hat { case .none: return "nothing"; case .band: return c + " headband"; case .cap: return c + " cap"; case .furCap: return c + " fur cap"; case .straw: return "straw hat"; case .cone: return k == 5 ? "straw cone hat" : c + " cone hat"; case .turban: return c + " turban"; case .beret: return c + " beret"; case .tricorne: return c + " three-cornered hat"; case .bonnet: return c + " bonnet"; case .topHat: return c + " top hat"; case .bowler: return c + " bowler hat"; case .flatCap: return c + " flat cap"; case .cloche: return c + " cloche hat"; case .fedora: return c + " felt hat" }
        }
    }

    // MARK: Changing

    private static let idle: Set<String> = ["a", "an", "the", "your", "you", "my", "her", "his", "their", "own", "of", "on", "in", "into", "up", "and", "with", "to", "for", "me", "some", "set", "pair", "piece", "that", "those", "these", "this", "please", "now", "again", "back", "wear", "put", "take", "off", "change", "one", "other's", "yourself", "instead", "is", "are", "it", "clothe", "clothing", "outfit", "garment", "dres'", "something", "immediately", "at", "once", "right", "away", "then", "at", "home"]
    private static let other: Set<String> = ["other", "different", "another", "else", "new", "fresh", "clean", "spare", "anything", "next"]
    private static let same: [String: String] = ["crimson": "red", "scarlet": "red", "maroon": "red", "navy": "blue", "indigo": "blue", "azure": "blue", "gray": "grey", "violet": "purple", "golden": "yellow", "gold": "yellow", "beige": "cream", "leather": "hide", "skin": "hide", "furry": "fur", "finest": "best", "nicest": "best", "festive": "best", "fine": "best", "nice": "best", "sunday": "best", "warmer": "warm", "warmest": "warm", "cozy": "warm", "winter": "warm", "simple": "plain"]
    private static func words(_ s: String) -> [String] { s.lowercased().replacingOccurrences(of: "three-cornered", with: "tricorne").split { !$0.isLetter && $0 != "'" }.map { w in var w = String(w); if w.count > 3, w.hasSuffix("s"), !w.hasSuffix("ss") { w.removeLast() }; return same[w] ?? w } }
    private func vocabulary(_ p: Piece) -> Set<String> {
        var v = Set(Self.words(p.name)); func any(_ a: [String], _ more: [String]) { if !v.isDisjoint(with: a) { v.formUnion(more) } }
        any(["gown", "dress", "kirtle"], ["gown", "dress", "frock"]); any(["cloak", "cape", "shawl", "mantle", "draped"], ["cloak", "cape", "wrap", "shawl", "mantle"]); any(["tunic", "shirt", "blouse"], ["tunic", "shirt", "top"]); any(["robe"], ["robe", "gown"]); any(["suit"], ["suit"]); any(["coat", "jacket"], ["coat", "jacket"]); any(["waistcoat"], ["waistcoat", "vest"])
        any(["headscarf", "veil", "hood"], ["headscarf", "scarf", "veil", "hood"]); any(["hide"], ["hide", "skin", "fur"]); any(["turban"], ["turban", "headwrap"])
        if p.kind == .head { v.formUnion(["headwear", "headgear"]); if !p.hood { v.insert("hat") }; if p.hat == .tricorne { v.insert("tricorne") }; if p.hard { v.insert("helmet") } }
        if p.best { v.insert("best") }; if p.sets.contains(0) { v.formUnion(["everyday", "usual", "old", "normal", "ordinary", "first"]); if era > 0 { v.insert("work") } }; if p.kind == .over || p.look?.main.w == 3 || p.kind == .head && Int(p.color.w + 0.5) == 3 || p.kind == .coat && (p.shell?.hem ?? 1) < 0.36 { v.insert("warm") }; if p.under { v.formUnion(["under", "underwear", "underclothe", "plain", "simple"]) }
        return v
    }
    /// The piece that is meant, `nil` when they own no such thing. Every word that says something about it has to be true of it.
    private func find(_ ask: [String], among l: [Piece]) -> Piece? { l.filter { vocabulary($0).isSuperset(of: ask) }.min { rank($0, ask) < rank($1, ask) } }
    private func rank(_ p: Piece, _ ask: [String]) -> Int { (Set(Self.words(p.name)).isSuperset(of: ask) ? 0 : 2) + (p.under ? 1 : 0) }

    private static func parts(_ s: String) -> [String] { s.replacingOccurrences(of: "\\s*([,;+&]|\\band\\b|\\bwith\\b|\\bover\\b|\\bplus\\b)\\s*", with: "|", options: [.regularExpression, .caseInsensitive]).split(separator: "|").map(String.init) }
    private mutating func put(_ p: Piece) { worn.removeAll { id in pieces.contains { $0.id == id && $0.kind == p.kind } }; worn.append(p.id) }
    private mutating func off(_ k: Kind) { worn.removeAll { id in pieces.contains { $0.id == id && $0.kind == k } } }
    private func goesWith(_ p: Piece, _ k: Kind) -> Piece? { pieces.first { q in q.kind == k && q.sets.contains { p.sets.contains($0) } } }

    /// Puts on what was asked for, if they own it. Returns what was put on, and what they do not have.
    mutating func wear(_ ask: String) -> (on: [String], lacks: [String]) {
        var on: [String] = [], lacks: [String] = []
        for part in Self.parts(ask) {
            let w = Self.words(part).filter { !Self.idle.contains($0) }, plain = w.filter { !Self.other.contains($0) }, change = plain.count < w.count
            if plain.isEmpty {      // simply something else
                if !change, !on.isEmpty || Self.words(part).allSatisfy({ ["and", "the", "a"].contains($0) }) { continue }
                let l = pieces.filter { $0.kind == .body && !$0.under }, at = l.firstIndex(where: has) ?? -1; guard l.count > 1 || at < 0, let p = l.isEmpty ? nil : l[(at + 1) % l.count] else { lacks.append("other clothes"); continue }
                put(p); for k in [Kind.coat, .over, .apron, .head] { if let q = goesWith(p, k) { put(q) } else { off(k) } }; on.append(p.name); continue
            }
            let all = pieces.filter { !$0.under || plain.contains("under") || plain.contains("underwear") || Set(Self.words($0.name)).isSuperset(of: plain) }, free = all.filter { !has($0) }
            guard let p = pieces.first(where: { Self.words($0.name) == Self.words(part).filter { !["the", "a", "an", "your", "my"].contains($0) } }) ?? find(plain, among: free) ?? (change ? nil : find(plain, among: all)) else { lacks.append(part.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "^(on |your |my |the |a |an |some )+", with: "", options: [.regularExpression, .caseInsensitive])); continue }
            if !has(p) { put(p); if p.kind == .body { off(.apron); if let c = goesWith(p, .coat) { put(c) } else { off(.coat) } } }
            if p.kind == .coat, self.on(.body)?.under == true || self.on(.body)?.look?.wear.wrapOnly == true, let b = goesWith(p, .body) { put(b) }; on.append(p.name)
        }
        return (on, lacks)
    }
    /// Takes off what was named. What is worn beneath always stays on.
    mutating func takeOff(_ ask: String) -> (off: [String], lacks: [String]) {
        var gone: [String] = [], lacks: [String] = []; let under = pieces.first(where: \.under)
        func bare(_ s: inout CityCloset) { if let u = under, !s.has(u) { if let b = s.on(.body) { gone.append(b.name) }; s.put(u) } }
        for part in Self.parts(ask) {
            let w = Self.words(part), plain = w.filter { !Self.idle.contains($0) && !Self.other.contains($0) && !["all", "everything"].contains($0) }
            if plain.isEmpty { for k in [Kind.coat, .over, .apron, .head] { if let p = on(k) { gone.append(p.name); off(k) } }; bare(&self); continue }
            guard let p = find(plain, among: wearing.sorted { $0.kind.rawValue > $1.kind.rawValue }) else { lacks.append(part.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "^(your |my |the |a |an )+", with: "", options: [.regularExpression, .caseInsensitive])); continue }
            if p.kind == .body { off(.coat); off(.apron); bare(&self) } else { off(p.kind); gone.append(p.name) }
        }
        return (gone, lacks)
    }

    // MARK: Put together

    struct Dress { var look: CityFashion.Look?; var dyes: [SIMD4<Float>]; var helmet: SIMD3<Float>? }
    /// The pieces worn, as one set of clothes on this body.
    func dress(scan: String, skin: SIMD4<Float>) -> Dress {
        let b = on(.body), head = on(.head); var out = Dress(look: nil, dyes: b?.dyes ?? [.zero, .zero], helmet: head?.hard == true ? SIMD3(head!.color.x, head!.color.y, head!.color.z) : nil)
        var l = b?.look ?? CityFashion.Look(wear: CityWear(), main: .zero, second: .zero, trim: SIMD4(0.085, 0.045, 0.024, 0), top: .zero, sleeve: .zero, legs: .zero, split: nil)
        if let c = on(.coat), var s = c.shell, let inner = l.wear.shells.first, !l.wear.wrapOnly {
            if s.hem < 0.44 { s.flare = max(s.flare, inner.flare); s.hoop = max(s.hoop, inner.hoop) }; l.wear.shells[0].slot = 1; l.wear.shells.append(s); l.second = l.main; l.main = c.color; l.trim = c.trim; l.wear.collar = l.wear.collar || c.collar
            if let q = c.sleeve { l.wear.sleeve = q; if q.length > 0.6 { l.bareArms = false; l.sleeve = SIMD3(c.color.x, c.color.y, c.color.z) } } else { l.wear.sleeve?.slot = 1 }
        }
        if let o = on(.over) { l.wear.cloak = o.hem; l.wear.drape = o.drape && !l.wear.wrapOnly; if o.drape, l.wear.wrapOnly { l.wear.cloak = 0.34 }; l.over = o.color }
        if let a = on(.apron), !l.wear.shells.isEmpty { l.wear.apron = a.hem; l.apron = a.color }
        if let h = head { l.wear.hat = h.hat; l.wear.hood = h.hood; l.top = h.color }
        if b?.look == nil, l.wear == CityWear() { return out }; out.look = CityWardrobe.flesh(l, scan, skin); if l.wear.wrapOnly, let c = head?.color { out.look?.top = c }; return out
    }
}

/// The wardrobes of everyone who has talked with God, for the streets of every city.
enum CityClosets {
    private static let lock = NSLock()
    private static var all: [UInt64: CityCloset] = [:], count = 0
    static var version: Int { lock.lock(); defer { lock.unlock() }; return count }
    static func set(_ a: [UInt64: CityCloset]) { lock.lock(); if a != all { all = a; count += 1 }; lock.unlock() }
    static func of(_ k: UInt64) -> CityCloset? { lock.lock(); defer { lock.unlock() }; return all[k] }
}
