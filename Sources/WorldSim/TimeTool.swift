import AppKit
import MetalKit

/// Developer tool: runs a world off screen at every speed, tells how exactly the clock kept time, what the weather
/// did and what it cost, and takes a picture of the globe at each.
///
///   WorldSim --time-check [folder for the pictures]
enum TimeTool {
    /// `WorldSim --world-check copy.plist`: loads a saved world, gives a city a new religion, lets time pass, and saves it in memory only.
    static func world(_ path: String, from: Int = 0, steps: Int = 1200) {
        guard let d = FileManager.default.contents(atPath: path), let p = try? PropertyListDecoder().decode(PersistedSession.self, from: d), let c = p.civilization, let dev = MTLCreateSystemDefaultDevice() else { print("cannot be read"); return }
        let view = MTKView(frame: NSRect(x: 0, y: 0, width: 64, height: 64), device: dev); view.colorPixelFormat = .bgra8Unorm_srgb; view.depthStencilPixelFormat = .depth32Float; view.isPaused = true; let r = Renderer(device: dev, view: view), t = TerrainGenerator(seed: p.worldSeed, displayName: p.worldName).generate(); r.installWorld(t); if let s = p.sim { r.restoreSimulation(snapshot: s) }
        let civ = CivilizationSimulation(weather: r.sim); r.sim.civilization = civ; print("restored", civ.restore(snapshot: c, terrain: t), "cities", civ.cities.count, "day", Int(civ.elapsedDayCount))
        func show() { for q in civ.cities.prefix(6) { print("  \(q.name) \(Int(q.population)):", (q.faiths ?? []).compactMap { s in civ.faith(s.faith).map { "\($0.name) [\($0.form)] \(Int(s.share * 100))%" } }.joined(separator: ", "), "| houses", civ.cityWorship(id: q.id).map { $0.place(era: civ.nations[q.ownerIndex].era) }) } }; show()
        guard civ.cities.indices.contains(from) else { return }; let q = civ.cities[from]; var f = Faith(name: "Testism", form: .one, house: .mosque, bornDay: 0, birthplace: ""); f.sayings = ["Share your bread"]; let who = civ.saintCandidates(cityID: q.id); print("candidates", who.map { "\($0.name) \($0.female ? "w" : "m") \($0.age(on: civ.elapsedDayCount)) \(Int(Saint.persuasion($0.traits) * 100)) \($0.portrait)" }); print("introduced", civ.introduceFaith(f, cityID: q.id, saint: who.first), "taught", civ.teach(f.id, teachings: [.dance], sayings: ["Share your bread"])); show()
        let d0 = civ.elapsedDayCount; for k in 1...steps { if k % 8 == 0 { _ = r.sim.advance(realDt: 1 / 30, speed: AppState.yearSpeed) }; civ.advance(dtDays: 30, weather: r.sim)
            if k % (steps / 12) == 0 { let s = civ.faith(f.id)?.saints?.last; print("+\(Int((civ.elapsedDayCount - d0) / 365.2425)) y", s.map { "\($0.name) \($0.died == nil ? "in \($0.place), won \(Int($0.won))" : "dead")" } ?? "-", civ.cities.filter { ($0.faiths ?? []).contains { $0.faith == f.id } }.map { c in "\(c.name) \(faithPercent(c.faiths!.first { $0.faith == f.id }!.share))" }.joined(separator: ", "), "| counts", civ.city(id: q.id)?.census?.count ?? 0) } }; show()
        let e = PropertyListEncoder(); e.outputFormat = .binary; if let b = try? e.encode(civ.makeSnapshot()), let k = try? PropertyListDecoder().decode(CivSnapshot.self, from: b) { print("saved and read again: faiths", k.faiths?.count ?? 0, "the same:", k.faiths == civ.faiths, k.cities.first?.census == civ.cities.first?.census) }
    }
    static let speeds: [(String, Double)] = [("1x", 1), ("16x", 16), ("day", 86400), ("week", AppState.weekSpeed), ("month", AppState.monthSpeed), ("year", AppState.yearSpeed)]
    static func runIfRequested() -> Bool {
        let a = Array(CommandLine.arguments.dropFirst()); if a.first == "--world-check", a.count > 1 { world(a[1], from: a.count > 2 ? Int(a[2]) ?? 0 : 0, steps: a.count > 3 ? Int(a[3]) ?? 1200 : 1200); return true }; guard a.first == "--time-check" else { return false }
        guard let dev = MTLCreateSystemDefaultDevice() else { return true }
        let view = MTKView(frame: NSRect(x: 0, y: 0, width: 900, height: 900), device: dev); view.colorPixelFormat = .bgra8Unorm_srgb; view.depthStencilPixelFormat = .depth32Float; view.framebufferOnly = false; view.isPaused = true; view.autoResizeDrawable = false; view.drawableSize = CGSize(width: 900, height: 900)
        let r = Renderer(device: dev, view: view); r.installWorld(TerrainGenerator(seed: 4711, displayName: "Check").generate()); let sim = r.sim
        for _ in 0..<60 { _ = sim.advance(realDt: 1 / 30, speed: 86400) }
        for (name, k) in speeds {
            r.simSpeed = k; let before = sim.simSeconds, t0 = CACurrentMediaTime(); var worst = 0.0, jump: Float = 0, last = sim.regionInfo(latDeg: 45, lonDeg: 10); var temps: [Double] = [], cloud: [Double] = []
            let frames = 300; for f in 0..<frames {
                let t = CACurrentMediaTime(); r.stepSimulation(realDt: 1 / 60, now: t); worst = max(worst, CACurrentMediaTime() - t)
                let q = sim.regionInfo(latDeg: 45, lonDeg: 10); jump = max(jump, Float(abs(q.cloudPct - last.cloudPct))); last = q; if f % 2 == 1 { temps.append(q.tempC); cloud.append(q.cloudPct) }
            }
            let want = Double(frames) / 60 * k, got = sim.simSeconds - before, s = sim.stats(), lag = SimClock.shared.seconds - sim.simSeconds
            print(String(format: "%@: %.4f of the time asked for, %.1f ms a step (worst %.1f), ahead %.2f steps · world %.1f° cloud %.0f%% rain %.0f%% storms %d · 45°N temp %.1f…%.1f cloud %.0f…%.0f, jump %.0f", name, got / want, (CACurrentMediaTime() - t0) / Double(frames) * 2000, worst * 1000, lag / (k / 30), s.meanTempC, s.cloudPct, s.rainPct, s.stormCount, temps.min()!, temps.max()!, cloud.min()!, cloud.max()!, jump))
            if a.count > 1 { for _ in 0..<8 { r.draw(in: view); RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }; if let t = view.currentDrawable?.texture { r.draw(in: view); let b = dev.makeCommandQueue()!.makeCommandBuffer()!; b.commit(); b.waitUntilCompleted(); Thread.sleep(forTimeInterval: 0.1); CityShot.save(t, 900, 900, a[1] + "/globe_\(name).png") } }
        }
        r.paused = true; let s0 = sim.simSeconds; for _ in 0..<30 { r.stepSimulation(realDt: 1 / 60) }; print("paused:", sim.simSeconds == s0 && SimClock.shared.rate == 0 ? "stands still" : "MOVES")
        return true
    }
}

/// Developer tool: how cities of several sizes and ages weigh what they build against what it costs, for some generations.
///
///   WorldSim --venue-check [copy of a saved session [years [age to give everybody]]]
enum VenueTool {
    static func runIfRequested() -> Bool {
        let a = Array(CommandLine.arguments.dropFirst()); guard a.first == "--venue-check" else { return false }
        func line(_ b: VenueBooks, _ e: Int, _ day: Double) -> String { String(format: "draw %.0f · keep %.1f of %.1f%@ · ", b.attraction, b.keep, b.limit, b.hands ? " in work" : "") + b.list.map { "\($0.kind.name(era: e))\($0.open(day) ? "" : " (building)")\($0.condition < 0.99 ? String(format: " %.0f%%", $0.condition * 100) : "")" }.joined(separator: ", ") + (b.lost.isEmpty ? "" : " · gave up " + b.lost.map { $0.kind.rawValue }.joined(separator: ", ")) + (b.planned.map { " · next \($0.rawValue)\(b.saving ? ", saving" : "")" } ?? "") }
        if a.count > 1 {
            guard let d = FileManager.default.contents(atPath: a[1]), let p = try? PropertyListDecoder().decode(PersistedSession.self, from: d), var c = p.civilization, let dev = MTLCreateSystemDefaultDevice() else { print("cannot be read"); return true }
            if a.count > 3 { for k in c.cities.indices { c.cities[k].ownerIndex = c.cities[k - k % 4].ownerIndex; c.cities[k].population *= [20, 9, 4, 3][k % 4] } }      // one realm for every four cities, so that there are taxes
            let view = MTKView(frame: NSRect(x: 0, y: 0, width: 64, height: 64), device: dev); view.colorPixelFormat = .bgra8Unorm_srgb; view.depthStencilPixelFormat = .depth32Float; view.isPaused = true; let r = Renderer(device: dev, view: view), t = TerrainGenerator(seed: p.worldSeed, displayName: p.worldName).generate(); r.installWorld(t); if let s = p.sim { r.restoreSimulation(snapshot: s) }
            let civ = CivilizationSimulation(weather: r.sim); r.sim.civilization = civ; print("restored", civ.restore(snapshot: c, terrain: t), "cities", civ.cities.count)
            if a.count > 3, let e = Int(a[3]) { for n in civ.nations { for t in TechTree.technologies where t.era <= e { _ = civ.grantTechnology(nationID: n.id, techIndex: t.index) } } }; let years = a.count > 2 ? Int(a[2]) ?? 60 : 60; for k in 0...(years * 12) { civ.advance(dtDays: 30.4, weather: r.sim); if k % max(1, years * 12 / 6) == 0 { print("+\(k / 12) y"); for c in civ.cities.sorted(by: { $0.population > $1.population }).prefix(6) where civ.nations.indices.contains(c.ownerIndex) { let n = civ.nations[c.ownerIndex]; print("  \(c.name) \(Int(c.population)) era \(n.era) tax \(Int(c.taxIncomePerDay ?? 0)) bills \(Int((c.maintenancePerDay ?? 0) + (c.infrastructureExpenses?.total ?? 0))) treasury \(Int(n.treasury)) happy \(Int(c.happiness)):", c.venues.map { line($0, n.era, civ.elapsedDayCount) } ?? "-") } } }
            let e = PropertyListEncoder(); e.outputFormat = .binary; if let b = try? e.encode(civ.makeSnapshot()), let k = try? PropertyListDecoder().decode(CivSnapshot.self, from: b) { print("saved and read again, the same:", k.cities.map(\.venues) == civ.cities.map(\.venues)) }
            return true
        }
        // Good years, then hard ones (a third of the taxes, bills half paid), then good ones again.
        for (people, era, state) in [(60.0, 0, false), (300, 0, false), (900, 1, false), (900, 3, true), (2500, 5, true), (8000, 8, true), (60_000, 10, true), (900_000, 12, true)] {
            var b: VenueBooks?, gold = people * 60.0, day = 0.0; print("\(Int(people)) people, era \(era)\(state ? "" : ", no taxation")")
            for (name, years, k, paid) in [("good", 30.0, 1.0, 1.0), ("hard", 10, 0.33, 0.8), ("good", 25, 1, 1)] { let end = day + years * 365; while day < end {
                let tax = people * (0.9 + 0.25 * Double(era)) * 0.13 * k, costs = tax / k * 0.55, m = VenueBooks.Means(day: day, days: 10, era: era, people: people, seed: 99, founded: 0, state: state, tax: tax, costs: costs * min(1, k * 1.5), paid: paid, culture: 1)
                var q = b ?? .inherited(m), spent = 0.0; gold += max(0, tax * 0.2) * 10; _ = q.tend(m, gold: &gold, spent: &spent); b = q; day += 10 }; print("  after \(Int(years)) \(name) years:", line(b!, era, day)) }
        }
        return true
    }
}
