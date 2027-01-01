import Foundation
import CoreGraphics
import simd

// MARK: - Deterministic, organic city map layout

/// The four seasons used by the city scene (hemisphere- and latitude-aware).
enum CitySeason: Int, CaseIterable {
    case winter = 0
    case spring = 1
    case summer = 2
    case autumn = 3

    /// The season on a day of the year (0 = 1 January) in the hemisphere of `latitude`. The city,
    /// the battlefield and the clock bar all read it from here.
    static func on(dayOfYear: Double, latitude: Double) -> CitySeason {
        let shifted = (dayOfYear + (latitude >= 0 ? 0 : 182.5)).truncatingRemainder(dividingBy: 365)
        let day = shifted < 0 ? shifted + 365 : shifted
        return day < 59 ? .winter : day < 151 ? .spring : day < 243 ? .summer : day < 334 ? .autumn : .winter
    }

    var name: String { ["Winter", "Spring", "Summer", "Autumn"][rawValue] }
}

/// A mountain peak visible beside a city, derived from the terrain cells around
/// the city's own grid cell.
struct CityMountain: Equatable {
    var dirX: Float
    var dirZ: Float
    var elevation: Float
    var radius: Float
    var permanentSnow: Bool
}

/// Settlement size class from its population.
enum SettlementClass: Int, Comparable {
    case village = 0   // fewer than 500 people
    case town = 1      // 500 … 2,999 people
    case city = 2      // 3,000+ people

    static func < (a: SettlementClass, b: SettlementClass) -> Bool { a.rawValue < b.rawValue }

    static func classify(_ population: Double) -> SettlementClass {
        if population < 500 { return .village }
        if population < 3000 { return .town }
        return .city
    }

    var title: String {
        switch self {
        case .village: return "VILLAGE"
        case .town: return "TOWN"
        default: return "CITY"
        }
    }
}

/// One farm plot around a village or town. Fields are generated outside the
/// built-up footprint and their number shrinks progressively as the settlement
/// grows into a town and then a city.
/// A crop that grows at a settlement and how much of its land it takes.
struct CityCrop: Equatable { let name: String; let share: Float }

struct CityFarm {
    var x: Float
    var z: Float
    var yaw: Float
    var halfW: Float
    var halfD: Float
    /// Index into `CityMapLayout.crops` (the crops actually grown on this field).
    var crop: Int
    var variant: Float
    var fence: Bool
}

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

/// A purposeful dwell along a resident's daily loop (market, dock, park...).
struct CityResidentStop {
    /// Distance from the start of the loop where the resident stops.
    var distance: Float
    /// Seconds spent there before walking on.
    var dwell: Float
    /// 0 = idle/stand, 1 = talk/browse, 2 = sit, 3 = pick up/handle goods.
    var activity: Int
}

/// A persistent resident tracked by identity: fixed appearance seed, walking
/// speed, and a purposeful loop home -> destination -> second destination ->
/// home along the street graph. Positions are a pure function of time so the
/// same character stays the same and never appears/disappears randomly.
struct CityResident {
    var tone: Float          // stable appearance seed
    var variant: Float       // stable outfit/variant seed
    var phase: Float         // stable offset within the daily loop
    var speed: Float         // slow natural walking speed (world units/sec)
    var sway: Float          // personal gait variation
    var path: [SIMD2<Float>]
    var cum: [Float]
    var length: Float
    var stops: [CityResidentStop]
    var dwellTotal: Float
    var homeBlock: Int
    var destinationBlocks: [Int]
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
    /// What people here believe, and since when each faith has had a place of worship.
    var worship: [CityWorship] = []
    /// A saint who is preaching in the streets.
    var preacher: CityPreacher? = nil
    /// Someone of the city whom God sent to preach.
    var herald: CityPreacher? = nil
    /// People who came from other cities at God's word, and the keys of those who went away.
    var guests: [CityGuest] = []
    /// Graveyard, halls, arenas, theatres and the like.
    var venues: [CityVenueSite] = []
    let seed: UInt64
    let sizeClass: Int
    let foundingEra: Int
    let radius: Float
    /// Irregular outer boundary of the settled town (closed polygon around the origin).
    let footprint: [SIMD2<Float>]
    /// Terrain mountains lying beside the city's grid cell (shown in the 3D scene).
    let mountains: [CityMountain]
    /// World-terrain elevation (0…1) and local ruggedness (0…1): drive how hilly
    /// the 3D city terrain is. Even flat grassland gets gentle ups and downs.
    let terrainElevation: Float
    let terrainRuggedness: Float
    /// Village / town / city classification from the current population.
    let settlementClass: SettlementClass
    /// Population used to size the settlement's houses, farms and harbour.
    let population: Double
    /// Number of ordinary dwelling/workshop parcels requested from the current population.
    let dwellingTarget: Int
    /// Number of farm plots requested for this population (villages many, towns
    /// fewer, cities almost none / none).
    let farmTarget: Int
    /// Farm plots surrounding the settlement.
    let farms: [CityFarm]
    /// Specific crops grown in this city's fields, consistent on every visit.
    let crops: [String]
    let blocks: [CityBlock]
    let streets: [CityStreet]
    let pedestrians: [CityAgentSpec]
    let cars: [CityAgentSpec]
    let loiterers: [CityAgentSpec]
    /// Persistent purposeful residents (home -> destinations -> home routes).
    let residents: [CityResident]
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
    /// Whether the owning nation has discovered farming, and what this spot grows with it.
    var farming = false
    var cropMix: [CityCrop] = []
    /// Whether the owning nation has markets; until then their sites stay open grass.
    var markets = false
    /// How far out homes are needed for the people of today.
    var homeReach: Float = 0
    /// The natural water's edge (nil inland).
    var shore: CityShore?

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

    /// Nominal radius of a city map size class (before the organic shape warp).
    static func nominalRadius(forSizeClass sizeClass: Int) -> Float {
        let size = min(8, max(2, sizeClass))
        return 2.35 + Float(size - 2) * 0.90
    }

    /// How far from the centre homes for everyone reach (in steps, so the edge of town does not creep). A village gives every ten
    /// people a hut with a yard; towns and cities build ever closer and higher. Small modern places spread out in gardens.
    static func homeReach(forPopulation pop: Double, modern: Bool) -> Float {
        let p = max(20, pop), old = p < 3000 ? 26 * p : 78_000 * pow(p / 3000, 0.6), area = modern ? max(old, min(p, 3000) * 60) : old
        return min(12.5, ceilf((Float(sqrt(area / .pi)) * cityMetre + 0.35) * 4) / 4)
    }

    /// Number of ordinary dwelling/workshop parcels for a city's current
    /// population. A village (under 500 people) has only a handful of small
    /// houses; a town (500–2,999) has more; a city (3,000+) many more. The count
    /// grows logarithmically in the larger classes so huge cities stay fast to
    /// draw, and is capped by the room available in the street network.
    static func dwellingTarget(forPopulation pop: Double, radius: Float) -> Int {
        let p = max(20.0, pop)
        let raw: Double
        if p < 500 {
            // Very few: about 2–4 house parcels (each parcel holds a few small
            // houses), rising gently with population.
            raw = 1.5 + 2.8 * pow(p / 500.0, 0.8)
        } else if p < 3000 {
            raw = 6.0 + 18.0 * log10(p / 500.0) / log10(6.0)
        } else {
            raw = 25.0 + 38.0 * log10(p / 3000.0)
        }
        let cap = max(8, Int((3.55 * Double(radius * radius) * 1.16).rounded()))
        return max(2, min(cap, Int(raw.rounded())))
    }

    /// Progressive number of farm plots around a settlement. Villages (under
    /// 500) are surrounded by many small fields; towns (500–2,999) lose farms
    /// progressively as houses and streets replace them; cities (3,000+) keep
    /// almost none, fading to zero by ~3,400 people.
    static func farmTarget(forPopulation pop: Double, radius: Float) -> Int {
        let p = max(0.0, pop)
        let fade = clampf(Float((3400.0 - p) / 3300.0), 0.0, 1.0)
        guard fade > 0.001 else { return 0 }
        let maxFarms = max(8, min(24, Int((2.2 * radius * radius).rounded())))
        return max(0, Int((Float(maxFarms) * fade).rounded()))
    }

    /// True when a point lies inside or close to any farm plot (used to keep
    /// forests, rocks and countryside patches out of cultivated fields).
    func nearFarm(_ x: Float, _ z: Float, margin: Float = 0.30) -> Bool {
        for f in farms {
            let dx = x - f.x, dz = z - f.z
            let c = cosf(f.yaw), s = sinf(f.yaw)
            let lx = dx * c - dz * s
            let lz = dx * s + dz * c
            if abs(lx) < f.halfW + margin && abs(lz) < f.halfD + margin { return true }
        }
        return false
    }

    /// Point-in-polygon test against the town footprint (scaled by `scale`),
    /// used by the 3D scene to keep forests and rocks outside the built-up area.
    func footprintContains(_ x: Float, _ z: Float, scale: Float = 1.0) -> Bool {
        guard footprint.count >= 3 else {
            return simd_length(SIMD2<Float>(x, z)) <= radius * scale
        }
        let p = SIMD2<Float>(x / max(scale, 0.001), z / max(scale, 0.001))
        var inside = false
        var j = footprint.count - 1
        for i in 0..<footprint.count {
            let a = footprint[i], b = footprint[j]
            if (a.y > p.y) != (b.y > p.y) {
                let t = (p.y - a.y) / (b.y - a.y)
                if p.x < a.x + (b.x - a.x) * t { inside.toggle() }
            }
            j = i
        }
        return inside
    }

    /// Fraction of the nominal footprint radius actually occupied by built
    /// parcels and kept streets. Small villages only build on a compact part of
    /// their map, so the settled ground patch and tree line follow the houses
    /// rather than the full seeded map size.
    var builtExtentFraction: Float {
        var r: Float = 0.36
        for b in blocks where b.transport != 2 {
            let d = sqrtf(b.x * b.x + b.z * b.z) + max(b.halfW, b.halfD) * 1.10 + 0.10
            r = max(r, d)
        }
        for st in streets {
            for p in st.points {
                r = max(r, sqrtf(p.x * p.x + p.y * p.y) + st.width * 0.5 + 0.08)
            }
        }
        return min(1.0, max(0.22, r / max(radius, 0.01) * 1.02))
    }

    static func make(seed: UInt64, sizeClass: Int, foundingEra: Int, waterKind: Int = 0, waterSide: Int = 0, biome: Biome = .grassland, population: Double = 800, mountains: [CityMountain] = [], terrainElevation: Float = 0.35, terrainRuggedness: Float = 0.18, farming: Bool = false, crops cropMix: [CityCrop] = [], markets: Bool = false, course: [Float] = [], modern: Bool = false) -> CityMapLayout {
        var rng = SplitMix64(seed: seed ^ 0x4349_5459_4D41_5031)   // "CITYMAP1"
        let size = min(8, max(2, sizeClass))
        let R: Float = Self.nominalRadius(forSizeClass: size)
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
        // The real shore of this spot. Streets keep back from it and the waterfront lane bends with it.
        let shore: CityShore? = wk > 0 ? CityShore(kind: wk, side: ws, base: shoreDist, radius: R, halfSpan: shoreHalfSpan, width: riverW, seed: seed, course: course) : nil
        func laneShift(_ u: Float) -> Float { guard let s = shore else { return 0 }; let o = (s.near(u - 0.5) + s.near(u) + s.near(u + 0.5)) / 3 - shoreDist - 0.52; return 0.09 * tanhf(o * 4) }
        let homes = Self.homeReach(forPopulation: population, modern: modern), outer = max(R, homes)      // the core keeps its plan for ever; growth is added round it
        let settlement = SettlementClass.classify(population)
        let isVillageSettlement = settlement == .village
        let isCitySettlement = settlement == .city

        // ------------------------------------------------------------------
        // Organic town footprint. Every coordinate generated on a nominal
        // circular plan is warped by a random low-frequency shape: an
        // elongated, lopsided, lobed outline with odd harmonics and no mirror
        // symmetry. The result is never the same round city twice: one map is
        // stretched along a ridge, another bulges on one side, another is a
        // twin-lobed blob or a wide wedge.
        // ------------------------------------------------------------------
        let shapeA1 = 0.04 + 0.10 * rng.nextFloat()
        let shapePh1 = rng.nextFloat() * 6.2832
        let shapeA2 = 0.05 + 0.12 * rng.nextFloat()
        let shapePh2 = rng.nextFloat() * 6.2832
        let shapeA3 = 0.03 + 0.065 * rng.nextFloat()
        let shapePh3 = rng.nextFloat() * 6.2832
        let shapeA4 = 0.012 + 0.028 * rng.nextFloat()
        let shapePh4 = rng.nextFloat() * 6.2832
        let shapeStretch = 1.06 + 0.24 * rng.nextFloat()
        let shapeSquash = 0.84 + 0.14 * rng.nextFloat()
        let shapeAxis = rng.nextFloat() * 3.14159
        let lobeAngle = rng.nextFloat() * 6.2832
        let lobeAmp = 0.07 + 0.14 * rng.nextFloat()
        let lobeWidth = 0.34 + 0.26 * rng.nextFloat()
        func warpRaw(_ p: SIMD2<Float>) -> SIMD2<Float> {
            let r = simd_length(p)
            if r < 0.0001 { return p }
            let th = atan2f(p.y, p.x)
            var m: Float = 1.0
            m += shapeA1 * cosf(th - shapePh1)
            m += shapeA2 * sinf(2 * th + shapePh2)
            m += shapeA3 * sinf(3 * th + shapePh3)
            m += shapeA4 * cosf(5 * th + shapePh4)
            let dth = atan2f(sinf(th - lobeAngle), cosf(th - lobeAngle))
            m += lobeAmp * expf(-(dth * dth) / (2 * lobeWidth * lobeWidth))
            let q = p * m
            let ca = cosf(shapeAxis), sa = sinf(shapeAxis)
            let along = q.x * ca + q.y * sa
            let across = -q.x * sa + q.y * ca
            return SIMD2<Float>(ca * along * shapeStretch - sa * across * shapeSquash,
                                sa * along * shapeStretch + ca * across * shapeSquash)
        }
        // Normalise by RMS radius so the warped town keeps the same average
        // area (and therefore the same room for houses) as a round plan of
        // radius R, while its outline becomes elongated / lobed / lopsided.
        var sumR2: Float = 0
        for k in 0..<64 {
            let a = Float(k) / 64.0 * 6.2832
            let w = warpRaw(SIMD2<Float>(cosf(a), sinf(a)))
            let r2 = simd_length_squared(w)
            sumR2 += r2
        }
        let rms = sqrtf(max(sumR2 / 64.0, 0.0001))
        let shapeNorm: Float = 1.0 / rms
        func warp(_ p: SIMD2<Float>) -> SIMD2<Float> { warpRaw(p) * shapeNorm }
        var footprint: [SIMD2<Float>] = []
        footprint.reserveCapacity(72)
        var layoutRadius: Float = R
        for k in 0..<72 {
            let a = Float(k) / 72.0 * 6.2832
            let wp = warp(SIMD2<Float>(cosf(a), sinf(a)) * outer)
            footprint.append(wp)
            layoutRadius = max(layoutRadius, simd_length(wp))
        }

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
                var p = warp(SIMD2<Float>(cosf(th), sinf(th)) * (rk * mult + jitter))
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
                let d = shoreDist - 0.10 + laneShift(u) + 0.045 * sinf(u * 1.7 + ph) + (rng.nextFloat() - 0.5) * 0.03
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
                var p = warp(SIMD2<Float>(cosf(ang), sinf(ang)) * r)
                if wk > 0 {
                    let dOut = simd_dot(p, outward)
                    let lim = shoreDist - 0.10 + laneShift(simd_dot(p, alongV))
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
            var cp = SIMD2<Float>(cosf(ang), sinf(ang)) * r
            pts.append(warp(cp))
            let steps = 3 + Int(rng.next() % 3)
            for _ in 0..<steps {
                dirA += (rng.nextFloat() - 0.5) * 1.9
                let stepLen = 0.34 + 0.30 * rng.nextFloat()
                let ncp = cp + SIMD2<Float>(cosf(dirA), sinf(dirA)) * stepLen
                let rr = simd_length(ncp)
                if rr > R * 1.02 || rr < 0.5 { break }
                let np = warp(ncp)
                if wk > 0 && simd_dot(np, outward) > shoreDist - 0.28 { break }
                pts.append(np)
                cp = ncp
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

        // Heart of the settlement: villages have only a small green/square, towns
        // and cities a landmark (shrine, palace or civic centre).
        let centerKind: CityBlockKind = isVillageSettlement ? .plaza : .landmark
        let centerHW: Float = isVillageSettlement ? 0.24 : (settlement == .town ? 0.29 : 0.34)
        let centerHD: Float = isVillageSettlement ? 0.22 : (settlement == .town ? 0.27 : 0.31)
        blocks.append(CityBlock(x: 0, z: 0, yaw: wk > 0 ? waterYaw : (rng.nextFloat() - 0.5) * 0.7,
                                halfW: centerHW, halfD: centerHD, kind: centerKind,
                                variant: 0.14 + 0.10 * rng.nextFloat(), tint: isVillageSettlement ? 0.42 : rng.nextFloat(),
                                richness: isVillageSettlement ? 0.42 : 0.86))

        // Civic, temple, market and plaza sites in the inner and middle town.
        func placeSpecial(_ kind: CityBlockKind, count: Int, radiusLo: Float, radiusHi: Float, halfLo: Float, halfHi: Float, richLo: Float, richHi: Float, margin: Float, attempts: Int) {
            var placed = 0
            var tries = 0
            while placed < count && tries < attempts {
                tries += 1
                let r = radiusLo + (radiusHi - radiusLo) * rng.nextFloat()
                let th = rng.nextFloat() * 6.2832
                let p = warp(SIMD2<Float>(cosf(th), sinf(th)) * r)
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
        let civicCount: Int = isVillageSettlement ? 0 : (settlement == .town ? 1 : 1 + (size >= 4 ? 1 : 0))
        let templeCount: Int = isVillageSettlement ? 0 : (settlement == .town ? 1 : 1 + (size >= 5 ? 1 : 0))
        let marketCount: Int = isVillageSettlement ? 1 : (settlement == .town ? 1 + (size >= 4 ? 1 : 0) : 1 + (size >= 3 ? 1 : 0) + (size >= 6 ? 1 : 0))
        let plazaCount: Int = isVillageSettlement ? 0 : (settlement == .town ? 1 : 1 + (size >= 4 ? 1 : 0))
        let parkCount: Int = isVillageSettlement ? 0 : (settlement == .town ? 1 : max(1, size / 2))
        if civicCount > 0 {
            placeSpecial(.civic, count: civicCount, radiusLo: innerLo, radiusHi: innerHi, halfLo: 0.25, halfHi: 0.29, richLo: 0.70, richHi: 0.95, margin: 0.045, attempts: 90)
        }
        if templeCount > 0 {
            placeSpecial(.temple, count: templeCount, radiusLo: innerLo, radiusHi: innerHi, halfLo: 0.24, halfHi: 0.28, richLo: 0.60, richHi: 0.90, margin: 0.04, attempts: 90)
        }
        let marketRadiusLo: Float = isVillageSettlement ? 0.72 : 0.85
        let marketRadiusHi: Float = isVillageSettlement ? min(R * 0.50, 1.65) : max(innerLo + 0.4, innerHi)
        placeSpecial(.market, count: marketCount, radiusLo: marketRadiusLo, radiusHi: marketRadiusHi, halfLo: isVillageSettlement ? 0.20 : 0.25, halfHi: isVillageSettlement ? 0.23 : 0.29, richLo: 0.50, richHi: 0.82, margin: 0.035, attempts: 110)
        if plazaCount > 0 {
            placeSpecial(.plaza, count: plazaCount, radiusLo: 0.85, radiusHi: innerHi, halfLo: 0.24, halfHi: 0.28, richLo: 0.55, richHi: 0.84, margin: 0.035, attempts: 110)
        }
        if parkCount > 0 {
            placeSpecial(.park, count: parkCount, radiusLo: R * 0.30, radiusHi: R * 0.86, halfLo: 0.26, halfHi: 0.33, richLo: 0.35, richHi: 0.7, margin: 0.045, attempts: 120)
        }

        // Railway station site: on the edge of town, between the radial lanes,
        // on the land side (not toward the water).
        var stationBlock: Int? = nil
        if !isVillageSettlement {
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
                    let p = warp(dir * (R * 0.84))
                    let rb: Float = 0.38
                    if clearOfStreets(p, radius: rb, margin: 0.02) && clearOfBlocks(p, radius: rb, margin: 0.03) {
                        bestScore = score
                        bestIdx = k
                    }
                }
                if bestScore >= 0.05 || (wk == 0 && bestIdx >= 0) { break }
            }
            // Beside water the station and its line keep to the landward side, so the shore stays free for the harbour.
            var inland: SIMD2<Float>?
            if wk > 0 {
                search: for reach in [Float(0.84), 0.92, 1.0, 1.08, 1.16, 1.24] { for k in 0..<13 {
                    let t = Float((k + 1) / 2) * 0.09 * (k % 2 == 0 ? 1 : -1), dir = -outward * cosf(t) + alongV * sinf(t), p = warp(dir * (R * reach))
                    if clearOfStreets(p, radius: 0.38, margin: 0.02) && clearOfBlocks(p, radius: 0.38, margin: 0.03) { inland = p; break search }
                } }
            }
            if let p = inland {
                stationBlock = blocks.count
                blocks.append(CityBlock(x: p.x, z: p.y, yaw: atan2f(p.x, p.y), halfW: 0.34, halfD: 0.29, kind: .dwellings,
                                        variant: 0.30 + 0.45 * rng.nextFloat(), tint: rng.nextFloat(), richness: 0.5, transport: 1))
            } else if bestIdx >= 0 {
                let k = bestIdx
                let a0 = radialAngles[k]
                let a1 = radialAngles[(k + 1) % nRad]
                var mid = (a0 + a1) * 0.5
                if a1 < a0 { mid = (a0 + a1 + 6.2832) * 0.5 }
                let dir = SIMD2<Float>(cosf(mid), sinf(mid))
                let p = warp(dir * (R * 0.84))
                let yaw = atan2f(p.x, p.y)
                stationBlock = blocks.count
                blocks.append(CityBlock(x: p.x, z: p.y, yaw: yaw, halfW: 0.34, halfD: 0.29, kind: .dwellings,
                                        variant: 0.30 + 0.45 * rng.nextFloat(), tint: rng.nextFloat(), richness: 0.5, transport: 1))
            }
        }
        }

        // Airport site: an open airfield on the outskirts, clear of the built-up
        // area and (where possible) not in the water. Only cities have an airfield.
        var airportBlocks: [Int] = []
        if size >= 3 && isCitySettlement {
            // True to size: a strip of over half a kilometre, its taxiway, and stands for airliners up to eighty metres across.
            let halfRunway: Float = 5.6 + 0.25 * Float(size)
            let halfWidth: Float = 3.625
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
            var center = dirA * (layoutRadius + halfWidth + 0.7)
            // The whole runway stays on dry land and clear of the railway: the nearest bearing that allows it.
            let rail: (at: SIMD2<Float>, dir: SIMD2<Float>)? = stationBlock.map { let b = blocks[$0], z = b.halfD + 0.20; return (SIMD2(b.x + z * sinf(b.yaw), b.z + z * cosf(b.yaw)), SIMD2(cosf(b.yaw), -sinf(b.yaw))) }
            func open(_ d: SIMD2<Float>, _ c: SIMD2<Float>) -> Bool {
                let along = SIMD2(d.y, -d.x)
                if let s = shore, (0...4).contains(where: { s.distance(c + along * (Float($0) / 2 - 1) * halfRunway) > -halfWidth - 0.3 || simd_dot(c + along * (Float($0) / 2 - 1) * halfRunway, outward) > shoreDist - 0.3 }) { return false }      // and on the town's side of a river
                if let r = rail { var q = -layoutRadius - 6.2; while q <= layoutRadius + 6.2 { let p = r.at + r.dir * q - c; if abs(simd_dot(p, d)) < halfWidth + 0.45, abs(simd_dot(p, along)) < halfRunway + 0.45 { return false }; q += 0.25 } }
                return true
            }
            search: for extra in [Float(0), 0.7, 1.5, 3] { for k in 0..<53 {
                let a = Float((k + 1) / 2) * 0.12 * (k % 2 == 0 ? 1 : -1), d = SIMD2(dirA.x * cosf(a) - dirA.y * sinf(a), dirA.x * sinf(a) + dirA.y * cosf(a)), c = d * (layoutRadius + halfWidth + 0.7 + extra)
                if open(d, c) { dirA = d; center = c; break search }
            } }
            let yaw = atan2f(dirA.y, -dirA.x)      // alongside the town, the terminal towards it
            airportBlocks = [blocks.count]
            blocks.append(CityBlock(x: center.x, z: center.y, yaw: yaw, halfW: halfWidth, halfD: halfRunway, kind: .dwellings,
                                    variant: 0.25 + 0.45 * rng.nextFloat(), tint: rng.nextFloat(), richness: 0.45, transport: 2))
        }

        // ------------------------------------------------------------------
        // Farms around the settlement. The number of fields follows population
        // progressively: many around a village, fewer around a town, almost none
        // around a city. Fields are placed outside the built-up footprint and
        // each grows a crop of this spot. There are none before farming is discovered.
        // ------------------------------------------------------------------
        let farmTarget = Self.farmTarget(forPopulation: population, radius: R)
        let crops = farming ? cropMix.map(\.name) : []
        var sown = [Int](repeating: 0, count: crops.count)
        var farms: [CityFarm] = []
        if farmTarget > 0, crops.count > 0 {
            func pointInFoot(_ p: SIMD2<Float>) -> Bool {
                guard footprint.count >= 3 else { return simd_length(p) <= layoutRadius }
                var inside = false
                var j = footprint.count - 1
                for i in 0..<footprint.count {
                    let a = footprint[i], b = footprint[j]
                    if (a.y > p.y) != (b.y > p.y) {
                        let t = (p.y - a.y) / (b.y - a.y)
                        if p.x < a.x + (b.x - a.x) * t { inside.toggle() }
                    }
                    j = i
                }
                return inside
            }
            func farmOverlapsFoot(_ p: SIMD2<Float>, yaw: Float, hw: Float, hd: Float) -> Bool {
                let c = cosf(yaw), s = sinf(yaw)
                for u in -1...1 {
                    for v in -1...1 {
                        let lx = Float(u) * (hw + 0.10)
                        let lz = Float(v) * (hd + 0.10)
                        let q = p + SIMD2<Float>(lx * c + lz * s, -lx * s + lz * c)
                        if pointInFoot(q) { return true }
                    }
                }
                return false
            }
            let airfield = airportBlocks.first.flatMap { $0 < blocks.count ? blocks[$0] : nil }
            func onAirfield(_ p: SIMD2<Float>, _ r: Float) -> Bool {
                guard let a = airfield else { return false }
                let d = p - SIMD2(a.x, a.z), c = cosf(a.yaw), s = sinf(a.yaw)
                return abs(d.x * c - d.y * s) < a.halfW + r + 0.35 && abs(d.x * s + d.y * c) < a.halfD + r + 0.35
            }
            var farmRng = SplitMix64(seed: seed ^ 0x4641_524D_5331_3031)   // "FARMS101"
            func frnd() -> Float { farmRng.nextFloat() }
            var tries = 0
            let maxTries = farmTarget * 50
            while farms.count < farmTarget && tries < maxTries {
                tries += 1
                let ang = frnd() * 6.2832
                let rr = outer * (1.10 + 0.43 * frnd())
                let p = warp(SIMD2<Float>(cosf(ang), sinf(ang)) * rr)
                let hw = 0.33 + 0.32 * frnd()
                let hd = 0.25 + 0.24 * frnd()
                let rad = sqrtf(hw * hw + hd * hd)
                let yaw = ang + 1.5708 + (frnd() - 0.5) * 0.55
                if farmOverlapsFoot(p, yaw: yaw, hw: hw, hd: hd) { continue }
                if wk > 0 && (simd_dot(p, outward) > shoreDist - 0.28 || shore!.distance(p) > -0.75) { continue }
                if onAirfield(p, rad) { continue }
                if farms.contains(where: { simd_distance(p, SIMD2<Float>($0.x, $0.z)) < rad + max($0.halfW, $0.halfD) + 0.18 }) { continue }
                // Each new field goes to the crop furthest behind its share of the land.
                let crop = crops.indices.max { cropMix[$0].share / Float(sown[$0] * 2 + 1) < cropMix[$1].share / Float(sown[$1] * 2 + 1) }!
                sown[crop] += 1
                farms.append(CityFarm(x: p.x, z: p.y, yaw: yaw, halfW: hw, halfD: hd,
                                      crop: crop, variant: frnd(), fence: frnd() > 0.32))
            }
        }

        // Ordinary houses, huts, small workshops: rejection-sampled along the
        // lanes and rings with free rotation and irregular spacing. Their count
        // follows the current population: a separate RNG stream means growing
        // the population appends new houses without moving the existing ones.
        let targetDwellings = Self.dwellingTarget(forPopulation: population, radius: R)
        var dwellRng = SplitMix64(seed: seed ^ 0x4457_454C_4C31_4E47)   // "DWELL1NG"
        func drnd() -> Float { dwellRng.nextFloat() }
        var placedDwell = 0
        var workshops = 0
        let maxWorkshops = 2 + size / 2
        var tries = 0
        let maxTries = targetDwellings * 48
        // Villages cluster their few houses around the green/market near the
        // centre instead of scattering them over the whole seeded map; towns and
        // cities use the full plan. The mapping depends only on the settlement
        // class, so within a village existing houses stay put as it grows.
        let houseRadiusScale: Float = isVillageSettlement ? 0.55 : 1.0
        while placedDwell < targetDwellings && tries < maxTries {
            tries += 1
            let rr = sqrtf(drnd()) * R * houseRadiusScale
            let th = drnd() * 6.2832
            let p = warp(SIMD2<Float>(cosf(th), sinf(th)) * rr)
            let outskirt = rr > R * 0.76
            let hw = outskirt ? (0.130 + 0.052 * drnd()) : (0.150 + 0.082 * drnd())
            let hd = outskirt ? (0.125 + 0.048 * drnd()) : (0.145 + 0.078 * drnd())
            if wk > 0 && simd_dot(p, outward) > shoreDist - 0.46 - max(hw, hd) { continue }
            let rb = max(hw, hd) * 1.12
            guard clearOfStreets(p, radius: rb, margin: 0.020), clearOfBlocks(p, radius: rb, margin: 0.014) else { continue }
            let ns = nearestStreet(p)
            let v = ns.point - p
            var yaw: Float
            if simd_length(v) > 0.001 {
                yaw = atan2f(v.x, v.y) + (drnd() - 0.5) * (outskirt ? 0.65 : 0.28)
            } else {
                yaw = drnd() * 6.2832
            }
            // Occasionally turn a house sideways, especially in the outer lanes.
            if drnd() < 0.22 { yaw += 0.5 * (drnd() < 0.5 ? -1 : 1) }
            let kind: CityBlockKind
            if rr > R * 0.30 && drnd() < 0.16 && workshops < maxWorkshops {
                kind = .workshop
                workshops += 1
            } else {
                kind = .dwellings
            }
            let richness = clampf(0.84 - 0.62 * (rr / R) + (drnd() - 0.5) * 0.34, 0.04, 1.0)
            blocks.append(CityBlock(x: p.x, z: p.y, yaw: yaw, halfW: hw, halfD: hd, kind: kind,
                                    variant: drnd(), tint: drnd(), richness: richness))
            placedDwell += 1
        }

        // Suburbs: more rings and lanes round the old plan once the people no longer fit inside it.
        if outer > R {
            var sub = SplitMix64(seed: seed ^ 0x5355_4255_5242_5331)
            func dry(_ p: SIMD2<Float>) -> Bool { if let k = stationBlock, simd_distance(p, SIMD2(blocks[k].x, blocks[k].z)) < 0.55 { return false }; guard let s = shore else { return true }; return s.distance(p) < -0.32 && simd_dot(p, outward) < shoreDist - 0.28 }
            func lay(_ pts: [SIMD2<Float>], width: Float, closed: Bool, kind: UInt8) {
                if closed, pts.allSatisfy(dry) { streets.append(CityStreet(points: pts, width: width, closed: true, kind: kind, variant: sub.nextFloat())); return }
                var run: [SIMD2<Float>] = []; for p in (closed ? pts + [pts[0]] : pts) + [SIMD2(.infinity, 0)] { if p.x.isFinite, dry(p) { run.append(p) } else { if run.count > 1 { streets.append(CityStreet(points: run, width: width, closed: false, kind: kind, variant: sub.nextFloat())) }; run = [] } }
            }
            let last = max(0.62 + ringStep * Float(ringCount), R - 0.6), n = max(1, Int(((outer * 0.98 - last) / 0.95).rounded())), step = (outer * 0.98 - last) / Float(n)
            for k in 1...n { let rk = last + step * Float(k), m = 24 + Int(rk * 5), ph = sub.nextFloat() * 6.28
                lay((0..<m).map { j in let th = Float(j) / Float(m) * 6.2832; return warp(SIMD2(cosf(th), sinf(th)) * (rk + 0.10 * sinf(3 * th + ph) + 0.07 * sinf(5 * th + ph * 2) + (sub.nextFloat() - 0.5) * 0.06)) }, width: 0.135 + 0.02 * sub.nextFloat(), closed: true, kind: 3) }
            // The old lanes run on outwards, with new ones between them as the gaps widen.
            var lanes = radialAngles.map { ($0, R * 1.04 as Float) }, r = R * 1.04; while r < outer { r *= 1.55; let sorted = lanes.map(\.0).sorted(); for i in sorted.indices { let a = sorted[i], b = i + 1 < sorted.count ? sorted[i + 1] : sorted[0] + 6.2832; if (b - a) * r > 2.4 { lanes.append(((a + b) / 2, r / 1.55 * 0.97)) } } }
            for (i, l) in lanes.enumerated() where l.1 < outer { let ph = sub.nextFloat() * 6.28; var pts: [SIMD2<Float>] = [], q = l.1; while q < outer * 1.02 { let a = l.0 + 0.10 / q * sinf(q * 1.3 + ph) * min(1, q - l.1); pts.append(warp(SIMD2(cosf(a), sinf(a)) * q)); q += 0.45 }; if pts.count > 1 { let main = i < nRad && i % 2 == 0; lay(pts, width: main ? 0.185 : 0.14, closed: false, kind: main ? 2 : 1) } }
        }

        // ------------------------------------------------------------------
        // Only keep streets/paths where there are actually buildings. The full
        // seeded skeleton was used to place parcels (so house positions stay
        // stable as the population changes), but any stretch of road/lane far
        // from every house, market, plaza or other built parcel is dropped:
        // a tiny village must not show a pre-made road web where no houses are.
        // ------------------------------------------------------------------
        var builtCenters: [(p: SIMD2<Float>, r: Float)] = []
        builtCenters.reserveCapacity(blocks.count)
        for b in blocks where b.transport != 2 && (markets || b.kind != .market || !isVillageSettlement) {
            let keepR = max(b.halfW, b.halfD) * 1.35 + 0.46
            builtCenters.append((SIMD2<Float>(b.x, b.z), keepR))
        }
        builtCenters.append((.zero, homes))      // homes for everyone line the lanes this far out
        func nearBuilt(_ p: SIMD2<Float>) -> Bool {
            for c in builtCenters {
                if simd_distance(p, c.p) < c.r { return true }
            }
            return false
        }
        var prunedStreets: [CityStreet] = []
        prunedStreets.reserveCapacity(streets.count)
        for st in streets {
            let n = st.points.count
            guard n >= 2 else { continue }
            var keep = [Bool](repeating: false, count: n)
            var allNear = true
            for i in 0..<n {
                let k = nearBuilt(st.points[i])
                keep[i] = k
                if !k { allNear = false }
            }
            if allNear {
                prunedStreets.append(st)
                continue
            }
            // Also count a segment whose midpoint lies near a building.
            let segs = st.closed ? n : n - 1
            for i in 0..<segs {
                let j = (i + 1) % n
                let mid = (st.points[i] + st.points[j]) * 0.5
                if nearBuilt(mid) {
                    keep[i] = true
                    keep[j] = true
                }
            }
            var pts = st.points
            var flags = keep
            if st.closed {
                // Rotate the ring so kept runs do not wrap around the array end.
                if let off = flags.firstIndex(of: false) {
                    pts = Array(pts[off...]) + Array(pts[..<off])
                    flags = Array(flags[off...]) + Array(flags[..<off])
                }
            }
            var run: [SIMD2<Float>] = []
            func flushRun() {
                if run.count >= 2 {
                    prunedStreets.append(CityStreet(points: run, width: st.width, closed: false,
                                                    kind: st.kind, variant: st.variant))
                }
                run.removeAll(keepingCapacity: true)
            }
            for i in 0..<pts.count {
                if flags[i] {
                    run.append(pts[i])
                } else {
                    flushRun()
                }
            }
            flushRun()
        }
        streets = prunedStreets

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
        for (i, b) in blocks.enumerated() where (markets && b.kind == .market) || b.kind == .plaza || b.kind == .landmark { hangouts.append(i) }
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
        // Persistent purposeful residents. Each character has a fixed identity,
        // a slow natural walking pace and a loop from home to real destinations
        // (market, workshop, civic/temple, park, docks...) and back through the
        // street graph. They are tracked by index and never randomly respawn.
        // ------------------------------------------------------------------
        var residents: [CityResident] = []
        if !streets.isEmpty && !blocks.isEmpty {
            var gpos: [SIMD2<Float>] = []
            var adj: [[(Int, Float)]] = []
            func addNode(_ p: SIMD2<Float>) -> Int {
                gpos.append(p); adj.append([]); return gpos.count - 1
            }
            func addEdge(_ a: Int, _ b: Int) {
                guard a != b, a >= 0, b >= 0, a < gpos.count, b < gpos.count else { return }
                let w = max(simd_distance(gpos[a], gpos[b]), 0.0001)
                adj[a].append((b, w)); adj[b].append((a, w))
            }
            var streetNodes: [[Int]] = []
            for st in streets {
                var nodes: [Int] = []
                for p in st.points { nodes.append(addNode(p)) }
                streetNodes.append(nodes)
                for k in 0..<max(0, nodes.count - 1) { addEdge(nodes[k], nodes[k + 1]) }
                if st.closed, nodes.count > 2 { addEdge(nodes[nodes.count - 1], nodes[0]) }
            }
            // Street intersections: connect crossing segments through a shared node.
            func segCross(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, _ d: SIMD2<Float>) -> SIMD2<Float>? {
                let r = b - a, s = d - c
                let den = r.x * s.y - r.y * s.x
                if abs(den) < 0.00001 { return nil }
                let qp = c - a
                let t = (qp.x * s.y - qp.y * s.x) / den
                let u = (qp.x * r.y - qp.y * r.x) / den
                if t > 0.02 && t < 0.98 && u > 0.02 && u < 0.98 { return a + r * t }
                return nil
            }
            if streets.count >= 2 {
                for i in 0..<streets.count {
                    for j in 0..<i {
                        let pi = streets[i].points, pj = streets[j].points
                        if pi.count < 2 || pj.count < 2 { continue }
                        let si = streets[i].closed ? pi.count : pi.count - 1
                        let sj = streets[j].closed ? pj.count : pj.count - 1
                        for a in 0..<si {
                            let a0 = pi[a], a1 = pi[(a + 1) % pi.count]
                            for b in 0..<sj {
                                let b0 = pj[b], b1 = pj[(b + 1) % pj.count]
                                if let x = segCross(a0, a1, b0, b1) {
                                    let n = addNode(x)
                                    addEdge(n, streetNodes[i][a]); addEdge(n, streetNodes[i][(a + 1) % pi.count])
                                    addEdge(n, streetNodes[j][b]); addEdge(n, streetNodes[j][(b + 1) % pj.count])
                                }
                            }
                        }
                    }
                }
            }
            // Connect nearby endpoints (streets that meet at a junction).
            for i in 0..<streets.count {
                for j in 0..<i {
                    let ai0 = streetNodes[i][0], ai1 = streetNodes[i][streetNodes[i].count - 1]
                    let bj0 = streetNodes[j][0], bj1 = streetNodes[j][streetNodes[j].count - 1]
                    for a in [ai0, ai1] { for b in [bj0, bj1] {
                        if simd_distance(gpos[a], gpos[b]) < 0.24 { addEdge(a, b) }
                    } }
                }
            }
            func nearestGraphNode(_ p: SIMD2<Float>) -> Int {
                var best = 0
                var bd = Float.greatestFiniteMagnitude
                for (i, q) in gpos.enumerated() {
                    let d = simd_distance(p, q)
                    if d < bd { bd = d; best = i }
                }
                return best
            }
            var routeCache: [String: [SIMD2<Float>]] = [:]
            func routePoints(_ fromP: SIMD2<Float>, _ toP: SIMD2<Float>) -> [SIMD2<Float>] {
                let na = nearestGraphNode(fromP), nb = nearestGraphNode(toP)
                if na == nb { return [fromP, toP] }
                let key = na < nb ? "\(na)-\(nb)" : "\(nb)-\(na)"
                var nodePath: [Int] = []
                if let cached = routeCache[key] {
                    // Cached node path stored as positions; map back is unnecessary,
                    // build directly from reversed flag.
                    if na < nb {
                        return [fromP] + cached + [toP]
                    } else {
                        return [fromP] + cached.reversed() + [toP]
                    }
                }
                let n = gpos.count
                var dist = [Float](repeating: .greatestFiniteMagnitude, count: n)
                var prev = [Int](repeating: -1, count: n)
                var done = [Bool](repeating: false, count: n)
                dist[na] = 0
                for _ in 0..<n {
                    var u = -1
                    var best = Float.greatestFiniteMagnitude
                    for k in 0..<n where !done[k] {
                        if dist[k] < best { best = dist[k]; u = k }
                    }
                    if u < 0 || u == nb { break }
                    done[u] = true
                    for (v, w) in adj[u] where !done[v] {
                        let nd = dist[u] + w
                        if nd < dist[v] { dist[v] = nd; prev[v] = u }
                    }
                }
                if prev[nb] < 0 { return [fromP, toP] }
                var chain: [Int] = []
                var cur = nb
                while cur >= 0 {
                    chain.append(cur)
                    if cur == na { break }
                    cur = prev[cur]
                }
                chain.reverse()
                nodePath = chain
                let pts = nodePath.map { gpos[$0] }
                routeCache[key] = pts
                return [fromP] + pts + [toP]
            }
            func anchorForBlock(_ bi: Int) -> SIMD2<Float> {
                let b = blocks[bi]
                let c = SIMD2<Float>(b.x, b.z)
                let np = gpos[nearestGraphNode(c)]
                let d = np - c
                let len = max(simd_length(d), 0.001)
                let out = max(b.halfW, b.halfD) * 0.72
                return c + d * (out / len)
            }
            let out2: SIMD2<Float>
            switch ws {
            case 0: out2 = SIMD2<Float>(0, 1)
            case 1: out2 = SIMD2<Float>(1, 0)
            case 2: out2 = SIMD2<Float>(0, -1)
            default: out2 = SIMD2<Float>(-1, 0)
            }
            let along2 = SIMD2<Float>(-out2.y, out2.x)
            let seedF = Float(seed & 0xFFFF) / 65535.0
            let dockPoint: SIMD2<Float>? = wk > 0 ? (out2 * (shoreDist - 0.26) + along2 * ((cityHash(seedF, 7.7) - 0.5) * shoreHalfSpan * 0.80)) : nil
            let homeIndices = blocks.indices.filter { blocks[$0].kind == .dwellings && blocks[$0].transport == 0 }
            let homePool = homeIndices.isEmpty ? [0] : Array(homeIndices.prefix(12))
            var destIndices = blocks.indices.filter {
                let k = blocks[$0].kind
                return (markets && k == .market) || k == .workshop || k == .civic || k == .temple || k == .park || k == .plaza || k == .landmark
            }
            if destIndices.isEmpty { destIndices = [homePool[0]] }
            destIndices.sort()
            let destPool = Array(destIndices.prefix(14))
            let residentTarget = min(150, max(8, Int(population / 65.0) + 4))
            var resRng = SplitMix64(seed: seed ^ 0x5245_5349_4445_4E54) // "RESIDENT"
            func activityFor(destBlock: Int?, r: inout SplitMix64) -> Int {
                let roll = r.nextFloat()
                if let di = destBlock, di >= 0, di < blocks.count {
                    switch blocks[di].kind {
                    case .park: return 2
                    case .market, .plaza: return roll < 0.70 ? 1 : 3
                    default: return roll < 0.45 ? 1 : (roll < 0.72 ? 3 : 0)
                    }
                }
                return 0
            }
            for ri in 0..<residentTarget {
                let tone = resRng.nextFloat()
                let variant = resRng.nextFloat()
                let phase = resRng.nextFloat()
                let sway = resRng.nextFloat()
                // Slow natural walking pace (much slower than the old hurried crowd).
                let speed = 0.028 + 0.018 * resRng.nextFloat()
                let homeIdx = homePool[ri % homePool.count]
                let dest1Idx = destPool[(ri * 3 + 1) % destPool.count]
                var dest2Idx = destPool[(ri * 5 + 3) % destPool.count]
                if dest2Idx == dest1Idx && destPool.count > 1 {
                    dest2Idx = destPool[(ri * 5 + 4) % destPool.count]
                }
                let homeA = anchorForBlock(homeIdx)
                let d1A = anchorForBlock(dest1Idx)
                var dest2Block: Int? = dest2Idx
                var d2A = anchorForBlock(dest2Idx)
                var useDock = false
                if let dp = dockPoint, ri % 3 == 0 {
                    d2A = dp; dest2Block = nil; useDock = true
                }
                let leg1 = routePoints(homeA, d1A)
                let leg2 = routePoints(d1A, d2A)
                let leg3 = routePoints(d2A, homeA)
                var path: [SIMD2<Float>] = []
                func appendLeg(_ leg: [SIMD2<Float>]) {
                    for p in leg {
                        if let last = path.last, simd_distance(last, p) < 0.0005 { continue }
                        path.append(p)
                    }
                }
                appendLeg(leg1)
                let stop1Dist = path.reduce(Float(0)) { sum, p in sum } // compute below after cum
                let idxStop1 = max(0, path.count - 1)
                appendLeg(leg2)
                let idxStop2 = max(0, path.count - 1)
                appendLeg(leg3)
                if path.count < 2 {
                    path = [homeA, homeA + SIMD2<Float>(0.1, 0.0)]
                }
                // Build cumulative distances and stop records.
                var cum = [Float](repeating: 0, count: path.count)
                var len: Float = 0
                for k in 1..<max(1, path.count) {
                    len += simd_distance(path[k - 1], path[k])
                    cum[k] = len
                }
                if len < 0.05 { continue }
                let stop1Pos = cum[min(idxStop1, cum.count - 1)]
                let stop2Pos = cum[min(idxStop2, cum.count - 1)]
                var stops: [CityResidentStop] = []
                var dwellTotal: Float = 0
                let dwell1 = 3.0 + 5.0 * resRng.nextFloat()
                let dwell2 = 4.0 + 6.0 * resRng.nextFloat()
                stops.append(CityResidentStop(distance: stop1Pos, dwell: dwell1, activity: activityFor(destBlock: dest1Idx, r: &resRng)))
                let act2 = useDock ? (resRng.nextFloat() < 0.6 ? 3 : 0) : activityFor(destBlock: dest2Block, r: &resRng)
                stops.append(CityResidentStop(distance: stop2Pos, dwell: dwell2, activity: act2))
                dwellTotal = dwell1 + dwell2
                residents.append(CityResident(tone: tone, variant: variant, phase: phase, speed: speed, sway: sway,
                                              path: path, cum: cum, length: len, stops: stops, dwellTotal: dwellTotal,
                                              homeBlock: homeIdx, destinationBlocks: [dest1Idx, dest2Block ?? -1]))
                _ = stop1Dist
            }
        }

        // ------------------------------------------------------------------
        // Bounds of everything that has to be drawn.
        // ------------------------------------------------------------------
        var minX: Float = -layoutRadius - 1.4, maxX: Float = layoutRadius + 1.4
        var minZ: Float = -layoutRadius - 1.4, maxZ: Float = layoutRadius + 1.4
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
        for f in farms {
            let ext = max(f.halfW, f.halfD) * 1.15 + 0.28
            minX = min(minX, f.x - ext); maxX = max(maxX, f.x + ext)
            minZ = min(minZ, f.z - ext); maxZ = max(maxZ, f.z + ext)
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

        return CityMapLayout(seed: seed, sizeClass: size, foundingEra: foundingEra, radius: layoutRadius,
                             footprint: footprint, mountains: mountains,
                             terrainElevation: clampf(terrainElevation, 0, 1),
                             terrainRuggedness: clampf(terrainRuggedness, 0, 1),
                             settlementClass: settlement, population: population,
                             dwellingTarget: targetDwellings, farmTarget: farmTarget, farms: farms, crops: crops,
                             blocks: blocks, streets: streets,
                             pedestrians: pedestrians, cars: cars, loiterers: loiterers, residents: residents, biome: biome,
                             waterKind: wk, waterSide: ws,
                             shoreDistance: shoreDist, shoreHalfSpan: shoreHalfSpan,
                             riverWidth: riverW,
                             stationBlock: stationBlock, airportBlocks: airportBlocks,
                             minX: minX, maxX: maxX, minZ: minZ, maxZ: maxZ, farming: farming, cropMix: cropMix, markets: markets, homeReach: homes, shore: shore)
    }
}
