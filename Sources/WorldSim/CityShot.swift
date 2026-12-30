import AppKit
import MetalKit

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
        let layout = CityMapLayout.make(seed: UInt64(d("seed", 77)), sizeClass: Int(d("size", 6)), foundingEra: Int(d("found", 0)),
                                        waterKind: Int(d("water", 0)), waterSide: 0, biome: biome, population: pop,
                                        terrainElevation: f("elev", 0.3), terrainRuggedness: f("rug", 0.12))
        var snap = CityMapSnapshot.sample(population: pop, development: dev)
        snap.latitude = d("lat", 42)
        snap.longitude = d("lon", 0)
        snap.localSeconds = d("hour", 15) * 3600
        snap.localDay = Int(d("day", 180))
        snap.temperatureC = d("temp", 18)
        snap.cloudPct = d("cloud", 15)
        if d("rain", 0) > 0 { snap.condition = .rain }
        if d("snow", 0) > 0 { snap.condition = .snow }
        snap.season = CitySeason(rawValue: Int(d("season", 2))) ?? .summer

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
        let view = MTKView(frame: NSRect(x: 0, y: 0, width: w, height: h), device: device)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = false
        view.autoResizeDrawable = false
        view.isPaused = true
        view.drawableSize = CGSize(width: w, height: h)
        let r = CitySceneRenderer(device: device, view: view)
        r.update(layout: layout, snapshot: snap)
        r.synchronous = true
        r.debugCamera(o)
        for _ in 0..<2 { r.draw(in: view) }
        if let n = o["bench"].flatMap(Int.init) {      // average cost of a frame once everything has loaded
            r.synchronous = false; var cpu = 0.0, gpu = 0.0
            for _ in 0..<n { let t0 = CACurrentMediaTime(); r.draw(in: view); cpu += CACurrentMediaTime() - t0; let w = r.queue.makeCommandBuffer()!; w.commit(); w.waitUntilCompleted(); gpu += r.lastGPUTime }
            print(String(format: "bench %dx%d cpu %.1f ms gpu %.1f ms", w, h, cpu / Double(n) * 1000, gpu / Double(n) * 1000))
        }
        if let m = o["drag"]?.split(separator: ",").compactMap({ Double($0) }), m.count == 2 {      // drag=dx,dy (with button=right): sends real mouse events through the city view
            let v = CityMTKView(frame: NSRect(x: 0, y: 0, width: w / 2, height: h / 2), device: device); v.renderer = r; r.synchronous = false; let right = o["button"] == "right"
            func event(_ t: NSEvent.EventType, _ x: Double, _ y: Double) -> NSEvent { NSEvent.mouseEvent(with: t, location: NSPoint(x: x, y: y), modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
            let x = Double(w) / 4, y = Double(h) / 4; right ? v.rightMouseDown(with: event(.rightMouseDown, x, y)) : v.mouseDown(with: event(.leftMouseDown, x, y))
            for k in 1...20 { let e = event(right ? .rightMouseDragged : .leftMouseDragged, x + m[0] * Double(k) / 20, y + m[1] * Double(k) / 20); right ? v.rightMouseDragged(with: e) : v.mouseDragged(with: e) }
            r.draw(in: view)
        }
        guard let tex = view.currentDrawable?.texture else { print("no drawable"); return }
        r.draw(in: view)
        let done = r.queue.makeCommandBuffer()!; done.commit(); done.waitUntilCompleted()
        var px = [UInt8](repeating: 0, count: w * h * 4)
        tex.getBytes(&px, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue).union(.byteOrder32Little)
        guard let prov = CGDataProvider(data: Data(px) as CFData),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                               space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: prov,
                               decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { return }
        try? data.write(to: URL(fileURLWithPath: o["out"] ?? "/tmp/city.png"))
        print("wrote", o["out"] ?? "", r.stats)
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
        print(String(format: "longest stall %.0f ms", worst * 1000), r.liveState, r.stats)
    }
}
