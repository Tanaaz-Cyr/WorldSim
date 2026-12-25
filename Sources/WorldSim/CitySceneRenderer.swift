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

/// Lighting derived from the city's latitude, local solar time, season and weather.
private struct CityLighting {
    var sunDir = SIMD3<Float>(0, 1, 0)
    var sunStrength: Float = 1
    var sunColor = SIMD3<Float>(1, 0.96, 0.88)
    var ambient = SIMD3<Float>(0.45, 0.50, 0.58)
    var groundAmb = SIMD3<Float>(0.25, 0.22, 0.18)
    var skyTop = SIMD3<Float>(0.16, 0.34, 0.66)
    var skyHorizon = SIMD3<Float>(0.62, 0.74, 0.86)
    var fogColor = SIMD3<Float>(0.62, 0.74, 0.86)
    var lampOn: Float = 0
    var cloud: Float = 0
    var wet: Float = 0
    var snow: Float = 0
    var stars: Float = 0
    var sunVisible: Float = 0
    var fogStart: Float = 10
    var fogEnd: Float = 40

    static func compute(snap: CityMapSnapshot, viewSpan: Float, biome: Biome = .grassland) -> CityLighting {
        var L = CityLighting()

        // ---- Sun position: latitude + local solar time + season declination ----
        let latR = Float(snap.latitude) * Float.pi / 180
        let doy = Float(((snap.localDay - 1) % 365 + 365) % 365)
        let decl = Float(23.44) * Float.pi / 180 * sinf(2 * Float.pi * (doy - 80) / 365)
        let ha = Float(snap.localSeconds / 86400.0 - 0.5) * 2 * Float.pi
        let sinElev = sinf(latR) * sinf(decl) + cosf(latR) * cosf(decl) * cosf(ha)
        let sunE = -cosf(decl) * sinf(ha)                          // east component (+X)
        let sunN = cosf(latR) * sinf(decl) - sinf(latR) * cosf(decl) * cosf(ha)   // north component (-Z)
        let dirRaw = SIMD3<Float>(sunE, sinElev, -sunN)
        let dl = max(simd_length(dirRaw), 0.0001)
        L.sunDir = dirRaw / dl

        // ---- Weather ----
        let cloud = clampf(Float(snap.cloudPct) / 100, 0, 1)
        L.cloud = cloud
        var wet: Float = 0
        switch snap.condition {
        case .lightRain: wet = 0.35
        case .rain: wet = 0.70
        case .heavyRain, .thunderstorm, .cyclone: wet = 1.0
        case .snow, .blizzard: wet = 0.50
        default: wet = 0
        }
        L.wet = wet
        let stormy: Float = (snap.condition == .thunderstorm || snap.condition == .cyclone) ? 1 : 0
        var snowy: Float = (snap.condition == .snow || snap.condition == .blizzard) ? 1.0 : (snap.temperatureC < 0.5 && cloud > 0.72 ? 0.4 : 0)
        // Permanent snow and ice of the biome itself (ice sheets, tundra and high alpine ground).
        let biomeSnow: Float
        switch biome {
        case .iceCap, .seaIce: biomeSnow = 1.0
        case .tundra: biomeSnow = 0.55
        case .alpine: biomeSnow = 0.30
        default: biomeSnow = 0
        }
        snowy = max(snowy, biomeSnow)
        L.snow = snowy

        // ---- Sunlight (the single direct light source) ----
        let day = citySS(-0.10, 0.16, sinElev)
        let sunVis = citySS(-0.02, 0.10, sinElev)
        let cloudAtten = clampf(1.0 - 0.80 * powf(cloud, 1.25) - 0.10 * wet, 0.04, 1.0)
        let strength = sunVis * cloudAtten * (1.0 - 0.25 * stormy)
        L.sunStrength = strength

        let warm = clampf(sinElev / 0.38, 0, 1)
        let sunLow = SIMD3<Float>(1.08, 0.48, 0.20)
        let sunHigh = SIMD3<Float>(1.06, 1.00, 0.90)
        var sunCol = sunLow + (sunHigh - sunLow) * warm
        sunCol = sunCol + (SIMD3<Float>(0.80, 0.85, 0.92) - sunCol) * (cloud * 0.72)
        L.sunColor = sunCol

        // ---- Sky ambient and ground bounce ----
        let nightAmb = SIMD3<Float>(0.090, 0.110, 0.180)
        let dayAmb = SIMD3<Float>(0.55, 0.63, 0.78)
        var amb = nightAmb + (dayAmb - nightAmb) * day
        let twilight = clampf(1.0 - abs(sinElev - 0.02) / 0.26, 0, 1)
        amb += SIMD3<Float>(0.40, 0.20, 0.08) * (twilight * 0.5)
        let greyAmb = SIMD3<Float>(0.30, 0.33, 0.38) * (0.22 + 0.78 * day)
        amb = amb + (greyAmb - amb) * (cloud * 0.72)
        amb *= (1.0 - 0.15 * wet * day)
        L.ambient = amb

        let nightGround = SIMD3<Float>(0.038, 0.044, 0.060)
        let dayGround = SIMD3<Float>(0.30, 0.26, 0.20)
        var gnd = nightGround + (dayGround - nightGround) * day
        let greyGnd = SIMD3<Float>(0.22, 0.23, 0.25) * (0.20 + 0.80 * day)
        gnd = gnd + (greyGnd - gnd) * (cloud * 0.70)
        L.groundAmb = gnd

        // ---- Sky gradient ----
        let nightTop = SIMD3<Float>(0.018, 0.030, 0.080)
        let nightHor = SIMD3<Float>(0.060, 0.090, 0.160)
        let dayTop = SIMD3<Float>(0.16, 0.34, 0.66)
        let dayHor = SIMD3<Float>(0.62, 0.74, 0.86)
        var top = nightTop + (dayTop - nightTop) * day
        var hor = nightHor + (dayHor - nightHor) * day
        hor += SIMD3<Float>(0.55, 0.28, 0.10) * (twilight * 0.85)
        top += SIMD3<Float>(0.16, 0.10, 0.18) * (twilight * 0.5)
        let greyTop = SIMD3<Float>(0.30, 0.34, 0.40) * (0.20 + 0.80 * day)
        let greyHor = SIMD3<Float>(0.46, 0.50, 0.55) * (0.22 + 0.78 * day)
        top = top + (greyTop - top) * (cloud * 0.82)
        hor = hor + (greyHor - hor) * (cloud * 0.82)
        if stormy > 0 {
            top *= 0.70
            hor *= 0.78
        }
        L.skyTop = top
        L.skyHorizon = hor
        L.fogColor = hor

        // ---- Electric lighting / fires come on when the sun is weak ----
        L.lampOn = clampf(1.0 - citySS(0.02, 0.18, sinElev) * (1.0 - 0.45 * cloud), 0, 1)
        L.stars = clampf((1.0 - day) * (1.0 - 0.88 * cloud) * (1.0 - 0.5 * wet), 0, 1)
        L.sunVisible = citySS(-0.08, 0.04, sinElev) * (1.0 - 0.86 * cloud) * (1.0 - 0.45 * wet)

        // ---- Distance haze thickens in rain, snow and heavy cloud ----
        let murk = max(wet, cloud * 0.55)
        L.fogStart = viewSpan * (1.05 - 0.35 * murk)
        L.fogEnd = max(L.fogStart + viewSpan * 0.9, viewSpan * (3.6 - 1.6 * murk))
        return L
    }
}

// MARK: - Metal renderer for the 3D city window

final class CitySceneRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let queue: MTLCommandQueue

    private var scenePipeline: MTLRenderPipelineState!
    private var skyPipeline: MTLRenderPipelineState!
    private var shadowPipeline: MTLRenderPipelineState!
    private var depthWrite: MTLDepthStencilState!
    private var depthNone: MTLDepthStencilState!
    private var shadowTexture: MTLTexture!
    private var shadowSampler: MTLSamplerState!
    private let shadowSize = 1024

    private(set) var layout: CityMapLayout?
    private(set) var snapshot: CityMapSnapshot?

    private var staticBuffer: MTLBuffer?
    private var staticCount = 0
    private var agentRing = AgentRing()

    private var blockBuckets: [UInt8] = []
    private var oldBuckets: [UInt8] = []
    private var changeTimes: [Double] = []
    private var lastRoadSig = 0
    private var lastWaterBucket = -1
    private var lastLayoutKey: UInt64 = 0
    private var forceStatic = true
    private var startTime: CFTimeInterval
    private var lastTime: CFTimeInterval

    // Orbit camera.
    private var yaw: Float = 0.62
    private var pitch: Float = 0.72
    private var distance: Float = 12
    private var target = SIMD3<Float>(0, 0.05, 0)
    private var minDistance: Float = 4
    private var maxDistance: Float = 40
    private var viewSpan: Float = 14

    override init() { fatalError("Use init(device:view:)") }

    init(device: MTLDevice, view: MTKView) {
        self.device = device
        guard let q = device.makeCommandQueue() else { fatalError("WorldSim: unable to create a Metal command queue") }
        self.queue = q
        startTime = CACurrentMediaTime()
        lastTime = CACurrentMediaTime()
        super.init()
        buildPipelines(view: view)
        buildShadowResources()
    }

    private func buildPipelines(view: MTKView) {
        let library: MTLLibrary
        do {
            let opts = MTLCompileOptions()
            library = try device.makeLibrary(source: CitySceneShaderSource.metal, options: opts)
        } catch {
            fatalError("WorldSim: city shader compilation failed:\n\(error)")
        }
        func makePipeline(vertex: String, fragment: String?, label: String, depthOnly: Bool) -> MTLRenderPipelineState {
            let desc = MTLRenderPipelineDescriptor()
            desc.label = label
            desc.vertexFunction = library.makeFunction(name: vertex)
            if let f = fragment { desc.fragmentFunction = library.makeFunction(name: f) }
            desc.rasterSampleCount = view.sampleCount
            if depthOnly {
                desc.colorAttachments[0].pixelFormat = .invalid
            } else {
                desc.colorAttachments[0].pixelFormat = view.colorPixelFormat
            }
            desc.depthAttachmentPixelFormat = view.depthStencilPixelFormat
            do {
                return try device.makeRenderPipelineState(descriptor: desc)
            } catch {
                fatalError("WorldSim: failed to create city pipeline \(label): \(error)")
            }
        }
        scenePipeline = makePipeline(vertex: "citySceneVertex", fragment: "citySceneFragment", label: "CityScene", depthOnly: false)
        skyPipeline = makePipeline(vertex: "citySkyVertex", fragment: "citySkyFragment", label: "CitySky", depthOnly: false)
        shadowPipeline = makePipeline(vertex: "cityShadowVertex", fragment: nil, label: "CityShadow", depthOnly: true)

        let dw = MTLDepthStencilDescriptor()
        dw.depthCompareFunction = .less
        dw.isDepthWriteEnabled = true
        depthWrite = device.makeDepthStencilState(descriptor: dw)!
        let dn = MTLDepthStencilDescriptor()
        dn.depthCompareFunction = .always
        dn.isDepthWriteEnabled = false
        depthNone = device.makeDepthStencilState(descriptor: dn)!
    }

    private func buildShadowResources() {
        let td = MTLTextureDescriptor()
        td.textureType = .type2D
        td.pixelFormat = .depth32Float
        td.width = shadowSize
        td.height = shadowSize
        td.usage = [.renderTarget, .shaderRead]
        shadowTexture = device.makeTexture(descriptor: td)

        let sd = MTLSamplerDescriptor()
        sd.minFilter = .linear
        sd.magFilter = .linear
        sd.sAddressMode = .clampToEdge
        sd.tAddressMode = .clampToEdge
        sd.compareFunction = .lessEqual
        shadowSampler = device.makeSamplerState(descriptor: sd)
    }

    private func layoutKey(_ l: CityMapLayout) -> UInt64 {
        var h = l.seed &* 0x9E37_79B9_7F4A_7C15
        h ^= UInt64(l.sizeClass & 0xF) << 1
        h ^= UInt64(l.foundingEra & 0xF) << 5
        h ^= UInt64(l.waterKind & 0x3) << 9
        h ^= UInt64(l.waterSide & 0x3) << 11
        return h
    }

    /// Called from SwiftUI whenever the city's live state refreshes.
    func update(layout newLayout: CityMapLayout, snapshot newSnap: CityMapSnapshot) {
        let key = layoutKey(newLayout)
        if layout == nil || key != lastLayoutKey {
            layout = newLayout
            lastLayoutKey = key
            blockBuckets.removeAll()
            oldBuckets.removeAll()
            changeTimes.removeAll()
            staticBuffer = nil
            staticCount = 0
            forceStatic = true
            lastRoadSig = 0
            lastWaterBucket = -1
            resetForLayout(newLayout)
        } else {
            layout = newLayout
        }
        snapshot = newSnap
    }

    private func resetForLayout(_ l: CityMapLayout) {
        viewSpan = l.radius * 2.0
        minDistance = max(0.32, l.radius * 0.06)
        maxDistance = l.radius * 5.6
        distance = l.radius * 2.55
        pitch = 0.72
        yaw = 0.62
        target = SIMD3<Float>(0, 0.05, 0)
        if l.waterKind > 0 {
            // Start with the fishing waterfront facing the camera.
            switch l.waterSide {
            case 0: yaw = 0
            case 1: yaw = Float.pi * 0.5
            case 2: yaw = Float.pi
            default: yaw = -Float.pi * 0.5
            }
            let out: SIMD3<Float>
            switch l.waterSide {
            case 0: out = SIMD3<Float>(0, 0, 1)
            case 1: out = SIMD3<Float>(1, 0, 0)
            case 2: out = SIMD3<Float>(0, 0, -1)
            default: out = SIMD3<Float>(-1, 0, 0)
            }
            target = SIMD3<Float>(out.x * l.radius * 0.08, 0.05, out.z * l.radius * 0.08)
        }
    }

    func resetCamera() {
        guard let l = layout else { return }
        resetForLayout(l)
    }

    func orbit(dx: Float, dy: Float) {
        yaw -= dx * 0.0052
        pitch = min(max(pitch + dy * 0.0045, 0.14), 1.42)
    }

    func zoom(by factor: Float) {
        distance = min(max(distance * factor, minDistance), maxDistance)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        var dt = Float(now - lastTime)
        if dt < 0 { dt = 0 }
        if dt > 0.1 { dt = 0.1 }
        lastTime = now
        let time = Float(now - startTime)

        guard let layout = layout, let snap = snapshot else {
            drawSkyOnly(view)
            return
        }

        // Per-block style buckets, staggered around era changes.
        let blocks = layout.blocks
        if blockBuckets.count != blocks.count {
            blockBuckets = blocks.map { UInt8(CitySceneBuilder.bucket(for: CityMapLayout.styleEra(for: $0, development: snap.development, foundingEra: layout.foundingEra))) }
            oldBuckets = blockBuckets
            changeTimes = [Double](repeating: 0, count: blocks.count)
            forceStatic = true
        } else {
            var changed = false
            for i in 0..<blocks.count {
                let nb = UInt8(CitySceneBuilder.bucket(for: CityMapLayout.styleEra(for: blocks[i], development: snap.development, foundingEra: layout.foundingEra)))
                if nb != blockBuckets[i] {
                    oldBuckets[i] = blockBuckets[i]
                    blockBuckets[i] = nb
                    changeTimes[i] = now
                    changed = true
                }
            }
            if changed { forceStatic = true }
        }
        // Street surfaces (mud / cobbles / asphalt) and street lamps.
        let lampFlag = snap.development >= 9.6 ? 137 : 0
        var roadSig = 17
        for s in layout.streets {
            roadSig = roadSig &* 31 &+ s.surfaceLevel(development: snap.development)
        }
        roadSig = roadSig &* 31 &+ lampFlag
        let wb = CitySceneBuilder.bucket(for: Int(floor(snap.development)))
        var transitioning = false
        for t in changeTimes where t > 0 {
            if now - t < CitySceneBuilder.transitionDur { transitioning = true; break }
        }
        if roadSig != lastRoadSig || wb != lastWaterBucket {
            lastRoadSig = roadSig
            lastWaterBucket = wb
            forceStatic = true
        }
        if forceStatic || transitioning || staticBuffer == nil {
            let verts = CitySceneBuilder.buildStatic(layout: layout, development: snap.development, buckets: blockBuckets, oldBuckets: oldBuckets, changeTimes: changeTimes, now: now)
            staticCount = verts.count
            if verts.isEmpty {
                staticBuffer = nil
            } else {
                staticBuffer = device.makeBuffer(bytes: verts, length: verts.count * MemoryLayout<CitySceneVertex>.stride, options: .storageModeShared)
            }
            forceStatic = transitioning
        }

        // Moving people, cars, boats, trains and aircraft.
        let agents = CitySceneBuilder.buildAgents(layout: layout, development: snap.development, foundingEra: layout.foundingEra,
                                                  population: snap.population, crime: snap.crime, orderliness: snap.orderliness,
                                                  carsAllowed: snap.carsAllowed, time: time)
        let agentBuffer = agentRing.upload(agents, device: device)

        // ---- Lighting from sun position, time of day and weather ----
        let light = CityLighting.compute(snap: snap, viewSpan: viewSpan, biome: layout.biome)
        let size = view.bounds.size
        let aspect = Float(max(size.width, 1) / max(size.height, 1))
        let cp = cosf(pitch)
        let eye = target + SIMD3<Float>(distance * cp * sinf(yaw), distance * sinf(pitch), distance * cp * cosf(yaw))
        let viewM = OrbitCamera.lookAt(eye: eye, target: target, up: SIMD3<Float>(0, 1, 0))
        let proj = OrbitCamera.perspective(fovY: 48.0 * Float.pi / 180.0, aspect: aspect, near: 0.05, far: 700.0)

        // Shadow map matrix: orthographic sun view over the whole city.
        let cx = (layout.minX + layout.maxX) * 0.5, cz = (layout.minZ + layout.maxZ) * 0.5
        let halfExtent = max(layout.maxX - layout.minX, layout.maxZ - layout.minZ) * 0.55 + 1.6
        let sceneCenter = SIMD3<Float>(cx, 0.15, cz)
        let shadowsOn = light.sunStrength > 0.02
        var shadowVP = matrix_identity_float4x4
        if shadowsOn {
            let sDir = simd_normalize(SIMD3<Float>(light.sunDir.x, max(light.sunDir.y, 0.16), light.sunDir.z))
            let lightDist = halfExtent * 1.7 + 6.0
            let lightEye = sceneCenter + sDir * lightDist
            let up: SIMD3<Float> = abs(sDir.y) > 0.97 ? SIMD3<Float>(0, 0, 1) : SIMD3<Float>(0, 1, 0)
            let lv = OrbitCamera.lookAt(eye: lightEye, target: sceneCenter, up: up)
            let lo = cityOrtho(left: -halfExtent, right: halfExtent, bottom: -halfExtent, top: halfExtent, near: 0.2, far: lightDist * 2 + halfExtent * 2)
            shadowVP = lo * lv
        }

        // Water orientation & parameters for the water shader.
        let wbNow = wb
        let waterStartD = CitySceneBuilder.waterStart(layout, bucket: wbNow)
        var wOut = SIMD2<Float>(0, 1), wAlong = SIMD2<Float>(1, 0)
        switch layout.waterSide {
        case 0: wOut = SIMD2<Float>(0, 1); wAlong = SIMD2<Float>(1, 0)
        case 1: wOut = SIMD2<Float>(1, 0); wAlong = SIMD2<Float>(0, 1)
        case 2: wOut = SIMD2<Float>(0, -1); wAlong = SIMD2<Float>(1, 0)
        default: wOut = SIMD2<Float>(-1, 0); wAlong = SIMD2<Float>(0, 1)
        }
        let waterMode: Float = layout.waterKind > 0 ? Float(layout.waterKind) : 0
        let waterHalfW: Float = layout.waterKind == 1 ? layout.riverWidth * 0.5 : 1.6
        let waterFrozen: Float = (layout.biome == .iceCap || layout.biome == .seaIce) ? 1 : 0

        // Distance haze: the city stays clear, while the countryside melts into the
        // horizon colour (which matches the sky at the horizon) well before the far plane.
        let murk = max(light.wet, light.cloud * 0.55)
        let fogStartDyn = max(viewSpan * (1.55 - 0.35 * murk), distance * 0.95)
        let fogEndDyn = fogStartDyn + viewSpan * (3.8 - 1.7 * murk)

        var uniforms = CitySceneUniforms(
            viewProj: proj * viewM,
            shadowVP: shadowVP,
            camPos: SIMD4<Float>(eye.x, eye.y, eye.z, 1),
            sunDir: SIMD4<Float>(light.sunDir.x, light.sunDir.y, light.sunDir.z, light.sunStrength),
            sunColor: SIMD4<Float>(light.sunColor.x, light.sunColor.y, light.sunColor.z, 1),
            ambient: SIMD4<Float>(light.ambient.x, light.ambient.y, light.ambient.z, 1),
            groundAmbient: SIMD4<Float>(light.groundAmb.x, light.groundAmb.y, light.groundAmb.z, 1),
            skyTop: SIMD4<Float>(light.skyTop.x, light.skyTop.y, light.skyTop.z, 1),
            skyHorizon: SIMD4<Float>(light.skyHorizon.x, light.skyHorizon.y, light.skyHorizon.z, pitch),
            fogColor: SIMD4<Float>(light.fogColor.x, light.fogColor.y, light.fogColor.z, 1),
            params: SIMD4<Float>(time, aspect, fogStartDyn, fogEndDyn),
            params2: SIMD4<Float>(0, 0, 0, light.stars),
            lightParams: SIMD4<Float>(light.lampOn, light.cloud, light.wet, light.snow),
            shadowParams: SIMD4<Float>(shadowsOn ? 1 : 0, 1.0 / Float(shadowSize), 0.0022, 0),
            waterParams: SIMD4<Float>(wOut.x, wOut.y, layout.waterKind > 0 ? waterStartD : 0, waterMode),
            waterParams2: SIMD4<Float>(wAlong.x, wAlong.y, waterHalfW, waterFrozen)
        )
        // Sun position on screen for the sky glow / disc.
        let sunPoint = eye + light.sunDir * 1000
        let clip = uniforms.viewProj * SIMD4<Float>(sunPoint.x, sunPoint.y, sunPoint.z, 1)
        if clip.w > 0.001 {
            uniforms.params2.x = clip.x / clip.w
            uniforms.params2.y = clip.y / clip.w
        }
        uniforms.params2.z = light.sunVisible
        let uLen = MemoryLayout<CitySceneUniforms>.stride

        guard let cmd = queue.makeCommandBuffer() else { return }

        // Pass 1: depth from the sun (static city + moving agents cast shadows).
        if shadowsOn, let shadowTex = shadowTexture {
            let sp = MTLRenderPassDescriptor()
            sp.depthAttachment.texture = shadowTex
            sp.depthAttachment.loadAction = .clear
            sp.depthAttachment.clearDepth = 1.0
            sp.depthAttachment.storeAction = .store
            if let senc = cmd.makeRenderCommandEncoder(descriptor: sp) {
                senc.setRenderPipelineState(shadowPipeline)
                senc.setDepthStencilState(depthWrite)
                senc.setCullMode(.none)
                senc.setVertexBytes(&uniforms, length: uLen, index: 1)
                if let sb = staticBuffer, staticCount > 0 {
                    senc.setVertexBuffer(sb, offset: 0, index: 0)
                    senc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: staticCount)
                }
                if let ab = agentBuffer, !agents.isEmpty {
                    senc.setVertexBuffer(ab, offset: 0, index: 0)
                    senc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: agents.count)
                }
                senc.endEncoding()
            }
        }

        // Pass 2: visible scene.
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else { return }

        // Sky.
        enc.setRenderPipelineState(skyPipeline)
        enc.setDepthStencilState(depthNone)
        enc.setFragmentBytes(&uniforms, length: uLen, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        // City and its inhabitants.
        enc.setRenderPipelineState(scenePipeline)
        enc.setDepthStencilState(depthWrite)
        enc.setCullMode(.none)
        enc.setVertexBytes(&uniforms, length: uLen, index: 1)
        enc.setFragmentBytes(&uniforms, length: uLen, index: 0)
        if let st = shadowTexture, let ss = shadowSampler {
            enc.setFragmentTexture(st, index: 0)
            enc.setFragmentSamplerState(ss, index: 0)
        }
        if let sb = staticBuffer, staticCount > 0 {
            enc.setVertexBuffer(sb, offset: 0, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: staticCount)
        }
        if let ab = agentBuffer, !agents.isEmpty {
            enc.setVertexBuffer(ab, offset: 0, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: agents.count)
        }

        enc.endEncoding()
        cmd.present(drawable)
        cmd.commit()
    }

    private func drawSkyOnly(_ view: MTKView) {
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let cmd = queue.makeCommandBuffer(), let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else { return }
        let aspect = Float(max(view.bounds.width, 1) / max(view.bounds.height, 1))
        var uniforms = CitySceneUniforms(
            viewProj: matrix_identity_float4x4,
            shadowVP: matrix_identity_float4x4,
            camPos: SIMD4<Float>(0, 10, 20, 1),
            sunDir: SIMD4<Float>(-0.4, 0.75, 0.5, 1),
            sunColor: SIMD4<Float>(1.0, 0.94, 0.82, 1),
            ambient: SIMD4<Float>(0.45, 0.52, 0.64, 1),
            groundAmbient: SIMD4<Float>(0.25, 0.22, 0.18, 1),
            skyTop: SIMD4<Float>(0.16, 0.34, 0.66, 1),
            skyHorizon: SIMD4<Float>(0.62, 0.74, 0.86, 0.35),
            fogColor: SIMD4<Float>(0.62, 0.74, 0.86, 1),
            params: SIMD4<Float>(0, aspect, 10, 40),
            params2: SIMD4<Float>(0.25, 0.55, 1, 0),
            lightParams: SIMD4<Float>(0, 0, 0, 0),
            shadowParams: SIMD4<Float>(0, 1.0 / Float(shadowSize), 0.0022, 0),
            waterParams: SIMD4<Float>(0, 1, 0, 0),
            waterParams2: SIMD4<Float>(1, 0, 1.6, 0)
        )
        let uLen = MemoryLayout<CitySceneUniforms>.stride
        enc.setRenderPipelineState(skyPipeline)
        enc.setDepthStencilState(depthNone)
        enc.setFragmentBytes(&uniforms, length: uLen, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        cmd.present(drawable)
        cmd.commit()
    }

    /// Three-slot ring of shared-storage vertex buffers for the moving agents.
    private struct AgentRing {
        private var buffers: [MTLBuffer?] = [nil, nil, nil]
        private var capacities: [Int] = [0, 0, 0]
        private var slot = 0

        mutating func upload(_ scratch: [CitySceneVertex], device: MTLDevice) -> MTLBuffer? {
            guard !scratch.isEmpty else { return nil }
            slot = (slot + 1) % buffers.count
            let stride = MemoryLayout<CitySceneVertex>.stride
            if buffers[slot] == nil || capacities[slot] < scratch.count {
                let newCap = max(4096, max(scratch.count, capacities[slot] * 2))
                guard let fresh = device.makeBuffer(length: newCap * stride, options: .storageModeShared) else { return nil }
                buffers[slot] = fresh
                capacities[slot] = newCap
            }
            guard let buf = buffers[slot] else { return nil }
            scratch.withUnsafeBytes { raw in
                if let src = raw.baseAddress { memcpy(buf.contents(), src, scratch.count * stride) }
            }
            return buf
        }
    }
}

// MARK: - MTKView with orbit / zoom input

final class CityMTKView: MTKView {
    var renderer: CitySceneRenderer?
    private var lastPoint = NSPoint.zero

    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // Cap the city framebuffer at ~2.2 M pixels (native Retina at the default
    // window size would be ~3 M) to keep the frame light on the GPU.
    private let maxDrawablePixels: CGFloat = 2_000_000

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

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        lastPoint = convert(event.locationInWindow, from: nil)
        if event.clickCount == 2 { renderer?.resetCamera() }
    }

    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let dx = Float(p.x - lastPoint.x)
        let dy = Float(p.y - lastPoint.y)
        lastPoint = p
        renderer?.orbit(dx: dx, dy: dy)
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
        renderer?.zoom(by: expf(-raw * scale))
    }

    override func magnify(with event: NSEvent) {
        renderer?.zoom(by: 1.0 / max(0.4, 1.0 + Float(event.magnification)))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updatePauseState()
        if let w = window {
            NotificationCenter.default.addObserver(self, selector: #selector(occlusionChanged(_:)), name: NSWindow.didChangeOcclusionStateNotification, object: w)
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

struct CitySceneView: NSViewRepresentable {
    var layout: CityMapLayout
    var snapshot: CityMapSnapshot

    func makeNSView(context: Context) -> CityMTKView {
        let view = CityMTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .depth32Float
        view.clearColor = MTLClearColorMake(0.02, 0.04, 0.09, 1)
        view.preferredFramesPerSecond = 60
        view.framebufferOnly = true
        view.autoResizeDrawable = true
        view.wantsLayer = true
        view.layer?.cornerRadius = 12
        view.layer?.masksToBounds = true
        if let dev = view.device {
            let r = CitySceneRenderer(device: dev, view: view)
            r.update(layout: layout, snapshot: snapshot)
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
