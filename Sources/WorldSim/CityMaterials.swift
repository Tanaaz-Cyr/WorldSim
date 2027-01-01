import Foundation
import Metal
import MetalKit
import ImageIO
import simd

// MARK: - Scanned materials for the 3D city

/// Loads the city's shader, scanned surfaces and foliage cards, compressing every
/// texture to BC7 on the GPU as it comes in.
final class CityMaterials {
    let device: MTLDevice
    let library: MTLLibrary
    let albedo: MTLTexture
    let normal: MTLTexture
    let leaves: MTLTexture
    let layers: MTLBuffer
    let sampler: MTLSamplerState
    let shadowSampler: MTLSamplerState
    private let queue: MTLCommandQueue
    private let encoder: MTLComputePipelineState

    private struct Layer: Decodable {
        var tile: Float, rough: Float, normal: Float, metal: Float, avg: [Float]
    }

    private static var cached: CityMaterials?
    /// The first city window pays for loading; later ones reuse it.
    static func shared(_ device: MTLDevice) -> CityMaterials {
        if let c = cached, c.device === device { return c }
        do {
            let m = try CityMaterials(device: device)
            cached = m
            return m
        } catch { fatalError("WorldSim: city materials failed to load:\n\(error)") }
    }

    /// `Resources/City`, inside the app bundle or beside the sources in development.
    static let root: URL = {
        let fm = FileManager.default
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let candidates = [Bundle.main.resourceURL?.appendingPathComponent("City"),
                          URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/City"),
                          source.appendingPathComponent("Resources/City")]
        for case let url? in candidates where fm.fileExists(atPath: url.appendingPathComponent("City.metal").path) { return url }
        return candidates[1]!
    }()

    private init(device: MTLDevice) throws {
        self.device = device
        queue = device.makeCommandQueue()!
        let src = try String(contentsOf: Self.root.appendingPathComponent("City.metal"), encoding: .utf8)
        let opts = MTLCompileOptions()
        library = try device.makeLibrary(source: src, options: opts)
        encoder = try device.makeComputePipelineState(function: library.makeFunction(name: "bc7CS")!)

        let dir = Self.root.appendingPathComponent("Surfaces")
        let meta = try JSONDecoder().decode([Layer].self, from: Data(contentsOf: dir.appendingPathComponent("layers.json")))
        var info: [SIMD4<Float>] = []
        for l in meta {
            info.append(SIMD4(l.tile, l.rough, l.normal, l.metal))
            info.append(SIMD4(l.avg[0], l.avg[1], l.avg[2], 1))
        }
        layers = device.makeBuffer(bytes: info, length: info.count * 16)!
        func files(_ suffix: String) -> [URL] {
            (0..<meta.count).map { dir.appendingPathComponent(String(format: "%02d_%@.jpg", $0, suffix)) }
        }
        let leafFiles = ["broad", "fir", "palm", "small", "grass"].map { Self.root.appendingPathComponent("Leaves/leaf_\($0).png") }
        let (q, e) = (queue, encoder)
        albedo = Self.load(files("c"), size: 1024, srgb: true, array: true, device: device, queue: q, encoder: e)!
        normal = Self.load(files("n"), size: 1024, srgb: false, array: true, device: device, queue: q, encoder: e)!
        leaves = Self.load(leafFiles, size: 1024, srgb: true, array: true, device: device, queue: q, encoder: e)!

        let sd = MTLSamplerDescriptor()
        sd.minFilter = .linear; sd.magFilter = .linear; sd.mipFilter = .linear
        sd.sAddressMode = .repeat; sd.tAddressMode = .repeat; sd.maxAnisotropy = 8
        sampler = device.makeSamplerState(descriptor: sd)!
        let ss = MTLSamplerDescriptor()
        ss.minFilter = .linear; ss.magFilter = .linear; ss.compareFunction = .lessEqual
        shadowSampler = device.makeSamplerState(descriptor: ss)!
    }

    /// One 2D texture (used by the people).
    func texture(_ url: URL, srgb: Bool, size: Int) -> MTLTexture? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return Self.load([url], size: size, srgb: srgb, array: false, device: device, queue: queue, encoder: encoder)
    }

    func solid(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8) -> MTLTexture {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
        let t = device.makeTexture(descriptor: d)!
        t.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: [r, g, b, a], bytesPerRow: 4)
        return t
    }

    /// Decodes to straight-alpha RGBA8 at size × size.
    private static func pixels(_ url: URL, size: Int) -> [UInt8]? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        var px = [UInt8](repeating: 255, count: size * size * 4)
        let alpha = !(img.alphaInfo == .none || img.alphaInfo == .noneSkipLast || img.alphaInfo == .noneSkipFirst)
        if alpha, img.width == size, img.height == size, img.bitsPerPixel == 32, img.alphaInfo == .last, let data = img.dataProvider?.data {
            // Straight alpha is copied untouched, so the bled leaf edges survive.
            let len = CFDataGetLength(data), p = CFDataGetBytePtr(data)!
            for y in 0..<size where (y + 1) * img.bytesPerRow <= len || y < size - 1 {
                px.withUnsafeMutableBytes { _ = memcpy($0.baseAddress! + y * size * 4, p + y * img.bytesPerRow, size * 4) }
            }
            return px
        }
        let space = img.colorSpace?.model == .rgb ? img.colorSpace! : CGColorSpace(name: CGColorSpace.sRGB)!
        let info = alpha ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
        px.withUnsafeMutableBytes { raw in
            if let ctx = CGContext(data: raw.baseAddress, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4, space: space, bitmapInfo: info) {
                ctx.interpolationQuality = .high
                if alpha { ctx.clear(CGRect(x: 0, y: 0, width: size, height: size)) }
                ctx.draw(img, in: CGRect(x: 0, y: 0, width: size, height: size))
            }
            if alpha { for i in stride(from: 0, to: raw.count, by: 4) { let a = Int(raw[i + 3]); if a > 0, a < 255 { for k in 0..<3 { raw[i + k] = UInt8(min(255, Int(raw[i + k]) * 255 / a)) } } } }      // back to straight alpha
        }
        return px
    }

    private static func load(_ urls: [URL], size: Int, srgb: Bool, array: Bool, device: MTLDevice, queue: MTLCommandQueue, encoder: MTLComputePipelineState) -> MTLTexture? {
        let levels = Int(log2(Double(size))) - 1                       // down to 4×4
        let fd = MTLTextureDescriptor()
        fd.textureType = array ? .type2DArray : .type2D
        fd.pixelFormat = srgb ? .bc7_rgbaUnorm_srgb : .bc7_rgbaUnorm
        fd.width = size; fd.height = size; fd.mipmapLevelCount = levels; fd.arrayLength = array ? urls.count : 1
        fd.usage = .shaderRead; fd.storageMode = .private
        guard let out = device.makeTexture(descriptor: fd) else { return nil }
        let gate = DispatchSemaphore(value: 6)
        DispatchQueue.concurrentPerform(iterations: urls.count) { i in
            gate.wait(); defer { gate.signal() }
            autoreleasepool {
                guard let px = pixels(urls[i], size: size) else { print("WorldSim: missing texture \(urls[i].lastPathComponent)"); return }
                let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: srgb ? .rgba8Unorm_srgb : .rgba8Unorm, width: size, height: size, mipmapped: true)
                td.usage = [.shaderRead, .pixelFormatView, .renderTarget]
                td.storageMode = .shared
                guard let tmp = device.makeTexture(descriptor: td), let cmd = queue.makeCommandBuffer() else { return }
                tmp.replace(region: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0, withBytes: px, bytesPerRow: size * 4)
                if let b = cmd.makeBlitCommandEncoder() { b.generateMipmaps(for: tmp); b.endEncoding() }
                var buffers: [MTLBuffer] = []
                if let c = cmd.makeComputeCommandEncoder() {
                    c.setComputePipelineState(encoder)
                    for m in 0..<levels {
                        let n = max(1, (size >> m) / 4)
                        guard let view = tmp.makeTextureView(pixelFormat: .rgba8Unorm, textureType: .type2D, levels: m..<(m + 1), slices: 0..<1),
                              let buf = device.makeBuffer(length: n * n * 16, options: .storageModePrivate) else { continue }
                        var stride = UInt32(n)
                        c.setTexture(view, index: 0); c.setBuffer(buf, offset: 0, index: 0); c.setBytes(&stride, length: 4, index: 1)
                        c.dispatchThreads(MTLSize(width: n, height: n, depth: 1), threadsPerThreadgroup: MTLSize(width: min(8, n), height: min(8, n), depth: 1))
                        buffers.append(buf)
                    }
                    c.endEncoding()
                }
                if let b = cmd.makeBlitCommandEncoder() {
                    for (m, buf) in buffers.enumerated() {
                        let s = size >> m, n = max(1, s / 4)
                        b.copy(from: buf, sourceOffset: 0, sourceBytesPerRow: n * 16, sourceBytesPerImage: n * n * 16, sourceSize: MTLSize(width: s, height: s, depth: 1),
                               to: out, destinationSlice: i, destinationLevel: m, destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
                    }
                    b.endEncoding()
                }
                cmd.commit(); cmd.waitUntilCompleted()
                if let e = cmd.error { print("WorldSim: texture encode failed: \(e)") }
            }
        }
        return out
    }
}
