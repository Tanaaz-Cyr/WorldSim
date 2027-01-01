import CoreGraphics
import Metal
import QuartzCore
import SwiftUI
import simd

// MARK: - Small pictures of the people in the streets

/// Takes a picture of anyone in the open city: their own face, hair, beard and the clothes they have on.
/// One at a time, in the background, from the bodies the city has loaded already.
final class CityFaces {
    static let shared = CityFaces()
    /// Pixels across, and how much larger it is drawn before it is scaled down.
    private static let size = 144, fine = 2
    private let queue = DispatchQueue(label: "worldsim.city.faces", qos: .utility), lock = NSLock()
    private var done: [String: CGImage] = [:], order: [String] = [], booth: Booth?

    private func name(_ w: CitySomeone, _ day: Double) -> String {
        let worn = w.closet.map { $0.wearing.map { "\($0.id)\($0.name)" }.joined(separator: ",") } ?? "", age = Int((day - w.born) / CityLife.year)
        return "\(w.key)|\(w.scan)|\(w.era)|\(age / 4)|\(w.hair.x)|\(worn)"
    }
    func ready(_ w: CitySomeone, day: Double) -> CGImage? { let k = name(w, day); lock.lock(); defer { lock.unlock() }; return done[k] }
    /// `nil` while the body is still being loaded.
    func picture(of w: CitySomeone, day: Double) async -> CGImage? {
        if let i = ready(w, day: day) { return i }; let k = name(w, day), wanted = Wanted()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { c in queue.async { [self] in
                if let i = ready(w, day: day) { c.resume(returning: i); return }; guard wanted.still, !w.scan.isEmpty, let a = CityAvatarStore.shared.ready(w.scan) else { c.resume(returning: nil); return }
                if booth == nil { booth = MTLCreateSystemDefaultDevice().flatMap { Booth($0, pixels: Self.size * Self.fine) } }
                let i = autoreleasepool { booth?.shoot(a, w, day: day, size: Self.size) }
                if let i { lock.lock(); done[k] = i; order.append(k); if order.count > 900 { done[order.removeFirst()] = nil }; lock.unlock() }; c.resume(returning: i)
            } }
        } onCancel: { wanted.drop() }
    }
    /// Whether the row that asked is still in sight.
    private final class Wanted { private let lock = NSLock(); private var on = true; var still: Bool { lock.lock(); defer { lock.unlock() }; return on }; func drop() { lock.lock(); on = false; lock.unlock() } }
}

private final class Booth {
    private let device: MTLDevice, mats: CityMaterials, queue: MTLCommandQueue, S: Int
    private let person: MTLRenderPipelineState, hair: MTLRenderPipelineState, depth: MTLRenderPipelineState, write: MTLDepthStencilState
    private let shadow: MTLTexture, white: MTLTexture, black: MTLTexture, msaa: MTLTexture, msaaZ: MTLTexture, hdr: MTLTexture
    private static let shade = 1024

    init?(_ d: MTLDevice, pixels: Int) {
        device = d; S = pixels; mats = CityMaterials.shared(d); guard let q = d.makeCommandQueue() else { return nil }; queue = q; let lib = mats.library
        func pipe(_ fs: Bool, cover: Bool = false) -> MTLRenderPipelineState? {
            let p = MTLRenderPipelineDescriptor(); p.vertexFunction = lib.makeFunction(name: fs ? "personVS" : "personDepthVS"); p.depthAttachmentPixelFormat = .depth32Float
            if fs { p.fragmentFunction = lib.makeFunction(name: "personFS"); p.colorAttachments[0].pixelFormat = .rgba16Float; p.rasterSampleCount = 4; p.isAlphaToCoverageEnabled = cover }
            return try? d.makeRenderPipelineState(descriptor: p)
        }
        let z = MTLDepthStencilDescriptor(); z.depthCompareFunction = .less; z.isDepthWriteEnabled = true
        func tex(_ f: MTLPixelFormat, _ n: Int, _ samples: Int = 1, slices: Int = 0, mode: MTLStorageMode = .private) -> MTLTexture? {
            let t = MTLTextureDescriptor(); t.pixelFormat = f; t.width = n; t.height = n; t.usage = mode == .memoryless ? .renderTarget : [.renderTarget, .shaderRead]; t.storageMode = mode
            if slices > 0 { t.textureType = .type2DArray; t.arrayLength = slices }; if samples > 1 { t.textureType = .type2DMultisample; t.sampleCount = samples }; return d.makeTexture(descriptor: t)
        }
        guard let a = pipe(true), let b = pipe(true, cover: true), let c = pipe(false), let w = d.makeDepthStencilState(descriptor: z), let sh = tex(.depth32Float, Self.shade, slices: 3), let m = tex(.rgba16Float, pixels, 4, mode: .memoryless), let mz = tex(.depth32Float, pixels, 4, mode: .memoryless), let h = tex(.rgba16Float, pixels, mode: .shared) else { return nil }
        person = a; hair = b; depth = c; write = w; shadow = sh; msaa = m; msaaZ = mz; hdr = h; white = mats.solid(255, 255, 255, 255); black = mats.solid(0, 0, 0, 0)
    }

    func shoot(_ a: CityAvatar, _ w: CitySomeone, day: Double, size: Int) -> CGImage? {
        guard let clip = a.clips["Idle"] ?? a.clips["Look"] else { return nil }; var rng = SplitMix64(seed: w.key ^ 0xFACE); func r(_ x: Float, _ y: Float) -> Float { x + (y - x) * rng.nextFloat() }
        let frame = clip.start + Int(r(0, 1) * Float(clip.frames - 1)), g = cityMetre
        // As the street dresses them.
        let d = w.closet?.dress(scan: w.scan, skin: w.skin), look = d?.look, garment = look.flatMap { a.garment($0.wear, wait: true) ?? nil }, aged = CityBorn(key: w.key, born: w.born, dies: w.dies, leaves: w.dies, turn: 0), old = w.child ? (0, 0) : aged.looks(day), seed = Float(w.key % 997) / 997 * 60
        var it = CityPersonInstance(model: simd_float4x4(diagonal: SIMD4(g, g, g, 1)), skin: w.skin, hair: w.hair, cloth: d?.dyes.first ?? .zero, cloth2: d?.dyes.last ?? SIMD4(-1, -1, -1, 0.98), anim: SIMD4(Float(frame), Float(frame), 0, a.clothLuminance)), people: [CityPersonInstance] = [], beard: CityGarment?; it.age = SIMD4(old.0, old.1, seed, 0)
        if let c = garment, let l = look {
            it.cover = c.cover; it.age.w = c.cut; if a.capped, c.cover.z > 1, c.cover.x > 0 { it.cover.z = 0.01 }; if l.tight { it.legs = c.legs }
            if !l.wear.shells.isEmpty { it.cloth = SIMD4(l.wear.wrapOnly ? l.bare : l.sleeve, 0.95 + (l.bareArms ? 2 : 0) + (l.bareLegs ? 4 : 0) + (l.wear.wrapOnly || l.bareArms ? 32 : 0)); it.cloth2 = SIMD4(l.legs, l.wear.wrapOnly ? 0.0 : (l.split == nil ? c.cover.x + 0.12 : c.knee)) }
            people.append(it); it.cloth = l.main; it.cloth2 = l.second; it.skin = l.trim; it.hair = l.top; it.cover = l.over ?? l.second; it.legs = l.bib; it.age = SIMD4(l.bare, 9); people.append(it)
        } else if look != nil { return nil } else { people += [it, it] }
        if !a.female, !w.child, let b = CityBeard.worn(lot: w.key, age: aged.age(day), era: w.era, east: w.east == true) { beard = a.beard(b, close: false, wait: true); var q = people[0]; q.cloth = CityBeard.color(w.hair, scan: w.scan); q.cloth2 = .zero; q.skin = w.skin; q.hair = .one; q.cover = .zero; q.legs = .zero; q.age = SIMD4(old.0, old.1, seed, 0); people.append(q) }
        guard let ib = device.makeBuffer(bytes: people, length: people.count * MemoryLayout<CityPersonInstance>.stride) else { return nil }

        // Where the eyes are, and which way the face looks.
        var eye = SIMD3<Float>.zero, c: Float = 0; let raw = a.vertices.contents(), pal = a.palette.contents().assumingMemoryBound(to: SIMD4<Float>.self), b = (frame * a.bones + 5) * 3
        for i in 0..<(a.vertices.length / 44) { let q = raw + i * 44; if q.loadUnaligned(fromByteOffset: 40, as: UInt32.self) == 3 { eye += SIMD3(q.loadUnaligned(fromByteOffset: 0, as: Float.self), q.loadUnaligned(fromByteOffset: 4, as: Float.self), q.loadUnaligned(fromByteOffset: 8, as: Float.self)); c += 1 } }
        guard c > 0 else { return nil }; eye /= c; let e4 = SIMD4(eye, 1), at = SIMD3(simd_dot(pal[b], e4), simd_dot(pal[b + 1], e4), simd_dot(pal[b + 2], e4)), face = SIMD3(pal[b].z, 0, pal[b + 2].z)
        let turn = r(0.10, 0.34) * (r(0, 1) < 0.5 ? -1 : 1), yaw = atan2f(face.x, face.z) + turn, out = simd_normalize(SIMD3(sinf(yaw), 0.03, cosf(yaw))), hatted = look.map { $0.wear.hat != .none } ?? false, tall = look?.wear.hat == .topHat
        let span: Float = tall ? 0.58 : hatted ? 0.47 : 0.41, aim = at + SIMD3(0, tall ? 0.05 : hatted ? 0.0 : -0.035, 0), fov: Float = 17 * .pi / 180, cam = aim + out * (span / 2 / tanf(fov / 2)); var u = CityUniforms()
        u.viewProj = OrbitCamera.perspective(fovY: fov, aspect: 1, near: 0.2 * g, far: 12 * g) * OrbitCamera.lookAt(eye: cam * g, target: aim * g, up: SIMD3(0, 1, 0)); u.invViewProj = u.viewProj.inverse
        let across = simd_normalize(simd_cross(SIMD3(0, 1, 0), out)), side: Float = turn > 0 ? 1 : -1, key = simd_normalize(out * 0.72 - across * 0.62 * side + SIMD3(0, 0.62, 0)), rim = simd_normalize(out * -0.62 + across * 0.70 * side + SIMD3(0, 0.42, 0))
        func light(_ d: SIMD3<Float>, _ s: SIMD3<Float>, _ sky: SIMD3<Float>, _ ground: SIMD3<Float>) {
            let rot = OrbitCamera.lookAt(eye: .zero, target: -d, up: SIMD3(0, 1, 0)), q = rot * SIMD4(at * g, 1), R = 0.62 * g, D = 1.6 * g, vp = cityOrtho(left: q.x - R, right: q.x + R, bottom: q.y - R, top: q.y + R, near: -q.z - D, far: -q.z + D) * rot
            u.shadow0 = vp; u.shadow1 = vp; u.shadow2 = vp; u.sunDir = SIMD4(d, 1); u.sunColor = SIMD4(s, 1); u.skyAmb = SIMD4(sky, 1); u.gndAmb = SIMD4(ground, 1); u.skyTop = SIMD4(sky * 0.5, 0); u.skyHorizon = SIMD4(sky * 0.6, 0)
        }
        u.camPos = SIMD4(cam * g, 1); u.params = SIMD4(0, 1, 0, 1); u.shadowP = SIMD4(1, 1 / Float(Self.shade), -1, -1); u.gmap = SIMD4(0.5, 0, 0, 5); u.screen = SIMD4(Float(S), Float(S), 0.2 * g, 1)
        var sum = [SIMD4<Float>](repeating: .zero, count: S * S), px = [Float16](repeating: 0, count: S * S * 4)
        for pass in 0..<2 {
            if pass == 0 { light(key, SIMD3(3.15, 2.86, 2.52), SIMD3(0.62, 0.68, 0.78), SIMD3(0.34, 0.30, 0.26)) } else { light(rim, SIMD3(1.55, 1.70, 1.95), .zero, .zero) }
            guard let cmd = queue.makeCommandBuffer() else { return nil }
            func draw(_ e: MTLRenderCommandEncoder, z: Bool) {
                var cascade: Int32 = 0, nb = UInt32(a.bones); e.setVertexBytes(&u, length: MemoryLayout<CityUniforms>.stride, index: 1); if z { e.setVertexBytes(&cascade, length: 4, index: 4) }; e.setVertexBuffer(a.palette, offset: 0, index: 2); e.setVertexBuffer(ib, offset: 0, index: 3); e.setVertexBytes(&nb, length: 4, index: 5); e.setVertexBuffer(a.vertices, offset: 0, index: 0)
                for p in 0..<3 { let q = a.lods[0][p]; if q[1] == 0 { continue }; e.setRenderPipelineState(z ? depth : p == 2 ? hair : person); e.drawIndexedPrimitives(type: .triangle, indexCount: q[1], indexType: .uint32, indexBuffer: a.indices, indexBufferOffset: q[0] * 4) }
                for (w, k) in [(garment, 1), (beard, 2)] { guard let w, !(z && w.hairy) else { continue }; e.setRenderPipelineState(z ? depth : w.hairy ? hair : person); e.setVertexBuffer(w.vertices, offset: 0, index: 0); let q = w.lods[0]; e.drawIndexedPrimitives(type: .triangle, indexCount: q.count, indexType: .uint32, indexBuffer: w.indices, indexBufferOffset: q.first * 4, instanceCount: 1, baseVertex: 0, baseInstance: k) }
            }
            for k in 0..<3 { let d = MTLRenderPassDescriptor(); d.depthAttachment.texture = shadow; d.depthAttachment.slice = k; d.depthAttachment.loadAction = .clear; d.depthAttachment.clearDepth = 1; d.depthAttachment.storeAction = .store; guard let e = cmd.makeRenderCommandEncoder(descriptor: d) else { return nil }; e.setDepthStencilState(write); e.setDepthClipMode(.clamp); e.setDepthBias(0, slopeScale: 1.2, clamp: 0.01); draw(e, z: true); e.endEncoding() }
            let d = MTLRenderPassDescriptor(); d.colorAttachments[0].texture = msaa; d.colorAttachments[0].resolveTexture = hdr; d.colorAttachments[0].loadAction = .clear; d.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0); d.colorAttachments[0].storeAction = .multisampleResolve; d.depthAttachment.texture = msaaZ; d.depthAttachment.loadAction = .clear; d.depthAttachment.clearDepth = 1; d.depthAttachment.storeAction = .dontCare
            guard let e = cmd.makeRenderCommandEncoder(descriptor: d) else { return nil }; e.setDepthStencilState(write); e.setFrontFacing(.counterClockwise); e.setFragmentBytes(&u, length: MemoryLayout<CityUniforms>.stride, index: 0); e.setFragmentBuffer(mats.layers, offset: 0, index: 1); e.setFragmentBuffer(ib, offset: 0, index: 3)
            for (i, t) in [mats.albedo, mats.normal, shadow, black, white, a.body, a.bodyN, a.head, a.headN, a.hair].enumerated() { e.setFragmentTexture(t, index: i) }; e.setFragmentTexture(a.bare, index: 12); e.setFragmentSamplerState(mats.sampler, index: 0); e.setFragmentSamplerState(mats.shadowSampler, index: 1); draw(e, z: false); e.endEncoding(); cmd.commit(); cmd.waitUntilCompleted()
            guard cmd.status == .completed else { return nil }; hdr.getBytes(&px, bytesPerRow: S * 8, from: MTLRegionMake2D(0, 0, S, S), mipmapLevel: 0)
            for i in 0..<(S * S) { let v = SIMD4(Float(px[i * 4]), Float(px[i * 4 + 1]), Float(px[i * 4 + 2]), pass == 0 ? Float(px[i * 4 + 3]) : 0); sum[i] += v }
        }
        // Developed before a soft backdrop.
        let k = S / size, tints: [SIMD3<Float>] = [SIMD3(0.150, 0.125, 0.100), SIMD3(0.090, 0.110, 0.130), SIMD3(0.105, 0.120, 0.095), SIMD3(0.140, 0.105, 0.095), SIMD3(0.110, 0.108, 0.118)], back = tints[Int(w.key % 5)]; var out8 = [UInt8](repeating: 255, count: size * size * 4)
        func aces(_ x: SIMD3<Float>) -> SIMD3<Float> { simd_clamp((x * (x * 2.51 + 0.03)) / (x * (x * 2.43 + 0.59) + 0.14), .zero, .one) }
        for y in 0..<size { for x in 0..<size {
            let q = SIMD2((Float(x) + 0.5) / Float(size) - 0.5 - 0.10 * side, (Float(y) + 0.5) / Float(size) - 0.42), bg = back * (0.55 + 3.4 * expf(-simd_dot(q, q) * 5)); var c = SIMD3<Float>.zero
            for j in 0..<k { for i in 0..<k { let v = sum[(y * k + j) * S + x * k + i]; c += aces((simd_min(SIMD3(v.x, v.y, v.z), SIMD3(repeating: 6)) + bg * (1 - min(1, v.w))) * 0.42) } }
            c /= Float(k * k); for i in 0..<3 { let v = c[i] < 0.0031308 ? c[i] * 12.92 : 1.055 * powf(c[i], 1 / 2.4) - 0.055; out8[(y * size + x) * 4 + i] = UInt8(min(255, max(0, v * 255 + 0.5))) }
        } }
        guard let p = CGDataProvider(data: Data(out8) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// Something a view keeps to itself.
final class Held<T>: ObservableObject { @Published var value: T; init(_ v: T) { value = v } }

/// The picture itself, as soon as it has been taken.
struct CityFace: View {
    let who: CitySomeone, day: Double, size: CGFloat
    @StateObject private var kept = Held<CGImage?>(nil)
    private struct Same: Equatable { var key: UInt64, scan: String, worn: [Int], age: Int }
    private var same: Same { Same(key: who.key, scan: who.scan, worn: who.closet?.wearing.map(\.id) ?? [], age: Int((day - who.born) / CityLife.year) / 4) }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
        ZStack { Color.white.opacity(0.07); if let i = kept.value { Image(decorative: i, scale: 2).resizable().interpolation(.high).aspectRatio(contentMode: .fill) } else { Image(systemName: "person.fill").font(.system(size: size * 0.45)).foregroundColor(Theme.faint) } }
            .frame(width: size, height: size).clipShape(shape).overlay(shape.strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8))
            .task(id: same) {
                // A body that is still being loaded is asked for again.
                for _ in 0..<60 { if let i = await CityFaces.shared.picture(of: who, day: day) { kept.value = i; return }; try? await Task.sleep(nanoseconds: 500_000_000); if Task.isCancelled { return } }
            }
    }
}
