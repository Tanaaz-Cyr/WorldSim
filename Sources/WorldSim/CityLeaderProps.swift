import Foundation
import Metal
import simd

/// What leaders carry: staffs and spears, tablets and scrolls, canes, cases and slates, each in its age.
/// Shafts run along y with the grip at the origin; things that hang do so below it, their handle along z.
enum LeaderProp: Int, CaseIterable {
    case featherStaff, flintSpear, bronzeStaff, bronzeSpear, clayTablet, ironStaff, ironSpear, gildedStaff, scroll, crook, ledger, charter, mace, book, cane, mapRoll, topCane, portfolio, briefcase, handbag, furledUmbrella, folder, tablet, slate

    /// How the arm carries it.
    enum Way { case planted, leaning, hanging, shown }
    var way: Way {
        switch self {
        case .featherStaff, .flintSpear, .bronzeStaff, .bronzeSpear, .ironStaff, .ironSpear, .gildedStaff, .crook: return .planted
        case .cane, .topCane, .furledUmbrella: return .leaning
        case .ledger, .book, .portfolio, .briefcase, .handbag, .folder: return .hanging
        case .clayTablet, .scroll, .charter, .mace, .mapRoll, .tablet, .slate: return .shown
        }
    }

    static func choose(era: Int, female f: Bool, _ rng: inout SplitMix64) -> LeaderProp {
        let list: [LeaderProp]
        switch era {
        case 0: list = f ? [.featherStaff, .featherStaff, .flintSpear] : [.featherStaff, .flintSpear, .flintSpear]
        case 1: list = f ? [.bronzeStaff, .clayTablet, .bronzeStaff] : [.bronzeStaff, .bronzeSpear, .clayTablet]
        case 2: list = f ? [.ironStaff, .ironStaff, .scroll] : [.ironStaff, .ironSpear, .ironSpear, .scroll]
        case 3: list = [.scroll, .gildedStaff, .scroll]
        case 4: list = f ? [.crook, .ledger, .charter] : [.crook, .ironSpear, .ledger, .charter]
        case 5: list = [.gildedStaff, .charter, .ledger, .mace]
        case 6: list = [.charter, .book, .mace, .cane]
        case 7: list = f ? [.book, .charter, .mapRoll] : [.cane, .mapRoll, .charter, .book]
        case 8: list = f ? [.book, .charter, .furledUmbrella] : [.cane, .book, .mapRoll]
        case 9: list = f ? [.furledUmbrella, .portfolio, .book] : [.topCane, .topCane, .portfolio, .book]
        case 10: list = f ? [.handbag, .furledUmbrella, .folder] : [.briefcase, .topCane, .furledUmbrella]
        case 11: list = f ? [.handbag, .folder, .handbag] : [.briefcase, .folder, .briefcase]
        case 12: list = f ? [.tablet, .handbag, .folder] : [.tablet, .briefcase, .folder]
        default: list = [.slate]
        }
        return list[min(list.count - 1, Int(rng.nextFloat() * Float(list.count)))]
    }

    /// What the person in a portrait carries, in words: the same draw as in the studio.
    static func carried(portrait: String) -> String? {
        let p = portrait.split(separator: "_"); guard p.count == 3, let era = Int(p[0]), let region = PortraitLibrary.regions.firstIndex(of: String(p[1])), let k = Int(p[2].dropFirst().filter(\.isNumber)) else { return nil }
        let f = p[2].first == "f"; var dice = SplitMix64(seed: seed(era: era, region: region, female: f, number: k) ^ mark); return choose(era: era, female: f, &dice).words
    }
    static let mark: UInt64 = 0x7072_6F70
    /// The dice of a sitter, by age, region, sex and number.
    static func seed(era: Int, region: Int, female: Bool, number k: Int) -> UInt64 { UInt64(era * 100_000 + region * 10_000 + (female ? 5000 : 0) + k) &* 0x9E37_79B9_7F4A_7C15 }
    var words: String {
        switch self {
        case .featherStaff: return "a staff hung with feathers"
        case .flintSpear: return "a flint-tipped spear"
        case .bronzeStaff: return "a staff with a bronze head"
        case .bronzeSpear: return "a bronze spear"
        case .clayTablet: return "a clay tablet"
        case .ironStaff: return "a staff with an iron spiral"
        case .ironSpear: return "an iron spear"
        case .gildedStaff: return "a gilded staff of office"
        case .scroll: return "a scroll"
        case .crook: return "a crook-headed staff"
        case .ledger: return "a clasped ledger"
        case .charter: return "a sealed charter"
        case .mace: return "a gilded mace"
        case .book: return "a bound book"
        case .cane: return "a gold-knobbed cane"
        case .mapRoll: return "a rolled map"
        case .topCane: return "a silver-knobbed walking stick"
        case .portfolio: return "a leather document case"
        case .briefcase: return "a briefcase"
        case .handbag: return "a handbag"
        case .furledUmbrella: return "a furled umbrella"
        case .folder: return "a folder of papers"
        case .tablet: return "a tablet computer"
        case .slate: return "a glass slate"
        }
    }

    private typealias V = SIMD3<Float>

    var carry: CityUmbrellaHold.Carry {
        switch way {
        case .planted: return { S, l1, l2, H, s in (S + V(s * 0.085, -0.235 * H / 1.75, 0.80 * l2), { _ in V(0, 1, 0) }, V(-s * 0.30, 0, 0.95)) }
        case .leaning: return { S, l1, l2, H, s in (S + V(s * 0.095, -0.88 * (l1 + l2), 0.125), { _ in V(0, 1, 0) }, V(-s * 0.15, 0, 1)) }
        case .hanging: return { S, l1, l2, H, s in (S + V(s * 0.095, -0.985 * (l1 + l2), 0.035), { _ in V(0, 0, 1) }, V(-s * 0.05, -1, 0)) }
        case .shown: return { S, l1, l2, H, s in (S + V(-s * 0.015, -0.265 * H / 1.75, 0.88 * l2), { _ in simd_normalize(V(-s * 0.16, 1, 0.10)) }, V(-s * 0.72, 0.05, 0.70)) }
        }
    }

    /// Where it stands for a grip: a staff is upright with its foot on the ground, the rest follows the hand.
    func frame(_ h: (at: SIMD3<Float>, up: SIMD3<Float>, forward: SIMD3<Float>)) -> simd_float4x4 {
        var y = h.up, z = h.forward
        switch way { case .planted, .leaning: y = V(0, 1, 0); case .hanging: z = simd_normalize(V(h.up.x, 0, h.up.z)); y = V(0, 1, 0); case .shown: break }
        z = simd_normalize(z - y * simd_dot(y, z)); let x = simd_cross(y, z); return simd_float4x4(columns: (SIMD4(x, 0), SIMD4(y, 0), SIMD4(z, 0), SIMD4(h.at, 1)))
    }

    /// `grip` is the height of the hand above the ground, `side` the hand (−1 or 1), `rich` a colour for leather and cloth.
    func build(grip: Float, side: Float, rng: SplitMix64) -> [CityVertex] {
        var a = CityArchitect(); a.rng = rng; a.f.place(x: 0, y: 0, z: 0, yaw: 0)
        let wood = rgb(0.17, 0.10, 0.055), pale = rgb(0.30, 0.20, 0.11), ebony = rgb(0.030, 0.022, 0.018), gold = rgb(0.80, 0.55, 0.20), bronze = rgb(0.52, 0.31, 0.12), iron = rgb(0.17, 0.17, 0.18), steel = rgb(0.50, 0.51, 0.53), flint = rgb(0.17, 0.165, 0.16), vellum = rgb(0.52, 0.44, 0.29), paper = rgb(0.62, 0.59, 0.51), wax = rgb(0.30, 0.018, 0.014)
        let hide = a.pick([rgb(0.16, 0.075, 0.035), rgb(0.075, 0.035, 0.020), rgb(0.022, 0.018, 0.017), rgb(0.13, 0.030, 0.022)]), foot = -grip + 0.012
        func blade(_ y: Float, _ L: Float, _ w: Float, _ mat: Int, _ c: SIMD3<Float>) {      // a leaf-shaped point
            let e: [(Float, Float)] = [(0, 0.012), (0.18, 0.75 * w), (0.36, w), (0.68, 0.62 * w), (1, 0.0005)], t: Float = mat == Mat.rock ? 0.011 : 0.006
            for i in 0..<(e.count - 1) { let y0 = y + e[i].0 * L, y1 = y + e[i + 1].0 * L; for s in [Float(-1), 1] { for d in [Float(-1), 1] { a.f.quad(V(0, y0, s * t), V(d * e[i].1, y0, 0), V(d * e[i + 1].1, y1, 0), V(0, y1, s * t * (i == e.count - 2 ? 0.1 : 1)), mat, c * (d > 0 ? 1 : 0.86), hint: V(d * 0.3, 0, s)) } } }
        }
        func ball(_ y: Float, _ r: Float, _ mat: Int, _ c: SIMD3<Float>, _ k: Float = 1) { a.f.dome(0, y, 0, V(r, r * k, r), 0, .pi, 16, 10, mat, c) }
        func ring(_ y: Float, _ r: Float, _ h: Float, _ c: SIMD3<Float>, _ mat: Int = Mat.metal) { a.f.cylinder(0, 0, y - h / 2, y + h / 2, r, r, 14, mat, c); a.f.dome(0, y - h / 2, 0, V(r, 0.002, r), 0, .pi, 14, 2, mat, c) }
        func shaft(_ top: Float, _ r: Float, _ c: SIMD3<Float>, rough: Bool = false) { let n = 9; a.stick((0...n).map { i in let t = Float(i) / Float(n), y = foot + (top - foot) * t, k: Float = rough ? 0.010 : 0; return V(sinf(t * 7.1) * k, y, cosf(t * 5.3) * k - k * 0.4) }, r, r * (rough ? 1.15 : 0.94), rough ? Mat.bark : Mat.timber, c, sides: 12) }
        func binding(_ y: Float, _ r: Float, _ n: Int, _ c: SIMD3<Float>) { for i in 0..<n { a.f.cylinder(0, 0, y + Float(i) * 0.008, y + Float(i) * 0.008 + 0.0065, r, r, 12, Mat.linen, c * (i % 2 == 0 ? 1 : 0.8)) } }
        func roll(_ L: Float, _ r: Float, _ c: SIMD3<Float>, rods: SIMD3<Float>? = nil) {
            a.f.cylinder(0, 0, -L / 2, L / 2, r, r, 20, Mat.paint, c); a.f.dome(0, -L / 2, 0, V(r, 0.001, r), 0, .pi, 20, 2, Mat.paint, c * 0.7); for k in 1..<4 { let q = r * Float(k) / 4; a.f.cylinder(0, 0, L / 2, L / 2 + 0.0008 * Float(4 - k), q, q, 16, Mat.paint, c * (k % 2 == 0 ? 0.92 : 0.45)) }
            a.f.box(-0.002, r * 0.9, -L / 2, L / 2, r * 0.93, r * 1.04, Mat.paint, c * 1.05, bottom: true)
            if let w = rods { for s in [Float(-1), 1] { a.f.cylinder(0, 0, min(s * L / 2, s * (L / 2 + 0.035)), max(s * L / 2, s * (L / 2 + 0.035)), 0.007, 0.007, 10, Mat.timber, w); ball(s * (L / 2 + 0.040), 0.013, Mat.timber, w) } }
        }
        func ribbon(_ y: Float, _ r: Float, _ c: SIMD3<Float>) { ring(y, r, 0.010, c, Mat.linen); a.f.quad(V(-0.005, y, r), V(0.005, y, r), V(0.012, y - 0.085, r + 0.004), V(-0.002, y - 0.085, r + 0.004), Mat.linen, c, hint: V(0, 0, 1)) }
        /// A flat case below the hand: length along z, `d` thick.
        func slab(_ L: Float, _ h: Float, _ d: Float, _ y: Float, _ mat: Int, _ c: SIMD3<Float>) { a.f.box(-d / 2, d / 2, y - h, y, -L / 2, L / 2, mat, c, bottom: true) }
        func handle(_ w: Float, _ y: Float, _ c: SIMD3<Float>) { a.stick([V(0, y, -w), V(0, -0.012, -w * 0.86), V(0, 0, -w * 0.45), V(0, 0.002, 0), V(0, 0, w * 0.45), V(0, -0.012, w * 0.86), V(0, y, w)], 0.0085, 0.0085, Mat.linen, c, sides: 9) }
        /// A bound book held by its spine, pages down.
        func volume(_ h: Float, _ w: Float, _ d: Float, _ c: SIMD3<Float>, clasps: Bool) {
            slab(h - 0.012, w - 0.010, d - 0.010, -0.002, Mat.paint, paper * 0.85); for s in [Float(-1), 1] { a.f.box(s > 0 ? d / 2 - 0.005 : -d / 2, s > 0 ? d / 2 : -d / 2 + 0.005, -w, 0.004, -h / 2, h / 2, Mat.linen, c, bottom: true) }
            a.f.box(-d / 2, d / 2, 0.002, 0.010, -h / 2, h / 2, Mat.linen, c); for i in 0..<4 { let z = -h * 0.36 + Float(i) * h * 0.24; a.f.box(-d / 2 - 0.001, d / 2 + 0.001, 0.008, 0.013, z - 0.005, z + 0.005, Mat.linen, c * 0.7) }
            for s in [Float(-1), 1] { if clasps { for z in [-h * 0.42, h * 0.42] { a.f.box(s * d / 2 - 0.002, s * d / 2 + 0.002, -w, -w + 0.035, z - 0.018, z + 0.018, Mat.metal, bronze, bottom: true) }; a.f.box(-d / 2 - 0.003, d / 2 + 0.003, -w - 0.003, -w + 0.004, s * h * 0.22 - 0.008, s * h * 0.22 + 0.008, Mat.metal, bronze, bottom: true) } else { a.f.box(s * d / 2 - 0.0006, s * d / 2 + 0.0006, -w * 0.62, -w * 0.38, -h * 0.20, h * 0.20, Mat.metal, gold, bottom: true) } }
        }
        func scribble(_ x0: Float, _ x1: Float, _ y0: Float, _ y1: Float, _ z: Float, _ n: Int, _ c: SIMD3<Float>, e: Float = 0) { for i in 0..<n { let y = y1 - (y1 - y0) * (Float(i) + 0.5) / Float(n), end = x1 - (x1 - x0) * a.r(0, 0.35); a.f.box(x0, end, y - 0.0016, y + 0.0016, z, z + 0.0006, e > 0 ? Mat.emissive : Mat.paint, c, e: e) } }
        let inward = -side      // towards the middle of the body, for things shown in front of it

        switch self {
        case .featherStaff:
            shaft(0.62, 0.016, wood, rough: true); binding(0.44, 0.0225, 9, rgb(0.26, 0.16, 0.08)); a.stick([V(0, 0.60, 0), V(0.020, 0.66, 0.01), V(0.055, 0.72, 0.0)], 0.013, 0.006, Mat.bark, wood, sides: 8); a.stick([V(0, 0.60, 0), V(-0.022, 0.67, 0), V(-0.030, 0.75, 0.01)], 0.014, 0.006, Mat.bark, wood, sides: 8)
            for i in 0..<4 { let x = Float(i) * 0.017 - 0.026, L = a.r(0.13, 0.19), c = i % 2 == 0 ? rgb(0.10, 0.075, 0.055) : rgb(0.46, 0.42, 0.36), o = V(x * 1.7, 0.45 - L, 0.030); a.stick([V(x, 0.46, 0.022), o], 0.0016, 0.001, Mat.paint, rgb(0.5, 0.45, 0.36), sides: 5); let m = (V(x, 0.46, 0.022) + o) / 2; for s in [Float(-1), 1] { a.f.tri(V(x, 0.42, 0.024), m + V(s * 0.013, 0, 0.001), o, Mat.paint, c, hint: V(0, 0, 1)); a.f.tri(V(x, 0.42, 0.022), m + V(s * 0.013, 0, -0.001), o, Mat.paint, c, hint: V(0, 0, -1)) } }
            for i in 0..<5 { let g = Float(i) * 1.25; a.f.dome(cosf(g) * 0.024, 0.435, sinf(g) * 0.024, V(repeating: 0.0075), 0, .pi, 8, 6, Mat.paint, i % 2 == 0 ? rgb(0.55, 0.50, 0.40) : rgb(0.30, 0.09, 0.04)) }
        case .flintSpear: shaft(0.62, 0.0135, wood, rough: true); binding(0.575, 0.0185, 8, rgb(0.30, 0.21, 0.12)); blade(0.625, 0.17, 0.030, Mat.rock, flint * 1.7)
        case .bronzeStaff: shaft(0.60, 0.0135, wood); ring(0.60, 0.020, 0.05, bronze); ball(0.655, 0.034, Mat.metal, bronze, 0.92); ring(0.655, 0.0365, 0.008, bronze * 1.3); ball(0.70, 0.014, Mat.metal, bronze * 1.2); ring(foot + 0.03, 0.017, 0.06, bronze); ring(0.12, 0.0165, 0.012, bronze); ring(-0.12, 0.0165, 0.012, bronze)
        case .bronzeSpear: shaft(0.62, 0.0125, pale); ring(0.63, 0.0165, 0.07, bronze); blade(0.655, 0.23, 0.033, Mat.metal, bronze); ring(foot + 0.04, 0.0155, 0.08, bronze)
        case .clayTablet:
            let c = rgb(0.34, 0.215, 0.125), x0 = inward > 0 ? Float(0) : -0.13; a.f.box(x0, x0 + 0.13, -0.075, 0.105, -0.011, 0.011, Mat.clay, c, bottom: true); for s in [Float(-1), 1] { for i in 0..<9 { let y = 0.088 - Float(i) * 0.018; var x = x0 + 0.012; while x < x0 + 0.114 { let w = a.r(0.004, 0.010); a.f.box(x, x + w, y - 0.003, y + 0.003, s > 0 ? 0.011 : -0.0117, s > 0 ? 0.0117 : -0.011, Mat.clay, c * 0.42, bottom: true); x += w + a.r(0.003, 0.006) } } }
        case .ironStaff:
            shaft(0.58, 0.014, wood); ring(0.58, 0.019, 0.06, iron * 1.8); a.stick((0...26).map { let t = Float($0) / 26, g = t * 9.2, r = 0.058 * (1 - t * 0.80); return V(sinf(g) * r, 0.675 - cosf(g) * r, 0) }, 0.0068, 0.0045, Mat.metal, iron * 1.9, sides: 8); ring(0.14, 0.017, 0.014, iron * 1.8); ring(foot + 0.03, 0.017, 0.06, iron * 1.8)
        case .ironSpear: shaft(0.66, 0.0125, pale * 0.8); ring(0.67, 0.0162, 0.08, steel * 0.7); blade(0.70, 0.25, 0.028, Mat.metal, steel * 0.85); ring(foot + 0.045, 0.0155, 0.09, steel * 0.7)
        case .gildedStaff: shaft(0.62, 0.0130, ebony * 1.6); for y in [foot + 0.03, -0.14, 0.13, 0.60] as [Float] { ring(y, 0.0172, y > 0.5 || y < -0.5 ? 0.055 : 0.014, gold) }; ball(0.665, 0.030, Mat.metal, gold); a.f.cylinder(0, 0, 0.69, 0.76, 0.012, 0.001, 12, Mat.metal, gold); ring(0.668, 0.033, 0.006, gold * 1.1)
        case .scroll: roll(0.27, 0.0185, vellum, rods: wood); ribbon(0.055, 0.0205, wax * 1.3)
        case .crook: shaft(0.50, 0.0145, wood); ring(0.50, 0.0195, 0.035, bronze * 1.1); a.stick((0...22).map { let t = Float($0) / 22, g = t * 5.6, r = 0.072 * (1 - t * 0.55); return t == 0 ? V(0, 0.50, 0) : V(inward * (0.066 - cosf(g) * r), 0.60 + sinf(g) * r, 0) }, 0.0135, 0.009, Mat.timber, wood * 1.1, sides: 10); ring(foot + 0.02, 0.0175, 0.05, iron * 1.6)
        case .ledger: volume(0.29, 0.21, 0.050, hide, clasps: true)
        case .charter: roll(0.29, 0.017, vellum * 1.05); ribbon(0.055, 0.0185, a.pick([wax * 1.5, rgb(0.03, 0.06, 0.18), rgb(0.03, 0.10, 0.04)])); a.f.dome(0.006, -0.045, 0.026, V(0.021, 0.021, 0.006), 0, .pi, 16, 8, Mat.paint, wax)
        case .mace: a.stick([V(0, -0.24, 0), V(0, 0, 0), V(0, 0.22, 0)], 0.0125, 0.0125, Mat.metal, gold * 0.9, sides: 14); ball(-0.25, 0.021, Mat.metal, gold); for y in [Float(-0.07), 0.075, 0.20] { ring(y, 0.0175, 0.012, gold * 1.1) }; for i in 0..<6 { let g = Float(i) / 6 * 2 * .pi, d = V(cosf(g), 0, sinf(g)), n = V(-d.z, 0, d.x) * 0.003; for s in [Float(-1), 1] { a.f.quad(V(0, 0.215, 0) + n * s, V(0, 0.215, 0) + d * 0.020 + n * s, V(0, 0.27, 0) + d * 0.043 + n * s, V(0, 0.32, 0) + n * s, Mat.metal, gold, hint: n * s) } }; ball(0.31, 0.024, Mat.metal, gold, 1.1); ball(0.345, 0.010, Mat.paint, wax)
        case .book: volume(0.215, 0.15, 0.034, a.pick([hide, rgb(0.15, 0.022, 0.020), rgb(0.022, 0.042, 0.095), rgb(0.025, 0.060, 0.035)]), clasps: false)
        case .cane, .topCane: a.f.cylinder(0, 0, foot, 0.045, 0.0075, 0.0105, 14, Mat.timber, self == .cane ? pale * 0.6 : ebony); ring(foot + 0.02, 0.0092, 0.045, self == .cane ? gold : steel); ring(0.045, 0.0125, 0.022, self == .cane ? gold : steel); ball(0.068, 0.0205, Mat.metal, self == .cane ? gold : steel * 1.2, 0.95)
        case .mapRoll: roll(0.40, 0.024, paper); ribbon(0.075, 0.0255, rgb(0.03, 0.05, 0.13)); ribbon(-0.09, 0.0255, rgb(0.03, 0.05, 0.13))
        case .portfolio: slab(0.36, 0.26, 0.030, -0.018, Mat.linen, hide); handle(0.055, -0.020, hide * 0.7); for s in [Float(-1), 1] { a.f.box(s * 0.0152, s * 0.0172, -0.15, -0.018, -0.18, 0.18, Mat.linen, hide * 0.82, bottom: true) }; for z in [Float(-0.09), 0.09] { a.f.box(-0.019, 0.019, -0.165, -0.130, z - 0.010, z + 0.010, Mat.metal, bronze * 1.3, bottom: true) }
        case .briefcase: slab(0.43, 0.30, 0.095, -0.030, Mat.linen, hide); handle(0.062, -0.032, hide * 0.6); for s in [Float(-1), 1] { a.f.box(-0.0485, 0.0485, -0.055, -0.040, s * 0.13 - 0.020, s * 0.13 + 0.020, Mat.metal, gold * 0.8, bottom: true); for y in [Float(-0.045), -0.315] { a.f.box(-0.0490, 0.0490, y - 0.014, y + 0.012, s * 0.215 - 0.016, s * 0.215 + 0.001, Mat.linen, hide * 0.65, bottom: true) } }; a.f.box(-0.0482, 0.0482, -0.086, -0.081, -0.216, 0.216, Mat.linen, hide * 0.4, bottom: true)
        case .handbag:
            let c = a.pick([hide, rgb(0.20, 0.022, 0.025), rgb(0.020, 0.018, 0.020), rgb(0.34, 0.25, 0.15), rgb(0.025, 0.045, 0.095)]); for i in 0..<6 { let t0 = Float(i) / 6, t1 = Float(i + 1) / 6, y0 = -0.095 - 0.185 * t0, y1 = -0.095 - 0.185 * t1, L0 = 0.112 + 0.028 * t0, L1 = 0.112 + 0.028 * t1, d0 = 0.022 + 0.030 * t0, d1 = 0.022 + 0.030 * t1; for s in [Float(-1), 1] { a.f.quad(V(s * d0, y0, -L0), V(s * d0, y0, L0), V(s * d1, y1, L1), V(s * d1, y1, -L1), Mat.linen, c, hint: V(s, 0, 0)); a.f.quad(V(-d0, y0, s * L0), V(d0, y0, s * L0), V(d1, y1, s * L1), V(-d1, y1, s * L1), Mat.linen, c * 0.85, hint: V(0, 0, s)) } }
            a.f.quad(V(-0.052, -0.28, -0.14), V(0.052, -0.28, -0.14), V(0.052, -0.28, 0.14), V(-0.052, -0.28, 0.14), Mat.linen, c * 0.6, hint: V(0, -1, 0)); a.f.box(-0.023, 0.023, -0.100, -0.090, -0.113, 0.113, Mat.metal, gold, bottom: true); a.f.dome(0, -0.086, 0, V(0.010, 0.010, 0.010), 0, .pi, 10, 6, Mat.metal, gold); a.stick((0...12).map { let g = Float($0) / 12 * .pi; return V(0, -0.095 + sinf(g) * 0.100, -cosf(g) * 0.075) }, 0.006, 0.006, Mat.linen, c * 0.8, sides: 8)
        case .furledUmbrella:
            let c = a.pick([rgb(0.020, 0.020, 0.023), rgb(0.03, 0.045, 0.09), rgb(0.12, 0.025, 0.03)]); a.f.cylinder(0, 0, foot, 0.02, 0.0045, 0.0045, 10, Mat.metal, steel); a.f.cylinder(0, 0, foot + 0.07, -0.42, 0.010, 0.026, 14, Mat.linen, c); a.f.cylinder(0, 0, -0.42, -0.14, 0.026, 0.017, 14, Mat.linen, c); for i in 0..<6 { let g = Float(i) * 1.047; a.f.beam(V(cosf(g + 1.2) * 0.010, foot + 0.09, sinf(g + 1.2) * 0.010), V(cosf(g) * 0.027, -0.42, sinf(g) * 0.027), 0.004, Mat.linen, c * 1.5) }; ring(-0.34, 0.0262, 0.012, c * 1.6, Mat.linen)
            a.stick([V(0, -0.06, 0), V(0, 0.045, 0)] + (1...9).map { let g = Float($0) / 9 * .pi; return V(0, 0.045 + sinf(g) * 0.030, 0.030 - cosf(g) * 0.030) } + [V(0, 0.020, 0.060)], 0.0105, 0.0095, Mat.timber, pale * 0.7, sides: 12)
        case .folder: slab(0.33, 0.24, 0.012, 0.012, Mat.paint, a.pick([rgb(0.42, 0.30, 0.15), rgb(0.03, 0.05, 0.10), rgb(0.30, 0.025, 0.025), rgb(0.09, 0.10, 0.11)])); slab(0.312, 0.232, 0.007, 0.018, Mat.paint, paper * 1.1)
        case .tablet, .slate:
            let new = self == .slate, w: Float = new ? 0.17 : 0.165, h: Float = 0.235, x0 = inward > 0 ? Float(-0.01) : 0.01 - w, t: Float = new ? 0.0022 : 0.0038
            a.f.box(x0, x0 + w, -0.075, h - 0.075, -t, t, Mat.paint, new ? rgb(0.022, 0.030, 0.038) : rgb(0.016, 0.017, 0.019), bottom: true); for s in [Float(-1), 1] { let z0 = s > 0 ? t : -t - 0.0005, m: Float = new ? 0.004 : 0.009; if s < 0 && !new || s > 0 && new { continue }
                a.f.box(x0 + m, x0 + w - m, -0.075 + m, h - 0.075 - m, z0, z0 + 0.0005, Mat.emissive, new ? rgb(0.02, 0.16, 0.22) : rgb(0.30, 0.42, 0.55), e: new ? 7 : 6) }
            if new {      // seen from behind: dark glass, a lit rim and a mark
                for (a0, a1, b0, b1) in [(x0, x0 + w, -0.075, -0.0735), (x0, x0 + w, h - 0.0765, h - 0.075), (x0, x0 + 0.0015, -0.075, h - 0.075), (x0 + w - 0.0015, x0 + w, -0.075, h - 0.075)] as [(Float, Float, Float, Float)] { a.f.box(a0, a1, b0, b1, -t - 0.001, t + 0.001, Mat.emissive, rgb(0.20, 0.75, 0.90), e: 9, bottom: true) }
                a.f.dome(x0 + w / 2, 0.045, t, V(0.016, 0.016, 0.0008), 0, .pi, 20, 6, Mat.emissive, rgb(0.20, 0.75, 0.90), e: 8)
                let z = -t - 0.0012; scribble(x0 + 0.015, x0 + w - 0.015, 0.02, h - 0.095, z, 9, rgb(0.25, 0.85, 1.0), e: 9); a.f.box(x0 + 0.015, x0 + w - 0.015, -0.06, -0.01, z, z + 0.0004, Mat.emissive, rgb(0.05, 0.45, 0.55), e: 8) }
        }
        CityPropBuilder.finish(&a.f); for i in a.f.out.indices { a.f.out[i].pos *= SIMD4(40, 40, 40, 1) }; return a.f.out
    }
}
