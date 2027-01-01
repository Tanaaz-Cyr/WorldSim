import AppKit
import MetalKit

/// Developer tool: fights a battle off screen and saves stills, without opening
/// the app or touching the saved session.
///
///   WorldSim --battle-shot out.png era=5 [era2=… run=20 hour=15 biome=6 coast=1 …] [--battle-shot …]
///   run is the seconds fought before the picture; stats=1 prints the course of the battle instead.
enum BattleTool {
    static func runIfRequested() -> Bool {
        let args = Array(CommandLine.arguments.dropFirst()); guard args.contains("--battle-shot") else { return false }
        var shots: [[String: String]] = []
        for a in args { if a == "--battle-shot" { shots.append([:]); continue }; guard !shots.isEmpty else { continue }; if let eq = a.firstIndex(of: "=") { shots[shots.count - 1][String(a[..<eq])] = String(a[a.index(after: eq)...]) } else { shots[shots.count - 1]["out"] = a } }
        for s in shots { autoreleasepool { render(s) } }
        return true
    }

    /// A typical army of an era, for trying things out.
    static func side(_ o: [String: String], _ k: Int) -> BattleSide {
        func d(_ n: String, _ v: Double) -> Double { o[n + (k == 1 ? "2" : "")].flatMap(Double.init) ?? o[n].flatMap(Double.init) ?? v }
        let e = Int(d("era", 5)); var s = BattleSide(); s.name = k == 0 ? "Attacker" : "Defender"; s.era = e; s.color = k == 0 ? SIMD3(0.75, 0.05, 0.05) : SIMD3(0.04, 0.17, 0.82)
        s.infantry = [0.6, 0.5, 0.45, 0.44, 0.45, 0.36, 0.34, 0.6, 0.6, 0.6, 0.5, 0.5, 0.45, 0.5][e]; s.missile = e <= 6 ? [0.4, 0.2, 0.18, 0.16, 0.2, 0.24, 0.3][e] : 0; s.cavalry = [0, 0.28, 0.35, 0.27, 0.35, 0.28, 0.2, 0.2, 0.2, 0.1, 0.06, 0, 0, 0][e]; s.guns = [0, 0, 0, 0.13, 0, 0.12, 0.16, 0.2, 0.2, 0.3, 0.22, 0.15, 0.15, 0.15][e]; s.armour = e >= 10 ? 0.28 : 0
        s.air = Int(d("air", e >= 13 ? 5 : e == 12 ? 4 : e == 11 ? 3 : e == 10 ? 1 : 0)); s.naval = Int(d("naval", Double([0, 0, 1, 1, 1, 2, 2, 3, 3, 4, 5, 6, 7, 8][e]))); s.planes = s.air > 0 ? 40 : 0; s.ships = s.naval > 0 ? 40 : 0; s.strength = Float(d("strength", 1))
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
        if o["stats"] != nil {
            let g = CityGround(layout, development: 0, field: true), sim = BattleSim(s, ground: { g.height($0 * cityMetre) / cityMetre }, shore: s.coastal ? layout.shoreDistance / cityMetre : nil); let t0 = CACurrentMediaTime(); var n = 0, worst = 0.0, more = 0, last = sim.count, over: (Int, Float)?
            for k in 0..<Int(d("run", 120)) {
                if k % 20 == 0 { let c = sim.count; print("era \(s.sides[0].era) t=\(k)", c.map { "men \($0.men) horse \($0.riders) guns \($0.guns) tanks \($0.tanks) ships \($0.ships) planes \($0.planes) | fallen \($0.fallen) sunk \($0.shipsLost) shot down \($0.planesLost) wrecked \($0.vehiclesLost)" }.joined(separator: "  ##  "), "puffs \(sim.puffs.count) corpses \(sim.corpses.count) front \(Int(front(sim)))") }
                if k == Int(d("end", 1e9)) { sim.outcome = Int(d("winner", 0)) }
                for _ in 0..<30 { let a = CACurrentMediaTime(); sim.step(1 / 30); worst = max(worst, CACurrentMediaTime() - a); n += 1; for k in 0..<2 { let c = sim.count[k], l = last[k]; if c.men > l.men || c.riders > l.riders || c.guns > l.guns || c.tanks > l.tanks || c.ships > l.ships || c.planes > l.planes { more += 1 } }; last = sim.count; if let f = sim.fought, over == nil { over = (f, sim.time) } } }
            print(more == 0 ? "PASS" : "FAIL", "nobody is added after the start"); print(over != nil ? "PASS" : "FAIL", over.map { "won by \($0.0) after \(Int($0.1)) s" } ?? "no end", "·", sim.start.map { "started with \($0.men)+\($0.riders) men, \($0.guns) guns, \($0.tanks) tanks, \($0.ships) ships, \($0.planes) planes" }.joined(separator: " ## "), "· fallen", sim.count.map(\.fallen))
            print(String(format: "step %.2f ms, slowest %.1f ms", (CACurrentMediaTime() - t0) / Double(n) * 1000, worst * 1000)); return
        }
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
                let r = CitySceneRenderer(device: device, view: v); r.battle = b; v.renderer = r; v.delegate = r; r.update(layout: layout, snapshot: snap); let end = CACurrentMediaTime() + 14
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
        switch k { case "foot": p = body(.foot); case "horse": p = body(.rider); case "chariot": p = body(.chariot); case "gun": p = body(.gun); case "tank": p = body(.vehicle); case "ship": p = s.ships.isEmpty ? nil : { let q = s.ships[n % s.ships.count]; return SIMD3(q.pos.x, 6, q.pos.y) }(); case "plane": p = s.planes.isEmpty ? nil : s.planes[n % s.planes.count].pos; default: break }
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
