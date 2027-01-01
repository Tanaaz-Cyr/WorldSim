import Foundation
import simd

enum Biome: UInt8, CaseIterable {
    case ocean = 0
    case seaIce
    case iceCap
    case tundra
    case borealForest
    case temperateForest
    case grassland
    case savanna
    case desert
    case rainforest
    case alpine

    var displayName: String {
        switch self {
        case .ocean: return "Open Ocean"
        case .seaIce: return "Sea Ice"
        case .iceCap: return "Ice Cap"
        case .tundra: return "Tundra"
        case .borealForest: return "Boreal Forest"
        case .temperateForest: return "Temperate Forest"
        case .grassland: return "Grassland"
        case .savanna: return "Savanna"
        case .desert: return "Desert"
        case .rainforest: return "Rainforest"
        case .alpine: return "Alpine Highlands"
        }
    }

    var isWater: Bool { self == .ocean }
    var isFrozen: Bool { self == .seaIce || self == .iceCap }

    /// Broad land type used for home-terrain familiarity in battle. Peoples used
    /// to forests fight best in forests, plains peoples on open plains, desert
    /// peoples in deserts, and so on.
    var combatTerrainGroup: Int {
        switch self {
        case .ocean: return 0
        case .seaIce, .iceCap: return 1
        case .tundra: return 2
        case .borealForest, .temperateForest, .rainforest: return 3
        case .grassland, .savanna: return 4
        case .desert: return 5
        case .alpine: return 6
        }
    }

    /// Human-readable name of the battle terrain type.
    var combatTerrainName: String {
        switch combatTerrainGroup {
        case 0: return "Ocean"
        case 1: return "Polar Ice"
        case 2: return "Tundra"
        case 3: return "Forest"
        case 4: return "Plains"
        case 5: return "Desert"
        case 6: return "Alpine Highlands"
        default: return "Land"
        }
    }
}

/// Static geography for one world, shared by the renderer and the simulation.
struct TerrainData {
    static let texW = 4096
    static let texH = 2048

    let seed: UInt64
    let name: String
    let oceanFraction: Float
    let landFraction: Float
    /// RGBA8 sRGB albedo in RGB, with open-water mask in A.
    var surface: [UInt8]
    /// R16Float land height map (0 = sea level, 1 = highest peaks).
    var height: [UInt16]
    /// Two bytes per texel: how much of the ground is bare (rock, snow, sand, river), and its fine light-dark grain.
    var ground: [UInt8]
    /// Simulation-grid static fields.
    var gridElevation: [Float]
    var gridOcean: [Float]
    var gridMoisture: [Float]
    var gridTemp: [Float]
    var gridRainfall: [Float]
    var gridCloud: [Float]
    var gridBiome: [UInt8]
    /// River influence on the simulation grid (0 = none, up to 1 on major rivers).
    var gridRiver: [Float]
    /// Water on the fine map, one byte per texel: 255 open sea, up to 200 on a river, 0 dry land.
    var water: [UInt8]
    /// The rivers as a network that meltwater runs down.
    var drainage: Drainage
}

/// Builds an Earth-like procedural world on the sphere. Everything is evaluated
/// from seamless 3D noise, so there are no seams or pole artifacts in the geography.
final class TerrainGenerator {
    let seed: UInt64
    private(set) var name: String
    let oceanTarget: Float

    private let nCont: SimplexNoise3D
    private let nWarp: SimplexNoise3D
    private let nRidge: SimplexNoise3D
    private let nMoist: SimplexNoise3D
    private let nDetail: SimplexNoise3D

    private let ox: Float, oy: Float, oz: Float
    private let warpSeedX: Float, warpSeedY: Float, warpSeedZ: Float
    private var seaLevel: Float
    private var topRef: Float
    private var bottomRef: Float

    // Climate/cloud system fields, computed over the whole planet before
    // biomes, terrain colours and rivers are generated. They are at a higher
    // resolution than the simulation grid so mountain rain shadows resolve.
    private let climW = SimConst.W
    private let climH = SimConst.H
    private var climPrecip: [Float] = []
    private var climMoisture: [Float] = []
    private var climCloud: [Float] = []

    // Palette (sRGB, 0..1)
    private let oceanDeep = SIMD3<Float>(0.007, 0.044, 0.128)
    private let oceanMid = SIMD3<Float>(0.018, 0.105, 0.230)
    private let oceanShallow = SIMD3<Float>(0.040, 0.285, 0.405)
    private let oceanLagoon = SIMD3<Float>(0.080, 0.450, 0.500)
    private let seaIceColor = SIMD3<Float>(0.820, 0.885, 0.935)
    private let rockDark = SIMD3<Float>(0.280, 0.255, 0.235)
    private let rockLight = SIMD3<Float>(0.560, 0.500, 0.430)
    private let beachColor = SIMD3<Float>(0.700, 0.620, 0.450)
    private let riverColor = SIMD3<Float>(0.035, 0.210, 0.280)

    init(seed: UInt64, displayName: String? = nil) {
        self.seed = seed
        var rng = SplitMix64(seed: seed)

        self.oceanTarget = rng.range(0.545, 0.685)
        self.nCont = SimplexNoise3D(seed: rng.next())
        self.nWarp = SimplexNoise3D(seed: rng.next())
        self.nRidge = SimplexNoise3D(seed: rng.next())
        self.nMoist = SimplexNoise3D(seed: rng.next())
        self.nDetail = SimplexNoise3D(seed: rng.next())

        self.ox = rng.range(-60, 60)
        self.oy = rng.range(-60, 60)
        self.oz = rng.range(-60, 60)
        self.warpSeedX = rng.range(10, 90)
        self.warpSeedY = rng.range(10, 90)
        self.warpSeedZ = rng.range(10, 90)

        // Temporary values; everything is assigned once all stored properties exist,
        // because placing sea level needs to sample the height field itself.
        self.seaLevel = 0
        self.topRef = 0
        self.bottomRef = 0
        self.name = ""

        // Estimate the height-field distribution on a Fibonacci lattice so that
        // sea level can be placed to hit a target ocean/land ratio.
        let sampleCount = 4096
        var values = [Float](repeating: 0, count: sampleCount)
        let golden = Float.pi * (3 - sqrtf(5))
        for i in 0..<sampleCount {
            let y = 1 - (Float(i) + 0.5) / Float(sampleCount) * 2
            let rad = sqrtf(max(0, 1 - y * y))
            let theta = golden * Float(i)
            let x = cosf(theta) * rad
            let z = sinf(theta) * rad
            values[i] = rawField(x, y, z).raw
        }
        values.sort()
        func quantile(_ q: Float) -> Float {
            let idx = Int(clampf(q, 0, 1) * Float(sampleCount - 1))
            return values[idx]
        }
        self.seaLevel = quantile(oceanTarget)
        self.topRef = quantile(0.9975)
        self.bottomRef = quantile(0.006)

        let custom = displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.name = custom.isEmpty ? TerrainGenerator.makeName(seed: seed, rng: &rng) : custom
    }

    static func makeName(seed: UInt64, rng: inout SplitMix64) -> String {
        let prefixes = ["AURE", "THALA", "VERI", "NOVA", "ELYS", "ORI", "CYTHE", "MIRA", "SOLA", "VESPE", "ALTHE", "KEPL", "TERRA", "ASTR", "NERE", "HALCY"]
        let suffixes = ["LIA", "SSA", "DIA", "RA", "IA", "ON", "RA", "NDA", "RIS", "A", "A", "ER", "NOVA", "EA", "IA", "ON"]
        let idx = Int(rng.next() % UInt64(prefixes.count))
        let base = prefixes[idx] + suffixes[idx]
        let code = String(format: "%04X", UInt16(seed & 0xFFFF))
        return "\(base)-\(code)"
    }

    // MARK: - Height field

    @inline(__always)
    private func rawField(_ x: Float, _ y: Float, _ z: Float) -> (raw: Float, ridge: Float) {
        let px = x * 0.95
        let py = y * 0.95
        let pz = z * 0.95

        // Gentle domain warp gives continents sinuous coastlines without
        // shredding them into marble-like swirls.
        let wx = nWarp.noise(px * 0.62 + warpSeedX, py * 0.62 + 7.3, pz * 0.62 + 3.1)
        let wy = nWarp.noise(px * 0.62 + 4.9, py * 0.62 + warpSeedY, pz * 0.62 + 9.7)
        let wz = nWarp.noise(px * 0.62 + 8.3, py * 0.62 + 2.7, pz * 0.62 + warpSeedZ)

        let qx = px + wx * 0.26
        let qy = py + wy * 0.26
        let qz = pz + wz * 0.26

        let base = nCont.fbm(qx + ox, qy + oy, qz + oz, octaves: 5, lacunarity: 2.02, gain: 0.48)
        let ridge = nRidge.ridged(px * 2.3 + oz, py * 2.3 + ox, pz * 2.3 + oy, octaves: 4, lacunarity: 2.1, gain: 0.5)
        return (base, ridge)
    }

    @inline(__always)
    private func unitVector(latDeg: Float, lonDeg: Float) -> (Float, Float, Float) {
        let lat = latDeg * .pi / 180
        let lon = lonDeg * .pi / 180
        let cl = cosf(lat)
        return (cl * sinf(lon), sinf(lat), cl * cosf(lon))
    }

    private struct Sample {
        var elev: Float
        var ocean: Float
        var waterDepth: Float
        var moisture: Float
        var rain: Float
        var cloud: Float
        var temp: Float
        var ice: Float
        var biome: Biome
    }

    private struct Geo {
        var elev: Float
        var ocean: Float
        var waterDepth: Float
        var temp: Float
        var ice: Float
    }

    /// Geography and temperature only — no climate moisture, biome or colour.
    /// Used by the climate/cloud pass before the land is generated.
    private func geography(_ x: Float, _ y: Float, _ z: Float, latDeg: Float) -> Geo {
        let (raw, ridge) = rawField(x, y, z)
        let absLat = abs(latDeg)

        var elev: Float = 0
        var ocean: Float = 0
        var waterDepth: Float = 0
        if raw > seaLevel {
            let t = clampf((raw - seaLevel) / max(topRef - seaLevel, 0.0001), 0, 1)
            let base = powf(t, 1.18)
            let ridgeBoost = powf(clampf((ridge - 0.12) / 0.82, 0, 1), 1.35) * 0.30
            elev = clampf(base + ridgeBoost * smoothstepf(0.03, 0.30, t), 0, 1)
        } else {
            ocean = 1
            waterDepth = clampf((seaLevel - raw) / max(seaLevel - bottomRef, 0.0001), 0, 1)
        }

        let tn = nDetail.fbm(x * 2.7 + 21.0, y * 2.7 + 3.0, z * 2.7 + 13.0, octaves: 2)
        var temp = 29.0 - 55.0 * powf(absLat / 90.0, 1.5) - elev * 18.0 + tn * 3.0
        if ocean > 0.5 {
            temp = temp * 0.92 + 1.5
        }
        let iceNoise = nDetail.noise(x * 8.0 + 31.0, y * 8.0 + 7.0, z * 8.0 + 17.0)
        let ice = 1.0 - smoothstepf(-11.0, -4.0, temp + iceNoise * 3.5)
        return Geo(elev: elev, ocean: ocean, waterDepth: waterDepth, temp: temp, ice: ice)
    }

    private func classifyBiome(ocean: Float, ice: Float, elev: Float, temp: Float,
                               moist: Float, absLat: Float) -> Biome {
        ClimateModel.classifyBiome(ocean: ocean, ice: ice, elev: elev, temp: temp,
                                   moist: moist, absLat: absLat)
    }

    /// Bilinear lookup on a climate grid indexed by latitude/longitude.
    private func climateSample(_ field: [Float], latDeg: Float, lonDeg: Float) -> Float {
        guard !field.isEmpty else { return 0 }
        let rf = (90.0 - latDeg) / (180.0 / Float(climH)) - 0.5
        let cf = (lonDeg + 180.0) / (360.0 / Float(climW)) - 0.5
        let r0f = floorf(rf), c0f = floorf(cf)
        let fr = rf - r0f, fc = cf - c0f
        let r0 = min(max(Int(r0f), 0), climH - 1)
        let r1 = min(max(Int(r0f) + 1, 0), climH - 1)
        let c0 = ((Int(c0f) % climW) + climW) % climW
        let c1 = (c0 + 1) % climW
        let i00 = r0 * climW + c0, i01 = r0 * climW + c1
        let i10 = r1 * climW + c0, i11 = r1 * climW + c1
        let top = field[i00] + (field[i01] - field[i00]) * fc
        let bot = field[i10] + (field[i11] - field[i10]) * fc
        return top + (bot - top) * fr
    }

    private func sample(_ x: Float, _ y: Float, _ z: Float, latDeg: Float) -> Sample {
        let geo = geography(x, y, z, latDeg: latDeg)
        let absLat = abs(latDeg)
        let lonDeg = atan2f(x, z) * 180.0 / .pi
        let baseMoist = climateSample(climMoisture, latDeg: latDeg, lonDeg: lonDeg)
        let rain = climateSample(climPrecip, latDeg: latDeg, lonDeg: lonDeg)
        let cloud = climateSample(climCloud, latDeg: latDeg, lonDeg: lonDeg)
        // Tiny texture-scale variation only; the broad wet/dry pattern comes
        // entirely from the simulated cloud/rain climate.
        let mn = nMoist.noise(x * 8.0 + 4.2, y * 8.0 + 9.1, z * 8.0 + 1.7)
        let moist = clampf(baseMoist + mn * 0.018, 0.0, 1.0)
        let biome = classifyBiome(ocean: geo.ocean, ice: geo.ice, elev: geo.elev,
                                  temp: geo.temp, moist: moist, absLat: absLat)
        return Sample(elev: geo.elev, ocean: geo.ocean, waterDepth: geo.waterDepth,
                      moisture: moist, rain: rain, cloud: cloud, temp: geo.temp, ice: geo.ice, biome: biome)
    }

    // MARK: - Climate / cloud system (runs before land generation)

    /// Runs a multi-week global cloud and rain simulation on the terrain:
    /// planetary wind belts, sea evaporation, moisture/cloud-water advection,
    /// condensation, finite cloud-water rain-out and terrain orographic lift
    /// and rain shadow. The resulting long-term rainfall map drives biome
    /// placement, terrain colour, rivers and the live weather initial state.
    private func runClimate() {
        let w = climW, h = climH, n = w * h
        let dt: Float = 0.10          // simulated days per step (2.4 h)
        let totalSteps = 420          // ~42 days spin-up
        let avgStart = 150
        let invW = Float(w), invH = Float(h)
        let cellLat = 180.0 / invH
        let cellLon = 360.0 / invW

        var elev = [Float](repeating: 0, count: n)
        var ocean = [Float](repeating: 0, count: n)
        var temp = [Float](repeating: 0, count: n)
        var latDeg = [Float](repeating: 0, count: n)
        var q = [Float](repeating: 0, count: n)
        var cw = [Float](repeating: 0, count: n)
        var soil = [Float](repeating: 0, count: n)
        var cloud = [Float](repeating: 0, count: n)
        var rain = [Float](repeating: 0, count: n)

        let sinTable = (0..<w).map { c -> Float in
            let lon = (-180.0 + (Float(c) + 0.5) * cellLon) * .pi / 180
            return sinf(lon)
        }
        let cosTable = (0..<w).map { c -> Float in
            let lon = (-180.0 + (Float(c) + 0.5) * cellLon) * .pi / 180
            return cosf(lon)
        }
        for r in 0..<h {
            let lat = 90.0 - (Float(r) + 0.5) * cellLat
            let latR = lat * .pi / 180
            let cl = cosf(latR), sy = sinf(latR)
            let base = r * w
            for c in 0..<w {
                let x = cl * sinTable[c], z = cl * cosTable[c]
                let geo = geography(x, sy, z, latDeg: lat)
                let i = base + c
                elev[i] = geo.elev
                ocean[i] = geo.ocean
                temp[i] = geo.temp
                latDeg[i] = lat
                q[i] = geo.ocean > 0.5 ? 0.72 : 0.34
                cw[i] = 0
                soil[i] = geo.ocean > 0.5 ? 0 : 0.50
            }
        }

        // Terrain slopes (m/m) for orographic lift and wind deflection.
        var gradEast = [Float](repeating: 0, count: n)
        var gradNorth = [Float](repeating: 0, count: n)
        var windU = [Float](repeating: 0, count: n)
        var windV = [Float](repeating: 0, count: n)
        var convArr = [Float](repeating: 0, count: n)
        var planetaryArr = [Float](repeating: 0, count: n)
        let onshore = ClimateModel.buildOnshoreWind(ocean: ocean, w: w, h: h)
        for r in 0..<h {
            let lat = 90.0 - (Float(r) + 0.5) * cellLat
            let cosL = max(cosf(lat * .pi / 180), 0.15)
            let dx = 111320.0 * cellLon * cosL
            let dy = 111320.0 * cellLat
            let rN = max(r - 1, 0), rS = min(r + 1, h - 1)
            let base = r * w, nBase = rN * w, sBase = rS * w
            let bz = ClimateModel.zonalWind(lat)
            let bm = ClimateModel.meridionalWind(lat)
            let pl = ClimateModel.planetaryLift(lat)
            for c in 0..<w {
                let i = base + c
                let eI = base + ((c + 1) % w)
                let wI = base + ((c - 1 + w) % w)
                let gx = (elev[eI] - elev[wI]) * 0.5 * 3000.0 / dx
                let gy = (elev[nBase + c] - elev[sBase + c]) * 0.5 * 3000.0 / dy
                gradEast[i] = gx
                gradNorth[i] = gy
                var u = bz + onshore.u[i]
                var v = bm + onshore.v[i]
                ClimateModel.deflectWind(u: &u, v: &v, gradEast: gx, gradNorth: gy)
                windU[i] = u
                windV[i] = v
                // Subtropical subsidence belongs mainly to the ocean highs;
                // sun-heated continents weaken it, keeping mid-latitude land wet.
                planetaryArr[i] = pl * (ocean[i] > 0.5 ? 1.0 : 0.72)
            }
        }
        // Wind convergence/divergence (positive convergence = rising air).
        for r in 0..<h {
            let lat = 90.0 - (Float(r) + 0.5) * cellLat
            let cosL = max(cosf(lat * .pi / 180), 0.15)
            let dx = 111320.0 * cellLon * cosL
            let dy = 111320.0 * cellLat
            let rN = max(r - 1, 0), rS = min(r + 1, h - 1)
            let base = r * w, nBase = rN * w, sBase = rS * w
            for c in 0..<w {
                let eI = base + ((c + 1) % w)
                let wI = base + ((c - 1 + w) % w)
                let div = (windU[eI] - windU[wI]) * 0.5 / dx
                    + (windV[nBase + c] - windV[sBase + c]) * 0.5 / dy
                convArr[base + c] = clampf(-div * 26000.0, -1.2, 1.2)
            }
        }

        let oroArr = (0..<n).map {
            ClimateModel.orographicLift(windU: windU[$0], windV: windV[$0],
                                        gradEast: gradEast[$0], gradNorth: gradNorth[$0])
        }
        // Ocean/land masks as Bool for the column physics.
        let oceanBool = ocean.map { $0 > 0.5 }

        var q2 = q, cw2 = cw
        var rainSum = [Float](repeating: 0, count: n)
        var cloudSum = [Float](repeating: 0, count: n)
        var rainFreq = [Float](repeating: 0, count: n)
        var avgCount: Float = 0

        let metersPerDeg: Float = 111320.0
        let invLat: Float = 1.0 / cellLat
        let invLon: Float = 1.0 / cellLon
        let flow = ClimateModel.atmoFlowScale
        let dtSec = dt * 86400.0

        for step in 0..<totalSteps {
            // Semi-Lagrangian advection of vapour and cloud water together.
            q2 = q; cw2 = cw
            for r in 0..<h {
                let cosL = max(cosf(latDeg[r * w] * .pi / 180), 0.15)
                let base = r * w
                let lonMetersPerDeg = metersPerDeg * cosL
                for c in 0..<w {
                    let i = base + c
                    let u = windU[i] * flow
                    let v = windV[i] * flow
                    let rowShift = v * dtSec / metersPerDeg * invLat
                    let colShift = u * dtSec / lonMetersPerDeg * invLon
                    let rf = clampf(Float(r) + rowShift, 0, Float(h - 1))
                    let cf = Float(c) - colShift
                    let r0f = floorf(rf), c0f = floorf(cf)
                    let fr = rf - r0f, fc = cf - c0f
                    let r0 = min(max(Int(r0f), 0), h - 1)
                    let r1 = min(max(Int(r0f) + 1, 0), h - 1)
                    let c0 = ((Int(c0f) % w) + w) % w
                    let c1 = (c0 + 1) % w
                    let i00 = r0 * w + c0, i01 = r0 * w + c1
                    let i10 = r1 * w + c0, i11 = r1 * w + c1
                    let qTop = q2[i00] + (q2[i01] - q2[i00]) * fc
                    let qBot = q2[i10] + (q2[i11] - q2[i10]) * fc
                    q[i] = qTop + (qBot - qTop) * fr
                    let cTop = cw2[i00] + (cw2[i01] - cw2[i00]) * fc
                    let cBot = cw2[i10] + (cw2[i11] - cw2[i10]) * fc
                    cw[i] = cTop + (cBot - cTop) * fr
                }
            }

            // Column physics.
            for r in 0..<h {
                let base = r * w
                for c in 0..<w {
                    let i = base + c
                    let windSp = sqrtf(windU[i] * windU[i] + windV[i] * windV[i])
                    let res = ClimateModel.stepColumn(
                        q: q[i], cw: cw[i], temp: temp[i],
                        ocean: oceanBool[i], soil: soil[i], windSpeed: windSp,
                        conv: convArr[i], oro: oroArr[i], stormCloud: 0,
                        planetary: planetaryArr[i], dryness: 0,
                        elevation: elev[i], hf: 1.0, hydroScale: 1.0, dt: dt)
                    q[i] = res.q
                    cw[i] = res.cw
                    cloud[i] = res.cloud
                    rain[i] = res.rain
                    if oceanBool[i] {
                        soil[i] = 0
                    } else {
                        soil[i] = clampf(soil[i] + dt * (res.rain * 0.80 - res.evap * 0.10), 0.06, 1.0)
                    }
                    if step >= avgStart {
                        rainSum[i] += res.rain
                        cloudSum[i] += res.cloud
                        if res.rain > 0.05 { rainFreq[i] += 1 }
                    }
                }
            }
            if step >= avgStart { avgCount += 1 }
        }
        let invAvg = 1.0 / max(avgCount, 1)

        climPrecip = [Float](repeating: 0, count: n)
        climMoisture = [Float](repeating: 0, count: n)
        climCloud = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let rainMean = rainSum[i] * invAvg
            let cloudMean = cloudSum[i] * invAvg
            let chance = rainFreq[i] * invAvg
            // Long-term rain chance / wetness drives biome placement.
            let wetFromRain = powf(clampf(rainMean / 0.42, 0, 1.15), 0.62)
            let wetFromChance = chance * 0.12
            climMoisture[i] = clampf(wetFromRain + wetFromChance, 0, 1)
            climCloud[i] = clampf(cloudMean, 0, 1)
            // Normalised mean rainfall for river routing and simulation.
            climPrecip[i] = clampf(rainMean * 2.4, 0, 1.2)
        }
    }

    // MARK: - Rivers: rainfall, priority-flood and flow accumulation

    /// Resolution of the routing grid used to compute the river network
    /// (0.35° per cell: four times finer than the simulation grid).
    static let hydroW = 1024
    static let hydroH = 512

    struct RiverNetwork {
        /// River weight on the hydro grid (0 = no river, 0.42…1 on rivers).
        var strength: [Float]
        /// River influence on the 256×128 simulation grid (0…1).
        var gridRiver: [Float]
        /// Normalised mean annual rainfall on the simulation grid.
        var gridRainfall: [Float]
        /// Anti-aliased river coverage on the albedo texture grid (0…1), traced
        /// along the flow paths from each river cell to the cell it drains into.
        var mask: [Float]
        var drainage: Drainage
        var riverCellCount: Int
        var maxRainfall: Float
    }

    /// Prevailing zonal wind (m/s, positive eastward) at a latitude. Mirrors the
    /// general-circulation bands used by the weather model: trade easterlies,
    /// mid-latitude westerlies and polar easterlies.
    static func prevailingZonalWind(_ latDeg: Float) -> Float {
        ClimateModel.zonalWind(latDeg)
    }

    /// Computes where rain falls most heavily and routes every land cell's runoff
    /// downhill to the sea.
    ///
    /// 1. **Rainfall** — climate wetness (wet equatorial ITCZ, stormy mid-latitudes,
    ///    dry subtropics, moisture noise) modulated by temperature (warm air carries
    ///    more water) and, along the prevailing zonal wind of each latitude row,
    ///    orographic lift on windward slopes and rain-out downwind so that leeward
    ///    interiors dry out.
    /// 2. **Priority-flood** (Barnes et al.) from every ocean cell fills closed
    ///    depressions so every land cell has a monotonically descending path to the
    ///    sea; steepest-descent D8 routing then picks the receiving neighbour.
    /// 3. **Flow accumulation** sums upstream rainfall in reverse flood order; cells
    ///    whose accumulated flow exceeds the river threshold carry a river, wider
    ///    and stronger the larger their drainage basin.
    private func computeRivers() -> RiverNetwork {
        let rw = TerrainGenerator.hydroW
        let rh = TerrainGenerator.hydroH
        let hn = rw * rh

        // 1. Elevation and rainfall potential on the routing grid.
        var elev = [Float](repeating: 0, count: hn)        // land 0…1; ocean negative depth
        var baseRain = [Float](repeating: 0, count: hn)    // rainfall before wind / orography
        var isOcean = [Bool](repeating: false, count: hn)
        var isFrozen = [Bool](repeating: false, count: hn) // ice sheets carry no drawn rivers
        for r in 0..<rh {
            let latDeg = 90.0 - (Float(r) + 0.5) / Float(rh) * 180.0
            let lat = latDeg * .pi / 180
            let cl = cosf(lat)
            let sy = sinf(lat)
            for c in 0..<rw {
                let lon = (-180.0 + (Float(c) + 0.5) / Float(rw) * 360.0) * .pi / 180
                let x = cl * sinf(lon), z = cl * cosf(lon)
                let s = sample(x, sy, z, latDeg: latDeg)
                let i = r * rw + c
                if s.ocean > 0.5 {
                    isOcean[i] = true
                    elev[i] = -0.02 - 0.12 * s.waterDepth
                } else {
                    elev[i] = max(s.elev, 0.0005)
                }
                isFrozen[i] = s.biome == .iceCap || s.biome == .seaIce
                // Rainfall comes directly from the climate/cloud pass, which
                // already includes wind belts, sea evaporation, finite cloud
                // water, orographic lift and rain shadows.
                baseRain[i] = clampf(s.rain, 0.01, 1.2)
            }
        }

        // 2. Rainfall from the global cloud system (no separate sweep).
        let rain = baseRain

        // 3. Priority-flood depression filling from every ocean cell.
        var filled = [Float](repeating: .greatestFiniteMagnitude, count: hn)
        var receiver = [Int32](repeating: -1, count: hn)
        var order = [Int32](repeating: 0, count: hn)
        var orderCount = 0
        var heap = HydroHeap()
        // The flood frontier rarely holds more than a fraction of the grid; a
        // modest reserve avoids pinning a full-grid heap buffer (~16 MB) at peak.
        heap.reserve(hn / 3)
        for i in 0..<hn where isOcean[i] {
            filled[i] = elev[i]
            heap.push(elev[i], Int32(i))
        }
        let eps: Float = 1e-5
        while !heap.isEmpty {
            let (_, ci) = heap.pop()
            let cell = Int(ci)
            order[orderCount] = ci
            orderCount += 1
            let r = cell / rw, c = cell % rw
            let next = filled[cell] + eps
            let rLo = r > 0 ? -1 : 0, rHi = r < rh - 1 ? 1 : 0
            for dr in rLo...rHi {
                let rr = r + dr
                for dc in -1...1 {
                    if dr == 0 && dc == 0 { continue }
                    let cc = ((c + dc) % rw + rw) % rw
                    let j = rr * rw + cc
                    if filled[j] == .greatestFiniteMagnitude {
                        let v = max(elev[j], next)
                        filled[j] = v
                        receiver[j] = ci
                        heap.push(v, Int32(j))
                    }
                }
            }
        }

        // 4. Steepest-descent D8 routing on the filled surface. On flats the only
        //    strictly lower filled neighbour is the flood parent, so every land
        //    cell keeps a descending path to the sea.
        let diag: Float = 1.41421356
        for r in 0..<rh {
            let rLo = r > 0 ? -1 : 0, rHi = r < rh - 1 ? 1 : 0
            for c in 0..<rw {
                let i = r * rw + c
                if elev[i] <= 0 { continue }
                var best = -1
                var bestSlope: Float = 0
                for dr in rLo...rHi {
                    let rr = r + dr
                    for dc in -1...1 {
                        if dr == 0 && dc == 0 { continue }
                        let cc = ((c + dc) % rw + rw) % rw
                        let j = rr * rw + cc
                        let drop = filled[i] - filled[j]
                        if drop <= 0 { continue }
                        let dist: Float = (dr != 0 && dc != 0) ? diag : 1.0
                        let slope = drop / dist
                        if best < 0 || slope > bestSlope + 1e-12 ||
                            (abs(slope - bestSlope) <= 1e-12 && elev[j] < elev[best]) {
                            best = j
                            bestSlope = slope
                        }
                    }
                }
                if best >= 0 { receiver[i] = Int32(best) }
            }
        }

        // 5. Flow accumulation: total upstream rainfall plus highland runoff.
        //    Rain and snowmelt on mountain slopes feed extra water into the
        //    headwaters, so more rivers start in the mountains and run down to
        //    the lowlands and sea.
        var accum = [Float](repeating: 0, count: hn)
        for i in 0..<hn where elev[i] > 0 {
            let high = smoothstepf(0.28, 0.70, elev[i])
            accum[i] = rain[i] * (1.0 + 0.50 * high) + 0.06 * high
        }
        var k = orderCount - 1
        while k >= 0 {
            let cell = Int(order[k])
            k -= 1
            let rc = Int(receiver[cell])
            if rc >= 0 && rc != cell { accum[rc] += accum[cell] }
        }

        // 6. River threshold: the strongest ~7 % of drainage cells (about 2.7×
        //    more river cells than the old 4.5 % threshold), and never less than
        //    a small catchment so dry regions still stay mostly dry.
        var landAccum: [Float] = []
        landAccum.reserveCapacity(hn)
        for i in 0..<hn where elev[i] > 0 { landAccum.append(accum[i]) }
        landAccum.sort()
        var threshold: Float = 3.6
        if !landAccum.isEmpty {
            let q = landAccum[min(landAccum.count - 1, Int(Float(landAccum.count - 1) * 0.93))]
            threshold = max(q, 3.6)
        }
        var strength = [Float](repeating: 0, count: hn)
        var riverCells = 0
        for i in 0..<hn where elev[i] > 0 && accum[i] >= threshold {
            let ratio = accum[i] / threshold
            strength[i] = clampf(0.42 + 0.24 * log2f(max(ratio, 1.0)), 0.42, 1.0)
            riverCells += 1
        }

        // 7. Aggregate onto the 256×128 simulation grid for the civilisation layer.
        let gw = SimConst.W, gh = SimConst.H
        let sx = rw / gw, sy = rh / gh
        var gridRiver = [Float](repeating: 0, count: gw * gh)
        var gridRainfall = [Float](repeating: 0, count: gw * gh)
        var maxRain: Float = 0
        for r in 0..<gh {
            for c in 0..<gw {
                var sSum: Float = 0
                var rSum: Float = 0
                for dr in 0..<sy {
                    let base = (r * sy + dr) * rw + c * sx
                    for dc in 0..<sx {
                        sSum += strength[base + dc]
                        rSum += rain[base + dc]
                    }
                }
                let inv = 1.0 / Float(sx * sy)
                gridRiver[r * gw + c] = clampf(sSum * 0.95, 0, 1)
                let meanRain = rSum * inv
                gridRainfall[r * gw + c] = meanRain
                if meanRain > maxRain { maxRain = meanRain }
            }
        }
        // 8. Trace the network onto the albedo texture grid: every river cell draws
        //    an anti-aliased, tapered segment to the cell it drains into, so the
        //    painted rivers follow the real flow paths smoothly at any zoom.
        let tw = TerrainData.texW, th = TerrainData.texH
        var mask = [Float](repeating: 0, count: tw * th)
        var near = [UInt8](repeating: 0, count: tw * th)
        let cellW = Float(tw) / Float(rw)   // texels per hydro cell in longitude (2)
        let cellH = Float(th) / Float(rh)   // texels per hydro cell in latitude (2)
        for r in 0..<rh {
            let row = r * rw
            for c in 0..<rw {
                let i = row + c
                let st = strength[i]
                if st <= 0 || isFrozen[i] { continue }
                let rc = Int(receiver[i])
                let x0 = (Float(c) + 0.5) * cellW
                let y0 = (Float(r) + 0.5) * cellH
                var x1 = x0, y1 = y0
                if rc >= 0 {
                    let rr = rc / rw, cc = rc % rw
                    var dc = Float(cc - c)
                    if dc > Float(rw) * 0.5 { dc -= Float(rw) }
                    if dc < -Float(rw) * 0.5 { dc += Float(rw) }
                    x1 = x0 + dc * cellW
                    y1 = (Float(rr) + 0.5) * cellH
                }
                let rad = (0.30 + 0.85 * st) * (Float(tw) / 2048.0)   // same physical width in texels at any texture resolution
                let reach = (1.2 + 2.9 * st) * (Float(tw) / 4096), pad = Int(ceilf(rad + max(1.5, reach)))      // how far a flood spreads beyond the banks
                let minX = Int(floorf(min(x0, x1))) - pad, maxX = Int(ceilf(max(x0, x1))) + pad
                let minY = Int(floorf(min(y0, y1))) - pad, maxY = Int(ceilf(max(y0, y1))) + pad
                if maxY < 0 || minY > th - 1 { continue }
                let vx = x1 - x0, vy = y1 - y0
                let len2 = max(vx * vx + vy * vy, 1e-6)
                let yStart = max(0, minY), yEnd = min(th - 1, maxY)
                for ty in yStart...yEnd {
                    let py = Float(ty) + 0.5
                    let base = ty * tw
                    for txx in minX...maxX {
                        let px = Float(txx) + 0.5
                        let t = clampf(((px - x0) * vx + (py - y0) * vy) / len2, 0, 1)
                        let qx = x0 + vx * t, qy = y0 + vy * t
                        let dx = px - qx, dy = py - qy
                        let d = sqrtf(dx * dx + dy * dy)
                        let tx = ((txx % tw) + tw) % tw, close = UInt8(clampf(1 - (d - rad) / reach, 0, 1) * 255)
                        if close > near[base + tx] { near[base + tx] = close }
                        if d >= rad + 0.75 { continue }
                        let cov = smoothstepf(rad + 0.75, rad - 0.55, d)
                        let val = cov * (0.72 + 0.28 * st)
                        if val > mask[base + tx] { mask[base + tx] = val }
                    }
                }
            }
        }

        // 9. The same network for the meltwater: river cells from the hills down, the land each of them drains, and the
        //    cells beside them that share their water level on the map.
        // Soft banks: without the steps and knots of the routing grid.
        for _ in 0..<4 { let was = near; near.withUnsafeMutableBufferPointer { b in was.withUnsafeBufferPointer { s in
            DispatchQueue.concurrentPerform(iterations: th - 2) { k in let o = (k + 1) * tw; for x in 0..<tw {
                let l = o + (x == 0 ? tw - 1 : x - 1), e = o + (x == tw - 1 ? 0 : x + 1), i = o + x, sides = Int(s[l]) + Int(s[e]) + Int(s[i - tw]) + Int(s[i + tw])
                if sides > 0 { b[i] = UInt8((Int(s[i]) * 4 + sides) / 8) } } } } } }
        var net = Drainage(); net.near = near
        var place = [Int32](repeating: -1, count: hn)
        for k in stride(from: orderCount - 1, through: 0, by: -1) where strength[Int(order[k])] > 0 { place[Int(order[k])] = Int32(net.cells.count); net.cells.append(order[k]) }
        net.down = net.cells.map { let r = receiver[Int($0)]; return r >= 0 ? place[Int(r)] : -1 }
        var drains = place, areas: [Int64: Float] = [:]
        for k in 0..<orderCount {
            let i = Int(order[k]); if elev[i] <= 0 { continue }; if drains[i] < 0, receiver[i] >= 0 { drains[i] = drains[Int(receiver[i])] }; if drains[i] < 0 { continue }
            let r = i / rw, cell = (r / sy) * gw + (i % rw) / sx; areas[Int64(cell) << 32 | Int64(drains[i]), default: 0] += cosf((90 - (Float(r) + 0.5) / Float(rh) * 180) * .pi / 180)
        }
        for (key, a) in areas.sorted(by: { $0.key < $1.key }) { net.from.append(Int32(key >> 32)); net.into.append(Int32(key & 0xFFFF_FFFF)); net.land.append(a) }
        var level = place
        for _ in 0..<3 { let was = level; for i in 0..<hn where was[i] < 0 {
            let r = i / rw, c = i % rw; var best: Float = 0
            for dr in -1...1 where r + dr >= 0 && r + dr < rh { for dc in -1...1 { let j = was[(r + dr) * rw + (c + dc + rw) % rw]; if j >= 0, strength[Int(net.cells[Int(j)])] > best { best = strength[Int(net.cells[Int(j)])]; level[i] = j } } }
        } }
        for i in 0..<hn where level[i] >= 0 { net.beside.append(Int32(i)); net.river.append(level[i]) }

        return RiverNetwork(strength: strength, gridRiver: gridRiver, gridRainfall: gridRainfall, mask: mask, drainage: net, riverCellCount: riverCells, maxRainfall: maxRain)
    }

    // MARK: - Albedo

    private func pixelColor(x: Float, y: Float, z: Float, latDeg: Float, s: Sample) -> (color: SIMD3<Float>, water: Float, elevation: Float, bare: Float, grain: Float) {
        let d1 = nDetail.fbm(x * 6.5 + 2.0, y * 6.5 + 5.0, z * 6.5 + 8.0, octaves: 3, lacunarity: 2.05, gain: 0.52)
        let d2 = nDetail.noise(x * 19.0 + 7.0, y * 19.0 + 3.0, z * 19.0 + 11.0)
        let d3 = nDetail.noise(x * 3.1 + 17.0, y * 3.1 + 2.0, z * 3.1 + 9.0)
        // Close-up detail: fine ridges, mottling and grain that give the surface
        // crisp texture when the camera zooms in to town scale.
        let f1 = nDetail.fbm(x * 26.0 + 13.0, y * 26.0 + 5.0, z * 26.0 + 7.0, octaves: 3, lacunarity: 2.12, gain: 0.52)
        let f2 = nDetail.fbm(x * 68.0 + 2.0, y * 68.0 + 11.0, z * 68.0 + 4.0, octaves: 2)
        let f3 = nDetail.noise(x * 160.0 + 6.0, y * 160.0 + 1.0, z * 160.0 + 12.0)
        let f4 = nDetail.noise(x * 380.0 + 8.0, y * 380.0 + 3.0, z * 380.0 + 5.0)
        let rf = nRidge.ridged(x * 11.0 + 4.0, y * 11.0 + 7.0, z * 11.0 + 2.0, octaves: 4, lacunarity: 2.2, gain: 0.52)

        if s.ocean > 0.5 {
            let shallow = powf(clampf(1.0 - s.waterDepth, 0, 1), 1.75)
            var c = mix3(oceanDeep, oceanMid, smoothstepf(0.0, 0.55, shallow))
            c = mix3(c, oceanShallow, smoothstepf(0.45, 0.92, shallow))
            c = mix3(c, oceanLagoon, smoothstepf(0.84, 1.0, shallow) * 0.55)
            // Subtle current / depth mottling, with fine ripple texture up close.
            c *= 0.93 + 0.10 * d3 + 0.05 * d2 + 0.035 * f1 + 0.022 * f2 + 0.012 * f3

            // Polar sea ice with fractured edges.
            let iceMix = smoothstepf(0.36, 0.68, s.ice + d2 * 0.10 + d3 * 0.06 + f2 * 0.04)
            let iceShade = 0.90 + 0.09 * d1 + 0.04 * d2 + 0.04 * f1 + 0.025 * f3
            let iceCol = seaIceColor * iceShade
            c = mix3(c, iceCol, iceMix)
            let specMask = mixf(1.0, 0.10, iceMix)
            return (c, specMask, s.elev, 1, 1)
        }

        // Fine relief for the rendered surface and its height field: craggy
        // highlands and rolling lowland texture at town scale (the simulation
        // grid keeps the coarse elevation for climate and gameplay).
        let ridgeFine = (rf - 0.45) * (0.030 + 0.080 * smoothstepf(0.18, 0.72, s.elev))
        let elevFine = clampf(s.elev + ridgeFine + f2 * 0.010 + f1 * 0.007, 0, 1)

        // Plants are coloured live from the biome map by the globe shader; only bare
        // ground (rock, snow, beaches, rivers) is painted here, with `bare` saying how much.
        let coldW = 1.0 - smoothstepf(1.0, 7.0, s.temp)
        var col = mix3(rockDark, rockLight, 0.35)
        var bare: Float = 0

        // Narrow sandy beaches along warm coastlines.
        if s.temp > 4 {
            let beach = (1.0 - smoothstepf(0.0, 0.028, elevFine)) * 0.52 * (1.0 - 0.6 * coldW)
            col = mix3(col, beachColor * (0.92 + 0.10 * d2 + 0.05 * f3), beach > 0.01 ? 1 : 0)
            bare = beach * 0.6
        }

        // Fine vegetation / soil mottling: patches of darker growth and lighter
        // dry ground at several scales, so close views look like real country.
        let mott = f1 * 0.6 + f2 * 0.4
        let patchShade = 0.916 + 0.13 * smoothstepf(-0.35, 0.35, mott)
        col *= patchShade

        // Rock on high terrain (driven by the fine relief so ridgelines and
        // crags read clearly from close up).
        let elevN = elevFine + d1 * 0.045
        let rockMix = smoothstepf(0.50, 0.74, elevN)
        let rockN = d1 + d2 * 0.3 + f2 * 0.45 + f3 * 0.2
        let rockCol = mix3(rockDark, rockLight, smoothstepf(-0.35, 0.4, rockN))
        col = mix3(col, rockCol, rockMix > 0.01 ? max(rockMix, 0.6) : 0)
        bare = max(bare, rockMix * 0.80)
        // Snow and ice on land are not painted here: they come and go (see `SnowCover`).

        // Fine grain.
        var grain: Float = 0.92
        grain += 0.11 * d1
        grain += 0.045 * d2
        grain += 0.080 * f1
        grain += 0.050 * f2
        grain += 0.022 * f3
        grain += 0.008 * f4
        col *= grain
        return (SIMD3<Float>(clampf(col.x, 0, 1), clampf(col.y, 0, 1), clampf(col.z, 0, 1)), 0.0, elevFine, bare, grain * patchShade)
    }

    // MARK: - Generation

    func generate() -> TerrainData {
        // The cloud/rain climate runs first, before biomes, terrain colours or
        // rivers are produced, so deserts and forests follow the actual rain.
        runClimate()

        let tw = TerrainData.texW
        let th = TerrainData.texH
        var surface = [UInt8](repeating: 0, count: tw * th * 4)
        var height = [UInt16](repeating: 0, count: tw * th)
        var ground = [UInt8](repeating: 0, count: tw * th * 2)

        // Rivers are computed first from the rainfall climate and the elevation
        // field (priority-flood + flow accumulation), then painted as smooth
        // channels into the albedo and handed to the civilisation layer.
        let rivers = computeRivers()
        let riverMask = rivers.mask

        let sinTable = (0..<tw).map { c -> Float in
            let lon = (-180.0 + (Float(c) + 0.5) / Float(tw) * 360.0) * .pi / 180
            return sinf(lon)
        }
        let cosTable = (0..<tw).map { c -> Float in
            let lon = (-180.0 + (Float(c) + 0.5) / Float(tw) * 360.0) * .pi / 180
            return cosf(lon)
        }

        // The per-texel painting is independent for every row, so the 4096 × 2048
        // surface is built in parallel across all cores.
        let sinT = sinTable, cosT = cosTable
        surface.withUnsafeMutableBufferPointer { sBuf in
            height.withUnsafeMutableBufferPointer { hBuf in
                ground.withUnsafeMutableBufferPointer { gBuf in
                DispatchQueue.concurrentPerform(iterations: th) { r in
                    let latDeg = 90.0 - (Float(r) + 0.5) / Float(th) * 180.0
                    let lat = latDeg * .pi / 180
                    let cl = cosf(lat)
                    let sy = sinf(lat)
                    let rowBase = r * tw
                    for c in 0..<tw {
                        let x = cl * sinT[c]
                        let z = cl * cosT[c]
                        let s = self.sample(x, sy, z, latDeg: latDeg)
                        let (col, waterMask, elevFine, bare, grain) = self.pixelColor(x: x, y: sy, z: z, latDeg: latDeg, s: s)
                        let idx = (rowBase + c) * 4
                        sBuf[idx + 0] = UInt8(clampf(col.x, 0, 1) * 255 + 0.5)
                        sBuf[idx + 1] = UInt8(clampf(col.y, 0, 1) * 255 + 0.5)
                        sBuf[idx + 2] = UInt8(clampf(col.z, 0, 1) * 255 + 0.5)
                        sBuf[idx + 3] = UInt8(clampf(waterMask, 0, 1) * 255 + 0.5)
                        hBuf[rowBase + c] = Float16(elevFine).bitPattern
                        gBuf[(rowBase + c) * 2] = UInt8(clampf(bare, 0, 1) * 255 + 0.5)
                        gBuf[(rowBase + c) * 2 + 1] = UInt8(clampf(grain * 0.5, 0, 1) * 255 + 0.5)
                    }
                }
                }
            }
        }

        // Paint the river network: narrow creeks stay dark teal, trunk rivers are
        // wider and lighter, blended over the terrain albedo with soft edges.
        riverMask.withUnsafeBufferPointer { mBuf in
            surface.withUnsafeMutableBufferPointer { sBuf in
                ground.withUnsafeMutableBufferPointer { gBuf in
                DispatchQueue.concurrentPerform(iterations: th) { r in
                    let rowBase = r * tw
                    for c in 0..<tw {
                        let i = rowBase + c
                        let a = mBuf[i]
                        if a <= 0.012 { continue }
                        let amount = smoothstepf(0.30, 0.92, a) * 0.92
                        let trunk = smoothstepf(0.62, 0.98, a)
                        let r = Float(0.100) + (Float(0.150) - Float(0.100)) * trunk
                        let g = Float(0.255) + (Float(0.350) - Float(0.255)) * trunk
                        let b = Float(0.300) + (Float(0.440) - Float(0.300)) * trunk
                        let o = i * 4
                        let r0 = Float(sBuf[o + 0]), g0 = Float(sBuf[o + 1]), b0 = Float(sBuf[o + 2])
                        sBuf[o + 0] = UInt8(clampf(r0 + (r * 255 - r0) * amount, 0, 255) + 0.5)
                        sBuf[o + 1] = UInt8(clampf(g0 + (g * 255 - g0) * amount, 0, 255) + 0.5)
                        sBuf[o + 2] = UInt8(clampf(b0 + (b * 255 - b0) * amount, 0, 255) + 0.5)
                        gBuf[i * 2] = max(gBuf[i * 2], UInt8(amount * 255))
                    }
                }
                }
            }
        }

        // Simulation grid.
        let gw = SimConst.W
        let gh = SimConst.H
        var gridElevation = [Float](repeating: 0, count: gw * gh)
        var gridOcean = [Float](repeating: 0, count: gw * gh)
        var gridMoisture = [Float](repeating: 0, count: gw * gh)
        var gridTemp = [Float](repeating: 0, count: gw * gh)
        var gridRainfall = [Float](repeating: 0, count: gw * gh)
        var gridCloud = [Float](repeating: 0, count: gw * gh)
        var gridBiome = [UInt8](repeating: 0, count: gw * gh)
        var landCount = 0
        for r in 0..<gh {
            let latDeg = 90.0 - (Float(r) + 0.5) / Float(gh) * 180.0
            let lat = latDeg * .pi / 180
            let cl = cosf(lat)
            let sy = sinf(lat)
            for c in 0..<gw {
                let lonDeg = -180.0 + (Float(c) + 0.5) / Float(gw) * 360.0
                let lon = lonDeg * .pi / 180
                let x = cl * sinf(lon)
                let z = cl * cosf(lon)
                let s = sample(x, sy, z, latDeg: latDeg)
                let i = r * gw + c
                gridElevation[i] = s.elev
                gridOcean[i] = s.biome.isWater ? 1 : 0
                gridMoisture[i] = s.moisture
                gridTemp[i] = s.temp
                gridRainfall[i] = max(0, s.rain / 2.4)
                gridCloud[i] = clampf(s.cloud, 0, 1)
                gridBiome[i] = s.biome.rawValue
                if !s.biome.isWater && s.biome != .seaIce { landCount += 1 }
            }
        }

        // Cosine-weighted land fraction (area-accurate).
        var landW: Float = 0
        var totalW: Float = 0
        for r in 0..<gh {
            let lat = (90.0 - (Float(r) + 0.5) / Float(gh) * 180.0) * .pi / 180
            let w = max(cosf(lat), 0.001)
            for c in 0..<gw {
                totalW += w
                if gridOcean[r * gw + c] < 0.5 && gridBiome[r * gw + c] != Biome.seaIce.rawValue {
                    landW += w
                }
            }
        }
        let lf = landW / max(totalW, 0.0001)
        return TerrainData(
            seed: seed,
            name: name,
            oceanFraction: 1 - lf,
            landFraction: lf,
            surface: surface,
            height: height,
            ground: ground,
            gridElevation: gridElevation,
            gridOcean: gridOcean,
            gridMoisture: gridMoisture,
            gridTemp: gridTemp,
            gridRainfall: gridRainfall,
            gridCloud: gridCloud,
            gridBiome: gridBiome,
            gridRiver: rivers.gridRiver,
            water: (0..<(tw * th)).map { surface[$0 * 4 + 3] > 127 ? 255 : UInt8(clampf(riverMask[$0], 0, 1) * 200) },
            drainage: rivers.drainage
        )
    }
}

/// Min-heap keyed by float, storing cell indices — used by the priority-flood.
private struct HydroHeap {
    private var keys: [Float] = []
    private var cells: [Int32] = []
    var isEmpty: Bool { keys.isEmpty }
    mutating func reserve(_ n: Int) { keys.reserveCapacity(n); cells.reserveCapacity(n) }

    @inline(__always) mutating func push(_ key: Float, _ cell: Int32) {
        keys.append(key); cells.append(cell)
        var i = keys.count - 1
        while i > 0 {
            let p = (i - 1) >> 1
            if keys[p] <= keys[i] { break }
            keys.swapAt(p, i); cells.swapAt(p, i)
            i = p
        }
    }

    @inline(__always) mutating func pop() -> (Float, Int32) {
        let k = keys[0], c = cells[0]
        let lastK = keys.removeLast(), lastC = cells.removeLast()
        if !keys.isEmpty {
            keys[0] = lastK; cells[0] = lastC
            var i = 0
            let count = keys.count
            while true {
                let l = 2 * i + 1, r = l + 1
                var m = i
                if l < count && keys[l] < keys[m] { m = l }
                if r < count && keys[r] < keys[m] { m = r }
                if m == i { break }
                keys.swapAt(i, m); cells.swapAt(i, m)
                i = m
            }
        }
        return (k, c)
    }
}
