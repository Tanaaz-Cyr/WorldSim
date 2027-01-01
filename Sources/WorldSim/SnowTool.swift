import AppKit
import MetalKit

/// Developer tool: follows the snow and the rivers through a year, checks that no water is lost and that every speed
/// comes to the same snow, and takes a picture of the globe every month.
///
///   WorldSim --snow-check year|river folder [world seed]   ·   WorldSim --snow-check sums|speeds
enum SnowTool {
    static func runIfRequested() -> Bool {
        var a = Array(CommandLine.arguments.dropFirst()); guard a.first == "--snow-check", a.count > 1 else { return false }; let part = a.remove(at: 1), pictures = a.count > 1
        guard let dev = MTLCreateSystemDefaultDevice() else { return true }
        let view = MTKView(frame: NSRect(x: 0, y: 0, width: 900, height: 900), device: dev); view.colorPixelFormat = .bgra8Unorm_srgb; view.depthStencilPixelFormat = .depth32Float; view.framebufferOnly = false; view.isPaused = true; view.autoResizeDrawable = false; view.drawableSize = CGSize(width: 900, height: 900)
        let world = TerrainGenerator(seed: a.count > 2 ? UInt64(a[2]) ?? 4711 : 4711, displayName: "Check").generate()
        func make() -> Renderer { let r = Renderer(device: dev, view: view); r.installWorld(world); return r }
        func says(_ name: String, _ ok: Bool, _ more: String = "") { print(ok ? "PASS" : "FAIL", name, more) }
        let r = make(), sim = r.sim, W = SimConst.W, net = world.drainage
        print("river cells", net.cells.count, "land pieces", net.from.count, "map cells with a level", net.beside.count)
        says("every river runs downhill to the sea", net.down.indices.allSatisfy { net.down[$0] < 0 || Int(net.down[$0]) > $0 })
        func lat(_ i: Int) -> Float { 90 - (Float(i / W) + 0.5) * 180 / Float(SimConst.H) }
        let land = (0..<SimConst.N).filter { world.gridOcean[$0] < 0.5 && world.gridBiome[$0] != Biome.iceCap.rawValue && world.gridBiome[$0] != Biome.seaIce.rawValue }
        func white(_ s: WeatherSimulation, _ from: Float, _ to: Float) -> Double { let z = land.filter { lat($0) >= from && lat($0) < to }; return z.isEmpty ? 0 : Double(z.filter { s.snow!.lying($0) > 12 }.count) / Double(z.count) * 100 }
        func picture(_ name: String, _ la: Double, _ lo: Double, _ distance: Float) {
            r.paused = true; r.simSpeed = AppState.yearSpeed; r.camera.lookAt(latDeg: la, lonDeg: lo); r.camera.targetDistance = distance; for _ in 0..<60 { r.camera.update(dt: 0.05); r.stepSimulation(realDt: 0.1) }
            for _ in 0..<4 { r.draw(in: view); RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02)) }
            if let t = view.currentDrawable?.texture { r.draw(in: view); let b = dev.makeCommandQueue()!.makeCommandBuffer()!; b.commit(); b.waitUntilCompleted(); Thread.sleep(forTimeInterval: 0.1); CityShot.save(t, 900, 900, a[1] + "/\(name).png") }
        }
        // The side of the world with the most land where it snows, and the river that swells the most among the great ones.
        var side = 0.0, most = 0; for c in stride(from: 0, to: W, by: 8) { let k = land.filter { lat($0) > 35 && lat($0) < 70 && min(abs($0 % W - c), W - abs($0 % W - c)) < 40 }.count; if k > most { most = k; side = Double(c) * 360 / Double(W) - 180 } }
        func weeks(_ n: Int, _ f: () -> Void = {}) { r.paused = false; r.simSpeed = AppState.weekSpeed; for _ in 0..<n { r.stepSimulation(realDt: 1 / 29.9); f() } }; let month = Int(365.2425 / 12 * 29.9 / 7)
        if part == "year" || part == "river" {
        var peak = [Float](repeating: 0, count: net.cells.count), when = [Int](repeating: 0, count: peak.count), least = peak.map { _ in Float(1e9) }
        let names = ["Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec", "Jan", "Feb", "Mar", "Apr", "May"]; var north: [Double] = [], south = north
        
        for m in 0..<12 {
            weeks(month) { for k in peak.indices { if sim.snow!.flow[k] > peak[k] { peak[k] = sim.snow!.flow[k]; when[k] = m }; least[k] = min(least[k], sim.snow!.flow[k]) } }
            north.append(white(sim, 30, 90)); south.append(white(sim, -90, -30))
            print(String(format: "%@: snow on %3.0f%% of the land 30-45N, %3.0f%% 45-60N, %3.0f%% 60-75N · south of 30S %3.0f%% · rivers in flood %4.1f%%", names[m], white(sim, 30, 45), white(sim, 45, 60), white(sim, 60, 75), south[m], Double(sim.snow!.flow.filter { $0 > 2 }.count) / Double(max(1, net.cells.count)) * 100))
            if pictures, part == "year" { picture(String(format: "m%02d_%@", m, names[m]), 48, side, 4.05) }
        }
        says("snow builds up in winter and goes in summer", north.max()! > north.min()! + 25, String(format: "north %.0f%%…%.0f%%", north.min()!, north.max()!))
        says("the south has its winter in the other half of the year", abs(north.firstIndex(of: north.max()!)! - south.firstIndex(of: south.max()!)!) >= 4)
        let floods = peak.indices.filter { peak[$0] > 2 && Double(net.cells[$0]) / Double(TerrainGenerator.hydroW) < Double(TerrainGenerator.hydroH) / 2 }
        print("months of the highest water, north:", (0..<12).map { m in "\(names[m]) \(floods.filter { when[$0] == m }.count)" }.joined(separator: " "))
        says("rivers run high in the thaw and low after it", floods.allSatisfy { least[$0] < peak[$0] * 0.4 }, "\(floods.count) cells")
        // A river in flood from near by, month after month.
        if part == "river", let k = floods.filter({ (35...65).contains(90 - Double($0 >= 0 ? Int(net.cells[$0]) / 1024 : 0) * 180 / 512) }).max(by: { peak[$0] * Float($0) < peak[$1] * Float($1) }) {
            let c = Int(net.cells[k]), la = 90 - (Double(c / 1024) + 0.5) * 180 / 512, lo = (Double(c % 1024) + 0.5) * 360 / 1024 - 180; print(String(format: "river at %.1f, %.1f", la, lo))
            for m in 0..<12 { weeks(month); picture(String(format: "r%02d_%@_%.0f", m, names[m], sim.snow!.flow[k] * 10), la, lo, 1.9) }
        }
        }
        if part == "sums" {
        // No water is lost: what falls is in the snow, in the ground, in the rivers, or has reached the sea.
        var s = sim.snow!; let t = [Float](repeating: 10, count: SimConst.N), none = [Float](repeating: 0, count: SimConst.N); let before = s.held
        s.pass(days: 0.01, swing: 1, temp: [Float](repeating: -30, count: SimConst.N), fall: none); let held = s.held; says("frozen land gives the rivers nothing new", held <= before + 1, String(format: "%.0f -> %.0f", before, held))
        for _ in 0..<400 { s.pass(days: 1, swing: 1, temp: t, fall: none) }; says("after a year of warmth it has all run off", s.held < 1 && s.flow.max()! < 0.01, String(format: "%.3f left", s.held))
        }
        if part == "speeds" {
        // Every speed comes to the same snow after the same time; and so does a leap.
        func cold(_ q: WeatherSimulation, _ f: (Int) -> Float) -> Float { let z = land.filter { lat($0) > 45 && lat($0) < 75 }; return z.reduce(0) { $0 + f($1) } / Float(z.count) }
        var got: [(String, [Double])] = []
        for (name, speed) in [("day", 86400.0), ("week", AppState.weekSpeed), ("month", AppState.monthSpeed), ("year", AppState.yearSpeed), ("leap", 0)] {
            let q = make().sim, days = 200.0, t0 = CACurrentMediaTime(); var n = 0
            if speed == 0 { q.jumpCalendar(days: days); n = 1 } else { let end = q.simSeconds + days * 86400; while q.simSeconds < end - 1 { _ = q.advance(realDt: min(1 / 30, (end - q.simSeconds) / speed), speed: speed); if speed == 86400 { q.look() }; n += 1 } }
            got.append((name, [white(q, 30, 45), white(q, 45, 60), white(q, 60, 75)])); print(name, got.last!.1.map { String(format: "%.0f%%", $0) }.joined(separator: " "), String(format: "%.2f ms a step · 45-75N: %.0f mm of snow, %.1f degrees", (CACurrentMediaTime() - t0) / Double(n) * 1000, cold(q) { q.snow!.lying($0) }, cold(q) { q.temp[$0] }))
        }
        says("the same snow at every speed", got.allSatisfy { g in zip(g.1, got[2].1).allSatisfy { abs($0 - $1) < 15 } })
        }; if part == "sums" { var s = sim.snow!; let none = [Float](repeating: 0, count: SimConst.N)
        let t0 = CACurrentMediaTime(); for _ in 0..<100 { s.pass(days: 0.03, swing: 0.5, temp: sim.temp, fall: none) }; let t1 = CACurrentMediaTime(); var x: [UInt8] = [], y: [UInt8] = []; for _ in 0..<100 { s.draw(snow: &x, water: &y, waterCells: 1024 * 512) }
        print(String(format: "snow %.2f ms a step, drawing %.2f ms", (t1 - t0) * 10, (CACurrentMediaTime() - t1) * 10))
        // Saved and read again; an old save without snow gets that of the date; warmer air, less snow.
        let shot = sim.makeSnapshot(), q = make().sim; _ = q.restore(snapshot: shot); says("saved and read again", zip(q.snow!.depth, sim.snow!.depth).allSatisfy { abs($0 - $1) <= 0.5 } && q.snow!.flow == sim.snow!.flow, "\((shot.snow?.count ?? 0) / 1024) KB")
        var old = shot; old.snow = nil; _ = q.restore(snapshot: old); says("an old save gets the snow of its date", abs(white(q, 30, 90) - white(sim, 30, 90)) < 10, String(format: "%.0f%% and %.0f%%", white(q, 30, 90), white(sim, 30, 90)))
        let hot = make().sim, cold = make().sim; hot.gases.co2 *= 4; hot.jumpCalendar(days: 220); cold.jumpCalendar(days: 220); says("a warmer world has less snow", white(hot, 30, 90) < white(cold, 30, 90), String(format: "%.0f%% and %.0f%%", white(hot, 30, 90), white(cold, 30, 90)))
        }
        return true
    }
}
