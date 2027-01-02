import AppKit
import MetalKit
import SwiftUI

/// Developer tool: God's orders to the leaders of nations, without a model and without touching the saved session.
///
///   WorldSim --king-check [copy.plist [picture prefix]]
enum KingTool {
    static func runIfRequested() -> Bool { let a = CommandLine.arguments; guard a.count > 1, a[1] == "--king-check" else { return false }; reading(); if a.count > 2 { MainActor.assumeIsolated { world(a[2], picture: a.count > 3 ? a[3] : nil) } }; return true }
    private static func check(_ ok: Bool, _ s: String) { print(ok ? "PASS" : "FAIL", s) }

    private static func reading() {
        let (o, words) = NationOrder.read("It shall be so, Lord.\nDO: spare Ebla\n**DO:** friend the Troy League\nDO: trade Troy League | wheat, iron and salt\n- DO: marry Livia | Ebla\nDO: children 4\nDO: name child Naru | girl\nDO: tax less\nDO: spend military | more\nDO: research Writing\nDO: give Ebla | 500 gold\nDO: town stop\nDO: temper peaceful\nDO: government Monarchy\nDO: step down\nDO: deed Forgave his brother\nDO: fly to the moon")
        let want: [NationOrder] = [.spare("Ebla"), .friend("the Troy League"), .trade("Troy League", ["wheat", "iron", "salt"]), .marry("Livia", "Ebla"), .children(4), .nameChild("Naru", true), .tax(.less), .spend("military", .more), .research("Writing"), .give("Ebla", 500), .town(false), .temper("peaceful"), .government("Monarchy"), .stepDown(nil), .deed("Forgave his brother")]
        check(o == want && words == "It shall be so, Lord.", "orders are read from a reply: \(o.count) of \(want.count)"); if o != want { print(o) }
        let N = ["Ebla", "Troy League", "Ur", "Scythia"]
        let said: [(String, [NationOrder])] = [
            ("Do not attack Ebla", [.spare("Ebla")]), ("Don't attack Scythia, let them be.", [.spare("Scythia")]), ("Let Ebla be", [.spare("Ebla")]), ("Leave Ebla alone and make friends with Troy.", [.spare("Ebla"), .friend("Troy League")]),
            ("Make friends with Ur", [.friend("Ur")]), ("Trade with Scythia", [.trade("Scythia", [])]), ("Trade your wheat with Ebla for iron", [.trade("Ebla", ["iron", "wheat"])]), ("Stop trading with Ur", [.embargo("Ur")]), ("Attack Ebla!", [.attack("Ebla")]), ("Make peace with Ebla", [.peace("Ebla")]), ("End the war with Ebla", [.peace("Ebla")]), ("Never go to war", [.spare("everyone")]),
            ("Marry Livia", [.marry("Livia", nil)]), ("Marry this woman", [.marry(nil, nil)]), ("Have more children", [.children(3)]), ("Have five more children.", [.children(5)]), ("Marry Livia and have more children", [.children(3), .marry("Livia", nil)]), ("Lower the taxes", [.tax(.less)]), ("Set taxes to 10%", [.tax(.to(10))]), ("Research writing", [.research("writing")]), ("Found a new city", [.town(true)]), ("Do you have children?", []), ("Are you at war with Ebla?", []), ("How are your people?", []), ("Your city is beautiful", [])]
        for (s, w) in said { let g = NationOrder.guess(s, nations: N), same = g.count == w.count && g.allSatisfy { x in w.contains { if case .trade(let a, let b) = x, case .trade(let c, let d) = $0 { return a == c && Set(b) == Set(d) }; return $0 == x } }; if !same { check(false, "\"\(s)\" → \(g)") } }; check(true, "\(said.count) sayings were tried")
        check(NationOrder.guess(NationOrder.pointing("Do not attack this nation", earlier: ["How is Ur?", "Ur is strong, and Ebla is weak."], nations: N), nations: N) == [.spare("Ebla")] && NationOrder.pointing("Marry this woman", earlier: ["Ebla"], nations: N) == "Marry this woman", "this nation is the one last spoken of")
    }

    @MainActor private static func world(_ path: String, picture: String?) {
        guard let d = FileManager.default.contents(atPath: path), let p = try? PropertyListDecoder().decode(PersistedSession.self, from: d), let c = p.civilization, let dev = MTLCreateSystemDefaultDevice() else { print("cannot open"); return }
        let view = MTKView(frame: NSRect(x: 0, y: 0, width: 64, height: 64), device: dev); view.isPaused = true; view.colorPixelFormat = .bgra8Unorm_srgb; view.depthStencilPixelFormat = .depth32Float; let r = Renderer(device: dev, view: view), t = TerrainGenerator(seed: p.worldSeed, displayName: p.worldName).generate(); r.installWorld(t); if let s = p.sim { r.restoreSimulation(snapshot: s) }
        func open(_ c: CivSnapshot) -> CivilizationSimulation { let v = CivilizationSimulation(weather: r.sim); _ = v.restore(snapshot: c, terrain: t); return v }
        let civ = open(c); civ.setResourceDeposits(p.resourcesByWorld?.values.first { !$0.isEmpty } ?? []); r.sim.civilization = civ
        func living() -> [Int] { civ.nations.indices.filter { civ.nations[$0].isFounded && civ.nations[$0].isAlive } }
        func N(_ i: Int) -> Nation { civ.nations[i] }; func name(_ i: Int) -> String { civ.nations[i].name }; func run(_ years: Double) { for _ in 0..<Int(years * 24) { civ.advance(dtDays: 15.2, weather: r.sim) } }
        func tell(_ i: Int, _ o: NationOrder...) -> [String] { let d = civ.obeyNation(N(i).id, o); print("   ", o, "→", d); return d }
        let all = living(); check(all.allSatisfy { N($0).leader?.family != nil }, "every leader has a family: \(all.prefix(6).map { i in let l = N(i).leader!, f = l.family!; return "\(l.name) \(l.age(on: civ.elapsedDayCount)): \(f.spouse?.name ?? "single"), \(f.children.count)" })")
        check(all.allSatisfy { i in let l = N(i).leader!, f = l.family!; return f.children.allSatisfy { k in k.born <= civ.elapsedDayCount && (k.born - l.bornDay) / 365 > 18 && (f.spouse.map { (k.born - $0.born) / 365 > 18 } ?? true) } }, "nobody is a parent before 18")
        // Two neighbours at peace, and a third.
        guard let a = all.first(where: { i in civ.activeWars(forNationIndex: i).isEmpty && civ.landNeighbours(ofNationIndex: i).contains { civ.activeWars(forNationIndex: $0).isEmpty } }), let b = civ.landNeighbours(ofNationIndex: a).first(where: { civ.activeWars(forNationIndex: $0).isEmpty }) else { print("no neighbours"); return }
        _ = tell(a, .attack(name(b))); check(civ.atWar(a, b) && N(a).ordered(.war, N(b).id), "war"); _ = civ.makePeace(nationID: N(b).id); check(civ.atWar(a, b), "no ruler ends a war that God ordered")
        let w0 = civ.wars.count; _ = tell(a, .spare(name(b))); check(!civ.atWar(a, b) && civ.wars.count == w0 - 1 && !N(a).ordered(.war), "let them be: the war is over"); check(civ.forbidden(attacker: a, defender: b) && !civ.forbidden(attacker: b, defender: a) && !civ.declareWar(byNationID: N(a).id, onNationID: N(b).id), "it cannot attack them")
        _ = tell(a, .attack(name(b))); check(!N(a).ordered(.spare) && civ.atWar(a, b), "the newest order counts"); _ = tell(a, .peace("")); check(!civ.atWar(a, b), "peace")
        _ = tell(a, .friend(name(b))); let link = { civ.tradeLinks.first { $0.a == min(a, b) && $0.b == max(a, b) }?.strength ?? 0 }; check(civ.forbidden(attacker: b, defender: a) && civ.forbidden(attacker: a, defender: b) && link() > 0.3, "friends: neither attacks, trade \(link())")
        _ = tell(a, .embargo(name(b))); check(link() == 0 && civ.makeTradeDeal(a: a, b: b).hasPrefix("No deal"), "no trade"); civ.advance(dtDays: 30, weather: r.sim); check(link() == 0, "and none grows again"); _ = tell(a, .trade(name(b), ["wheat", "iron"])); civ.advance(dtDays: 2, weather: r.sim); check(link() >= 0.7 && !N(a).ordered(.embargo), "trade again \(link())")
        check(tell(a, .attack("Atlantis")).first?.hasPrefix("Not done") == true, "an unknown nation is said to be unknown")
        // Family.
        let l0 = N(a).leader!; _ = tell(a, .marry("Livia", nil)); let s = N(a).leader!.family!.spouse!, age = (civ.elapsedDayCount - s.born) / 365.2425; check(s.name == "Livia" && s.female != l0.female && age >= 18 && PortraitLibrary.image(s.portrait ?? "") != nil, "married Livia, \(Int(age))"); let k0 = N(a).leader!.family!.children.count
        _ = tell(a, .nameChild("Naru", true), .children(3)); let id0 = l0.id
        let ruler = all.first { $0 != a && $0 != b }; if let q = ruler { let m = N(q).leader!; _ = tell(b, .marry(m.name, name(q))); check(N(b).leader!.family!.spouse?.rules == N(q).id && N(q).leader!.family!.spouse?.name == N(b).leader!.name, "two rulers are married to each other") }
        // The state.
        for o: NationOrder in [.research("Writing"), .research("zeppelin dentistry"), .tax(.to(12)), .spend("education", .more), .give(name(b), 50), .farm, .town(true), .land(true), .births(true), .government("republic"), .temper("warlike"), .faith("Way of Light", .one), .nameCity("capital", "Newhaven"), .deed("forgave an old enemy")] { _ = tell(a, o) }
        check(N(a).government == .republic && civ.cities.contains { $0.name == "Newhaven" } && civ.faiths.contains { $0.name == "Way of Light" }, "government, name and religion"); let goal = N(a).decrees?.first { $0.kind == .goal }?.tech; if let goal { check(TechTree.chain(to: goal).contains(N(a).currentTech ?? -1), "they work towards it: \(N(a).currentTech.flatMap { TechTree.tech($0)?.name } ?? "-")") }
        let snap = civ.makeSnapshot(), e = PropertyListEncoder(); e.outputFormat = .binary; let back = open(try! PropertyListDecoder().decode(CivSnapshot.self, from: e.encode(snap))); check(back.nations.map(\.decrees) == civ.nations.map(\.decrees) && back.nations.map { $0.leader?.family } == civ.nations.map { $0.leader?.family } && back.nations.map(\.deeds) == civ.nations.map(\.deeds), "saved and read again")
        // An answer that carries an order, and one that forgot it.
        let id = N(a).id; civ.addNationWord(nationID: id, leaderID: N(a).leader!.id, byGod: true, text: "Let \(name(b)) be"); _ = civ.answer(nationID: id, leaderID: N(a).leader!.id, asked: "Let \(name(b)) be", raw: "As you wish, Lord. Not a spear shall be raised against them."); check(N(a).leader!.talk?.last?.done?.first?.contains("will not attack") == true && civ.forbidden(attacker: a, defender: b), "obeyed in words alone, it is still done: \(N(a).leader!.talk?.last?.done ?? [])")
        civ.addNationWord(nationID: id, leaderID: N(a).leader!.id, byGod: true, text: "How many children do you have?"); _ = civ.answer(nationID: id, leaderID: N(a).leader!.id, asked: "How many children do you have?", raw: "They fill the whole house with noise, and I would not miss one of them."); check(N(a).leader!.talk?.last?.done == nil, "a question changes nothing")
        if let picture { pictures(civ, a, picture) }
        var town = LeaderBrief(leader: N(a).leader!, era: N(a).era, day: civ.elapsedDayCount); town.city = "Newhaven"; town.season = "Summer"; town.weather = "Clear"; print("--- prompt\n" + NationMind.prompt(civ.brief(a, town: town)) + "\n---")
        // Twelve years: children come, and nobody breaks God's word.
        var broke = 0; let peace = tell(a, .friend(name(b))); _ = peace; for _ in 0..<12 { run(1); if civ.nations[a].isAlive, civ.nations[b].isAlive, civ.atWar(a, b) { broke += 1 } }; check(broke == 0, "friends for twelve years")
        let l1 = N(a).leader; if l1?.id == id0 { let f = l1!.family!; check(f.children.count == k0 + 3 || f.partner(civ.elapsedDayCount) == nil, "three more children: \(f.children.suffix(3).map { "\($0.name) \($0.female ? "f" : "m")" })"); check(f.children.contains { $0.name.hasPrefix("Naru") && $0.female }, "the first is called Naru") } else { print("     the leader died in the meantime; children stand in the deeds: \(N(a).deeds?.filter { $0.text.contains(" had a ") }.map(\.text) ?? [])") }
        let (x, y) = (N(a).leader!.name, tell(a, .stepDown(nil))); check(N(a).leader!.name != x && !y.isEmpty && N(a).ordered(.friend, N(b).id), "the next leader keeps God's orders")
    }

    /// The panel as it stands beside the globe, and a real press on its button.
    @MainActor private static func pictures(_ civ: CivilizationSimulation, _ a: Int, _ path: String) {
        let app = AppState(); app.nations = civ.nations; app.cities = civ.cities; app.civilDays = civ.elapsedDayCount; app.aiProvider = .ollamaLocal; app.leaderNationID = civ.nations[a].id
        func shot(_ s: String) { let v = NSHostingView(rootView: NationLeaderPanel().environmentObject(app)), w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 340, height: 620), styleMask: [.borderless], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.contentView = v; RunLoop.main.run(until: Date(timeIntervalSinceNow: 1.2))
            let b = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: b); try? b.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path + s + ".png")) }
        shot("_talk"); NationTalk.shared.draft = "Make friends with them"; shot("_typing"); check(app.speakingToNation, "time stands still while God speaks"); NationTalk.shared.draft = ""; app.leaderNationID = civ.nations.indices.first { $0 != a && civ.nations[$0].leader != nil && civ.nations[$0].decrees == nil }.map { civ.nations[$0].id }; shot("_new"); check(!app.speakingToNation, "and goes on afterwards")
    }
}
