import SwiftUI
import AppKit
import MetalKit
import simd
import QuartzCore

@inline(__always) func citySS(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = min(max((x - a) / max(b - a, 0.00001), 0), 1)
    return t * t * (3 - 2 * t)
}

func cityOrtho(left: Float, right: Float, bottom: Float, top: Float, near: Float, far: Float) -> simd_float4x4 {
    let rl = right - left, tb = top - bottom, fn = max(far - near, 0.0001)
    return simd_float4x4(columns: (
        SIMD4<Float>(2 / rl, 0, 0, 0),
        SIMD4<Float>(0, 2 / tb, 0, 0),
        SIMD4<Float>(0, 0, -1 / fn, 0),
        SIMD4<Float>(-(right + left) / rl, -(top + bottom) / tb, -near / fn, 1)
    ))
}

/// Mirrors `U` in City.metal.
struct CityUniforms {
    var viewProj = matrix_identity_float4x4, invViewProj = matrix_identity_float4x4
    var shadow0 = matrix_identity_float4x4, shadow1 = matrix_identity_float4x4, shadow2 = matrix_identity_float4x4
    var camPos = SIMD4<Float>.zero, sunDir = SIMD4<Float>(0, 1, 0, 1), sunColor = SIMD4<Float>.zero, skyAmb = SIMD4<Float>.zero, gndAmb = SIMD4<Float>.zero
    var skyTop = SIMD4<Float>.zero, skyHorizon = SIMD4<Float>.zero, params = SIMD4<Float>.zero, light = SIMD4<Float>.zero, shadowP = SIMD4<Float>.zero
    var water = SIMD4<Float>.zero, water2 = SIMD4<Float>.zero, gmap = SIMD4<Float>.zero, screen = SIMD4<Float>.zero, grassTint = SIMD4<Float>(1, 1, 1, 0), leafTint = SIMD4<Float>(1, 1, 1, 1)
    var lapse = SIMD4<Float>(1, 0, 0, 1), wind = SIMD4<Float>(1, 0, 0, 0)
}

/// Physically scaled light from the city's latitude, local solar time, season and weather.
private struct CityLighting {
    var sunDir = SIMD3<Float>(0, 1, 0), sun = SIMD3<Float>(repeating: 0), strength: Float = 1, skyAmb = SIMD3<Float>(repeating: 0), gndAmb = SIMD3<Float>(repeating: 0)
    var top = SIMD3<Float>(repeating: 0), horizon = SIMD3<Float>(repeating: 0), disc: Float = 0, stars: Float = 0, lamps: Float = 0, cloud: Float = 0, wet: Float = 0, snow: Float = 0, exposure: Float = 1, fog: Float = 0.006
    var grass = SIMD3<Float>(1, 1, 1), leaf = SIMD4<Float>(1, 1, 1, 1)

    /// 1 at night, 0 by day.
    var dark: Float = 0
    static func compute(snap: CityMapSnapshot, biome: Biome) -> CityLighting {
        var L = CityLighting()
        func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * t }
        // Sun position: latitude + local solar time + season declination.
        let latR = Float(snap.latitude) * Float.pi / 180, doy = Float(((snap.calendarDay - 1) % 365 + 365) % 365)
        let decl = Float(23.44) * Float.pi / 180 * sinf(2 * Float.pi * (doy - 80) / 365), ha = Float(snap.localSeconds / 86400.0 - 0.5) * 2 * Float.pi
        let e = sinf(latR) * sinf(decl) + cosf(latR) * cosf(decl) * cosf(ha)
        let dir = simd_normalize(SIMD3(-cosf(decl) * sinf(ha), e, -(cosf(latR) * sinf(decl) - sinf(latR) * cosf(decl) * cosf(ha))))

        let cloud = clampf(Float(snap.cloudPct) / 100, 0, 1); L.cloud = cloud
        switch snap.condition {
        case .lightRain: L.wet = 0.35
        case .rain: L.wet = 0.70
        case .heavyRain, .thunderstorm, .cyclone: L.wet = 1.0
        case .snow, .blizzard: L.wet = 0.10
        default: L.wet = 0
        }
        let stormy: Float = snap.condition == .thunderstorm || snap.condition == .cyclone ? 1 : 0
        var snowy: Float = (snap.condition == .snow || snap.condition == .blizzard) ? 1.0 : (snap.temperatureC < 0.5 && cloud > 0.72 ? 0.4 : 0)
        switch biome { case .iceCap, .seaIce: snowy = max(snowy, 1); case .tundra: snowy = max(snowy, snap.temperatureC < 4 ? 0.55 : 0.15); case .alpine: snowy = max(snowy, snap.temperatureC < 4 ? 0.45 : 0.1); default: break }
        if snap.season == .winter { let w = snap.seasonStrength * clampf((5.0 - Float(snap.temperatureC)) / 8.0, 0, 1) * 0.95; if w > 0.05 { snowy = max(snowy, w) } }
        L.snow = snowy

        // Direct light, reddened by the length of air it crosses.
        let day = citySS(-0.12, 0.14, e), elevDeg = max(asinf(min(max(dir.y, -1), 1)) * 180 / .pi, 0), air = 1 / (max(e, 0) + 0.15 * powf(elevDeg + 3.885, -1.253))
        let through = SIMD3(expf(-0.050 * air), expf(-0.115 * air), expf(-0.235 * air)), open = clampf(1.0 - 0.90 * powf(cloud, 1.6) - 0.08 * L.wet, 0.03, 1)
        let lowSun = clampf(1 - e / 0.30, 0, 1) * day
        L.sunDir = dir; L.sun = through * 3.9; L.strength = citySS(-0.02, 0.06, e) * open * (1 - 0.3 * stormy); L.disc = citySS(-0.05, 0.03, e) * powf(1 - cloud, 1.2) * (1 - 0.6 * L.wet)
        // Sky dome.
        var top = mix(SIMD3(0.0016, 0.0032, 0.0095), SIMD3(0.070, 0.190, 0.52), day), hor = mix(SIMD3(0.007, 0.011, 0.024), SIMD3(0.50, 0.68, 0.90), day)
        hor = mix(hor, SIMD3(0.98, 0.52, 0.24) * (0.25 + 0.6 * day), lowSun * 0.62); top = mix(top, SIMD3(0.10, 0.12, 0.30), lowSun * 0.45)
        let grey = cloud * cloud * 0.92, dim = 1 - 0.45 * stormy
        top = mix(top, SIMD3(0.40, 0.44, 0.50) * (0.006 + 0.95 * day), grey) * dim; hor = mix(hor, SIMD3(0.62, 0.66, 0.71) * (0.010 + 0.95 * day), grey) * dim
        L.top = top; L.horizon = hor
        L.skyAmb = mix(SIMD3(0.012, 0.017, 0.034), mix(SIMD3(0.48, 0.64, 0.92), SIMD3(0.74, 0.77, 0.82), cloud), day) * (1 - 0.25 * stormy)
        L.skyAmb = mix(L.skyAmb, SIMD3(0.42, 0.33, 0.34) * day, lowSun * 0.45)
        L.gndAmb = L.skyAmb * SIMD3(0.40, 0.36, 0.31) + SIMD3(0.010, 0.007, 0.004) + L.sun * SIMD3(0.060, 0.050, 0.038) * L.strength * max(e, 0)
        if snowy > 0.3 { L.gndAmb += L.skyAmb * 0.3 * snowy }
        L.stars = clampf((1 - day) * (1 - 0.95 * cloud), 0, 1); L.lamps = clampf(1 - citySS(-0.02, 0.16, e) * (1 - 0.35 * cloud * cloud), 0, 1)
        if e < -0.03 {   // moonlight
            let k = citySS(-0.03, -0.14, e); L.sunDir = simd_normalize(SIMD3(0.45, 0.62, 0.40)); L.sun = SIMD3(0.055, 0.075, 0.125); L.strength = k * (1 - 0.85 * cloud); L.disc = 0
        }
        L.dark = 1 - day; L.exposure = 0.76 + (1 - day) * 1.05 + lowSun * 0.22 + cloud * cloud * 0.12 * day
        L.fog = 0.0062 + 0.020 * L.wet + 0.008 * cloud * cloud + (snap.condition == .snow || snap.condition == .blizzard ? 0.05 : 0)

        // Vegetation through the year.
        let s = clampf(snap.seasonStrength, 0, 1), leafy = [Biome.temperateForest, .grassland, .borealForest, .alpine, .tundra].contains(biome)
        if leafy { switch snap.season {
        case .winter: L.grass = mix(SIMD3(1, 1, 1), SIMD3(1.35, 1.0, 0.95), s); L.leaf = SIMD4(1.3, 0.95, 0.6, 1 - 0.92 * citySS(0.3, 0.7, s))
        case .spring: L.grass = SIMD3(1.0, 1.12, 0.9); L.leaf = SIMD4(1.05, 1.12, 0.8, 0.9)
        case .summer: L.grass = SIMD3(1, 1, 1)
        case .autumn: L.grass = mix(SIMD3(1, 1, 1), SIMD3(1.40, 1.05, 0.85), s); L.leaf = SIMD4(mix(SIMD3(1, 1, 1), SIMD3(2.6, 1.05, 0.35), s), 1 - 0.3 * s)
        } } else if biome == .rainforest { L.leaf = SIMD4(0.75, 0.95, 0.7, 1) } else if biome == .savanna { L.leaf = SIMD4(1.25, 1.0, 0.7, 1) }
        return L
    }
}

// MARK: - Metal renderer for the 3D city window

final class CitySceneRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let queue: MTLCommandQueue
    private let mats: CityMaterials

    private var pipes: [String: MTLRenderPipelineState] = [:]
    private var groundPipe: MTLComputePipelineState!
    private var depthReversed, depthSky, depthShadow, depthOff: MTLDepthStencilState!
    private let shadowSize = 2048
    private var shadowMap: MTLTexture!

    private(set) var layout: CityMapLayout?
    private(set) var snapshot: CityMapSnapshot?
    /// Set for a battlefield instead of a city: open country with two armies on it.
    var battle: BattleScene?
    /// Off-screen shots wait for everything to load instead of streaming it in.
    var synchronous = false
    private var debug: [String: String] = [:]

    // One built city on the GPU.
    private final class Scene {
        let world: CityWorld, crowd: CityCrowd, verts: MTLBuffer?, terrain: MTLBuffer, index: MTLBuffer, map: MTLTexture
        init?(_ w: CityWorld, _ c: CityCrowd, device: MTLDevice, queue: MTLCommandQueue, pipe: MTLComputePipelineState) {
            world = w; crowd = c
            verts = w.vertices.isEmpty ? nil : device.makeBuffer(bytes: w.vertices, length: w.vertices.count * 64)
            let side = w.mapHalf > 10.5 ? 4096 : 2048, td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: side, height: side, mipmapped: false); td.usage = [.shaderRead, .shaderWrite]; td.storageMode = .private
            guard let t = device.makeBuffer(bytes: w.terrain, length: w.terrain.count * 64), let i = device.makeBuffer(bytes: w.terrainIndex, length: w.terrainIndex.count * 4), let m = device.makeTexture(descriptor: td) else { return nil }
            terrain = t; index = i; map = m
            // Streets, plots and lamp light are baked into one ground map, tile by tile: each tile looks only at what lies near it, and a big city never holds the GPU for long.
            struct GP { var o: SIMD4<Float>; var n: SIMD4<UInt32> }
            let tile = 256, n = side / tile, px = w.mapHalf * 2 / Float(side), size = px * Float(tile), reach: Float = 1.6
            var segs = [[SIMD4<Float>]](repeating: [], count: n * n), rects = segs, lamps = segs
            func near(_ lo: SIMD2<Float>, _ hi: SIMD2<Float>, _ r: Float, _ body: (Int) -> Void) { let a = simd_max((lo - r + w.mapHalf) / size, .zero), b = simd_min((hi + r + w.mapHalf) / size, SIMD2(repeating: Float(n) - 0.01)); if a.x > b.x || a.y > b.y { return }; for y in Int(a.y)...Int(b.y) { for x in Int(a.x)...Int(b.x) { body(y * n + x) } } }
            for k in stride(from: 0, to: w.segs.count, by: 2) { let q = w.segs[k], a = SIMD2(q.x, q.y), b = SIMD2(q.z, q.w); near(simd_min(a, b), simd_max(a, b), reach) { segs[$0].append(q); segs[$0].append(w.segs[k + 1]) } }
            for k in stride(from: 0, to: w.rects.count, by: 2) { let q = w.rects[k], c = SIMD2(q.x, q.y), r = simd_length(SIMD2(q.z, q.w)); near(c - r, c + r, reach) { rects[$0].append(q); rects[$0].append(w.rects[k + 1]) } }
            for q in w.lamps { near(SIMD2(q.x, q.y), SIMD2(q.x, q.y), 0.9) { lamps[$0].append(q) } }
            func buf(_ a: [SIMD4<Float>]) -> MTLBuffer { let b = a.isEmpty ? [SIMD4<Float>(1e4, 1e4, 0, 0), .zero] : a; return device.makeBuffer(bytes: b, length: b.count * 16)! }
            for y in 0..<n {
                guard let cmd = queue.makeCommandBuffer(), let e = cmd.makeComputeCommandEncoder() else { return nil }
                e.setComputePipelineState(pipe); e.setTexture(m, index: 0)
                for x in 0..<n { let k = y * n + x; var gp = GP(o: SIMD4(-w.mapHalf, -w.mapHalf, px, Float(x * tile)), n: SIMD4(UInt32(segs[k].count / 2), UInt32(rects[k].count / 2), UInt32(lamps[k].count), UInt32(y * tile))); e.setBytes(&gp, length: 32, index: 0)
                    for (j, b) in [segs[k], rects[k], lamps[k]].enumerated() { e.setBuffer(buf(b), offset: 0, index: j + 1) }
                    e.dispatchThreads(MTLSize(width: tile, height: tile, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1)) }
                e.endEncoding(); cmd.commit(); if y == n - 1 { cmd.waitUntilCompleted() }
            }
        }
    }
    private var scene: Scene?
    /// A building site as it stands today, made again whenever the work has moved on.
    private final class Going { var step: Float = -1, buffer: MTLBuffer?, count = 0, busy = false }
    private var goings: [Going] = [], looked: CFTimeInterval = 0, finished = 0, finishedAt: CFTimeInterval = -100
    private let siteQueue = DispatchQueue(label: "worldsim.city.sites", qos: .utility)
    /// Dev tool: the sites and how far each has come.
    var progress: String { let d = snapshot?.growDay ?? 0; return "homes \(scene?.world.homes ?? 0) · " + (scene?.world.works.map { "\($0.what) #\($0.job.key % 1000) \(Int($0.progress(d) * 10) * 10)%" }.joined(separator: ", ") ?? "") }
    func forget() { looked = 0 }
    private func raiseSites(_ s: Scene, now: CFTimeInterval) {
        guard !s.world.works.isEmpty, let day = snapshot?.growDay, let l = layout else { return }
        if now - looked > 1 { looked = now; let b = CityWorks.book(l.seed); b.look(day); if b.version != finished, synchronous || now - finishedAt > 20 { finished = b.version; finishedAt = now } }
        for (k, q) in s.world.works.enumerated() where goings.indices.contains(k) {
            let g = goings[k], p = q.progress(day); if g.step == p || g.busy { continue }; let dev = device
            let made = { () -> (MTLBuffer?, Int) in let m = q.mesh(p); return (m.isEmpty ? nil : dev.makeBuffer(bytes: m, length: m.count * 64), m.count) }
            if synchronous { (g.buffer, g.count) = made(); g.step = p } else { g.busy = true; siteQueue.async { let m = made(); DispatchQueue.main.async { (g.buffer, g.count) = m; g.step = p; g.busy = false } } }
        }
    }
    private var building = false, wantedKey = 0, builtKey = 0, builtAt: CFTimeInterval = -100, growStart: CFTimeInterval = -100
    private let buildQueue = DispatchQueue(label: "worldsim.city.build", qos: .userInitiated)

    // Meshes shared by every city.
    private var treeMesh: [[(MTLBuffer, MTLBuffer, Int)]] = []
    private var propMesh: [(MTLBuffer, Int)] = []

    // Frame resources.
    private struct Targets { var w = 0, h = 0; var msaa, depth, hdr, half, ao, aoBlur, lens, soft: MTLTexture?; var bloom: [MTLTexture] = [] }
    private var targets = Targets()
    private var ring: [[MTLBuffer?]] = Array(repeating: Array(repeating: nil, count: 3), count: 5)
    private var frame = 0
    private let inflight = DispatchSemaphore(value: 3)
    private var peopleScratch: [CityPersonInstance] = [], treeScratch: [CityTreeInstance] = [], propScratch: [CityPropInstance] = [], itemScratch: [BattleItemInstance] = [], spriteScratch: [BattleSprite] = []
    private(set) var lastGPUTime: Double = 0
    var liveState: String { "frames \(drawn) distance \(distance) follow \(follow.map(String.init) ?? "none")" }
    private var drawn = 0
    var stats: String { let w = scene?.world; return "sites verts \(goings.map(\.count)) works \(w?.works.map { "\($0.what) \($0.kind) \(Int($0.w))x\(Int($0.d))x\(Int($0.top)) front \($0.front) side \($0.side)" } ?? []) homes \(w?.homes ?? 0) beds \(w?.beds ?? 0) for \(Int(w?.input.population ?? 0)) verts \(w?.vertices.count ?? 0) chunks \(w?.chunks.count ?? 0) trees \(w?.trees.map(\.count) ?? []) people \(scene?.crowd.count ?? 0) outside \(scene?.crowd.outside ?? 0) umbrellas \(scene?.crowd.sheltered ?? 0) lamps \(w?.lamps.count ?? 0) gpu \(String(format: "%.1f", lastGPUTime * 1000)) ms" }

    /// The moment everything in the city is drawn at, in simulated seconds; what the eye can still see of waves and leaves; and how far the clouds have gone.
    private var moment = 100.0, ripple: Float = 100, drift = SIMD2<Float>.zero, heading = SIMD2<Float>(1, 0), drawnOut: Float = 0, lastSim = SimClock.shared.seconds, told: (raw: Double, sim: Double) = (0, 0), lastLook: (SIMD3<Float>, SIMD3<Float>) = (.zero, .zero), spoke: CFTimeInterval = 0
    private var past: [MTLTexture?] = [nil, nil], hasPast = false
    private var time: Float { Float(moment) }
    private var lastTime = CACurrentMediaTime()

    // Orbit camera; close up it can lock on to a person.
    private var yaw: Float = 0.62, pitch: Float = 0.5, distance: Float = 12, target = SIMD3<Float>(0, 0.05, 0)
    private var goalDistance: Float = 12, goalTarget = SIMD3<Float>(0, 0.05, 0), follow: Int?
    private var fieldOfView: Float = 34
    private var minDistance: Float = 0.014, maxDistance: Float = 40
    private var cameraReach: Float = 1
    private var viewRay: (eye: SIMD3<Float>, inv: simd_float4x4) = (.zero, matrix_identity_float4x4)

    override init() { fatalError("Use init(device:view:)") }

    init(device: MTLDevice, view: MTKView) {
        self.device = device
        guard let q = device.makeCommandQueue() else { fatalError("WorldSim: unable to create a Metal command queue") }
        queue = q; mats = CityMaterials.shared(device)
        super.init()
        buildPipelines(output: view.colorPixelFormat); buildMeshes()
    }

    private func buildPipelines(output: MTLPixelFormat) {
        func make(_ name: String, _ vs: String, _ fs: String?, color: MTLPixelFormat, depth: MTLPixelFormat = .invalid, samples: Int = 1, cover: Bool = false, additive: Bool = false, blend: Bool = false) {
            let d = MTLRenderPipelineDescriptor(); d.label = name; d.vertexFunction = mats.library.makeFunction(name: vs); if let f = fs { d.fragmentFunction = mats.library.makeFunction(name: f) }
            d.colorAttachments[0].pixelFormat = color; d.depthAttachmentPixelFormat = depth; d.rasterSampleCount = samples; d.isAlphaToCoverageEnabled = cover
            if additive { let c = d.colorAttachments[0]!; c.isBlendingEnabled = true; c.destinationRGBBlendFactor = .one; c.sourceRGBBlendFactor = .one }
            if blend { let c = d.colorAttachments[0]!; c.isBlendingEnabled = true; c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .oneMinusSourceAlpha; c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha }
            do { pipes[name] = try device.makeRenderPipelineState(descriptor: d) } catch { fatalError("WorldSim: city pipeline \(name): \(error)") }
        }
        let hdr = MTLPixelFormat.rgba16Float, z = MTLPixelFormat.depth32Float
        make("scene", "sceneVS", "sceneFS", color: hdr, depth: z, samples: 4); make("prop", "propVS", "sceneFS", color: hdr, depth: z, samples: 4)
        make("person", "personVS", "personFS", color: hdr, depth: z, samples: 4); make("hair", "personVS", "personFS", color: hdr, depth: z, samples: 4, cover: true)
        make("tree", "treeVS", "treeFS", color: hdr, depth: z, samples: 4, cover: true); make("sky", "fullVS", "skyFS", color: hdr, depth: z, samples: 4)
        make("sceneZ", "sceneDepthVS", nil, color: .invalid, depth: z); make("propZ", "propDepthVS", nil, color: .invalid, depth: z); make("fleet", "fleetVS", "sceneFS", color: hdr, depth: z, samples: 4); make("fleetZ", "fleetDepthVS", nil, color: .invalid, depth: z); make("personZ", "personDepthVS", nil, color: .invalid, depth: z); make("treeZ", "treeDepthVS", "treeDepthFS", color: .invalid, depth: z)
        make("item", "itemVS", "sceneFS", color: hdr, depth: z, samples: 4); make("itemZ", "itemDepthVS", nil, color: .invalid, depth: z); make("sprite", "spriteVS", "spriteFS", color: hdr, depth: z, samples: 4, blend: true)
        make("ao", "fullVS", "aoFS", color: .r8Unorm); make("aoBlur", "fullVS", "aoBlurFS", color: .r8Unorm)
        make("down", "fullVS", "bloomDownFS", color: .rg11b10Float); make("up", "fullVS", "bloomUpFS", color: .rg11b10Float, additive: true); make("final", "fullVS", "finalFS", color: output); make("persist", "fullVS", "persistFS", color: hdr); make("lensDown", "fullVS", "lensDownFS", color: hdr); make("lensBlur", "fullVS", "lensBlurFS", color: hdr); make("finalLens", "fullVS", "finalLensFS", color: output)
        groundPipe = try! device.makeComputePipelineState(function: mats.library.makeFunction(name: "groundMapCS")!)
        func depth(_ f: MTLCompareFunction, _ w: Bool) -> MTLDepthStencilState { let d = MTLDepthStencilDescriptor(); d.depthCompareFunction = f; d.isDepthWriteEnabled = w; return device.makeDepthStencilState(descriptor: d)! }
        depthReversed = depth(.greater, true); depthSky = depth(.greaterEqual, false); depthShadow = depth(.less, true); depthOff = depth(.always, false)
        let sd = MTLTextureDescriptor(); sd.textureType = .type2DArray; sd.pixelFormat = z; sd.width = shadowSize; sd.height = shadowSize; sd.arrayLength = 3; sd.usage = [.renderTarget, .shaderRead]; sd.storageMode = .private
        shadowMap = device.makeTexture(descriptor: sd)
    }
    private static var meshCache: ([[(MTLBuffer, MTLBuffer, Int)]], [(MTLBuffer, Int)])?
    private func buildMeshes() {
        if let c = Self.meshCache { (treeMesh, propMesh) = c; return }
        treeMesh = CityTreeKind.allCases.map { k in (0..<3).map { l in let m = CityTreeBuilder.make(k, lod: l); return (device.makeBuffer(bytes: m.vertices, length: m.vertices.count * MemoryLayout<CityTreeVertex>.stride)!, device.makeBuffer(bytes: m.indices, length: m.indices.count * 4)!, m.indices.count) } }
        propMesh = CityProp.allCases.map { k in var v = CityPropBuilder.make(k); for i in v.indices { v[i].pos *= SIMD4(40, 40, 40, 1) }; return (v.isEmpty ? device.makeBuffer(length: 64)! : device.makeBuffer(bytes: v, length: v.count * 64)!, v.count) }
        Self.meshCache = (treeMesh, propMesh)
    }

    /// Called from SwiftUI whenever the city's live state refreshes.
    func update(layout new: CityMapLayout, snapshot snap: CityMapSnapshot) {
        let fresh = layout == nil || layout!.seed != new.seed || layout!.sizeClass != new.sizeClass || layout!.foundingEra != new.foundingEra || layout!.waterKind != new.waterKind || layout!.waterSide != new.waterSide
        layout = new; snapshot = snap; told = (snap.moment, SimClock.shared.seconds)
        if fresh { release(card: true); scene = nil; builtKey = 0; resetForLayout(new) }
    }

    /// Changes whenever the built city would look different.
    private func sceneKey(_ l: CityMapLayout, _ s: CityMapSnapshot) -> Int {
        if battle != nil { var h = Hasher(); h.combine(l.seed); h.combine(l.biome); h.combine(s.season); h.combine(Int((s.temperatureC + 60) / 9)); return h.finalize() | 1 }
        var h = Hasher(); h.combine(l.seed); h.combine(l.sizeClass); h.combine(l.dwellingTarget); h.combine(l.farmTarget); h.combine(l.crops); h.combine(l.markets); h.combine(l.settlementClass.rawValue); h.combine(l.homeReach); for w in l.worship { h.combine(w.faith); h.combine(w.form); h.combine(w.house); h.combine(w.begun); h.combine(w.teachings); h.combine(w.share > 0.5) }; for v in l.venues { h.combine(v.kind); h.combine(v.begun); h.combine(v.worn); let p = (s.growDay - v.begun) / v.kind.facts.days; h.combine(p >= 1 ? 9 : v.kind.open ? Int(p * 5) : 0) }; h.combine(l.preacher?.name); h.combine(l.preacher?.worship.faith); h.combine(l.herald?.key); h.combine(l.herald?.worship.faith); for g in l.guests { h.combine(g.key) }
        h.combine(Int(s.development * 8)); h.combine(s.population < 400 ? Int((s.population / 10).rounded(.up)) : 100 + Int(log(s.population) * 30));      // a new hut for every ten people, then new houses with every three per cent
         h.combine(Int(clampd(s.tradeLevel, 0, 1) * 5)); h.combine(s.season); h.combine(Int((s.temperatureC + 60) / 9)); h.combine(finished); return h.finalize() | 1
    }
    private func rebuildIfNeeded(_ l: CityMapLayout, _ s: CityMapSnapshot, now: CFTimeInterval) {
        let key = sceneKey(l, s); guard key != builtKey, !building, synchronous || scene == nil || now - builtAt > 4 else { return }
        building = true
        let prev = scene.flatMap { $0.world.input.layout.seed == l.seed ? $0.world.input.development : nil }
        var input = CityWorld.Input(layout: l, development: s.development, previousDevelopment: prev, population: s.population, trade: Float(clampd(s.tradeLevel, 0, 1)), season: s.season, seasonStrength: s.seasonStrength, growDay: s.growDay)
        let fight = battle; if let b = fight { input.field = true; input.camps = b.campLamps }; let materials = mats, first = fight != nil && fight!.sim == nil
        let climate = CityWardrobe.Climate(latitude: Float(s.latitude), longitude: Float(s.longitude), biome: l.biome, temperature: Float(s.temperatureC), era: min(13, max(l.foundingEra, Int(s.development))), lineup: debug["lineup"] == "1", wealth: Float(s.wealthPerCapita))
        let (dev, q, pipe) = (device, queue, groundPipe!), civil = SimClock.shared.civilDay, lives = scene.flatMap { $0.world.input.layout.seed == l.seed ? $0.crowd.lives : nil } ?? []
        let work = { [weak self] in
            let world = CityWorld(input), crowd = CityCrowd(world: world, climate: climate, civil: civil, lives: lives); let made = Scene(world, crowd, device: dev, queue: q, pipe: pipe); if first { fight!.prepare(world: world, materials: materials) }
            let finish = { guard let self else { return }; self.building = false; self.builtKey = key; self.builtAt = CACurrentMediaTime(); if fight == nil { CityHomes.shared.set(l.seed, world.homes, world.beds) }; guard let made, self.layout?.seed == l.seed else { return }
                if fight == nil { crowd.setLeader(self.snapshot?.leader) }
                let was = self.scene; self.scene = made; self.goings = world.works.map { _ in Going() }; let time = self.time; if let f = self.follow, self.pinned, fight == nil, let w = was { made.crowd.weather(rain: 0, hour: Float((s.localSeconds / 3600).truncatingRemainder(dividingBy: 24)), day: s.growDay, time: time, dt: -1); self.hand(f, from: w.crowd, to: made.crowd, time: time); made.crowd.adopt(w.crowd) } else { self.follow = nil; self.pinned = false; if fight == nil, let w = was, w.crowd.happening != nil { made.crowd.weather(rain: 0, hour: Float((s.localSeconds / 3600).truncatingRemainder(dividingBy: 24)), day: s.growDay, time: time, dt: -1); made.crowd.adopt(w.crowd) } }; fight?.ready = true; if world.growing { self.growStart = CACurrentMediaTime() }
                if fight == nil { CityAvatarStore.shared.keep(only: Set(crowd.cast)) } }
            if self?.synchronous == true { finish() } else { DispatchQueue.main.async(execute: finish) }
        }
        if synchronous { work() } else { buildQueue.async(execute: work) }
    }

    // MARK: Camera

    private func resetForLayout(_ l: CityMapLayout) {
        let built = l.radius * l.builtExtentFraction
        maxDistance = l.radius * 5.6; distance = max(built * 1.75, 1.2); pitch = 0.46; yaw = 0.62; target = SIMD3(0, 0.1, 0); follow = nil
        if l.waterKind > 0 {   // start with the waterfront facing the camera
            yaw = [0, Float.pi * 0.5, Float.pi, -Float.pi * 0.5][((l.waterSide % 4) + 4) % 4]
            let out = [SIMD3<Float>(0, 0, 1), SIMD3(1, 0, 0), SIMD3(0, 0, -1), SIMD3(-1, 0, 0)][((l.waterSide % 4) + 4) % 4]; target = out * l.radius * 0.2 + SIMD3(0, 0.1, 0)
        }
        if battle != nil { minDistance = 0.05; maxDistance = 7.5; distance = 2.45; pitch = 0.42; yaw = 0.10; target = SIMD3(0, 0.05, l.waterKind == 2 ? -0.30 : 0) }      // over the shoulder of the field, armies left and right
        goalDistance = distance; goalTarget = target
    }
    /// True while someone is followed because they were clicked on; then only the user ends it.
    private var pinned = false, identity: UInt64 = 0, goalPitch: Float?, goalYaw: Float?
    private var requestedLeader: UUID?
    private func release(card: Bool) { requestedLeader = nil; follow = nil; pinned = false; if card { DispatchQueue.main.async { CityFollowed.shared.end() } } }
    /// A click on the city: follows the person under it, or lets go of whoever was followed.
    func click(at n: SIMD2<Float>, viewHeight: Float) {
        guard battle == nil, let s = scene else { return }; let p = viewRay.inv * SIMD4(n.x, n.y, 0.5, 1), eye = viewRay.eye, dir = simd_normalize(SIMD3(p.x, p.y, p.z) / p.w - eye), time = self.time
        let point = 2 * tanf(fieldOfView * .pi / 360) / max(viewHeight, 1)
        let hit = s.crowd.pick(origin: eye, dir: dir, time: time, slack: point * 9) { q in let d = eye - q, l = simd_length(d); return s.world.clearance(from: q, along: d / l, upTo: l) >= l * 0.999 }
        guard let (i, _) = hit else { release(card: true); return }
        startFollowing(i, at: time)
    }

    /// The name can be clicked before the background scene build finishes.
    func followLeader(_ id: UUID) { requestedLeader = id }

    private func updateLeader(_ crowd: CityCrowd, at time: Float) {
        let leader = snapshot?.leader
        if crowd.leader?.id != leader?.id {
            if let i = crowd.leaderIndex, follow == i {
                follow = nil
                pinned = false
                if !crowd.dead(i) { CityFollowed.shared.end() }
            }
            crowd.setLeader(leader)
        }
        guard let request = requestedLeader else { return }
        requestedLeader = nil
        guard request == leader?.id, let i = crowd.showLeader() else { return }
        startFollowing(i, at: time)
        // A map click already has a clear line of sight. A name click may start
        // on the far side of a wall, so first look for room in front of the leader.
        guard let (head, facing) = crowd.head(i, time: time), let world = scene?.world else { return }
        goalDistance = 0.105; face(i, head, facing, world, time)
    }
    /// How far the camera can stand back before a wall, or a building that is going up, comes between.
    private func room(_ w: CityWorld, from: SIMD3<Float>, along back: SIMD3<Float>, upTo far: Float) -> Float {
        var reach = w.clearance(from: from, along: back, upTo: far); let day = snapshot?.growDay ?? 197
        for q in w.works where simd_distance(q.center, from) < q.radius + far { let p = q.progress(day); if q.inside(from, p) { continue }; var t: Float = 0.008; while t < reach { if q.inside(from + back * t, p) { reach = max(t - 0.006, 0.01); break }; t += 0.008 } }
        // The one workshop with a wall: the garage, closed at the back.
        for g in w.plan.sites where g.kind == .garage && simd_distance(g.pos, SIMD2(from.x, from.z)) < 0.25 + far {
            let e = cosf(g.yaw), f = sinf(g.yaw), base = w.ground.height(g.pos); func own(_ p: SIMD3<Float>) -> SIMD3<Float> { let d = SIMD2(p.x, p.z) - g.pos; return SIMD3(d.x * e - d.y * f, p.y - base, d.x * f + d.y * e) / cityMetre + SIMD3(0, 0, CityWorkplan.size(.garage).y + 0.9) }
            let a = own(from), b = own(from + back * reach), z: Float = a.z > -3.4 ? -3.3 : -3.6; if (a.z - z) * (b.z - z) < 0 { let t = (a.z - z) / (a.z - b.z), h = a + (b - a) * t; if abs(h.x) < 3.9, h.y < 3.2 { reach = max(reach * t - 0.004, 0.01) } }
        }
        return reach
    }
    /// When to make sure that someone who has just been called out of a house is in sight.
    private var looks: [Double] = []
    private func lookAgain(_ time: Float) {
        guard let t = looks.first, CACurrentMediaTime() > t else { return }; looks.removeFirst(); guard pinned, let i = follow, let s = scene, let (head, facing) = s.crowd.head(i, time: time) else { looks = []; return }
        if s.crowd.whereabouts(i, time: time) == "at home" { s.crowd.stepOut(i, time: time) }
        let c = cosf(pitch), back = SIMD3(c * sinf(yaw), sinf(pitch), c * cosf(yaw)), free = room(s.world, from: head - SIMD3(0, 0.016, 0), along: back, upTo: goalDistance)
        if free < goalDistance * 0.7 || s.crowd.hides(i, from: head, along: back, upTo: goalDistance, time: time) { face(i, head, facing, s.world, time) }
    }
    /// Turns the camera to the side from which someone is seen best.
    private func face(_ i: Int, _ head: SIMD3<Float>, _ facing: Float, _ world: CityWorld, _ time: Float) {
        // Over the walls of a house that is being built.
        let day = snapshot?.growDay ?? 197; if world.works.contains(where: { $0.inside(head, $0.progress(day)) }) { goalPitch = 1.05 }
        let focus = head - SIMD3(0, 0.016, 0), angle = goalPitch ?? pitch
        var best: Float = 0
        for offset: Float in [0, 0.65, -0.65, 1.3, -1.3, 2, -2, .pi] {
            let a = facing + offset, back = SIMD3(cosf(angle) * sinf(a), sinf(angle), cosf(angle) * cosf(a))
            let free = room(world, from: focus, along: back, upTo: goalDistance) * (scene?.crowd.hides(i, from: head, along: back, upTo: goalDistance, time: time) == true ? 0.4 : 1)
            if free > best { best = free; yaw = a }
            if free >= goalDistance { break }
        }
    }

    private func startFollowing(_ i: Int, at time: Float) {
        requestedLeader = nil
        guard let w = scene?.crowd.someone(i, time: time) else { release(card: true); return }
        follow = i; pinned = true; identity = w.key; CityFollowed.shared.begin(w, now(i, time)); goalDistance = min(goalDistance, 0.105); if pitch > 0.34 { goalPitch = 0.24 }
    }
    /// Dev tool: where on the view someone stands, and who is followed.
    func spot(_ i: Int) -> SIMD2<Float>? {
        guard let h = scene?.crowd.head(i, time: time) else { return nil }; let p = h.0 - SIMD3(0, 0.005, 0), q = viewRay.inv.inverse * SIMD4(p, 1); return q.w > 0 ? SIMD2(q.x, q.y) / q.w : nil
    }
    /// Dev tool: follows someone as a click does, a grown-up or a child, and tells of them.
    func pin(child: Bool, skip: Int = 0) -> CitySomeone? { guard let c = scene?.crowd else { return nil }; var n = skip; for i in 0..<c.count { guard let w = c.someone(i, time: time), w.child == child, !["at home", "indoors"].contains(c.whereabouts(i, time: time)) else { continue }; if n > 0 { n -= 1; continue }; follow = i; pinned = true; identity = w.key; CityFollowed.shared.begin(w, now(i, time)); return w }; return nil }
    var guests: String { (scene?.crowd.guestList ?? "") + "\n" + (follow.flatMap { scene?.crowd.invited($0) } ?? "") }
    /// Dev tool: what those who were called are doing.
    var company: [String] { guard let c = scene?.crowd else { return [] }; return (0..<c.count).filter { c.called($0) }.compactMap { c.about($0, time: time)?.doing } }
    var census: String { scene?.crowd.census ?? "" }
    var followed: Int? { follow }
    var sits: Bool { follow.map { scene?.crowd.sits($0) ?? false } ?? false }
    var closetWorn: CityCloset? { follow.flatMap { scene?.crowd.someone($0, time: time)?.closet } }
    var scan: String { follow.flatMap { scene?.crowd.scan($0) } ?? "" }
    func look(at i: Int) -> Bool { guard let s = scene, s.crowd.whereabouts(i, time: time) != "at home", let h = s.crowd.head(i, time: time) else { return false }; target = h.0 + SIMD3(0.06, 0, 0.04); goalTarget = target; distance = 0.7; goalDistance = 0.7; pitch = 1.1; return true }
    private func now(_ i: Int, _ time: Float) -> CityFollowed.Now { let a = scene?.crowd.about(i, time: time); return .init(title: a?.title ?? "", doing: a?.doing ?? "", place: scene?.crowd.whereabouts(i, time: time) ?? "") }
    /// The person followed goes on living in the rebuilt city, or as a grown-up.
    private func hand(_ i: Int, from old: CityCrowd, to new: CityCrowd, time: Float, grown: Bool = false) {
        let at = old.head(i, time: time)?.0 ?? target
        if let k = new.takeIn(old, i, at: at, time: time, key: identity, grown: grown), let w = new.someone(k, time: time) { follow = k; CityFollowed.shared.carry(on: w, now(k, time)) } else { release(card: true) }
    }
    private var shown = 0.0
    /// Starts what God had someone call people to, tells the city window how it goes, and takes the camera there.
    private func gatherings(_ time: Float) {
        let T = SoulTalk.shared; guard battle == nil, let crowd = scene?.crowd else { return }
        if T.near == nil { T.near = { [weak self] k in guard let s = self, let c = s.scene?.crowd, s.battle == nil else { return [] }; return c.neighbours(of: k, time: s.time) } }
        while let (k, task) = T.calls.first { T.calls.removeFirst(); if let i = crowd.index(of: k) { crowd.order(i, task, time: time); shown = 0 } }
        if T.attend { T.attend = false; if let (i, y) = crowd.hasten(time: time) { shown = 0; startFollowing(i, at: time); goalDistance = 0.23; goalPitch = 0.30; goalYaw = y + 1.0 } }
        let (r, m) = crowd.news(); if !r.isEmpty || !m.isEmpty { DispatchQueue.main.async { T.tell?(r, m) } }
        let t = CACurrentMediaTime(); guard t - shown > 0.25 else { return }; shown = t; let h = crowd.happening, w = pinned && h != nil && follow.map { crowd.called($0) } == true; if h != T.happening || w != T.watching { DispatchQueue.main.async { if T.happening != h { T.happening = h }; if T.watching != w { T.watching = w } } }
    }
    private var counted = 0.0
    /// Tells the list beside the city who lives here.
    private func residents(_ time: Float) {
        let R = CityResidents.shared; guard battle == nil else { return }
        if R.find == nil || !finds { finds = true; R.find = { [weak self] k in guard let s = self, let c = s.scene?.crowd else { return nil }; return c.index(of: k).flatMap { c.someone($0, time: s.time) } } }
        let t = CACurrentMediaTime(); guard R.open, t - counted > 1 else { return }; counted = t; let l = scene?.crowd.everyone(time: time) ?? []; DispatchQueue.main.async { R.set(l) }
    }
    private var finds = false
    /// Keeps the card beside the city up to date and does what it asks for.
    private func attend(_ time: Float) {
        gatherings(time); residents(time)
        // Someone who moved here is looked for as soon as the city stands.
        if let w = SoulTalk.shared.wanted { if CACurrentMediaTime() > w.until { SoulTalk.shared.wanted = nil } else if let crowd = scene?.crowd, let i = crowd.index(of: w.key) { SoulTalk.shared.wanted = nil; crowd.callOut(i); startFollowing(i, at: time); if let w = scene?.world, let (head, facing) = crowd.head(i, time: time) { face(i, head, facing, w, time); let t = CACurrentMediaTime(); looks = [t + 0.7, t + 1.6, t + 2.8] } } }
        lookAgain(time)
        guard pinned else { return }; let c = CityFollowed.shared; if c.letGo { c.letGo = false; release(card: false); return }; if follow == nil { release(card: true); return }
        if c.grownUp, let f = follow, let s = scene { hand(f, from: s.crowd, to: s.crowd, time: time, grown: true) }
        if let f = follow, scene?.crowd.dead(f) == true { release(card: false); return }
        if let f = follow, let crowd = scene?.crowd {
            let talk = SoulTalk.shared; if talk.open { crowd.listen(f, towards: viewRay.eye, time: time) }
            while let (key, task) = talk.tasks.first { talk.tasks.removeFirst(); if key == c.who?.key { crowd.order(f, task, time: time) } }
            // Beyond the last houses the camera stays behind and looks after them.
            if crowd.parting(f) { if let (_, y) = crowd.head(f, time: time) { goalYaw = y + .pi; goalPitch = 0.16 }; release(card: false); c.parted(); return }
        }
        let t = CACurrentMediaTime(); if let f = follow, SimClock.shared.rate < SimClock.blurred || t - spoke > 0.3 { spoke = t; c.update(now(f, time), tall: scene?.crowd.tall(f)) }
    }
    func resetCamera() { release(card: true); if let l = layout { resetForLayout(l) } }

    /// Places the camera for off-screen shots.
    func debugCamera(_ o: [String: String]) {
        debug = o; func f(_ k: String) -> Float? { o[k].flatMap(Float.init) }
        if let v = f("yaw") { yaw = v }; if let v = f("pitch") { pitch = v }; if let v = f("dist") { distance = v }
        if let v = f("tx") { target.x = v }; if let v = f("ty") { target.y = v }; if let v = f("tz") { target.z = v }
        goalDistance = distance; goalTarget = target
    }
    func orbit(dx: Float, dy: Float) { looks = []; goalPitch = nil; goalYaw = nil; yaw -= dx * 0.0052; pitch = min(max(pitch + dy * 0.0045, 0.02), 1.45) }

    /// The arrow keys that are held: to the right and upwards positive.
    var keys = SIMD2<Float>.zero
    private var glide = SIMD2<Float>.zero
    /// Dev tool: where the camera is.
    var angles: (yaw: Float, pitch: Float, at: SIMD3<Float>) { (yaw, pitch, target) }
    /// Moves the camera for as long as the keys are held: round whoever is followed, and otherwise over the city.
    func steer(_ dt: Float) {
        glide += (keys - glide) * (1 - expf(-dt * 10)); if keys == .zero, simd_length(glide) < 0.01 { glide = .zero }; guard glide != .zero else { return }
        looks = []; if follow != nil { goalPitch = nil; goalYaw = nil; yaw += glide.x * 1.5 * dt; pitch = min(max(pitch + glide.y * 0.9 * dt, 0.02), 1.45) } else { pan(dx: -glide.x * 0.45 * dt, dy: -glide.y * 0.45 * dt, viewHeight: 1) }
    }

    /// How far from the centre the camera may look: past the edge of town, out to the airfield.
    private func keepNearTown(_ p: SIMD3<Float>) -> SIMD3<Float> {
        guard let l = layout else { return p }
        let r = simd_length(SIMD2(p.x, p.z)), m = max(l.radius * 1.3, l.radius + (l.airportBlocks.isEmpty ? 4 : 9)); return r > m ? SIMD3(p.x * m / r, p.y, p.z * m / r) : p
    }
    /// Slides the view over the city as if the ground were held under the cursor (movement in points, up is positive).
    func pan(dx: Float, dy: Float, viewHeight: Float) {
        release(card: pinned); goalPitch = nil; goalYaw = nil
        let perPoint = 2 * distance * cameraReach * tanf(fieldOfView * .pi / 360) / max(viewHeight, 1), away = dy / max(sinf(pitch), 0.30)
        let move = SIMD3(-cosf(yaw) * dx + sinf(yaw) * away, 0, sinf(yaw) * dx + cosf(yaw) * away) * perPoint
        func slide(_ p: SIMD3<Float>) -> SIMD3<Float> {
            var q = keepNearTown(p + move); if let g = scene?.world.ground { q.y += g.height(SIMD2(q.x, q.z)) - g.height(SIMD2(p.x, p.z)) }; return q
        }
        target = slide(target); goalTarget = slide(goalTarget)
    }

    /// Zooms towards the point under the cursor (normalised device coordinates); over a person it locks on to them.
    func zoom(by factor: Float, at ndc: SIMD2<Float>? = nil) {
        let old = goalDistance; goalDistance = min(max(goalDistance * factor, minDistance), maxDistance)
        guard let s = scene else { return }
        if factor > 1 { if goalDistance > 0.6, !pinned { follow = nil }; if let l = layout, goalDistance > l.radius { goalTarget += (SIMD3(0, 0.1, 0) - goalTarget) * min(1, (goalDistance / old - 1) * 1.5) }; return }
        guard follow == nil, let n = ndc else { return }
        let p = viewRay.inv * SIMD4(n.x, n.y, 0.5, 1), dir = simd_normalize(SIMD3(p.x, p.y, p.z) / p.w - viewRay.eye), time = self.time
        if let b = battle { if goalDistance < 0.75, let i = b.pick(origin: viewRay.eye, dir: dir) { follow = i; return } } else if goalDistance < 1.6, let hit = s.crowd.pick(origin: viewRay.eye, dir: dir, time: time, slack: 0.03) { follow = hit.0; return }
        // March the ray to the ground.
        var t: Float = 0, hit: SIMD3<Float>?; for _ in 0..<200 { let q = viewRay.eye + dir * t, h = q.y - s.world.ground.height(SIMD2(q.x, q.z)); if h < 0.002 { hit = q; break }; t += max(h * 0.6, 0.003); if t > 80 { break } }
        if let h = hit { goalTarget += (h + SIMD3(0, 0.02, 0) - goalTarget) * (1 - goalDistance / old) }
        goalTarget = keepNearTown(goalTarget)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    // MARK: Frame

    private func resize(_ w: Int, _ h: Int) {
        if targets.w == w, targets.h == h { return }
        func tex(_ f: MTLPixelFormat, _ w: Int, _ h: Int, samples: Int = 1, transient: Bool = false) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: max(w, 1), height: max(h, 1), mipmapped: false); d.usage = transient ? .renderTarget : [.renderTarget, .shaderRead]; d.storageMode = transient ? .memoryless : .private
            if samples > 1 { d.textureType = .type2DMultisample; d.sampleCount = samples }; return device.makeTexture(descriptor: d)
        }
        targets = Targets(w: w, h: h, msaa: tex(.rgba16Float, w, h, samples: 4, transient: true), depth: tex(.depth32Float, w, h, samples: 4, transient: true), hdr: tex(.rgba16Float, w, h), half: tex(.depth32Float, w / 2, h / 2), ao: tex(.r8Unorm, w / 2, h / 2), aoBlur: tex(.r8Unorm, w / 2, h / 2))
        if battle != nil { targets.lens = tex(.rgba16Float, w / 2, h / 2); targets.soft = tex(.rgba16Float, w / 2, h / 2) }
        targets.bloom = (1...6).compactMap { tex(.rg11b10Float, w >> $0, h >> $0) }
    }
    private func upload<T>(_ slot: Int, _ a: [T]) -> MTLBuffer? {
        let len = max(a.count, 1) * MemoryLayout<T>.stride; if (ring[slot][frame]?.length ?? 0) < len { ring[slot][frame] = device.makeBuffer(length: len * 3 / 2 + 1024, options: .storageModeShared) }
        a.withUnsafeBytes { if let p = $0.baseAddress, $0.count > 0 { memcpy(ring[slot][frame]!.contents(), p, $0.count) } }; return ring[slot][frame]
    }

    private struct Batch { var mesh: Int; var lod: Int; var first: Int; var count: Int }
    private struct DrawList { var chunks: [CityWorld.Chunk] = []; var sites: [Int] = []; var trees: [Batch] = [], props: [Batch] = [], fleet: [Batch] = [] }

    private static func planes(_ m: simd_float4x4) -> [SIMD4<Float>] {
        let t = m.transpose, r0 = t.columns.0, r1 = t.columns.1, r3 = t.columns.3
        return [r3 + r0, r3 - r0, r3 + r1, r3 - r1].map { $0 / simd_length(SIMD3($0.x, $0.y, $0.z)) }
    }

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime(), dt = Float(min(max(now - lastTime, 0), 0.1)); lastTime = now
        // How much simulated time has gone by since the last picture. Everything that moves here moves by that.
        let clock = SimClock.shared, rate = clock.rate, sim = clock.seconds, gone = synchronous ? 0 : min(max(sim - lastSim, 0), rate * 0.3), fast = !synchronous && rate > SimClock.blurred, dayless = !synchronous && rate > SimClock.dayless; lastSim = sim
        moment += gone; if fast { moment = moment.truncatingRemainder(dividingBy: 4096) }; ripple += min(Float(gone), dt * 16)
        if !synchronous, var q = snapshot { q.move(to: clock.driven ? sim + q.longitude * 240 : told.raw + sim - told.sim); snapshot = q }
        var time = debug["time"].flatMap(Float.init) ?? self.time
        let size = view.drawableSize, W = Int(size.width), H = Int(size.height); guard W > 8, H > 8 else { return }
        if let l = layout, let s = snapshot { rebuildIfNeeded(l, s, now: now) }
        resize(W, H)
        guard let hdr = targets.hdr, let msaa = targets.msaa, let msaaZ = targets.depth, let half = targets.half, let ao = targets.ao, let aoB = targets.aoBlur else { return }
        var lit = snapshot; if dayless { lit?.localSeconds = 37_200 }      // days run together: the light of a forenoon stands for them all
        var light = lit.map { CityLighting.compute(snap: $0, biome: layout?.biome ?? .grassland) } ?? CityLighting.compute(snap: .sample(population: 1, development: 1), biome: .grassland)
        if battle != nil { light.fog = light.fog * 1.8 + 0.012 }      // dust and powder smoke hang over the field, and the land beyond fades into the air
        if battle != nil, light.dark > 0 {      // open country has no street lamps: a bright moon, so that a night battle can be followed
            let k = light.dark; light.skyAmb += SIMD3(0.110, 0.140, 0.205) * k; light.gndAmb += SIMD3(0.045, 0.052, 0.070) * k; light.exposure *= 1 + 0.35 * k; if light.sun.x < 0.1 { light.sun *= 1 + 3.6 * k; light.strength = max(light.strength, 0.35 * k) }; light.horizon += SIMD3(0.010, 0.014, 0.026) * k
        }

        // Camera eases towards its goal and keeps clear of the ground.
        let ease = synchronous ? 1 : 1 - expf(-dt * 9); if !synchronous { steer(dt) }
        func live(_ c: CityCrowd, _ t: Float) { c.weather(rain: light.wet > 0.2 ? light.wet : 0, hour: Float(((snapshot?.localSeconds ?? 43200) / 3600).truncatingRemainder(dividingBy: 24)), day: snapshot?.growDay ?? 197, time: t, dt: synchronous ? -1 : Float(gone), civil: clock.civilDay, follow: pinned ? follow : nil, real: dt, dayless: dayless) }
        if battle == nil, let c = scene?.crowd {
            updateLeader(c, at: time)
            if synchronous { live(c, time) }
        }
        if synchronous, let k = debug["person"].flatMap(Int.init) { follow = k }; if synchronous, let k = debug["job"]?.replacingOccurrences(of: "_", with: " ") { let t0 = time; for i in 0..<60 { time = t0 + Float(i) * 12; if let c = scene?.crowd { live(c, time) }; follow = scene?.crowd.find(k, time: time, skip: Int(debug["n"] ?? "0") ?? 0); if follow != nil { break } }; if follow == nil { print("nobody:", k) } }; if synchronous, drawn == 0, let n = debug["audit"].flatMap(Float.init), let c = scene?.crowd { print(c.audit(speed: n, from: snapshot?.growDay ?? 197)) }; if synchronous, drawn == 0, debug["fest"] != nil, let c = scene?.crowd { print(c.guestList) }; if synchronous, debug["roll"] != nil, let c = scene?.crowd { print(c.roll(time: time)) }
        if synchronous, debug["ty"] == nil, let g = scene?.world.ground { target.y = g.height(SIMD2(target.x, target.z)) + 0.03; goalTarget = target }
        var headYaw: Float = 0
        if let f = follow, fast, battle == nil, scene?.crowd.whereabouts(f, time: time) == "at home" {} else if let f = follow, let (h, y) = battle != nil ? battle!.head(f) : scene?.crowd.head(f, time: time) { let low = min(1, goalDistance / 0.11); goalTarget = h - SIMD3(0, 0.016 * low, 0); headYaw = y; if !synchronous || debug["dist"] == nil { goalDistance = min(goalDistance, pinned ? 6 : 0.9) } } else if follow != nil { follow = nil }
        if let y = goalYaw { let d = remainderf(y - yaw, 2 * .pi); yaw += d * ease * 0.25; if abs(d) < 0.01 { goalYaw = nil } }
        if let p = goalPitch { pitch += (p - pitch) * ease * 0.6; if abs(p - pitch) < 0.004 { goalPitch = nil } }
        distance *= powf(goalDistance / distance, ease); target += (goalTarget - target) * (follow != nil && distance < 0.3 ? max(ease, 0.35) : ease)
        let vy = debug["face"] != nil ? headYaw + yaw : yaw, cp = cosf(pitch)
        let back = SIMD3(cp * sinf(vy), sinf(pitch), cp * cosf(vy)); var reach = distance
        if let w = scene?.world, distance < 3 { reach = room(w, from: target, along: back, upTo: distance) }
        cameraReach += (min(reach, distance) / distance - cameraReach) * (synchronous ? 1 : min(1, dt * 7))
        var eye = target + back * distance * cameraReach
        if let g = scene?.world.ground { eye.y = max(eye.y, g.height(SIMD2(eye.x, eye.z)) + min(0.03, distance * 0.35)) }
        let viewM = OrbitCamera.lookAt(eye: eye, target: target, up: SIMD3(0, 1, 0)), aspect = Float(W) / Float(H), fov: Float = distance < 0.4 ? 34 : 34 + 12 * citySS(0.4, 4, distance), near = min(max(distance * 0.03, 0.0008), 0.04), ys = 1 / tanf(fov * .pi / 360)
        let proj = simd_float4x4(columns: (SIMD4(ys / aspect, 0, 0, 0), SIMD4(0, ys, 0, 0), SIMD4(0, 0, 0, -1), SIMD4(0, 0, near, 0)))
        fieldOfView = fov
        var u = CityUniforms(); u.viewProj = proj * viewM; u.invViewProj = u.viewProj.inverse; viewRay = (eye, u.invViewProj)

        // Shadow cascades: spheres round what the camera looks at, growing to the whole city.
        let R = (layout?.radius ?? 4), shadows = light.strength > 0.01 && scene != nil, fwd = simd_normalize(target - eye), sd = simd_normalize(SIMD3(light.sunDir.x, max(light.sunDir.y, 0.10), light.sunDir.z))
        let r0 = min(max(distance * 0.62, 0.05), R * 0.8), r2 = max(R * 1.35, r0 * 1.2), radii = [r0, min(max(sqrtf(r0 * r2), r0 * 1.6), r2), r2], centers = [eye + fwd * min(distance, r0 * 1.6), eye + fwd * min(max(distance, radii[1] * 0.75), radii[1] * 1.6), SIMD3<Float>(0, 0, 0) + (SIMD3(target.x, 0, target.z) * 0.35)]
        var svp: [simd_float4x4] = []
        for k in 0..<3 {
            let up: SIMD3<Float> = abs(sd.y) > 0.97 ? SIMD3(0, 0, 1) : SIMD3(0, 1, 0), rot = OrbitCamera.lookAt(eye: .zero, target: -sd, up: up), r = radii[k], tx = 2 * r / Float(shadowSize)
            var c = rot * SIMD4(centers[k], 1); c.x = (c.x / tx).rounded() * tx; c.y = (c.y / tx).rounded() * tx
            let depth = max(r * 2, 14) as Float
            svp.append(cityOrtho(left: c.x - r, right: c.x + r, bottom: c.y - r, top: c.y + r, near: -c.z - depth, far: -c.z + depth) * rot)
        }
        u.shadow0 = svp[0]; u.shadow1 = svp[1]; u.shadow2 = svp[2]
        u.camPos = SIMD4(eye, 1); u.sunDir = SIMD4(light.sunDir, light.strength); u.sunColor = SIMD4(light.sun, 1); u.skyAmb = SIMD4(light.skyAmb, 1); u.gndAmb = SIMD4(light.gndAmb, 1); u.skyTop = SIMD4(light.top, light.stars); u.skyHorizon = SIMD4(light.horizon, light.disc)
        // Clouds go with the wind, which blows harder aloft; 1.5 km up. Too fast to follow, they draw out along their way.
        if let w = snapshot?.wind { let v = w * (1.8 * 1.15 / 1500), l = max(simd_length(v), 0.002), way = simd_length(w) > 0.3 ? simd_normalize(w) : heading
            heading = simd_normalize(heading + (way - heading) * min(1, dt * 0.8) + SIMD2(1e-5, 0)); drawnOut += (log(1 + l * Float(rate) * 0.3) - drawnOut) * min(1, dt * 4); drift += heading * l * Float(gone) * expf(-drawnOut) }
        u.lapse = SIMD4(expf(-drawnOut), drift.x, drift.y, fast ? 0 : 1); u.wind = SIMD4(heading.x, heading.y, 0, 0)
        u.params = SIMD4(synchronous ? time : ripple, light.exposure * (debug["ev"].flatMap(Float.init) ?? 1), light.fog, (1 + light.wet) * u.lapse.w); u.light = SIMD4(light.lamps, light.cloud, light.wet, light.snow)
        let mh = scene?.world.mapHalf ?? 1; u.shadowP = SIMD4(shadows ? 1 : 0, 1 / Float(shadowSize), -mh, -mh); u.gmap = SIMD4(0.5 / mh, (scene?.world.sidewalk ?? 0) * 40, battle != nil ? 1 : 0, Float(layout?.biome.rawValue ?? 6))
        if let l = layout { let o = [SIMD2<Float>(0, 1), SIMD2(1, 0), SIMD2(0, -1), SIMD2(-1, 0)][((l.waterSide % 4) + 4) % 4], ice = l.biome == .iceCap || l.biome == .seaIce
            u.water = SIMD4(o.x, o.y, l.shore?.level ?? 0, Float(l.waterKind)); u.water2 = SIMD4(abs(o.y), abs(o.x), l.riverWidth * 0.5, ice ? 1 : 0) }
        let grow = Float(min(1, max(0, (now - growStart) / 3.2))), g3 = 1 - powf(1 - grow, 3); u.screen = SIMD4(Float(W), Float(H), near, synchronous ? 1 : 0.05 + 0.95 * g3); u.grassTint = SIMD4(light.grass, 0); u.leafTint = light.leaf

        inflight.wait(); drawn += 1; frame = (frame + 1) % 3
        guard let cmd = queue.makeCommandBuffer() else { inflight.signal(); return }
        let gate = inflight      // held by the frame itself: the view may be closed before the GPU is done
        cmd.addCompletedHandler { [weak self] c in gate.signal(); self?.lastGPUTime = c.gpuEndTime - c.gpuStartTime; if let e = c.error { print("WorldSim: city frame failed: \(e)") } }

        // ---- What is visible, for the camera and for each shadow cascade ----
        let cam = Self.planes(u.viewProj), sharp = tanf(fov * .pi / 360) / 0.42 * (900 / Float(H) * 1.0 + 0.2); var lists: [DrawList] = []; var draws: [CityCrowd.Draw] = [], items: [BattleScene.Item] = []
        treeScratch.removeAll(keepingCapacity: true); propScratch.removeAll(keepingCapacity: true)
        if let s = scene {
            if let day = snapshot?.growDay { s.world.grow(day: day) }
            if let q = debug["herd"]?.split(separator: ":").compactMap({ Int($0) }), q.count == 2, s.world.plan.herds.indices.contains(q[0]), s.world.plan.herds[q[0]].beasts.indices.contains(q[1]) { let p = s.world.plan.herds[q[0]].beasts[q[1]].1; target = SIMD3(p.x, s.world.ground.height(p) + 0.02, p.y); goalTarget = target }
            if let k = debug["site"], let p = s.world.plan.sites.filter({ "\($0.kind)" == k }).dropFirst(Int(debug["n"] ?? "0") ?? 0).first { let c = p.pos - SIMD2(sinf(p.yaw), cosf(p.yaw)) * CityWorkplan.size(p.kind).y * cityMetre; target = SIMD3(c.x, s.world.ground.height(c) + 0.025, c.y); goalTarget = target; yaw = p.yaw + (Float(debug["turn"] ?? "") ?? 0.45) }
            if let k = debug["shrine"].flatMap(Int.init), s.world.plan.shrines.indices.contains(k) { let p = s.world.plan.shrines[k], c = p.at(0, 0); target = SIMD3(c.x, s.world.ground.height(c) + 0.06, c.y); goalTarget = target; yaw = p.yaw + (Float(debug["turn"] ?? "") ?? 0.45) }
            if let k = debug["see"] { if let p = s.world.venues.first(where: { $0.kind.rawValue == k }) { target = SIMD3(p.pos.x, s.world.ground.height(p.pos) + 0.06, p.pos.y); goalTarget = target; yaw = p.yaw + (Float(debug["turn"] ?? "") ?? 0.45) } else { print("no room for", k) } }
            if let k = debug["green"].flatMap(Int.init), s.world.plan.greens.indices.contains(k) { let p = s.world.plan.greens[k]; target = SIMD3(p.pos.x, s.world.ground.height(p.pos) + 0.02, p.pos.y); goalTarget = target; yaw = p.yaw + (Float(debug["turn"] ?? "") ?? 0.45) }
            if debug["fest"] != nil, let (_, p, y) = s.crowd.feast(0) { target = p + SIMD3(0, 0.02, 0); goalTarget = target; yaw = y + (Float(debug["turn"] ?? "") ?? 0.45) }
            if debug["square"] != nil, let p = s.world.plan.square { target = SIMD3(p.pos.x, s.world.ground.height(p.pos) + 0.02, p.pos.y); goalTarget = target; yaw = p.yaw + (Float(debug["turn"] ?? "") ?? 0.45) }
            if debug["view"] == "farm", let q = s.world.input.layout.farms.dropFirst(Int(debug["n"] ?? "0") ?? 0).first { target = SIMD3(q.x, s.world.ground.height(SIMD2(q.x, q.z)) + 0.03, q.z); goalTarget = target }
            var moving: [[CityPropInstance]] = battle != nil ? Array(repeating: [], count: s.world.props.count) : movingCars(s, time); if battle == nil { movers(s, time, &moving); raiseSites(s, now: now); let day = snapshot?.growDay ?? 197; for (k, q) in s.world.works.enumerated() { for (c, i) in q.machines(q.progress(day), time: time, working: s.crowd.crew(onSite: k) > 0) { moving[c.rawValue].append(i) } }
                if let n = debug["works"].flatMap(Int.init), s.world.works.indices.contains(n) { let q = s.world.works[n], g = q.at(0, q.d / 2); target = SIMD3(g.x, q.y + 0.05, g.y); goalTarget = target; yaw = q.yaw + (Float(debug["turn"] ?? "") ?? 0.45) } }; moved = moving
            if let n = debug["wayside"].flatMap(Int.init), s.world.plan.waysides.indices.contains(n) { let q = s.world.plan.waysides[n]; target = SIMD3(q.0.x, s.world.ground.height(q.0) + 0.03, q.0.y); goalTarget = target; yaw = q.1 + (Float(debug["turn"] ?? "") ?? 0.45) }
            if let g = debug["idols"] { for k in CityIdol.allCases { let x = target.x + (Float(k.rawValue) - 3.5) * 1.1 / 40, z = target.z; moving[k.prop.rawValue].append(CityPropInstance(posScale: SIMD4(x, s.world.ground.height(SIMD2(x, z)), z, 1.5 / 40), rot: SIMD4(1, 0, 0, 1), color: (g == "stone" ? CityIdol.Finish.stone(rgb(0.36, 0.34, 0.31)) : g == "bronze" ? .bronze(rgb(0.50, 0.32, 0.12)) : .painted).color)) } }
            for pass in 0..<4 {
                let pl = pass == 0 ? cam : Self.planes(svp[pass - 1]); var dl = DrawList(); if pass > 0, !shadows { lists.append(dl); continue }
                func seen(_ p: SIMD3<Float>, _ r: Float) -> Bool { for q in pl where q.x * p.x + q.y * p.y + q.z * p.z + q.w < -r { return false }; return true }
                dl.chunks = s.world.chunks.filter { seen($0.center, $0.radius) }; dl.sites = s.world.works.indices.filter { goings.indices.contains($0) && seen(s.world.works[$0].center, s.world.works[$0].radius) }
                let smallest: Float = pass == 0 ? 0 : radii[pass - 1] / 700     // skip what is thinner than a shadow texel
                for (k, all) in s.world.trees.enumerated() where !all.isEmpty {
                    let kind = CityTreeKind(rawValue: k)!, height = kind.height; if height < smallest * 4 || (pass == 3 && kind.isCrop && !kind.isOrchard) || (k == 8 && pass > 0 && battle != nil) { continue }; var by: [[CityTreeInstance]] = [[], [], []]; let small = k >= 7 && !kind.isOrchard
                    for t in all { if t.posScale.w < 0 { continue }; let c = SIMD3(t.posScale.x, t.posScale.y + height * 0.5, t.posScale.z); let d = simd_distance(c, eye) * sharp; if small, d > (k == 8 ? (battle != nil ? 2.3 : 1.6) : k > 8 ? 60 : 7) { continue }; if !seen(c, height * 0.75) { continue }; let l = d < (small ? 0.35 : 1.1) ? 0 : d < (small ? 1.4 : 4.2) ? 1 : 2; by[pass == 0 ? l : min(2, max(l, pass - 1) + (l == 0 && pass == 1 ? 0 : 1))].append(t) }
                    for l in 0..<3 where !by[l].isEmpty { dl.trees.append(Batch(mesh: k, lod: l, first: treeScratch.count, count: by[l].count)); treeScratch += by[l] }
                }
                for k in s.world.props.indices { let first = propScratch.count, tall = CityProp(rawValue: k)!.tall; if tall < smallest * 3, k < CityProp.idolElephant.rawValue { continue }
                    if CityFleet.shared.has(k) {      // cars and aircraft: each as finely as it can be seen
                        let big = CityFleet.shared.size(CityProp(rawValue: k)!), long = max(big.x, big.z) * cityMetre; var by: [[CityPropInstance]] = [[], [], []]
                        for list in [s.world.props[k], moving[k]] { for p in list { let c = SIMD3(p.posScale.x, p.posScale.y + tall * 0.5, p.posScale.z); if !seen(c, long * 0.56) { continue }; let gone = simd_distance(c, eye) * sharp; if long < 0.5, gone > 16 { continue }; let l = CityFleet.grade(long, gone); by[pass == 0 ? l : min(2, max(l + 1, pass - 1))].append(p) } }
                        for l in 0..<3 where !by[l].isEmpty { dl.fleet.append(Batch(mesh: k, lod: l, first: propScratch.count, count: by[l].count)); propScratch += by[l] }; continue }
                    let idol = k >= CityProp.idolElephant.rawValue, far = k >= CityProp.farElephant.rawValue
                    for list in far ? [s.world.props[k - CityIdol.allCases.count]] : [s.world.props[k], moving[k]] { for p in list { let tall = idol ? p.posScale.w : tall, c = SIMD3(p.posScale.x, p.posScale.y + tall * 0.5, p.posScale.z); if !seen(c, max(tall, 0.15)) { continue }; let gone = simd_distance(c, eye) * sharp; if tall < 0.12, gone > (idol ? 180 * tall : 9) { continue }
                        // A figure is drawn finely only where its details can be made out.
                        if idol, (gone > p.posScale.w * 26 || pass > 1) != far { continue }; propScratch.append(p) } }
                    if propScratch.count > first { dl.props.append(Batch(mesh: k, lod: 0, first: first, count: propScratch.count - first)) } }
                lists.append(dl)
            }
            if debug["coarse"] != nil { s.crowd.coarse = true }
            if debug["lineup"] != nil { s.crowd.lineup(at: SIMD2(target.x, target.z), dressed: debug["lineup"] != "1", clip: debug["clip"], only: debug["who"]) }
            if let b = battle, b.sim != nil { if !synchronous { fight(b.sim, min(Float(gone), dt * 16)) }; (draws, items) = b.collect(eye: eye, planes: cam, sharpness: sharp, people: &peopleScratch, items: &itemScratch, sprites: &spriteScratch) }
            else { if !synchronous { live(s.crowd, time) }; draws = s.crowd.collect(time: time, eye: eye, planes: cam, materials: mats, wait: synchronous, sharpness: sharp, keep: synchronous ? follow : nil, focus: follow, into: &peopleScratch, held: &itemScratch); items = s.crowd.items }
        }
        let tb = upload(0, treeScratch), pb = upload(1, propScratch), hb = upload(2, peopleScratch), ib = upload(3, itemScratch), itemMeshes = battle?.itemMeshes ?? CityTool.meshes(device), fb = battle != nil ? upload(4, spriteScratch) : nil

        func geometry(_ e: MTLRenderCommandEncoder, _ dl: DrawList, cascade: Int32, z: Bool) {
            guard let s = scene else { return }; var c = cascade; e.setVertexBytes(&u, length: MemoryLayout<CityUniforms>.stride, index: 1); if z { e.setVertexBytes(&c, length: 4, index: 4) }
            e.setRenderPipelineState(pipes[z ? "sceneZ" : "scene"]!)
            if let v = s.verts { e.setVertexBuffer(v, offset: 0, index: 0); for ch in dl.chunks { e.drawPrimitives(type: .triangle, vertexStart: ch.start, vertexCount: ch.count) } }
            for k in dl.sites { let g = goings[k]; if let v = g.buffer { e.setVertexBuffer(v, offset: 0, index: 0); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: g.count) } }
            if cascade != 0 || distance > 1 { e.setVertexBuffer(s.terrain, offset: 0, index: 0); e.drawIndexedPrimitives(type: .triangle, indexCount: s.world.terrainIndex.count, indexType: .uint32, indexBuffer: s.index, indexBufferOffset: 0) }
            e.setRenderPipelineState(pipes[z ? "propZ" : "prop"]!); e.setVertexBuffer(pb, offset: 0, index: 3)
            for b in dl.props { e.setVertexBuffer(propMesh[b.mesh].0, offset: 0, index: 0); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: propMesh[b.mesh].1, instanceCount: b.count, baseInstance: b.first) }
            if !dl.fleet.isEmpty { e.setRenderPipelineState(pipes[z ? "fleetZ" : "fleet"]!); let looks = CityFleet.shared.looks; e.setVertexBytes(looks, length: looks.count * 16, index: 2)
                for b in dl.fleet { guard let m = CityFleet.shared.mesh(b.mesh, b.lod, device) else { continue }; var place = m.place; e.setVertexBuffer(m.v, offset: 0, index: 0); e.setVertexBytes(m.parts, length: m.parts.count * 16, index: 5); e.setVertexBytes(&place, length: 16, index: 6); e.drawIndexedPrimitives(type: .triangle, indexCount: m.count, indexType: .uint32, indexBuffer: m.i, indexBufferOffset: 0, instanceCount: b.count, baseVertex: 0, baseInstance: b.first) } }
            if cascade < 2 { e.setRenderPipelineState(pipes[z ? "personZ" : "person"]!); e.setVertexBuffer(hb, offset: 0, index: 3)
                for d in draws { let a = d.avatar, l0 = d.lod, l = l0 == 3 ? (cascade == 1 ? 1 : 3) : z ? min(2, l0 + (cascade == 1 ? 1 : 0)) : l0; var nb = UInt32(a.bones); e.setVertexBuffer(a.vertices, offset: 0, index: 0); e.setVertexBuffer(d.palette ?? a.palette, offset: 0, index: 2); e.setVertexBytes(&nb, length: 4, index: 5)
                    if !z { for (i, t) in [a.body, a.bodyN, a.head, a.headN, a.hair].enumerated() { e.setFragmentTexture(t, index: 5 + i) }; e.setFragmentTexture(a.bare, index: 12); e.setFragmentBuffer(hb, offset: 0, index: 3) }
                    if let w = d.wear { if w.hairy, z, cascade != 0 { continue }; if !z { e.setRenderPipelineState(pipes[w.hairy ? "hair" : "person"]!) }; let g = l == 3 ? w.close ?? w : w; e.setVertexBuffer(g.vertices, offset: 0, index: 0); let r = g.lods[l == 3 ? 0 : l]; e.drawIndexedPrimitives(type: .triangle, indexCount: r.count, indexType: .uint32, indexBuffer: g.indices, indexBufferOffset: r.first * 4, instanceCount: d.count, baseVertex: 0, baseInstance: d.first); continue }
                    let c = l == 3 ? a.closeUp(bareArms: d.bareArms, wait: false) : nil
                    if let c { if !z { e.setRenderPipelineState(pipes["person"]!) }; e.setVertexBuffer(c.vertices, offset: 0, index: 0); e.drawIndexedPrimitives(type: .triangle, indexCount: c.parts[1].first + c.parts[1].count, indexType: .uint32, indexBuffer: c.indices, indexBufferOffset: 0, instanceCount: d.count, baseVertex: 0, baseInstance: d.first); e.setVertexBuffer(a.vertices, offset: 0, index: 0) }
                    for part in (c == nil ? 0 : 2)..<3 { let r = a.lods[l == 3 ? 0 : l][part]; if r[1] == 0 { continue }; if !z { e.setRenderPipelineState(pipes[part == 2 ? "hair" : "person"]!) }; e.drawIndexedPrimitives(type: .triangle, indexCount: r[1], indexType: .uint32, indexBuffer: a.indices, indexBufferOffset: r[0] * 4, instanceCount: d.count, baseVertex: 0, baseInstance: d.first) } } }
            if !items.isEmpty { e.setRenderPipelineState(pipes[z ? "itemZ" : "item"]!); e.setVertexBuffer(ib, offset: 0, index: 3)
                for i in items where !(i.small && cascade >= (distance > 1.5 ? 1 : 2)) { let m = itemMeshes[i.mesh]; e.setVertexBuffer(m.0, offset: 0, index: 0); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: m.1, instanceCount: i.count, baseInstance: i.first) } }
            e.setRenderPipelineState(pipes[z ? "treeZ" : "tree"]!); e.setVertexBuffer(tb, offset: 0, index: 3); if z { e.setFragmentTexture(mats.leaves, index: 10); e.setFragmentSamplerState(mats.sampler, index: 0) }
            for b in dl.trees { let m = treeMesh[b.mesh][b.lod]; e.setVertexBuffer(m.0, offset: 0, index: 0); e.drawIndexedPrimitives(type: .triangle, indexCount: m.2, indexType: .uint32, indexBuffer: m.1, indexBufferOffset: 0, instanceCount: b.count, baseVertex: 0, baseInstance: b.first) }
        }
        func pass(_ t: MTLTexture, load: MTLLoadAction = .dontCare) -> MTLRenderPassDescriptor { let p = MTLRenderPassDescriptor(); p.colorAttachments[0].texture = t; p.colorAttachments[0].loadAction = load; p.colorAttachments[0].storeAction = .store; return p }
        func full(_ name: String, _ p: MTLRenderPassDescriptor, _ tex: [MTLTexture], _ extra: SIMD4<Float>? = nil) {
            guard let e = cmd.makeRenderCommandEncoder(descriptor: p) else { return }; e.setRenderPipelineState(pipes[name]!); if var x = extra { e.setFragmentBytes(&x, length: 16, index: 0) } else { e.setFragmentBytes(&u, length: MemoryLayout<CityUniforms>.stride, index: 0) }
            for (i, t) in tex.enumerated() { e.setFragmentTexture(t, index: i) }; e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
        }

        if shadows { for k in 0..<3 {
            let p = MTLRenderPassDescriptor(); p.depthAttachment.texture = shadowMap; p.depthAttachment.slice = k; p.depthAttachment.loadAction = .clear; p.depthAttachment.clearDepth = 1; p.depthAttachment.storeAction = .store
            if let e = cmd.makeRenderCommandEncoder(descriptor: p) { e.setDepthStencilState(depthShadow); e.setDepthClipMode(.clamp); e.setDepthBias(0, slopeScale: 1.2, clamp: 0.01); geometry(e, lists[k + 1], cascade: Int32(k), z: true); e.endEncoding() }
        } }
        if scene != nil {
            let p = MTLRenderPassDescriptor(); p.depthAttachment.texture = half; p.depthAttachment.loadAction = .clear; p.depthAttachment.clearDepth = 0; p.depthAttachment.storeAction = .store
            if let e = cmd.makeRenderCommandEncoder(descriptor: p) { e.setDepthStencilState(depthReversed); geometry(e, lists[0], cascade: -1, z: true); e.endEncoding() }
            full("ao", pass(ao), [half]); full("aoBlur", pass(aoB), [ao, half])
        }
        let mp = MTLRenderPassDescriptor(); mp.colorAttachments[0].texture = msaa; mp.colorAttachments[0].resolveTexture = hdr; mp.colorAttachments[0].loadAction = .clear; mp.colorAttachments[0].storeAction = .multisampleResolve
        mp.depthAttachment.texture = msaaZ; mp.depthAttachment.loadAction = .clear; mp.depthAttachment.clearDepth = 0; mp.depthAttachment.storeAction = .dontCare
        if let e = cmd.makeRenderCommandEncoder(descriptor: mp) {
            e.setFrontFacing(.counterClockwise); e.setFragmentBytes(&u, length: MemoryLayout<CityUniforms>.stride, index: 0)
            if let s = scene {
                e.setDepthStencilState(depthReversed); e.setFragmentBuffer(mats.layers, offset: 0, index: 1); for (i, t) in [mats.albedo, mats.normal, shadowMap!, s.map, aoB].enumerated() { e.setFragmentTexture(t, index: i) }
                e.setFragmentTexture(mats.leaves, index: 10); e.setFragmentSamplerState(mats.sampler, index: 0); e.setFragmentSamplerState(mats.shadowSampler, index: 1); geometry(e, lists[0], cascade: -1, z: false)
            }
            e.setRenderPipelineState(pipes["sky"]!); e.setDepthStencilState(depthSky); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            if let s = scene, battle != nil, !spriteScratch.isEmpty { e.setRenderPipelineState(pipes["sprite"]!); e.setVertexBytes(&u, length: MemoryLayout<CityUniforms>.stride, index: 1); e.setVertexBuffer(fb, offset: 0, index: 3); e.setFragmentTexture(half, index: 11); e.setFragmentTexture(s.map, index: 3); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: spriteScratch.count) }
            e.endEncoding()
        }
        // At speeds where every picture shows a different hour, they are laid over one another as on a long exposure.
        var shown = hdr
        if fast, battle == nil, scene != nil {
            if past[0]?.width != W || past[0]?.height != H { let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: W, height: H, mipmapped: false); d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private; past = [device.makeTexture(descriptor: d), device.makeTexture(descriptor: d)]; hasPast = false }
            if let a = past[0], let b = past[1] { let moving = simd_distance(eye, lastLook.0) + simd_distance(target, lastLook.1) > distance * 0.004; var k = 1 - expf(-dt / (dayless ? 0.30 : 0.09)); if moving { k = max(k, 0.45) }
                full("persist", pass(b), [hdr, a], SIMD4(hasPast ? k : 1, 0, 0, 0)); past = [b, a]; hasPast = true; shown = b }
        } else if !past.isEmpty, past[0] != nil { past = [nil, nil]; hasPast = false }
        lastLook = (eye, target)
        var src = shown; for (i, b) in targets.bloom.enumerated() { full("down", pass(b), [src], SIMD4(i == 0 ? 1 : 0, u.params.y, 0, 0)); src = b }
        for i in stride(from: targets.bloom.count - 1, to: 0, by: -1) { full("up", pass(targets.bloom[i - 1], load: .load), [targets.bloom[i]], .zero) }
        guard let drawable = view.currentDrawable else { cmd.commit(); return }
        if battle != nil, let lens = targets.lens, let soft = targets.soft {      // only what lies well beyond the point looked at goes soft
            let f = simd_distance(eye, target), k = Float(H) * 0.5 * (0.0105 - 0.0050 * citySS(0.3, 2.6, f)) * (debug["lens"].flatMap(Float.init) ?? 1)
            full("lensDown", pass(lens), [hdr, half], SIMD4(f, near, k, 0)); full("lensBlur", pass(soft), [lens], .zero); full("finalLens", pass(drawable.texture), [hdr, targets.bloom[0], soft])
        } else { full("final", pass(drawable.texture), [shown, targets.bloom[0]]) }
        cmd.present(drawable); cmd.commit()
        person = battle == nil ? follow.flatMap { scene?.crowd.about($0, time: time) } : nil; if !synchronous { attend(time); if audible { listen(time, dt, eye, vy) } }; (view as? CityMTKView)?.name(pinned ? nil : person)
    }
    private var moved: [[CityPropInstance]] = []
    /// A battle is fought out blow by blow, in steps no longer than a twentieth of a second, as far as there is time for it in one picture.
    private func fight(_ s: BattleSim, _ span: Float) { var left = span; let t0 = CACurrentMediaTime(); while left > 0.0001, CACurrentMediaTime() - t0 < 0.014 { let d = min(left, 0.05); s.step(d); left -= d } }

    // MARK: Sound

    /// Set for the views people look at; pictures taken off screen are silent.
    var audible = false
    private let cityEar = CitySoundscape(), battleEar = BattleSoundscape()
    /// A quiet lane and a cannonade cannot both be as loud as life: brings the two closer together.
    private func level(_ bed: Float, _ k: Float, _ h: (ears: SoundEngine.Ears, beds: [SoundEngine.Bed], shots: [SoundEngine.Shot], voices: [UInt64: SIMD3<Float>])) -> (ears: SoundEngine.Ears, beds: [SoundEngine.Bed], shots: [SoundEngine.Shot], voices: [UInt64: SIMD3<Float>]) {
        var h = h; for i in h.beds.indices { h.beds[i].gain *= bed }; for i in h.shots.indices { h.shots[i].gain *= k }; return h
    }
    private func heard(_ time: Float, _ dt: Float, _ eye: SIMD3<Float>, _ yaw: Float) -> (ears: SoundEngine.Ears, beds: [SoundEngine.Bed], shots: [SoundEngine.Shot], voices: [UInt64: SIMD3<Float>])? {
        if let b = battle { guard let m = b.sim else { return nil }; return level(0.60, 0.52, battleEar.hear(b, m, snap: snapshot, dt: dt, target: target, eye: eye, yaw: yaw, distance: distance, follow: follow)) }
        guard let s = scene, let n = snapshot, let l = layout else { return nil }; let works = s.world.works.enumerated().map { k, q in q.noise(q.progress(n.growDay), working: s.crowd.crew(onSite: k) > 0) }
        return level(2.3, 1.75, cityEar.hear(.init(world: s.world, crowd: s.crowd, snap: n, biome: l.biome, time: time, dt: dt, target: target, eye: eye, yaw: yaw, distance: distance, follow: follow, moving: moved, works: works)))
    }
    private func listen(_ time: Float, _ dt: Float, _ eye: SIMD3<Float>, _ yaw: Float) {
        let rate = SimClock.shared.rate, v = rate == 0 ? 0 : SoundSettings.volume; guard v > 0, var h = heard(time, dt, eye, yaw) else { SoundEngine.shared.listen(.init(), beds: [], shots: [], volume: 0, dt: dt); battle?.sim?.noises.removeAll(); return }
        // Time stands still: silence. At many times the speed single steps and words would be a rattle: fewer are heard, and in the end only the hum of the place.
        if rate > SimClock.blurred { h.shots = []; h.voices = [:] } else if rate > 2 { let k = Float(3 / rate); h.shots.removeAll { _ in Float.random(in: 0...1) > k } }
        SoundEngine.shared.follow(h.voices); SoundEngine.shared.listen(h.ears, beds: h.beds, shots: h.shots, volume: v, dt: dt)
    }
    /// Dev tool: the real engine, far too quiet to hear: runs, falls silent when nobody listens, and comes back.
    func tryEngine() {
        func run(_ n: Double) { let end = CACurrentMediaTime() + n; var last = CACurrentMediaTime(); while CACurrentMediaTime() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 1 / 60)); let t = CACurrentMediaTime(), dt = Float(t - last); last = t; if let b = battle { b.sim.step(dt) }; if let h = heard(Float(t.truncatingRemainder(dividingBy: 4096)), dt, viewRay.eye, yaw) { SoundEngine.shared.follow(h.voices); SoundEngine.shared.listen(h.ears, beds: h.beds, shots: h.shots, volume: 0.0004, dt: dt) } } }
        run(6); print(SoundEngine.shared.state); RunLoop.main.run(until: Date(timeIntervalSinceNow: 2.6)); print(SoundEngine.shared.state); run(3); print(SoundEngine.shared.state); SoundEngine.shared.listen(.init(), beds: [], shots: [], volume: 0, dt: 0); print(SoundEngine.shared.state)
    }
    var afloat: [String] { scene?.world.afloat ?? [] }
    /// Dev tool: what would be heard from the camera's place, written to a file.
    func record(_ seconds: Double, to path: String) -> String {
        let t0 = debug["time"].flatMap(Float.init) ?? 20, eye = viewRay.eye, rain: Float = [.lightRain: 0.35, .rain: 0.7, .heavyRain: 1, .thunderstorm: 1][snapshot?.condition ?? .clear] ?? 0
        if let n = snapshot { for k in 0..<480 { _ = heard(t0 - 8 + Float(k) / 60, 1 / 60, eye, yaw); if k % 40 == 0 { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.25)) }; _ = n } }      // lets the voices get ready
        return SoundEngine.render(seconds: seconds, to: URL(fileURLWithPath: path)) { [self] t, dt in
            let time = t0 + Float(t); if let b = battle { b.sim.step(dt) } else if let s = scene, let n = snapshot { s.crowd.weather(rain: rain, hour: Float((n.localSeconds / 3600 + t / 3600 * 16).truncatingRemainder(dividingBy: 24)), day: n.growDay + t / 86400 * 16, time: time, dt: dt); moved = movingCars(s, time); movers(s, time, &moved); if let f = follow, let (h, _) = s.crowd.head(f, time: time) { target = h } }
            if Int(t * 60) % 5 == 0 { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.006)) }      // the voices are read on the main thread
            guard let h = heard(time, dt, eye, yaw) else { return (.init(), [], []) }; return (h.ears, h.beds, h.shots)
        }
    }
    /// The person the camera is with: their trade, and what they are doing.
    private(set) var person: (title: String, doing: String)?

    /// Traffic, as instances of the vehicle models.
    private func movingCars(_ s: Scene, _ time: Float) -> [[CityPropInstance]] {
        var out: [[CityPropInstance]] = Array(repeating: [], count: CityProp.allCases.count); let i = s.world.input, l = i.layout; guard snapshot?.carsAllowed ?? false, i.population >= 500 else { return out }
        for (k, c) in l.cars.prefix(max(4, Int(powf(Float(i.population), 0.36)))).enumerated() where l.streets.indices.contains(c.streetIndex) {
            let st = l.streets[c.streetIndex]; if st.surfaceLevel(development: i.development) < 2 || st.length < 0.5 { continue }
            let L = st.length, h = st.width * s.world.roadScale * 0.5, v = 0.13 + 0.07 * c.lane; var t = (time * v + c.phase * 2 * L).truncatingRemainder(dividingBy: st.closed ? L : 2 * L), d: Float = c.dir >= 0 ? 1 : -1; if !st.closed, t >= L { t -= L; d = -d }
            let f = d > 0 ? t / L : 1 - t / L, e = 0.03 / L; func at(_ f: Float) -> SIMD2<Float> { let q = st.sample(st.closed ? f : min(max(f, 0.001), 0.999)); return q.pos + SIMD2(-q.tangent.y, q.tangent.x) * d * h * 0.42 }
            let a = at(f - e * d), b = at(f + e * d), p = (a + b) * 0.5, y = atan2f(b.x - a.x, b.y - a.y), luck = CityFleet.mix(k, Int(truncatingIfNeeded: l.seed & 0xFFFF)), kind = CityFleet.traffic(i.development, wide: st.kind >= 2, luck)
            out[kind.rawValue].append(CityPropInstance(posScale: SIMD4(p.x, s.world.ground.height(p) + 0.0003, p.y, cityMetre), rot: SIMD4(cosf(y), sinf(y), 0, 0), color: SIMD4(CityFleet.paint(kind, luck >> 40), 1)))
        }
        return out
    }
    /// Arrivals and departures: a fresh aircraft comes to every stand with each turn of the timetable.
    private func fly(_ s: Scene, _ time: Float, _ out: inout [[CityPropInstance]]) {
        let i = s.world.input, l = i.layout; guard s.world.airfield > 0, let b = l.airportBlocks.first.map({ l.blocks[$0] }) else { return }
        let a = CityAirfield(W: b.halfW * 80, D: b.halfD * 80), c = cosf(b.yaw), q = sinf(b.yaw), seed = Int(truncatingIfNeeded: l.seed & 0xFFFF)
        for g in 0..<CityAirfield.stands {
            let (n, t) = CityAirfield.turn(g, time), h = CityFleet.mix(seed, g, n), came = t < CityAirfield.down - 31 ? h : CityFleet.mix(seed, g, n + 1)      // what leaves is not what comes back
            let k = CityFleet.airliner(i.development, big: g % 2 == 0, came >> 8); guard let p = a.pose(g, t, CityFleet.shared.size(k).z) else { continue }
            let at = SIMD2(p.at.x * c + p.at.y * q, -p.at.x * q + p.at.y * c) * cityMetre, yaw = b.yaw + p.yaw, paint = CityFleet.liveries[Int((came >> 32) % UInt64(CityFleet.liveries.count))]
            out[k.rawValue].append(CityPropInstance(posScale: SIMD4(b.x + at.x, s.world.airfield + p.up * cityMetre, b.z + at.y, cityMetre), rot: SIMD4(cosf(yaw), sinf(yaw), sinf(p.pitch), !p.gear ? 2 : p.running ? 1 : 0), color: SIMD4(paint, 1)))
        }
    }
    /// Boats, trains and aircraft: the simulation's positions, drawn with the vehicle models.
    private func movers(_ s: Scene, _ time: Float, _ out: inout [[CityPropInstance]]) {
        let i = s.world.input, l = i.layout; guard let n = snapshot, l.waterKind > 0 || i.development >= 8.7 else { return }
        func add(_ k: CityProp, _ p: SIMD3<Float>, _ yaw: Float, _ pitch: Float, _ scale: Float, _ c: SIMD3<Float>) { out[k.rawValue].append(CityPropInstance(posScale: SIMD4(p, scale * cityMetre), rot: SIMD4(cosf(yaw), sinf(yaw), sinf(pitch), 0), color: SIMD4(c, 1))) }
        var list: [CityMover] = []; let hulls = [rgb(0.03, 0.10, 0.24), rgb(0.34, 0.035, 0.03), rgb(0.03, 0.20, 0.17), rgb(0.55, 0.56, 0.54), rgb(0.02, 0.02, 0.025)]
        _ = CitySceneBuilder.buildAgents(layout: l, development: i.development, foundingEra: l.foundingEra, population: i.population, crime: n.crime, orderliness: n.orderliness, carsAllowed: n.carsAllowed, time: time, trade: i.trade) { list.append($0) }
        if let q = s.world.harbour { let lv = q.shore.level
            for b in q.boats { let (p, yaw) = q.place(b, time), heavy: Float = [.boxShip, .liner, .steamer].contains(b.kind) ? 0.12 : 1; add(b.kind, SIMD3(p.x, lv + 0.0012 * heavy * sinf(time * 0.9 + b.phase), p.y), yaw, 0.018 * heavy * sinf(time * 1.1 + b.phase * 1.9), b.scale, b.color) } }
        for m in list {
            switch m {
            case .boat: break      // the harbour keeps its own fleet
            case let .train(base, _, modern, livery):
                guard let r = s.world.railway else { break }; let s0 = r.along(SIMD2(base.x, base.z)), yaw = atan2f(r.dir.x, r.dir.y)
                func car(_ k: CityProp, _ back: Float, _ half: Float, reversed: Bool = false) {
                    let c = s0 - back * cityMetre, h = half * cityMetre; if abs(c) > r.half - 0.3 { return }
                    let ya = r.height(c + h), yb = r.height(c - h), p = asinf(max(-0.3, min(0.3, (ya - yb) / (2 * h)))), q = r.origin + r.dir * c
                    add(k, SIMD3(q.x, (ya + yb) * 0.5, q.y), reversed ? yaw + .pi : yaw, reversed ? -p : p, 1, livery * livery * 1.2)
                }
                if modern { for k in 0..<5 { car(k == 0 || k == 4 ? .railExpress : .railCoach, Float(k) * CityPropBuilder.railLength, 5.4, reversed: k == 4) } }
                else { car(.railSteam, 0, 4); for k in 0..<4 { car(.railWagon, 14.9 + Float(k) * 11.7, 3.4) } }
            case .plane: break      // `fly` keeps the airfield's own timetable
            }
        }
        fly(s, time, &out)
        if debug["models"] != nil { var x: Float = -0.4 * (1 + (Float(debug["models"]!) ?? 5)); for k in CityProp.trawler.rawValue...CityProp.railWagon.rawValue { let c = CityProp(rawValue: k)!; x += 0.4; add(c, target + SIMD3(x, 0, 0), 0.5, 0, 1, hulls[k % 5]) } }
        if let v = debug["view"], v == "airport", s.world.airfield > 0, let b = l.airportBlocks.first.map({ l.blocks[$0] }) {      // gate=N looks at a stand, ax= az= at a place on the field (metres)
            let a = CityAirfield(W: b.halfW * 80, D: b.halfD * 80), g = debug["gate"].flatMap(Int.init), x = (debug["ax"].flatMap(Float.init) ?? (g != nil ? a.noseX - 25 : 0)) * cityMetre, z = (debug["az"].flatMap(Float.init) ?? g.map(a.gate) ?? 0) * cityMetre
            target = SIMD3(b.x + x * cosf(b.yaw) + z * sinf(b.yaw), s.world.airfield + 4 * cityMetre, b.z - x * sinf(b.yaw) + z * cosf(b.yaw)); goalTarget = target; yaw = b.yaw + (Float(debug["turn"] ?? "") ?? -2.2) }
        if let names = debug["fleet"]?.split(separator: ":") { for (i, n) in names.enumerated() { if let c = CityProp.allCases.first(where: { "\($0)" == n }) { add(c, SIMD3(target.x + (Float(i) - Float(names.count - 1) / 2) * distance * (debug["gap"].flatMap(Float.init) ?? 0.45), s.world.airfield > 0 && debug["view"] == "airport" ? s.world.airfield : l.shore?.level ?? 0, target.z), Float(debug["spin"] ?? debug["turn"] ?? "") ?? 1.0, 0, 1, CityFleet.has(c) ? CityFleet.paint(c, UInt64(i * 7 + 3)) : hulls[i % 5]) } } }
        if let v = debug["dock"].flatMap({ Int($0) }), let q = s.world.harbour, !q.pieces.isEmpty { let c = q.pieces[min(v, q.pieces.count - 1)].at; target = SIMD3(c.x, 0.02, c.y); goalTarget = target }      // dock=N: look at the Nth landing
        if let v = debug["view"], v == "station", let r = s.world.railway { target = SIMD3(r.origin.x, r.height(0) + 0.05, r.origin.y); goalTarget = target }
        if let t = debug["track"]?.split(separator: ":"), let k = CityProp.allCases.first(where: { "\($0)" == t[0] }), let p = out[k.rawValue].dropFirst(t.count > 1 ? Int(t[1]) ?? 0 : 0).first { target = SIMD3(p.posScale.x, p.posScale.y + 0.05, p.posScale.z); goalTarget = target }
    }
}

// MARK: - MTKView with orbit / zoom input

final class CityMTKView: MTKView {
    var renderer: CitySceneRenderer?
    private var lastPoint = NSPoint.zero

    private var plate: NSTextField?, shown = ""
    /// Shows who the camera is following, in the corner of the view.
    func name(_ p: (title: String, doing: String)?) {
        let text = p.map { $0.title + "\n" + $0.doing } ?? ""; if text == shown { return }; shown = text
        guard let p else { plate?.isHidden = true; return }
        let t: NSTextField = plate ?? { let f = NSTextField(labelWithString: ""); f.wantsLayer = true; f.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.50).cgColor; f.layer?.cornerRadius = 7; f.maximumNumberOfLines = 2; f.alignment = .center; addSubview(f); plate = f; return f }()
        func font(_ s: CGFloat, _ w: NSFont.Weight) -> NSFont { let f = NSFont.systemFont(ofSize: s, weight: w); return f.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: s) } ?? f }
        let c = NSMutableParagraphStyle(); c.alignment = .center; c.paragraphSpacingBefore = 1; let s = NSMutableAttributedString(string: p.title, attributes: [.font: font(13, .bold), .foregroundColor: NSColor.white, .paragraphStyle: c]); s.append(NSAttributedString(string: "\n" + p.doing.prefix(1).uppercased() + p.doing.dropFirst(), attributes: [.font: font(11, .medium), .foregroundColor: NSColor.white.withAlphaComponent(0.78), .paragraphStyle: c]))
        t.attributedStringValue = s; let z = t.intrinsicContentSize; t.frame = NSRect(x: 12, y: bounds.height - z.height - 18, width: z.width + 22, height: z.height + 8); t.autoresizingMask = [.minYMargin]; t.isHidden = false
    }

    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // Cap the city framebuffer to keep the frame light on the GPU.
    private let maxDrawablePixels: CGFloat = 2_800_000

    override func layout() {
        super.layout()
        autoResizeDrawable = false
        resizeDrawableIfNeeded()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        resizeDrawableIfNeeded()
    }

    private func resizeDrawableIfNeeded() {
        autoResizeDrawable = false
        let w = max(bounds.width, 1), h = max(bounds.height, 1)
        let scale = window?.backingScaleFactor ?? 2
        let s = min(scale, sqrt(maxDrawablePixels / (w * h)))
        let target = CGSize(width: max(1, (w * s).rounded()), height: max(1, (h * s).rounded()))
        if drawableSize != target {
            drawableSize = target
        }
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    // The arrow keys move the camera, wherever in the window the last click was, except while something is being typed.
    var steers = false
    private var held: Set<UInt16> = [], monitor: Any?
    private static let arrows: [UInt16: SIMD2<Float>] = [123: SIMD2(-1, 0), 124: SIMD2(1, 0), 125: SIMD2(0, -1), 126: SIMD2(0, 1)]
    private func steer() { renderer?.keys = held.reduce(SIMD2<Float>.zero) { $0 + (Self.arrows[$1] ?? .zero) } }
    /// True when the key was meant for the camera.
    func steer(_ e: NSEvent) -> Bool {
        guard Self.arrows[e.keyCode] != nil else { return false }; if e.type == .keyUp { let was = held.remove(e.keyCode) != nil; steer(); return was }
        guard let w = window, e.window === w, e.modifierFlags.intersection([.command, .control, .option]).isEmpty, (w.firstResponder as? NSTextView)?.string.isEmpty ?? true else { return false }
        held.insert(e.keyCode); steer(); return true
    }
    private func listen() {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }; held = []; steer(); guard steers, window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] e in self?.steer(e) == true ? nil : e }
    }
    @objc private func resigned(_ note: Notification) { held = []; steer() }
    deinit { if let m = monitor { NSEvent.removeMonitor(m) } }

    private var pressed = NSPoint.zero, dragged = false
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        lastPoint = convert(event.locationInWindow, from: nil); pressed = lastPoint; dragged = false
        if event.clickCount == 2 { renderer?.resetCamera() }
    }

    override func mouseUp(with event: NSEvent) { if !dragged, event.clickCount == 1 { renderer?.click(at: ndc(event), viewHeight: Float(bounds.height)) } }

    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if !dragged, hypot(p.x - pressed.x, p.y - pressed.y) < 4 { return }; dragged = true      // a hand that shakes a little still clicks
        let dx = Float(p.x - lastPoint.x)
        let dy = Float(p.y - lastPoint.y)
        lastPoint = p
        renderer?.pan(dx: dx, dy: dy, viewHeight: Float(bounds.height))
    }

    override func rightMouseDown(with event: NSEvent) {
        lastPoint = convert(event.locationInWindow, from: nil)
    }

    override func rightMouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let dx = Float(p.x - lastPoint.x)
        let dy = Float(p.y - lastPoint.y)
        lastPoint = p
        renderer?.orbit(dx: dx, dy: dy)
    }

    override func scrollWheel(with event: NSEvent) {
        let raw = Float(event.scrollingDeltaY)
        if raw == 0 { return }
        let scale: Float = event.hasPreciseScrollingDeltas ? 0.0045 : 0.045
        renderer?.zoom(by: expf(-raw * scale), at: ndc(event))
    }

    private func ndc(_ event: NSEvent) -> SIMD2<Float> {
        let p = convert(event.locationInWindow, from: nil)
        return SIMD2(Float(p.x / max(bounds.width, 1)) * 2 - 1, Float(p.y / max(bounds.height, 1)) * 2 - 1)
    }

    override func magnify(with event: NSEvent) {
        renderer?.zoom(by: 1.0 / max(0.4, 1.0 + Float(event.magnification)), at: ndc(event))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updatePauseState(); listen()
        if let w = window {
            NotificationCenter.default.addObserver(self, selector: #selector(occlusionChanged(_:)), name: NSWindow.didChangeOcclusionStateNotification, object: w)
            NotificationCenter.default.addObserver(self, selector: #selector(resigned(_:)), name: NSWindow.didResignKeyNotification, object: w)
        }
    }

    @objc private func occlusionChanged(_ note: Notification) {
        updatePauseState()
    }

    private func updatePauseState() {
        guard let w = window else {
            isPaused = true
            return
        }
        isPaused = !w.occlusionState.contains(.visible) || w.isMiniaturized
    }
}

// MARK: - SwiftUI bridge

/// What the last built city has to live in, for the city window.
final class CityHomes: ObservableObject {
    static let shared = CityHomes()
    @Published private(set) var seed: UInt64 = 0
    private(set) var homes = 0, beds = 0
    func set(_ s: UInt64, _ h: Int, _ b: Int) { if s == seed, h == homes, b == beds { return }; homes = h; beds = b; seed = s }
}
/// "35 huts for 350 people": how the people of this place are housed.
struct CitySettlementLine: View {
    let layout: CityMapLayout, snapshot: CityMapSnapshot, color: Color
    @ObservedObject private var built = CityHomes.shared
    static func text(_ l: CityMapLayout, _ s: CityMapSnapshot, homes: Int, beds: Int) -> String {
        let one = homes == 1, word = s.era == 0 ? (one ? "hut" : "huts") : l.settlementClass == .city ? (one ? "building to live in" : "buildings to live in") : one ? "house" : "houses", pop = Int(s.population.rounded())
        let fields = l.farms.count == 1 ? "" : "s", room = beds + max(5, pop / 25) >= pop ? "for \(formatCompactNumber(s.population)) people" : "with room for \(formatCompactNumber(Double(beds))) of \(formatCompactNumber(s.population)) people"
        return "Settlement: \(l.settlementClass.title) · \(homes) \(word) \(room) · \(l.farms.count) farm plot\(fields) · \(l.fieldNote)"
    }
    var body: some View {
        Text(built.seed == layout.seed ? Self.text(layout, snapshot, homes: built.homes, beds: built.beds) : "Settlement: \(layout.settlementClass.title) · \(layout.fieldNote)")
            .font(.system(size: 9.0, weight: .bold, design: .rounded)).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.65)
    }
}

struct CitySceneView: NSViewRepresentable {
    final class Camera: ObservableObject {
        fileprivate weak var renderer: CitySceneRenderer?
        func followLeader(_ id: UUID) { renderer?.followLeader(id) }
    }

    var layout: CityMapLayout
    var snapshot: CityMapSnapshot
    let camera: Camera

    func makeNSView(context: Context) -> CityMTKView {
        let view = CityMTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.steers = true; view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColorMake(0.02, 0.04, 0.09, 1)
        view.preferredFramesPerSecond = 60
        view.framebufferOnly = true
        view.autoResizeDrawable = true
        view.wantsLayer = true
        view.layer?.cornerRadius = 12
        view.layer?.masksToBounds = true
        if let dev = view.device {
            let r = CitySceneRenderer(device: dev, view: view)
            r.audible = true; r.update(layout: layout, snapshot: snapshot)
            camera.renderer = r
            view.renderer = r
            view.delegate = r
        }
        return view
    }

    func updateNSView(_ nsView: CityMTKView, context: Context) {
        nsView.renderer?.update(layout: layout, snapshot: snapshot)
    }
}

// MARK: - Draggable header strip so the popup window can be moved anywhere

struct WindowDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ nsView: DragView, context: Context) {}

    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }
    }
}
