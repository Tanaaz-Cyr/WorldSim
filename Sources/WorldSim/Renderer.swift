import Foundation
import Metal
import MetalKit
import simd
import QuartzCore

/// Must match `FrameUniforms` in the Metal shader source byte for byte.
struct FrameUniforms {
    var viewProj: simd_float4x4
    var camPos: SIMD4<Float>
    var camRight: SIMD4<Float>
    var camUp: SIMD4<Float>
    var camForward: SIMD4<Float>
    var sunDir: SIMD4<Float>
    var selection: SIMD4<Float>
    var params: SIMD4<Float>
    var params2: SIMD4<Float>
    var params3: SIMD4<Float>
    var storm0: SIMD4<Float>
    var storm1: SIMD4<Float>
    var storm2: SIMD4<Float>
    var storm3: SIMD4<Float>
    var planetCenterNDC: SIMD4<Float>
    /// Days run together (0…1), cyclone clock, lightning clock, solar declination.
    var lapse: SIMD4<Float>
}

/// Must match `ResourceInstance` in the Metal shader source.
struct ResourceInstance {
    var centerSize: SIMD4<Float>
    var info: SIMD4<Float>
    var halo: SIMD4<Float>
}

final class Renderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    let sim = WeatherSimulation()
    var camera = OrbitCamera()

    // User-controllable state.
    var overlayMode: Float = 0
    var simSpeed: Double = 2.0
    var paused: Bool = false
    var hasWorld: Bool = false
    var keyYaw: Float = 0
    var keyPitch: Float = 0
    var keyZoom: Float = 0
    var selection: (lat: Double, lon: Double)? {
        didSet { updateSelectionVector() }
    }

    // Resources placed on the current world and placement state.
    var resourceDeposits: [ResourceDeposit] = []
    /// Whether deposits are drawn on the globe (the Resources-panel eye toggle).
    var showResourceDeposits: Bool = true
    var placementType: ResourceType? {
        didSet {
            if placementType == nil {
                cancelResourceHold()
            }
        }
    }
    var onResourcePlaced: ((ResourceType, Double, Double, Double) -> Void)?
    var onResourceHoldUpdate: ((Bool, Double) -> Void)?

    private struct ResourceHoldState {
        var type: ResourceType
        var lat: Double
        var lon: Double
        var startTime: CFTimeInterval
        var lastNotify: CFTimeInterval
    }
    private var resourceHold: ResourceHoldState?

    // Civilisation layer (weakly shared; the controller owns the simulation).
    var civilization: CivilizationSimulation?
    var selectedCityID: UUID? = nil
    private var politicalTex: MTLTexture?
    private var politicalBytes = [UInt8](repeating: 0, count: SimConst.N * 4)
    private var lastCivRevision: Int = -1
    private var cityAtlas: MTLTexture?

    // Callbacks.
    var onStats: ((GlobalStats) -> Void)?

    // Metal objects.
    private var bgPipeline: MTLRenderPipelineState!
    private var globePipeline: MTLRenderPipelineState!
    private var cloudPipeline: MTLRenderPipelineState!
    private var markerPipeline: MTLRenderPipelineState!
    private var resourcePipeline: MTLRenderPipelineState!
    private var depthBG: MTLDepthStencilState!
    private var depthGlobe: MTLDepthStencilState!
    private var depthCloud: MTLDepthStencilState!
    private var depthMarker: MTLDepthStencilState!
    private var depthResource: MTLDepthStencilState!
    private var resourceAtlas: MTLTexture?
    private var sphereNormals: MTLBuffer!
    private var sphereIndices: MTLBuffer!
    private var sphereIndexCount: Int = 0

    private var surfaceTex: MTLTexture?
    private var heightTex: MTLTexture?
    private var weatherTex: MTLTexture?
    /// Snow on the ground at four heights, nearness to a river, and the level of the meltwater in it.
    private var snowTex: MTLTexture?, riverTex: MTLTexture?, meltTex: MTLTexture?, snowBytes: [UInt8] = [], meltBytes: [UInt8] = []
    private var fieldsTex: MTLTexture?
    private var ecologyTex: MTLTexture?
    private var coverTex: MTLTexture?
    private var groundTex: MTLTexture?
    private var library: MTLLibrary!
    /// Pre-baked static deep-space backdrop (sampled by the background pass).
    private var spaceBackdrop: MTLTexture?
    /// Star-cell random table (sampled by the background pass).
    private var starTable: MTLTexture?
    /// Precomputed 128³ value-noise lattice (sampled by the globe and cloud passes).
    private var noiseLattice: MTLTexture?

    // Reusable per-frame instance buffers for resource and city billboards, so the
    // renderer never allocates a Metal buffer mid-frame. Three rotating slots keep
    // the CPU from overwriting instances the GPU may still be drawing.
    private var resourceInstanceRing = InstanceRing()
    private var cityInstanceRing = InstanceRing()
    private var resourceScratch: [ResourceInstance] = []
    private var cityScratch: [ResourceInstance] = []

    // Frame state.
    private var lastFrameTime: CFTimeInterval = CACurrentMediaTime()
    private var lastStatsTime: CFTimeInterval = 0
    private var simAccumulator: Double = 0
    private var visualTime: Float = 0
    private var weatherTime: Float = 0, stormTime: Float = 0, flashTime: Float = 0
    /// 0 while day and night can be told apart, 1 when they pass too fast.
    private var dayless: Float = 0
    private var selectionVector = SIMD4<Float>(0, 0, 1, 0)
    private var weatherBytes = [UInt8](repeating: 0, count: SimConst.N * 4)
    private var fieldsBytes = [UInt8](repeating: 0, count: SimConst.N * 4)
    private var ecologyBytes = [UInt8](repeating: 0, count: SimConst.N * 4)
    private var coverBytes: [UInt8] = []

    init(device: MTLDevice, view: MTKView) {
        self.device = device
        guard let queue = device.makeCommandQueue() else {
            fatalError("WorldSim: unable to create a Metal command queue")
        }
        self.commandQueue = queue
        super.init()
        buildPipelines(view: view)
        buildSphere()
        buildSimTextures()
        resourceAtlas = ResourceIcons.makeTexture(device: device)
        cityAtlas = CivilizationIcons.makeTexture(device: device)
        spaceBackdrop = SpaceResources.makeSpaceBackdrop(device: device, queue: queue, library: library)
            ?? SpaceResources.makeFallbackBackdrop(device: device)
        starTable = SpaceResources.makeStarTable(device: device, queue: queue, library: library) ?? SpaceResources.makeFallbackStarTable(device: device)
        noiseLattice = SpaceResources.makeNoiseLattice(device: device) ?? SpaceResources.makeFallbackLattice(device: device)
        lastFrameTime = CACurrentMediaTime()
    }

    // MARK: - Metal setup

    private func buildPipelines(view: MTKView) {
        let library: MTLLibrary
        do {
            let options = MTLCompileOptions()
            library = try device.makeLibrary(source: ShaderSource.metal, options: options)
        } catch {
            fatalError("WorldSim: Metal shader compilation failed:\n\(error)")
        }
        self.library = library

        func makePipeline(vertex: String, fragment: String, blending: Bool, additive: Bool = false, label: String) -> MTLRenderPipelineState {
            let desc = MTLRenderPipelineDescriptor()
            desc.label = label
            desc.vertexFunction = library.makeFunction(name: vertex)
            desc.fragmentFunction = library.makeFunction(name: fragment)
            desc.rasterSampleCount = view.sampleCount
            desc.colorAttachments[0].pixelFormat = view.colorPixelFormat
            desc.depthAttachmentPixelFormat = view.depthStencilPixelFormat
            if blending {
                let att = desc.colorAttachments[0]!
                att.isBlendingEnabled = true
                att.rgbBlendOperation = .add
                att.alphaBlendOperation = .add
                att.sourceRGBBlendFactor = additive ? .one : .sourceAlpha
                att.destinationRGBBlendFactor = additive ? .one : .oneMinusSourceAlpha
                att.sourceAlphaBlendFactor = additive ? .one : .one
                att.destinationAlphaBlendFactor = additive ? .one : .oneMinusSourceAlpha
            }
            do {
                return try device.makeRenderPipelineState(descriptor: desc)
            } catch {
                fatalError("WorldSim: failed to create pipeline \(label): \(error)")
            }
        }

        bgPipeline = makePipeline(vertex: "backgroundVertex", fragment: "backgroundFragment", blending: false, label: "Background")
        globePipeline = makePipeline(vertex: "planetVertex", fragment: "globeFragment", blending: false, label: "Globe")
        cloudPipeline = makePipeline(vertex: "planetVertex", fragment: "cloudFragment", blending: true, label: "Clouds")
        markerPipeline = makePipeline(vertex: "planetVertex", fragment: "markerFragment", blending: true, additive: true, label: "Marker")
        resourcePipeline = makePipeline(vertex: "resourceVertex", fragment: "resourceFragment", blending: true, label: "Resources")

        func makeDepth(write: Bool, compare: MTLCompareFunction) -> MTLDepthStencilState {
            let d = MTLDepthStencilDescriptor()
            d.isDepthWriteEnabled = write
            d.depthCompareFunction = compare
            return device.makeDepthStencilState(descriptor: d)!
        }
        depthBG = makeDepth(write: false, compare: .always)
        depthGlobe = makeDepth(write: true, compare: .less)
        depthCloud = makeDepth(write: false, compare: .lessEqual)
        depthMarker = makeDepth(write: false, compare: .lessEqual)
        depthResource = makeDepth(write: false, compare: .lessEqual)
    }

    private func buildSphere() {
        let segments = 512
        let rings = 256
        var verts = [SIMD3<Float>]()
        verts.reserveCapacity((segments + 1) * (rings + 1))
        for r in 0...rings {
            let v = Float(r) / Float(rings)
            let lat = (v - 0.5) * Float.pi
            let cl = cosf(lat)
            let sy = sinf(lat)
            for s in 0...segments {
                let lon = Float(s) / Float(segments) * 2.0 * Float.pi
                verts.append(SIMD3<Float>(cl * sinf(lon), sy, cl * cosf(lon)))
            }
        }
        var indices = [UInt32]()
        indices.reserveCapacity(segments * rings * 6)
        for r in 0..<rings {
            for s in 0..<segments {
                let a = UInt32(r * (segments + 1) + s)
                let b = UInt32(r * (segments + 1) + s + 1)
                let c = UInt32((r + 1) * (segments + 1) + s)
                let d = UInt32((r + 1) * (segments + 1) + s + 1)
                indices.append(a); indices.append(b); indices.append(c)
                indices.append(b); indices.append(d); indices.append(c)
            }
        }
        sphereIndexCount = indices.count
        sphereNormals = device.makeBuffer(bytes: verts, length: verts.count * MemoryLayout<SIMD3<Float>>.stride, options: .storageModeShared)
        sphereIndices = device.makeBuffer(bytes: indices, length: indices.count * MemoryLayout<UInt32>.stride, options: .storageModeShared)
    }

    private func buildSimTextures() {
        let wd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: SimConst.W, height: SimConst.H, mipmapped: false)
        wd.usage = [.shaderRead]
        wd.storageMode = .shared
        weatherTex = device.makeTexture(descriptor: wd)
        weatherTex?.label = "Weather"
        snowTex = device.makeTexture(descriptor: wd)
        snowTex?.label = "Snow"
        let md = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: TerrainGenerator.hydroW, height: TerrainGenerator.hydroH, mipmapped: false)
        md.usage = [.shaderRead]; md.storageMode = .shared
        meltTex = device.makeTexture(descriptor: md)
        meltTex?.label = "Meltwater"
        fieldsTex = device.makeTexture(descriptor: wd)
        fieldsTex?.label = "Fields"
        ecologyTex = device.makeTexture(descriptor: wd)
        ecologyTex?.label = "Ecology"
        let cd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Uint, width: SimConst.W, height: SimConst.H, mipmapped: false)
        cd.usage = [.shaderRead]; cd.storageMode = .shared
        coverTex = device.makeTexture(descriptor: cd)
        coverTex?.label = "Land cover"

        let pd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: SimConst.W, height: SimConst.H, mipmapped: false)
        pd.usage = [.shaderRead]
        pd.storageMode = .shared
        politicalTex = device.makeTexture(descriptor: pd)
        politicalTex?.label = "Political"
    }

    private func uploadPoliticalTexture() {
        guard let tex = politicalTex else { return }
        let region = MTLRegionMake2D(0, 0, SimConst.W, SimConst.H)
        politicalBytes.withUnsafeBytes { raw in
            tex.replace(region: region, mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: SimConst.W * 4)
        }
    }

    // MARK: - World installation

    func installWorld(_ terrain: TerrainData) {
        sim.load(terrain: terrain)

        // Surface albedo (sRGB) and height field.
        let tw = TerrainData.texW
        let th = TerrainData.texH
        let sd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: tw, height: th, mipmapped: false)
        sd.usage = [.shaderRead]
        sd.storageMode = .shared
        if let tex = device.makeTexture(descriptor: sd) {
            terrain.surface.withUnsafeBytes { raw in
                tex.replace(region: MTLRegionMake2D(0, 0, tw, th), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: tw * 4)
            }
            surfaceTex = tex
        }
        let hd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r16Float, width: tw, height: th, mipmapped: false)
        hd.usage = [.shaderRead]
        hd.storageMode = .shared
        if let tex = device.makeTexture(descriptor: hd) {
            terrain.height.withUnsafeBytes { raw in
                tex.replace(region: MTLRegionMake2D(0, 0, tw, th), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: tw * 2)
            }
            heightTex = tex
        }
        let gd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rg8Unorm, width: tw, height: th, mipmapped: false)
        gd.usage = [.shaderRead]
        gd.storageMode = .shared
        if let tex = device.makeTexture(descriptor: gd) {
            terrain.ground.withUnsafeBytes { raw in
                tex.replace(region: MTLRegionMake2D(0, 0, tw, th), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: tw * 2)
            }
            groundTex = tex
        }
        let rd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: tw, height: th, mipmapped: false)
        rd.usage = [.shaderRead]
        rd.storageMode = .shared
        if let tex = device.makeTexture(descriptor: rd) {
            terrain.drainage.near.withUnsafeBytes { raw in
                tex.replace(region: MTLRegionMake2D(0, 0, tw, th), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: tw)
            }
            riverTex = tex
        }
        meltBytes = []

        hasWorld = true
        simAccumulator = 0
        weatherTime = 0
        resourceHold = nil
        resourceDeposits = []
        uploadWeatherTextures()
        for i in 0..<politicalBytes.count { politicalBytes[i] = 0 }
        uploadPoliticalTexture()
        lastCivRevision = -1
        lastFrameTime = CACurrentMediaTime()
        lastStatsTime = 0
    }

    func setGases(_ gases: GasState) {
        sim.gases = gases
    }

    private func uploadWeatherTextures() {
        sim.buildTextures(weather: &weatherBytes, fields: &fieldsBytes)
        sim.buildEcologyTexture(&ecologyBytes)
        sim.buildLandCover(&coverBytes)
        let region = MTLRegionMake2D(0, 0, SimConst.W, SimConst.H)
        weatherBytes.withUnsafeBytes { raw in
            weatherTex?.replace(region: region, mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: SimConst.W * 4)
        }
        fieldsBytes.withUnsafeBytes { raw in
            fieldsTex?.replace(region: region, mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: SimConst.W * 4)
        }
        ecologyBytes.withUnsafeBytes { raw in
            ecologyTex?.replace(region: region, mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: SimConst.W * 4)
        }
        if let snow = sim.snow {
            snow.draw(snow: &snowBytes, water: &meltBytes, waterCells: TerrainGenerator.hydroW * TerrainGenerator.hydroH)
            snowBytes.withUnsafeBytes { raw in snowTex?.replace(region: region, mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: SimConst.W * 4) }
            meltBytes.withUnsafeBytes { raw in meltTex?.replace(region: MTLRegionMake2D(0, 0, TerrainGenerator.hydroW, TerrainGenerator.hydroH), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: TerrainGenerator.hydroW) }
        }
        coverBytes.withUnsafeBytes { raw in
            coverTex?.replace(region: region, mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: SimConst.W)
        }
    }

    private func updateSelectionVector() {
        guard let sel = selection else {
            selectionVector = SIMD4<Float>(0, 0, 1, 0)
            return
        }
        let lat = Float(sel.lat) * .pi / 180
        let lon = Float(sel.lon) * .pi / 180
        let cl = cosf(lat)
        selectionVector = SIMD4<Float>(cl * sinf(lon), sinf(lat), cl * cosf(lon), 1)
    }

    // MARK: - Input helpers

    func cameraDragged(dx: Float, dy: Float, timestamp: CFTimeInterval) {
        camera.orbit(dx: dx, dy: dy, timestamp: timestamp)
    }

    func cameraDragBegan() {
        camera.beginDrag()
    }

    func cameraDragEnded(timestamp: CFTimeInterval) {
        camera.endDrag(timestamp: timestamp)
    }

    func cameraZoom(factor: Float) {
        camera.zoom(by: factor)
    }

    func resetCamera() {
        camera.reset()
    }

    // MARK: Resource placement

    /// 25% for a quick click, rising linearly to 100% after two seconds held.
    static func holdConcentration(elapsed: Double) -> Double {
        clampd(0.25 + 0.75 * min(max(elapsed, 0.0) / 2.0, 1.0), 0.25, 1.0)
    }

    var isPlacingResource: Bool { placementType != nil }

    func beginResourceHold(lat: Double, lon: Double, timestamp: CFTimeInterval) -> Bool {
        guard let type = placementType else { return false }
        resourceHold = ResourceHoldState(type: type, lat: lat, lon: lon, startTime: timestamp, lastNotify: 0)
        onResourceHoldUpdate?(true, Renderer.holdConcentration(elapsed: 0))
        return true
    }

    func endResourceHold(timestamp: CFTimeInterval) {
        guard let hold = resourceHold else { return }
        let elapsed = max(0, timestamp - hold.startTime)
        let concentration = Renderer.holdConcentration(elapsed: elapsed)
        resourceHold = nil
        onResourceHoldUpdate?(false, 0)
        onResourcePlaced?(hold.type, hold.lat, hold.lon, concentration)
    }

    func cancelResourceHold() {
        guard resourceHold != nil else { return }
        resourceHold = nil
        onResourceHoldUpdate?(false, 0)
    }

    /// Returns the city whose map marker is under a click, if any.
    func cityAt(point: CGPoint, viewSize: CGSize) -> UUID? {
        guard let civ = civilization, viewSize.width > 0, viewSize.height > 0 else { return nil }
        let aspect = Float(viewSize.width / viewSize.height)
        let cam = camera.frame(aspect: aspect)
        let eye = SIMD3<Float>(cam.camPos.x, cam.camPos.y, cam.camPos.z)
        var bestID: UUID? = nil
        var bestDist = CGFloat.greatestFiniteMagnitude
        for c in civ.cities {
            guard c.ownerIndex >= 0, c.ownerIndex < civ.nations.count, civ.nations[c.ownerIndex].isAlive else { continue }
            let latR = Float(c.lat) * .pi / 180.0
            let lonR = Float(c.lon) * .pi / 180.0
            let cl = cosf(latR)
            let n = SIMD3<Float>(cl * sinf(lonR), sinf(latR), cl * cosf(lonR))
            let wp = n * 1.018
            // Must be on the visible hemisphere (the marker faces the camera).
            if simd_dot(n, eye - wp) <= 0 { continue }
            let clip = cam.viewProj * SIMD4<Float>(wp.x, wp.y, wp.z, 1)
            if clip.w <= 0.0001 { continue }
            let ndcX = clip.x / clip.w
            let ndcY = clip.y / clip.w
            if abs(ndcX) > 1.05 || abs(ndcY) > 1.05 { continue }
            let sx = CGFloat(ndcX * 0.5 + 0.5) * viewSize.width
            let sy = CGFloat(ndcY * 0.5 + 0.5) * viewSize.height
            let d = hypot(sx - point.x, sy - point.y)
            // Markers keep a constant screen size at every zoom level, so the
            // hit area is a fixed pixel radius too (towns beside a main city stay
            // individually clickable when zoomed in).
            let radiusPx: CGFloat = 30.0
            if d <= radiusPx && d < bestDist {
                bestDist = d
                bestID = c.id
            }
        }
        return bestID
    }

    /// Returns the id of the resource deposit marker under a click, if any.
    func resourceAt(point: CGPoint, viewSize: CGSize) -> UUID? {
        guard showResourceDeposits, viewSize.width > 0, viewSize.height > 0 else { return nil }
        let aspect = Float(viewSize.width / viewSize.height)
        let cam = camera.frame(aspect: aspect)
        let eye = SIMD3<Float>(cam.camPos.x, cam.camPos.y, cam.camPos.z)
        var bestID: UUID? = nil
        var bestDist = CGFloat.greatestFiniteMagnitude
        for d in resourceDeposits where !d.isDepleted {
            let latR = Float(d.lat) * .pi / 180.0
            let lonR = Float(d.lon) * .pi / 180.0
            let cl = cosf(latR)
            let n = SIMD3<Float>(cl * sinf(lonR), sinf(latR), cl * cosf(lonR))
            let wp = n * 1.018
            if simd_dot(n, eye - wp) <= 0 { continue }
            let clip = cam.viewProj * SIMD4<Float>(wp.x, wp.y, wp.z, 1)
            if clip.w <= 0.0001 { continue }
            let ndcX = clip.x / clip.w
            let ndcY = clip.y / clip.w
            if abs(ndcX) > 1.05 || abs(ndcY) > 1.05 { continue }
            let sx = CGFloat(ndcX * 0.5 + 0.5) * viewSize.width
            let sy = CGFloat(ndcY * 0.5 + 0.5) * viewSize.height
            let dist = hypot(sx - point.x, sy - point.y)
            let radiusPx: CGFloat = 24.0
            if dist <= radiusPx && dist < bestDist {
                bestDist = dist
                bestID = d.id
            }
        }
        return bestID
    }

    /// Returns the war whose crossed-swords marker is under a click, if any.
    func warAt(point: CGPoint, viewSize: CGSize) -> UUID? {
        guard let civ = civilization, viewSize.width > 0, viewSize.height > 0 else { return nil }
        let aspect = Float(viewSize.width / viewSize.height)
        let cam = camera.frame(aspect: aspect)
        let eye = SIMD3<Float>(cam.camPos.x, cam.camPos.y, cam.camPos.z)
        var bestID: UUID? = nil
        var bestDist = CGFloat.greatestFiniteMagnitude
        for war in civ.wars {
            guard let loc = civ.warFrontLocation(war) else { continue }
            let latR = Float(loc.lat) * .pi / 180.0
            let lonR = Float(loc.lon) * .pi / 180.0
            let cl = cosf(latR)
            let n = SIMD3<Float>(cl * sinf(lonR), sinf(latR), cl * cosf(lonR))
            let wp = n * 1.022
            // Must be on the visible hemisphere (the marker faces the camera).
            if simd_dot(n, eye - wp) <= 0 { continue }
            let clip = cam.viewProj * SIMD4<Float>(wp.x, wp.y, wp.z, 1)
            if clip.w <= 0.0001 { continue }
            let ndcX = clip.x / clip.w
            let ndcY = clip.y / clip.w
            if abs(ndcX) > 1.05 || abs(ndcY) > 1.05 { continue }
            let sx = CGFloat(ndcX * 0.5 + 0.5) * viewSize.width
            let sy = CGFloat(ndcY * 0.5 + 0.5) * viewSize.height
            let d = hypot(sx - point.x, sy - point.y)
            let radiusPx: CGFloat = 40.0
            if d <= radiusPx && d < bestDist {
                bestDist = d
                bestID = war.id
            }
        }
        return bestID
    }

    /// Smoothly rotates the camera so a pinned place is centred on the globe.
    func goTo(lat: Double, lon: Double) {
        camera.lookAt(latDeg: lat, lonDeg: lon)
    }

    func makeCameraSnapshot() -> CameraSnapshot {
        camera.snapshot()
    }

    func restoreCamera(_ snapshot: CameraSnapshot) {
        camera.restore(snapshot)
    }

    /// Restores the full live simulation state after the world terrain has been
    /// regenerated, then refreshes the weather textures.
    func restoreSimulation(snapshot: SimSnapshot) {
        guard hasWorld else { return }
        if sim.restore(snapshot: snapshot) {
            uploadWeatherTextures()
            simAccumulator = 0
            lastFrameTime = CACurrentMediaTime()
            lastStatsTime = 0
        }
    }

    /// Jump the entire simulation forward by one simulated hour, integrated in
    /// substeps, then refresh the weather textures immediately.
    func jumpOneHour() {
        guard hasWorld else { return }
        sim.advanceCoarse(seconds: 3600.0)
        weatherTime += 3600 * 0.0018
        uploadWeatherTextures()
        simAccumulator = 0
        lastFrameTime = CACurrentMediaTime()
        lastStatsTime = lastFrameTime
    }

    /// Jump forward by one calendar month or year (clock, sun, weather and the
    /// civilisation layer), then refresh the weather textures immediately.
    func jumpCalendar(days: Double) {
        guard hasWorld else { return }
        sim.jumpCalendar(days: days)
        // Advance the cloud-detail animation clock in proportion to the jump so
        // the pattern visibly shifts even while paused.
        weatherTime += Float(min(1000.0, days * 155))
        uploadWeatherTextures()
        simAccumulator = 0
        lastFrameTime = CACurrentMediaTime()
        lastStatsTime = lastFrameTime
    }

    func pick(point: CGPoint, viewSize: CGSize) -> (lat: Double, lon: Double)? {
        camera.pick(point: point, viewSize: viewSize)
    }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        // Aspect is derived from the view bounds every frame.
    }

    /// Advances the simulation, refreshes weather textures and delivers stats.
    /// Called from `draw` every frame, and from a light timer while the window is
    /// occluded so weather and nations keep evolving without any GPU work.
    func stepSimulation(realDt: Double, now: CFTimeInterval = CACurrentMediaTime()) {
        var dt = realDt
        if dt < 0 { dt = 0 }
        if dt > 0.25 { dt = 0.25 }
        if !paused {
            // Cloud billows drift with the real flow of the air (about 20 m/s aloft), cyclones turn once in a little over an
            // hour. Past the point where the eye could follow, they go as fast as they can still be seen to go, and blur.
            let aloft = simSpeed * 0.0018
            weatherTime += Float(dt * min(aloft, 160))
            stormTime = (stormTime + Float(dt * min(aloft, 5))).truncatingRemainder(dividingBy: 20_000)
            flashTime = (flashTime + Float(dt * min(simSpeed, 2))).truncatingRemainder(dividingBy: 4_000)
        }
        // Light and dark run together into the light of the day once days pass faster than the eye can follow.
        dayless += ((hasWorld && simSpeed > SimClock.dayless ? 1 : 0) - dayless) * Float(1 - exp(-dt * 7))
        if dayless < 0.002 { dayless = 0 } else if dayless > 0.998 { dayless = 1 }
        if hasWorld && !paused {
            simAccumulator += dt
            let tick = 1.0 / 30.0
            if simAccumulator >= tick {
                let advanceBy = min(simAccumulator, 0.25)
                simAccumulator = 0
                _ = sim.advance(realDt: advanceBy, speed: simSpeed)
                uploadWeatherTextures()
            }
        }
        // Between two steps everything that is drawn runs on by itself, so the time already collected counts.
        if hasWorld { let r = paused ? 0 : simSpeed, part = paused ? 0 : simAccumulator * simSpeed; SimClock.shared.set(seconds: sim.simSeconds + part, civil: (civilization?.elapsedDayCount ?? 0) + part / 86400, rate: r) }
        if hasWorld && now - lastStatsTime > 0.10 {
            lastStatsTime = now
            let stats = sim.stats()
            DispatchQueue.main.async { [weak self] in
                self?.onStats?(stats)
            }
        }
        if let civ = civilization, civ.revision != lastCivRevision {
            civ.buildPoliticalTexture(&politicalBytes)
            uploadPoliticalTexture()
            lastCivRevision = civ.revision
        }
    }

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let passed = now - lastFrameTime      // a slow frame must not lose simulated time
        var dt = Float(passed)
        if dt < 0 { dt = 0 }
        if dt > 0.1 { dt = 0.1 }
        lastFrameTime = now
        visualTime += dt

        // Continuous keyboard camera motion.
        if keyYaw != 0 || keyPitch != 0 || keyZoom != 0 {
            camera.nudge(dt: dt, yawInput: keyYaw, pitchInput: keyPitch, zoomInput: keyZoom)
        }
        camera.update(dt: dt)

        // Advance simulation at 30 Hz (rendering stays at display refresh).
        stepSimulation(realDt: passed, now: now)

        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable else { return }
        guard let cmd = commandQueue.makeCommandBuffer(), let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else { return }

        let size = view.bounds.size
        let aspect = Float(max(size.width, 1) / max(size.height, 1))
        let cam = camera.frame(aspect: aspect)
        var uniforms = makeUniforms(cam: cam, aspect: aspect)
        // 1. Space background (baked nebula/band/dust backdrop + procedural stars).
        enc.setCullMode(.none)
        enc.setRenderPipelineState(bgPipeline)
        enc.setDepthStencilState(depthBG)
        enc.setFragmentBytes(&uniforms, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        enc.setFragmentTexture(spaceBackdrop, index: 0)
        enc.setFragmentTexture(starTable, index: 1)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        // 2. Planet, clouds, selection marker.
        if hasWorld, let surfaceTex = surfaceTex, let heightTex = heightTex, let weatherTex = weatherTex, let fieldsTex = fieldsTex, let ecologyTex = ecologyTex {
            enc.setFrontFacing(.counterClockwise)
            enc.setVertexBuffer(sphereNormals, offset: 0, index: 0)
            let uniformSize = MemoryLayout<FrameUniforms>.stride

            func drawSphere(radius: Float) {
                var r = SIMD4<Float>(radius, 0, 0, 0)
                enc.setVertexBytes(&r, length: 16, index: 1)
                enc.setVertexBytes(&uniforms, length: uniformSize, index: 2)
                enc.drawIndexedPrimitives(
                    type: .triangle,
                    indexCount: sphereIndexCount,
                    indexType: .uint32,
                    indexBuffer: sphereIndices,
                    indexBufferOffset: 0
                )
            }

            // Globe.
            enc.setCullMode(.back)
            enc.setRenderPipelineState(globePipeline)
            enc.setDepthStencilState(depthGlobe)
            enc.setFragmentBytes(&uniforms, length: uniformSize, index: 0)
            enc.setFragmentTexture(surfaceTex, index: 0)
            enc.setFragmentTexture(heightTex, index: 1)
            enc.setFragmentTexture(weatherTex, index: 2)
            enc.setFragmentTexture(fieldsTex, index: 3)
            enc.setFragmentTexture(politicalTex, index: 4)
            enc.setFragmentTexture(noiseLattice, index: 5)
            enc.setFragmentTexture(ecologyTex, index: 6)
            enc.setFragmentTexture(coverTex, index: 7)
            enc.setFragmentTexture(groundTex, index: 8)
            enc.setFragmentTexture(snowTex, index: 9)
            enc.setFragmentTexture(riverTex, index: 10)
            enc.setFragmentTexture(meltTex, index: 11)
            drawSphere(radius: 1.0)

            // Clouds.
            enc.setRenderPipelineState(cloudPipeline)
            enc.setDepthStencilState(depthCloud)
            enc.setFragmentBytes(&uniforms, length: uniformSize, index: 0)
            enc.setFragmentTexture(weatherTex, index: 0)
            enc.setFragmentTexture(noiseLattice, index: 1)
            drawSphere(radius: 1.010)

            // Resource deposits and the growing placement preview.
            fillResourceInstances(now: now, time: visualTime)
            if !resourceScratch.isEmpty, let atlas = resourceAtlas,
               let buffer = resourceInstanceRing.upload(resourceScratch, device: device) {
                enc.setCullMode(.none)
                enc.setRenderPipelineState(resourcePipeline)
                enc.setDepthStencilState(depthResource)
                enc.setVertexBuffer(buffer, offset: 0, index: 0)
                enc.setVertexBytes(&uniforms, length: uniformSize, index: 1)
                enc.setFragmentBytes(&uniforms, length: uniformSize, index: 0)
                enc.setFragmentTexture(atlas, index: 0)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: resourceScratch.count)
            }

            // City markers (tinted with their owning nation's colour).
            if let civ = civilization, let cAtlas = cityAtlas {
                fillCityInstances(civ: civ, time: visualTime)
                if !cityScratch.isEmpty,
                   let cBuffer = cityInstanceRing.upload(cityScratch, device: device) {
                    enc.setCullMode(.none)
                    enc.setRenderPipelineState(resourcePipeline)
                    enc.setDepthStencilState(depthResource)
                    enc.setVertexBuffer(cBuffer, offset: 0, index: 0)
                    enc.setVertexBytes(&uniforms, length: uniformSize, index: 1)
                    enc.setFragmentBytes(&uniforms, length: uniformSize, index: 0)
                    enc.setFragmentTexture(cAtlas, index: 0)
                    enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: cityScratch.count)
                }
            }

            // Selection pin (restore the sphere vertex buffer replaced by resources).
            enc.setVertexBuffer(sphereNormals, offset: 0, index: 0)
            enc.setRenderPipelineState(markerPipeline)
            enc.setDepthStencilState(depthMarker)
            enc.setFragmentBytes(&uniforms, length: uniformSize, index: 0)
            drawSphere(radius: 1.024)
        }

        enc.endEncoding()
        cmd.present(drawable)
        cmd.commit()
    }

    // MARK: Resource instances

    /// Three-slot ring of reusable shared-storage instance buffers. A frame writes
    /// into the next slot; buffers only grow when a frame needs more instances than
    /// ever before, so ordinary frames allocate no Metal memory at all and the CPU
    /// never overwrites instances an in-flight GPU frame may still be reading.
    private struct InstanceRing {
        private var buffers: [MTLBuffer?] = [nil, nil, nil]
        private var capacities: [Int] = [0, 0, 0]
        private var slot = 0

        mutating func upload<T>(_ scratch: [T], device: MTLDevice) -> MTLBuffer? {
            slot = (slot + 1) % buffers.count
            let stride = MemoryLayout<T>.stride
            if buffers[slot] == nil || capacities[slot] < scratch.count {
                let newCapacity = max(16, max(scratch.count, capacities[slot] * 2))
                guard let fresh = device.makeBuffer(length: newCapacity * stride, options: .storageModeShared) else { return nil }
                buffers[slot] = fresh
                capacities[slot] = newCapacity
            }
            guard let buf = buffers[slot] else { return nil }
            scratch.withUnsafeBytes { raw in
                if let src = raw.baseAddress { memcpy(buf.contents(), src, scratch.count * stride) }
            }
            return buf
        }
    }

    private func fillResourceInstances(now: CFTimeInterval, time: Float) {
        resourceScratch.removeAll(keepingCapacity: true)
        if resourceScratch.capacity < resourceDeposits.count + 1 {
            resourceScratch.reserveCapacity(resourceDeposits.count + 1)
        }
        if showResourceDeposits {
            for d in resourceDeposits where !d.isDepleted {
                resourceScratch.append(makeResourceInstance(type: d.type, lat: d.lat, lon: d.lon, concentration: Float(d.concentration), preview: false, time: time, generated: d.auto ?? false))
            }
        }
        if var hold = resourceHold {
            let elapsed = now - hold.startTime
            let c = Renderer.holdConcentration(elapsed: elapsed)
            if hold.lastNotify == 0 || now - hold.lastNotify > 0.05 {
                hold.lastNotify = now
                resourceHold = hold
                onResourceHoldUpdate?(true, c)
            }
            resourceScratch.append(makeResourceInstance(type: hold.type, lat: hold.lat, lon: hold.lon, concentration: Float(c), preview: true, time: time))
        }
    }

    private func fillCityInstances(civ: CivilizationSimulation, time: Float) {
        // Billboard sizes are world-space; scaling them with the camera distance
        // keeps markers a steady size on screen whether the globe is seen whole or
        // zoomed in to town scale.
        let zoomScale = clampf(camera.distance / 4.05, 0.28, 2.2)
        cityScratch.removeAll(keepingCapacity: true)
        if cityScratch.capacity < civ.cities.count + civ.wars.count {
            cityScratch.reserveCapacity(civ.cities.count + civ.wars.count)
        }
        for c in civ.cities {
            guard c.ownerIndex >= 0, c.ownerIndex < civ.nations.count else { continue }
            let n = civ.nations[c.ownerIndex]
            guard n.isAlive else { continue }
            let latR = Float(c.lat) * .pi / 180.0
            let lonR = Float(c.lon) * .pi / 180.0
            let cl = cosf(latR)
            let center = SIMD3<Float>(cl * sinf(lonR), sinf(latR), cl * cosf(lonR)) * 1.020
            let icon: Float = c.isCapital ? 0.0 : ((c.level >= 3 || c.population >= 520) ? 1.0 : 2.0)
            let baseHalf: Float = c.isCapital ? 0.036 : (icon < 1.5 ? 0.031 : 0.026)
            let sizeBoost = Float(min(0.30, log10(max(c.population, 80.0) / 80.0) * 0.12))
            let selected = (c.id == selectedCityID)
            var half = baseHalf * (1.0 + sizeBoost) * zoomScale
            if selected {
                half *= 1.07 + 0.025 * sinf(time * 6.0)
            }
            let conc = clampf(0.35 + Float(c.level) * 0.055, 0.35, 0.95)
            let col = n.color.simd
            let strength: Float = selected ? 1.25 : (0.58 + 0.24 * min(Float(c.level), 6.0) / 6.0)
            cityScratch.append(ResourceInstance(
                centerSize: SIMD4<Float>(center.x, center.y, center.z, half),
                info: SIMD4<Float>(icon, conc, selected ? 1 : 0, 1),
                halo: SIMD4<Float>(col.x, col.y, col.z, strength)
            ))
        }
        // Crossing swords where two nations are fighting (drawn over the cities).
        for war in civ.wars {
            guard war.attacker >= 0, war.attacker < civ.nations.count,
                  war.defender >= 0, war.defender < civ.nations.count,
                  civ.nations[war.attacker].isAlive, civ.nations[war.defender].isAlive,
                  let loc = civ.warFrontLocation(war) else { continue }
            let latR = Float(loc.lat) * .pi / 180.0
            let lonR = Float(loc.lon) * .pi / 180.0
            let cl = cosf(latR)
            let center = SIMD3<Float>(cl * sinf(lonR), sinf(latR), cl * cosf(lonR)) * 1.022
            let half: Float = 0.058 * (1.0 + 0.05 * sinf(time * 5.0)) * zoomScale
            cityScratch.append(ResourceInstance(
                centerSize: SIMD4<Float>(center.x, center.y, center.z, half),
                info: SIMD4<Float>(3, 0.55, 0, 2),
                halo: SIMD4<Float>(1.0, 0.28, 0.20, 0.9)
            ))
        }
    }

    private func makeResourceInstance(type: ResourceType, lat: Double, lon: Double, concentration: Float, preview: Bool, time: Float, generated: Bool = false) -> ResourceInstance {
        let latR = Float(lat) * .pi / 180.0
        let lonR = Float(lon) * .pi / 180.0
        let cl = cosf(latR)
        let n = SIMD3<Float>(cl * sinf(lonR), sinf(latR), cl * cosf(lonR))
        let center = n * 1.018
        var scale = 0.82 + 0.55 * concentration
        if preview {
            scale *= 1.05 + 0.03 * sinf(time * 7.0)
        }
        if generated {
            // Seed-distributed resources are drawn smaller and a little gentler so
            // the whole world's resource map stays readable; hand-placed deposits
            // keep the full marker size.
            scale *= 0.40
        }
        let zoomScale = clampf(camera.distance / 4.05, 0.28, 2.2)
        let halfSize: Float = 0.040 * scale * zoomScale
        let strength = type.glowStrength * (preview ? 1.35 : (0.82 + 0.38 * concentration)) * (generated ? 0.8 : 1.0)
        let g = type.glowRGB
        return ResourceInstance(
            centerSize: SIMD4<Float>(center.x, center.y, center.z, halfSize),
            info: SIMD4<Float>(Float(type.atlasIndex), concentration, preview ? 1 : 0, 0),
            halo: SIMD4<Float>(g.x, g.y, g.z, strength)
        )
    }

    private func makeUniforms(cam: CameraFrame, aspect: Float) -> FrameUniforms {
        // Sun direction follows the simulation clock (subsolar longitude from UTC
        // and solar declination from the day of year).
        let latDeg = Float(sim.sunLonDeg) * .pi / 180
        let decl = sim.declinationRad
        let sd = SIMD3<Float>(cosf(decl) * sinf(latDeg), sinf(decl), cosf(decl) * cosf(latDeg))
        let storms = sim.stormUniforms()
        return FrameUniforms(
            viewProj: cam.viewProj,
            camPos: cam.camPos,
            camRight: cam.camRight,
            camUp: cam.camUp,
            camForward: cam.camForward,
            sunDir: SIMD4<Float>(sd.x, sd.y, sd.z, 1),
            selection: selectionVector,
            params: SIMD4<Float>(visualTime, overlayMode, aspect, cam.tanHalfFov),
            params2: SIMD4<Float>(cam.cameraDistance, cam.planetRadiusNDC, 1.0, cam.cameraDistance / 4.05),
            params3: SIMD4<Float>(hasWorld ? 1.0 : 0.0, weatherTime, 0, 0),
            storm0: storms[0],
            storm1: storms[1],
            storm2: storms[2],
            storm3: storms[3],
            planetCenterNDC: SIMD4<Float>(0, 0, cam.planetRadiusNDC, 1),
            lapse: SIMD4<Float>(dayless, stormTime, flashTime, decl)
        )
    }
}
