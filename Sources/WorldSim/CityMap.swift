import Foundation
import CoreGraphics
import simd

// MARK: - Deterministic, organic city map layout

/// What a city parcel is used for.
enum CityBlockKind: UInt8 {
    case dwellings
    case market
    case civic
    case temple
    case workshop
    case park
    case plaza
    case landmark
}

/// One building parcel of the city. Unlike an old grid map these parcels are
/// placed organically: each has its own position, rotation (`yaw`) and footprint
/// half-sizes, so houses line winding lanes at all angles. `variant` (0…1) drives
/// both the building variation and the parcel's place in the slow era transition:
/// parcels with a low variant modernise first, those with a high variant last.
struct CityBlock {
    var x: Float
    var z: Float
    var yaw: Float          // local +Z points toward the street the parcel faces
    var halfW: Float        // local half-width (across the frontage)
    var halfD: Float        // local half-depth
    var kind: CityBlockKind
    var variant: Float
    var tint: Float
    var richness: Float
    /// Reserved modern transport site: 0 = none, 1 = railway station,
    /// 2 = airport. The station builds as an ordinary parcel until the railway
    /// age; the airport site stays open land until the age of flight.
    var transport: UInt8 = 0
}

enum CityAgentKind: UInt8 {
    case pedestrian
    case car
    case loiterer
}

/// A person or vehicle that moves along one of the city's streets. Positions are
/// a pure function of time, the street geometry and this spec, so the animation
/// needs no stored state and is identical every time the map is opened.
struct CityAgentSpec {
    var kind: CityAgentKind
    var streetIndex: Int
    var dir: Float          // +1 or -1 along the street
    var lane: Float         // 0…1 lateral personality
    var speed: Float        // world units per second along the street
    var phase: Float        // 0…1 starting position along the street
    var sway: Float         // 0…1 personal disorderliness
    var tone: Float         // 0…1 colour variant
    var anchor: Int         // block index (loiterers)
}

/// One winding street or muddy lane, stored as a polyline in map coordinates
/// (x, z). `variant` staggers its paving: the same lane is a mud track in old
/// times, cobbles later and asphalt in the industrial age and after.
struct CityStreet {
    var points: [SIMD2<Float>]
    var width: Float
    var closed: Bool
    var kind: UInt8         // 0 = lane/path, 1 = street, 2 = main road, 3 = ring road, 4 = waterfront road
    var variant: Float
    private(set) var cum: [Float] = []
    private(set) var length: Float = 0

    init(points: [SIMD2<Float>], width: Float, closed: Bool, kind: UInt8, variant: Float) {
        self.points = points
        self.width = width
        self.closed = closed
        self.kind = kind
        self.variant = variant
        let n = points.count
        cum = [Float](repeating: 0, count: n + 1)
        var total: Float = 0
        if n >= 2 {
            let segs = closed ? n : n - 1
            for i in 0..<segs {
                let a = points[i], b = points[(i + 1) % n]
                total += simd_distance(a, b)
                cum[i + 1] = total
            }
        }
        length = total
    }

    /// Surface age of this street at a continuous development level. Like the
    /// buildings, each street changes at its own time around the era boundaries.
    func surfaceLevel(development: Double) -> Int {
        let s = development + 0.25 - 0.75 * Double(variant)
        if s < 4.7 { return 0 }       // packed mud
        if s < 8.7 { return 1 }       // cobbles / stone setts
        return 2                      // asphalt
    }

    /// Position and unit tangent at a fraction (0…1) of the street length.
    func sample(_ frac: Float) -> (pos: SIMD2<Float>, tangent: SIMD2<Float>) {
        let n = points.count
        guard n >= 2, length > 0.0001 else {
            return (points.first ?? SIMD2<Float>(0, 0), SIMD2<Float>(0, 1))
        }
        var f = frac - floorf(frac)
        if f < 0 { f += 1 }
        let target = f * length
        let segs = closed ? n : n - 1
        var seg = segs - 1
        for i in 0..<segs {
            if target <= cum[i + 1] { seg = i; break }
        }
        let a = points[seg], b = points[(seg + 1) % n]
        let segLen = max(cum[seg + 1] - cum[seg], 0.00001)
        let t = min(max((target - cum[seg]) / segLen, 0), 1)
        let pos = a + (b - a) * t
        var tan = (b - a) / segLen
        if simd_length(tan) < 0.0001 { tan = SIMD2<Float>(0, 1) }
        return (pos, tan)
    }

    /// Nearest point on the street centreline to `p` and its distance.
    func closest(to p: SIMD2<Float>) -> (dist: Float, point: SIMD2<Float>) {
        let n = points.count
        guard n >= 2 else { return (999, p) }
        let segs = closed ? n : n - 1
        var best: Float = 999
        var bestQ = points[0]
        for i in 0..<segs {
            let a = points[i], b = points[(i + 1) % n]
            let ab = b - a
            let l2 = simd_length_squared(ab)
            var t: Float = 0
            if l2 > 0.000001 { t = min(max(simd_dot(p - a, ab) / l2, 0), 1) }
            let q = a + ab * t
            let d = simd_distance(p, q)
            if d < best { best = d; bestQ = q }
        }
        return (best, bestQ)
    }

    func distance(to p: SIMD2<Float>) -> Float {
        closest(to: p).dist
    }
}

/// The complete, seed-determined layout of a city: an organic web of winding
/// streets and lanes plus the building parcels along them, the moving people,
/// the waterfront and the reserved modern transport sites. It depends only on
/// the map seed, the size class captured when the map was first generated and
/// the era the core was built in — never on the current era or population — so
/// the layout stays the same on every visit while streets get paved and
/// buildings restyle gradually.
struct CityMapLayout {
    let seed: UInt64
    let sizeClass: Int
    let foundingEra: Int
    let radius: Float
    let blocks: [CityBlock]
    let streets: [CityStreet]
    let pedestrians: [CityAgentSpec]
    let cars: [CityAgentSpec]
    let loiterers: [CityAgentSpec]
    /// Biome of the city's cell (grassland, forest, rainforest, alpine, ice,
    /// desert, savanna, tundra) — sets the countryside around the town.
    let biome: Biome
    /// Water beside the city: 0 = inland, 1 = riverside, 2 = sea coast. The
    /// fishing quarter follows the shore along `waterSide` (0 = +Z/south,
    /// 1 = +X/east, 2 = -Z/north, 3 = -X/west).
    let waterKind: Int
    let waterSide: Int
    /// Distance from the city centre to the shore line, the half-length of the
    /// fishing waterfront along it and the width of a river (0 when inland or
    /// on the sea).
    let shoreDistance: Float
    let shoreHalfSpan: Float
    let riverWidth: Float
    /// Reserved modern transport sites (indices into `blocks`).
    let stationBlock: Int?
    let airportBlocks: [Int]
    /// Bounding box of everything that has to be drawn (streets, parcels,
    /// waterfront, station, airfield).
    let minX: Float
    let maxX: Float
    let minZ: Float
    let maxZ: Float

    /// The architecture era a parcel's buildings show for a given continuous
    /// development level (era + progress). Each parcel has its own threshold from
    /// its `variant`: early adopters restyle in the last quarter of the previous
    /// era (before the era changes), the rest follow over the first three
    /// quarters of the new era — so a change of era never swaps every building at
    /// once. Nothing ever goes back below the era the core was built in.
    static func styleEra(for block: CityBlock, development: Double, foundingEra: Int) -> Int {
        let raw = development + 0.25 - 0.75 * Double(block.variant)
        return min(TechTree.eras.count - 1, max(foundingEra, Int(floor(raw))))
    }

    static func make(seed: UInt64, sizeClass: Int, foundingEra: Int, waterKind: Int = 0, waterSide: Int = 0, biome: Biome = .grassland) -> CityMapLayout {
        var rng = SplitMix64(seed: seed ^ 0x4349_5459_4D41_5031)   // "CITYMAP1"
        let size = min(8, max(2, sizeClass))
        let R: Float = 2.35 + Float(size - 2) * 0.90
        let wk = max(0, min(2, waterKind))
        let ws = ((waterSide % 4) + 4) % 4
        let outward: SIMD2<Float>
        let alongV: SIMD2<Float>
        switch ws {
        case 0: outward = SIMD2(0, 1); alongV = SIMD2(1, 0)
        case 1: outward = SIMD2(1, 0); alongV = SIMD2(0, 1)
        case 2: outward = SIMD2(0, -1); alongV = SIMD2(1, 0)
        default: outward = SIMD2(-1, 0); alongV = SIMD2(0, 1)
        }
        let shoreDist: Float = wk > 0 ? R * 0.74 : 0
        let shoreHalfSpan: Float = wk > 0 ? sqrtf(max(R * R - shoreDist * shoreDist, 0.25)) + 0.4 : 0
        let landLimit: Float = wk > 0 ? shoreDist - 0.10 : 1e9
        let riverW: Float = wk == 1 ? (1.85 + 0.17 * Float(size)) : 0

        // ------------------------------------------------------------------
        // Street network: a central square, irregular ring roads hugging the
        // land, wiggly lanes radiating out from the centre, a waterfront road
        // and a scatter of crooked side alleys. Nothing is on a straight grid.
        // ------------------------------------------------------------------
        var streets: [CityStreet] = []
        let ringCount = max(1, Int((R * 0.86 - 0.62) / 0.95))
        let ringStep = (R * 0.86 - 0.62) / Float(ringCount)
        let ringPhases = (0..<4).map { _ in rng.nextFloat() * 6.2832 }

        func ringPoints(radius rk: Float) -> [SIMD2<Float>] {
            let nPts = 20 + Int(rng.next() % 6)
            var pts: [SIMD2<Float>] = []
            pts.reserveCapacity(nPts)
            for j in 0..<nPts {
                let th = Float(j) / Float(nPts) * 6.2832
                let mult: Float = 1.0 + 0.085 * sinf(3 * th + ringPhases[0]) + 0.055 * sinf(5 * th + ringPhases[1]) + 0.04 * sinf(2 * th + ringPhases[2])
                let jitter = (rng.nextFloat() - 0.5) * 0.07
                var p = SIMD2<Float>(cosf(th), sinf(th)) * (rk * mult + jitter)
                if wk > 0 {
                    let dOut = simd_dot(p, outward)
                    let lim = shoreDist - 0.17
                    if dOut > lim { p -= outward * (dOut - lim) }
                }
                pts.append(p)
            }
            return pts
        }

        // Central square ring around the landmark.
        let r0: Float = 0.64
        streets.append(CityStreet(points: ringPoints(radius: r0), width: 0.145, closed: true, kind: 3, variant: rng.nextFloat()))
        for k in 1...ringCount {
            let rk = 0.62 + ringStep * Float(k)
            streets.append(CityStreet(points: ringPoints(radius: rk), width: 0.135 + 0.015 * rng.nextFloat(), closed: true, kind: 3, variant: rng.nextFloat()))
        }

        // Waterfront road along the shore.
        if wk > 0 {
            let nPts = 14
            var pts: [SIMD2<Float>] = []
            let ph = rng.nextFloat() * 6.28
            for j in 0..<nPts {
                let u = (Float(j) / Float(nPts - 1) - 0.5) * 2 * (shoreHalfSpan + 0.15)
                let d = shoreDist - 0.10 + 0.045 * sinf(u * 1.7 + ph) + (rng.nextFloat() - 0.5) * 0.03
                pts.append(alongV * u + outward * d)
            }
            streets.append(CityStreet(points: pts, width: 0.17, closed: false, kind: 4, variant: rng.nextFloat()))
        }

        // Radial lanes.
        let nRad = 5 + size
        var radialAngles: [Float] = []
        for k in 0..<nRad {
            let base = (Float(k) / Float(nRad)) * 6.2832 + (rng.nextFloat() - 0.5) * (6.2832 / Float(nRad)) * 0.6
            radialAngles.append(base)
            let wobA = 0.10 + 0.11 * rng.nextFloat()
            let wobF = 1.0 + 0.7 * rng.nextFloat()
            let wobP = rng.nextFloat() * 6.2832
            let drift = (rng.nextFloat() - 0.5) * 0.35
            var pts: [SIMD2<Float>] = []
            var r = r0
            while r <= R * 1.04 {
                let t = (r - r0) / max(R - r0, 0.1)
                let ang = base + wobA * sinf(r * wobF + wobP) * (0.35 + 0.65 * t) + drift * t
                var p = SIMD2<Float>(cosf(ang), sinf(ang)) * r
                if wk > 0 {
                    let dOut = simd_dot(p, outward)
                    let lim = shoreDist - 0.10
                    if dOut >= lim {
                        p -= outward * (dOut - lim)
                        pts.append(p)
                        break
                    }
                }
                pts.append(p)
                r += 0.42 + 0.14 * rng.nextFloat()
            }
            if pts.count >= 2 {
                let isMain = (k % 2 == 0)
                streets.append(CityStreet(points: pts, width: isMain ? 0.185 : 0.14, closed: false, kind: isMain ? 2 : 1, variant: rng.nextFloat()))
            }
        }

        // Crooked side alleys and tracks between the lanes.
        let nAlley = max(3, size * 2)
        for _ in 0..<nAlley {
            let ang = rng.nextFloat() * 6.2832
            let r = (0.32 + 0.52 * rng.nextFloat()) * R
            var dirA = rng.nextFloat() * 6.2832
            var pts: [SIMD2<Float>] = []
            var p = SIMD2<Float>(cosf(ang), sinf(ang)) * r
            pts.append(p)
            let steps = 3 + Int(rng.next() % 3)
            for _ in 0..<steps {
                dirA += (rng.nextFloat() - 0.5) * 1.9
                let stepLen = 0.34 + 0.30 * rng.nextFloat()
                let np = p + SIMD2<Float>(cosf(dirA), sinf(dirA)) * stepLen
                let rr = simd_length(np)
                if rr > R * 1.02 || rr < 0.5 { break }
                if wk > 0 && simd_dot(np, outward) > shoreDist - 0.28 { break }
                pts.append(np)
                p = np
            }
            if pts.count >= 2 {
                streets.append(CityStreet(points: pts, width: 0.085 + 0.02 * rng.nextFloat(), closed: false, kind: 0, variant: rng.nextFloat()))
            }
        }

        // ------------------------------------------------------------------
        // Parcels.
        // ------------------------------------------------------------------
        var blocks: [CityBlock] = []
        func boundRadius(_ b: CityBlock) -> Float { max(b.halfW, b.halfD) * 1.15 }

        func clearOfStreets(_ p: SIMD2<Float>, radius: Float, margin: Float) -> Bool {
            for s in streets where s.distance(to: p) < s.width * 0.5 + radius + margin { return false }
            return true
        }
        func clearOfBlocks(_ p: SIMD2<Float>, radius: Float, margin: Float) -> Bool {
            for b in blocks {
                let rb = boundRadius(b)
                if simd_distance(p, SIMD2<Float>(b.x, b.z)) < radius + rb + margin { return false }
            }
            return true
        }
        struct NearestStreet {
            var dist: Float
            var point: SIMD2<Float>
        }
        func nearestStreet(_ p: SIMD2<Float>) -> NearestStreet {
            var best = NearestStreet(dist: 1e9, point: p + SIMD2<Float>(0, 0.2))
            for s in streets {
                let c = s.closest(to: p)
                if c.dist < best.dist { best = NearestStreet(dist: c.dist, point: c.point) }
            }
            return best
        }
        let waterYaw: Float = atan2f(outward.x, outward.y)

        // Landmark at the heart of the old town.
        blocks.append(CityBlock(x: 0, z: 0, yaw: wk > 0 ? waterYaw : (rng.nextFloat() - 0.5) * 0.7,
                                halfW: 0.34, halfD: 0.31, kind: .landmark,
                                variant: 0.14 + 0.10 * rng.nextFloat(), tint: rng.nextFloat(), richness: 0.86))

        // Civic, temple, market and plaza sites in the inner and middle town.
        func placeSpecial(_ kind: CityBlockKind, count: Int, radiusLo: Float, radiusHi: Float, halfLo: Float, halfHi: Float, richLo: Float, richHi: Float, margin: Float, attempts: Int) {
            var placed = 0
            var tries = 0
            while placed < count && tries < attempts {
                tries += 1
                let r = radiusLo + (radiusHi - radiusLo) * rng.nextFloat()
                let th = rng.nextFloat() * 6.2832
                let p = SIMD2<Float>(cosf(th), sinf(th)) * r
                if wk > 0 && simd_dot(p, outward) > landLimit - 0.75 { continue }
                let hw = halfLo + (halfHi - halfLo) * rng.nextFloat()
                let hd = halfLo + (halfHi - halfLo) * rng.nextFloat()
                let rb = max(hw, hd) * 1.15
                guard clearOfStreets(p, radius: rb, margin: margin), clearOfBlocks(p, radius: rb, margin: 0.04 + margin) else { continue }
                let ns = nearestStreet(p)
                let v = ns.point - p
                let yaw = (simd_length(v) > 0.001 ? atan2f(v.x, v.y) : rng.nextFloat() * 6.28) + (rng.nextFloat() - 0.5) * 0.16
                blocks.append(CityBlock(x: p.x, z: p.y, yaw: yaw, halfW: hw, halfD: hd, kind: kind,
                                        variant: rng.nextFloat(), tint: rng.nextFloat(),
                                        richness: richLo + (richHi - richLo) * rng.nextFloat()))
                placed += 1
            }
        }
        let innerLo: Float = 0.95, innerHi: Float = min(R * 0.80, 2.6 + R * 0.35)
        placeSpecial(.civic, count: 1 + (size >= 4 ? 1 : 0), radiusLo: innerLo, radiusHi: innerHi, halfLo: 0.25, halfHi: 0.29, richLo: 0.70, richHi: 0.95, margin: 0.045, attempts: 90)
        placeSpecial(.temple, count: 1 + (size >= 5 ? 1 : 0), radiusLo: innerLo, radiusHi: innerHi, halfLo: 0.24, halfHi: 0.28, richLo: 0.60, richHi: 0.90, margin: 0.04, attempts: 90)
        placeSpecial(.market, count: 1 + (size >= 3 ? 1 : 0) + (size >= 6 ? 1 : 0), radiusLo: 0.85, radiusHi: max(innerLo + 0.4, innerHi), halfLo: 0.25, halfHi: 0.29, richLo: 0.50, richHi: 0.82, margin: 0.035, attempts: 110)
        placeSpecial(.plaza, count: 1 + (size >= 4 ? 1 : 0), radiusLo: 0.85, radiusHi: innerHi, halfLo: 0.24, halfHi: 0.28, richLo: 0.55, richHi: 0.84, margin: 0.035, attempts: 110)
        placeSpecial(.park, count: max(1, size / 2), radiusLo: R * 0.30, radiusHi: R * 0.86, halfLo: 0.26, halfHi: 0.33, richLo: 0.35, richHi: 0.7, margin: 0.045, attempts: 120)

        // Railway station site: on the edge of town, between the radial lanes,
        // on the land side (not toward the water).
        var stationBlock: Int? = nil
        do {
            let nRad = radialAngles.count
            var bestIdx = -1
            var bestScore: Float = -1
            let start = Int(rng.next() % UInt64(nRad))
            for off in 0..<nRad {
                let k = (start + off) % nRad
                let a0 = radialAngles[k]
                let a1 = radialAngles[(k + 1) % nRad]
                var mid = (a0 + a1) * 0.5
                if a1 < a0 { mid = (a0 + a1 + 6.2832) * 0.5 }
                // Use the outer radial direction at this angle.
                let dir = SIMD2<Float>(cosf(mid), sinf(mid))
                let score: Float = wk > 0 ? -simd_dot(dir, outward) : 0
                if score > bestScore {
                    let p = dir * (R * 0.84)
                    let rb: Float = 0.38
                    if clearOfStreets(p, radius: rb, margin: 0.02) && clearOfBlocks(p, radius: rb, margin: 0.03) {
                        bestScore = score
                        bestIdx = k
                    }
                }
                if bestScore >= 0.05 || (wk == 0 && bestIdx >= 0) { break }
            }
            if bestIdx >= 0 {
                let k = bestIdx
                let a0 = radialAngles[k]
                let a1 = radialAngles[(k + 1) % nRad]
                var mid = (a0 + a1) * 0.5
                if a1 < a0 { mid = (a0 + a1 + 6.2832) * 0.5 }
                let dir = SIMD2<Float>(cosf(mid), sinf(mid))
                let p = dir * (R * 0.84)
                let yaw = atan2f(dir.x, dir.y)
                stationBlock = blocks.count
                blocks.append(CityBlock(x: p.x, z: p.y, yaw: yaw, halfW: 0.34, halfD: 0.29, kind: .dwellings,
                                        variant: 0.30 + 0.45 * rng.nextFloat(), tint: rng.nextFloat(), richness: 0.5, transport: 1))
            }
        }

        // Airport site: an open airfield on the outskirts, clear of the built-up
        // area and (where possible) not in the water.
        var airportBlocks: [Int] = []
        if size >= 3 {
            let halfRunway: Float = 1.15 + 0.16 * Float(size)
            let halfWidth: Float = 0.58
            var dirA: SIMD2<Float>
            if wk > 0 {
                let sign: Float = (rng.next() & 1) == 0 ? 1 : -1
                // Perpendicular to the water direction keeps the airfield on land.
                dirA = SIMD2<Float>(-outward.y * sign + outward.x * 0.35, outward.x * sign + outward.y * 0.35)
                let l = simd_length(dirA)
                dirA = l > 0.001 ? dirA / l : SIMD2<Float>(0, 1)
            } else {
                let a = rng.nextFloat() * 6.2832
                dirA = SIMD2<Float>(cosf(a), sinf(a))
            }
            let center = dirA * (R + halfRunway + 0.55)
            let yaw = atan2f(dirA.x, dirA.y)
            airportBlocks = [blocks.count]
            blocks.append(CityBlock(x: center.x, z: center.y, yaw: yaw, halfW: halfWidth, halfD: halfRunway, kind: .dwellings,
                                    variant: 0.25 + 0.45 * rng.nextFloat(), tint: rng.nextFloat(), richness: 0.45, transport: 2))
        }

        // Ordinary houses, huts, small workshops: rejection-sampled along the
        // lanes and rings with free rotation and irregular spacing.
        let targetDwellings = max(12, Int(3.55 * R * R))
        var placedDwell = 0
        var workshops = 0
        let maxWorkshops = 2 + size / 2
        var tries = 0
        let maxTries = targetDwellings * 30
        while placedDwell < targetDwellings && tries < maxTries {
            tries += 1
            let rr = sqrtf(rng.nextFloat()) * R * 1.0
            let th = rng.nextFloat() * 6.2832
            let p = SIMD2<Float>(cosf(th), sinf(th)) * rr
            let outskirt = rr > R * 0.76
            let hw = outskirt ? (0.165 + 0.065 * rng.nextFloat()) : (0.19 + 0.105 * rng.nextFloat())
            let hd = outskirt ? (0.16 + 0.06 * rng.nextFloat()) : (0.18 + 0.10 * rng.nextFloat())
            if wk > 0 && simd_dot(p, outward) > shoreDist - 0.46 - max(hw, hd) { continue }
            let rb = max(hw, hd) * 1.15
            guard clearOfStreets(p, radius: rb, margin: 0.028), clearOfBlocks(p, radius: rb, margin: 0.02) else { continue }
            let ns = nearestStreet(p)
            let v = ns.point - p
            var yaw: Float
            if simd_length(v) > 0.001 {
                yaw = atan2f(v.x, v.y) + (rng.nextFloat() - 0.5) * (outskirt ? 0.65 : 0.28)
            } else {
                yaw = rng.nextFloat() * 6.2832
            }
            // Occasionally turn a house sideways, especially in the outer lanes.
            if rng.nextFloat() < 0.22 { yaw += 0.5 * (rng.nextFloat() < 0.5 ? -1 : 1) }
            let kind: CityBlockKind
            if rr > R * 0.30 && rng.nextFloat() < 0.16 && workshops < maxWorkshops {
                kind = .workshop
                workshops += 1
            } else {
                kind = .dwellings
            }
            let richness = clampf(0.84 - 0.62 * (rr / R) + (rng.nextFloat() - 0.5) * 0.34, 0.04, 1.0)
            blocks.append(CityBlock(x: p.x, z: p.y, yaw: yaw, halfW: hw, halfD: hd, kind: kind,
                                    variant: rng.nextFloat(), tint: rng.nextFloat(), richness: richness))
            placedDwell += 1
        }

        // ------------------------------------------------------------------
        // Moving agents along the streets and around the markets.
        // ------------------------------------------------------------------
        func streetSpec(_ kind: CityAgentKind, speedLo: Float, speedHi: Float, swayLo: Float, swayHi: Float) -> CityAgentSpec {
            var idx = 0
            if kind == .car {
                // Cars keep to proper roads and paved lanes, not narrow paths.
                var tries = 0
                repeat {
                    idx = streets.isEmpty ? 0 : Int(rng.next() % UInt64(streets.count))
                    tries += 1
                } while !streets.isEmpty && streets[idx].kind == 0 && tries < 12
            } else if !streets.isEmpty {
                idx = Int(rng.next() % UInt64(streets.count))
            }
            let dir: Float = (rng.next() & 1) == 0 ? 1 : -1
            return CityAgentSpec(
                kind: kind, streetIndex: idx, dir: dir,
                lane: rng.nextFloat(),
                speed: speedLo + (speedHi - speedLo) * rng.nextFloat(),
                phase: rng.nextFloat(),
                sway: swayLo + (swayHi - swayLo) * rng.nextFloat(),
                tone: rng.nextFloat(),
                anchor: 0
            )
        }

        var pedestrians: [CityAgentSpec] = []
        pedestrians.reserveCapacity(170)
        for _ in 0..<170 { pedestrians.append(streetSpec(.pedestrian, speedLo: 0.075, speedHi: 0.135, swayLo: 0, swayHi: 1)) }
        var cars: [CityAgentSpec] = []
        cars.reserveCapacity(60)
        for _ in 0..<60 { cars.append(streetSpec(.car, speedLo: 0.55, speedHi: 0.95, swayLo: 0, swayHi: 1)) }

        // Loiterers gather around markets, squares and the landmark.
        var hangouts: [Int] = []
        for (i, b) in blocks.enumerated() where b.kind == .market || b.kind == .plaza || b.kind == .landmark { hangouts.append(i) }
        if hangouts.isEmpty { hangouts = [0] }
        var loiterers: [CityAgentSpec] = []
        loiterers.reserveCapacity(30)
        for _ in 0..<30 {
            let anchor = hangouts[Int(rng.next() % UInt64(hangouts.count))]
            let dir: Float = (rng.next() & 1) == 0 ? 1 : -1
            loiterers.append(CityAgentSpec(
                kind: .loiterer, streetIndex: 0, dir: dir,
                lane: rng.nextFloat(), speed: 0.04 + 0.08 * rng.nextFloat(), phase: rng.nextFloat(),
                sway: rng.nextFloat(), tone: rng.nextFloat(), anchor: anchor
            ))
        }

        // ------------------------------------------------------------------
        // Bounds of everything that has to be drawn.
        // ------------------------------------------------------------------
        var minX: Float = -R - 1.4, maxX: Float = R + 1.4
        var minZ: Float = -R - 1.4, maxZ: Float = R + 1.4
        for b in blocks {
            let ext = max(b.halfW, b.halfD) * 1.9 + 0.35
            minX = min(minX, b.x - ext); maxX = max(maxX, b.x + ext)
            minZ = min(minZ, b.z - ext); maxZ = max(maxZ, b.z + ext)
        }
        for s in streets {
            for p in s.points {
                minX = min(minX, p.x - 0.4); maxX = max(maxX, p.x + 0.4)
                minZ = min(minZ, p.y - 0.4); maxZ = max(maxZ, p.y + 0.4)
            }
        }
        // Wider countryside for forests, mountains and the far bank of a river.
        let envMargin: Float = {
            switch biome {
            case .alpine: return 3.0
            case .borealForest, .temperateForest, .rainforest: return 2.1
            case .tundra: return 1.8
            default: return 1.2
            }
        }()
        if wk > 0 {
            // Include the waterfront along the shore; for a river also its far bank.
            let ext = shoreHalfSpan + 2.4
            let reach: Float = wk == 2 ? 3.0 : (0.70 + riverW + 2.5)
            if ws == 0 || ws == 2 {
                minX = min(minX, -ext); maxX = max(maxX, ext)
                if ws == 0 { maxZ = max(maxZ, shoreDist + reach) } else { minZ = min(minZ, -shoreDist - reach) }
            } else {
                minZ = min(minZ, -ext); maxZ = max(maxZ, ext)
                if ws == 1 { maxX = max(maxX, shoreDist + reach) } else { minX = min(minX, -shoreDist - reach) }
            }
        }
        // Countryside margin.
        minX -= envMargin; maxX += envMargin
        minZ -= envMargin; maxZ += envMargin

        return CityMapLayout(seed: seed, sizeClass: size, foundingEra: foundingEra, radius: R,
                             blocks: blocks, streets: streets,
                             pedestrians: pedestrians, cars: cars, loiterers: loiterers, biome: biome,
                             waterKind: wk, waterSide: ws,
                             shoreDistance: shoreDist, shoreHalfSpan: shoreHalfSpan,
                             riverWidth: riverW,
                             stationBlock: stationBlock, airportBlocks: airportBlocks,
                             minX: minX, maxX: maxX, minZ: minZ, maxZ: maxZ)
    }
}
