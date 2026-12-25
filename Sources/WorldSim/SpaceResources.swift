import Foundation
import Metal

/// Static GPU resources shared between the renderer and offline benchmarks.
///
/// The renderer used to spend most of its GPU time re-evaluating procedural noise
/// for every screen pixel on every frame. Three small, static lookups replace that
/// work while keeping the rendered image the same:
///
/// - **Space backdrop** — the deep-space gradient, galactic band, nebula clouds and
///   dust lanes depend only on the view direction. They are baked once at launch
///   into an equirectangular float texture by `spaceBakeFragment` (the exact same
///   math); the per-frame background pass samples the texture instead of evaluating
///   twelve 3-D fbm octaves per pixel.
/// - **Star-cell table** — the per-cell random values (presence, centre, magnitude)
///   of the star field, baked once on the GPU by `starTableBakeFragment` with the
///   shader's own hash, so stars keep their exact positions and brightness while
///   the background pass needs one cell lookup instead of four hashes and a pow.
/// - **Value-noise lattice** — an R8 3-D texture holding the random lattice values
///   that `noise3` hashes on the GPU. Sampled with trilinear filtering and the
///   same cubic warp it reproduces the value-noise field with one texture fetch
///   instead of eight hashes; it drives the terrain grain, the city-light mask and
///   the cloud detail.
enum SpaceResources {
    // MARK: - Space backdrop

    static let backdropWidth = 1024
    static let backdropHeight = 512

    /// Renders the static space backdrop into an equirectangular RGBA8 sRGB texture
    /// (u = longitude, v = 0 at the north pole; 2 MB). sRGB storage keeps plenty of
    /// precision in the very dark nebula tones while using half the memory of a
    /// float format. Returns nil if Metal refuses, in which case the renderer falls
    /// back to a neutral 1×1 backdrop texture.
    static func makeSpaceBackdrop(device: MTLDevice, queue: MTLCommandQueue, library: MTLLibrary) -> MTLTexture? {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb,
                                                            width: backdropWidth,
                                                            height: backdropHeight,
                                                            mipmapped: false)
        desc.usage = [.shaderRead, .renderTarget]
        desc.storageMode = .private
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        tex.label = "SpaceBackdrop"

        let pd = MTLRenderPipelineDescriptor()
        pd.label = "SpaceBake"
        pd.vertexFunction = library.makeFunction(name: "backgroundVertex")
        pd.fragmentFunction = library.makeFunction(name: "spaceBakeFragment")
        pd.colorAttachments[0].pixelFormat = .rgba8Unorm_srgb
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: pd),
              let cb = queue.makeCommandBuffer() else { return nil }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = tex
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let enc = cb.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        enc.setRenderPipelineState(pipeline)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        cb.commit()
        cb.waitUntilCompleted()
        return tex
    }

    /// Neutral fallback used only if the backdrop texture could not be created.
    static func makeFallbackBackdrop(device: MTLDevice) -> MTLTexture? {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: 1, height: 1, mipmapped: false)
        desc.usage = [.shaderRead]
        desc.storageMode = .shared
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        let pixel: [UInt8] = [0, 0, 0, 255]   // black, alpha 1
        pixel.withUnsafeBytes { raw in
            tex.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: 4)
        }
        return tex
    }

    // MARK: - Star-cell table

    static let starTableWidth = 1024
    static let starTableHeight = 512

    /// RGBA8 lookup table of the star field's per-cell random values, baked once
    /// on the GPU by `starTableBakeFragment` with the shader's own hash21 (so the
    /// stars keep their exact positions, sizes and brightness). The per-frame
    /// background pass reads (random, centre x, centre y, magnitude) with one
    /// nearest-neighbour cell lookup instead of hashing four times and calling pow.
    static func makeStarTable(device: MTLDevice, queue: MTLCommandQueue, library: MTLLibrary) -> MTLTexture? {
        let w = starTableWidth, h = starTableHeight
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
        desc.usage = [.shaderRead, .renderTarget]
        desc.storageMode = .private
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        tex.label = "StarCells"

        let pd = MTLRenderPipelineDescriptor()
        pd.label = "StarTableBake"
        pd.vertexFunction = library.makeFunction(name: "backgroundVertex")
        pd.fragmentFunction = library.makeFunction(name: "starTableBakeFragment")
        pd.colorAttachments[0].pixelFormat = .rgba8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: pd),
              let cb = queue.makeCommandBuffer() else { return nil }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = tex
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let enc = cb.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        enc.setRenderPipelineState(pipeline)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        cb.commit()
        cb.waitUntilCompleted()
        return tex
    }

    /// 1×1 transparent fallback if the star table could not be allocated.
    static func makeFallbackStarTable(device: MTLDevice) -> MTLTexture? {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
        desc.usage = [.shaderRead]
        desc.storageMode = .shared
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        let zero: [UInt8] = [0, 0, 0, 0]
        zero.withUnsafeBytes { raw in
            tex.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: 4)
        }
        return tex
    }

    // MARK: - Value-noise lattice

    static let latticeSize = 128

    /// CPU twin of the shader's `hash31`.
    @inline(__always)
    private static func hash31(_ x: Float, _ y: Float, _ z: Float) -> Float {
        @inline(__always) func fract(_ v: Float) -> Float { v - floorf(v) }
        var px = fract(x * 0.1031)
        var py = fract(y * 0.1031)
        var pz = fract(z * 0.1031)
        let d = px * (py + 33.33) + py * (pz + 33.33) + pz * (px + 33.33)
        px += d; py += d; pz += d
        return fract((px + py) * pz)
    }

    /// An R8 3-D texture holding the random lattice values `noise3` hashes on the
    /// GPU every time. Sampled with trilinear filtering and an address::repeat
    /// sampler, hardware interpolation of the eight corners (with the same cubic
    /// warp applied to the fractional coordinate) produces the same value-noise
    /// field with one texture fetch instead of eight hashes. The field repeats
    /// every 128 lattice units (far beyond the visible globe at these frequencies).
    static func makeNoiseLattice(device: MTLDevice) -> MTLTexture? {
        let n = latticeSize
        var bytes = [UInt8](repeating: 0, count: n * n * n)
        for z in 0..<n {
            for y in 0..<n {
                for x in 0..<n {
                    let v = hash31(Float(x), Float(y), Float(z))
                    bytes[x + y * n + z * n * n] = UInt8(min(max(v, 0), 1) * 255.0 + 0.5)
                }
            }
        }
        let desc = MTLTextureDescriptor()
        desc.textureType = .type3D
        desc.pixelFormat = .r8Unorm
        desc.width = n
        desc.height = n
        desc.depth = n
        desc.usage = [.shaderRead]
        desc.storageMode = .shared
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        tex.label = "NoiseLattice"
        bytes.withUnsafeBytes { raw in
            tex.replace(region: MTLRegionMake3D(0, 0, 0, n, n, n),
                        mipmapLevel: 0,
                        slice: 0,
                        withBytes: raw.baseAddress!,
                        bytesPerRow: n,
                        bytesPerImage: n * n)
        }
        return tex
    }

    /// 1×1×1 neutral fallback if the lattice could not be allocated.
    static func makeFallbackLattice(device: MTLDevice) -> MTLTexture? {
        let desc = MTLTextureDescriptor()
        desc.textureType = .type3D
        desc.pixelFormat = .r8Unorm
        desc.width = 1; desc.height = 1; desc.depth = 1
        desc.usage = [.shaderRead]
        desc.storageMode = .shared
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        var value: UInt8 = 128
        withUnsafeBytes(of: &value) { raw in
            tex.replace(region: MTLRegionMake3D(0, 0, 0, 1, 1, 1), mipmapLevel: 0, slice: 0, withBytes: raw.baseAddress!, bytesPerRow: 1, bytesPerImage: 1)
        }
        return tex
    }
}
