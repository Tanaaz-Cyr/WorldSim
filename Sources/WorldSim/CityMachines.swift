import simd

/// The machines of a modern building site, in metres, working end along +z.
enum CityMachines {
    private typealias V = SIMD3<Float>
    static func make(_ kind: CityProp, _ f: inout CityForge) {
        let yellow = rgb(0.56, 0.36, 0.03), steel = rgb(0.20, 0.20, 0.21), dark = rgb(0.03, 0.03, 0.032)
        switch kind {
        case .craneTop:
            // Jib, counter-jib and the driver's cab, turning on the mast.
            f.box(-0.95, 0.95, -0.25, 0.35, -0.95, 0.95, Mat.paint, steel, bottom: true); let n = 17, L: Float = 29.5
            for s in [Float(-0.62), 0.62] { f.beam(V(s, 0.5, -9.5), V(s, 0.5, L), 0.15, Mat.paint, yellow) }; f.beam(V(0, 1.55, 0.6), V(0, 1.45, L - 0.6), 0.15, Mat.paint, yellow)
            for i in 0..<n { let z0 = 0.6 + Float(i) * (L - 1.2) / Float(n), z1 = z0 + (L - 1.2) / Float(n), m = (z0 + z1) / 2; for s in [Float(-0.62), 0.62] { f.beam(V(s, 0.5, z0), V(0, 1.5, m), 0.065, Mat.paint, yellow); f.beam(V(0, 1.5, m), V(s, 0.5, z1), 0.065, Mat.paint, yellow) }; f.beam(V(-0.62, 0.5, z0), V(0.62, 0.5, z1), 0.05, Mat.paint, yellow) }
            for s in [Float(-0.5), 0.5] { f.beam(V(s, 0.4, 0), V(0, 5.6, 0), 0.16, Mat.paint, yellow) }; f.beam(V(0, 5.6, 0), V(0, 1.5, 19), 0.06, Mat.metal, steel); f.beam(V(0, 5.6, 0), V(0, 1.5, 9), 0.06, Mat.metal, steel); f.beam(V(0, 5.6, 0), V(0, 0.6, -9), 0.06, Mat.metal, steel)
            f.box(-0.6, 0.6, 0.42, 0.5, -9.4, -1, Mat.metalPlate, steel * 1.6, bottom: true); f.box(-0.75, 0.75, -1.15, 0.9, -9.6, -7.2, Mat.concrete, rgb(0.40, 0.39, 0.37), bottom: true)
            f.box(0.95, 2.15, -1.55, 0.45, 0.3, 1.9, Mat.paint, rgb(0.58, 0.57, 0.54), bottom: true); f.box(0.99, 2.11, -1.15, 0.20, 1.9, 1.93, Mat.glass, rgb(0.05, 0.07, 0.08)); f.box(2.15, 2.18, -1.1, 0.20, 0.5, 1.75, Mat.glass, rgb(0.05, 0.07, 0.08))
        case .craneHook:
            f.box(-0.28, 0.28, 1.35, 2.0, -0.14, 0.14, Mat.paint, yellow, bottom: true); f.beam(V(0, 1.35, 0), V(0, 0.9, 0), 0.09, Mat.metal, steel)
            for (x, z) in [(Float(-0.9), Float(0.25)), (0.9, 0.25), (-0.9, -0.25), (0.9, -0.25)] { f.beam(V(0, 0.95, 0), V(x, 0.05, z), 0.03, Mat.metal, steel) }
            for i in 0..<3 { for k in 0..<4 { f.box(-1.5, 1.5, -0.35 + Float(i) * 0.13, -0.24 + Float(i) * 0.13, -0.42 + Float(k) * 0.215, -0.23 + Float(k) * 0.215, Mat.planks, rgb(0.42, 0.31, 0.18) * (0.85 + 0.1 * Float((i + k) % 3)), bottom: true) } }
        case .craneRope:
            for x in [Float(-0.16), 0.16] { f.beam(V(x, 0, 0), V(x, 2.05, 0), 0.045, Mat.metal, steel) }
        case .digger:
            // Tracks, house, and an arm that reaches down in front.
            for s in [Float(-1), 1] { let x0 = s * 1.15 - 0.27, x1 = s * 1.15 + 0.27; f.box(x0, x1, 0.16, 0.86, -1.55, 1.55, Mat.metal, dark); f.box(x0, x1, 0.02, 0.70, -1.35, 1.35, Mat.metal, dark); for k in 0..<12 { let z = -1.5 + Float(k) * 0.27; f.box(x0 - 0.02, x1 + 0.02, 0.84, 0.90, z, z + 0.14, Mat.metal, steel * 0.8) }; for z in [Float(-1.15), -0.4, 0.4, 1.15] { f.box(x0 - 0.03, x1 + 0.03, 0.28, 0.68, z - 0.19, z + 0.19, Mat.metal, steel) } }
            f.box(-0.95, 0.95, 0.5, 0.95, -0.9, 0.9, Mat.metal, dark); f.box(-1.28, 1.28, 0.98, 1.95, -2.15, 0.45, Mat.paint, yellow, bottom: true); f.box(-1.28, 1.28, 1.0, 1.75, -2.45, -2.15, Mat.paint, dark); f.box(-0.25, 1.28, 1.05, 1.5, 0.45, 1.15, Mat.paint, yellow, bottom: true)
            f.box(-1.28, -0.33, 1.05, 2.75, -0.25, 1.30, Mat.paint, yellow, top: Mat.paint, topCol: yellow, bottom: true); f.box(-1.20, -0.41, 1.55, 2.62, 1.30, 1.32, Mat.glass, rgb(0.05, 0.07, 0.08)); for x in [Float(-1.30), -0.33] { f.box(x, x + 0.02, 1.65, 2.60, -0.12, 1.15, Mat.glass, rgb(0.05, 0.07, 0.08)) }; f.cylinder(0.8, -1.6, 1.95, 2.45, 0.06, 0.06, 8, Mat.metal, dark)
            let a = V(0.25, 1.45, 0.8), b = V(0.25, 3.75, 2.6), c = V(0.25, 2.95, 4.75), d = V(0.25, 0.75, 4.15); f.beam(a, b, 0.42, Mat.paint, yellow); f.beam(b, c, 0.38, Mat.paint, yellow); f.beam(c + V(0, 0.3, 0.1), d, 0.28, Mat.paint, yellow)
            f.beam(a + V(0, -0.1, 0.45), V(0.25, 3.1, 2.75), 0.11, Mat.metal, rgb(0.5, 0.5, 0.5)); f.beam(V(0.25, 3.95, 3.2), c + V(0, 0.45, 0), 0.11, Mat.metal, rgb(0.5, 0.5, 0.5))
            // The bucket, with teeth.
            let q = [V(0, 0.85, 4.3), V(0, 0.55, 4.55), V(0, 0.05, 4.35), V(0, 0.0, 3.75), V(0, 0.35, 3.45)]; for i in 0..<4 { let l = V(-0.25, 0, 0), r = V(0.75, 0, 0); f.quad(q[i] + l, q[i] + r, q[i + 1] + r, q[i + 1] + l, Mat.metal, steel * 0.8) }; for x in [Float(-0.25), 0.75] { for i in 1..<4 { f.tri(q[0] + V(x, 0, 0), q[i] + V(x, 0, 0), q[i + 1] + V(x, 0, 0), Mat.metal, steel * 0.7) } }; for k in 0..<4 { let x = -0.18 + Float(k) * 0.28; f.beam(V(x, 0.36, 3.5), V(x, 0.50, 3.25), 0.07, Mat.metal, steel) }
        default: break
        }
    }
}
