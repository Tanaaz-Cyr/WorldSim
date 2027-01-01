import Foundation
import Metal
import simd

/// Umbrellas: who owns one, what it looks like, and the raised arm that carries it.
enum CityUmbrella: Int, CaseIterable {
    case paper, cotton, lit      // oiled paper on bamboo; cloth on steel ribs; cloth with a glowing rim

    /// The umbrella of a place and age, or `nil` where nobody has thought of one yet.
    /// Oiled-paper umbrellas are ancient in East Asia; elsewhere they only catch on in the Enlightenment.
    static func kind(era: Int, east: Bool) -> CityUmbrella? { era >= 13 ? .lit : east && era >= 3 && era < 10 ? .paper : era >= 8 ? .cotton : nil }

    /// The part of the townspeople who can afford one. `wealth` is gold per person per day.
    static func share(era: Int, east: Bool, wealth: Float) -> Float {
        guard kind(era: era, east: east) != nil else { return 0 }
        let west: [Float] = [0, 0, 0, 0, 0, 0, 0, 0, 0.14, 0.42, 0.66, 0.78, 0.86, 0.90], far: [Float] = [0, 0, 0, 0.10, 0.18, 0.26, 0.32, 0.38, 0.44, 0.52, 0.66, 0.78, 0.86, 0.90]
        let rich = simd_clamp(0.30 + 0.70 * (wealth - 0.5) / 1.9, 0.30, 1.12); return min(0.94, (east ? far : west)[min(max(era, 0), 13)] * rich)
    }

    /// Canopy, second colour, shaft and handle.
    func colours(era: Int, _ r: () -> Float) -> [SIMD4<Float>] {
        typealias C = SIMD3<Float>
        func one(_ p: [C]) -> C { p[min(p.count - 1, Int(r() * Float(p.count)))] * (0.85 + 0.3 * r()) }
        let dark = [C(0.020, 0.020, 0.022), C(0.022, 0.030, 0.026), C(0.045, 0.030, 0.022), C(0.026, 0.030, 0.045)], wood = C(0.13, 0.060, 0.028), steel = C(0.16, 0.16, 0.17)
        switch self {
        case .paper: let c = one([C(0.46, 0.30, 0.11), C(0.40, 0.075, 0.035), C(0.50, 0.40, 0.22), C(0.12, 0.17, 0.24), C(0.40, 0.20, 0.06)]); return [SIMD4(c, 4), SIMD4(c * 0.42, 4), SIMD4(0.34, 0.23, 0.10, 10), SIMD4(0.24, 0.14, 0.055, 10)]
        case .cotton: let bright = era >= 11 && r() < (era == 11 ? 0.30 : 0.45), c = bright ? one([C(0.36, 0.030, 0.035), C(0.035, 0.085, 0.27), C(0.05, 0.19, 0.12), C(0.50, 0.34, 0.05), C(0.42, 0.41, 0.39), C(0.30, 0.10, 0.22)]) : one(dark)
            return [SIMD4(c, 4), SIMD4(bright && r() < 0.35 ? C(0.48, 0.47, 0.45) : c, 4), SIMD4(steel, 10), SIMD4(era >= 12 && r() < 0.6 ? C(0.022, 0.022, 0.024) : wood, 10)]
        case .lit: return [SIMD4(one([C(0.40, 0.43, 0.47), C(0.035, 0.040, 0.050), C(0.10, 0.15, 0.20)]), 4), SIMD4(one([C(0.10, 0.55, 0.75), C(0.75, 0.42, 0.10), C(0.55, 0.60, 0.65)]), 8), SIMD4(steel, 10), SIMD4(0.03, 0.032, 0.036, 10)]
        }
    }
}

/// One scan holding an umbrella: every motion again with the right arm raised, and the umbrellas cut to its height.
final class CityUmbrellaHold {
    let palette: MTLBuffer, meshes: [CityGarment]
    fileprivate typealias V = SIMD3<Float>
    fileprivate struct Move { var q: simd_quatf, from: V, to: V; func callAsFunction(_ p: V) -> V { to + q.act(p - from) } }
    private static let clavicle: Int32 = 53, upper: Int32 = 54, fore: Int32 = 55, hand: Int32 = 56, spine = 3

    /// An arm carried in a given way: the motions with that arm in them, and what the closed hand holds.
    struct Arm {
        let palette: MTLBuffer, side: Float
        fileprivate let held: Move, grip: SIMD3<Float>, up: SIMD3<Float>, forward: SIMD3<Float>
        /// Place, shaft and forward direction of the grip in a frame.
        func hold(_ frame: Int) -> (at: SIMD3<Float>, up: SIMD3<Float>, forward: SIMD3<Float>) {
            let r = palette.contents().assumingMemoryBound(to: SIMD4<Float>.self) + (frame * 80 + Int(CityUmbrellaHold.hand)) * 3, back = held.q.inverse, rest = SIMD4(grip, 1)
            func turn(_ v: SIMD3<Float>) -> SIMD3<Float> { let q = SIMD4(back.act(v), 0); return simd_normalize(SIMD3(simd_dot(r[0], q), simd_dot(r[1], q), simd_dot(r[2], q))) }
            return (SIMD3(simd_dot(r[0], rest), simd_dot(r[1], rest), simd_dot(r[2], rest)), turn(up), turn(forward))
        }
    }
    /// Where the wrist goes and how the shaft and the knuckles lie, from the shoulder, the two arm lengths, the height and the side (−1 or 1) of the arm.
    typealias Carry = (_ shoulder: SIMD3<Float>, _ upper: Float, _ fore: Float, _ height: Float, _ side: Float) -> (wrist: SIMD3<Float>, shaft: (SIMD3<Float>) -> SIMD3<Float>, forward: SIMD3<Float>)

    init?(_ a: CityAvatar, device: MTLDevice) {
        let H = a.height, small = simd_clamp((1.75 - H) / 0.4, 0, 1); var top = V.zero
        // The hand in front of the shoulder, about chest high; the canopy sits over the head, clear of it (a child's is larger for its height).
        guard let arm = Self.arm(a, device: device, carry: { S, l1, l2, H, side in
            let t = V(side * (0.065 + 0.050 * small), H + (0.31 + 0.06 * small) * H / 1.75, 0.085 + 0.075 * small); top = t
            return (S + V(-side * 0.030, -0.105 * H / 1.75, 0.92 * min(l1, l2)), { simd_normalize(t - $0) }, V(-side * 0.55, 0.05, 0.85)) }) else { return nil }
        palette = arm.palette; let held = arm.held, G = held(arm.grip)
        meshes = CityUmbrella.allCases.compactMap { CityGarment(Self.make($0, grip: G, up: arm.up, top: top, scale: H / 1.75) { held.from + held.q.inverse.act($0 - held.to) }, device: device) }
        if meshes.count < CityUmbrella.allCases.count { return nil }
    }

    static func arm(_ a: CityAvatar, device: MTLDevice, carry: Carry) -> Arm? {
        guard a.bones == 80 else { return nil }
        let n = a.vertices.length / 44, raw = a.vertices.contents(); var skin: [(V, SIMD4<Int32>, SIMD4<Float>)] = []
        for i in 0..<n {
            let q = raw + i * 44; func f(_ o: Int) -> Float { q.loadUnaligned(fromByteOffset: o, as: Float.self) }
            let j = q.loadUnaligned(fromByteOffset: 32, as: UInt32.self), w = q.loadUnaligned(fromByteOffset: 36, as: UInt32.self); var b = SIMD4<Int32>.zero, g = SIMD4<Float>.zero
            for k in 0..<4 { b[k] = Int32((j >> (8 * UInt32(k))) & 255); g[k] = Float((w >> (8 * UInt32(k))) & 255) / 255 }
            for k in 0..<4 where g[k] > 0 && b[k] >= Self.clavicle && b[k] <= 71 { skin.append((V(f(0), f(4), f(8)), b, g)); break }
        }
        // A joint lies where two neighbouring bones share the skin.
        func joint(_ a: Int32, _ b: Int32) -> V? {
            var c = V.zero, k: Float = 0
            for (p, j, w) in skin { var x: Float = 0, y: Float = 0; for i in 0..<4 { if j[i] == a { x = w[i] }; if j[i] == b { y = w[i] } }; let g = min(x, y); if g > 0.05 { c += p * g * g; k += g * g } }
            return k > 0 ? c / k : nil
        }
        guard let S = joint(Self.clavicle, Self.upper), let E = joint(Self.upper, Self.fore), let W = joint(Self.fore, Self.hand) else { return nil }
        let H = a.height, side: Float = S.x < 0 ? -1 : 1
        // Fingers: thumb first, three bones each.
        let base = (0..<5).map { joint(Self.hand, 57 + Int32($0) * 3) }; guard let thumb = base[0], let index = base[1] else { return nil }
        let knuckles = base[1...].compactMap { $0 }, K = knuckles.reduce(.zero, +) / Float(knuckles.count), little = knuckles.last!
        let d = simd_normalize(K - W); var t = index - little; if knuckles.count < 2 { t = thumb - K }; t = simd_normalize(t - d * simd_dot(t, d)); let palm = simd_cross(t, d) * -side      // the way the palm faces
        let l1 = simd_distance(S, E), l2 = simd_distance(E, W), way = carry(S, l1, l2, H, side), W1 = way.wrist, grip = K * 0.72 + W * 0.28 + palm * 0.030 * H / 1.75
        var Q = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), u = V(0, 1, 0), ahead = V(0, 0, 1)
        for _ in 0..<4 {
            let G = W1 + Q.act(grip - W); u = way.shaft(G); var f = way.forward; f = simd_normalize(f - u * simd_dot(f, u)); ahead = f
            Q = simd_quatf(simd_float3x3(f, u, simd_cross(f, u)) * simd_float3x3(d, t, simd_cross(d, t)).transpose)
        }
        // Bend the elbow so that shoulder and hand both fit.
        let reach = W1 - S, r = min(simd_length(reach), (l1 + l2) * 0.999), axis = simd_normalize(reach), along = (l1 * l1 - l2 * l2 + r * r) / (2 * r); var pole = V(side * 0.32, -1, -0.15); pole = simd_normalize(pole - axis * simd_dot(pole, axis))
        let E1 = S + axis * along + pole * sqrtf(max(l1 * l1 - along * along, 0)), q1 = simd_quatf(from: simd_normalize(E - S), to: simd_normalize(E1 - S))
        let bent = simd_quatf(from: q1.act(simd_normalize(W - E)), to: simd_normalize(W1 - E1)) * q1
        // The forearm shares the turn of the wrist.
        let x = simd_normalize(W1 - E1); var h0 = bent.act(t), h1 = Q.act(t); h0 = simd_normalize(h0 - x * simd_dot(h0, x)); h1 = simd_normalize(h1 - x * simd_dot(h1, x))
        let turn = atan2f(simd_dot(simd_cross(h0, h1), x), simd_dot(h0, h1)), q2 = simd_quatf(angle: turn * 0.55, axis: x) * bent
        var moves: [Move] = [Move(q: simd_quatf(angle: turn * 0.12, axis: simd_normalize(E1 - S)) * q1, from: S, to: S), Move(q: q2, from: E, to: E1), Move(q: Q, from: W, to: W1)]; let held = moves[2]
        // Close the fingers round the shaft.
        for f in 0..<5 {
            var m = held; let curl: [Float] = f == 0 ? [0.30, 0.45, 0.50] : [1.05, 1.45, 0.80]
            for k in 0..<3 {
                let b = Int32(57 + f * 3 + k); if let j = k == 0 ? base[f] : joint(b - 1, b) {
                    let ax = f == 0 ? simd_normalize(simd_cross(simd_normalize(thumb - W), palm)) : simd_normalize(simd_cross(d, palm)), q = m.q * simd_quatf(angle: curl[k], axis: ax); m = Move(q: q, from: j, to: m(j)) }
                moves.append(m)
            }
        }
        // The same motions, with the arm carried steadily from the moving shoulder.
        let frames = min(a.workStart, a.palette.length / (80 * 48)), bytes = frames * 80 * 48; guard let p = device.makeBuffer(length: bytes, options: .storageModeShared) else { return nil }
        memcpy(p.contents(), a.palette.contents(), bytes); let rows = p.contents().bindMemory(to: SIMD4<Float>.self, capacity: frames * 240)
        for f in 0..<frames {
            func at(_ b: Int, _ v: V) -> V { let k = (f * 80 + b) * 3, q = SIMD4(v, 1); return V(simd_dot(rows[k], q), simd_dot(rows[k + 1], q), simd_dot(rows[k + 2], q)) }
            let s = at(Int(Self.clavicle), S), k = (f * 80 + Self.spine) * 3, m = simd_float3x3(rows: [V(rows[k].x, rows[k].y, rows[k].z), V(rows[k + 1].x, rows[k + 1].y, rows[k + 1].z), V(rows[k + 2].x, rows[k + 2].y, rows[k + 2].z)])
            let sway = simd_slerp(simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), simd_quatf(m), 0.35)
            for (i, mv) in moves.enumerated() {
                let q = simd_float3x3(sway * mv.q), o = s + sway.act(mv.to - S) - q * mv.from, k = (f * 80 + Int(Self.upper) + i) * 3
                for r in 0..<3 { rows[k + r] = SIMD4(q[0][r], q[1][r], q[2][r], o[r]) }
            }
        }
        return Arm(palette: p, side: side, held: held, grip: grip, up: u, forward: ahead)
    }

    /// Builds an umbrella open over the head; `rest` takes a point back to the hand's place in the unposed scan.
    private static func make(_ kind: CityUmbrella, grip G: V, up u: V, top: V, scale k: Float, rest: (V) -> V) -> CityTailor.Cut {
        var out = CityTailor.Cut(); let paper = kind == .paper, ribs = paper ? 24 : 8, R: Float = (paper ? 0.50 : 0.54) * (0.4 + 0.6 * k), drop: Float = (paper ? 0.17 : 0.215) * (0.4 + 0.6 * k)
        let a = simd_normalize(simd_cross(u, V(0, 0, 1))), b = simd_cross(a, u)
        func grid(_ cols: Int, _ rows: Int, _ slot: UInt32, _ at: (Int, Int) -> (V, SIMD2<Float>)) {
            let base = UInt32(out.verts.count), pts = (0..<rows).flatMap { r in (0..<cols).map { at($0, r) } }, p = pts.map { rest($0.0) }; var nrm = [V](repeating: .zero, count: p.count)
            for r in 0..<(rows - 1) { for c in 0..<(cols - 1) { let i = r * cols + c, j = i + 1, l = i + cols, m = l + 1, q = simd_cross(p[j] - p[l], p[m] - p[i]); for x in [i, j, l, m] { nrm[x] += q }; for x in [i, j, l, j, m, l] { out.index.append(base + UInt32(x)) } } }
            for i in p.indices { let v = simd_length(nrm[i]) > 1e-12 ? simd_normalize(nrm[i]) : V(0, 1, 0); out.verts.append(.init(p: (p[i].x, p[i].y, p[i].z), n: (v.x, v.y, v.z), uv: (pts[i].1.x, pts[i].1.y), j: UInt32(hand), w: 255, m: 4 + slot)) }
        }
        func tube(_ path: [(V, Float)], _ n: Int, _ slot: UInt32) {
            grid(n + 1, path.count, slot) { c, r in
                let t = simd_normalize(path[min(r + 1, path.count - 1)].0 - path[max(r - 1, 0)].0), s = simd_normalize(simd_cross(t, abs(t.z) < 0.8 ? V(0, 0, 1) : V(1, 0, 0))), w = simd_cross(t, s), g = Float(c) / Float(n) * 2 * .pi
                return (path[r].0 + (s * cosf(g) + w * sinf(g)) * path[r].1, SIMD2(Float(c) / Float(n) * 0.1, Float(r) * 0.05)) }
        }
        /// Height and reach of the canopy, `f` from the middle to the rim, `s` from rib to rib.
        func cloth(_ rib: Int, _ s: Float, _ f: Float) -> V {
            let step = 2 * Float.pi / Float(ribs), g = (Float(rib) + s) * step, chord = cosf(step / 2) / cosf((s - 0.5) * step), slack = 1 - (paper ? 0 : 0.035) * 4 * s * (1 - s) * f
            let r = R * f * chord * slack, y = -drop * powf(f, paper ? 1.12 : 1.75) + (paper ? 0 : 0.010 * 4 * s * (1 - s) * f); return top + u * y + (a * cosf(g) + b * sinf(g)) * r
        }
        for lod in 0..<3 {
            let first = out.index.count, across = [paper ? 2 : 6, paper ? 1 : 3, 1][lod], down = [12, 6, 3][lod], step = lod == 2 && paper ? 3 : 1, sides = [12, 7, 4][lod], edge: Float = paper ? 0.86 : 0.965
            for i in stride(from: 0, to: ribs, by: step) {
                func panel(_ f0: Float, _ f1: Float, _ rows: Int, _ slot: UInt32) { grid(across + 1, rows + 1, slot) { c, r in let s = Float(c) / Float(across) * Float(step), f = f0 + (f1 - f0) * Float(r) / Float(rows); return (cloth(i, s, max(f, 0.004)), SIMD2((Float(i) + s) / Float(ribs) * 2, f * 0.6)) } }
                panel(0, edge, down, kind == .cotton && i % 2 == 1 ? 1 : 0); panel(edge, 1, 1, kind == .cotton && i % 2 == 0 ? 0 : 1)
                if lod == 0 {      // ribs under the cloth, and the struts that hold them open
                    tube((0...6).map { (cloth(i, 0, 0.03 + 0.965 * Float($0) / 6) - u * 0.004, paper ? 0.0026 : 0.0017) }, 5, 2)
                    let mid = cloth(i, 0, 0.5) - u * 0.005; tube([(top - u * (drop * 1.05 + 0.02), 0.0015), (mid, 0.0015)], 4, 2)
                }
            }
            let down1 = simd_dot(G - top, u), foot = G - u * 0.075 * k, thick: Float = paper ? 0.0085 : 0.0055
            tube([(top + u * 0.045, 0.0015), (top + u * 0.040, 0.004), (top + u * 0.004, 0.0055), (top, thick), (top + u * (down1 + 0.075 * k), thick)], sides, 2)
            if lod < 2 { let y = drop * 1.05 + 0.02; tube([(top - u * (y - 0.018), 0.006), (top - u * (y - 0.016), 0.012), (top - u * (y + 0.018), 0.012), (top - u * (y + 0.020), 0.006)], sides, 2) }      // runner
            var h: [(V, Float)] = [(G + u * 0.078 * k, 0.006), (G + u * 0.075 * k, 0.0115), (G, 0.0125), (foot, 0.0115)]
            if kind == .cotton { let c: Float = 0.030; for q in 1...8 { let g = Float(q) / 8 * .pi * 1.05; h.append((foot + b * (c - c * cosf(g)) - u * (0.02 + c * sinf(g)), 0.0098)) }; h.append((h.last!.0 + u * 0.004, 0.001)) } else { h += [(foot - u * 0.03, 0.0115), (foot - u * 0.032, 0.001)] }
            tube(h, sides, 3); out.lods.append((first, out.index.count - first))
        }
        return out
    }
}
