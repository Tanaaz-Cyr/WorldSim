import Foundation
import simd

/// The crops of the fields: how each one is planted, how it looks through the year, and its plant models.
///
/// A crop instance packs its colour into `rot.z`, and into `rot.w` a random seed (the fraction) plus
///   its height in 1/32 (0 = as modelled)
///   + 64 × (what it lacks: 1 = no ears or fruit, 2 = bare of leaves too)
///   + 256 × (how ripe the fruit is, 0…7) + 2048 if in flower + 4096 if the height is a share of the foliage instead.
struct CityCropLook {
    /// The working year of a crop, in days from 1 January (northern hemisphere, about 45°); days past 365 fall in the next year.
    struct Calendar {
        var sow: Float, grown: Float, turn: Float, ripe: Float, cut: Float
        /// When the stubble is ploughed in (= `cut` for crops that leave none).
        var clear: Float
        var flower: ClosedRange<Float> = -1...(-1)
        /// Sown in autumn: stands short and green through the winter and shoots up in spring.
        var winter = false
    }
    /// Trees and vines: leaves open, colour and fall; fruit sets, ripens and is picked. Evergreens never drop their leaves.
    struct Orchard { var leaf: Float = -1; var fall: Float = -1; var set: Float; var ripe: Float; var picked: Float }
    enum Year { case field(Calendar), orchard(Orchard) }
    let kind: CityTreeKind
    /// Distance between plants (or tiles of plants) across and along the rows, in metres.
    let step: SIMD2<Float>
    let year: Year
    var height: Float = 1
    /// Colour in growth and when ripe. For geometry leaves 0.2 leaves the model's own green alone.
    var green = SIMD3<Float>(repeating: 0.2)
    var ripe = SIMD3<Float>(0.78, 0.62, 0.22)
    var paddy = false
    var ridged = true
    var single = false

    static func of(_ name: String) -> CityCropLook {
        let blade = rgb(0.13, 0.24, 0.045)
        switch name {
        case "Wheat": return .init(kind: .wheat, step: [1.9, 1.9], year: .field(.init(sow: 278, grown: 515, turn: 528, ripe: 560, cut: 574, clear: 606, winter: true)), height: 0.95, green: blade, ripe: rgb(0.60, 0.40, 0.085))
        case "Rye": return .init(kind: .wheat, step: [1.9, 1.9], year: .field(.init(sow: 268, grown: 505, turn: 520, ripe: 550, cut: 564, clear: 600, winter: true)), height: 1.4, green: rgb(0.12, 0.21, 0.085), ripe: rgb(0.46, 0.37, 0.17))
        case "Barley": return .init(kind: .barley, step: [1.9, 1.9], year: .field(.init(sow: 78, grown: 158, turn: 170, ripe: 198, cut: 212, clear: 246)), height: 0.85, green: rgb(0.17, 0.27, 0.07), ripe: rgb(0.66, 0.52, 0.22))
        case "Oats": return .init(kind: .oats, step: [1.9, 1.9], year: .field(.init(sow: 84, grown: 168, turn: 184, ripe: 212, cut: 226, clear: 260)), height: 1.0, green: rgb(0.11, 0.22, 0.09), ripe: rgb(0.58, 0.48, 0.25))
        case "Millet": return .init(kind: .millet, step: [1.9, 1.9], year: .field(.init(sow: 138, grown: 208, turn: 218, ripe: 246, cut: 260, clear: 290)), height: 1.2, green: rgb(0.13, 0.25, 0.04), ripe: rgb(0.42, 0.31, 0.08))
        case "Sorghum": return .init(kind: .sorghum, step: [2.1, 2.0], year: .field(.init(sow: 132, grown: 215, turn: 240, ripe: 272, cut: 284, clear: 312)), ripe: rgb(0.66, 0.25, 0.48))
        case "Rice": return .init(kind: .rice, step: [1.9, 1.9], year: .field(.init(sow: 128, grown: 215, turn: 228, ripe: 260, cut: 274, clear: 305)), height: 0.8, green: rgb(0.13, 0.31, 0.035), ripe: rgb(0.50, 0.43, 0.09), paddy: true, ridged: false)
        case "Flax": return .init(kind: .flax, step: [1.9, 1.9], year: .field(.init(sow: 95, grown: 160, turn: 190, ripe: 214, cut: 224, clear: 224, flower: 158...186)), height: 0.8, green: rgb(0.13, 0.23, 0.09), ripe: rgb(0.40, 0.30, 0.12))
        case "Maize": return .init(kind: .maize, step: [2.25, 2.25], year: .field(.init(sow: 122, grown: 200, turn: 238, ripe: 272, cut: 292, clear: 322)), ripe: rgb(0.82, 0.25, 0.67))
        case "Sugarcane": return .init(kind: .cane, step: [2.4, 2.4], year: .field(.init(sow: 62, grown: 262, turn: 280, ripe: 335, cut: 350, clear: 360)), ripe: rgb(0.36, 0.24, 0.26), ridged: false)
        case "Bananas": return .init(kind: .banana, step: [3.0, 2.8], year: .orchard(.init(set: -400, ripe: -300, picked: 800)), ridged: false, single: true)
        case "Taro": return .init(kind: .taro, step: [2.0, 2.0], year: .field(.init(sow: 85, grown: 185, turn: 275, ripe: 315, cut: 325, clear: 325)), ripe: rgb(0.34, 0.22, 0.20), paddy: true, ridged: false)
        case "Grapes": return .init(kind: .vine, step: [2.3, 2.4], year: .orchard(.init(leaf: 98, fall: 312, set: 178, ripe: 255, picked: 276)), green: rgb(0.15, 0.25, 0.045), ripe: rgb(0.38, 0.22, 0.04), ridged: false)
        case "Olives": return .init(kind: .olive, step: [6.0, 6.0], year: .orchard(.init(set: 205, ripe: 312, picked: 338)), green: rgb(0.150, 0.180, 0.105), ridged: false, single: true)
        case "Figs": return .init(kind: .fig, step: [5.4, 5.4], year: .orchard(.init(leaf: 95, fall: 318, set: 172, ripe: 236, picked: 268)), green: rgb(0.095, 0.185, 0.035), ripe: rgb(0.34, 0.27, 0.04), ridged: false, single: true)
        case "Dates": return .init(kind: .datePalm, step: [6.6, 6.6], year: .orchard(.init(set: 125, ripe: 245, picked: 300)), ridged: false, single: true)
        case "Peas": return .init(kind: .peas, step: [2.0, 2.0], year: .field(.init(sow: 80, grown: 145, turn: 168, ripe: 194, cut: 204, clear: 204, flower: 132...158)), green: rgb(0.13, 0.27, 0.06), ripe: rgb(0.42, 0.34, 0.11))
        case "Lentils": return .init(kind: .beans, step: [2.0, 2.0], year: .field(.init(sow: 84, grown: 155, turn: 172, ripe: 200, cut: 210, clear: 210)), height: 0.7, green: rgb(0.17, 0.25, 0.10), ripe: rgb(0.44, 0.32, 0.15))
        case "Chickpeas": return .init(kind: .beans, step: [2.0, 2.0], year: .field(.init(sow: 88, grown: 165, turn: 184, ripe: 212, cut: 222, clear: 222)), height: 0.9, green: rgb(0.15, 0.26, 0.09), ripe: rgb(0.50, 0.38, 0.15))
        case "Soybeans": return .init(kind: .beans, step: [2.0, 2.0], year: .field(.init(sow: 132, grown: 212, turn: 246, ripe: 272, cut: 284, clear: 284)), height: 1.5, green: rgb(0.10, 0.23, 0.035), ripe: rgb(0.40, 0.29, 0.08))
        case "Potatoes": return .init(kind: .potato, step: [2.1, 2.0], year: .field(.init(sow: 108, grown: 172, turn: 218, ripe: 246, cut: 260, clear: 260, flower: 166...196)), green: rgb(0.095, 0.20, 0.035), ripe: rgb(0.30, 0.25, 0.06))
        case "Turnips": return .init(kind: .turnip, step: [2.0, 2.0], year: .field(.init(sow: 188, grown: 268, turn: 330, ripe: 372, cut: 384, clear: 384)), ripe: rgb(0.30, 0.20, 0.20))
        case "Vegetables": return .init(kind: .cabbage, step: [2.1, 2.0], year: .field(.init(sow: 98, grown: 192, turn: 290, ripe: 350, cut: 326, clear: 326)), ripe: rgb(0.24, 0.20, 0.19))
        default: return .init(kind: .wheat, step: [1.9, 1.9], year: .field(.init(sow: 278, grown: 515, turn: 528, ripe: 560, cut: 574, clear: 606, winter: true)), height: 0.9, green: blade, ripe: rgb(0.55, 0.40, 0.12))
        }
    }

    struct State {
        var colour = SIMD3<Float>.zero, height: Float = 0, foliage: Float = 1, ripeness: Float = 0
        var fruit = false, bare = false, flower = false
    }
    private static func ease(_ x: Float) -> Float { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }
    private static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * t }

    /// What the plants of a field look like on a day of the northern year. Nil is bare, worked soil.
    /// `strength` is how marked the seasons are here. Where there is no winter a field is sown again soon after
    /// each harvest, and `roll` (0…1) puts neighbouring fields at different points of that cycle.
    func state(day: Double, strength k: Float, roll: Float) -> State? {
        let tropical = k < 0.35
        // Spring comes later, and with it the whole year's work, the nearer the pole.
        let doy = Float((day - Double(k - 0.67) * 55).truncatingRemainder(dividingBy: 365) + 365).truncatingRemainder(dividingBy: 365)
        switch year {
        case .field(let c):
            var t: Float
            if tropical { let start = c.winter ? c.grown - 95 : c.sow, cycle = Double(c.clear - start) + 32; t = start + Float((day + Double(roll) * cycle).truncatingRemainder(dividingBy: cycle)); if t < start { t += Float(cycle) } }
            else { t = doy; while t < c.sow { t += 365 }; while t - 365 >= c.sow { t -= 365 } }
            let up = (tropical && c.winter ? c.grown - 95 : c.sow) + 7
            if t < up || t >= c.clear { return nil }
            let straw = Self.mix(ripe, .init(repeating: (ripe.x + ripe.y + ripe.z) / 3), 0.25) * 0.92
            if t >= c.cut { return State(colour: straw, height: 0.16 * height) }
            var s = State()
            let g: Float = c.winter && !tropical ? 0.15 * Self.ease((t - up) / 40) + 0.85 * Self.ease((t - 432) / (c.grown - 432)) : Self.ease((t - up) / (c.grown - up))
            s.height = height * max(0.07, g)
            // Seedlings are pale and yellowish; the green deepens as they grow, then drains away as they ripen.
            let seedling = green * SIMD3(1.45, 1.25, 1.1), r = min(1, max(0, (t - c.turn) / (c.ripe - c.turn)))
            s.colour = Self.mix(Self.mix(seedling, green, min(1, g * 1.6)), ripe, Self.ease(r)); s.ripeness = Self.ease((t - c.grown) / (c.ripe - c.grown))
            s.fruit = t >= c.grown - 9; s.flower = c.flower.contains(t); return s
        case .orchard(let o):
            let t = tropical ? Float((day + Double(roll) * 365).truncatingRemainder(dividingBy: 365) + 365).truncatingRemainder(dividingBy: 365) : doy
            var s = State(colour: green); s.fruit = t >= o.set && t < o.picked; s.ripeness = Self.ease((t - o.set) / (o.ripe - o.set))
            guard o.leaf >= 0, !tropical else { return s }
            s.foliage = min(Self.ease((t - o.leaf) / 34), 1 - Self.ease((t - o.fall) / 26)); s.bare = s.foliage < 0.03
            s.colour = Self.mix(green * (1 + 0.5 * (1 - Self.ease((t - o.leaf) / 60))), ripe, Self.ease((t - o.fall + 34) / 34)); return s
        }
    }
}

extension CityCropLook {
    /// What a field asks of the people who work it.
    enum Work { case plough, sow, tend, harvest, clear, pick, prune, rest }
    func work(day: Double, strength k: Float, roll: Float) -> Work {
        let tropical = k < 0.35, doy = Float((day - Double(k - 0.67) * 55).truncatingRemainder(dividingBy: 365) + 365).truncatingRemainder(dividingBy: 365)
        switch year {
        case .field(let c):      // the same clock as `state`
            var t: Float; let start = c.winter ? c.grown - 95 : c.sow
            if tropical { let cycle = Double(c.clear - start) + 32; t = start + Float((day + Double(roll) * cycle).truncatingRemainder(dividingBy: cycle)); if t < start { t += Float(cycle) }; if t >= c.clear { return .plough } }
            else { t = doy; while t < c.sow { t += 365 }; while t - 365 >= c.sow { t -= 365 }; if t >= c.clear { let left = c.sow + 365 - t; return left < 30 || t < c.clear + 10 ? .plough : .rest } }
            if t < (tropical ? start : c.sow) + 10 { return .sow }; if t >= c.cut { return .clear }; if t >= min(c.ripe, c.cut - 14) - 3 { return .harvest }
            return c.winter && !tropical && t > c.sow + 45 && t < 430 ? .rest : .tend
        case .orchard(let o):
            let t = tropical ? Float((day + Double(roll) * 365).truncatingRemainder(dividingBy: 365) + 365).truncatingRemainder(dividingBy: 365) : doy
            if t >= o.ripe - 8, t < o.picked { return .pick }; let open: Float = o.leaf >= 0 ? o.leaf : 85; if t >= open - 55, t < open { return .prune }; return t < open || t > o.picked + 25 && t > 300 ? .rest : .tend
        }
    }
}

/// The plants of one field, kept so that they can be aged as the days go by.
struct CityCropField {
    let look: CityCropLook, first: Int, count: Int, roll: Float
    /// Per plant: how many days it runs ahead or behind its neighbours, and its shade.
    var vary: [SIMD2<Float>] = []

    func grow(_ trees: inout [CityTreeInstance], day: Double, strength: Float) {
        // Plants a day apart look the same: work out each day once.
        let states = (-7...7).map { look.state(day: day + Double($0), strength: strength, roll: roll) }
        for i in 0..<count {
            let v = vary[i]; var t = trees[first + i]; defer { trees[first + i] = t }
            let seed = t.rot.w - floorf(t.rot.w)
            guard let s = states[Int(min(7, max(-7, v.x.rounded()))) + 7] else { t.posScale.w = -abs(t.posScale.w); continue }      // negative: nothing standing
            t.posScale.w = abs(t.posScale.w)
            let c = simd_clamp(s.colour * v.y, .zero, .one) * 255; t.rot.z = Float(max(2, Int(c.x) << 16 | Int(c.y) << 8 | Int(c.z)))
            let share = s.height > 0 ? s.height : s.foliage < 1 ? s.foliage : 0, h = share > 0 ? max(1, min(63, (share * 32).rounded())) : 0
            let ripe = look.kind == .banana ? 1 + 6 * seed : s.ripeness * 7
            t.rot.w = seed + h + (s.bare ? 128 : s.fruit ? 0 : 64) + 256 * ripe.rounded() + (s.flower ? 2048 : 0) + (s.height > 0 ? 0 : 4096)
        }
    }
}

extension CityMapLayout {
    /// The crops that really have a field here (a town with three fields does not grow six crops).
    var grown: [String] { let used = Set(farms.map(\.crop)); return crops.indices.filter { used.contains($0) }.map { crops[$0] } }
    var fieldNote: String { !farming ? "Farming not discovered yet" : "Crops grown here: " + (grown.isEmpty ? "none" : grown.joined(separator: ", ")) }
}

extension CityTreeKind {
    var isCrop: Bool { rawValue > CityTreeKind.grass.rawValue }
    /// Crops that stand as whole trees and are seen from as far as trees.
    var isOrchard: Bool { self == .olive || self == .fig || self == .datePalm }
    /// Rough height in world units, for culling.
    var height: Float {
        switch self {
        case .broadA: 0.27; case .broadB: 0.3; case .broadC: 0.33; case .firA: 0.38; case .firB: 0.28; case .palm: 0.25; case .acacia: 0.17; case .bush: 0.03; case .grass: 0.014
        case .datePalm: 0.27; case .olive, .fig: 0.11; case .banana: 0.09; case .cane: 0.08; case .maize, .sorghum: 0.055; case .vine: 0.045; case .wheat, .barley, .oats, .millet: 0.035
        default: 0.03
        }
    }
}

// MARK: - Plant models

extension CityTreeBuilder {
    // Vertex materials: 9 geometry leaf (shaded by the field's colour), 10 fixed colour, 11 ear in the field's colour, 12 fruit (green until ripe), 13 flower.
    private static func pack(_ c: SIMD3<Float>) -> Float {
        let q = simd_clamp(c, .zero, .one); return Float(Int(sqrtf(q.x) * 255) << 16 | Int(sqrtf(q.y) * 255) << 8 | Int(sqrtf(q.z) * 255))
    }
    /// Marks where the plant built since vertex `from` stands, so that young plants shrink towards their own root.
    private mutating func root(_ from: Int, _ p: SIMD3<Float>) { for i in from..<mesh.vertices.count { mesh.vertices[i].cx = p.x; mesh.vertices[i].cz = p.z } }
    private mutating func put(_ p: SIMD3<Float>, _ n: SIMD3<Float>, _ col: Float, _ across: Float, _ m: UInt32, _ ao: Float) {
        mesh.vertices.append(CityTreeVertex(px: p.x, py: p.y, pz: p.z, nx: n.x, ny: n.y, nz: n.z, u: col, v: across, m: m, ao: ao))
    }

    private enum Leaf { case blade, oval, heart }
    /// A leaf of real geometry: arches over by `droop` along its length and is folded along the midrib.
    private mutating func leaf(_ p0: SIMD3<Float>, _ dir: SIMD3<Float>, _ len: Float, _ wid: Float, droop: Float, _ segs: Int, _ col: SIMD3<Float>,
                               _ shape: Leaf = .blade, fold: Float = 0.25, m: UInt32 = 9, ao: (Float, Float) = (0.5, 1), ragged: Float = 0) {
        let c = Self.pack(col), flat = SIMD3(dir.x, 0, dir.z), h = simd_length_squared(flat) < 1e-6 ? SIMD3<Float>(1, 0, 0) : simd_normalize(flat), side = SIMD3(-h.z, 0, h.x), base = UInt32(mesh.vertices.count)
        var p = p0, d = simd_normalize(dir)
        for i in 0...segs {
            let t = Float(i) / Float(segs)
            var w: Float
            switch shape {
            case .blade: w = min(1, 0.55 + t * 2.5) * powf(1 - t, 0.75)
            case .oval: w = powf(sinf(.pi * min(1, 0.09 + 0.91 * t)), 0.65)
            case .heart: w = t < 0.12 ? 0.75 : powf(1 - (t - 0.12) / 0.88, 0.7) * 1.05
            }
            if ragged > 0, i > 0, i < segs { w *= 1 - ragged * rng.nextFloat() }
            var up = simd_cross(side, d); if up.y < 0 { up = -up }; let e = max(0.0008, w * wid / 2), a = ao.0 + (ao.1 - ao.0) * t
            put(p - side * e + up * e * fold, simd_normalize(up + side * fold), c, 0, m, a); put(p, up, c, 0.5, m, a * 0.92); put(p + side * e + up * e * fold, simd_normalize(up - side * fold), c, 1, m, a)
            if i < segs { p += d * len / Float(segs); d = simd_normalize(d + SIMD3(0, -droop / Float(segs), 0)) }
        }
        for i in 0..<UInt32(segs) { let a = base + i * 3; for s in 0..<UInt32(2) { mesh.indices += [a + s, a + s + 1, a + s + 4, a + s, a + s + 4, a + s + 3] } }
    }
    /// A pointed grain or bud: eight faces around a long axis.
    private mutating func bead(_ p: SIMD3<Float>, _ axis: SIMD3<Float>, _ len: Float, _ rad: Float, _ col: SIMD3<Float>, m: UInt32, ao: Float = 1) {
        let c = Self.pack(col), d = simd_normalize(axis), a = simd_normalize(simd_cross(d, abs(d.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0))), b = simd_cross(d, a), i = UInt32(mesh.vertices.count)
        put(p - d * len / 2, -d, c, 0.5, m, ao * 0.7); put(p + d * len / 2, d, c, 0.5, m, ao)
        for k in 0..<4 { let t = Float(k) * .pi / 2, n = a * cosf(t) + b * sinf(t); put(p + n * rad, n, c, 0.5, m, ao) }
        for k in 0..<UInt32(4) { let q = i + 2 + k, r = i + 2 + (k + 1) % 4; mesh.indices += [i, q, r, i + 1, r, q] }
    }
    /// A rounded fruit, root or head of leaves.
    private mutating func ball(_ p: SIMD3<Float>, _ r: SIMD3<Float>, _ lo: SIMD3<Float>, _ hi: SIMD3<Float>, m: UInt32, sides: Int = 8, rings: Int = 5) {
        let i = UInt32(mesh.vertices.count), w = UInt32(sides + 1)
        for j in 0...rings { let v = Float(j) / Float(rings), a = v * .pi; for s in 0...sides { let t = Float(s) / Float(sides) * 2 * .pi, n = SIMD3(sinf(a) * cosf(t), -cosf(a), sinf(a) * sinf(t)); put(p + n * r, simd_normalize(n / r), Self.pack(v < 0.55 ? lo : hi), 0.5, m, 0.6 + 0.4 * v) } }
        for j in 0..<UInt32(rings) { for s in 0..<UInt32(sides) { let a = i + j * w + s; mesh.indices += [a, a + 1, a + w + 1, a, a + w + 1, a + w] } }
    }
    private mutating func stem(_ pts: [(SIMD3<Float>, Float)], sides: Int, _ col: SIMD3<Float>, m: UInt32 = 10) {
        tube(pts, sides: sides, mat: m); let n = pts.count * (sides + 1), c = Self.pack(col)
        for i in (mesh.vertices.count - n)..<mesh.vertices.count { mesh.vertices[i].u = c; mesh.vertices[i].v = 0.5; mesh.vertices[i].ao = min(1, 0.5 + mesh.vertices[i].py * 0.5) }
    }

    /// Two metres square of standing straw, one metre tall.
    private mutating func straw(_ lod: Int, thick: Float = 1, spread: Float = 0.12) {
        let rows = [7, 5, 3][lod], per = [15, 8, 4][lod]
        for r0 in 0..<rows { for k in 0..<per {
            let x = (Float(r0) + 0.5) / Float(rows) * 2 - 1 + r(-0.05, 0.05), z = (Float(k) + r(0.1, 0.9)) / Float(per) * 2 - 1, a = r(-0.9, 0.9) + (k % 2 == 0 ? 0 : 1.57)
            let n0 = mesh.vertices.count; card(SIMD3(x, -0.04, z), simd_normalize(SIMD3(r(-spread, spread), 1, r(-spread, spread))), SIMD3(cosf(a), 0, sinf(a)), r(0.92, 1.12), [0.42, 0.7, 1.2][lod] * thick, normal: simd_normalize(SIMD3(r(-0.3, 0.3), 1, r(-0.3, 0.3))), mat: 7, ao: (0.30, 1.1)); root(n0, SIMD3(x, 0, z)) } }
    }
    /// Calls `f` for plants spread over a two-metre tile without lining up.
    private mutating func scatter(_ n: Int, _ f: (inout CityTreeBuilder, SIMD3<Float>, SIMD3<Float>) -> Void) {
        for i in 0..<n { let a = Float(i) * 2.39996, p = SIMD3((Float(i) + 0.5) / Float(n) * 2 - 1 + r(-0.06, 0.06), 0, ((Float(i) * 0.6180340).truncatingRemainder(dividingBy: 1) + r(-0.05, 0.05)) * 2 - 1); let n0 = mesh.vertices.count; f(&self, p, SIMD3(cosf(a), 0, sinf(a))); root(n0, p) }
    }

    static func crop(_ kind: CityTreeKind, lod: Int) -> CityTreeMesh {
        var b = CityTreeBuilder(seed: UInt64(kind.rawValue) &* 7919 &+ 53)
        let near = lod == 0, wide: Float = [1, 1.55, 2.6][lod], white = rgb(0.86, 0.86, 0.78)
        switch kind {
        case .wheat:      // stiff square ears, leaning a little
            b.straw(lod)
            b.scatter([190, 60, 0][lod]) { b, p, d in let y = b.r(0.90, 1.10); b.leaf(p + SIMD3(0, y - 0.42, 0), simd_normalize(SIMD3(0, 1, 0) + d * 0.05), 0.42, 0.008 * wide, droop: 0, 1, rgb(0.8, 0.8, 0.8), m: 11); b.bead(p + SIMD3(0, y + 0.04, 0) + d * 0.02, SIMD3(0, 1, 0) + d * 0.28, 0.115 * (near ? 1 : 1.4), 0.013 * wide, rgb(0.95, 0.95, 0.95), m: 11) }
        case .barley:     // ears hanging over, each with a brush of long awns
            b.straw(lod)
            b.scatter([150, 50, 0][lod]) { b, p, d in let y = b.r(0.88, 1.06), q = p + SIMD3(0, y, 0), e = simd_normalize(d + SIMD3(0, -0.35, 0)); b.leaf(q - SIMD3(0, 0.35, 0), SIMD3(0, 1, 0) + d * 0.1, 0.36, 0.008 * wide, droop: 0, 1, rgb(0.8, 0.8, 0.8), m: 11); b.bead(q + e * 0.05, e, 0.10, 0.011 * wide, rgb(0.9, 0.9, 0.9), m: 11)
                for k in 0..<(near ? 3 : 1) { b.leaf(q + e * 0.07, simd_normalize(e + SIMD3(-d.z, 0.3, d.x) * (Float(k) - 1) * 0.28), 0.17, 0.007 * wide * (near ? 1 : 2), droop: 0.2, 1, rgb(1, 1, 0.95), m: 11) } }
        case .oats:       // loose sprays of hanging grains
            b.straw(lod)
            b.scatter([64, 26, 0][lod]) { b, p, d in let y = b.r(0.86, 1.02); b.leaf(p + SIMD3(0, y - 0.4, 0), SIMD3(0, 1, 0) + d * 0.08, 0.66, 0.008 * wide, droop: 0.25, 2, rgb(0.8, 0.8, 0.8), m: 11)
                for k in 0..<(near ? 7 : 3) { let a = Float(k) * 2.4, q = p + SIMD3(cosf(a) * 0.055, y + 0.24 - Float(k) * (near ? 0.04 : 0.09), sinf(a) * 0.055); b.bead(q, SIMD3(cosf(a) * 0.4, -1, sinf(a) * 0.4), 0.042, 0.009 * wide, rgb(1, 1, 0.95), m: 11) } }
        case .millet:     // heavy bristling tails bowed over broad leaves
            b.straw(lod, thick: 1.15, spread: 0.2)
            b.scatter([70, 28, 9][lod]) { b, p, d in let y = b.r(0.80, 1.0), q = p + SIMD3(0, y, 0); b.leaf(q - SIMD3(0, 0.3, 0), SIMD3(0, 1, 0), 0.34, 0.012 * wide, droop: 0, 1, rgb(0.75, 0.8, 0.7), m: 11)
                var c = q + SIMD3(0, 0.03, 0), e = simd_normalize(SIMD3(0, 1, 0) + d * 0.5); for k in 0..<(near ? 4 : 2) { let L: Float = near ? 0.062 : 0.12; b.bead(c, e, L * 1.7, (0.021 - 0.002 * Float(k)) * min(wide, 1.8), rgb(1, 0.86, 0.55), m: 11); c += e * L; e = simd_normalize(e + SIMD3(0, -0.42, 0) + d * 0.15) } }
        case .rice:       // leafy clumps in rows, thin ears bending under the grain
            for x in 0..<6 { for z in 0..<[8, 8, 5][lod] { let p = SIMD3((Float(x) + 0.5) / 3 - 1 + b.r(-0.03, 0.03), -0.04, (Float(z) + 0.5) / Float([4, 4, 2.5][lod]) - 1 + b.r(-0.03, 0.03)), a0 = b.r(0, 3.14), n0 = b.mesh.vertices.count; defer { b.root(n0, p) }
                for k in 0..<[4, 2, 1][lod] { let a = a0 + Float(k) * 0.79, d = SIMD3(-sinf(a), 0, cosf(a)); b.card(p, simd_normalize(SIMD3(0, 1, 0) + d * b.r(-0.22, 0.22)), SIMD3(cosf(a), 0, sinf(a)), b.r(0.92, 1.1), [0.24, 0.30, 0.52][lod], normal: simd_normalize(SIMD3(b.r(-0.3, 0.3), 1, b.r(-0.3, 0.3))), mat: 7, ao: (0.35, 1.1)) } } }
            b.scatter([150, 50, 0][lod]) { b, p, d in let y = b.r(0.80, 1.0); var q = p + SIMD3(0, y, 0), e = simd_normalize(SIMD3(0, 0.8, 0) + d); for _ in 0..<(near ? 4 : 2) { let L: Float = near ? 0.05 : 0.10; b.bead(q, e, L * 1.3, 0.0085 * wide, rgb(1, 0.92, 0.6), m: 11); q += e * L; e = simd_normalize(e + SIMD3(0, -0.55, 0)) } }
        case .flax:       // fine stems topped with sky-blue flowers
            b.straw(lod, thick: 0.8)
            b.scatter([210, 130, 60][lod]) { b, p, d in let q = p + SIMD3(0, b.r(0.86, 1.08), 0), n = simd_normalize(SIMD3(0, 1, 0) + d * 0.4), a = simd_normalize(simd_cross(n, SIMD3(d.z, 0.1, -d.x))), c = simd_cross(n, a)
                if near { for k in 0..<5 { let t = Float(k) * 1.2566; b.leaf(q, a * cosf(t) + c * sinf(t) + n * 0.35, 0.034, 0.030, droop: 0, 1, rgb(0.20, 0.32, 0.86), .oval, m: 13, ao: (0.9, 1)) }; b.bead(q + n * 0.006, n, 0.010, 0.005, rgb(0.9, 0.85, 0.5), m: 13) } else { b.bead(q, n, 0.02, 0.030 * min(wide, 1.9), rgb(0.20, 0.32, 0.86), m: 13) }
                b.bead(q - SIMD3(0, 0.015, 0), n, 0.026, 0.009 * wide, rgb(0.36, 0.23, 0.08), m: 12) }
        case .maize, .sorghum:      // three rows of tall stalks with long arching leaves
            let corn = kind == .maize, per = [corn ? 8 : 11, corn ? 6 : 8, 4][lod], W: Float = corn ? 0.75 : 0.70, L: Float = corn ? 2.25 : 2.0, H: Float = corn ? 2.0 : 1.65, green = corn ? rgb(0.085, 0.20, 0.030) : rgb(0.10, 0.20, 0.050)
            for r0 in 0..<3 { for k in 0..<per {
                let p = SIMD3((Float(r0) - 1) * W + b.r(-0.05, 0.05), -0.05, (Float(k) + b.r(0.3, 0.7)) / Float(per) * L - L / 2), h = H * b.r(0.90, 1.08), lean = SIMD3(b.r(-0.05, 0.05), 0, b.r(-0.05, 0.05)), a0 = b.r(0, 3.14), n0 = b.mesh.vertices.count; defer { b.root(n0, p) }
                b.stem([(p, 0.015 * wide), (p + lean + SIMD3(0, h, 0), 0.007 * wide)], sides: near ? 5 : 3, green * 1.35, m: 9)
                let n = [corn ? 10 : 8, 6, 4][lod]
                for i in 0..<n { let t = (Float(i) + 0.6) / Float(n), a = a0 + Float(i) * 3.14159 + b.r(-0.5, 0.5), y = h * (0.10 + 0.78 * t), q = p + lean * t + SIMD3(0, y, 0)
                    b.leaf(q, SIMD3(cosf(a), 1.25, sinf(a)), (corn ? 0.86 : 0.70) * (0.75 + 0.5 * sinf(.pi * min(1, t + 0.15))), 0.085 * wide, droop: 2.3, [5, 3, 2][lod], green * b.r(0.85, 1.2), fold: 0.35, ao: (0.35 + 0.5 * t, 0.6 + 0.4 * t)) }
                let top = p + lean + SIMD3(0, h, 0)
                if corn {      // tassel, and a cob in its husk
                    for i in 0..<[7, 3, 1][lod] { let a = Float(i) * 2.4; b.leaf(top - SIMD3(0, 0.03, 0), SIMD3(cosf(a) * (i == 0 ? 0 : 0.55), 1, sinf(a) * (i == 0 ? 0 : 0.55)), i == 0 ? 0.30 : 0.22, 0.012 * wide * wide, droop: 0.5, near ? 2 : 1, rgb(0.62, 0.46, 0.18), m: 12) }
                    if lod < 2 { for i in 0..<(near ? 2 : 1) { let a = a0 + 1.57 + Float(i) * 3.14, d = SIMD3(cosf(a), 0, sinf(a)), q = p + SIMD3(0, h * (0.50 - 0.08 * Float(i)), 0) + d * 0.045, e = simd_normalize(SIMD3(0, 1, 0) + d * 0.45)
                        b.bead(q + e * 0.10, e, 0.25, 0.034 * (near ? 1 : 1.3), rgb(0.30, 0.42, 0.10), m: 12); b.bead(q + e * 0.185, e, 0.13, 0.024 * (near ? 1 : 1.3), rgb(0.86, 0.56, 0.08), m: 12)
                        if near { for j in 0..<4 { let t = Float(j) * 1.57; b.leaf(q + e * 0.24, e + SIMD3(cosf(t), 0, sinf(t)) * 0.7, 0.09, 0.010, droop: 1.6, 2, rgb(0.28, 0.10, 0.035), m: 12) } } } }
                } else if near {      // a dense russet head built of many grains
                    for i in 0..<34 { let t = Float(i) / 34, a = Float(i) * 2.4, w = 0.046 * sinf(.pi * (0.18 + 0.78 * t)); b.bead(top + SIMD3(cosf(a) * w, t * 0.22 - 0.02, sinf(a) * w), SIMD3(cosf(a) * 0.5, 1, sinf(a) * 0.5), 0.050, 0.0135, rgb(0.27, 0.085, 0.032) * b.r(0.65, 1.35), m: 12) }
                } else { b.bead(top + SIMD3(0, 0.09, 0), SIMD3(0, 1, 0), 0.28, 0.058 * (lod == 1 ? 1 : 1.6), rgb(0.34, 0.085, 0.030), m: 12) }
            } }
        case .cane:       // clumps of jointed canes, three metres high, with a fountain of leaves
            for r0 in 0..<2 { for c in 0..<[4, 3, 2][lod] { let o = SIMD3(Float(r0) * 1.2 - 0.6, -0.05, (Float(c) + 0.5) / Float([4, 3, 2][lod]) * 2.4 - 1.2)
                for _ in 0..<[5, 3, 2][lod] {
                    let p = o + SIMD3(b.r(-0.22, 0.22), 0, b.r(-0.22, 0.22)), h = b.r(1.7, 2.3), lean = SIMD3(b.r(-0.22, 0.22), 0, b.r(-0.22, 0.22)), col = rgb(0.30, 0.27, 0.07) * b.r(0.8, 1.2), n0 = b.mesh.vertices.count; defer { b.root(n0, p) }
                    if near { for j in 0..<8 { let t0 = Float(j) / 8, t1 = Float(j + 1) / 8; b.stem([(p + lean * t0 + SIMD3(0, h * t0, 0), 0.021), (p + lean * t1 + SIMD3(0, h * t1 - 0.012, 0), 0.018)], sides: 5, col * (0.75 + 0.5 * t1)) } } else { b.stem([(p, 0.021 * wide), (p + lean + SIMD3(0, h, 0), 0.017 * wide)], sides: 3, col) }
                    for i in 0..<[8, 6, 5][lod] { let a = Float(i) * 2.4 + b.r(-0.3, 0.3), t = 0.62 + 0.38 * Float(i) / 8; b.leaf(p + lean * t + SIMD3(0, h * t, 0), SIMD3(cosf(a) * 0.5, 1, sinf(a) * 0.5), b.r(1.0, 1.4), 0.042 * wide, droop: 1.9, [5, 3, 2][lod], rgb(0.13, 0.25, 0.040) * b.r(0.85, 1.2), ao: (0.6, 1)) }
                } } }
        case .banana:     // a thick soft stem, huge torn leaves, a hanging bunch
            for s in 0..<2 { let main = s == 0, k: Float = main ? 1 : 0.55, o = main ? SIMD3<Float>.zero : SIMD3(0.42, 0, 0.25), H = 2.1 * k, top = o + SIMD3(0.10 * k, H, 0.04)
                b.stem([(o + SIMD3(0, -0.2, 0), 0.15 * k), (o + SIMD3(0.02, H * 0.5, 0), 0.115 * k), (top, 0.075 * k)], sides: near ? 10 : 5, rgb(0.22, 0.24, 0.085))
                if near { for i in 0..<5 { let a = Float(i) * 2.4; b.leaf(o + SIMD3(cosf(a) * 0.12 * k, H * (0.75 - 0.12 * Float(i)), sinf(a) * 0.12 * k), SIMD3(cosf(a) * 0.25, -1, sinf(a) * 0.25), 0.7 * k, 0.12 * k, droop: 0, 3, rgb(0.24, 0.16, 0.07), .oval, m: 10, ragged: 0.6) } }
                let n = main ? 9 : 6; for i in 0..<n { let a = Float(i) * 2.39996, up = 2.6 - 2.0 * Float(i) / Float(n), d = SIMD3(cosf(a), up, sinf(a)); let q = top + simd_normalize(d) * 0.28 * k
                    b.stem([(top, 0.030 * k), (q, 0.020 * k)], sides: 4, rgb(0.26, 0.34, 0.09), m: 9); b.leaf(q, d, b.r(1.7, 2.1) * k, 0.56 * k, droop: 1.7, [12, 7, 4][lod], rgb(0.10, 0.23, 0.030) * b.r(0.85, 1.25), .oval, fold: 0.30, ao: (0.7, 1), ragged: near ? 0.42 : 0.2) }
                if main { let a: Float = 0.9, d = SIMD3(cosf(a), 0, sinf(a)); var q = top + d * 0.30 + SIMD3(0, 0.05, 0); b.stem([(top, 0.03), (q, 0.028), (q + d * 0.14 + SIMD3(0, -0.30, 0), 0.024), (q + d * 0.16 + SIMD3(0, -0.95, 0), 0.016)], sides: 5, rgb(0.20, 0.28, 0.07), m: 12); q += d * 0.13
                    for t in 0..<[6, 3, 2][lod] { let n = [9, 5, 4][lod]; for j in 0..<n { let g = Float(j) / Float(n) * 2 * .pi + Float(t) * 0.3, e = SIMD3(cosf(g), 0, sinf(g)); b.bead(q + SIMD3(0, -0.22 - Float(t) * 0.095 * (near ? 1 : 2), 0) + e * 0.075, e * 0.55 + SIMD3(0, 0.9, 0), 0.17, 0.021 * wide, rgb(0.42, 0.44, 0.06), m: 12) } }
                    b.bead(q + SIMD3(0, -1.02, 0), SIMD3(0, 1, 0), 0.24, 0.055, rgb(0.17, 0.028, 0.055), m: 12) } }
        case .taro:       // clumps of heart-shaped leaves on tall stalks
            for i in 0..<9 where lod < 2 || i % 2 == 0 { let o = SIMD3(Float(i % 3) * 0.67 - 0.67 + b.r(-0.08, 0.08), -0.05, Float(i / 3) * 0.67 - 0.67 + b.r(-0.08, 0.08)), n = [7, 5, 5][lod], n0 = b.mesh.vertices.count; defer { b.root(n0, o) }
                for k in 0..<n { let a = Float(k) * 2.4 + b.r(-0.3, 0.3), d = SIMD3(cosf(a), 0, sinf(a)), t = Float(k) / Float(n), h = 0.85 - 0.40 * t, q = o + d * (0.12 + 0.24 * t) + SIMD3(0, h, 0)
                    b.stem([(o + d * 0.03, 0.014), (o + d * (0.07 + 0.10 * t) + SIMD3(0, h * 0.6, 0), 0.011), (q, 0.007)], sides: near ? 5 : 3, rgb(0.16, 0.20, 0.075), m: 9)
                    b.leaf(q - d * 0.12 + SIMD3(0, 0.03, 0), d + SIMD3(0, -0.35, 0), 0.46 * b.r(0.85, 1.15), 0.36 * (lod == 2 ? 1.5 : 1), droop: 0.75, [6, 4, 3][lod], rgb(0.085, 0.21, 0.045) * b.r(0.85, 1.25), .heart, fold: 0.22, ao: (0.6, 1)) } }
        case .vine:       // a length of trellis: posts, three wires, two trunks, a curtain of leaves and dark bunches
            let wood = rgb(0.22, 0.165, 0.11)
            b.stem([(SIMD3(0, -0.4, -1.15), 0.045), (SIMD3(0, 1.72, -1.15), 0.040)], sides: near ? 7 : 4, wood)
            if lod < 2 { for y in [Float(0.75), 1.15, 1.6] { b.stem([(SIMD3(0, y, -1.2), 0.004 * wide), (SIMD3(0, y, 1.2), 0.004 * wide)], sides: 3, rgb(0.20, 0.16, 0.11)) } }
            for z in [Float(-0.5), 0.65] { b.tube([(SIMD3(0, -0.2, z), 0.045), (SIMD3(0.04, 0.3, z + 0.05), 0.034), (SIMD3(-0.03, 0.62, z), 0.030), (SIMD3(0, 0.78, z + 0.06), 0.026)], sides: near ? 7 : 4, mat: 0)
                for s in [Float(-1), 1] { b.tube([(SIMD3(0, 0.76, z), 0.024), (SIMD3(0.01, 0.80, z + s * 0.3), 0.016), (SIMD3(0, 0.78, z + s * 0.6), 0.010)], sides: near ? 5 : 3, mat: 0); if near { for j in 0..<4 { let q = z + s * (0.12 + 0.14 * Float(j)); b.tube([(SIMD3(0, 0.79, q), 0.007), (SIMD3(b.r(-0.08, 0.08), 1.55, q + b.r(-0.08, 0.08)), 0.003)], sides: 3, mat: 0) } } } }
            var c: [(SIMD3<Float>, SIMD3<Float>)] = []; for i in 0..<8 { c.append((SIMD3(0, i % 2 == 0 ? 1.02 : 1.48, Float(i) / 7 * 2.2 - 1.1), SIMD3(0.26, 0.34, 0.30))) }
            b.crown(clumps: c, center: SIMD3(0, 0.6, 0), cards: [330, 120, 40][lod], size: [0.19, 0.32, 0.60][lod], mat: 8)
            for i in 0..<[9, 6, 0][lod] { let s: Float = i % 2 == 0 ? 1 : -1, o = SIMD3(s * b.r(0.17, 0.27), b.r(0.72, 0.92), (Float(i) + 0.5) / 9 * (near ? 2.3 : 3.4) - 1.15)
                if near { for j in 0..<16 { let t = Float(j) / 16, a = Float(j) * 2.4, w = 0.042 * (1 - t * 0.85); b.ball(o + SIMD3(cosf(a) * w, -t * 0.17, sinf(a) * w), SIMD3(repeating: 0.014), rgb(0.070, 0.018, 0.085), rgb(0.12, 0.045, 0.16), m: 12, sides: 5, rings: 3) } } else { b.bead(o + SIMD3(0, -0.08, 0), SIMD3(0, -1, 0), 0.24, 0.058, rgb(0.085, 0.022, 0.10), m: 12) } }
        case .olive, .fig:      // low, open, gnarled trees
            let ol = kind == .olive, trunk: Float = ol ? 1.15 : 0.6, H: Float = ol ? 4.1 : 3.5, R: Float = ol ? 1.75 : 1.95; var clumps: [(SIMD3<Float>, SIMD3<Float>)] = []
            let top = SIMD3<Float>(0.12, trunk, -0.08); b.tube([(SIMD3(0, -0.3, 0), 0.34), (SIMD3(0.03, 0.12, 0.02), 0.25), (SIMD3(-0.02, trunk * 0.4, 0.04), 0.215), (SIMD3(0.0, trunk * 0.72, 0.03), 0.195), (top, 0.19)], sides: near ? 10 : 5, mat: 0)
            for k in 0..<8 { let a = Float(k) * 2.4, t = Float(k) / 8, e = SIMD3(cosf(a) * R * (0.72 - 0.4 * t), trunk + (H - trunk) * (0.32 + 0.52 * t), sinf(a) * R * (0.72 - 0.4 * t)); clumps.append((e, SIMD3(0.80, 0.60, 0.80) * b.r(0.85, 1.15)))
                if lod < 2 { b.tube([(top, k < 4 ? 0.10 : 0.06), ((top + e) * 0.5 + SIMD3(b.r(-0.1, 0.1), 0.08, b.r(-0.1, 0.1)), 0.05), (e, 0.022)], sides: near ? 6 : 3, mat: 0)
                    if !ol { for j in 0..<(near ? 7 : 4) { let g = Float(j) * 2.4 + a, o = (top + e) * 0.5 + (e - top) * 0.5 * (0.35 + 0.65 * Float(j) / 6), d = SIMD3(cosf(g), 0.75, sinf(g)); b.tube([(o, 0.020), (o + d * 0.30, 0.012), (o + d * 0.52 + SIMD3(0, 0.14, 0), 0.004)], sides: 3, mat: 0) } } } }
            b.crown(clumps: clumps, center: SIMD3(0, trunk + 0.7, 0), cards: [ol ? 560 : 460, 160, 46][lod], size: [ol ? 0.36 : 0.52, 0.75, 1.45][lod], mat: 8)
            if near { for i in 0..<70 { let q = clumps[i % 8], d = b.sphereDir(); b.bead(q.0 + d * q.1 * 0.92, SIMD3(0, 1, 0), ol ? 0.035 : 0.075, ol ? 0.012 : 0.028, ol ? rgb(0.050, 0.030, 0.050) : rgb(0.13, 0.040, 0.095), m: 12) } }
        case .datePalm:   // straight notched trunk, a dense grey-green crown and heavy amber bunches
            let H: Float = 7.4, top = SIMD3<Float>(0.12, H, 0)
            b.tube((0...(near ? 14 : 3)).map { i in let t = Float(i) / (near ? 14 : 3); return (SIMD3(0.12 * t, -0.3 + (H + 0.3) * t, 0), (t == 0 ? 0.30 : 0.215 - 0.03 * t) * (near && i % 2 == 1 ? 1.12 : 1)) }, sides: near ? 10 : 5, mat: 1)
            if near { for i in 0..<16 { let a = Float(i) * 2.4; b.leaf(top + SIMD3(0, -0.12 - 0.035 * Float(i), 0), SIMD3(cosf(a), 1.1, sinf(a)), 0.42, 0.10, droop: 0, 1, rgb(0.25, 0.18, 0.10), m: 10) } }
            let n = [40, 26, 15][lod]
            for k in 0..<n { let a = Float(k) * 2.39996, up = 1.5 - 2.0 * Float(k) / Float(n), L = b.r(2.5, 3.1), h = SIMD3(cosf(a), 0, sinf(a)), side = SIMD3(-sinf(a), 0, cosf(a)); var p = top, d = simd_normalize(h + SIMD3(0, up, 0)); let segs = near ? 5 : 3
                for s in 0..<segs { let q = p + d * L / Float(segs), nd = simd_normalize(d + SIMD3(0, -1.0 / Float(segs), 0)), v0 = 1 - Float(s) / Float(segs), v1 = 1 - Float(s + 1) / Float(segs)
                    for sg in [Float(-1), 1] { let i = UInt32(b.mesh.vertices.count), out = simd_normalize(side * sg + SIMD3(0, 0.25, 0)) * 0.58, nn = simd_normalize(SIMD3(0, 1, 0) + h * 0.3 + side * sg * 0.4)
                        for (pt, u, vv) in [(p, Float(0.5), v0), (p + out, 0.5 + 0.5 * sg, v0), (q + out, 0.5 + 0.5 * sg, v1), (q, 0.5, v1)] { b.mesh.vertices.append(CityTreeVertex(px: pt.x, py: pt.y, pz: pt.z, nx: nn.x, ny: nn.y, nz: nn.z, u: u, v: vv, m: 4, ao: s == 0 ? 0.6 : 1)) }
                        b.mesh.indices += [i, i + 1, i + 2, i, i + 2, i + 3] }; p = q; d = nd } }
            for k in 0..<7 { let a = Float(k) * 0.8976 + 0.3, d = SIMD3(cosf(a), 0, sinf(a)), e = top + d * 0.62 + SIMD3(0, -0.45, 0); if lod < 2 { b.stem([(top, 0.025), (top + d * 0.42 + SIMD3(0, 0.02, 0), 0.02), (e, 0.015)], sides: 4, rgb(0.62, 0.36, 0.06), m: 12) }
                for i in 0..<[34, 7, 2][lod] { let g = Float(i) * 2.4, t = Float(i) / Float([34, 7, 2][lod]), w = 0.15 * sinf(.pi * (0.2 + 0.7 * t)); b.bead(e + SIMD3(cosf(g) * w, -t * 0.62, sinf(g) * w), SIMD3(cosf(g) * 0.4, -1, sinf(g) * 0.4), [0.075, 0.24, 0.55][lod], [0.026, 0.075, 0.15][lod], rgb(0.52, 0.21, 0.030) * b.r(0.7, 1.3), m: 12) } }
        case .peas:       // climbers on rows of leaning sticks
            for r0 in 0..<2 { let x = Float(r0) - 0.5; var c: [(SIMD3<Float>, SIMD3<Float>)] = []
                for k in 0..<5 { let z = (Float(k) + 0.5) / 2.5 - 1; for s in [Float(-1), 1] { let n0 = b.mesh.vertices.count; defer { b.root(n0, SIMD3(x, 0, z)) }; if lod < 2 { b.stem([(SIMD3(x + s * 0.2, -0.1, z), 0.010 * wide), (SIMD3(x - s * 0.06, 1.35, z + b.r(-0.05, 0.05)), 0.007 * wide)], sides: near ? 5 : 3, rgb(0.24, 0.17, 0.10)) }; c.append((SIMD3(x + s * 0.11, 0.32, z), SIMD3(0.16, 0.34, 0.20))); c.append((SIMD3(x + s * 0.03, 0.82, z), SIMD3(0.13, 0.34, 0.20))) } }
                b.crown(clumps: c, center: SIMD3(x, 0.1, 0), cards: [190, 70, 24][lod], size: [0.15, 0.27, 0.50][lod], mat: 8, rooted: true)
                for i in 0..<[34, 14, 0][lod] { let q = c[i % c.count], d = b.sphereDir(), p = q.0 + d * q.1, n0 = b.mesh.vertices.count; defer { b.root(n0, q.0) }; if i % 3 == 0 { b.ball(p, SIMD3(0.022, 0.018, 0.022) * (near ? 1 : 1.5), white, white, m: 13, sides: 5, rings: 3) } else { b.bead(p, SIMD3(d.x * 0.3, -1, d.z * 0.3), 0.10, 0.013 * wide, rgb(0.22, 0.42, 0.07), m: 12) } } }
        case .beans:      // four rows of separate low bushes with small pods
            var c: [(SIMD3<Float>, SIMD3<Float>)] = []; for r0 in 0..<4 { for k in 0..<5 { c.append((SIMD3((Float(r0) + 0.5) / 2 - 1 + b.r(-0.03, 0.03), 0.20, (Float(k) + 0.5) / 2.5 - 1 + b.r(-0.05, 0.05)), SIMD3(0.16, 0.20, 0.18) * b.r(0.85, 1.15))) } }
            b.crown(clumps: c, center: SIMD3(0, -0.8, 0), cards: [520, 160, 40][lod], size: [0.105, 0.21, 0.46][lod], mat: 8, rooted: true)
            for i in 0..<[80, 24, 0][lod] { let q = c[i % c.count], d = b.sphereDir(), n0 = b.mesh.vertices.count; defer { b.root(n0, q.0) }; b.bead(q.0 + SIMD3(d.x, abs(d.y) * 0.6 - 0.2, d.z) * q.1, SIMD3(d.x, -0.8, d.z), 0.048, 0.010 * wide, rgb(0.40, 0.40, 0.14), m: 12) }
        case .potato:     // three earthed-up rows of dark, broad-leaved plants in white flower
            var c: [(SIMD3<Float>, SIMD3<Float>)] = []; for r0 in 0..<3 { for k in 0..<5 { c.append((SIMD3(Float(r0) * 0.7 - 0.7, 0.30, (Float(k) + 0.5) / 2.5 - 1), SIMD3(0.24, 0.27, 0.23) * b.r(0.9, 1.15))) } }
            // The banks keep their width and rise as the plants are earthed up.
            for r0 in 0..<3 { b.ball(SIMD3(Float(r0) * 0.7 - 0.7, -0.02, 0), SIMD3(0.27, 0.16, 1.08), rgb(0.105, 0.070, 0.042), rgb(0.115, 0.078, 0.047), m: 10, sides: near ? 10 : 6, rings: near ? 6 : 4) }
            for i in b.mesh.vertices.indices { b.mesh.vertices[i].cx = b.mesh.vertices[i].px; b.mesh.vertices[i].cz = b.mesh.vertices[i].pz }
            b.crown(clumps: c, center: SIMD3(0, -0.5, 0), cards: [400, 140, 40][lod], size: [0.19, 0.32, 0.55][lod], mat: 8, rooted: true)
            for i in 0..<[46, 20, 8][lod] { let q = c[i % c.count], a = Float(i) * 2.4, p = q.0 + SIMD3(cosf(a) * 0.12, q.1.y * 0.98 + 0.03, sinf(a) * 0.12), n0 = b.mesh.vertices.count; defer { b.root(n0, q.0) }; if near { for k in 0..<5 { let t = Float(k) * 1.2566; b.leaf(p, SIMD3(cosf(t), 0.35, sinf(t)), 0.022, 0.022, droop: 0, 1, white, .oval, m: 13, ao: (0.9, 1)) }; b.bead(p + SIMD3(0, 0.008, 0), SIMD3(0, 1, 0), 0.022, 0.006, rgb(0.8, 0.5, 0.05), m: 13) } else { b.bead(p, SIMD3(0, 1, 0), 0.02, 0.022 * wide, white, m: 13) } }
        case .turnip:     // white-and-purple roots shouldering out of the soil
            for r0 in 0..<4 { for k in 0..<[7, 6, 4][lod] { let p = SIMD3((Float(r0) + 0.5) / 2 - 1 + b.r(-0.03, 0.03), 0.10, (Float(k) + b.r(0.35, 0.65)) / Float([7, 6, 4][lod]) * 2 - 1), n0 = b.mesh.vertices.count; defer { b.root(n0, p) }; b.ball(p - SIMD3(0, 0.035, 0), SIMD3(0.062, 0.058, 0.062), rgb(0.72, 0.66, 0.54), rgb(0.33, 0.055, 0.17), m: 10, sides: near ? 9 : 5, rings: near ? 7 : 4)
                let n = [8, 6, 5][lod]; for i in 0..<n { let a = Float(i) * 2.4; b.leaf(p, SIMD3(cosf(a), 1.7 - 0.12 * Float(i), sinf(a)), b.r(0.26, 0.36), 0.105 * (lod == 2 ? 1.6 : 1), droop: 1.3, [5, 3, 2][lod], rgb(0.11, 0.25, 0.045) * b.r(0.85, 1.25), .oval, ao: (0.5, 1), ragged: 0.25) } } }
        case .cabbage:    // rows of cabbages with a row of leeks between
            for r0 in 0..<3 { let leek = r0 == 1, per = leek ? [14, 9, 5][lod] : [4, 4, 4][lod]
                for k in 0..<per { let p = SIMD3(Float(r0) * 0.7 - 0.7, 0.10, (Float(k) + b.r(0.42, 0.58)) / Float(per) * 2 - 1), n0 = b.mesh.vertices.count; defer { b.root(n0, p) }
                    if leek { b.stem([(p - SIMD3(0, 0.05, 0), 0.016 * wide), (p + SIMD3(0, 0.14, 0), 0.015 * wide)], sides: near ? 6 : 3, rgb(0.55, 0.60, 0.36)); for i in 0..<6 { let s: Float = i % 2 == 0 ? 1 : -1; b.leaf(p + SIMD3(0, 0.12, 0), SIMD3(s * (0.25 + 0.12 * Float(i)), 1, b.r(-0.15, 0.15)), 0.36, 0.034 * wide, droop: 0.9, [4, 3, 2][lod], rgb(0.075, 0.18, 0.085)) } }
                    else { let blue = b.rng.nextFloat() < 0.18 ? rgb(0.13, 0.045, 0.12) : rgb(0.15, 0.28, 0.13); b.ball(p + SIMD3(0, 0.10, 0), SIMD3(0.105, 0.10, 0.105), blue * 1.15, blue * 1.5, m: 9, sides: near ? 12 : 6, rings: near ? 7 : 4)
                        for ring in 0..<[3, 2, 1][lod] { let n = 6 + ring; for i in 0..<n { let a = (Float(i) + 0.5 * Float(ring)) / Float(n) * 2 * .pi, o = Float(ring); b.leaf(p + SIMD3(cosf(a), 0, sinf(a)) * 0.05, SIMD3(cosf(a), 1.3 - 0.55 * o, sinf(a)), 0.22 + 0.045 * o, 0.22 + 0.02 * o, droop: 0.25 + 0.35 * o, [5, 3, 2][lod], blue * b.r(0.8, 1.15), .oval, fold: -0.30 + 0.1 * o, ao: (0.35, 1), ragged: 0.12) } } }
                } }
        default: break
        }
        return b.mesh
    }
}
