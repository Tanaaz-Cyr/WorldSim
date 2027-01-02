import AppKit
import MetalKit
import SwiftUI

/// Developer tool: fights a battle off screen and saves stills, without opening
/// the app or touching the saved session.
///
///   WorldSim --battle-shot out.png era=5 [era2=… run=20 hour=15 biome=6 coast=1 …] [--battle-shot …]
///   run is the seconds fought before the picture; stats=1 prints the course of the battle instead.
enum BattleTool {
    static func runIfRequested() -> Bool {
        let args = Array(CommandLine.arguments.dropFirst()); if args.first == "--leader-check" { MainActor.assumeIsolated { leaders(args.dropFirst().first, picture: args.dropFirst(2).first) }; return true }; guard args.contains("--battle-shot") else { return false }
        var shots: [[String: String]] = []
        for a in args { if a == "--battle-shot" { shots.append([:]); continue }; guard !shots.isEmpty else { continue }; if let eq = a.firstIndex(of: "=") { shots[shots.count - 1][String(a[..<eq])] = String(a[a.index(after: eq)...]) } else { shots[shots.count - 1]["out"] = a } }
        for s in shots { autoreleasepool { render(s) } }
        return true
    }

    /// `--leader-check [copy.plist [pictures]]`: the hours old armies fight at, and the leaders of every nation in a saved world.
    @MainActor private static func leaders(_ path: String?, picture: String?) {
        func check(_ ok: Bool, _ s: String) { print(ok ? "PASS" : "FAIL", s) }
        var dark = 0, kept = 0, moved = 0, polar = 0; for lat in stride(from: -85.0, through: 85, by: 5) { for day in stride(from: 1, to: 365, by: 7) { for h in 0..<48 { let s = Double(h) * 1800, b = BattleHours.begins(era: 9, latitude: lat, day: day, seconds: s)!, l = BattleHours.light(latitude: lat, day: day)
            if l.to <= l.from { polar += 1; if b != 43200 { dark += 1 }; continue }; if b == s { kept += 1 } else { moved += 1 }; for t in [0.0, 120, 3000, 90000] { if BattleHours.elevation(latitude: lat, day: day, seconds: BattleHours.hour(from: b, after: t, latitude: lat, day: day)) < 3.5 { dark += 1 } } } } }
        check(dark == 0, "no battle in the dark before the Electric Age: \(kept) hours kept, \(moved) moved to the morning, \(polar) at noon of the polar night"); check(BattleHours.begins(era: 10, latitude: 40, day: 100, seconds: 3600) == nil, "from the Electric Age on they fight at any hour")
        guard let path, let d = FileManager.default.contents(atPath: path), let p = try? PropertyListDecoder().decode(PersistedSession.self, from: d), let c = p.civilization, let dev = MTLCreateSystemDefaultDevice() else { return }
        let view = MTKView(frame: NSRect(x: 0, y: 0, width: 64, height: 64), device: dev); view.isPaused = true; view.colorPixelFormat = .bgra8Unorm_srgb; view.depthStencilPixelFormat = .depth32Float; let r = Renderer(device: dev, view: view), t = TerrainGenerator(seed: p.worldSeed, displayName: p.worldName).generate(); r.installWorld(t); if let s = p.sim { r.restoreSimulation(snapshot: s) }
        let civ = CivilizationSimulation(weather: r.sim); r.sim.civilization = civ; check(civ.restore(snapshot: c, terrain: t), "the saved world opens")
        // Every pair of nations in this world, drawn up as the app would: does each battle come to an end by itself?
        if ProcessInfo.processInfo.environment["WARS"] != nil {
            let real = civ.wars.map { ($0.attacker, $0.defender, civ.warFrontLocation($0), civ.warTerrainInfo(for: $0).battleCell, civ.warSeaAirInfo(for: $0).coastal, $0.id.uuidString.utf8.reduce(UInt64(7)) { $0 &* 31 &+ UInt64($1) }, civ.warAssessment(for: $0)) }; print("wars now:", real.count)
            let alive = civ.nations.indices.filter { civ.nations[$0].isAlive && civ.nations[$0].isFounded }; var jobs: [(String, BattleSetup, CityMapLayout)] = []
            func side(_ i: Int, _ k: Float, _ b: Biome) -> BattleSide { let n = civ.nations[i], c = civ.cities.first { $0.id == n.capitalCityID }; return BattleSide(nation: n, strength: k, capital: c, biome: b, temperature: 15) }
            func add(_ tag: String, _ i: Int, _ j: Int, cell: Int, coastal: Bool, seed: UInt64, ratio: Float) { let prof = r.sim.cityTerrainProfile(forCellIndex: cell); jobs.append(("\(tag) \(civ.nations[i].name) v \(civ.nations[j].name) ratio \(ratio) coast \(coastal)", BattleSetup(seed: seed, sides: [side(i, ratio, .grassland), side(j, 1 / ratio, .grassland)], coastal: coastal), BattleScene.layout(.init(seed: seed, biome: .grassland, elevation: prof.elevation, ruggedness: prof.ruggedness, mountains: r.sim.nearbyMountains(forCellIndex: cell), coastal: coastal)))) }
            for w in real { for q in 0..<6 { add("WAR", w.0, w.1, cell: w.3 ?? 0, coastal: w.4, seed: w.5 &+ UInt64(q), ratio: Float(clampd(w.6.attackerScore / max(1e-9, w.6.defenderScore), 0.33, 3))) } }
            for (x, i) in alive.enumerated() { for (y, j) in alive.enumerated() where i != j { add("pair", i, j, cell: civ.cities.first { $0.ownerIndex == j }?.cellIndex ?? 0, coastal: (x + y) % 3 == 0, seed: UInt64(x * 97 + y * 13 + 5), ratio: [0.33, 0.6, 1, 1.7, 3][(x * 3 + y) % 5]) } }
            let lock = NSLock(); var stuck = 0, longest: Float = 0; DispatchQueue.concurrentPerform(iterations: jobs.count) { q in let (tag, s, l) = jobs[q], g = CityGround(l, development: 0, field: true), m = BattleSim(s, ground: { g.height($0 * cityMetre) / cityMetre }, shore: s.coastal ? l.shoreDistance / cityMetre : nil); while m.fought == nil, m.time < 400 { m.strength = s.sides.map(\.strength); m.step(1 / 30) }
                lock.lock(); longest = max(longest, m.time); if m.fought == nil { stuck += 1 }; if m.fought == nil || tag.hasPrefix("WAR") { print(m.fought == nil ? "STUCK" : "ended \(Int(m.time)) s", tag, m.count.map { "foot \($0.men) horse \($0.riders) guns \($0.guns)" }, m.start.map { "of \($0.men) \($0.riders) \($0.guns)" }, m.plans.map(\.name), m.broken) }; lock.unlock() }
            check(stuck == 0, "\(jobs.count) battles between the nations of this world end by themselves, the longest after \(Int(longest)) s, stuck \(stuck)"); return
        }
        func living() -> [Nation] { civ.nations.filter { $0.isFounded && $0.isAlive } }
        func whole() -> Bool { living().allSatisfy { n in n.leader != nil && n.leaderCandidates?.count == 10 && !n.leaderCandidates!.contains { $0.id == n.leader!.id } } && civ.nations.filter { !$0.isAlive }.allSatisfy { $0.leader == nil } }
        check(whole(), "\(living().count) living nations have a leader and ten candidates"); for n in living().prefix(12) { print("  \(n.name): \(n.leaderTitle) \(n.leader!.name), \(n.leader!.age(on: civ.elapsedDayCount)), intelligence \(Int(n.leader!.traits.intelligence * 100)), \(BattlePlan.skill(Float(n.leader!.traits.intelligence)))") }
        let n0 = living()[0], pick = n0.leaderCandidates!.min { $0.traits.intelligence < $1.traits.intelligence }!; check(civ.selectNationLeader(nationID: n0.id, candidateID: pick.id), "the player picks another leader"); let n1 = civ.nations.first { $0.id == n0.id }!; check(n1.leader?.id == pick.id && n1.leader?.chosenByPlayer == true && (n1.leaderCandidates!.contains { $0.id == n0.leader!.id } || n0.leader!.age(on: civ.elapsedDayCount) >= 64) && whole(), "who leads now, and the former leader (\(n0.leader!.age(on: civ.elapsedDayCount))) is on the list, unless past 64")
        let e = PropertyListEncoder(); e.outputFormat = .binary; let back = try! PropertyListDecoder().decode(CivSnapshot.self, from: e.encode(civ.makeSnapshot())), again = CivilizationSimulation(weather: r.sim); _ = again.restore(snapshot: back, terrain: t); check(again.nations.map { $0.leader?.id } == civ.nations.map { $0.leader?.id }, "leaders are saved and opened again")
        if let picture { let app = AppState(); app.nations = civ.nations; app.cities = civ.cities; app.detailsNationID = n0.id
            for list in [false, true] { app.choosingNationLeader = list; let v = NSHostingView(rootView: ModalOverlayView().environmentObject(app)), w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1060, height: 760), styleMask: [.borderless], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.contentView = v; RunLoop.main.run(until: Date(timeIntervalSinceNow: 1))
                let b = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: b); try? b.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: picture + (list ? "_list.png" : ".png"))) } }
        let old = Dictionary(uniqueKeysWithValues: living().map { ($0.id, $0.leader!.id) }); var fine = true, years = 0; while years < 60 { for _ in 0..<12 { civ.advance(dtDays: 30.4, weather: r.sim) }; years += 1; fine = fine && whole() }
        check(fine && living().contains { old[$0.id] != nil && old[$0.id] != $0.leader!.id }, "in 60 years leaders die and others follow, and no nation is ever without one: \(living().filter { old[$0.id] != nil && old[$0.id] != $0.leader!.id }.count) of \(living().count) changed")
    }

    /// A typical army of an era, for trying things out.
    static func side(_ o: [String: String], _ k: Int) -> BattleSide {
        func d(_ n: String, _ v: Double) -> Double { o[n + (k == 1 ? "2" : "")].flatMap(Double.init) ?? o[n].flatMap(Double.init) ?? v }
        let e = Int(d("era", 5)); var s = BattleSide(); s.name = k == 0 ? "Attacker" : "Defender"; s.era = e; s.color = k == 0 ? SIMD3(0.75, 0.05, 0.05) : SIMD3(0.04, 0.17, 0.82)
        s.infantry = [0.6, 0.5, 0.45, 0.44, 0.45, 0.36, 0.34, 0.6, 0.6, 0.6, 0.5, 0.5, 0.45, 0.5][e]; s.missile = e <= 6 ? [0.4, 0.2, 0.18, 0.16, 0.2, 0.24, 0.3][e] : 0; s.cavalry = [0, 0.28, 0.35, 0.27, 0.35, 0.28, 0.2, 0.2, 0.2, 0.1, 0.06, 0, 0, 0][e]; s.guns = [0, 0, 0, 0.13, 0, 0.12, 0.16, 0.2, 0.2, 0.3, 0.22, 0.15, 0.15, 0.15][e]; s.armour = e >= 10 ? 0.28 : 0
        s.air = Int(d("air", e >= 13 ? 5 : e == 12 ? 4 : e == 11 ? 3 : e == 10 ? 1 : 0)); s.naval = Int(d("naval", Double([0, 0, 1, 1, 1, 2, 2, 3, 3, 4, 5, 6, 7, 8][e]))); s.planes = s.air > 0 ? 40 : 0; s.ships = s.naval > 0 ? 40 : 0; s.strength = Float(d("strength", 1)); s.leader = BattleLeader(name: k == 0 ? "Aksel" : "Dorian", title: "King", intelligence: Float(d("iq", 0.65)))
        s.climate = CityWardrobe.Climate(latitude: Float(d("home", k == 0 ? 45 : 20)), longitude: 0, biome: .grassland, temperature: 15, era: e); return s
    }

    static func setup(_ o: [String: String]) -> (BattleSetup, CityMapLayout, CityMapSnapshot) {
        func d(_ k: String, _ v: Double) -> Double { o[k].flatMap(Double.init) ?? v }
        let coast = d("coast", 0) > 0, s = BattleSetup(seed: UInt64(d("seed", 5)), sides: [side(o, 0), side(o, 1)], coastal: coast)
        let mountains = d("hills", 0) > 0 ? [CityMountain(dirX: 0.3, dirZ: -1, elevation: 0.7, radius: 3, permanentSnow: true), CityMountain(dirX: -0.7, dirZ: -0.8, elevation: 0.5, radius: 3, permanentSnow: false)] : []
        let layout = BattleScene.layout(.init(seed: UInt64(d("seed", 5)), biome: Biome(rawValue: UInt8(d("biome", 6))) ?? .grassland, elevation: Float(d("elev", 0.2)), ruggedness: Float(d("rug", 0.1)), mountains: mountains, coastal: coast))
        var n = CityMapSnapshot.sample(population: 0, development: Double(s.sides.map(\.era).max()!)); n.latitude = d("lat", 42); n.longitude = 0; n.localSeconds = d("hour", 15) * 3600; n.calendarDay = Int(d("day", 180)); n.temperatureC = d("temp", 18); n.cloudPct = d("cloud", 20); n.season = CitySeason(rawValue: Int(d("season", 2))) ?? .summer
        if d("rain", 0) > 0 { n.condition = .rain }; if d("snow", 0) > 0 { n.condition = .snow }
        return (s, layout, n)
    }

    private static func render(_ o: [String: String]) {
        func d(_ k: String, _ v: Double) -> Double { o[k].flatMap(Double.init) ?? v }
        let (s, layout, snap) = setup(o)
        if let n = o["duel"].flatMap(Int.init) {      // duel=20: that many battles for every pair of leaders' minds, each fought from both ends
            var won = Array(repeating: [Int](repeating: 0, count: 4), count: 4), plans: [String: (Int, Int)] = [:], long: Float = 0, open = 0; let mind: [Float] = [0.30, 0.48, 0.64, 0.85]
            for a in 0..<4 { for b in 0..<4 where a != b { for k in 0..<n { var t = s; t.seed = UInt64(k * 131 + a * 7 + b); t.sides[0].leader.intelligence = mind[a]; t.sides[1].leader.intelligence = mind[b]; let m = BattleSim(t, ground: { _ in 0 }, shore: nil); while m.fought == nil, m.time < 300 { m.step(1 / 30) }
                long = max(long, m.time); if m.fought == nil { open += 1 }; if m.fought == 0 { won[a][b] += 1 } else if m.fought == 1 { won[b][a] += 1 }; for (q, p) in m.plans.enumerated() where [a, b][q] == 3 { var v = plans[p.name] ?? (0, 0); v.1 += 1; if m.fought == q { v.0 += 1 }; plans[p.name] = v } } } }
            func pct(_ a: Int, _ b: Int) -> String { "\(Int((Double(won[a][b]) / Double(max(1, won[a][b] + won[b][a])) * 100).rounded()))%" }
            print("era \(s.sides[0].era): plain>none \(pct(1, 0)) able>none \(pct(2, 0)) able>plain \(pct(2, 1)) master>none \(pct(3, 0)) master>plain \(pct(3, 1)) master>able \(pct(3, 2)) | longest \(Int(long)) s, unfinished \(open) |", plans.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value.0)/\($0.value.1)" }.joined(separator: ", ")); return
        }
        if o["stats"] != nil {
            let g = CityGround(layout, development: 0, field: true), sim = BattleSim(s, ground: { g.height($0 * cityMetre) / cityMetre }, shore: s.coastal ? layout.shoreDistance / cityMetre : nil); let t0 = CACurrentMediaTime(); var n = 0, worst = 0.0, more = 0, odd = 0, last = sim.count, over: (Int, Float)?
            for k in 0..<Int(d("run", 120)) {
                if k % 20 == 0 { let c = sim.count; print("era \(s.sides[0].era) t=\(k)", c.map { "men \($0.men) horse \($0.riders) guns \($0.guns) tanks \($0.tanks) ships \($0.ships) planes \($0.planes) | fallen \($0.fallen) fled \($0.fled) captured \($0.captured) sunk \($0.shipsLost) shot down \($0.planesLost) wrecked \($0.vehiclesLost)" }.joined(separator: "  ##  "), "puffs \(sim.puffs.count) corpses \(sim.corpses.count) front \(Int(front(sim)))") }
                if k == Int(d("end", 1e9)) { sim.outcome = Int(d("winner", 0)) }
                for _ in 0..<30 { let a = CACurrentMediaTime(); sim.step(1 / 30); worst = max(worst, CACurrentMediaTime() - a); n += 1; for k in 0..<2 { let c = sim.count[k], l = last[k]; if c.men > l.men || c.riders > l.riders || c.guns > l.guns || c.tanks > l.tanks || c.ships > l.ships || c.planes > l.planes { more += 1 } }; last = sim.count; for k in 0..<2 { let c = last[k]; if c.standing + c.fled + c.captured + c.fallen - c.planesLost - 30 * c.shipsLost != sim.start[k].standing { odd += 1 } }; if let f = sim.fought, over == nil { over = (f, sim.time) } } }
            print(more == 0 ? "PASS" : "FAIL", "nobody is added after the start"); print(odd == 0 ? "PASS" : "FAIL", "everyone is fighting, fallen, fled or captured"); print(over != nil ? "PASS" : "FAIL", over.map { "won by \($0.0) after \(Int($0.1)) s" } ?? "no end", "·", sim.start.map { "started with \($0.men)+\($0.riders) men, \($0.guns) guns, \($0.tanks) tanks, \($0.ships) ships, \($0.planes) planes" }.joined(separator: " ## "), "· fallen", sim.count.map(\.fallen), "fled", sim.count.map(\.fled), "captured", sim.count.map(\.captured), "freed", sim.count.map(\.freed))
            print(String(format: "step %.2f ms, slowest %.1f ms", (CACurrentMediaTime() - t0) / Double(n) * 1000, worst * 1000)); return
        }
        if let p = o["windowui"] { MainActor.assumeIsolated {      // windowui=x.png: the battle window after run seconds (the field itself is not drawn)
            var s = s; for k in 0..<2 { var c = City(name: "Test", cellIndex: 3, lat: 40, lon: 0, ownerIndex: k, founderIndex: k, isCapital: true, population: 900, foundedDay: 0); s.sides[k].leader.person = CityLeadership.person(for: &c, among: [], day: 0, era: s.sides[k].era, region: 1, pictured: [:]) }; let b = BattleScene(s), m = CityMaterials.shared(MTLCreateSystemDefaultDevice()!); var input = CityWorld.Input(layout: layout, development: snap.development, previousDevelopment: nil, population: 0, trade: 0, season: snap.season, seasonStrength: 0.5); input.field = true; b.prepare(world: CityWorld(input), materials: m); b.ready = true; for _ in 0..<Int(d("run", 20) * 30) { b.sim.step(1 / 30) }
            func nation(_ k: Int) -> Nation { var n = Nation(name: k == 0 ? "Aurelia" : "Lagash Dominion", color: NationColor(r: k == 0 ? 0.9 : 0.2, g: 0.3, b: k == 0 ? 0.2 : 0.9), attributes: NationAttributes(), government: GovernmentType.allCases[0]); n.researched = Array(repeating: false, count: TechTree.technologies.count); return n }
            let app = AppState(); app.battle = LiveBattle(war: CivWar(attacker: 0, defender: 1, startDay: 0), attacker: nation(0), defender: nation(1), cell: 0, lat: 40, lon: 0, layout: layout, scene: b, region: RegionInfo(), assessment: (0, 0.2, 1.2, 1), ending: nil)
            if let g = o["going"] { app.paused = g == "paused"; app.speedIndex = g == "16" ? 2 : 0; app.yearPerSecond = g == "year" }      // going=paused|16|year: how the game runs when the window opens
            let v = NSHostingView(rootView: BattleWindowView().environmentObject(app)), win = ToolWindow(contentRect: NSRect(x: 0, y: 0, width: d("w", 980), height: 620), styleMask: [.borderless], backing: .buffered, defer: false); win.isReleasedWhenClosed = false; win.appearance = NSAppearance(named: .darkAqua); win.contentView = v; if o["click"] != nil { win.alphaValue = 0; win.ignoresMouseEvents = true; win.orderBack(nil) }; RunLoop.main.run(until: Date(timeIntervalSinceNow: 1))
            func picture(_ p: String) { let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r); try? r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: p)) }
            picture(p)
            if let c = o["click"]?.split(separator: ",").compactMap({ Double($0) }), c.count == 2 {      // click=x,y from the bottom left: press there, and say how the game runs before and after
                let was = (app.paused, app.speed)
                for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] { win.sendEvent(NSEvent.mouseEvent(with: t, location: NSPoint(x: c[0], y: c[1]), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!); RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2)) }
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.8)); picture(p.replacingOccurrences(of: ".png", with: "_clicked.png"))
                print("paused \(was.0) at \(was.1)x -> paused \(app.paused) at \(app.speed)x", !app.paused && app.speed == 1 ? "PASS" : "FAIL") } }; return }
        guard let device = MTLCreateSystemDefaultDevice() else { return }; let w = Int(d("w", 1600)), h = Int(d("h", 1000))
        if let n = o["reopen"].flatMap(Int.init) {      // open and leave battles while frames are still being drawn
            for k in 0..<n { autoreleasepool {
                let v = CityMTKView(frame: NSRect(x: 0, y: 0, width: 1200, height: 750), device: device); v.colorPixelFormat = .bgra8Unorm; v.isPaused = true; v.layout()
                let r = CitySceneRenderer(device: device, view: v); r.battle = BattleScene(s); v.renderer = r; v.delegate = r; r.update(layout: layout, snapshot: snap)
                let end = CACurrentMediaTime() + (k % 3 == 0 ? 0.02 : 1.8); while CACurrentMediaTime() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.005)); v.draw() }; for _ in 0..<3 { v.draw() } } }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 2)); print("reopened \(n) times without a crash"); return
        }
        if o["again"] != nil {      // leave a battle and come back to it: the same people, the fallen still fallen
            let b = BattleScene(s); var was: [BattleCount] = []
            for k in 0..<2 { autoreleasepool {
                let v = CityMTKView(frame: NSRect(x: 0, y: 0, width: 1200, height: 750), device: device); v.colorPixelFormat = .bgra8Unorm; v.isPaused = true; v.framebufferOnly = false; v.layout()
                let r = CitySceneRenderer(device: device, view: v); r.battle = b; v.renderer = r; v.delegate = r; r.update(layout: layout, snapshot: snap); let end = CACurrentMediaTime() + 24
                while CACurrentMediaTime() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.005)); v.draw(); if k == 1, b.ready { break } }
                let c = b.sim.count; if k == 1 { print(zip(c, was).allSatisfy { $0.men <= $1.men && $0.fallen >= $1.fallen && $0.fallen > 0 } ? "PASS" : "FAIL", "left with \(was.map(\.men)) men, \(was.map(\.fallen)) fallen; back with \(c.map(\.men)), \(c.map(\.fallen)); started with \(b.sim.start.map(\.men))"); for _ in 0..<40 { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.03)); v.draw() }; print("drawn again:", r.liveState) }; was = c } }; return
        }
        if o["live"] != nil { live(s, layout, snap, device, o); return }
        let view = MTKView(frame: NSRect(x: 0, y: 0, width: w, height: h), device: device); view.colorPixelFormat = .bgra8Unorm; view.framebufferOnly = false; view.autoResizeDrawable = false; view.isPaused = true; view.drawableSize = CGSize(width: w, height: h)
        let r = CitySceneRenderer(device: device, view: view), b = BattleScene(s); r.battle = b; b.showMarkers = d("marks", 1) > 0; r.update(layout: layout, snapshot: snap); r.synchronous = true; r.debugCamera(o); r.draw(in: view)
        weather(b.sim, snap, biome: layout.biome, wind: SIMD2(Float(d("wind", 2)), 0.6)); for _ in 0..<Int(d("run", 20) * 30) { b.sim.step(1 / 30) }; if let e = o["winner"].flatMap(Int.init) { b.sim.outcome = e; for _ in 0..<120 { b.sim.step(1 / 30) } }
        if let k = o["on"] { aim(k, b.sim, r, o) }
        if o["engine"] != nil { r.draw(in: view); r.tryEngine(); return }
        if let p = o["sound"] { r.draw(in: view); print(r.record(d("secs", 20), to: p)); return }
        for _ in 0..<2 { r.draw(in: view) }
        if let n = o["bench"].flatMap(Int.init) {
            r.synchronous = false; var cpu = 0.0, gpu = 0.0; for _ in 0..<n { let t0 = CACurrentMediaTime(); r.draw(in: view); cpu += CACurrentMediaTime() - t0; let c = r.queue.makeCommandBuffer()!; c.commit(); c.waitUntilCompleted(); gpu += r.lastGPUTime }
            print(String(format: "bench %dx%d cpu %.1f ms gpu %.1f ms", w, h, cpu / Double(n) * 1000, gpu / Double(n) * 1000)); return }
        guard let tex = view.currentDrawable?.texture else { print("no drawable"); return }
        r.draw(in: view); let done = r.queue.makeCommandBuffer()!; done.commit(); done.waitUntilCompleted(); CityShot.save(tex, w, h, o["out"] ?? "/tmp/battle.png"); print("wrote", o["out"] ?? "", r.stats)
    }
    private static func front(_ s: BattleSim) -> Float { var a: Float = 0, n: Float = 0; for f in s.fighters where f.alive { a += f.pos.x; n += 1 }; return a / max(n, 1) }
    /// Weather on the field drives smoke, dust and flags.
    static func weather(_ s: BattleSim, _ n: CityMapSnapshot, biome: Biome, wind: SIMD2<Float>) {
        s.wind = wind; s.wet = [.rain, .heavyRain, .thunderstorm, .cyclone].contains(n.condition) ? 1 : n.condition == .lightRain ? 0.5 : 0; s.snow = biome == .iceCap || biome == .seaIce || n.condition == .snow || n.condition == .blizzard || (n.season == .winter && n.temperatureC < 0) ? 1 : 0
        s.dustColor = biome == .desert ? SIMD3(0.62, 0.47, 0.30) : biome == .savanna ? SIMD3(0.45, 0.33, 0.21) : SIMD3(0.34, 0.27, 0.19)
    }
    /// Points the camera at something that is going on: foot, horse, gun, tank, ship, plane.
    private static func aim(_ k: String, _ s: BattleSim, _ r: CitySceneRenderer, _ o: [String: String]) {
        var p: SIMD3<Float>?; let n = Int(o["n"] ?? "0") ?? 0
        func body(_ b: BattleTroop.Body) -> SIMD3<Float>? { let q = s.fighters.filter { $0.alive && s.armies[$0.side][$0.troop].body == b && (b != .foot && b != .rider || $0.target >= 0) }; return q.isEmpty ? nil : { let f = q[(n * 37) % q.count]; return SIMD3(f.pos.x, s.ground(f.pos) + 1, f.pos.y) }() }
        func heart(_ h: BattleFighter.Heart) -> SIMD3<Float>? { let q = s.fighters.filter { $0.alive && $0.heart == h }; return q.isEmpty ? nil : { let f = q[(n * 37) % q.count]; return SIMD3(f.pos.x, s.ground(f.pos) + 1, f.pos.y) }() }
        switch k { case "yield": p = heart(.yields); case "flee": p = heart(.runs); case "crew": p = s.fighters.filter { $0.alive && $0.afoot }.dropFirst(n).first.map { SIMD3($0.pos.x, s.ground($0.pos) + 1, $0.pos.y) }; case "rideryield": p = s.fighters.filter { $0.alive && $0.heart == .yields && s.armies[$0.side][$0.troop].body == .rider }.dropFirst(n).first.map { SIMD3($0.pos.x, s.ground($0.pos) + 1, $0.pos.y) }; case "foot": p = body(.foot); case "horse": p = body(.rider); case "chariot": p = body(.chariot); case "gun": p = body(.gun); case "tank": p = body(.vehicle); case "ship": p = s.ships.isEmpty ? nil : { let q = s.ships[n % s.ships.count]; return SIMD3(q.pos.x, 6, q.pos.y) }(); case "plane": p = s.planes.isEmpty ? nil : s.planes[n % s.planes.count].pos; default: break }
        guard let q = p else { print("nothing to look at"); return }; let u = q * cityMetre; var c = o; c["tx"] = "\(u.x)"; c["ty"] = "\(u.y)"; c["tz"] = "\(u.z)"; r.debugCamera(c)
    }

    /// Fights in a real window for a few seconds and reports how smoothly it ran.
    private static func live(_ s: BattleSetup, _ layout: CityMapLayout, _ snap: CityMapSnapshot, _ device: MTLDevice, _ o: [String: String]) {
        let app = NSApplication.shared; app.setActivationPolicy(.accessory); let win = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 1400, height: 850), styleMask: [.titled], backing: .buffered, defer: false), view = CityMTKView(frame: NSRect(x: 0, y: 0, width: 1400, height: 850), device: device); view.colorPixelFormat = .bgra8Unorm; view.framebufferOnly = false; view.preferredFramesPerSecond = 60
        let t0 = CACurrentMediaTime(), r = CitySceneRenderer(device: device, view: view), b = BattleScene(s); r.battle = b; view.renderer = r; view.delegate = r; r.update(layout: layout, snapshot: snap); win.contentView = view; win.orderFrontRegardless()
        let seconds = Double(o["live"]!) ?? 10; let count = { Int(r.liveState.split(separator: " ")[1]) ?? 0 }; var shown = 0.0, frames0 = 0, t1 = 0.0, gpu: [Double] = []
        let timer = Timer(timeInterval: 0.05, repeats: true) { _ in let t = CACurrentMediaTime() - t0; if shown == 0, b.sim != nil, b.sim.time > 0 { shown = t; print(String(format: "battle on screen after %.2f s", t)) }; if shown > 0, t1 == 0, t > shown + 2 { t1 = t; frames0 = count() }; if t1 > 0 { gpu.append(r.lastGPUTime) }
            if t > seconds { app.stop(nil); app.postEvent(NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0)!, atStart: true) } }
        RunLoop.main.add(timer, forMode: .common); app.run(); timer.invalidate(); let t = CACurrentMediaTime() - t0; print(String(format: "era %d: %.1f frames a second, gpu %.1f ms, drawable %.0fx%.0f", s.sides[0].era, Double(count() - frames0) / (t - t1), gpu.reduce(0, +) / Double(max(1, gpu.count)) * 1000, view.drawableSize.width, view.drawableSize.height))
    }
}

/// A window that takes clicks without being the one in front.
private final class ToolWindow: NSWindow { override var canBecomeKey: Bool { true }; override var isKeyWindow: Bool { true } }
