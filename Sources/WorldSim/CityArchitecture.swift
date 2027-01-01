import Foundation
import simd

/// Regional building tradition, chosen from the city's biome.
enum CityTradition { case temperate, cold, arid, tropical, savanna
    static func of(_ b: Biome) -> CityTradition {
        switch b {
        case .desert: return .arid
        case .savanna: return .savanna
        case .rainforest: return .tropical
        case .iceCap, .seaIce, .tundra, .borealForest, .alpine: return .cold
        default: return .temperate
        }
    }
}

/// Builds single buildings in a local metre frame: +z faces the street, origin at the centre of the plot.
struct CityArchitect {
    /// Leaves out balconies and small mouldings, for the far quarters of a big city.
    var plain = false
    var f = CityForge()
    var rng = SplitMix64(seed: 1)
    var trad: CityTradition = .temperate
    var era = 12
    /// Height of the ground anywhere, when building on real land rather than on a drawing board.
    var soil: ((SIMD2<Float>) -> Float)?
    /// Sets everything built since `i` down on the ground under it: what was made for level land follows the slope.
    mutating func drape(from i: Int = 0) { guard let soil else { return }; for k in i..<f.out.count { let p = f.out[k].pos; f.out[k].pos.y += soil(SIMD2(p.x, p.z)) - f.base } }

    mutating func r(_ a: Float = 0, _ b: Float = 1) -> Float { a + (b - a) * rng.nextFloat() }
    mutating func chance(_ p: Float) -> Bool { rng.nextFloat() < p }
    mutating func pick<T>(_ a: [T]) -> T { a[min(a.count - 1, Int(rng.nextFloat() * Float(a.count)))] }

    static let brickReds = [rgb(0.27, 0.105, 0.065), rgb(0.32, 0.14, 0.085), rgb(0.21, 0.085, 0.060), rgb(0.36, 0.22, 0.13), rgb(0.24, 0.16, 0.12)]
    static let stuccos = [rgb(0.62, 0.58, 0.49), rgb(0.58, 0.45, 0.27), rgb(0.55, 0.36, 0.26), rgb(0.44, 0.47, 0.46), rgb(0.60, 0.53, 0.40), rgb(0.66, 0.64, 0.58), rgb(0.47, 0.50, 0.40)]
    static let tropicals = [rgb(0.62, 0.50, 0.22), rgb(0.28, 0.48, 0.46), rgb(0.60, 0.34, 0.26), rgb(0.64, 0.62, 0.55), rgb(0.33, 0.46, 0.32), rgb(0.36, 0.45, 0.58)]
    static let stones = [rgb(0.44, 0.38, 0.28), rgb(0.40, 0.37, 0.31), rgb(0.48, 0.44, 0.36), rgb(0.34, 0.32, 0.28)]
    static let muds = [rgb(0.42, 0.29, 0.17), rgb(0.48, 0.35, 0.21), rgb(0.36, 0.25, 0.16), rgb(0.55, 0.43, 0.29)]
    static let tiles = [rgb(0.36, 0.145, 0.075), rgb(0.30, 0.115, 0.065), rgb(0.41, 0.19, 0.10), rgb(0.27, 0.13, 0.085)]
    static let slateC = rgb(0.085, 0.092, 0.105), wood = rgb(0.17, 0.105, 0.062), oak = rgb(0.075, 0.05, 0.034), straw = rgb(0.40, 0.29, 0.13), roofGrey = rgb(0.23, 0.225, 0.215)
    static let doors = [rgb(0.035, 0.055, 0.04), rgb(0.15, 0.025, 0.02), rgb(0.02, 0.035, 0.065), rgb(0.16, 0.09, 0.045), rgb(0.03, 0.03, 0.03)]

    mutating func door(_ x: Float, _ z: Float, w: Float = 1.0, h: Float = 2.15, y: Float = 0.18, col: SIMD3<Float>? = nil, frame: SIMD3<Float> = rgb(0.45, 0.42, 0.36)) {
        let c = col ?? pick(Self.doors)
        f.box(x - w / 2 - 0.14, x + w / 2 + 0.14, y, y + h + 0.16, z, z + 0.10, Mat.paint, frame)
        f.box(x - w / 2, x + w / 2, y, y + h, z, z + 0.13, Mat.planks, c)
        f.box(x + w * 0.32, x + w * 0.36, y + 1.0, y + 1.1, z + 0.13, z + 0.18, Mat.metal, rgb(0.6, 0.45, 0.2))
        f.box(x - w / 2 - 0.25, x + w / 2 + 0.25, -0.5, y, z, z + 0.42, Mat.pavers, rgb(0.33, 0.32, 0.30))
    }
    mutating func chimney(_ x: Float, _ z: Float, _ y0: Float, _ y1: Float, col: SIMD3<Float>? = nil, mat: Int = Mat.brick) {
        let c = col ?? pick(Self.brickReds)
        f.box(x - 0.35, x + 0.35, y0, y1, z - 0.55, z + 0.55, mat, c); f.box(x - 0.42, x + 0.42, y1, y1 + 0.16, z - 0.62, z + 0.62, mat, c * 0.85)
        for k in 0..<2 { f.cylinder(x, z - 0.25 + Float(k) * 0.5, y1 + 0.16, y1 + 0.55, 0.12, 0.10, 8, Mat.clay, rgb(0.34, 0.15, 0.08), cap: Mat.paint, capCol: rgb(0.02, 0.02, 0.02)) }
    }
    mutating func foundation(_ w: Float, _ d: Float, _ h: Float = 0.45, col: SIMD3<Float> = rgb(0.27, 0.26, 0.24), mat: Int = Mat.castle) {
        f.box(-w / 2 - 0.06, w / 2 + 0.06, -4, h, -d / 2 - 0.06, d / 2 + 0.06, mat, col)
    }
    mutating func roofClutter(_ w: Float, _ d: Float, _ y: Float, tall: Bool) {
        let g = rgb(0.38, 0.385, 0.38)
        f.box(-w * 0.18, w * 0.12, y, y + 3.0, -d * 0.30, -d * 0.02, Mat.concrete, rgb(0.36, 0.355, 0.34), top: Mat.gravel, topCol: Self.roofGrey)
        for _ in 0..<(tall ? 7 : 4) {
            let x = r(-w * 0.38, w * 0.38), z = r(d * 0.03, d * 0.36), s = r(0.6, 1.3)
            f.box(x - s, x + s, y, y + 0.2 + s * 1.1, z - s * 0.7, z + s * 0.7, Mat.paint, g, top: Mat.paint, topCol: g * 0.8)
            f.cylinder(x, z, y + 0.2 + s * 1.1, y + 0.32 + s * 1.1, s * 0.5, s * 0.5, 12, Mat.paint, rgb(0.05, 0.05, 0.05))
        }
        f.beam(SIMD3(-w * 0.35, y + 0.09, -d * 0.35), SIMD3(-w * 0.35, y + 0.09, d * 0.35), 0.18, Mat.metal, rgb(0.4, 0.4, 0.4))
        if chance(0.4) { f.cylinder(w * 0.25, -d * 0.25, y, y + r(4, 9), 0.06, 0.02, 6, Mat.metal, rgb(0.3, 0.3, 0.3)) }
    }
    mutating func flatRoof(_ w: Float, _ d: Float, _ y: Float, parapet: Float, mat: Int, col: SIMD3<Float>, top: Int = Mat.gravel) {
        f.quad(SIMD3(-w / 2, y, d / 2), SIMD3(w / 2, y, d / 2), SIMD3(w / 2, y, -d / 2), SIMD3(-w / 2, y, -d / 2), top, top == Mat.gravel ? Self.roofGrey : col, hint: SIMD3(0, 1, 0))
        if parapet > 0 { f.band(w, d, y - 0.05, y + parapet, 0.03, mat, col, thick: 0.25) }
    }

    // MARK: Early eras

    mutating func roundHut(_ rad: Float) {
        let h = r(1.7, 2.2), m = pick(Self.muds), stone = chance(0.35)
        f.cylinder(0, 0, -1.5, h, rad, rad * 0.97, 22, stone ? Mat.castle : Mat.clay, stone ? pick(Self.stones) * 0.8 : m, closed: false)
        f.cylinder(0, 0, h - 0.45, h + rad * r(0.95, 1.25), rad + 0.65, 0.05, 26, Mat.thatch, Self.straw * r(0.7, 1.05), closed: false)
        f.cylinder(0, 0, h - 0.50, h - 0.45, 0.2, rad + 0.62, 26, Mat.planks, rgb(0.05, 0.035, 0.02), closed: false)
        f.box(-0.52, 0.52, -0.3, 1.6, rad * 0.93, rad + 0.06, Mat.planks, rgb(0.03, 0.02, 0.015))
        for x in [Float(-0.58), 0.58] { f.beam(SIMD3(x, -0.4, rad + 0.05), SIMD3(x, 1.7, rad + 0.05), 0.14, Mat.timber, Self.wood) }
        f.beam(SIMD3(-0.75, 1.7, rad + 0.05), SIMD3(0.75, 1.7, rad + 0.05), 0.15, Mat.timber, Self.wood)
        if chance(0.6) { f.dome(rad + 0.8, 0.0, 0.6, SIMD3(0.28, 0.36, 0.28), 0, 2.2, 12, 6, Mat.clay, rgb(0.36, 0.17, 0.09)) }; drape()
    }
    mutating func farmhouse(_ w: Float, _ d: Float, floors: Int) {
        let flat = trad == .arid || (trad == .savanna && chance(0.5)), fh: Float = 2.7, h = Float(floors) * fh + 0.2
        var wl = Mat.clay, tint = pick(Self.muds)
        if era >= 2, chance(0.45), !flat { wl = Mat.castle; tint = pick(Self.stones) }
        if trad == .cold { wl = chance(0.6) ? Mat.weathered : Mat.castle; tint = wl == Mat.castle ? pick(Self.stones) : rgb(0.20, 0.135, 0.085) }
        if trad == .tropical { wl = Mat.weathered; tint = rgb(0.25, 0.165, 0.09) }
        let sd = r()
        foundation(w, d, 0.35, col: pick(Self.stones) * 0.75)
        f.walls(w, d, 0, h, [4, 4, 6, 4], wl, tint, sd, bay: 3.4, floor: fh)
        door(r(-w * 0.2, w * 0.2), d / 2, w: 0.95, h: 1.9, col: Self.wood, frame: Self.oak)
        if flat {
            flatRoof(w, d, h, parapet: 0.55, mat: wl, col: tint, top: wl)
            var x = -w / 2 + 0.7; while x < w / 2 { f.beam(SIMD3(x, h - 0.35, d / 2 - 0.1), SIMD3(x, h - 0.35, d / 2 + 0.5), 0.16, Mat.timber, Self.wood); x += 1.1 }
            if chance(0.5) { f.box(-w / 2, -w / 2 + w * 0.45, h, h + 2.3, -d / 2, -d / 2 + d * 0.5, wl, tint * 0.95) }
        } else {
            let tiled = era >= 3 && trad == .temperate && chance(0.6)
            f.gable(w, d, h, d * (tiled ? 0.26 : 0.46), over: 0.55, alongX: true, tiled ? Mat.clayTiles : (trad == .cold && chance(0.5) ? Mat.weathered : Mat.thatch), tiled ? pick(Self.tiles) : Self.straw * r(0.65, 1), wall: wl, wallCol: tint, seed: sd)
        }
    }
    /// Timber-framed, stone or mud-brick town house of the Middle Ages.
    mutating func medieval(_ w: Float, _ d: Float, floors: Int, shop: Bool) {
        if trad == .arid || trad == .savanna { return aridHouse(w, d, floors: floors) }
        let sd = r(), fh: Float = 2.75, g: Float = 3.0, stoneTint = pick(Self.stones), framed = trad != .tropical && chance(0.65)
        let up = framed ? (chance(0.7) ? pick([rgb(0.62, 0.56, 0.44), rgb(0.55, 0.42, 0.25), rgb(0.66, 0.62, 0.53)]) : Self.brickReds[3]) : (trad == .tropical ? rgb(0.24, 0.15, 0.08) : pick(Self.stuccos))
        let layer = framed ? (up == Self.brickReds[3] ? Mat.oldBrick : Mat.plasterWorn) : (trad == .tropical ? Mat.weathered : pick([Mat.castle, Mat.plasterWorn2, Mat.sandstone])), upT = layer == Mat.castle || layer == Mat.sandstone ? stoneTint : up
        foundation(w, d, 0.4, col: stoneTint * 0.7)
        f.walls(w, d, 0, g, [shop ? 4 : 4, 6, 4, 6], framed ? Mat.castle : layer, framed ? stoneTint : upT, sd, bay: 2.8, floor: g)
        let jet: Float = framed ? 0.42 : 0, W = w, D = d + jet, top = g + Float(floors - 1) * fh
        if floors > 1 {
            f.walls(W, D, g, top, [4, 6, 4, 6], layer, upT, sd, bay: 2.1, floor: fh, v0: fh * 40, cz: jet / 2)
            if jet > 0 { f.quad(SIMD3(-w / 2, g, d / 2), SIMD3(w / 2, g, d / 2), SIMD3(w / 2, g, d / 2 + jet), SIMD3(-w / 2, g, d / 2 + jet), Mat.planks, Self.oak, hint: SIMD3(0, -1, 0))
                var x = -w / 2 + 0.3; while x < w / 2 { f.box(x, x + 0.16, g - 0.22, g, d / 2, d / 2 + jet + 0.12, Mat.timber, Self.oak, bottom: true); x += 0.75 } }
        }
        let zf = d / 2 + jet
        if framed, !plain {
            let t: Float = 0.055, o = Self.oak * r(0.7, 1.5)
            for k in 0...(floors - 1) { let y = g + Float(k) * fh; f.box(-w / 2 - 0.02, w / 2 + 0.02, y - 0.02, y + 0.20, zf, zf + t + 0.03, Mat.timber, o) }
            let n = max(1, Int((w / 2.1).rounded())), bw = w / Float(n)
            for k in 0...n { let x = -w / 2 + Float(k) * bw; f.box(x - 0.10, x + 0.10, g, top, zf, zf + t, Mat.timber, o) }
            for fl in 0..<(floors - 1) { for k in 0..<n where chance(0.45) || k == 0 || k == n - 1 {   // braces clear of the windows
                let x0 = -w / 2 + Float(k) * bw + 0.1, y0 = g + Float(fl) * fh + 0.2; f.beam(SIMD3(x0, y0 + 0.02, zf + t * 0.5), SIMD3(x0 + bw * 0.24, y0 + 0.72, zf + t * 0.5), 0.11, Mat.timber, o); f.beam(SIMD3(x0 + bw - 0.2, y0 + 0.02, zf + t * 0.5), SIMD3(x0 + bw * 0.76 - 0.2, y0 + 0.72, zf + t * 0.5), 0.11, Mat.timber, o) } }
        }
        let gableFront = w < 8.5 && chance(0.75), span = gableFront ? w : D, steep: Float = trad == .cold ? 0.62 : trad == .tropical ? 0.40 : 0.55
        let rm = trad == .cold ? pick([Mat.slate, Mat.weathered]) : trad == .tropical ? Mat.thatch : pick([Mat.clayTiles, Mat.clayTiles, Mat.slate, Mat.thatch]), rc = rm == Mat.clayTiles ? pick(Self.tiles) : rm == Mat.slate ? Self.slateC * 1.4 : rm == Mat.thatch ? Self.straw * 0.8 : rgb(0.16, 0.12, 0.09)
        f.gable(W, D, top, span * steep, over: 0.45, alongX: !gableFront, rm, rc, wall: layer, wallCol: upT, seed: sd, cz: jet / 2)
        if gableFront, span * steep > 3 { f.box(-0.45, 0.45, top + 0.7, top + 1.8, zf - 0.02, zf + 0.05, Mat.glass, rgb(0.05, 0.05, 0.05)); f.band(0.9, 0.05, top + 0.62, top + 0.72, 0.06, Mat.timber, Self.oak, cz: zf + 0.02, thick: 0.04) }
        chimney(w * 0.28, -d * 0.2, top + span * steep * 0.25, top + span * steep + 0.9, col: stoneTint * 0.8, mat: Mat.castle)
        door(shop ? w * 0.30 : r(-w * 0.25, w * 0.25), d / 2, w: 1.0, h: 1.95, col: Self.wood * 0.8, frame: Self.oak)
        if shop { f.box(-w * 0.38, w * 0.08, 0.85, 0.93, d / 2, d / 2 + 0.6, Mat.planks, Self.wood); f.quad(SIMD3(-w * 0.42, 2.7, d / 2), SIMD3(w * 0.12, 2.7, d / 2), SIMD3(w * 0.12, 2.25, d / 2 + 1.1), SIMD3(-w * 0.42, 2.25, d / 2 + 1.1), Mat.linen, pick([rgb(0.35, 0.08, 0.05), rgb(0.42, 0.34, 0.22), rgb(0.10, 0.15, 0.17)]), hint: SIMD3(0, 1, 0)) }
    }
    mutating func aridHouse(_ w: Float, _ d: Float, floors: Int) {
        let sd = r(), fh: Float = 3.0, h = fh * Float(floors), m = chance(0.4) ? rgb(0.60, 0.52, 0.40) : pick(Self.muds) * 1.15, wl = pick([Mat.clay, Mat.plasterWorn2, Mat.sandstone])
        foundation(w, d, 0.3, col: m * 0.8, mat: wl)
        f.walls(w, d, 0, h, [4, 4, 6, 6], wl, m, sd, bay: 3.1, floor: fh)
        flatRoof(w, d, h, parapet: 0.9, mat: wl, col: m, top: wl)
        if chance(0.5) { let k = r(0.35, 0.6), y = h + 2.6; f.walls(w * k, d * 0.5, h, y, [4, 6, 6, 6], wl, m, sd, bay: 2.6, floor: 2.6, cx: -w * (1 - k) / 2, cz: -d * 0.25); f.box(-w / 2, -w / 2 + w * k, y, y + 0.1, -d / 2, 0, wl, m) }
        if chance(0.22) { f.dome(w * 0.2, h, -d * 0.15, SIMD3(repeating: min(w, d) * 0.24), 0, 1.57, 22, 8, Mat.stucco, rgb(0.62, 0.58, 0.50)) }
        // Carved wooden bay window (mashrabiya) and awning.
        if floors > 1, chance(0.55) { let x = r(-w * 0.25, w * 0.25); f.box(x - 1, x + 1, fh + 0.6, fh + 2.7, d / 2, d / 2 + 0.75, Mat.planks, rgb(0.16, 0.09, 0.05), bottom: true); for k in 0..<7 { let q = x - 0.9 + Float(k) * 0.29; f.box(q, q + 0.05, fh + 0.7, fh + 2.6, d / 2 + 0.75, d / 2 + 0.79, Mat.timber, rgb(0.09, 0.05, 0.03)) } }
        if chance(0.5) { let c = pick([rgb(0.42, 0.10, 0.06), rgb(0.10, 0.22, 0.24), rgb(0.50, 0.40, 0.24)]); f.quad(SIMD3(-w * 0.4, 2.7, d / 2), SIMD3(w * 0.2, 2.7, d / 2), SIMD3(w * 0.2, 2.3, d / 2 + 1.6), SIMD3(-w * 0.4, 2.3, d / 2 + 1.6), Mat.linen, c, hint: SIMD3(0, 1, 0)) }
        door(w * 0.3, d / 2, w: 1.15, h: 2.2, col: pick([rgb(0.05, 0.16, 0.20), Self.wood, rgb(0.10, 0.16, 0.08)]), frame: m * 0.7)
    }

    // MARK: Town houses, 1500 – 1950

    mutating func townhouse(_ w: Float, _ d: Float, floors: Int, shop: Bool) {
        let sd = r(), fh: Float = r(3.1, 3.5), g: Float = shop ? 4.0 : 3.5
        var layer = pick([Mat.brick, Mat.redBrick, Mat.oldBrick, Mat.sandstone, Mat.stucco, Mat.stucco, Mat.plasterWorn, Mat.beige]), tint = pick(Self.stuccos)
        switch trad {
        case .arid, .savanna: layer = pick([Mat.sandstone, Mat.plasterWorn, Mat.stucco]); tint = pick([rgb(0.60, 0.50, 0.35), rgb(0.64, 0.58, 0.47), rgb(0.55, 0.41, 0.26)])
        case .tropical: layer = pick([Mat.stucco, Mat.plasterWorn, Mat.plasterWorn2]); tint = pick(Self.tropicals)
        case .cold: if chance(0.35) { layer = Mat.weathered; tint = pick([rgb(0.36, 0.07, 0.045), rgb(0.50, 0.36, 0.12), rgb(0.20, 0.25, 0.26), rgb(0.60, 0.58, 0.52)]) }
        default: break
        }
        if layer <= Mat.oldBrick { tint = pick(Self.brickReds) } else if layer == Mat.sandstone, trad == .temperate || trad == .cold { tint = pick(Self.stones) }
        let trim = layer <= Mat.oldBrick ? rgb(0.48, 0.44, 0.36) : mixv(tint, rgb(0.62, 0.59, 0.52), 0.6), up = chance(0.25) ? 7 : 0, bay = r(2.0, 2.7)
        foundation(w, d, 0.5, col: trim * 0.7)
        let top = g + Float(floors - 1) * fh
        f.walls(w, d, 0, g, [shop ? 3 : up, 6, 0, 6], shop ? layer : (chance(0.4) ? Mat.sandstone : layer), shop ? tint : tint, sd, bay: shop ? w / max(1, (w / 4.2).rounded()) : bay, floor: g)
        if floors > 1 { f.walls(w, d, g, top, [up, chance(0.35) ? 0 : 6, 0, chance(0.35) ? 0 : 6], layer, tint, sd, bay: bay, floor: fh, v0: fh * 40) }
        // Mouldings: string course, sills line, cornice with brackets.
        f.box(-w / 2 - 0.01, w / 2 + 0.01, g - 0.12, g + 0.16, d / 2, d / 2 + 0.16, Mat.paint, trim, bottom: true)
        f.box(-w / 2 - 0.05, w / 2 + 0.05, top - 0.42, top - 0.12, d / 2, d / 2 + 0.22, Mat.paint, trim, bottom: true); f.box(-w / 2 - 0.05, w / 2 + 0.05, top - 0.12, top + 0.10, d / 2, d / 2 + 0.48, Mat.paint, trim, bottom: true)
        var x = -w / 2 + 0.25; while !plain, x < w / 2 - 0.1 { f.box(x, x + 0.13, top - 0.36, top - 0.12, d / 2 + 0.22, d / 2 + 0.42, Mat.paint, trim, bottom: true); x += 0.62 }
        for sx in [-w / 2 + 0.05, w / 2 - 0.35] where chance(0.5) { f.box(sx, sx + 0.30, 0, top - 0.42, d / 2, d / 2 + 0.07, Mat.paint, trim) }
        f.cylinder(w / 2 - 0.12, d / 2 + 0.1, 0.1, top - 0.3, 0.05, 0.05, 6, Mat.paint, rgb(0.05, 0.05, 0.055))
        if up == 7, floors > 1, !plain { for k in 1..<floors where k == 1 || chance(0.5) { ironBalcony(-w * 0.42, w * 0.42, g + Float(k - 1) * fh + 0.08, d / 2, 0.75) } }
        // Roof.
        let kind = trad == .arid || trad == .savanna ? 3 : (trad == .tropical ? pick([1, 3]) : pick([0, 0, 1, 1, 2, 3]))
        switch kind {
        case 0:
            let h = d * r(0.36, 0.46), slate = trad == .cold || chance(0.5)
            f.gable(w, d, top + 0.1, h, over: 0.15, alongX: true, slate ? Mat.slate : Mat.clayTiles, slate ? Self.slateC : pick(Self.tiles), wall: layer, wallCol: tint, seed: sd)
            let n = max(1, Int(w / 4)); for k in 0..<n { dormer(-w / 2 + w * (Float(k) + 0.5) / Float(n), d * 0.30, top + 0.1 + h * 0.36, slate ? Mat.slate : Mat.clayTiles, slate ? Self.slateC : Self.tiles[0]) }
            for sx in [-w / 2 + 0.45, w / 2 - 0.45] { chimney(sx, 0, top + h * 0.6, top + h + 1.5) }
        case 1:
            f.hip(w, d, top + 0.1, min(w, d) * 0.28, over: 0.25, trad == .tropical ? Mat.clayTiles : Mat.greyTiles, trad == .tropical ? pick(Self.tiles) : pick([Self.slateC * 1.5, Self.tiles[1]]))
            chimney(-w * 0.28, -d * 0.12, top, top + min(w, d) * 0.28 + 1.3)
        case 2:   // mansard
            f.hip(w, d, top + 0.1, 2.9, over: 0.02, Mat.slate, Self.slateC, inset: 1.0, flat: Mat.metalPlate, flatCol: rgb(0.20, 0.22, 0.23))
            let n = max(1, Int(w / 2.8)); for k in 0..<n { dormer(-w / 2 + w * (Float(k) + 0.5) / Float(n), d / 2 - 0.35, top + 0.45, Mat.slate, Self.slateC) }
            for sx in [-w / 2 + 0.45, w / 2 - 0.45] { chimney(sx, -d * 0.1, top, top + 4.4) }
        default:
            let dry = trad == .arid || trad == .savanna; flatRoof(w, d, top + 0.1, parapet: 0.9, mat: dry ? layer : Mat.paint, col: dry ? tint : trim, top: dry ? Mat.plasterWorn2 : Mat.gravel)
            if dry { if chance(0.6) { f.box(-w * 0.4, -w * 0.05, top + 0.1, top + 2.6, -d * 0.45, -d * 0.12, layer, tint * 0.95) } } else { chimney(w * 0.3, -d * 0.25, top, top + 1.9) }
        }
        if shop {
            if chance(0.55) { awning(-w * 0.44, w * 0.44, 3.05, d / 2) }
        } else { door(w * (chance(0.5) ? 0.5 : -0.5) * 0.62, d / 2 + 0.02, w: 1.1, h: 2.4, y: 0.35, frame: trim) }
    }
    mutating func awning(_ x0: Float, _ x1: Float, _ y: Float, _ z: Float) {
        let c = pick([rgb(0.05, 0.12, 0.07), rgb(0.35, 0.04, 0.03), rgb(0.03, 0.06, 0.13), rgb(0.50, 0.44, 0.33), rgb(0.07, 0.07, 0.075)]), n = max(4, Int((x1 - x0) / 0.45)), s = (x1 - x0) / Float(n), stripe = chance(0.4)
        for k in 0..<n { let a = x0 + Float(k) * s, col = stripe && k % 2 == 1 ? rgb(0.62, 0.59, 0.52) : c
            f.quad(SIMD3(a, y, z), SIMD3(a + s, y, z), SIMD3(a + s, y - 0.55, z + 1.25), SIMD3(a, y - 0.55, z + 1.25), Mat.linen, col, hint: SIMD3(0, 1, 0)); f.quad(SIMD3(a, y - 0.55, z + 1.25), SIMD3(a + s, y - 0.55, z + 1.25), SIMD3(a + s, y - 0.80, z + 1.25), SIMD3(a, y - 0.80, z + 1.25), Mat.linen, col, hint: SIMD3(0, 0, 1)) }
    }
    mutating func ironBalcony(_ x0: Float, _ x1: Float, _ y: Float, _ z: Float, _ dep: Float) {
        let i = rgb(0.02, 0.022, 0.024); f.box(x0, x1, y - 0.14, y, z, z + dep, Mat.paint, rgb(0.42, 0.40, 0.35), bottom: true)
        f.box(x0, x1, y + 0.94, y + 0.99, z + dep - 0.05, z + dep, Mat.paint, i, bottom: true); f.box(x0, x1, y + 0.08, y + 0.11, z + dep - 0.04, z + dep - 0.01, Mat.paint, i)
        for x in [x0, x1 - 0.04] { f.box(x, x + 0.04, y + 0.94, y + 0.99, z, z + dep, Mat.paint, i); f.box(x, x + 0.04, y, y + 0.94, z + dep * 0.5, z + dep * 0.5 + 0.03, Mat.paint, i) }
        var x = x0; while x < x1 { f.quad(SIMD3(x, y, z + dep - 0.02), SIMD3(x + 0.025, y, z + dep - 0.02), SIMD3(x + 0.025, y + 0.95, z + dep - 0.02), SIMD3(x, y + 0.95, z + dep - 0.02), Mat.paint, i, hint: SIMD3(0, 0, 1)); x += 0.16 }
    }
    mutating func dormer(_ x: Float, _ z: Float, _ y: Float, _ mat: Int, _ col: SIMD3<Float>) {
        let w: Float = 0.62, c = rgb(0.52, 0.49, 0.42)
        f.box(x - w, x + w, y - 0.4, y + 1.35, z - 2.2, z + 0.1, Mat.paint, c, top: mat, topCol: col); f.box(x - w + 0.14, x + w - 0.14, y + 0.12, y + 1.2, z + 0.1, z + 0.13, Mat.glass, rgb(0.05, 0.055, 0.06), e: 0.5)
        f.box(x - 0.03, x + 0.03, y + 0.12, y + 1.2, z + 0.13, z + 0.16, Mat.paint, c); f.box(x - w + 0.14, x + w - 0.14, y + 0.64, y + 0.69, z + 0.13, z + 0.16, Mat.paint, c)
        for s in [Float(-1), 1] { f.quad(SIMD3(x + s * (w + 0.12), y + 1.30, z + 0.25), SIMD3(x, y + 1.85, z + 0.25), SIMD3(x, y + 1.85, z - 2.4), SIMD3(x + s * (w + 0.12), y + 1.30, z - 2.4), mat, col, hint: SIMD3(s, 1, 0)) }
        f.tri(SIMD3(x - w, y + 1.35, z + 0.1), SIMD3(x + w, y + 1.35, z + 0.1), SIMD3(x, y + 1.83, z + 0.1), Mat.paint, c, hint: SIMD3(0, 0, 1))
    }
    mutating func factory(_ w: Float, _ d: Float) {
        let b = pick(Self.brickReds) * 0.85, sd = r(), h: Float = 8.4
        foundation(w, d, 0.6); f.walls(w, d, 0, h, [5, 5, 5, 5], Mat.oldBrick, b, sd, bay: 4.2, floor: 4.2)
        f.band(w, d, h - 0.5, h, 0.14, Mat.oldBrick, b * 0.8)
        let n = max(2, Int(d / 5)), s = d / Float(n)   // north-light sawtooth roof
        for k in 0..<n { let z1 = d / 2 - Float(k) * s, z0 = z1 - s
            f.quad(SIMD3(-w / 2, h, z1), SIMD3(w / 2, h, z1), SIMD3(w / 2, h + 2.4, z0), SIMD3(-w / 2, h + 2.4, z0), Mat.iron, rgb(0.20, 0.19, 0.185), hint: SIMD3(0, 1, 0))
            f.quad(SIMD3(w / 2, h, z0), SIMD3(-w / 2, h, z0), SIMD3(-w / 2, h + 2.4, z0), SIMD3(w / 2, h + 2.4, z0), Mat.glass, rgb(0.10, 0.12, 0.12), hint: SIMD3(0, 0, -1), e: 0.5)
            for x in [-w / 2, w / 2] { f.tri(SIMD3(x, h, z1), SIMD3(x, h, z0), SIMD3(x, h + 2.4, z0), Mat.oldBrick, b, hint: SIMD3(x, 0, 0)) } }
        let cx = w * 0.36, cz = -d * 0.36; f.cylinder(cx, cz, 0, 27, 1.35, 0.85, 20, Mat.oldBrick, b, cap: Mat.paint, capCol: rgb(0.01, 0.01, 0.01)); f.cylinder(cx, cz, 25.6, 26.4, 1.05, 1.05, 20, Mat.oldBrick, b * 0.7, closed: false)
        f.box(-2, 2, 0, 3.6, d / 2, d / 2 + 0.12, Mat.planks, rgb(0.05, 0.08, 0.06))
    }

    // MARK: 20th century and later

    mutating func apartment(_ w: Float, _ d: Float, floors: Int, shop: Bool) {
        let sd = r(), fh: Float = 3.0, g: Float = shop ? 4.2 : 3.3, modern = era >= 12
        let layer = modern ? pick([Mat.stucco, Mat.concrete, Mat.brick, Mat.beige, Mat.concrete]) : pick([Mat.brick, Mat.redBrick, Mat.concrete, Mat.stucco])
        var tint = layer <= 1 ? pick(Self.brickReds) : pick([rgb(0.60, 0.585, 0.55), rgb(0.42, 0.40, 0.37), rgb(0.55, 0.48, 0.38), rgb(0.30, 0.29, 0.28), rgb(0.62, 0.62, 0.61)])
        if trad == .tropical || trad == .arid, layer > 1 { tint = trad == .arid ? pick([rgb(0.62, 0.53, 0.38), rgb(0.66, 0.60, 0.50)]) : pick(Self.tropicals) }
        let top = g + Float(floors - 1) * fh, st0 = pick([7, 1, 0, 7]), st = plain ? 0 : st0, bay = r(2.8, 3.8), acc = tint * 0.6 + rgb(0.12, 0.12, 0.12)
        foundation(w, d, 0.4, mat: Mat.concrete)
        f.walls(w, d, 0, g, [shop ? 3 : 0, 6, 0, 6], layer, tint, sd, bay: shop ? 4.5 : bay, floor: g)
        f.walls(w, d, g, top, [st, 0, st, 0], layer, tint, sd, bay: bay, floor: fh, v0: fh * 40)
        f.box(-w / 2 - 0.02, w / 2 + 0.02, g - 0.2, g + 0.1, d / 2, d / 2 + 0.25, Mat.concrete, acc, bottom: true)
        let n = max(1, Int((w / bay).rounded())), bw = w / Float(n), glassy = modern && chance(0.6), stagger = chance(0.4), full = chance(0.35)
        if st != 0 { for sg in [Float(1), -1] { for k in 1..<max(2, floors) { for b in 0..<n where full || (b + (stagger ? k : 0)) % 2 == 0 {
            let x0 = -w / 2 + Float(b) * bw + (full ? 0 : 0.12), x1 = x0 + bw - (full ? 0 : 0.24), y = g + Float(k - 1) * fh, z = sg * d / 2, z1 = z + sg * 1.35
            f.box(x0, x1, y - 0.18, y + 0.02, min(z, z1), max(z, z1), Mat.concrete, tint, bottom: true)
            f.box(x0, x1, y + 0.02, y + 1.02, min(z1, z1 - sg * 0.05), max(z1, z1 - sg * 0.05), glassy ? Mat.glass : Mat.paint, glassy ? rgb(0.25, 0.32, 0.33) : acc); f.box(x0, x1, y + 1.02, y + 1.08, min(z1, z1 - sg * 0.07), max(z1, z1 - sg * 0.07), Mat.metal, rgb(0.4, 0.4, 0.4))
            for x in [x0, x1 - 0.05] { f.box(x, x + 0.05, y + 0.02, y + 1.02, min(z, z1), max(z, z1), glassy ? Mat.glass : Mat.paint, glassy ? rgb(0.25, 0.32, 0.33) : acc) }
        } } } }
        flatRoof(w, d, top, parapet: 1.0, mat: layer, col: tint); roofClutter(w, d, top, tall: false)
        door(w * 0.36, d / 2 + 0.02, w: 1.7, h: 2.5, y: 0.1, col: rgb(0.03, 0.035, 0.04), frame: acc)
        if shop, chance(0.5) { awning(-w * 0.4, w * 0.2, 3.2, d / 2) }
    }
    /// Plan outline (counter-clockwise from the front left), with cut or rounded corners.
    func outline(_ w: Float, _ d: Float, cut: Float, round: Bool) -> [SIMD2<Float>] {
        let W = w / 2, D = d / 2; if cut < 0.1 { return [SIMD2(-W, D), SIMD2(W, D), SIMD2(W, -D), SIMD2(-W, -D)] }
        var p: [SIMD2<Float>] = []; let n = round ? 6 : 1
        for (cx, cz, a0) in [(W - cut, D - cut, Float.pi / 2), (W - cut, -D + cut, 0), (-W + cut, -D + cut, -Float.pi / 2), (-W + cut, D - cut, -Float.pi)] { for k in 0...n { let a = a0 - Float(k) / Float(n) * .pi / 2; p.append(SIMD2(cx + cosf(a) * cut, cz + sinf(a) * cut)) } }
        return p
    }
    mutating func shaft(_ p: [SIMD2<Float>], _ y0: Float, _ y1: Float, _ style: Int, _ layer: Int, _ tint: SIMD3<Float>, _ sd: Float, bay: Float, fl: Float, cap: SIMD3<Float>) {
        for i in 0..<p.count { f.wall(p[i], p[(i + 1) % p.count], y0, y1, style, layer, tint, sd, bay: bay, floor: fl, v0: fl * 40) }
        for i in 1..<(p.count - 1) { f.tri(SIMD3(p[0].x, y1, p[0].y), SIMD3(p[i].x, y1, p[i].y), SIMD3(p[i + 1].x, y1, p[i + 1].y), Mat.gravel, cap, hint: SIMD3(0, 1, 0)) }
    }
    mutating func rim(_ p: [SIMD2<Float>], _ y0: Float, _ y1: Float, _ proj: Float, _ mat: Int, _ col: SIMD3<Float>) {
        let q = p.map { $0 + simd_normalize($0) * proj }
        for i in 0..<p.count { let a = q[i], b = q[(i + 1) % p.count], c = p[i] * 0.965, e = p[(i + 1) % p.count] * 0.965, o = SIMD3(a.x + b.x, 0, a.y + b.y)
            f.quad(SIMD3(a.x, y0, a.y), SIMD3(b.x, y0, b.y), SIMD3(b.x, y1, b.y), SIMD3(a.x, y1, a.y), mat, col, hint: o); f.quad(SIMD3(a.x, y1, a.y), SIMD3(b.x, y1, b.y), SIMD3(e.x, y1, e.y), SIMD3(c.x, y1, c.y), mat, col, hint: SIMD3(0, 1, 0))
            f.quad(SIMD3(c.x, y0, c.y), SIMD3(e.x, y0, e.y), SIMD3(e.x, y1, e.y), SIMD3(c.x, y1, c.y), mat, col, hint: -o); f.quad(SIMD3(a.x, y0, a.y), SIMD3(b.x, y0, b.y), SIMD3(p[(i + 1) % p.count].x, y0, p[(i + 1) % p.count].y), SIMD3(p[i].x, y0, p[i].y), mat, col, hint: SIMD3(0, -1, 0)) }
    }
    mutating func tower(_ w: Float, _ d: Float, floors: Int, spire: Bool = false) {
        let sd = r(), fl: Float = 3.7, glass = era >= 12 ? chance(0.72) : (era >= 11 && chance(0.4)), g: Float = 5.4
        let stone = pick([rgb(0.56, 0.52, 0.44), rgb(0.40, 0.38, 0.35), rgb(0.60, 0.59, 0.56), rgb(0.33, 0.20, 0.13)]), tint = glass ? pick([rgb(0.10, 0.11, 0.12), rgb(0.45, 0.46, 0.47), rgb(0.03, 0.035, 0.04)]) : stone
        let layer = glass ? Mat.concrete : pick([Mat.concrete, Mat.concrete, Mat.sandstone]), style = glass ? 2 : (era <= 11 && chance(0.5) ? 0 : 1), trim = glass ? tint : tint * 0.8
        // Podium with shops and lobby.
        let pf = max(1, min(4, floors / 7)), ph = g + Float(pf - 1) * fl
        foundation(w, d, 0.2, mat: Mat.concrete); f.walls(w, d, 0, g, [3, 3, 6, 3], layer, tint, sd, bay: 5, floor: g)
        if pf > 1 { f.walls(w, d, g, ph, [style, style, style, style], layer, tint, r(), bay: 3.2, floor: fl, v0: fl * 40) }
        flatRoof(w, d, ph, parapet: 1.1, mat: Mat.paint, col: trim); f.box(-3, 3, 3.6, 3.85, d / 2, d / 2 + 2.6, Mat.paint, rgb(0.05, 0.05, 0.055), bottom: true)
        let deco = !glass && era <= 11, cut: Float = deco ? 0 : pick([0, 0, 1.6, 4.0, min(w, d) * 0.28]), round = cut > 2 && chance(0.6)
        var W = w * r(0.72, 0.86), D = d * r(0.72, 0.86), y = ph, left = floors - pf; let tiers = deco ? 4 : pick([1, 1, 2, 3])
        for t in 0..<tiers {
            let n = t == tiers - 1 ? left : max(2, Int(Float(left) * r(0.42, 0.62))); left -= n; let p = outline(W, D, cut: min(cut, min(W, D) * 0.4), round: round), y1 = y + Float(n) * fl
            shaft(p, y, y1, style, layer, tint, sd, bay: glass ? 1.6 : (style == 1 ? 3.6 : 2.4), fl: fl, cap: Self.roofGrey)
            rim(p, y1 - 0.4, y1 + (t == tiers - 1 ? 1.6 : 0.8), glass ? 0.05 : 0.18, glass ? Mat.metal : Mat.paint, glass ? rgb(0.42, 0.43, 0.44) : trim)
            if !plain, deco || (!glass && style == 1) {   // piers running the full height
                for (a, b) in [(0, 1), (1, 2), (2, 3), (3, 0)] where p.count == 4 { let q0 = p[a], q1 = p[b], L = simd_distance(q0, q1), k = max(2, Int(L / 4.8)), t2 = (q1 - q0) / L, nn = SIMD2(-t2.y, t2.x)
                    for i in 0...k { let c = q0 + t2 * (0.3 + (L - 0.6) * Float(i) / Float(k)) + nn * 0.2; f.box(c.x - 0.3, c.x + 0.3, y, y1 + (deco ? 1.6 : 0), c.y - 0.3, c.y + 0.3, layer, tint * 1.05) } }
            } else if glass, !plain, chance(0.5) { for k in stride(from: 6, to: n, by: 9) { rim(p, y + Float(k) * fl - 0.5, y + Float(k) * fl + 0.5, 0.12, Mat.metalPlate, tint * 0.7) } }
            y = y1; W *= deco ? 0.78 : 0.82; D *= deco ? 0.78 : 0.86; if left <= 0 { break }
        }
        roofClutter(W, D, y, tall: true)
        if spire || (floors > 26 && chance(0.5)) { let h = Float(floors) * 0.95; f.cylinder(0, 0, y, y + 4, W * 0.22, W * 0.16, 12, Mat.metal, rgb(0.35, 0.36, 0.37)); f.cylinder(0, 0, y + 4, y + 4 + h * 0.5, 0.9, 0.45, 10, Mat.metal, rgb(0.45, 0.46, 0.47)); f.cylinder(0, 0, y + 4 + h * 0.5, y + 4 + h, 0.22, 0.05, 8, Mat.metal, rgb(0.5, 0.5, 0.5)); f.dome(0, y + 4 + h, 0, SIMD3(repeating: 0.35), 0, .pi, 8, 6, Mat.emissive, rgb(1, 0.05, 0.03), e: 8) }
        door(0, d / 2 + 0.02, w: 3.4, h: 3.0, y: 0.05, col: rgb(0.03, 0.035, 0.04), frame: rgb(0.3, 0.3, 0.3))
    }
    mutating func villa(_ w: Float, _ d: Float) {   // detached house of any age after 1500
        let sd = r(), brick = chance(0.4), layer = trad == .cold && chance(0.6) ? Mat.weathered : (brick ? Mat.brick : Mat.stucco), tint = brick && layer == Mat.brick ? pick(Self.brickReds) : (trad == .tropical ? pick(Self.tropicals) : pick(Self.stuccos)), fl = chance(0.6) ? 2 : 1, h = Float(fl) * 2.9 + 0.3
        foundation(w, d, 0.4); f.walls(w, d, 0, h, [0, 0, 0, 0], layer, tint, sd, bay: 2.9, floor: 2.9)
        if trad == .arid { flatRoof(w, d, h, parapet: 0.8, mat: layer, col: tint) }
        else if chance(0.5) { f.hip(w, d, h, min(w, d) * 0.33, over: 0.55, trad == .cold ? Mat.slate : Mat.clayTiles, trad == .cold ? Self.slateC : pick(Self.tiles)) }
        else { f.gable(w, d, h, d * 0.42, over: 0.5, alongX: true, chance(0.5) ? Mat.greyTiles : Mat.clayTiles, chance(0.5) ? Self.slateC * 1.4 : pick(Self.tiles), wall: layer, wallCol: tint, seed: sd) }
        if trad != .arid { chimney(w * 0.32, 0, h, h + min(w, d) * 0.42 + 0.9) }
        door(0, d / 2, w: 1.05, y: 0.35); for x in [Float(-1.1), 1.1] { f.cylinder(x, d / 2 + 1.4, 0, 2.7, 0.08, 0.07, 8, Mat.paint, rgb(0.6, 0.58, 0.53)) }
        f.box(-1.5, 1.5, 2.7, 2.9, d / 2, d / 2 + 1.6, Mat.paint, rgb(0.6, 0.58, 0.53), top: Mat.slate, topCol: Self.slateC, bottom: true)
    }

    // MARK: Public buildings

    mutating func classical(_ w: Float, _ d: Float, dome: Bool) {
        let s = trad == .arid ? rgb(0.60, 0.50, 0.35) : rgb(0.56, 0.52, 0.44), h: Float = era >= 6 ? 13 : 8.5, sd = r(), D = d * 0.8, zf = D / 2 - 3.2
        for k in 0..<6 { let e = Float(6 - k) * 0.42; f.box(-w / 2 - e, w / 2 + e, k == 0 ? -4 : Float(k) * 0.17, Float(k + 1) * 0.17, -D / 2 - e, D / 2 + e, Mat.sandstone, s * 0.92) }
        f.walls(w * 0.94, D - 3.6, 1, h, [era >= 5 ? 0 : 6, era >= 5 ? 0 : 6, 6, era >= 5 ? 0 : 6], Mat.sandstone, s, sd, bay: 3.8, floor: 6, cz: -1.8)
        let n = max(4, Int(w / 3.4)); for k in 0..<n { let x = -w * 0.45 + w * 0.9 * Float(k) / Float(n - 1), z = D / 2 - 0.7
            f.box(x - 0.75, x + 0.75, 1.02, 1.32, z - 0.75, z + 0.75, Mat.marble, s); f.cylinder(x, z, 1.32, h - 0.8, 0.58, 0.47, 18, Mat.marble, s * 1.04, closed: false); f.cylinder(x, z, h - 0.8, h - 0.4, 0.48, 0.80, 18, Mat.marble, s, closed: false); f.box(x - 0.8, x + 0.8, h - 0.4, h, z - 0.8, z + 0.8, Mat.marble, s) }
        f.box(-w / 2, w / 2, h, h + 1.5, -D / 2, D / 2, Mat.sandstone, s, bottom: true); f.band(w, D, h + 1.5, h + 1.85, 0.45, Mat.sandstone, s * 1.03)
        f.gable(w, D, h + 1.8, w * 0.13, over: 0.35, alongX: false, trad == .arid || era < 6 ? Mat.clayTiles : Mat.slate, era < 6 ? Self.tiles[0] : Self.slateC, wall: Mat.sandstone, wallCol: s, seed: sd)
        f.box(-1.4, 1.4, 1.02, 5.6, zf - 0.02, zf + 0.25, Mat.planks, rgb(0.10, 0.055, 0.03))
        if dome { let R = min(w, D) * 0.24, y = h + 1.8; f.cylinder(0, -1, y, y + R * 1.25, R, R, 28, Mat.sandstone, s, closed: false)
            for k in 0..<14 { let a = Float(k) / 14 * 2 * .pi; f.cylinder(cosf(a) * (R + 0.35), -1 + sinf(a) * (R + 0.35), y + R * 0.2, y + R * 1.15, 0.24, 0.21, 8, Mat.marble, s * 1.05) }
            f.cylinder(0, -1, y + R * 1.15, y + R * 1.32, R + 0.7, R + 0.7, 28, Mat.sandstone, s); f.dome(0, y + R * 1.3, -1, SIMD3(R, R * 1.08, R), 0, 1.57, 32, 12, Mat.metalPlate, rgb(0.17, 0.30, 0.25)); f.cylinder(0, -1, y + R * 2.35, y + R * 2.8, R * 0.16, R * 0.14, 10, Mat.marble, s); f.cylinder(0, -1, y + R * 2.8, y + R * 3.3, R * 0.17, 0.02, 10, Mat.metal, rgb(0.75, 0.55, 0.2)) }
    }
    mutating func church(_ w: Float, _ d: Float) {
        let s = pick(Self.stones), sd = r(), nw = min(w * 0.55, 11), nd = d * 0.82, h: Float = era >= 5 ? 12 : 7, slate = Self.slateC * 1.2, z0 = -d * 0.05
        foundation(nw + 6, nd, 0.5, col: s * 0.8); f.walls(nw, nd, 0, h, [6, 6, 6, 6], Mat.castle, s, sd, cz: z0); f.gable(nw, nd, h, nw * 0.72, over: 0.35, alongX: false, Mat.slate, slate, wall: Mat.castle, wallCol: s, seed: sd, cz: z0)
        for sg in [Float(-1), 1] { let ax = sg * (nw / 2 + 1.6); f.box(min(ax - 1.6, ax + 1.6), max(ax - 1.6, ax + 1.6), 0, h * 0.45, z0 - nd / 2, z0 + nd / 2 - 3, Mat.castle, s)
            f.quad(SIMD3(sg * nw / 2, h * 0.62, z0 - nd / 2), SIMD3(sg * nw / 2, h * 0.62, z0 + nd / 2 - 3), SIMD3(sg * (nw / 2 + 3.5), h * 0.44, z0 + nd / 2 - 3), SIMD3(sg * (nw / 2 + 3.5), h * 0.44, z0 - nd / 2), Mat.slate, slate, hint: SIMD3(0, 1, 0))
            let n = max(3, Int(nd / 4.5)); for k in 0..<n { let z = z0 - nd / 2 + nd * (Float(k) + 0.5) / Float(n)
                f.box(sg * (nw / 2 + 3.2) - 0.35, sg * (nw / 2 + 3.2) + 0.35, 0, h * 0.62, z - 2.1, z - 1.5, Mat.castle, s * 0.95)
                arch(at: SIMD3(sg * (nw / 2 + 0.03), h * 0.66, z), w: 1.3, h: h * 0.28, dir: SIMD3(sg, 0, 0)); arch(at: SIMD3(sg * (nw / 2 + 3.23), h * 0.10, z), w: 1.2, h: h * 0.27, dir: SIMD3(sg, 0, 0)) } }
        let t: Float = min(nw * 0.62, 6), tz = z0 + nd / 2 + t * 0.2, th = h * 2.1; f.walls(t, t, 0, th, [6, 6, 6, 6], Mat.castle, s, sd, cz: tz)
        for y in [h * 0.75, h * 1.45, th - 0.3] { f.band(t, t, y, y + 0.35, 0.15, Mat.castle, s * 1.08, cz: tz) }
        for sg in [Float(-1), 1] { arch(at: SIMD3(sg * (t / 2 + 0.03), th - 4.4, tz), w: 1.5, h: 3.2, dir: SIMD3(sg, 0, 0)); arch(at: SIMD3(0, th - 4.4, tz + sg * (t / 2 + 0.03)), w: 1.5, h: 3.2, dir: SIMD3(0, 0, sg)); for q in [Float(-1), 1] { f.cylinder(sg * (t / 2 - 0.3), tz + q * (t / 2 - 0.3), th, th + 2.4, 0.4, 0.03, 8, Mat.castle, s) } }
        f.cylinder(0, tz, th, th + h * 1.35, t * 0.60, 0.05, 8, Mat.slate, slate); f.cylinder(0, tz, th + h * 1.35, th + h * 1.35 + 1.8, 0.06, 0.05, 6, Mat.metal, rgb(0.6, 0.45, 0.15)); f.box(-0.5, 0.5, th + h * 1.35 + 1.1, th + h * 1.35 + 1.22, tz - 0.05, tz + 0.05, Mat.metal, rgb(0.6, 0.45, 0.15))
        arch(at: SIMD3(0, 0.1, tz + t / 2 + 0.04), w: 2.2, h: 3.9, dir: SIMD3(0, 0, 1), door: true); f.dome(0, h * 1.12, tz + t / 2 - 0.05, SIMD3(1.3, 1.3, 0.12), 0, .pi, 24, 8, Mat.glass, rgb(0.16, 0.06, 0.12), e: 1.2)
    }
    mutating func arch(at p: SIMD3<Float>, w: Float, h: Float, dir: SIMD3<Float>, door: Bool = false) {
        let t = SIMD3(dir.z, 0, -dir.x), n = 8; func ring(_ k: Float, _ o: Float) -> [SIMD3<Float>] {
            var q = [p - t * (w / 2 + k) + dir * o]; for i in 0...n { let a = Float.pi - Float(i) / Float(n) * .pi; q.append(p + t * cosf(a) * (w / 2 + k) + SIMD3(0, h - w * 0.7 + sinf(a) * (w * 0.7 + k), 0) + dir * o) }; q.append(p + t * (w / 2 + k) + dir * o); return q }
        let outer = ring(0.24, 0.02), inner = ring(0, 0.05), c = p + SIMD3(0, h * 0.4, 0) + dir * 0.04
        for i in 0..<(outer.count - 1) { f.quad(outer[i], outer[i + 1], inner[i + 1], inner[i], Mat.sandstone, rgb(0.50, 0.46, 0.38), hint: dir); f.tri(inner[i], inner[i + 1], c, door ? Mat.planks : Mat.glass, door ? rgb(0.11, 0.06, 0.035) : rgb(0.10, 0.09, 0.13), hint: dir) }
        f.tri(inner[0], inner[inner.count - 1], c, door ? Mat.planks : Mat.glass, door ? rgb(0.11, 0.06, 0.035) : rgb(0.10, 0.09, 0.13), hint: dir)
    }
    mutating func mosque(_ w: Float, _ d: Float) {
        let s = rgb(0.62, 0.55, 0.42), sd = r(), W = w * 0.72, D = d * 0.62, h: Float = 9, R = min(W, D) * 0.33, tile = pick([rgb(0.04, 0.20, 0.24), rgb(0.55, 0.42, 0.16), rgb(0.50, 0.50, 0.46)])
        foundation(w * 0.96, d * 0.9, 0.5, col: s * 0.85, mat: Mat.sandstone); f.walls(W, D, 0.4, h, [6, 4, 6, 4], Mat.sandstone, s, sd, bay: 4, floor: 4.3, cz: -d * 0.12); f.box(-W / 2, W / 2, h - 0.05, h, -d * 0.12 - D / 2, -d * 0.12 + D / 2, Mat.sandstone, s * 0.9); f.band(W, D, h - 0.1, h + 0.8, 0.12, Mat.sandstone, s, cz: -d * 0.12)
        let cz = -d * 0.12, n = 5; f.cylinder(0, cz, h, h + R * 0.55, R * 1.05, R * 1.05, 24, Mat.sandstone, s, closed: false); f.dome(0, h + R * 0.5, cz, SIMD3(R, R * 1.15, R), 0, 1.75, 34, 14, Mat.stucco, tile); f.cylinder(0, cz, h + R * 1.62, h + R * 1.62 + 1.8, 0.09, 0.02, 6, Mat.metal, rgb(0.8, 0.6, 0.2))
        for x in [-W * 0.36, W * 0.36] { f.dome(x, h, cz + D * 0.28, SIMD3(repeating: R * 0.4), 0, 1.6, 18, 7, Mat.stucco, tile) }
        for k in 0..<n { arch(at: SIMD3(-W * 0.38 + W * 0.76 * Float(k) / Float(n - 1), 0.5, cz + D / 2 + 0.03), w: k == 2 ? 2.8 : 2.0, h: k == 2 ? 6.8 : 4.8, dir: SIMD3(0, 0, 1), door: true) }
        for x in [-w * 0.43, w * 0.43] { let z = d * 0.33; f.box(x - 1.5, x + 1.5, 0, 6, z - 1.5, z + 1.5, Mat.sandstone, s); f.cylinder(x, z, 6, 22, 1.15, 0.95, 16, Mat.sandstone, s, closed: false); f.cylinder(x, z, 21.4, 22, 1.0, 1.75, 16, Mat.sandstone, s); f.cylinder(x, z, 22, 23, 1.75, 1.75, 16, Mat.sandstone, s * 1.05, closed: false); f.cylinder(x, z, 22, 26, 0.72, 0.66, 12, Mat.sandstone, s, closed: false); f.dome(x, 25.9, z, SIMD3(0.85, 1.6, 0.85), 0, 1.7, 14, 8, Mat.stucco, tile) }
    }
    mutating func pagoda(_ w: Float, _ d: Float) {
        let W0 = min(w, d) * 0.66, wood = rgb(0.24, 0.05, 0.03); foundation(W0 * 1.35, W0 * 1.35, 1.2, col: rgb(0.40, 0.38, 0.34)); var y: Float = 1.2
        for k in 0..<5 { let W = W0 * (1 - Float(k) * 0.15), h: Float = 3.7 - Float(k) * 0.28; f.walls(W * 0.7, W * 0.7, y, y + h, [7, 4, 4, 4], Mat.plasterWorn, rgb(0.55, 0.50, 0.41), r(), bay: 2.4, floor: h)
            for sx in [Float(-1), 1] { for sz in [Float(-1), 1] { f.cylinder(sx * W * 0.40, sz * W * 0.40, y, y + h, 0.2, 0.18, 10, Mat.timber, wood) } }; f.band(W * 0.8, W * 0.8, y + h - 0.35, y + h, 0.02, Mat.timber, wood)
            f.hip(W, W, y + h, W * 0.16, over: 0.9, Mat.greyTiles, rgb(0.10, 0.115, 0.11), inset: W * 0.24); y += h + W * 0.11 }
        f.cylinder(0, 0, y, y + 4.5, 0.35, 0.04, 10, Mat.metal, rgb(0.75, 0.52, 0.18))
    }
    mutating func stoneCircle(_ R: Float) {
        for k in 0..<12 { let a = Float(k) / 12 * 2 * .pi, x = cosf(a) * R, z = sinf(a) * R, h = r(2.4, 3.8), g = rgb(0.30, 0.30, 0.28) * r(0.8, 1.15); f.cylinder(x, z, -0.6, h, r(0.6, 0.8), r(0.42, 0.55), 7, Mat.rock, g) }
        f.box(-1.4, 1.4, -0.3, 0.8, -0.8, 0.8, Mat.rock, rgb(0.32, 0.31, 0.29))
    }
    mutating func stepPyramid(_ w: Float) {
        let s = trad == .tropical ? rgb(0.33, 0.33, 0.28) : rgb(0.52, 0.41, 0.26); for k in 0..<7 { let W = w * (1 - Float(k) * 0.125), y = Float(k) * 2.3; f.box(-W / 2, W / 2, k == 0 ? -4 : y, y + 2.3, -W / 2, W / 2, Mat.sandstone, s * (0.92 + Float(k) * 0.02)) }
        for k in 0..<40 { let y = Float(k) * 0.4, z = w / 2 + 1.2 - Float(k) * 0.32; f.box(-2.2, 2.2, 0, y + 0.4, z - 0.34, z, Mat.sandstone, s * 1.05) }
        f.box(-w * 0.09, w * 0.09, 16.1, 20, -w * 0.09, w * 0.09, Mat.sandstone, s); f.box(-0.8, 0.8, 16.1, 18.6, w * 0.09, w * 0.09 + 0.1, Mat.planks, rgb(0.02, 0.015, 0.01))
    }
    mutating func keep(_ w: Float, _ d: Float) {
        let s = trad == .arid ? rgb(0.52, 0.42, 0.28) : rgb(0.33, 0.31, 0.27), K = min(w, d) * 0.42, h: Float = 19
        func crenels(_ c: inout CityForge, _ W: Float, _ y: Float, _ cx: Float, _ cz: Float) { c.band(W, W, y - 0.5, y + 0.5, 0.35, Mat.castle, s, cx: cx, cz: cz, thick: 0.4); var x = -W / 2; while x < W / 2 { for (a, b) in [(cx + x, cz + W / 2 + 0.1), (cx + x, cz - W / 2 - 0.35)] { c.box(a, a + 0.8, y + 0.5, y + 1.4, b - 0.05, b + 0.35, Mat.castle, s) }; for (a, b) in [(cx + W / 2 + 0.1, cz + x), (cx - W / 2 - 0.35, cz + x)] { c.box(a - 0.05, a + 0.35, y + 0.5, y + 1.4, b, b + 0.8, Mat.castle, s) }; x += 1.6 } }
        f.walls(K, K, -3, h, [4, 4, 4, 4], Mat.castle, s, r(), bay: 5, floor: 5.4, cz: -2); f.box(-K / 2, K / 2, h - 0.1, h, -K / 2 - 2, K / 2 - 2, Mat.castle, s); crenels(&f, K, h, 0, -2)
        let W = min(w, d) * 0.92; for sx in [Float(-1), 1] { for sz in [Float(-1), 1] { let x = sx * W / 2, z = sz * W / 2; f.cylinder(x, z, -3, 12, 2.7, 2.5, 20, Mat.castle, s, closed: false); f.cylinder(x, z, 11.4, 12.2, 2.5, 3.0, 20, Mat.castle, s); f.cylinder(x, z, 12.2, 17.5, 3.1, 0.05, 20, Mat.slate, Self.slateC * 1.3) } }
        for (x0, x1, z0, z1) in [(-W / 2, -2.4, W / 2 - 0.9, W / 2 + 0.9), (Float(2.4), W / 2, W / 2 - 0.9, W / 2 + 0.9), (-W / 2, W / 2, -W / 2 - 0.9, -W / 2 + 0.9), (-W / 2 - 0.9, -W / 2 + 0.9, -W / 2, W / 2), (W / 2 - 0.9, W / 2 + 0.9, -W / 2, W / 2)] { f.box(x0, x1, -3, 8, z0, z1, Mat.castle, s); let lx = x1 - x0 > z1 - z0; var q = lx ? x0 : z0; while q < (lx ? x1 : z1) - 0.8 { if lx { f.box(q, q + 0.8, 8, 9, z1 - 0.4, z1, Mat.castle, s) } else { f.box(x1 - 0.4, x1, 8, 9, q, q + 0.8, Mat.castle, s) }; q += 1.7 } }
        f.box(-3.2, 3.2, 5.2, 11, W / 2 - 1.8, W / 2 + 1.8, Mat.castle, s, bottom: true); for sx in [Float(-1), 1] { f.box(sx * 2.8 - 0.6, sx * 2.8 + 0.6, -2, 5.2, W / 2 - 1.8, W / 2 + 1.8, Mat.castle, s) }
    }
    mutating func clockTower(_ w: Float) {
        let b = Self.brickReds[0], s = rgb(0.52, 0.47, 0.38), t: Float = 8, h: Float = 46; foundation(w * 0.7, w * 0.7, 1.2, col: s * 0.8); f.walls(w * 0.7, w * 0.7, 0, 11, [0, 0, 0, 0], Mat.sandstone, s, r(), bay: 3, floor: 5.4); f.hip(w * 0.7, w * 0.7, 11, 4, over: 0.3, Mat.slate, Self.slateC, inset: w * 0.2)
        f.walls(t, t, 0, h, [4, 4, 4, 4], Mat.brick, b, r(), bay: 2.6, floor: 5); for sx in [Float(-1), 1] { for sz in [Float(-1), 1] { f.box(sx * t / 2 - 0.55, sx * t / 2 + 0.55, 0, h + 1, sz * t / 2 - 0.55, sz * t / 2 + 0.55, Mat.sandstone, s); f.cylinder(sx * t / 2, sz * t / 2, h + 1, h + 5, 0.7, 0.03, 8, Mat.slate, Self.slateC) } }
        for k in 1..<5 { f.band(t, t, Float(k) * 9, Float(k) * 9 + 0.5, 0.25, Mat.sandstone, s) }; f.band(t, t, h, h + 1, 0.5, Mat.sandstone, s)
        for (p, u) in [(SIMD3<Float>(0, h - 5, t / 2 + 0.1), SIMD3<Float>(1, 0, 0)), (SIMD3<Float>(t / 2 + 0.1, h - 5, 0), SIMD3<Float>(0, 0, 1)), (SIMD3<Float>(0, h - 5, -t / 2 - 0.1), SIMD3<Float>(1, 0, 0)), (SIMD3<Float>(-t / 2 - 0.1, h - 5, 0), SIMD3<Float>(0, 0, 1))] {
            let o = simd_normalize(SIMD3(p.x, 0, p.z)), up = SIMD3<Float>(0, 1, 0); for i in 0..<28 { let a = Float(i) / 28 * 2 * .pi, c = Float(i + 1) / 28 * 2 * .pi; f.tri(p, p + (u * cosf(a) + up * sinf(a)) * 2.7, p + (u * cosf(c) + up * sinf(c)) * 2.7, Mat.emissive, rgb(0.75, 0.70, 0.56), hint: o); let q = p + o * 0.03; f.quad(q + (u * cosf(a) + up * sinf(a)) * 2.7, q + (u * cosf(c) + up * sinf(c)) * 2.7, q + (u * cosf(c) + up * sinf(c)) * 2.95, q + (u * cosf(a) + up * sinf(a)) * 2.95, Mat.paint, rgb(0.03, 0.03, 0.035), hint: o) }
            for (a, l) in [(Float(2.4), Float(1.7)), (0.6, 2.4)] { f.beam(p + o * 0.06, p + o * 0.06 + (u * cosf(a) + up * sinf(a)) * l, 0.14, Mat.paint, rgb(0.02, 0.02, 0.02)) } }
        f.hip(t, t, h + 1, 11, over: 0.2, Mat.slate, Self.slateC); f.cylinder(0, 0, h + 12, h + 15, 0.1, 0.02, 6, Mat.metal, rgb(0.8, 0.6, 0.2))
    }
    mutating func fountain(_ R: Float) {
        let s = rgb(0.50, 0.47, 0.41); f.cylinder(0, 0, -3, 0.62, R, R, 32, Mat.sandstone, s, closed: false); f.cylinder(0, 0, 0.0, 0.62, R - 0.35, R - 0.35, 32, Mat.sandstone, s * 0.6, closed: false)
        for i in 0..<32 { let a = Float(i) / 32 * 2 * .pi, b = Float(i + 1) / 32 * 2 * .pi, p = SIMD3(cosf(a), 0, sinf(a)), q = SIMD3(cosf(b), 0, sinf(b)), y = SIMD3<Float>(0, 0.62, 0); f.quad(p * R + y, q * R + y, q * (R - 0.35) + y, p * (R - 0.35) + y, Mat.sandstone, s, hint: SIMD3(0, 1, 0)); f.tri(p * (R - 0.35) + SIMD3(0, 0.48, 0), q * (R - 0.35) + SIMD3(0, 0.48, 0), SIMD3(0, 0.48, 0), Mat.glass, rgb(0.10, 0.20, 0.22), hint: SIMD3(0, 1, 0)) }
        f.cylinder(0, 0, 0, 1.9, 0.42, 0.26, 16, Mat.marble, s); f.cylinder(0, 0, 1.7, 2.1, 0.3, 1.35, 24, Mat.marble, s, cap: Mat.glass, capCol: rgb(0.12, 0.22, 0.24)); f.cylinder(0, 0, 2.1, 3.0, 0.2, 0.14, 12, Mat.marble, s); f.cylinder(0, 0, 2.9, 3.15, 0.15, 0.62, 18, Mat.marble, s, cap: Mat.glass, capCol: rgb(0.12, 0.22, 0.24)); f.dome(0, 3.4, 0, SIMD3(0.22, 0.32, 0.22), 0, .pi, 12, 8, Mat.marble, s)
    }
    mutating func well() { let s = rgb(0.32, 0.31, 0.28); defer { drape() }; f.cylinder(0, 0, 0, 0.9, 1.0, 0.95, 18, Mat.castle, s, cap: Mat.paint, capCol: rgb(0.01, 0.012, 0.014)); for x in [Float(-0.95), 0.95] { f.box(x - 0.07, x + 0.07, 0, 2.4, -0.07, 0.07, Mat.timber, Self.wood) }; f.beam(SIMD3(-0.95, 1.8, 0), SIMD3(0.95, 1.8, 0), 0.14, Mat.timber, Self.wood); f.gable(2.4, 1.7, 2.35, 0.7, over: 0.1, alongX: true, Mat.weathered, Self.wood, wall: Mat.weathered, wallCol: Self.wood, seed: 0) }

    func mixv(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * t }
}
