import Foundation
import simd

// MARK: - The human body

/// The bodies of a man and a woman with everything a real one has: collar bones, shoulder blades, elbows, kneecaps,
/// ankles, fingers and toes. They come from the MakeHuman project (CC0) and were fitted to the skeletons of the scans
/// by `scripts/assets/build_bodies.py`; each is there in four degrees of fineness.
enum CityBodies {
    struct Mesh { var p: [SIMD3<Float>] = [], n: [SIMD3<Float>] = [], uv: [SIMD2<Float>] = [], j: [UInt32] = [], w: [UInt32] = [], index: [UInt32] = [], arm: [Float] = [] }
    private struct Part: Decodable { var verts: Int, tris: Int, v: Int, i: Int }
    private static let all: [String: [Mesh]] = {
        guard let d = try? Data(contentsOf: CityMaterials.root.appendingPathComponent("bodies.bin"), options: .mappedIfSafe), d.count > 8, d.prefix(4) == Data("WSB1".utf8) else { return [:] }
        let n = Int(d.subdata(in: 4..<8).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }); guard d.count >= 8 + n, let h = try? JSONDecoder().decode([String: [Part]].self, from: d.subdata(in: 8..<(8 + n))) else { return [:] }
        return d.withUnsafeBytes { raw in h.mapValues { $0.compactMap { q -> Mesh? in
            let v0 = 8 + n + q.v, i0 = 8 + n + q.i; guard v0 + q.verts * 36 <= raw.count, i0 + q.tris * 12 <= raw.count else { return nil }; var m = Mesh()
            for k in 0..<q.verts { let o = v0 + k * 36; func f(_ i: Int) -> Float { raw.loadUnaligned(fromByteOffset: o + i, as: Float.self) }; func c(_ i: Int) -> Float { Float(raw.loadUnaligned(fromByteOffset: o + 12 + i * 2, as: Int16.self)) / 32767 }
                m.p.append(SIMD3(f(0), f(4), f(8))); m.n.append(simd_normalize(SIMD3(c(0), c(1), c(2)) + 1e-5)); m.uv.append(SIMD2(f(20), f(24)))
                let j = raw.loadUnaligned(fromByteOffset: o + 28, as: UInt32.self), w = raw.loadUnaligned(fromByteOffset: o + 32, as: UInt32.self); m.j.append(j); m.w.append(w)
                var a: Float = 0; for i in 0..<4 { let b = (j >> (8 * UInt32(i))) & 255; if (b >= 35 && b <= 52) || (b >= 54 && b <= 71) { a += Float((w >> (8 * UInt32(i))) & 255) / 255 } }; m.arm.append(a) }
            m.index = (0..<(q.tris * 3)).map { raw.loadUnaligned(fromByteOffset: i0 + $0 * 4, as: UInt32.self) }; return m } } }
    }()
    /// `level` 0 is the finest. `nil` when the file is missing.
    static func mesh(female: Bool, level: Int) -> Mesh? { guard let l = all[female ? "female" : "male"], !l.isEmpty else { return nil }; return l[min(level, l.count - 1)] }

    /// How far the trunk reaches from its middle, arms left out: every centimetre of height in 96 directions.
    struct Girth {
        private var r = [[Float]](repeating: [], count: 200)
        init(_ m: Mesh, height H: Float, centre: (Float) -> Float) {
            var near = [[(a: Float, r: Float, y: Float)]](repeating: [], count: 200)
            for (i, p) in m.p.enumerated() where m.arm[i] < 0.5 { let z = p.z - centre(p.y), e = (a: atan2f(p.x, z), r: simd_length(SIMD2(p.x, z)), y: p.y); for k in max(0, Int(p.y * 100) - 1)...max(0, min(199, Int(p.y * 100) + 2)) where k < 200 { near[k].append(e) } }
            for k in 60..<170 where near[k].count > 30 { let y = Float(k) * 0.01
                r[k] = (0..<96).map { d in let a = Float(d) / 96 * 2 * .pi; var s: Float = 0, w: Float = 1e-9; for e in near[k] { var u = abs(e.a - a).truncatingRemainder(dividingBy: 2 * .pi); u = min(u, 2 * .pi - u); if u > 0.20 { continue }; let g = expf(-u * u / 0.0018 - (e.y - y) * (e.y - y) / 0.00005); s += e.r * g; w += g }; return w > 1e-6 ? s / w : 0 }
                for d in 0..<96 where r[k][d] < 0.02 { let o = r[k]; r[k][d] = (1..<48).compactMap { q in let a = o[(d + q) % 96], b = o[(d + 96 - q) % 96]; return max(a, b) > 0.02 ? max(a, b) : nil }.first ?? 0.1 }
                // Round the hips cloth lies straight across every hollow.
                if y < 0.60 * H { var q = (0..<96).map { d -> SIMD2<Float> in let a = Float(d) / 96 * 2 * .pi; return SIMD2(sinf(a), cosf(a)) * r[k][d] }; for _ in 0..<200 { var moved = false; for c in 0..<96 { let m = (q[(c + 95) % 96] + q[(c + 1) % 96]) / 2, l = simd_length(m), o = simd_length(q[c]); if l > o + 1e-5 { q[c] *= l / o; moved = true } }; if !moved { break } }; r[k] = q.map { simd_length($0) } } }
        }
        func at(_ y: Float, _ a: Float) -> Float? {
            let h = y * 100, i = Int(h); guard i >= 0, i < 199, !r[i].isEmpty, !r[i + 1].isEmpty else { return nil }; let q = (a / (2 * .pi) + 2) * 96, d = Int(q), u = q - Float(d), t = h - Float(i); func row(_ l: [Float]) -> Float { l[d % 96] * (1 - u) + l[(d + 1) % 96] * u }; return row(r[i]) * (1 - t) + row(r[i + 1]) * t
        }
    }
}
