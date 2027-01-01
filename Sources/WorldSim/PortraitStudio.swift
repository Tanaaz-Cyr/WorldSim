import AppKit
import ImageIO
import MetalKit
import simd

/// Developer tool: photographs the leaders' portraits in `Resources/Portraits` from the city's own people,
/// each with a face, complexion, hair and period clothes of their own.
///
///   WorldSim --portraits people=<folder of .wsp scans> out=<folder> [each=14] [size=256] [part=0/1]
///   WorldSim --portraits people=<folder> out=<folder> full=1        the same people from head to foot, with what they carry
///   WorldSim --portraits people=<folder> sheet=<png> [scan=name,name…] [era=3]      a contact sheet to look at
enum PortraitStudio {
    /// Where a face belongs: the same peoples and wardrobes as in the streets.
    static let regions: [(key: String, climate: CityWardrobe.Climate, tone: ClosedRange<Float>)] = [
        ("north", .init(latitude: 52, longitude: 10, biome: .temperateForest, temperature: 10, era: 0), 0.03...0.24),
        ("mid", .init(latitude: 38, longitude: 15, biome: .grassland, temperature: 14, era: 0), 0.26...0.52),
        ("desert", .init(latitude: 30, longitude: 30, biome: .desert, temperature: 14, era: 0), 0.34...0.62),
        ("tropic", .init(latitude: 27, longitude: 20, biome: .grassland, temperature: 19, era: 0), 0.66...1.00),
        ("east", .init(latitude: 36, longitude: 110, biome: .temperateForest, temperature: 14, era: 0), 0.16...0.42)]

    static func runIfRequested() -> Bool {
        var a = Array(CommandLine.arguments.dropFirst()); guard a.first == "--portraits" else { return false }; a.removeFirst()
        var o: [String: String] = [:]; for s in a { if let e = s.firstIndex(of: "=") { o[String(s[..<e])] = String(s[s.index(after: e)...]) } }
        guard let people = o["people"], let device = MTLCreateSystemDefaultDevice() else { print("people=<folder> is needed"); return true }
        Studio(device: device, folder: URL(fileURLWithPath: people), full: o["full"] == "1").run(o); return true
    }

    /// Scans in uniform or with gear on: good faces, but only for ages with clothes of their own.
    static let uniformed = ["Medical", "Pilot", "Police", "Sports", "Chef", "Delivery", "Gardener", "Wood"]
    static let eastern: Set<String> = ["Business_Male_02", "Female_Adult_05", "Female_Adult_12", "Male_Adult_10", "Female_Adult_11", "Medical_Female_01", "Sports_Female_02", "Female_Adult_03"]
    static let fair: Set<String> = ["Female_Adult_01", "Female_Adult_04", "Female_Adult_13", "Female_Adult_14", "Female_Adult_17", "Female_Party_01", "Sports_Female_01", "Medical_Female_03", "Male_Adult_06", "Male_Adult_08", "Male_Adult_11", "Male_Adult_16", "Male_Adult_20"]
    static let elderly: Set<String> = ["Gardener_Male_01", "Male_Adult_03", "Male_Adult_05", "Business_Male_07", "Male_Adult_13"]
    /// Robes and headcloths of the desert, worn as they were scanned.
    static let robed: Set<String> = ["Female_Adult_06", "Female_Adult_10", "Male_Adult_15", "Male_Adult_19", "Male_Adult_21"]
    /// Caps and spectacles that belong to our own time.
    static let modern: Set<String> = ["Male_Adult_17", "Male_Adult_18"]
    static let bigHair: Set<String> = ["Male_Adult_04", "Female_Party_02"]
    static let unfit: Set<String> = ["Chef_Female_01", "Wood_Male_01", "Delivery_Male_01", "Business_Female_02", "Pilot_Male_01", "Pilot_Male_02", "Pilot_Male_03", "Police_Male_05", "Male_Adult_09", "Medical_Male_03"]
    static func sits(_ scan: String, era: Int, region: Int) -> Bool {
        if unfit.contains(scan) { return false }; if robed.contains(scan) { return region == 2 && era == 12 }; if modern.contains(scan) { return era == 12 }; if era == 12, scan.hasPrefix("Female_Party") { return false }
        return era != 12 || !uniformed.contains { scan.hasPrefix($0) }
    }
}

private final class Studio {
    private var shins: [String: Bool] = [:]
    /// Scanned in shorts or a skirt, with skin or thin stockings below the knee: hose has to be drawn on.
    private func barelegged(_ a: CityAvatar) -> Bool {
        if let b = shins[a.name] { return b }; var skin = 0, all = 0; let n = 256
        if let img = NSImage(contentsOf: folder.appendingPathComponent(a.name + "_bodyn.jpg")), let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil), let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) {
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n)); let p = ctx.data!.assumingMemoryBound(to: UInt8.self), raw = a.vertices.contents()
            for i in 0..<(a.vertices.length / 44) { let q = raw + i * 44; func f(_ o: Int) -> Float { q.loadUnaligned(fromByteOffset: o, as: Float.self) }; if q.loadUnaligned(fromByteOffset: 40, as: UInt32.self) != 0 || f(4) < 0.12 || f(4) > 0.46 || abs(f(0)) > 0.34 { continue }
                let u = f(24) - floorf(f(24)), v = f(28) - floorf(f(28)); all += 1; if p[(min(n - 1, Int(v * Float(n))) * n + min(n - 1, Int(u * Float(n)))) * 4 + 2] > 128 { skin += 1 } }
        }
        let b = skin * 25 > all; shins[a.name] = b; return b
    }
    let device: MTLDevice, mats: CityMaterials, queue: MTLCommandQueue, folder: URL
    let person: MTLRenderPipelineState, hair: MTLRenderPipelineState, depth: MTLRenderPipelineState, write: MTLDepthStencilState
    let item: MTLRenderPipelineState, itemZ: MTLRenderPipelineState
    let shadow: MTLTexture, white: MTLTexture, black: MTLTexture, S: Int, full: Bool
    let msaa: MTLTexture, msaaZ: MTLTexture, hdr: MTLTexture

    init(device d: MTLDevice, folder f: URL, full whole: Bool) {
        device = d; folder = f; full = whole; let S = whole ? 1920 : 1152; self.S = S; mats = CityMaterials.shared(d); queue = d.makeCommandQueue()!
        let lib = mats.library
        func pipe(_ fs: Bool, cover: Bool = false, item: Bool = false) -> MTLRenderPipelineState {
            let p = MTLRenderPipelineDescriptor(); p.vertexFunction = lib.makeFunction(name: item ? (fs ? "itemVS" : "itemDepthVS") : fs ? "personVS" : "personDepthVS"); p.depthAttachmentPixelFormat = .depth32Float
            if fs { p.fragmentFunction = lib.makeFunction(name: item ? "sceneFS" : "personFS"); p.colorAttachments[0].pixelFormat = .rgba16Float; p.rasterSampleCount = 4; p.isAlphaToCoverageEnabled = cover }
            return try! d.makeRenderPipelineState(descriptor: p)
        }
        person = pipe(true); hair = pipe(true, cover: true); depth = pipe(false); item = pipe(true, item: true); itemZ = pipe(false, item: true)
        let z = MTLDepthStencilDescriptor(); z.depthCompareFunction = .less; z.isDepthWriteEnabled = true; write = d.makeDepthStencilState(descriptor: z)!
        func tex(_ f: MTLPixelFormat, _ n: Int, _ samples: Int = 1, slices: Int = 0, shared: Bool = false) -> MTLTexture {
            let t = MTLTextureDescriptor(); t.pixelFormat = f; t.width = n; t.height = n; t.usage = [.renderTarget, .shaderRead]; t.storageMode = shared ? .shared : .private
            if slices > 0 { t.textureType = .type2DArray; t.arrayLength = slices }; if samples > 1 { t.textureType = .type2DMultisample; t.sampleCount = samples }; return d.makeTexture(descriptor: t)!
        }
        shadow = tex(.depth32Float, 2048, slices: 3); msaa = tex(.rgba16Float, S, 4); msaaZ = tex(.depth32Float, S, 4); hdr = tex(.rgba16Float, S, shared: true)
        white = mats.solid(255, 255, 255, 255); black = mats.solid(0, 0, 0, 0)
    }

    // MARK: the sitter

    /// Small, smooth changes to the bones and flesh of a face: no two sitters are the same.
    private func reshape(_ a: CityAvatar, _ rng: inout SplitMix64) {
        func r(_ k: Float) -> Float { (rng.nextFloat() + rng.nextFloat() - 1) * k }
        let n = a.vertices.length / 44, raw = a.vertices.contents(); typealias V = SIMD3<Float>
        func pos(_ i: Int) -> V { let q = raw + i * 44; return V(q.loadUnaligned(fromByteOffset: 0, as: Float.self), q.loadUnaligned(fromByteOffset: 4, as: Float.self), q.loadUnaligned(fromByteOffset: 8, as: Float.self)) }
        func part(_ i: Int) -> UInt32 { (raw + i * 44).loadUnaligned(fromByteOffset: 40, as: UInt32.self) }
        var eye = V.zero, side = V.zero, c: Float = 0; for i in 0..<n where part(i) == 3 { let p = pos(i); eye += p; side += V(abs(p.x), p.y, p.z); c += 1 }; guard c > 0 else { return }; eye /= c; side /= c
        let k = a.height / 1.8, wide = r(0.075), jaw = r(0.13), long = r(0.085), chin = r(0.011), noseZ = r(0.008), noseY = r(0.006), noseW = r(0.26), brow = r(0.0045), bone = r(0.008), flesh = r(0.011), gap = r(0.0032), mouth = r(0.16), lip = r(0.0035), tilt = r(0.004), skull = r(0.05)
        func ss(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
        func move(_ p: V) -> V {
            let q = (p - V(0, eye.y, eye.z)) / k, x = abs(q.x), sg: Float = q.x < 0 ? -1 : 1, on = ss(-0.215, -0.135, q.y); if on <= 0 { return p }; var d = V.zero
            func g(_ at: V, _ w: Float) -> Float { let e = V(x, q.y, q.z) - at; return exp(-simd_dot(e, e) / (w * w)) }
            d.x += q.x * (wide + jaw * ss(-0.045, -0.095, q.y) + skull * ss(0.03, 0.09, q.y)); d.y += q.y < 0 ? q.y * long : 0
            d.z += chin * g(V(0, -0.105, 0.0), 0.035)
            let nose = g(V(0, -0.040, 0.035), 0.024); d.z += noseZ * nose; d.y += noseY * nose; d.x += q.x * noseW * g(V(0.012, -0.043, 0.022), 0.020)
            d.z += brow * g(V(0.028, 0.022, 0.012), 0.024); let ch = g(V(0.055, -0.030, -0.005), 0.030); d.x += sg * bone * ch; d.z += bone * 0.5 * ch
            let fl = g(V(0.046, -0.070, -0.010), 0.034); d.x += sg * flesh * fl; d.z += flesh * 0.4 * fl; d.x += sg * gap * g(V(0.032, 0, 0), 0.030)
            d.x += q.x * mouth * g(V(0.015, -0.072, 0.015), 0.024); d.z += lip * g(V(0, -0.072, 0.022), 0.015); d.x += tilt * ss(-0.02, -0.11, q.y) * 0.6
            return p + d * on * k
        }
        let eyes = [move(V(side.x, side.y, side.z)) - side, move(V(-side.x, side.y, side.z)) - V(-side.x, side.y, side.z)]
        for i in 0..<n { let p = pos(i); if p.y < eye.y - 0.25 { continue }; let v = part(i) == 3 ? p + eyes[p.x > 0 ? 0 : 1] : move(p); (raw + i * 44).storeBytes(of: v.x, toByteOffset: 0, as: Float.self); (raw + i * 44).storeBytes(of: v.y, toByteOffset: 4, as: Float.self); (raw + i * 44).storeBytes(of: v.z, toByteOffset: 8, as: Float.self) }
    }

    private var gear: [String: [Int]] = [:]
    /// The vertices of pens, badges, whistles and stethoscopes: small pieces of a scan that hang on the chest without being sewn to anything.
    private func trinkets(_ a: CityAvatar) -> [Int] {
        if let g = gear[a.name] { return g }
        let n = a.vertices.length / 44, raw = a.vertices.contents(), ix = a.indices.contents().assumingMemoryBound(to: UInt32.self); func f(_ i: Int, _ o: Int) -> Float { (raw + i * 44).loadUnaligned(fromByteOffset: o, as: Float.self) }
        var ids: [SIMD3<Int32>: Int] = [:], weld = [Int](), eye: Float = 0, c: Float = 0
        for i in 0..<n {
            let at = SIMD3(Int32((f(i, 0) * 10_000).rounded()), Int32((f(i, 4) * 10_000).rounded()), Int32((f(i, 8) * 10_000).rounded())), id = ids[at] ?? ids.count; ids[at] = id; weld.append(id)
            if (raw + i * 44).loadUnaligned(fromByteOffset: 40, as: UInt32.self) == 3 { eye += f(i, 4); c += 1 }
        }
        guard c > 0 else { return [] }; eye /= c; var up = Array(0..<ids.count); func root(_ x: Int) -> Int { var x = x; while up[x] != x { up[x] = up[up[x]]; x = up[x] }; return x }
        for s in a.lods.flatMap({ $0 }) { for t in stride(from: s[0], to: s[0] + s[1], by: 3) { let p = root(weld[Int(ix[t])]); up[root(weld[Int(ix[t + 1])])] = p; up[root(weld[Int(ix[t + 2])])] = p } }
        var pieces: [Int: [Int]] = [:]; for i in 0..<n { pieces[root(weld[i]), default: []].append(i) }
        let out = pieces.values.filter { m in let y = m.map { f($0, 4) }; return y.max()! < eye - 0.09 && y.min()! > eye - 0.60 && m.allSatisfy { abs(f($0, 0)) < 0.30 } }.flatMap { $0 }
        gear[a.name] = out; return out
    }

    /// Under the clothes of another age, what hangs on a uniform is tucked away inside the body.
    private func strip(_ a: CityAvatar, uniform: Bool) {
        let n = a.vertices.length / 44, raw = a.vertices.contents(); func f(_ i: Int, _ o: Int) -> Float { (raw + i * 44).loadUnaligned(fromByteOffset: o, as: Float.self) }; func part(_ i: Int) -> UInt32 { (raw + i * 44).loadUnaligned(fromByteOffset: 40, as: UInt32.self) }
        func hide(_ i: Int) { (raw + i * 44).storeBytes(of: Float(0), toByteOffset: 0, as: Float.self); (raw + i * 44).storeBytes(of: Float(-0.02), toByteOffset: 8, as: Float.self) }
        var eye: Float = 0, c: Float = 0; for i in 0..<n where part(i) == 3 { eye += f(i, 4); c += 1 }; guard c > 0 else { return }; let low = eye / c - (a.female && !uniform ? 0.44 : 0.29) * a.height / 1.8
        for i in 0..<n where part(i) == 2 && f(i, 4) < low { hide(i) }
        if uniform { trinkets(a).forEach(hide) }
    }

    private var hairTone: [String: Float] = [:]
    /// How bright the scanned hair is, so that it can be dyed.
    private func hairLight(_ name: String) -> Float {
        if let h = hairTone[name] { return h }; var out: Float = 0.012
        if let img = NSImage(contentsOf: folder.appendingPathComponent(name + "_hair.png")), let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil), let ctx = CGContext(data: nil, width: 128, height: 128, bitsPerComponent: 8, bytesPerRow: 512, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 128, height: 128)); let p = ctx.data!.assumingMemoryBound(to: UInt8.self); var s: Float = 0, w: Float = 0
            for i in 0..<(128 * 128) { let a = Float(p[i * 4 + 3]) / 255; if a > 0.6 { let c = (Float(p[i * 4]) * 0.2126 + Float(p[i * 4 + 1]) * 0.7152 + Float(p[i * 4 + 2]) * 0.0722) / 255 / a; s += powf(c, 2.2); w += 1 } }
            if w > 50 { out = max(0.004, s / w) }
        }
        hairTone[name] = out; return out
    }

    struct Order { var scan: String, era: Int, region: Int, seed: UInt64
        /// How grey the hair is; those at half or more are photographed as elders.
        var grey: Float { var r = SplitMix64(seed: seed ^ 0x6772_6579); return PortraitStudio.elderly.contains(scan) ? 0.75 + 0.25 * r.nextFloat() : r.nextFloat() < 0.28 ? 0.35 + 0.65 * r.nextFloat() : 0 }
        var elder: Bool { grey >= 0.5 }
    }

    /// One portrait as 8-bit RGBA, `size` pixels square; from head to foot it is `size` high and half as wide.
    func shoot(_ o: Order, size: Int) -> [UInt8]? {
        guard let a = CityAvatar(name: o.scan, materials: mats, folder: folder) else { print("no scan", o.scan); return nil }
        var rng = SplitMix64(seed: o.seed); func r(_ x: Float = 0, _ y: Float = 1) -> Float { x + (y - x) * rng.nextFloat() }
        let uniformed = PortraitStudio.uniformed.contains { o.scan.hasPrefix($0) }; if uniformed { _ = trinkets(a) }
        reshape(a, &rng)
        if o.era != 12 { strip(a, uniform: uniformed) }
        let place = PortraitStudio.regions[o.region]; var climate = place.climate; climate.era = o.era; if o.region == 0, r() < 0.4 { climate.temperature = 5 }; if o.era == 0 { climate.temperature = min(climate.temperature, 8); climate.latitude = 48; climate.biome = .temperateForest }      // sewn hides from neck to knee
        let robed = PortraitStudio.robed.contains(o.scan), uniform = PortraitStudio.uniformed.contains { o.scan.hasPrefix($0) }
        // Complexion and hair.
        let m = place.tone.lowerBound + (place.tone.upperBound - place.tone.lowerBound) * r(), want = CityWardrobe.skinTone(m), own = a.skinColor
        let skin = simd_clamp(want * SIMD3(r(0.95, 1.06), r(0.96, 1.03), r(0.94, 1.05)) / simd_max(own, SIMD3(repeating: 0.01)), SIMD3(repeating: 0.12), SIMD3(2.1, 2.2, 2.4))
        let grey = o.grey; var tone = SIMD3<Float>(0.012, 0.009, 0.007); if m < 0.30, o.region != 4 { let h = r(); tone = h < 0.24 ? SIMD3(0.26, 0.155, 0.068) : h < 0.55 ? SIMD3(0.075, 0.038, 0.018) : h < 0.64 ? SIMD3(0.19, 0.052, 0.017) : SIMD3(0.026, 0.015, 0.009) } else if m < 0.5, r() < 0.4 { tone = SIMD3(0.030, 0.017, 0.010) }
        tone = tone + (SIMD3(0.27, 0.262, 0.25) - tone) * grey; let scanned = hairLight(o.scan), limit: Float = PortraitStudio.modern.contains(o.scan) ? 1 : grey > 0.3 ? 5 : 1.6; var hairMul = tone / scanned * 0.9; let most = hairMul.max(); if most > limit { hairMul *= limit / most }; let dull = simd_dot(hairMul, SIMD3(0.3, 0.6, 0.1)); if most > limit { hairMul = simd_max(hairMul, SIMD3(repeating: dull * 0.6)) }
        // Clothes of the age.
        var look: CityFashion.Look?; if !robed { for _ in 0..<24 { look = CityFashion.look(era: o.era, female: a.female, child: false, headscarf: false, climate: climate, east: o.region == 4, rng: &rng)
            if var l = look { if l.wear.wrapOnly { look = nil; continue }; if l.wear.hat != .none, r() < 0.45 { l.wear.hat = .none }; if l.wear.hood, r() < 0.68 { l.wear.hood = false }; if PortraitStudio.bigHair.contains(o.scan) || PortraitStudio.modern.contains(o.scan) { l.wear.hat = .none; l.wear.hood = false }; if l.wear.shells.isEmpty, l.wear.hat == .none { look = nil }; if l.wear.hat == .furCap, r() < 0.65 { l.wear.hat = .none }; if [.cone, .straw, .turban, .bonnet].contains(l.wear.hat) { l.wear.hat = .none }; look = l }
            if look != nil || !uniform { break } } }
        if uniform, look == nil { return nil }
        if var l = look { let flesh = own * skin, y = simd_dot(flesh, SIMD3(0.3, 0.6, 0.1)), bare = (y + (flesh - y) * 0.70) * 1.12; if l.bareLegs { l.legs = bare; l.tight = true }; if l.bareArms { l.sleeve = bare }; l.bare = bare; look = l }
        // Dyes as they look indoors, a little worn.
        if var l = look { func worn(_ c: SIMD4<Float>) -> SIMD4<Float> { if c.w > 7 { return c }; let v = SIMD3(c.x, c.y, c.z), y = simd_dot(v, SIMD3(0.3, 0.6, 0.1)); return SIMD4((y + (v - y) * 0.80) * 0.55, c.w) }; l.main = worn(l.main); l.second = worn(l.second); l.trim = worn(l.trim); l.top = worn(l.top); look = l }
        if let l = look, l.wear.shells.isEmpty, uniform { return nil }
        let garment = look.flatMap { a.garment($0.wear, wait: true) ?? nil }

        // Sat still, head towards the camera.
        guard let clip = a.clips["Idle"] ?? a.clips["Look"] else { return nil }; let frame = clip.start + Int(r() * Float(clip.frames - 1))
        // What they carry has dice of its own, so that the face, the clothes and the pose are those of the portrait.
        var dice = SplitMix64(seed: o.seed ^ LeaderProp.mark); let prop = full ? LeaderProp.choose(era: o.era, female: a.female, &dice) : nil, arm = prop.flatMap { CityUmbrellaHold.arm(a, device: device, carry: $0.carry) }, palette = arm?.palette ?? a.palette
        let pal = palette.contents().assumingMemoryBound(to: SIMD4<Float>.self), b = (frame * a.bones + 5) * 3
        var eye = SIMD3<Float>.zero, c: Float = 0, top: Float = 0; let raw = a.vertices.contents()
        for i in 0..<(a.vertices.length / 44) { let q = raw + i * 44, part = q.loadUnaligned(fromByteOffset: 40, as: UInt32.self), p = SIMD3(q.loadUnaligned(fromByteOffset: 0, as: Float.self), q.loadUnaligned(fromByteOffset: 4, as: Float.self), q.loadUnaligned(fromByteOffset: 8, as: Float.self)); if part == 3 { eye += p; c += 1 }; if part == 1 || part == 2 { top = max(top, p.y) } }
        guard c > 0 else { return nil }; eye /= c; let e4 = SIMD4(eye, 1), at = SIMD3(simd_dot(pal[b], e4), simd_dot(pal[b + 1], e4), simd_dot(pal[b + 2], e4)), face = simd_normalize(SIMD3(pal[b].z, 0, pal[b + 2].z))
        let g = cityMetre, turn = r(0.06, 0.34) * (r() < 0.5 ? -1 : 1), yaw = atan2f(face.x, face.z) + turn; var out = SIMD3(sinf(yaw), r(-0.02, 0.07), cosf(yaw)); let hatted = look?.wear.hat != CityWear.Hat.none && look != nil, tall = look?.wear.hat == .topHat
        var span: Float = (tall ? 0.54 : hatted ? 0.42 : 0.365) * max(1, a.height / 1.8), aim = at + SIMD3(0, (tall ? 0.060 : hatted ? 0.012 : -0.020), 0)
        var things: (MTLBuffer, Int, MTLBuffer)?, foot: SIMD3<Float>?
        if let prop, let arm {
            let h = arm.hold(frame), verts = prop.build(grip: h.at.y, side: arm.side, rng: dice); var one = BattleItemInstance(m: simd_float4x4(diagonal: SIMD4(g, g, g, 1)) * prop.frame(h), color: SIMD4(0.2, 0.1, 0.05, 0), misc: .zero)
            things = (device.makeBuffer(bytes: verts, length: verts.count * 64)!, verts.count, device.makeBuffer(bytes: &one, length: MemoryLayout<BattleItemInstance>.stride)!); if prop.way == .planted || prop.way == .leaning { foot = SIMD3(h.at.x, 0, h.at.z) }
            if prop.way == .planted { top = max(top, h.at.y + (verts.map { $0.pos.y }.max() ?? 0)) }
        }
        if full { top = max(top, a.height + (tall ? 0.20 : hatted ? 0.10 : 0.03)); span = top + 0.17; aim = SIMD3(at.x, span / 2 - 0.095, at.z); out.y = 0.11 }
        let fov: Float = 17 * .pi / 180, dist = span / 2 / tanf(fov / 2), cam = aim + simd_normalize(out) * dist
        var u = CityUniforms(); u.viewProj = OrbitCamera.perspective(fovY: fov, aspect: 1, near: 0.2 * g, far: 12 * g) * OrbitCamera.lookAt(eye: cam * g, target: aim * g, up: SIMD3(0, 1, 0)); u.invViewProj = u.viewProj.inverse
        let across = simd_normalize(simd_cross(SIMD3(0, 1, 0), out)), key = simd_normalize(simd_normalize(out) * 0.72 + across * (turn > 0 ? -0.62 : 0.62) + SIMD3(0, 0.62, 0)), rim = simd_normalize(simd_normalize(out) * -0.62 + across * (turn > 0 ? 0.70 : -0.70) + SIMD3(0, 0.42, 0))
        func light(_ d: SIMD3<Float>, _ s: SIMD3<Float>, _ sky: SIMD3<Float>, _ ground: SIMD3<Float>) {
            let rot = OrbitCamera.lookAt(eye: .zero, target: -d, up: SIMD3(0, 1, 0)), q = rot * SIMD4((full ? aim : at) * g, 1), R = (full ? span * 0.60 : 0.62) * g, D = (full ? 2.6 : 1.6) * g, vp = cityOrtho(left: q.x - R, right: q.x + R, bottom: q.y - R, top: q.y + R, near: -q.z - D, far: -q.z + D) * rot
            u.shadow0 = vp; u.shadow1 = vp; u.shadow2 = vp; u.sunDir = SIMD4(d, 1); u.sunColor = SIMD4(s, 1); u.skyAmb = SIMD4(sky, 1); u.gndAmb = SIMD4(ground, 1); u.skyTop = SIMD4(sky * 0.5, 0); u.skyHorizon = SIMD4(sky * 0.6, 0)
        }
        u.camPos = SIMD4(cam * g, 1); u.params = SIMD4(0, 1, 0, 1); u.shadowP = SIMD4(1, 1 / 2048, -1, -1); u.gmap = SIMD4(0.5, 0, 0, 5); u.screen = SIMD4(Float(S), Float(S), 0.2 * g, 1)

        var it = CityPersonInstance(model: simd_float4x4(diagonal: SIMD4(g, g, g, 1)), skin: SIMD4(skin, a.skinLuminance), hair: SIMD4(hairMul, 1), cloth: .zero, cloth2: SIMD4(-1, -1, -1, 0.98), anim: SIMD4(Float(frame), Float(frame), 0, 0.12)), people: [CityPersonInstance] = []
        if let w = garment, let l = look {
            it.cover = w.cover; it.age.w = w.cut; if a.capped, w.cover.z > 1, w.cover.x > 0 { it.cover.z = 0.01 }; if l.tight { it.legs = w.legs }
            if !l.wear.shells.isEmpty { it.cloth = SIMD4(l.sleeve, 0.95 + ((l.bareArms ? 2 : 0) + (l.bareLegs ? 4 : barelegged(a) ? 8 : 0) + (o.scan.hasPrefix("Medical") || o.scan.hasPrefix("Gardener") ? 16 : 0) + (l.bareArms ? 32 : 0))); it.cloth2 = SIMD4(l.legs, l.split == nil ? w.cover.x + 0.12 : w.knee) }
            if l.wear.wrapOnly { it.cloth = SIMD4(l.bare, it.cloth.w) }
            people.append(it); it.cloth = l.main; it.cloth2 = l.second; it.skin = l.trim; it.hair = l.top; it.cover = l.over ?? l.second; it.legs = l.bib; it.age = SIMD4(l.bare, 9); people.append(it)
        } else { people.append(it) }
        let ib = device.makeBuffer(bytes: people, length: people.count * MemoryLayout<CityPersonInstance>.stride)!

        var sum = [SIMD4<Float>](repeating: .zero, count: S * S)
        for pass in 0..<2 {
            if pass == 0 { light(key, SIMD3(3.15, 2.86, 2.52), SIMD3(0.62, 0.68, 0.78), SIMD3(0.34, 0.30, 0.26)) } else { light(rim, SIMD3(1.55, 1.70, 1.95), SIMD3(repeating: 0), SIMD3(repeating: 0)) }
            let cmd = queue.makeCommandBuffer()!
            func draw(_ e: MTLRenderCommandEncoder, z: Bool) {
                var cascade: Int32 = 0, nb = UInt32(a.bones); e.setVertexBytes(&u, length: MemoryLayout<CityUniforms>.stride, index: 1); if z { e.setVertexBytes(&cascade, length: 4, index: 4) }; e.setVertexBuffer(palette, offset: 0, index: 2); e.setVertexBuffer(ib, offset: 0, index: 3); e.setVertexBytes(&nb, length: 4, index: 5); e.setVertexBuffer(a.vertices, offset: 0, index: 0)
                for p in 0..<3 { let q = a.lods[0][p]; if q[1] == 0 { continue }; e.setRenderPipelineState(z ? depth : p == 2 ? hair : person); e.drawIndexedPrimitives(type: .triangle, indexCount: q[1], indexType: .uint32, indexBuffer: a.indices, indexBufferOffset: q[0] * 4) }
                if let w = garment { e.setRenderPipelineState(z ? depth : person); e.setVertexBuffer(w.vertices, offset: 0, index: 0); let q = w.lods[0]; e.drawIndexedPrimitives(type: .triangle, indexCount: q.count, indexType: .uint32, indexBuffer: w.indices, indexBufferOffset: q.first * 4, instanceCount: 1, baseVertex: 0, baseInstance: 1) }
                if let t = things { e.setRenderPipelineState(z ? itemZ : item); e.setVertexBuffer(t.0, offset: 0, index: 0); e.setVertexBuffer(t.2, offset: 0, index: 3); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: t.1) }
            }
            for k in 0..<3 { let d = MTLRenderPassDescriptor(); d.depthAttachment.texture = shadow; d.depthAttachment.slice = k; d.depthAttachment.loadAction = .clear; d.depthAttachment.clearDepth = 1; d.depthAttachment.storeAction = .store; let e = cmd.makeRenderCommandEncoder(descriptor: d)!; e.setDepthStencilState(write); e.setDepthClipMode(.clamp); e.setDepthBias(0, slopeScale: 1.2, clamp: 0.01); draw(e, z: true); e.endEncoding() }
            let d = MTLRenderPassDescriptor(); d.colorAttachments[0].texture = msaa; d.colorAttachments[0].resolveTexture = hdr; d.colorAttachments[0].loadAction = .clear; d.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0); d.colorAttachments[0].storeAction = .multisampleResolve; d.depthAttachment.texture = msaaZ; d.depthAttachment.loadAction = .clear; d.depthAttachment.clearDepth = 1; d.depthAttachment.storeAction = .dontCare
            let e = cmd.makeRenderCommandEncoder(descriptor: d)!; e.setDepthStencilState(write); e.setFrontFacing(.counterClockwise); e.setFragmentBytes(&u, length: MemoryLayout<CityUniforms>.stride, index: 0); e.setFragmentBuffer(mats.layers, offset: 0, index: 1); e.setFragmentBuffer(ib, offset: 0, index: 3)
            for (i, t) in [mats.albedo, mats.normal, shadow, black, white, a.body, a.bodyN, a.head, a.headN, a.hair].enumerated() { e.setFragmentTexture(t, index: i) }; e.setFragmentTexture(a.bare, index: 12); e.setFragmentSamplerState(mats.sampler, index: 0); e.setFragmentSamplerState(mats.shadowSampler, index: 1); draw(e, z: false); e.endEncoding(); cmd.commit(); cmd.waitUntilCompleted()
            var px = [Float16](repeating: 0, count: S * S * 4); hdr.getBytes(&px, bytesPerRow: S * 8, from: MTLRegionMake2D(0, 0, S, S), mipmapLevel: 0)
            for i in 0..<(S * S) { let v = SIMD4(Float(px[i * 4]), Float(px[i * 4 + 1]), Float(px[i * 4 + 2]), Float(px[i * 4 + 3])); if pass == 0 { sum[i] = v } else { sum[i] += SIMD4(v.x, v.y, v.z, 0) } }
        }
        if full {      // the shade under the feet
            let fwd = simd_normalize(aim - cam), right = simd_normalize(simd_cross(fwd, SIMD3(0, 1, 0))), up = simd_cross(right, fwd), k = tanf(fov / 2), spots = [(SIMD3(at.x, 0, at.z) - face * 0.03, Float(0.27), Float(0.80))] + (foot.map { [($0, Float(0.045), Float(0.55))] } ?? [])
            return develop(sum, size: size, warm: r(), side: turn > 0 ? 1 : -1) { x, y in      // −1…1 across and up
                let d = fwd + right * (x * k) + up * (y * k); if d.y > -0.001 { return 1 }; let p = cam - d * (cam.y / d.y); var c: Float = 1
                for (o, w, s) in spots { let e = p - o; c *= 1 - s * expf(-simd_dot(e, e) / (w * w)) }; return c }
        }
        return develop(sum, size: size, warm: r(), side: turn > 0 ? 1 : -1)
    }

    /// A soft backdrop, film-like contrast and a fine downscale.
    private func develop(_ s: [SIMD4<Float>], size: Int, warm: Float, side: Float, floor: ((Float, Float) -> Float)? = nil) -> [UInt8] {
        let k = S / size, tints: [SIMD3<Float>] = [SIMD3(0.150, 0.125, 0.100), SIMD3(0.090, 0.110, 0.130), SIMD3(0.105, 0.120, 0.095), SIMD3(0.140, 0.105, 0.095), SIMD3(0.110, 0.108, 0.118)], back = tints[min(4, Int(warm * 5))], W = full ? size / 2 : size, x0 = (size - W) / 2 * k; var out = [UInt8](repeating: 255, count: W * size * 4)
        func aces(_ x: SIMD3<Float>) -> SIMD3<Float> { simd_clamp((x * (x * 2.51 + 0.03)) / (x * (x * 2.43 + 0.59) + 0.14), .zero, .one) }
        for y in 0..<size { for x in 0..<W {
            let fx = (Float(x) + 0.5) / Float(W), fy = (Float(y) + 0.5) / Float(size), e = SIMD2(fx - 0.5 - 0.10 * side, fy - 0.42), glow = expf(-simd_dot(e, e) * (full ? 3.2 : 5.0)), bg = back * (0.55 + 3.4 * glow) * (floor?((fx * 2 - 1) * 0.5, 1 - fy * 2) ?? 1); var c = SIMD3<Float>.zero
            for j in 0..<k { for i in 0..<k { let v = s[(y * k + j) * S + x0 + x * k + i]; c += aces((simd_min(SIMD3(v.x, v.y, v.z), SIMD3(repeating: 6)) + bg * (1 - min(1, v.w))) * 0.42) } }
            c /= Float(k * k); let l = simd_dot(c, SIMD3(0.2126, 0.7152, 0.0722)); c = simd_clamp(l + (c - l) * 0.94, .zero, .one)
            for q in 0..<3 { let v = c[q] < 0.0031308 ? c[q] * 12.92 : 1.055 * powf(c[q], 1 / 2.4) - 0.055; out[(y * W + x) * 4 + q] = UInt8(min(255, max(0, v * 255 + 0.5))) }
        } }
        return out
    }

    // MARK: the session

    private func image(_ px: [UInt8], _ w: Int, _ h: Int) -> CGImage { var p = px; return CGContext(data: &p, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage()! }
    private func save(_ i: CGImage, _ url: URL, jpeg: Bool) { let b = NSBitmapImageRep(cgImage: i); try! b.representation(using: jpeg ? .jpeg : .png, properties: jpeg ? [.compressionFactor: 0.84] : [:])!.write(to: url) }

    private func saveCompact(_ i: CGImage, _ url: URL) { if let d = CGImageDestinationCreateWithURL(url as CFURL, "public.heic" as CFString, 1, nil) { CGImageDestinationAddImage(d, i, [kCGImageDestinationLossyCompressionQuality: 0.62] as CFDictionary); CGImageDestinationFinalize(d) } }

    func run(_ o: [String: String]) {
        let all = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".wsp") }.map { String($0.dropLast(4)) }.filter { !$0.contains("Child") && !$0.contains("Horse") && !$0.hasPrefix("Military") && !PortraitStudio.unfit.contains($0) }.sorted(), size = Int(o["size"] ?? "") ?? (full ? 960 : 256)
        if let sheet = o["sheet"] {
            let era = Int(o["era"] ?? "") ?? 3, names = o["scan"].map { $0.split(separator: ",").map(String.init) } ?? all, region = o["region"].flatMap(Int.init), n = Int(o["times"] ?? "") ?? 1; var orders: [Order] = []
            for s in names { for t in 0..<n { let reg = region ?? 0; if !PortraitStudio.sits(s, era: o["eras"] != nil ? t % 14 : era, region: reg) { continue }; orders.append(Order(scan: s, era: o["eras"] != nil ? t % 14 : era, region: reg, seed: UInt64(t + 1) &* 977 ^ seedFromName(s))) } }
            draw(orders, size: size, cols: Int(o["cols"] ?? "") ?? 8, to: sheet); return
        }
        guard let out = o["out"] else { return }; try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        let each = Int(o["each"] ?? "") ?? 14, part = (o["part"] ?? "0/1").split(separator: "/").compactMap { Int($0) }; let t0 = Date(), only = o["only"]?.split(separator: ",").map(String.init); var done = 0
        for (i, x) in plan(all, each: each).enumerated() where i % part[1] == part[0] && (only.map { $0.contains { x.file.contains($0) } } ?? true) { autoreleasepool { if let px = shoot(x.order, size: size) { if full { saveCompact(image(px, size / 2, size), URL(fileURLWithPath: out).appendingPathComponent(x.file.replacingOccurrences(of: ".jpg", with: ".heic"))) } else { save(image(px, size, size), URL(fileURLWithPath: out).appendingPathComponent(x.file), jpeg: true) }; done += 1 } else { print("failed", x.file, x.order.scan) } } }
        print("portraits", done, String(format: "%.0f s", Date().timeIntervalSince(t0)))
    }

    /// Who sits for which portrait: in every age and region the faces that fit it best, each as rarely as possible.
    private func plan(_ all: [String], each: Int) -> [(file: String, order: Order)] {
        var out: [(String, Order)] = [], tone: [String: Float] = [:]
        for n in all { guard let d = try? Data(contentsOf: folder.appendingPathComponent(n + ".wsp"), options: .mappedIfSafe) else { continue }; let k = Int(d.subdata(in: 4..<8).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }); if let j = try? JSONSerialization.jsonObject(with: d.subdata(in: 8..<(8 + k))) as? [String: Any], let s = j["skin"] as? [Double] {
            let want = Float(s[0] * 0.2126 + s[1] * 0.7152 + s[2] * 0.0722); var best: Float = 9; for i in 0...60 { let m = Float(i) / 60, c = CityWardrobe.skinTone(m), e = abs(logf(simd_dot(c, SIMD3(0.2126, 0.7152, 0.0722)) / want)); if e < best { best = e; tone[n] = m } } } }
        for era in 0..<14 { for female in [false, true] {
            var used: [String: Int] = [:]
            for (ri, reg) in PortraitStudio.regions.enumerated().sorted(by: { [4: 0, 3: 1, 2: 2, 0: 3, 1: 4][$0.offset]! < [4: 0, 3: 1, 2: 2, 0: 3, 1: 4][$1.offset]! }) {
                var here: Set<String> = []; let mid = (reg.tone.lowerBound + reg.tone.upperBound) / 2
                for k in 0..<each {
                    let seed = LeaderProp.seed(era: era, region: ri, female: female, number: k); var rng = SplitMix64(seed: seed), best: (Float, String)?
                    for n in all where n.contains("Female") == female && !here.contains(n) {
                        if !PortraitStudio.sits(n, era: era, region: ri) { continue }
                        let east = PortraitStudio.eastern.contains(n); var w = -abs((tone[n] ?? 0.3) - mid) * 3.2 - Float(used[n] ?? 0) * 0.55 + rng.nextFloat() * 0.5; if PortraitStudio.robed.contains(n) { w += 0.9 }; if PortraitStudio.fair.contains(n) { w -= ri == 0 ? 0 : ri == 1 ? 0.5 : 2.6 }; if ri == 4 { w += east ? 1.6 : 0 } else if east { w -= 1.2 }
                        if best == nil || w > best!.0 { best = (w, n) }
                    }
                    guard let b = best else { continue }; here.insert(b.1); used[b.1, default: 0] += 1
                    let order = Order(scan: b.1, era: era, region: ri, seed: seed); out.append((String(format: "%02d_%@_%@%02d%@.jpg", era, reg.key, female ? "f" : "m", k, order.elder ? "e" : ""), order))
                }
            } } }
        return out
    }

    private func draw(_ orders: [Order], size: Int, cols: Int, to file: String) {
        let rows = (orders.count + cols - 1) / cols, W = cols * size, H = rows * (size + 14); let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!; let t0 = Date()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        for (i, o) in orders.enumerated() { autoreleasepool { let x = i % cols * size, y = H - (i / cols + 1) * (size + 14); if let px = shoot(o, size: size) { ctx.draw(image(px, size, size), in: CGRect(x: x, y: y + 14, width: size, height: size)) }; (o.scan as NSString).draw(at: NSPoint(x: x + 3, y: y), withAttributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.yellow]) } }
        save(ctx.makeImage()!, URL(fileURLWithPath: file), jpeg: file.hasSuffix("jpg")); print(orders.count, String(format: "in %.1f s", Date().timeIntervalSince(t0)))
    }
}
