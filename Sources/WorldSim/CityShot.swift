import AppKit
import MetalKit
import SwiftUI

/// Developer tool: renders the 3D city off screen to PNG files, without opening
/// the app or touching the saved session.
///
///   WorldSim --city-shot out.png [key=value …] [--city-shot out2.png …]
enum CityShot {
    static func runIfRequested() -> Bool {
        let args = Array(CommandLine.arguments.dropFirst())
        guard args.contains("--city-shot") else { return false }
        var shots: [[String: String]] = []
        for a in args {
            if a == "--city-shot" { shots.append([:]); continue }
            guard !shots.isEmpty else { continue }
            if let eq = a.firstIndex(of: "=") {
                shots[shots.count - 1][String(a[..<eq])] = String(a[a.index(after: eq)...])
            } else { shots[shots.count - 1]["out"] = a }
        }
        for s in shots { render(s) }
        return true
    }

    private static func render(_ o: [String: String]) {
        func d(_ k: String, _ v: Double) -> Double { o[k].flatMap(Double.init) ?? v }
        func f(_ k: String, _ v: Double) -> Float { Float(d(k, v)) }
        let dev = d("dev", 12.6)
        let pop = d("pop", 60_000)
        let biome = Biome(rawValue: UInt8(d("biome", 5))) ?? .temperateForest
        let grow: [CityCrop] = o["crops"]?.split(separator: ",").map { CityCrop(name: String($0), share: 1) }
            ?? CivilizationSimulation.localCrops(biome: biome, temp: f("temp", 18), moisture: f("moist", biome == .rainforest ? 0.8 : biome == .savanna ? 0.4 : 0.5), rain: 0, river: f("water", 0) == 1 ? 0.6 : 0, irrigation: 0, agri: Int(d("agri", 1 + dev * 4)))
        var layout = CityMapLayout.make(seed: UInt64(d("seed", 77)), sizeClass: Int(d("size", 6)), foundingEra: Int(d("found", 0)),
                                        waterKind: Int(d("water", 0)), waterSide: Int(d("side", 0)), biome: biome, population: pop,
                                        terrainElevation: f("elev", 0.3), terrainRuggedness: f("rug", 0.12), farming: d("farming", 1) > 0, crops: grow, markets: d("market", dev >= 1 ? 1 : 0) > 0, modern: dev >= 10)
        func faith(_ k: String, _ h: String, _ age: String, _ n: String) -> CityWorship? { o[k].flatMap(FaithForm.init(rawValue:)).map { CityWorship(faith: UUID(uuidString: "00000000-0000-0000-0000-0000000000\(k.count)\(k.count)")!, name: n, form: $0, house: o[h].flatMap(FaithHouse.init(rawValue:)) ?? FaithHistory.house(biome), teachings: (o["teach"] ?? "").split(separator: ",").compactMap { FaithTeaching(rawValue: String($0)) }, share: k == "faith" ? 0.7 : 0.3, begun: o[age].flatMap(Double.init).map { d("day", 197) - $0 } ?? -1e6) } }
        layout.worship = [faith("faith", "house", "age", "Velunism"), faith("faith2", "house2", "age2", "Cult of Tadora"), faith("faith3", "house3", "age3", "Ulu Way")].compactMap { $0 }
        // venues=all or venues=arena,graveyard: stands there; vbuilt=0.4: that far along; vworn=1: neglected; see=arena: look at it
        if let v = o["venues"] { let e = min(13, Int(dev)), day = d("day", 197) - 1 + d("hour", 15) / 24 + (d("lat", 42) >= 0 ? 0 : 182.5); layout.venues = (v == "all" ? VenueKind.allCases.filter { $0.facts.era <= e && $0.facts.people <= pop } : v.split(separator: ",").compactMap { VenueKind(rawValue: String($0)) }).map { k in CityVenueSite(kind: k, begun: o["vbuilt"].flatMap(Double.init).map { day - k.facts.days * $0 } ?? -1e6, worn: o["vworn"] != nil) } }
        if let n = o["saint"] { layout.preacher = CityPreacher(name: "Saint " + n, female: o["lady"] != nil, worship: layout.worship.last ?? CityWorship(faith: UUID(), name: "Velunism", form: .one, house: .church, teachings: [], share: 0.1, begun: -1e6)) }      // saint=Mara lady=1: someone preaches in the square
        CityWorld.checks = o["float"] != nil      // float=1: lists what hangs in the air
        if let p = o["soului"] { MainActor.assumeIsolated { SoulTool.cards(to: p) }; return }      // soului=/tmp/card: the card of someone who talks with God
        if let p = o["windowui"] { MainActor.assumeIsolated {      // windowui=/tmp/w: the city window with its two sides
            for list in [false, true] { CityResidents.first = list; let app = AppState(), c = City(name: "Test", cellIndex: 3, lat: 40, lon: 0, ownerIndex: 0, founderIndex: 0, isCapital: true, population: pop, foundedDay: 0); app.cities = [c]; app.cityMapLayout = layout; app.cityMapCityID = c.id
                let v = NSHostingView(rootView: CityMapWindowView().environmentObject(app)), w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1060, height: 700), styleMask: [.borderless], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.appearance = NSAppearance(named: .darkAqua); w.contentView = v; RunLoop.main.run(until: Date(timeIntervalSinceNow: 2))
                let b = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: b); try? b.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: p + (list ? "_people.png" : "_city.png"))); w.close() } }; return }
        if let p = o["faithui"] { FaithDesigner.picture(to: p, show: o["show"] ?? "new"); return }      // faithui=x.png: the religion card and window
        if let p = o["venueui"] { MainActor.assumeIsolated {      // venueui=x.png: the card of a town in good and in hard times
            func town(_ people: Double, _ era: Int, _ state: Bool, hard: Bool) -> City { var c = City(name: "Test", cellIndex: 3, lat: 40, lon: 0, ownerIndex: 0, founderIndex: 0, isCapital: true, population: people, foundedDay: 0), b = VenueBooks(), gold = people * 400, s = 0.0, d = 0.0; while d < 9000 { let bad = hard && d > 7600, tax = people * 0.3 * Double(max(1, era)) * 0.25 * (bad ? 0.3 : 1); gold += bad ? 0 : tax * 2; _ = b.tend(.init(day: d, days: 10, era: era, people: people, seed: 5, founded: 0, state: state, tax: tax, costs: tax * 0.4, paid: bad ? 0.55 : 1, culture: 1), gold: &gold, spent: &s); d += 10 }; c.venues = b; return c }
            let v = NSHostingView(rootView: HStack(alignment: .top, spacing: 12) { CityVenuesCard(city: town(350, 0, false, hard: false), era: 0, day: 9000); CityVenuesCard(city: town(2600, 5, true, hard: false), era: 5, day: 9000); CityVenuesCard(city: town(9000, 9, true, hard: true), era: 9, day: 9000) }.padding(12).frame(width: 960).background(Color(red: 0.05, green: 0.08, blue: 0.14))); v.frame = NSRect(origin: .zero, size: v.fittingSize); v.layoutSubtreeIfNeeded()
            let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r); try? r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: p)) }; return }
        if let p = o["voices"] { print(CityTongue.shared.sample(UInt64(d("seed", 7)), to: p)); return }
        CityBorn.all = o["old"].flatMap(Double.init); SimClock.shared.run(at: 1, civil: 365.2425 * d("year", 3000))      // old=70: everyone is that old
        CityFeast.always = o["feast"]; CityFeast.clock = o["since"].flatMap(Float.init)      // feast=wedding: one every day; since=1500 looks at it that many seconds in
        CityWorks.pinned = o["pin"].flatMap(Double.init)      // pin=0.4: every building site is that far along
        if o["census"] != nil { for j in CityJobs.summary(layout: layout, era: min(13, Int(dev)), population: pop) { print(j.count, j.name) }; return }
        var snap = CityMapSnapshot.sample(population: pop, development: dev)
        // click=leader exercises the name button's camera action, including during initial loading.
        if o["click"] == "leader" {
            let day = SimClock.shared.civilDay
            snap.leader = CityLeader(name: "Mara Holm", female: true, portrait: "", era: snap.era,
                                     bornDay: day - 40 * CityLife.year, diesDay: day + 20 * CityLife.year, traits: LeaderTraits())
        }
        snap.latitude = d("lat", 42)
        snap.longitude = d("lon", 0)
        snap.localSeconds = d("hour", 15) * 3600
        snap.calendarDay = Int(d("day", o["season"].flatMap(Int.init).map { [15, 105, 197, 288][$0 & 3] } ?? 197))
        snap.temperatureC = d("temp", 18)
        snap.cloudPct = d("cloud", 15)
        if d("rain", 0) > 0 { snap.condition = [.lightRain, .rain, .heavyRain][min(2, max(0, Int(d("rain", 0)) - 1))] }; snap.wealthPerCapita = d("wealth", 2.4)
        if d("snow", 0) > 0 { snap.condition = .snow }
        snap.seasonStrength = f("strength", max(0.12, min(1, (abs(snap.latitude) - 8) / 55)))
        snap.season = CitySeason(rawValue: Int(d("season", Double([59, 151, 243, 334].firstIndex { Int(snap.growDay) % 365 < $0 } ?? 0)))) ?? .summer

        if o["card"] != nil {      // the professions as the city window lists them, and the label of a person
            MainActor.assumeIsolated { let v = NSHostingView(rootView: CityJobsCard(layout: layout, snap: snap).frame(width: 300).background(Color(red: 0.05, green: 0.08, blue: 0.14))); v.frame = NSRect(origin: .zero, size: v.fittingSize); v.layoutSubtreeIfNeeded()
                let c = CityMTKView(frame: NSRect(x: 0, y: 0, width: 600, height: 300), device: nil); c.name(("Vine grower", "hoeing between the grapes")); c.name(("Blacksmith", "forging at the anvil"))
                for (n, q) in [("", v as NSView), ("_plate", c.subviews[0])] { if let b = q.bitmapImageRepForCachingDisplay(in: q.bounds) { q.cacheDisplay(in: q.bounds, to: b); try? b.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: (o["out"] ?? "/tmp/card.png") .replacingOccurrences(of: ".png", with: n + ".png"))) } }; print("plate", c.subviews[0].frame) }
            return
        }
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let w = Int(d("w", 1600)), h = Int(d("h", 1000))
        if let n = o["reopen"].flatMap(Int.init) {      // leave and re-enter the city while frames are still being drawn
            for k in 0..<n { autoreleasepool {
                let v = CityMTKView(frame: NSRect(x: 0, y: 0, width: 1200, height: 750), device: device); v.colorPixelFormat = .bgra8Unorm; v.isPaused = true; v.layout()
                let r = CitySceneRenderer(device: device, view: v); v.renderer = r; v.delegate = r; r.update(layout: layout, snapshot: snap)
                let end = CACurrentMediaTime() + (k % 3 == 0 ? 0.02 : 1.2); while CACurrentMediaTime() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.005)); v.draw() }
                for _ in 0..<3 { v.draw() }
            } }
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 2)); print("reopened \(n) times without a crash"); return
        }
        if o["live"] != nil { live(layout, snap, device, o); return }
        CityBeard.all = o["beard"].flatMap(Int.init).flatMap(CityBeard.init)      // beard=0…5: short, full, long, goatee, moustache, whiskers
        let view = MTKView(frame: NSRect(x: 0, y: 0, width: w, height: h), device: device)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = false
        view.autoResizeDrawable = false
        view.isPaused = true
        view.drawableSize = CGSize(width: w, height: h)
        let r = CitySceneRenderer(device: device, view: view)
        r.update(layout: layout, snapshot: snap)
        r.synchronous = true
        if let l = snap.leader { r.followLeader(l.id) }
        r.debugCamera(o)
        for _ in 0..<2 { r.draw(in: view) }
        if let n = o["bench"].flatMap(Int.init) {      // average cost of a frame once everything has loaded
            r.synchronous = false; var cpu = 0.0, gpu = 0.0
            let pace = Int(d("days", 0))      // days=N: the calendar runs on by N days a frame
            for _ in 0..<n { let t0 = CACurrentMediaTime(); if pace > 0 { snap.calendarDay += pace; r.update(layout: layout, snapshot: snap) }; r.draw(in: view); cpu += CACurrentMediaTime() - t0; let w = r.queue.makeCommandBuffer()!; w.commit(); w.waitUntilCompleted(); gpu += r.lastGPUTime }
            print(String(format: "bench %dx%d cpu %.1f ms gpu %.1f ms", w, h, cpu / Double(n) * 1000, gpu / Double(n) * 1000))
        }
        if let m = o["drag"]?.split(separator: ",").compactMap({ Double($0) }), m.count == 2 {      // drag=dx,dy (with button=right): sends real mouse events through the city view
            let v = CityMTKView(frame: NSRect(x: 0, y: 0, width: w / 2, height: h / 2), device: device); v.renderer = r; r.synchronous = false; let right = o["button"] == "right"
            func event(_ t: NSEvent.EventType, _ x: Double, _ y: Double) -> NSEvent { NSEvent.mouseEvent(with: t, location: NSPoint(x: x, y: y), modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
            let x = Double(w) / 4, y = Double(h) / 4; right ? v.rightMouseDown(with: event(.rightMouseDown, x, y)) : v.mouseDown(with: event(.leftMouseDown, x, y))
            for k in 1...20 { let e = event(right ? .rightMouseDragged : .leftMouseDragged, x + m[0] * Double(k) / 20, y + m[1] * Double(k) / 20); right ? v.rightMouseDragged(with: e) : v.mouseDragged(with: e) }
            r.draw(in: view)
        }
        if let k = o["speed"].flatMap(Double.init) {      // speed=86400 secs=3 shots=4 [pinned=child|grown n=0]: the city as it is seen while time runs at that speed
            r.synchronous = false; let n = Int(d("shots", 4)), each = d("secs", 3) / Double(n), F = CityFollowed.shared; func run(_ s: Double) { let e = CACurrentMediaTime() + s; while CACurrentMediaTime() < e { autoreleasepool { r.draw(in: view); RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.003)) } } }
            run(0.3); var who: CitySomeone?; if let p = o["pinned"] { who = r.pin(child: p == "child", skip: Int(d("n", 0))); run(1.5) }; SimClock.shared.run(at: k); let c0 = SimClock.shared.civilDay, t0 = CACurrentMediaTime(); var frames = 0
            print("speed \(k):", r.census)
            for i in 0..<n {
                let e = t0 + each * Double(i + 1); while CACurrentMediaTime() < e { autoreleasepool { r.draw(in: view); frames += 1; RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.003)) } }
                let day = SimClock.shared.civilDay; r.draw(in: view); let b = r.queue.makeCommandBuffer()!; b.commit(); b.waitUntilCompleted(); if let t = view.currentDrawable?.texture { r.draw(in: view); let b = r.queue.makeCommandBuffer()!; b.commit(); b.waitUntilCompleted(); save(t, w, h, (o["out"] ?? "/tmp/city.png").replacingOccurrences(of: ".png", with: "_\(i).png")) }
                print(String(format: "  %.2f days on, %.1f frames/s:", day - c0, Double(frames) / (CACurrentMediaTime() - t0)), r.census, who.map { String(format: "· followed: %.1f years old, dies at %.1f, %@ %@ %@", (day - $0.born) / 365.2425, ($0.dies - $0.born) / 365.2425, r.followed == nil ? "let go" : "still followed", F.now.doing, F.now.place) } ?? "")
            }
            return
        }
        if let n = o["years"].flatMap(Double.init) {      // years=3: lives on for a while and tells what was built
            let day = snap.calendarDay; var was = ""; var t = 0.0, slow = 0.0; while t < n * 365 { snap.calendarDay = day + Int(t); r.update(layout: layout, snapshot: snap); let a = CACurrentMediaTime(); RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.001)); r.forget(); r.draw(in: view); slow = max(slow, CACurrentMediaTime() - a); let w = r.progress; if w != was { print(Int(t), w); was = w }; t += 20 }
            print("slowest", slow); return
        }
        if o["float"] != nil { print("afloat", r.afloat.count); for l in r.afloat.prefix(Int(d("float", 1)) < 2 ? 25 : Int(d("float", 1))) { print("  " + l) } }
        if o["engine"] != nil { r.tryEngine(); return }
        if let p = o["sound"] { print(r.record(Double(o["secs"] ?? "20") ?? 20, to: p)); return }      // sound=x.wav secs=20: what is heard there, without playing it
        if o["soul"] != nil { MainActor.assumeIsolated { SoulTool.street(r, view, layout, snap, o) { k in r.draw(in: view); let b = r.queue.makeCommandBuffer()!; b.commit(); b.waitUntilCompleted(); if let t = view.currentDrawable?.texture { r.draw(in: view); let c = r.queue.makeCommandBuffer()!; c.commit(); c.waitUntilCompleted(); save(t, w, h, (o["out"] ?? "/tmp/c.png").replacingOccurrences(of: ".png", with: "_\(k).png")) } } }; return }
        if o["click"] == "leader", let leader = snap.leader {
            let card = CityFollowed.shared
            func check(_ ok: Bool, _ text: String) { print(ok ? "PASS" : "FAIL", text) }
            let day = SimClock.shared.civilDay
            var place = CityPlace()
            place.name = "Halvora"
            let life = card.story(place, day: day)
            check(r.followed != nil && life?.name == leader.name && life?.born == leader.bornDay && life?.dies == leader.diesDay && life?.who.female == true, "name follows the leader with her own life")
            let key = card.who?.key
            if let i = r.followed, let point = r.spot(i) {
                r.click(at: point, viewHeight: Float(h))
                check(r.followed == i && card.who?.key == key, "a click on the figure reaches the same person")
            }
            snap.population *= 1.3
            r.update(layout: layout, snapshot: snap)
            r.draw(in: view)
            check(r.followed != nil && card.story(place, day: day)?.who.key == key && r.person?.title == "City leader", "leader stays selected through a rebuild")
            r.resetCamera()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
            check(r.followed == nil && card.who == nil, "reset releases the leader")
            r.followLeader(leader.id)
            r.draw(in: view)
            check(r.followed != nil && card.who?.key == key, "the same name can be followed again")
            var next = leader
            next.name = "Idris"
            next.id = UUID()
            next.female = false
            snap.leader = next
            r.update(layout: layout, snapshot: snap)
            r.draw(in: view)
            check(r.followed == nil && card.who == nil, "a successor does not inherit the camera")
            r.followLeader(next.id)
            r.draw(in: view)
            check(r.followed != nil && card.story(place, day: day)?.name == next.name && card.who?.female == false && card.who?.key != key, "the new leader can be followed")
        } else if o["click"] != nil { MainActor.assumeIsolated { clicks(r, view, layout, &snap, device, o) } }
        guard let tex = view.currentDrawable?.texture else { print("no drawable"); return }
        r.draw(in: view)
        let done = r.queue.makeCommandBuffer()!; done.commit(); done.waitUntilCompleted()
        save(tex, w, h, o["out"] ?? "/tmp/city.png")
        print("wrote", o["out"] ?? "", r.stats); if o["homes"] != nil { print(CitySettlementLine.text(layout, snap, homes: CityHomes.shared.homes, beds: CityHomes.shared.beds)) }; if let q = r.person { print("following:", q.title, "—", q.doing, r.scan) }
    }

    /// Clicks on people through the city view, follows them through a rebuilt city, growing up and dying, and prints their lives.
    @MainActor private static func clicks(_ r: CitySceneRenderer, _ view: MTKView, _ layout: CityMapLayout, _ snap: inout CityMapSnapshot, _ device: MTLDevice, _ o: [String: String]) {
        r.synchronous = false; let W = view.bounds.width, H = view.bounds.height, v = CityMTKView(frame: view.bounds, device: device); v.renderer = r; let F = CityFollowed.shared
        func run(_ s: Double) { let e = CACurrentMediaTime() + s; while CACurrentMediaTime() < e { r.draw(in: view); RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.004)) } }
        func event(_ t: NSEvent.EventType, _ p: NSPoint) -> NSEvent { NSEvent.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
        func click(_ q: SIMD2<Float>, shake: CGFloat = 1) { let p = NSPoint(x: CGFloat(q.x + 1) / 2 * W, y: CGFloat(q.y + 1) / 2 * H); v.mouseDown(with: event(.leftMouseDown, p)); v.mouseDragged(with: event(.leftMouseDragged, NSPoint(x: p.x + shake, y: p.y))); v.mouseUp(with: event(.leftMouseUp, p)) }
        func check(_ ok: Bool, _ s: String) { print(ok ? "PASS" : "FAIL", s) }
        run(1); let day0 = 365.2425 * (3000 + (o["year"].flatMap(Double.init) ?? 900)); SimClock.shared.run(at: 1, civil: day0); var day = day0, place = CityPlace(); place.name = "Halvora"; place.nation = "Keltia"; place.era = snap.era; place.founded = day - 365 * 60; place.leader = "Mara Holm"; place.leaderSince = day - 365 * 4; place.wars = [.init(enemy: "Orsini", start: day - 365 * 12, end: day - 365 * 9, won: true)]
        var hits = 0, tried = 0, exact = 0; for i in 0..<400 { guard r.look(at: i) else { continue }; run(0.03); guard let q = r.spot(i) else { continue }; tried += 1; if tried > 40 { break }; click(q); if let w = F.who { hits += 1; if r.followed == i { exact += 1 }; _ = w }; r.resetCamera() }
        print("clicked", tried, "people in view; followed", hits, "the very one", exact); check(hits > 0, "a click follows someone")
        func meet(_ child: Bool) -> Int? { r.resetCamera(); r.debugCamera(o); run(0.1); for i in 0..<600 { guard r.look(at: i) else { continue }; run(0.03); guard let q = r.spot(i) else { continue }; click(q); if let w = F.who, w.child == child, w.trade != nil || child { return r.followed }; r.resetCamera() }; return nil }
        for child in [false, true] {
            guard meet(child) != nil, let w = F.who, let l = F.story(place, day: day) else { print("no", child ? "child" : "grown-up", "in view"); continue }
            run(1.5); check(r.followed != nil && F.who == w, "\(l.name) is still followed after a while: \(F.now.doing) (\(F.now.place))")
            let again = CityLife(w, place, day: day); check(again.name == l.name && again.events.count == l.events.count, "the same life every time"); check(l.events == l.events.sorted { $0.day < $1.day } && l.events.allSatisfy { $0.day >= l.born - 1 || $0.day >= place.founded }, "events in order")
            let c = CityPersonCard(place: place, day: day, clock: "13:05"), kids = l.children.filter { $0.born <= day }, past = l.events.filter { $0.day <= day }
            let card = VStack(alignment: .leading, spacing: 8) { Text("\(l.name), \(l.age(day)), \(l.who.title)").font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundColor(Theme.text); c.details(l, l.who.era, l.age(day), kids, past) }.padding(11).frame(width: 292).background(Color(red: 0.03, green: 0.045, blue: 0.08)).environment(\.colorScheme, .dark)
            for (n, x) in [("all", AnyView(card)), ("top", AnyView(c.frame(width: 300, height: 560)))] { let f = NSHostingView(rootView: x); f.appearance = NSAppearance(named: .darkAqua); f.frame = NSRect(origin: .zero, size: f.fittingSize); f.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1)); if let b = f.bitmapImageRepForCachingDisplay(in: f.bounds) { f.cacheDisplay(in: f.bounds, to: b); try? b.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: (o["out"] ?? "/tmp/c.png").replacingOccurrences(of: ".png", with: "_\(child ? "child" : "adult")_\(n).png"))) } }
            snap.population *= 1.12; r.update(layout: layout, snapshot: snap); run(7); check(r.followed != nil && F.who != nil && F.story(place, day: day)?.name == l.name, "still with \(l.name) after the city was rebuilt")
            if child { day = l.born + 15 * 365.2425; SimClock.shared.run(at: 1, civil: day); if day < l.dies { _ = F.story(place, day: day); run(0.3); let g = F.story(place, day: day); check(g?.who.child == false && g?.name == l.name && g?.who.trade != nil && r.followed != nil, "grew up: \(g?.name ?? "-"), \(g?.age(day) ?? 0), \(g?.who.title ?? "-"), \(g?.events.last { $0.day <= day }?.text ?? "")") } }
            _ = F.story(place, day: l.dies + 2); SimClock.shared.run(at: 1, civil: l.dies + 2); run(0.3); check(r.followed == nil && F.who != nil, "after \(l.name) died at \(l.age(l.dies + 2)) the camera lets go and the card stays"); day = day0; SimClock.shared.run(at: 1, civil: day0); run(0.1)
            let gone = F.who?.key; click(SIMD2(-0.98, 0.98)); run(0.1); if let g = gone, F.who?.key == g { print("  hit", r.followed ?? -1, r.followed.flatMap { r.spot($0) } ?? .zero) }; check(F.who == nil || F.who?.key != gone, "a click elsewhere closes the card")
        }
        if meet(false) != nil { click(SIMD2(0.2, 0.2), shake: 60); run(0.1); check(r.followed == nil && F.who == nil, "dragging the city lets go") }
    }

    static func save(_ tex: MTLTexture, _ w: Int, _ h: Int, _ out: String) {
        var px = [UInt8](repeating: 0, count: w * h * 4)
        tex.getBytes(&px, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue).union(.byteOrder32Little)
        guard let prov = CGDataProvider(data: Data(px) as CFData),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                               space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: prov,
                               decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { return }
        try? data.write(to: URL(fileURLWithPath: out))
    }

    /// Runs the city in a real window for a few seconds, zooming in on a passer-by as a user would, and reports how it went.
    private static func live(_ layout: CityMapLayout, _ snap: CityMapSnapshot, _ device: MTLDevice, _ o: [String: String]) {
        let app = NSApplication.shared; app.setActivationPolicy(.accessory)
        let win = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 1200, height: 750), styleMask: [.titled], backing: .buffered, defer: false)
        let view = CityMTKView(frame: NSRect(x: 0, y: 0, width: 1200, height: 750), device: device); view.colorPixelFormat = .bgra8Unorm; view.framebufferOnly = false
        let t0 = CACurrentMediaTime(), r = CitySceneRenderer(device: device, view: view); view.renderer = r; view.delegate = r; view.preferredFramesPerSecond = 60; r.update(layout: layout, snapshot: snap)
        win.contentView = view; win.orderFrontRegardless(); print(String(format: "ready to run after %.2f s, drawable %@", CACurrentMediaTime() - t0, "\(view.drawableSize)"))
        var last = 0.0, worst = 0.0; let seconds = Double(o["live"]!) ?? 8, ready = { r.stats.contains("verts 0") == false }; var shown = 0.0
        var before = CACurrentMediaTime()
        let timer = Timer(timeInterval: 0.01, repeats: true) { _ in
            let now = CACurrentMediaTime(), t = now - t0
            if shown == 0, ready() { shown = t; print(String(format: "city on screen after %.2f s", shown)) }
            if shown > 0, t > shown + 1.5 { worst = max(worst, now - before); if now - last > 0.05 { last = now; r.zoom(by: 0.94, at: SIMD2(0.05, -0.15)) } }
            before = now; if t > seconds { app.stop(nil); app.postEvent(NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0)!, atStart: true) }
        }
        RunLoop.main.add(timer, forMode: .common); app.run(); timer.invalidate()
        if let c = CGWindowListCreateImage(.null, .optionIncludingWindow, CGWindowID(win.windowNumber), .bestResolution), let d = NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:]) { try? d.write(to: URL(fileURLWithPath: o["out"] ?? "/tmp/city.png")) }
        print("plate:", r.person as Any); print(String(format: "longest stall %.0f ms", worst * 1000), r.liveState, r.stats)
    }
}
