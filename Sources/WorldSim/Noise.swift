import Foundation

@inline(__always) func clampf(_ x: Float, _ a: Float, _ b: Float) -> Float {
    if x < a { return a }
    if x > b { return b }
    return x
}

@inline(__always) func clampd(_ x: Double, _ a: Double, _ b: Double) -> Double {
    if x < a { return a }
    if x > b { return b }
    return x
}

@inline(__always) func lerpf(_ a: Float, _ b: Float, _ t: Float) -> Float {
    a + (b - a) * t
}

@inline(__always) func mixf(_ a: Float, _ b: Float, _ t: Float) -> Float {
    a + (b - a) * t
}

@inline(__always) func smoothstepf(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
    if e0 == e1 { return x < e0 ? 0 : 1 }
    let t = clampf((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)
}

@inline(__always) func smoothstepd(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
    if e0 == e1 { return x < e0 ? 0 : 1 }
    let t = clampd((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)
}

@inline(__always) func mix3(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
    a + (b - a) * t
}

@inline(__always) func fractf(_ x: Float) -> Float {
    x - floor(x)
}

/// Small, fast, deterministic random number generator.
struct SplitMix64 {
    var state: UInt64

    init(seed: UInt64) {
        state = seed &+ 0x9E3779B97F4A7C15
    }

    @inline(__always) mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    @inline(__always) mutating func nextFloat() -> Float {
        Float(next() >> 40) / Float(1 << 24)
    }

    @inline(__always) mutating func nextDouble() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }

    @inline(__always) mutating func range(_ lo: Float, _ hi: Float) -> Float {
        lo + (hi - lo) * nextFloat()
    }

    @inline(__always) mutating func int(_ upper: Int) -> Int {
        Int(next() % UInt64(max(upper, 1)))
    }
}

/// Classic 3D simplex noise. Returns values in roughly [-1, 1].
struct SimplexNoise3D {
    private var perm = [UInt8](repeating: 0, count: 512)
    private var perm12 = [UInt8](repeating: 0, count: 512)

    init(seed: UInt64) {
        var rng = SplitMix64(seed: seed ^ 0xA5A5_5A5A_1234_5678)
        var p = Array(0..<256)
        for i in stride(from: 255, through: 1, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            p.swapAt(i, j)
        }
        for i in 0..<512 {
            let v = UInt8(p[i & 255])
            perm[i] = v
            perm12[i] = v % 12
        }
    }

    @inline(__always) private func corner(_ gi: UInt8, _ x: Float, _ y: Float, _ z: Float) -> Float {
        switch gi {
        case 0: return x + y
        case 1: return -x + y
        case 2: return x - y
        case 3: return -x - y
        case 4: return x + z
        case 5: return -x + z
        case 6: return x - z
        case 7: return -x - z
        case 8: return y + z
        case 9: return -y + z
        case 10: return y - z
        default: return -y - z
        }
    }

    func noise(_ x: Float, _ y: Float, _ z: Float) -> Float {
        let F3: Float = 1.0 / 3.0
        let G3: Float = 1.0 / 6.0

        let s = (x + y + z) * F3
        let i = Int(floorf(x + s))
        let j = Int(floorf(y + s))
        let k = Int(floorf(z + s))

        let t = Float(i + j + k) * G3
        let x0 = x - (Float(i) - t)
        let y0 = y - (Float(j) - t)
        let z0 = z - (Float(k) - t)

        var i1: Int = 0, j1: Int = 0, k1: Int = 0
        if x0 >= y0 {
            if y0 >= z0 {
                i1 = 1; j1 = 0; k1 = 0
            } else if x0 >= z0 {
                i1 = 1; j1 = 0; k1 = 0
            } else {
                i1 = 0; j1 = 0; k1 = 1
            }
        } else {
            if y0 < z0 {
                i1 = 0; j1 = 0; k1 = 1
            } else if x0 < z0 {
                i1 = 0; j1 = 1; k1 = 0
            } else {
                i1 = 0; j1 = 1; k1 = 0
            }
        }

        var i2: Int = 0, j2: Int = 0, k2: Int = 0
        if x0 >= y0 {
            if y0 >= z0 {
                i2 = 1; j2 = 1; k2 = 0
            } else if x0 >= z0 {
                i2 = 1; j2 = 0; k2 = 1
            } else {
                i2 = 1; j2 = 0; k2 = 1
            }
        } else {
            if y0 < z0 {
                i2 = 0; j2 = 1; k2 = 1
            } else if x0 < z0 {
                i2 = 0; j2 = 1; k2 = 1
            } else {
                i2 = 1; j2 = 1; k2 = 0
            }
        }

        let x1 = x0 - Float(i1) + G3
        let y1 = y0 - Float(j1) + G3
        let z1 = z0 - Float(k1) + G3
        let x2 = x0 - Float(i2) + 2.0 * G3
        let y2 = y0 - Float(j2) + 2.0 * G3
        let z2 = z0 - Float(k2) + 2.0 * G3
        let x3 = x0 - 1.0 + 3.0 * G3
        let y3 = y0 - 1.0 + 3.0 * G3
        let z3 = z0 - 1.0 + 3.0 * G3

        let ii = i & 255
        let jj = j & 255
        let kk = k & 255

        let gi0 = Int(perm12[ii + Int(perm[jj + Int(perm[kk])])])
        let gi1 = Int(perm12[ii + i1 + Int(perm[jj + j1 + Int(perm[kk + k1])])])
        let gi2 = Int(perm12[ii + i2 + Int(perm[jj + j2 + Int(perm[kk + k2])])])
        let gi3 = Int(perm12[ii + 1 + Int(perm[jj + 1 + Int(perm[kk + 1])])])

        var n0: Float = 0.6 - x0 * x0 - y0 * y0 - z0 * z0
        if n0 < 0 {
            n0 = 0
        } else {
            n0 *= n0
            n0 *= n0 * corner(UInt8(gi0), x0, y0, z0)
        }

        var n1: Float = 0.6 - x1 * x1 - y1 * y1 - z1 * z1
        if n1 < 0 {
            n1 = 0
        } else {
            n1 *= n1
            n1 *= n1 * corner(UInt8(gi1), x1, y1, z1)
        }

        var n2: Float = 0.6 - x2 * x2 - y2 * y2 - z2 * z2
        if n2 < 0 {
            n2 = 0
        } else {
            n2 *= n2
            n2 *= n2 * corner(UInt8(gi2), x2, y2, z2)
        }

        var n3: Float = 0.6 - x3 * x3 - y3 * y3 - z3 * z3
        if n3 < 0 {
            n3 = 0
        } else {
            n3 *= n3
            n3 *= n3 * corner(UInt8(gi3), x3, y3, z3)
        }

        return 28.0 * (n0 + n1 + n2 + n3)
    }

    /// Fractal Brownian motion, normalized to roughly [-1, 1].
    func fbm(_ x: Float, _ y: Float, _ z: Float, octaves: Int, lacunarity: Float = 2.0, gain: Float = 0.5) -> Float {
        var sum: Float = 0
        var amp: Float = 1
        var norm: Float = 0
        var px = x, py = y, pz = z
        for _ in 0..<octaves {
            sum += amp * noise(px, py, pz)
            norm += amp
            amp *= gain
            px *= lacunarity
            py *= lacunarity
            pz *= lacunarity
        }
        return sum / norm
    }

    /// Ridged multifractal, output in [0, 1] with sharp crests.
    func ridged(_ x: Float, _ y: Float, _ z: Float, octaves: Int, lacunarity: Float = 2.1, gain: Float = 0.5) -> Float {
        var sum: Float = 0
        var amp: Float = 1
        var norm: Float = 0
        var px = x, py = y, pz = z
        for _ in 0..<octaves {
            let n = 1.0 - abs(noise(px, py, pz))
            sum += amp * n * n
            norm += amp
            amp *= gain
            px *= lacunarity
            py *= lacunarity
            pz *= lacunarity
        }
        return sum / norm
    }
}
