import Foundation
import QuartzCore
import Metal
import simd

// MARK: - Scanned, motion-captured people

struct CityPersonInstance {
    var model: simd_float4x4
    var skin: SIMD4<Float>
    var hair: SIMD4<Float>
    var cloth: SIMD4<Float>
    var cloth2: SIMD4<Float>
    var anim: SIMD4<Float>
    /// What period clothes hide of the scan (see `CityGarment.cover`); zero = nothing.
    var cover = SIMD4<Float>.zero
    /// Where the lower legs are, to draw loose trousers in to hose or stockings; zero = as scanned.
    var legs = SIMD4<Float>.zero
    /// What the years have done: how grey, how lined (0…1), and a seed.
    var age = SIMD4<Float>.zero
}

/// One scanned person: mesh, bone palettes of every motion and skin/cloth textures.
final class CityAvatar {
    struct Clip: Decodable { var name: String, start: Int, frames: Int, seconds: Float, stride: Float, hit: Float? }
    private struct Header: Decodable {
        var name: String, female: Bool, height: Float, bones: Int, fps: Float, vertices: Int, indices: Int
        var lods: [[[Int]]], clips: [Clip], frames: Int, skin: [Float], bodySkin: [Float], hasHair: Bool
    }
    let name: String, female: Bool, height: Float, bones: Int
    let lods: [[[Int]]]
    var clips: [String: Clip]
    let skinLuminance: Float, skinColor: SIMD3<Float>
    let clothLuminance: Float
    let vertices: MTLBuffer, indices: MTLBuffer
    var palette: MTLBuffer
    /// Where hands, head, chest and hips are in every battle motion (3×4 matrices, five per frame), from `trackStart` on.
    var tracks: [SIMD4<Float>] = [], trackStart = 0
    /// Working motions follow the everyday ones from `workStart` on, with where the tool (first) and the load (second) are in every frame.
    private(set) var workStart = Int.max
    var held: [SIMD4<Float>] = [], headRest = SIMD3<Float>.zero, joints: [SIMD3<Float>] = []
    private var struck: [String: [Float]] = [:]
    private let device: MTLDevice, wearLock = NSLock()
    private var wears: [CityWear: CityGarment?] = [:], asked: Set<CityWear> = []
    private var hold: CityUmbrellaHold??, holdAsked = false
    private var near: [Bool: CityCloseUp?] = [:], nearAsked: Set<Bool> = [], askedClose: Set<CityWear> = []
    private var beards: [Int: CityGarment?] = [:], beardAsked: Set<Int> = []
    private lazy var tailor = CityTailor(self)
    private static let timing = ProcessInfo.processInfo.environment["WS_TAILOR"] != nil
    private static let tailoring = DispatchQueue(label: "worldsim.city.tailor", qos: .userInitiated)
    let body: MTLTexture, bodyN: MTLTexture, head: MTLTexture, headN: MTLTexture, hair: MTLTexture, bare: MTLTexture

    init?(name: String, materials: CityMaterials, motions: Bool = false, folder: URL? = nil) {
        let dir = folder ?? CityMaterials.root.appendingPathComponent("People")
        guard let data = try? Data(contentsOf: dir.appendingPathComponent(name + ".wsp"), options: .mappedIfSafe), data.count > 8,
              data.prefix(4) == Data("WSP1".utf8) else { return nil }
        let n = Int(data.subdata(in: 4..<8).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
        guard data.count >= 8 + n, let h = try? JSONDecoder().decode(Header.self, from: data.subdata(in: 8..<(8 + n))) else { return nil }
        let vb = h.vertices * 44, ib = h.indices * 4, pb = h.frames * h.bones * 48
        guard data.count >= 8 + n + vb + ib + pb else { return nil }
        func buffer(_ off: Int, _ len: Int) -> MTLBuffer? {
            data.withUnsafeBytes { materials.device.makeBuffer(bytes: $0.baseAddress! + 8 + n + off, length: len, options: .storageModeShared) }
        }
        guard let v = buffer(0, vb), let i = buffer(vb, ib), let p = buffer(vb + ib, pb) else { return nil }
        device = materials.device; self.name = name; female = h.female; height = h.height; bones = h.bones; lods = h.lods
        clips = Dictionary(uniqueKeysWithValues: h.clips.map { ($0.name, $0) })
        skinColor = SIMD3(h.skin[0], h.skin[1], h.skin[2])
        skinLuminance = h.skin[0] * 0.2126 + h.skin[1] * 0.7152 + h.skin[2] * 0.0722
        clothLuminance = CityAvatar.look[name]?.clothLum ?? CityAvatar.soldiers[name]?.clothLum ?? 0.12
        vertices = v; indices = i; palette = p
        func tex(_ s: String, _ srgb: Bool, _ size: Int) -> MTLTexture? { materials.texture(dir.appendingPathComponent(name + s), srgb: srgb, size: size) }
        guard let b = tex("_body.jpg", true, 2048), let bn = tex("_bodyn.jpg", false, 1024),
              let hd = tex("_head.jpg", true, 2048), let hn = tex("_headn.jpg", false, 1024) else { return nil }
        body = b; bodyN = bn; head = hd; headN = hn
        bare = materials.texture(CityMaterials.root.appendingPathComponent(h.female ? "skin_female.jpg" : "skin_male.jpg"), srgb: false, size: 2048) ?? materials.solid(180, 180, 180, 255)
        hair = tex("_hair.png", true, 1024) ?? materials.solid(0, 0, 0, 0)
        if motions { addMotions(dir.appendingPathComponent(name + ".wsa"), frames: h.frames, device: materials.device); addYielding(dir.appendingPathComponent(name + ".wsw")) } else { addWork(dir.appendingPathComponent(name + ".wsw"), frames: h.frames); addRites(frames: max(h.frames, palette.length / (bones * 48)), child: workStart == .max) }
    }

    private struct Work: Decodable { var bones: Int, frames: Int, parents: [Int], rest: [Float], clips: [Clip] }
    /// Hoeing, hammering, weaving, carrying: stored as joint turns and laid out as bone matrices here.
    private func addWork(_ url: URL, frames base: Int) {
        guard let d = try? Data(contentsOf: url, options: .mappedIfSafe), d.count > 8, d.prefix(4) == Data("WSW1".utf8) else { return }
        let n = Int(d.subdata(in: 4..<8).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }), size = 12 + bones * 8 + 56
        guard d.count >= 8 + n, let w = try? JSONDecoder().decode(Work.self, from: d.subdata(in: 8..<(8 + n))), w.bones == bones, w.parents.count == bones, w.rest.count == bones * 3, d.count >= 8 + n + w.frames * size, zip(w.parents.indices, w.parents).allSatisfy({ $1 < $0 }),
              w.clips.allSatisfy({ $0.start >= 0 && $0.frames > 0 && $0.start + $0.frames <= w.frames }), let p = device.makeBuffer(length: (base + w.frames) * bones * 48, options: .storageModeShared) else { return }
        memcpy(p.contents(), palette.contents(), base * bones * 48)
        let rest = (0..<bones).map { SIMD3(w.rest[$0 * 3], w.rest[$0 * 3 + 1], w.rest[$0 * 3 + 2]) }, rows = p.contents().bindMemory(to: SIMD4<Float>.self, capacity: (base + w.frames) * bones * 3); held = [SIMD4<Float>](repeating: .zero, count: w.frames * 4)
        d.withUnsafeBytes { raw in
            var turn = [simd_float3x3](repeating: matrix_identity_float3x3, count: bones), at = [SIMD3<Float>](repeating: .zero, count: bones)
            for f in 0..<w.frames { let o = 8 + n + f * size; func x(_ i: Int) -> Float { raw.loadUnaligned(fromByteOffset: o + i, as: Float.self) }
                for b in 0..<bones { let k = o + 12 + b * 8; func q(_ i: Int) -> Float { Float(raw.loadUnaligned(fromByteOffset: k + i * 2, as: Int16.self)) }
                    turn[b] = simd_float3x3(simd_normalize(simd_quatf(ix: q(0), iy: q(1), iz: q(2), r: q(3)))); let u = w.parents[b]; at[b] = u < 0 ? SIMD3(x(0), x(4), x(8)) : at[u] + turn[u] * (rest[b] - rest[u])
                    let t = at[b] - turn[b] * rest[b], m = turn[b], r = ((base + f) * bones + b) * 3; for i in 0..<3 { rows[r + i] = SIMD4(m[0][i], m[1][i], m[2][i], t[i]) } }
                for s in 0..<2 { let i = 12 + bones * 8 + s * 28; held[f * 4 + s * 2] = SIMD4(x(i), x(i + 4), x(i + 8), 1); held[f * 4 + s * 2 + 1] = SIMD4(x(i + 12), x(i + 16), x(i + 20), x(i + 24)) }
            }
        }
        palette = p; workStart = base; headRest = rest[5]; joints = rest; for var c in w.clips { c.start += base; clips[c.name] = c }
    }
    /// Where the hands hold something in a working motion, between two frames: slot 0 the tool, slot 1 the load.
    func hold(_ slot: Int, _ a: Int, _ b: Int, _ t: Float) -> simd_float4x4? {
        guard a >= workStart, b >= workStart else { return nil }; let i = (a - workStart) * 4 + slot * 2, j = (b - workStart) * 4 + slot * 2; guard j + 1 < held.count, i + 1 < held.count, simd_length_squared(held[i + 1]) > 0.5, simd_length_squared(held[j + 1]) > 0.5 else { return nil }
        let q = simd_slerp(simd_quatf(vector: held[i + 1]), simd_quatf(vector: held[j + 1]), t), p = held[i] + (held[j] - held[i]) * t; var m = simd_float4x4(q); m.columns.3 = SIMD4(p.x, p.y, p.z, 1); return m
    }
    /// The moments of a motion (0…1) that make a sound: a foot coming down, or a tool striking home.
    func beats(_ name: String) -> [Float] {
        if let b = struck[name] { return b }; guard let c = clips[name], c.frames > 3, !joints.isEmpty else { return [] }; var out: [Float] = []
        func lows(_ y: [Float], deep: Float) -> [Int] {      // where the curve comes down to its lowest after having been well up
            guard let lo = y.min(), let hi = y.max(), hi - lo > deep else { return [] }; let n = y.count, k = hi - lo, top = y.firstIndex(of: hi)!; var hit: [Int] = [], up = true
            for i in 1...n { let j = (top + i) % n; if y[j] > lo + k * 0.5 { up = true } else if up, y[j] < lo + k * 0.22, y[(j + 1) % n] >= y[j] - k * 0.03 { hit.append(j); up = false } }; return hit
        }
        if name.hasPrefix("Walk") || name == "Run" {
            let r = palette.contents().assumingMemoryBound(to: SIMD4<Float>.self)
            for side in [Float(-1), 1] { guard let b = joints.indices.filter({ joints[$0].x * side > 0.02 }).min(by: { joints[$0].y < joints[$1].y }) else { continue }
                out += lows((0..<c.frames).map { simd_dot(r[((c.start + $0) * bones + b) * 3 + 1], SIMD4(joints[b], 1)) }, deep: 0.02).map { Float($0) / Float(c.frames) } }
        } else if let _ = hold(0, c.start, c.start, 0) {
            let tip = (0..<c.frames).map { f -> SIMD3<Float> in let m = hold(0, c.start + f, c.start + f, 0) ?? matrix_identity_float4x4, p = m * SIMD4(0, 0.45, 0, 1); return SIMD3(p.x, p.y, p.z) }
            out = lows(tip.map(\.y), deep: 0.10).map { Float($0) / Float(c.frames) }; if out.isEmpty { out = lows(tip.map { -$0.z }, deep: 0.05).map { Float($0) / Float(c.frames) } }      // a stroke away from the body
        }
        struck[name] = out.sorted(); return struck[name]!
    }
    /// The head of a frame of any motion, for what is worn on it.
    func headFrame(_ a: Int, _ b: Int, _ t: Float) -> simd_float4x4? {
        guard workStart != Int.max else { return nil }; let r = palette.contents().assumingMemoryBound(to: SIMD4<Float>.self), i = (a * bones + 5) * 3, j = (b * bones + 5) * 3
        let k = (0..<3).map { r[i + $0] + (r[j + $0] - r[i + $0]) * t }, h = SIMD4(headRest, 1); return simd_float4x4(rows: [SIMD4(k[0].x, k[0].y, k[0].z, simd_dot(k[0], h)), SIMD4(k[1].x, k[1].y, k[1].z, simd_dot(k[1], h)), SIMD4(k[2].x, k[2].y, k[2].z, simd_dot(k[2], h)), SIMD4(0, 0, 0, 1)])
    }

    /// Scans whose cap is part of the hair: under period clothes it comes off.
    var capped: Bool { ["Wood_Male_01", "Male_Adult_18", "Delivery_Male_01"].contains(name) }
    /// The clothes of `w` cut to this body. `nil` while they are being made; `.some(nil)` when this scan cannot wear them.
    func garment(_ w: CityWear, wait: Bool) -> CityGarment?? {
        wearLock.lock(); let done = wears[w], first = done == nil && !asked.contains(w); if first { asked.insert(w) }; wearLock.unlock()
        if let done { return .some(done) }
        let work = { [self] in let g = tailor.flatMap { CityGarment($0.make(w), device: device) }; wearLock.lock(); wears[w] = .some(g); wearLock.unlock() }
        if wait { Self.tailoring.sync(execute: work); wearLock.lock(); defer { wearLock.unlock() }; return wears[w] }
        if first { Self.tailoring.async(execute: work) }
        return nil
    }

    /// The finer body, and the finer clothes, for someone the camera is close to. `nil` while they are being made.
    func closeUp(bareArms b: Bool, wait: Bool) -> CityCloseUp? {
        wearLock.lock(); let done = near[b], first = done == nil && nearAsked.insert(b).inserted; wearLock.unlock(); if let done { return done }
        let work = { [self] in let c = CityCloseUp(self, device: device, bareArms: b ? tailor : nil); wearLock.lock(); near[b] = .some(c); wearLock.unlock() }
        if wait { if first { Self.tailoring.sync(execute: work) }; wearLock.lock(); defer { wearLock.unlock() }; return near[b] ?? nil }
        if first { Self.tailoring.async(execute: work) }
        return nil
    }
    func closeUp(_ g: CityGarment, _ w: CityWear, wait: Bool) -> Bool {
        wearLock.lock(); let done = g.close != nil, first = !askedClose.contains(w); if first { askedClose.insert(w) }; wearLock.unlock(); if done { return true }
        let work = { [self] in let t0 = CACurrentMediaTime(), c = tailor.flatMap { CityGarment($0.make(w, close: true), device: device) }; if Self.timing { print(name, "close clothes", Int((CACurrentMediaTime() - t0) * 1000), "ms", (c?.lods.first?.count ?? 0) / 3, "triangles") }; wearLock.lock(); g.close = c; wearLock.unlock() }
        if first { if wait { Self.tailoring.sync(execute: work); return g.close != nil }; Self.tailoring.async(execute: work) }
        return false
    }

    /// A beard for this face; `nil` while it is being made.
    func beard(_ b: CityBeard, close: Bool, wait: Bool) -> CityGarment? {
        let k = b.rawValue * 2 + (close ? 1 : 0); wearLock.lock(); let done = beards[k], first = done == nil && beardAsked.insert(k).inserted; wearLock.unlock(); if let done { return done }
        let work = { [self] in let t0 = CACurrentMediaTime(), g = b.make(self, device: device, close: close); if Self.timing { print(name, "beard", b, close ? "close" : "", Int((CACurrentMediaTime() - t0) * 1000), "ms", g?.lods.map { $0.count / 3 } ?? []) }; wearLock.lock(); beards[k] = .some(g); wearLock.unlock() }
        if wait { if first { Self.tailoring.sync(execute: work) }; wearLock.lock(); defer { wearLock.unlock() }; return beards[k] ?? nil }
        if first { Self.tailoring.async(execute: work) }
        return nil
    }

    /// The arm and the umbrellas of someone out in the rain; `nil` while they are being made or when this scan cannot hold one.
    func umbrellas(wait: Bool) -> CityUmbrellaHold? {
        wearLock.lock(); let done = hold, first = done == nil && !holdAsked; if first { holdAsked = true }; wearLock.unlock(); if let done { return done }
        let work = { [self] in let h = CityUmbrellaHold(self, device: device); wearLock.lock(); hold = .some(h); wearLock.unlock() }
        if wait { if first { work() }; wearLock.lock(); defer { wearLock.unlock() }; return hold ?? nil }
        if first { Self.tailoring.async(execute: work) }
        return nil
    }

    private struct Motions: Decodable { var bones: Int, frames: Int, clips: [Clip] }
    /// Marching, fighting and falling, kept apart from the everyday motions so that only battles load them.
    private func addMotions(_ url: URL, frames base: Int, device: MTLDevice) {
        guard let d = try? Data(contentsOf: url, options: .mappedIfSafe), d.count > 8, d.prefix(4) == Data("WSA1".utf8) else { return }
        let n = Int(d.subdata(in: 4..<8).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
        guard d.count >= 8 + n, let m = try? JSONDecoder().decode(Motions.self, from: d.subdata(in: 8..<(8 + n))), m.bones == bones else { return }
        let old = base * bones * 48, new = m.frames * bones * 48, items = m.frames * 5 * 48
        guard d.count >= 8 + n + new + items, let p = device.makeBuffer(length: old + new, options: .storageModeShared) else { return }
        memcpy(p.contents(), palette.contents(), old)
        tracks = [SIMD4<Float>](repeating: .zero, count: m.frames * 15)
        d.withUnsafeBytes { q in memcpy(p.contents() + old, q.baseAddress! + 8 + n, new); _ = tracks.withUnsafeMutableBytes { memcpy($0.baseAddress!, q.baseAddress! + 8 + n + new, items) } }
        palette = p; trackStart = base
        for var c in m.clips { c.start += base; clips[c.name] = c }
    }

    /// Mean luminance of each scan's clothes (needed to dye them) and what it can be cast as.
    struct Look { var clothLum: Float; var tags: String; var hair: Float = 0.01 }
    /// Tags: b business, c casual, w worker, l light clothes, y child, k coat or knitwear, r robe or long dress, h head covered, e East Asian features, o elderly.
    static let look: [String: Look] = [
        "Business_Female_01": Look(clothLum: 0.060, tags: "bk"), "Business_Male_02": Look(clothLum: 0.042, tags: "bke"), "Business_Male_05": Look(clothLum: 0.026, tags: "bk"),
        "Delivery_Male_01": Look(clothLum: 0.071, tags: "wkh"), "Female_Adult_01": Look(clothLum: 0.155, tags: "cl", hair: 0.20), "Female_Adult_02": Look(clothLum: 0.294, tags: "ck"),
        "Female_Adult_04": Look(clothLum: 0.066, tags: "ck", hair: 0.33), "Female_Adult_05": Look(clothLum: 0.244, tags: "cke"), "Female_Adult_06": Look(clothLum: 0.104, tags: "rh", hair: 0.66),
        "Female_Adult_07": Look(clothLum: 0.051, tags: "ck"), "Female_Adult_08": Look(clothLum: 0.152, tags: "cl", hair: 0.018), "Female_Adult_09": Look(clothLum: 0.073, tags: "ck", hair: 0.036),
        "Female_Adult_10": Look(clothLum: 0.026, tags: "rh", hair: 0.006), "Female_Adult_12": Look(clothLum: 0.086, tags: "cle", hair: 0.016), "Female_Adult_15": Look(clothLum: 0.066, tags: "crk", hair: 0.055),
        "Female_Adult_17": Look(clothLum: 0.253, tags: "cl", hair: 0.19), "Female_Party_02": Look(clothLum: 0.102, tags: "cl"), "Gardener_Male_01": Look(clothLum: 0.056, tags: "wko"),
        "Male_Adult_02": Look(clothLum: 0.177, tags: "ck"), "Male_Adult_03": Look(clothLum: 0.050, tags: "bko", hair: 0.15), "Male_Adult_04": Look(clothLum: 0.058, tags: "ck"),
        "Male_Adult_05": Look(clothLum: 0.129, tags: "wko"), "Male_Adult_08": Look(clothLum: 0.190, tags: "cl", hair: 0.018), "Male_Adult_10": Look(clothLum: 0.060, tags: "cke"),
        "Male_Adult_12": Look(clothLum: 0.120, tags: "ck"), "Male_Adult_15": Look(clothLum: 0.460, tags: "rlh"), "Male_Adult_18": Look(clothLum: 0.097, tags: "ckh"),
        "Female_Child_01": Look(clothLum: 0.282, tags: "y"), "Female_Child_02": Look(clothLum: 0.079, tags: "yh"), "Male_Child_01": Look(clothLum: 0.100, tags: "y"), "Male_Child_02": Look(clothLum: 0.086, tags: "y"),
        "Male_Adult_19": Look(clothLum: 0.458, tags: "rh", hair: 0.5), "Male_Adult_21": Look(clothLum: 0.478, tags: "rh", hair: 0.5), "Wood_Male_01": Look(clothLum: 0.191, tags: "wl")
    ]
    /// Skin colour of the neck, where the bare body begins (linear); kept near that of the face where the scan is in shadow.
    static let neckSkin: [String: SIMD3<Float>] = [
        "Business_Female_01": SIMD3(0.321, 0.133, 0.053), "Business_Male_02": SIMD3(0.497, 0.260, 0.137), "Business_Male_05": SIMD3(0.296, 0.122, 0.060),
        "Delivery_Male_01": SIMD3(0.283, 0.117, 0.068), "Female_Adult_01": SIMD3(0.497, 0.250, 0.141), "Female_Adult_02": SIMD3(0.266, 0.220, 0.196),
        "Female_Adult_04": SIMD3(0.562, 0.294, 0.174), "Female_Adult_05": SIMD3(0.461, 0.219, 0.117), "Female_Adult_06": SIMD3(0.459, 0.195, 0.106),
        "Female_Adult_07": SIMD3(0.533, 0.223, 0.123), "Female_Adult_08": SIMD3(0.518, 0.256, 0.144), "Female_Adult_09": SIMD3(0.462, 0.209, 0.111),
        "Female_Adult_10": SIMD3(0.474, 0.223, 0.107), "Female_Adult_12": SIMD3(0.404, 0.224, 0.134), "Female_Adult_15": SIMD3(0.283, 0.195, 0.144),
        "Female_Adult_17": SIMD3(0.558, 0.296, 0.165), "Female_Child_01": SIMD3(0.468, 0.205, 0.106), "Female_Child_02": SIMD3(0.555, 0.246, 0.112),
        "Female_Party_02": SIMD3(0.520, 0.260, 0.087), "Gardener_Male_01": SIMD3(0.280, 0.149, 0.085), "Male_Adult_02": SIMD3(0.483, 0.262, 0.148),
        "Male_Adult_03": SIMD3(0.445, 0.160, 0.096), "Male_Adult_04": SIMD3(0.225, 0.097, 0.047), "Male_Adult_05": SIMD3(0.243, 0.137, 0.086),
        "Male_Adult_08": SIMD3(0.411, 0.195, 0.105), "Male_Adult_10": SIMD3(0.356, 0.154, 0.055), "Male_Adult_12": SIMD3(0.074, 0.031, 0.017),
        "Male_Adult_15": SIMD3(0.222, 0.100, 0.038), "Male_Adult_18": SIMD3(0.056, 0.020, 0.013), "Male_Adult_19": SIMD3(0.220, 0.109, 0.068),
        "Male_Adult_21": SIMD3(0.291, 0.139, 0.075), "Male_Child_01": SIMD3(0.509, 0.212, 0.125), "Male_Child_02": SIMD3(0.091, 0.037, 0.021),
        "Wood_Male_01": SIMD3(0.178, 0.076, 0.027)
    ]
    /// Average facial skin colour of each scan (linear).
    static let skin: [String: SIMD3<Float>] = [
        "Business_Female_01": SIMD3(0.456, 0.195, 0.080), "Business_Male_02": SIMD3(0.494, 0.209, 0.117), "Business_Male_05": SIMD3(0.321, 0.130, 0.065),
        "Delivery_Male_01": SIMD3(0.312, 0.107, 0.065), "Female_Adult_01": SIMD3(0.536, 0.246, 0.144), "Female_Adult_02": SIMD3(0.456, 0.181, 0.107),
        "Female_Adult_04": SIMD3(0.543, 0.240, 0.150), "Female_Adult_05": SIMD3(0.429, 0.181, 0.109), "Female_Adult_06": SIMD3(0.459, 0.195, 0.106),
        "Female_Adult_07": SIMD3(0.533, 0.223, 0.123), "Female_Adult_08": SIMD3(0.527, 0.252, 0.144), "Female_Adult_09": SIMD3(0.485, 0.184, 0.094),
        "Female_Adult_10": SIMD3(0.610, 0.281, 0.129), "Female_Adult_12": SIMD3(0.440, 0.171, 0.089), "Female_Adult_15": SIMD3(0.509, 0.212, 0.130),
        "Female_Adult_17": SIMD3(0.574, 0.254, 0.153), "Female_Party_02": SIMD3(0.503, 0.210, 0.089), "Gardener_Male_01": SIMD3(0.309, 0.111, 0.066),
        "Male_Adult_02": SIMD3(0.485, 0.209, 0.127), "Male_Adult_03": SIMD3(0.369, 0.144, 0.088), "Male_Adult_04": SIMD3(0.209, 0.080, 0.042),
        "Male_Adult_05": SIMD3(0.296, 0.096, 0.059), "Male_Adult_08": SIMD3(0.429, 0.150, 0.076), "Male_Adult_10": SIMD3(0.503, 0.209, 0.087),
        "Male_Adult_12": SIMD3(0.112, 0.041, 0.024), "Male_Adult_15": SIMD3(0.379, 0.154, 0.070), "Male_Adult_18": SIMD3(0.099, 0.030, 0.017),
        "Female_Child_01": SIMD3(0.503, 0.209, 0.109), "Female_Child_02": SIMD3(0.555, 0.246, 0.112), "Male_Child_01": SIMD3(0.533, 0.205, 0.122), "Male_Child_02": SIMD3(0.127, 0.052, 0.031),
        "Male_Adult_19": SIMD3(0.337, 0.111, 0.055), "Male_Adult_21": SIMD3(0.459, 0.229, 0.103), "Wood_Male_01": SIMD3(0.244, 0.080, 0.031)
    ]
    /// Soldiers and horses seen only in battles: cloth luminance and skin colour of each scan.
    static let soldiers: [String: (clothLum: Float, skin: SIMD3<Float>)] = [
        "Military_Male_01": (0.159, SIMD3(0.111, 0.038, 0.021)), "Military_Male_02": (0.131, SIMD3(0.376, 0.112, 0.050)), "Military_Male_04": (0.156, SIMD3(0.296, 0.089, 0.042)),
        "Military_Male_05": (0.153, SIMD3(0.533, 0.178, 0.098)), "Military_Male_06": (0.147, SIMD3(0.085, 0.029, 0.016)),
        "Horse_Brown_Saddle_01": (0.032, SIMD3(0.033, 0.010, 0.005)), "Horse_LightBrown_Saddle_01": (0.064, SIMD3(0.033, 0.010, 0.005))
    ]
    static let all: [String] = {
        let dir = CityMaterials.root.appendingPathComponent("People").path
        return ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasSuffix(".wsp") }.map { String($0.dropLast(4)) }.filter { soldiers[$0] == nil }.sorted()
    }()
}

/// Loads avatars in the background as a city asks for them.
final class CityAvatarStore {
    static let shared = CityAvatarStore()
    private let lock = NSLock()
    private var ready: [String: CityAvatar] = [:]
    private var asked: Set<String> = []
    private let queue = DispatchQueue(label: "worldsim.city.people", qos: .userInitiated)

    func avatar(_ name: String, materials: CityMaterials, wait: Bool = false) -> CityAvatar? {
        lock.lock()
        let a = ready[name], first = a == nil && !asked.contains(name)
        if first { asked.insert(name) }
        lock.unlock()
        if a != nil { return a }
        let work = { [self] in
            guard let v = autoreleasepool(invoking: { CityAvatar(name: name, materials: materials) }) else { return }
            lock.lock(); ready[name] = v; lock.unlock()
        }
        if wait { work(); lock.lock(); defer { lock.unlock() }; return ready[name] }
        if first { queue.async(execute: work) }
        return nil
    }

    func ready(_ name: String) -> CityAvatar? { lock.lock(); defer { lock.unlock() }; return ready[name] }

    /// Drops the scans no longer worn by anyone in the open city.
    func keep(only names: Set<String>) {
        lock.lock(); defer { lock.unlock() }
        for k in ready.keys where !names.contains(k) { ready[k] = nil; asked.remove(k) }
    }
}
