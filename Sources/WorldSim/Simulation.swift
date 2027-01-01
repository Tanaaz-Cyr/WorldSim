import Foundation
import simd

enum SimConst {
    static let W = 256
    static let H = 128
    static let N = W * H
}

// MARK: - Atmosphere

struct GasState: Equatable {
    var co2: Double = 0.042      // percent by volume
    var ch4: Double = 0.0002     // percent by volume
    var h2o: Double = 0.45       // percent by volume (global vapour reservoir)

    static let o2: Double = 20.95
    static let ar: Double = 0.93
    static let refCO2: Double = 0.042
    static let refCH4: Double = 0.0002
    static let refH2O: Double = 0.45
    static let baseMolarMass: Double = 28.9213

    /// Nitrogen fills the remainder so the composition always totals 100 %.
    var n2: Double { max(0, 100.0 - GasState.o2 - GasState.ar - co2 - ch4 - h2o) }
    var total: Double { n2 + GasState.o2 + GasState.ar + co2 + ch4 + h2o }

    /// Simplified radiative forcing (W/m²) relative to the reference atmosphere.
    var forcing: Double {
        let fCO2 = 5.35 * log(max(co2, 1e-9) / GasState.refCO2)
        let fCH4 = 1.20 * log(max(ch4, 1e-12) / GasState.refCH4)
        let fH2O = 7.20 * log(max(h2o, 1e-9) / GasState.refH2O)
        return clampd(fCO2 + fCH4 + fH2O, -46.0, 60.0)
    }

    /// Equilibrium global mean surface temperature (°C).
    var equilibriumMeanC: Double { 14.5 + 0.52 * forcing }

    /// Multiplier on evaporation / precipitation efficiency. Dry atmospheres
    /// produce very little rain, moist ones supercharge the water cycle.
    var h2oFactor: Double { clampd(pow(max(h2o, 1e-9) / GasState.refH2O, 0.82), 0.012, 3.0) }

    var molarMass: Double {
        (n2 * 28.014 + GasState.o2 * 31.998 + GasState.ar * 39.948 + h2o * 18.015 + co2 * 44.010 + ch4 * 16.043) / 100.0
    }

    var densityFactor: Double { molarMass / GasState.baseMolarMass }
    var surfacePressureHPa: Double { 1013.25 * densityFactor }
}

// MARK: - Public data types

struct Cyclone {
    var lat: Float
    var lon: Float
    var radius: Float
    var intensity: Float
    var age: Float
    var maxAge: Float
    var phase: Float
    var rot: Float { lat >= 0 ? 1 : -1 }
}

enum WeatherCondition {
    case clear
    case partlyCloudy
    case cloudy
    case lightRain
    case rain
    case heavyRain
    case thunderstorm
    case snow
    case blizzard
    case cyclone

    var displayName: String {
        switch self {
        case .clear: return "Clear Skies"
        case .partlyCloudy: return "Partly Cloudy"
        case .cloudy: return "Overcast"
        case .lightRain: return "Light Rain"
        case .rain: return "Rain"
        case .heavyRain: return "Heavy Rain"
        case .thunderstorm: return "Thunderstorm"
        case .snow: return "Snow"
        case .blizzard: return "Blizzard"
        case .cyclone: return "Cyclonic Storm"
        }
    }

    var symbolName: String {
        switch self {
        case .clear: return "sun.max.fill"
        case .partlyCloudy: return "cloud.sun.fill"
        case .cloudy: return "cloud.fill"
        case .lightRain: return "cloud.drizzle.fill"
        case .rain: return "cloud.rain.fill"
        case .heavyRain: return "cloud.heavyrain.fill"
        case .thunderstorm: return "cloud.bolt.rain.fill"
        case .snow: return "cloud.snow.fill"
        case .blizzard: return "wind.snow"
        case .cyclone: return "hurricane"
        }
    }
}

struct RegionInfo {
    var lat: Double = 0
    var lon: Double = 0
    var biome: String = "Open Ocean"
    var condition: WeatherCondition = .clear
    var tempC: Double = 15
    var windSpeedMS: Double = 0
    var windDirDeg: Double = 0
    var humidityPct: Double = 60
    var precipMM: Double = 0
    var pressureHPa: Double = 1013
    var cloudPct: Double = 0
    var stormIntensity: Double = 0
    /// Local mean solar time at the selected longitude, in seconds after local midnight.
    var localSeconds: Double = 0
    /// Local calendar day (day 1 starts at 00:00 UTC on the sim's first day).
    var localDay: Int = 1
    var solarElevationDeg: Double = 0
    var isNight: Bool = false
    /// Ground elevation of the selected cell above sea level, in metres
    /// (0 on open water).
    var altitudeM: Double = 0
    var isWater: Bool = false
    /// Terrain biome of the selected cell (drives the surroundings of the city map).
    var biomeType: Biome = .grassland
}

struct RegionMonthSummary: Identifiable {
    let id: Int
    let name: String
    let maxTempC: Double
    let minTempC: Double
    let avgTempC: Double
    let rainMM: Double
    let rainyDays: Int
    let cloudyDays: Int
    let clearDays: Int
}

struct RegionYearSummary {
    let lat: Double
    let lon: Double
    let biome: String
    let isWater: Bool
    let altitudeM: Double
    let annualMaxTempC: Double
    let annualMinTempC: Double
    let annualAvgTempC: Double
    let totalRainMM: Double
    let totalRainyDays: Int
    let totalCloudyDays: Int
    let totalClearDays: Int
    let months: [RegionMonthSummary]
}

struct GlobalStats {
    var meanTempC: Double = 14.5
    var targetTempC: Double = 14.5
    var anomalyC: Double = 0
    var pressureHPa: Double = 1013
    var meanWindMS: Double = 8
    var cloudPct: Double = 50
    var rainPct: Double = 10
    var stormCount: Int = 0
    var simDays: Double = 0
    var seasonName: String = "N. Summer"
    var forcing: Double = 0
}

// MARK: - Simulation

final class WeatherSimulation {
    let W = SimConst.W
    let H = SimConst.H
    let N = SimConst.N

    // Precomputed grid geometry.
    private let cellLatDeg: Float
    private let cellLonDeg: Float
    private let rowLat: [Float]
    private let rowLon: [Float]
    private let rowSinLat: [Float]
    private let rowCosLat: [Float]
    private let colSinLon: [Float]
    private let colCosLon: [Float]
    private let areaW: [Float]
    /// Earth-like sea-level zonal annual-mean temperature anomaly (°C), zero
    /// area-weighted mean. The gas equilibrium mean is added at runtime.
    private var zonalTempProfile: [Float] = []
    /// Seasonal temperature amplitude (signed by hemisphere) for land before
    /// the land/ocean and aridity modifiers.
    private var zonalSeasonAmp: [Float] = []
    /// Static climate baseline per cell (zonal profile + elevation lapse),
    /// centred to zero area-weighted mean so the global mean stays at the
    /// greenhouse equilibrium temperature.
    private var staticClimateField: [Float] = []

    // Static geography.
    private(set) var elevation: [Float]
    private(set) var ocean: [Float]
    private(set) var terrainTemp: [Float]
    private(set) var terrainRain: [Float]
    private(set) var terrainCloud: [Float]
    private(set) var terrainMoisture: [Float]
    private(set) var moisture: [Float]
    private(set) var biome: [UInt8]
    /// Static river influence per cell (0 = none, up to 1 on major rivers).
    private(set) var river: [Float]
    /// Snow on the ground and its meltwater in the rivers.
    private(set) var snow: SnowCover?
    /// Fine water map of the world (see `TerrainData.water`).
    var waterMap: [UInt8] = []

    // Dynamic fields.
    private(set) var temp: [Float]
    private(set) var q: [Float]
    private(set) var cloud: [Float]
    /// Finite cloud-water reservoir (condensed water carried by clouds).
    /// Clouds rain from this budget; when it is spent, downwind regions stay dry.
    private(set) var cloudWater: [Float]
    private(set) var rain: [Float]
    private(set) var soil: [Float]
    private(set) var instab: [Float]
    // Slow real-time ecology / patches (years timescale): actual plant-available
    // wetness, lushness for rendering, accumulated drought in years, and dryness
    // (0 lush .. 1 desert) used by cloud/rain physics and the terrain shader.
    private(set) var wetness: [Float]
    private(set) var greenness: [Float]
    private(set) var droughtYears: [Float]
    private(set) var aridity: [Float]
    private(set) var ecoRainAvg: [Float]
    private var ecologyAccumDays: Float = 0
    private(set) var u: [Float]
    private(set) var v: [Float]
    private(set) var pressure: [Float]
    private var onshoreU: [Float]
    private var onshoreV: [Float]

    // Storm overlays on the simulation grid.
    private(set) var stormCloud: [Float]
    private(set) var stormRain: [Float]
    private(set) var stormInt: [Float]

    // Advection scratch buffers.
    private var adT: [Float]
    private var adQ: [Float]
    private var adCloud: [Float]
    private var adRain: [Float]
    private var adSoil: [Float]
    private var adCW: [Float]

    private var meanT: Float = 14.5
    private var meanQ: Float = 0.6
    /// Climatological global mean humidity (captured when the world loads) and the
    /// water-vapour factor at that time; anchors the atmospheric moisture inventory.
    private var meanQTarget: Float = 0.52
    private var meanQWetTarget: Float = 0.60
    private var hfAtLoad: Float = 1.0
    private var rng = SplitMix64(seed: 1)

    var gases = GasState()
    /// Optional civilisation layer, advanced in lockstep with the weather clock.
    weak var civilization: CivilizationSimulation?
    private(set) var storms: [Cyclone] = []

    // MARK: Time
    //
    // The simulation clock is literal real time at 1x (one simulated second per
    // real second), with 8x and 16x multipliers, Day/s (86,400x) and Year/s
    // (365.2425 days per second). simSeconds is measured from 00:00 UTC on day 1.
    // Local time at a longitude is simSeconds + lon/15h.
    static let startUTCHour: Double = 15.8       // 15:48 UTC on day 1
    static let startDayOfYear: Float = 150.0     // early northern summer
    /// Calendar spans for the +1 month and +1 year jump buttons (same year as the civil calendar).
    static let daysPerYear: Double = 365.2425
    static let daysPerMonth: Double = 365.2425 / 12.0
    private(set) var simSeconds: Double = WeatherSimulation.startUTCHour * 3600.0
    private(set) var declinationRad: Float = 0
    var sunLonDeg: Float = -57.0
    var worldSeed: UInt64 = 0

    /// Elapsed simulated days since the start of day 1 UTC.
    var simDays: Float { Float(simSeconds / 86400.0) }
    /// Day of year used for seasonal insolation.
    var dayOfYear: Float { WeatherSimulation.startDayOfYear + simDays }

    // Physically paced flow scales. Clouds and rain ride the upper-level flow
    // (2.5x the surface wind); heat and moisture mix with the surface flow.
    // With real wind speeds this means a storm drifts a few degrees per day and
    // clouds move visibly at Day/s (one simulated day per second).
    private let cloudFlowScale: Float = ClimateModel.atmoFlowScale
    private let thermalFlowScale: Float = 1.0
    private let stormSteerScale: Float = 1.3

    // Process timescales in simulated days.
    private let hydroScale: Float = 1.0
    private let tauCloud: Float = 0.30
    private let tauRain: Float = 0.09
    private let tauSoil: Float = 2.0
    private let tauTempLand: Float = 0.15
    private let tauTempOcean: Float = 0.80
    /// Largest simulated-time step used internally when integrating the model.
    /// Larger advances (Day/s frames, +1h jumps) are split into substeps.
    private let maxSubstepSeconds: Double = 300.0

    init() {
        let w = SimConst.W
        let h = SimConst.H
        let n = SimConst.N
        cellLatDeg = 180.0 / Float(h)
        cellLonDeg = 360.0 / Float(w)

        var rl = [Float](repeating: 0, count: h)
        var rsin = [Float](repeating: 0, count: h)
        var rcos = [Float](repeating: 0, count: h)
        var aw = [Float](repeating: 0, count: h)
        var csin = [Float](repeating: 0, count: w)
        var ccos = [Float](repeating: 0, count: w)
        var rlon = [Float](repeating: 0, count: w)
        for r in 0..<h {
            let latDeg = 90.0 - (Float(r) + 0.5) * (180.0 / Float(h))
            let lat = latDeg * .pi / 180
            rl[r] = latDeg
            rsin[r] = sinf(lat)
            rcos[r] = cosf(lat)
            aw[r] = max(cosf(lat), 0.0005)
        }
        for c in 0..<w {
            let lonDeg = -180.0 + (Float(c) + 0.5) * (360.0 / Float(w))
            let lon = lonDeg * .pi / 180
            rlon[c] = lonDeg
            csin[c] = sinf(lon)
            ccos[c] = cosf(lon)
        }
        rowLat = rl
        rowLon = rlon
        rowSinLat = rsin
        rowCosLat = rcos
        colSinLon = csin
        colCosLon = ccos
        areaW = aw

        elevation = [Float](repeating: 0, count: n)
        ocean = [Float](repeating: 0, count: n)
        terrainTemp = [Float](repeating: 15, count: n)
        terrainRain = [Float](repeating: 0.03, count: n)
        terrainCloud = [Float](repeating: 0.5, count: n)
        terrainMoisture = [Float](repeating: 0.5, count: n)
        moisture = [Float](repeating: 0.5, count: n)
        biome = [UInt8](repeating: 0, count: n)
        river = [Float](repeating: 0, count: n)

        temp = [Float](repeating: 15, count: n)
        q = [Float](repeating: 0.6, count: n)
        cloud = [Float](repeating: 0.3, count: n)
        cloudWater = [Float](repeating: 0.1, count: n)
        rain = [Float](repeating: 0, count: n)
        soil = [Float](repeating: 0.4, count: n)
        instab = [Float](repeating: 0, count: n)
        wetness = [Float](repeating: 0.5, count: n)
        greenness = [Float](repeating: 0, count: n)
        droughtYears = [Float](repeating: 0, count: n)
        aridity = [Float](repeating: 0, count: n)
        ecoRainAvg = [Float](repeating: 0.03, count: n)
        u = [Float](repeating: 0, count: n)
        v = [Float](repeating: 0, count: n)
        pressure = [Float](repeating: 1013, count: n)
        onshoreU = [Float](repeating: 0, count: n)
        onshoreV = [Float](repeating: 0, count: n)
        stormCloud = [Float](repeating: 0, count: n)
        stormRain = [Float](repeating: 0, count: n)
        stormInt = [Float](repeating: 0, count: n)
        adT = [Float](repeating: 0, count: n)
        adQ = [Float](repeating: 0, count: n)
        adCloud = [Float](repeating: 0, count: n)
        adRain = [Float](repeating: 0, count: n)
        adSoil = [Float](repeating: 0, count: n)
        adCW = [Float](repeating: 0, count: n)

        // Earth-like zonal annual-mean sea-level temperature: ~27 °C at the
        // equator, ~20 °C at 30°, ~10 °C at 45°, ~0 °C at 60°, about -25 °C near
        // the poles. Normalised to zero area-weighted mean so the atmosphere's
        // global mean remains the gas equilibrium temperature (14.5 °C default).
        var z = [Float](repeating: 0, count: h)
        var zm: Float = 0
        var zw: Float = 0
        for r in 0..<h {
            let latDeg = rl[r]
            z[r] = 27.0 - 0.00815 * latDeg * latDeg
            zm += aw[r] * z[r]
            zw += aw[r]
        }
        let zMean = zm / max(zw, 0.0001)
        zonalTempProfile = z.map { $0 - zMean }
        // Seasonal amplitude grows toward the poles: small in the tropics,
        // ~9-11 °C at 30°, ~12-14 °C in mid/high-latitude continental interiors.
        // Signed so northern summer is warm and southern summer is opposite.
        zonalSeasonAmp = (0..<h).map { r in
            let absLat = abs(rl[r])
            let amp = 15.0 * (1.0 - expf(-powf(absLat / 30.0, 1.8)))
            return rl[r] >= 0 ? amp : -amp
        }
        staticClimateField = [Float](repeating: 0, count: n)
    }

    // MARK: Helpers

    @inline(__always) private func wrapLon(_ lon: Float) -> Float {
        var x = lon
        while x > 180 { x -= 360 }
        while x < -180 { x += 360 }
        return x
    }

    @inline(__always) private func wrapLonDelta(_ d: Float) -> Float {
        var x = d
        while x > 180 { x -= 360 }
        while x < -180 { x += 360 }
        return x
    }

    /// Recomputes the subsolar longitude and solar declination from the clock.
    private func updateSolarPosition() {
        let utcHours = (simSeconds / 3600.0).truncatingRemainder(dividingBy: 24.0)
        sunLonDeg = wrapLon(Float(180.0 - 15.0 * utcHours))
        let doy = Double(dayOfYear).truncatingRemainder(dividingBy: 365.0)
        let seasonAngle = 2.0 * Double.pi * (doy - 80.0) / 365.0
        declinationRad = Float(23.44 * Double.pi / 180.0 * sin(seasonAngle))
    }

    /// Local mean solar time at a longitude: UTC plus 4 minutes per degree east.
    func localTime(forLon lonDeg: Double) -> (seconds: Double, day: Int) {
        let raw = simSeconds + lonDeg * 240.0
        let dayIndex = floor(raw / 86400.0)
        var seconds = raw - dayIndex * 86400.0
        if seconds < 0 { seconds += 86400.0 }
        if seconds >= 86400.0 { seconds -= 86400.0 }
        return (seconds, Int(dayIndex) + 1)
    }

    @inline(__always) private func bgZonalWind(latDeg: Float) -> Float {
        ClimateModel.zonalWind(latDeg)
    }

    @inline(__always) private func bgMeridionalWind(latDeg: Float) -> Float {
        ClimateModel.meridionalWind(latDeg)
    }

    @inline(__always) private func cellIndex(latDeg: Float, lonDeg: Float) -> Int {
        let r = min(max(Int((90.0 - latDeg) / cellLatDeg), 0), H - 1)
        let cf = (lonDeg + 180.0) / cellLonDeg
        let c = ((Int(floorf(cf)) % W) + W) % W
        return r * W + c
    }

    @inline(__always) private func cellLat(_ idx: Int) -> Float {
        rowLat[idx / W]
    }

    @inline(__always) private func cellLon(_ idx: Int) -> Float {
        rowLon[idx % W]
    }

    @inline(__always) private func sampleWrap(_ a: [Float], _ rf: Float, _ cf: Float) -> Float {
        let r0f = floorf(rf)
        let fr = rf - r0f
        let r0 = min(max(Int(r0f), 0), H - 1)
        let r1 = min(max(Int(r0f) + 1, 0), H - 1)
        let c0f = floorf(cf)
        let fc = cf - c0f
        let c0 = ((Int(c0f) % W) + W) % W
        let c1 = (c0 + 1) % W
        let i00 = r0 * W + c0
        let i01 = r0 * W + c1
        let i10 = r1 * W + c0
        let i11 = r1 * W + c1
        let top = a[i00] + (a[i01] - a[i00]) * fc
        let bot = a[i10] + (a[i11] - a[i10]) * fc
        return top + (bot - top) * fr
    }

    /// Daily-mean top-of-atmosphere insolation (in units of the solar constant,
    /// i.e. the sine of solar elevation averaged over 24 hours) at a latitude.
    @inline(__always)
    private func dailyMeanInsolation(sinL: Float, cosL: Float, sinDec: Float, cosDec: Float, tanDec: Float) -> Float {
        let tanProd = -(sinL / cosL) * tanDec
        if tanProd >= 1 { return 0 }
        if tanProd <= -1 { return sinL * sinDec }
        let h0 = acosf(tanProd)
        return (h0 * sinL * sinDec + cosL * cosDec * sinf(h0)) / .pi
    }

    // MARK: Loading a world

    func load(terrain: TerrainData) {
        elevation = terrain.gridElevation
        ocean = terrain.gridOcean
        let onshore = ClimateModel.buildOnshoreWind(ocean: ocean, w: W, h: H)
        onshoreU = onshore.u
        onshoreV = onshore.v
        terrainTemp = terrain.gridTemp
        terrainRain = terrain.gridRainfall
        terrainCloud = terrain.gridCloud
        terrainMoisture = terrain.gridMoisture
        moisture = terrain.gridMoisture
        biome = terrain.gridBiome
        river = terrain.gridRiver
        waterMap = terrain.water
        worldSeed = terrain.seed
        rng = SplitMix64(seed: terrain.seed ^ 0x5EED_1234_ABCD_9876)
        simSeconds = WeatherSimulation.startUTCHour * 3600.0
        systems = nil; systemsDay = nil; seen = []; limitsFor.day = -1e9
        updateSolarPosition()
        storms.removeAll()

        let tMean = Float(gases.equilibriumMeanC)
        let hf = Float(clampd(gases.h2oFactor, 0.05, 1.6))
        let phase1 = rng.range(0, 6.28)
        let phase2 = rng.range(0, 6.28)
        let phase3 = rng.range(0, 6.28)
        let doy = WeatherSimulation.startDayOfYear
        // Seasonal temperature lags the solstice: ~25 days over land, ~45 days
        // over the ocean (thermal inertia).
        let seasonLand = sinf(2 * .pi * (doy - 105.0) / 365.0)
        let seasonOcean = sinf(2 * .pi * (doy - 125.0) / 365.0)
        // Daily temperature lags noon by ~3 hours (peak mid-afternoon).
        let sunLonThermalRad = (sunLonDeg + 45.0) * .pi / 180
        let cosSunT = cosf(sunLonThermalRad)
        let sinSunT = sinf(sunLonThermalRad)
        let sinDec = sinf(declinationRad)
        let cosDec = cosf(declinationRad)
        let tanDec = sinDec / max(cosDec, 0.0001)

        // Static climate baseline: Earth-like zonal annual temperature profile
        // minus elevation lapse (~6.5 °C per 1000 m; normalized elevation 1 =
        // 3000 m → 19.5 °C), centred to zero area-weighted mean.
        staticClimateField = [Float](repeating: 0, count: N)
        var staticMean: Float = 0
        var staticWeight: Float = 0
        for r in 0..<H {
            let w = areaW[r]
            let base = r * W
            staticWeight += w * Float(W)
            for c in 0..<W {
                let i = base + c
                let el = max(0, elevation[i])
                let sc = zonalTempProfile[r] - 19.5 * el
                staticClimateField[i] = sc
                staticMean += w * sc
            }
        }
        let staticOffset = staticMean / max(staticWeight, 0.0001)
        for i in 0..<N { staticClimateField[i] -= staticOffset }

        for r in 0..<H {
            let lat = rowLat[r]
            let latR = lat * .pi / 180
            let sinL = rowSinLat[r]
            let cosLGeo = max(rowCosLat[r], 0.05)
            let cosL = max(rowCosLat[r], 0.18)
            let dailyMean = dailyMeanInsolation(sinL: sinL, cosL: cosLGeo, sinDec: sinDec, cosDec: cosDec, tanDec: tanDec)
            let insolNoon = max(0, sinL * sinDec + cosLGeo * cosDec)
            let insolMid = max(0, sinL * sinDec - cosLGeo * cosDec)
            let insolRange = max(0.05, insolNoon - insolMid)
            let absLat = abs(lat)
            let itcz = expf(-powf((absLat - 6) / 12, 2))
            let subtrop = expf(-powf((absLat - 27) / 11, 2))
            let midlat = expf(-powf((absLat - 50) / 15, 2))
            for c in 0..<W {
                let i = r * W + c
                let lon = rowLon[c]
                let oc = ocean[i]
                let isDesert = (Biome(rawValue: biome[i]) ?? .ocean) == .desert
                let arid = oc > 0.5 ? 0.0 : (isDesert ? 1.0 : (1.0 - smoothstepf(0.14, 0.42, moisture[i])))
                let landAmpFactor: Float = oc > 0.5 ? 0.42 : (0.85 + 0.35 * arid)
                let season = zonalSeasonAmp[r] * landAmpFactor * (oc > 0.5 ? seasonOcean : seasonLand)
                let cosHourT = colCosLon[c] * cosSunT + colSinLon[c] * sinSunT
                let insolT = max(0, sinL * sinDec + cosLGeo * cosDec * cosHourT)
                let dtr: Float = oc > 0.5 ? 1.8 : (7.5 + 9.5 * arid)
                let diurnal = (dtr / insolRange) * (insolT - dailyMean)
                let t = tMean + staticClimateField[i] + season + diurnal
                    + 0.5 * sinf(lon * .pi / 180 * 3 + phase1) * cosL
                temp[i] = t

                let wave = 0.06 * sinf(lon * .pi / 180 * 2.0 + latR * 1.5 + phase2)
                    + 0.04 * sinf(lon * .pi / 180 * 3.0 - latR * 2.2 + phase3)
                // Start from the climate pass that generated this world: humid
                // ocean/forest air, dry desert air, and a modest cloud-water
                // reservoir so weather begins in the same state as the biomes.
                let qq = oc > 0.5 ? clampf(0.78 + wave * 0.4, 0.5, 0.98)
                    : clampf(0.26 + 0.58 * moisture[i] + wave * 0.3, 0.10, 0.95)
                q[i] = qq * clampf(hf, 0.15, 1.5)
                let cwInit = oc > 0.5
                    ? clampf(0.18 + 0.18 * smoothstepf(0.25, 0.75, moisture[i]), 0, 0.55)
                    : clampf(0.30 * smoothstepf(0.18, 0.62, moisture[i]), 0, 0.45)
                cloudWater[i] = cwInit
                cloud[i] = smoothstepf(0.035, 0.34, cwInit)
                rain[i] = 0
                soil[i] = oc > 0.5 ? 0 : clampf(moisture[i] * 0.78 + 0.04, 0.05, 0.95)
                instab[i] = clampf((t - 12) / 18, 0, 1.0) * qq * 0.7
            }
        }

        // Start with a global mean temperature at the atmospheric equilibrium
        // rather than an arbitrary diurnal land-distribution offset.
        var meanInit: Float = 0
        var wsum: Float = 0
        for r in 0..<H {
            let w = areaW[r]
            let base = r * W
            for c in 0..<W { meanInit += w * temp[base + c] }
            wsum += w * Float(W)
        }
        let bias = tMean - meanInit / max(wsum, 0.0001)
        for i in 0..<N { temp[i] += bias }

        initializeEcology()
        ecologyAccumDays = 0
        spawnInitialStorms()
        fillStormOverlays()
        computeGlobalMeans()
        meanQTarget = meanQ
        meanQWetTarget = weightedHumidityMean()
        hfAtLoad = max(Float(gases.h2oFactor), 0.05)
        computePressure()
        computeWinds()
        snow = SnowCover(w: W, h: H, ocean: ocean, elevation: elevation, runoff: terrainRain.map { max(0.05, $0 * 12 * 0.35) }, net: terrain.drainage)
        settleSnow()
    }

    // MARK: Storms

    private func spawnInitialStorms() {
        let tMean = gases.equilibriumMeanC
        let desired = tMean < 4.0 ? 0 : (tMean < 10.0 ? 2 : 3)
        guard desired > 0 else { return }
        var attempts = 0
        while storms.count < desired && attempts < 500 {
            attempts += 1
            let visible = attempts < 260
            let lat = rng.range(-30, 30)
            let lon = visible ? rng.range(-78, 72) : rng.range(-180, 180)
            let idx = cellIndex(latDeg: lat, lonDeg: lon)
            guard ocean[idx] > 0.5, temp[idx] > 20.0, q[idx] > 0.50 else { continue }
            var tooClose = false
            for s in storms {
                let dx = wrapLonDelta(lon - s.lon) * cosf(lat * .pi / 180)
                let dy = lat - s.lat
                if sqrtf(dx * dx + dy * dy) < 21.0 {
                    tooClose = true
                    break
                }
            }
            if tooClose { continue }
            let maxAge = rng.range(9.0, 15.0)
            storms.append(Cyclone(
                lat: lat,
                lon: lon,
                radius: rng.range(8.2, 11.8),
                intensity: rng.range(0.62, 0.92),
                age: 0.12 * maxAge,
                maxAge: maxAge,
                phase: rng.range(0, 6.28)
            ))
        }
    }

    private func updateStorms(dt: Float) {
        guard dt > 0 else { return }

        // 1. Move and intensify / decay existing storms.
        for idx in storms.indices {
            var s = storms[idx]
            s.age += dt
            let lat = s.lat
            let cosLat = max(cosf(lat * .pi / 180), 0.25)
            let hemi: Float = lat >= 0 ? 1 : -1

            let steerScale = stormSteerScale
            let steerU = bgZonalWind(latDeg: lat) * 0.84 + 0.9 * sinf(s.lon * .pi / 180 * 5.0 + s.age * 0.35 + s.phase)
            let steerV = hemi * (0.55 + 0.85 * smoothstepf(4, 24, abs(lat))) + 0.75 * sinf(s.lon * .pi / 180 * 6.5 + s.phase * 2.0)
            s.lon = wrapLon(s.lon + steerU * 0.778 / cosLat * steerScale * dt)
            s.lat = clampf(s.lat + steerV * 0.778 * steerScale * dt, -66, 66)

            let cell = cellIndex(latDeg: s.lat, lonDeg: s.lon)
            let t = temp[cell]
            let qq = q[cell]
            let oc = ocean[cell]
            let warm = clampf((t - 20.0) / 12.0, 0, 1.2)
            let wet = clampf((qq - 0.45) / 0.40, 0, 1)

            if oc > 0.5 {
                let cap = clampf(0.42 + 0.56 * warm + 0.22 * wet, 0.35, 1.18)
                    * (0.80 + 0.20 * min(Float(gases.h2oFactor), 1.8))
                let growth = 0.60 * warm * (0.35 + 0.65 * wet) * (0.5 + 0.5 * min(Float(gases.h2oFactor), 2.0)) + 0.07
                s.intensity += growth * clampf(cap - s.intensity, 0, 1) * dt * 1.25
                s.intensity = min(s.intensity, cap)
            } else {
                s.intensity -= 0.42 * dt
            }
            if abs(s.lat) > 50 {
                s.intensity -= 0.12 * (abs(s.lat) - 50) / 14 * dt
            }
            if s.age > s.maxAge - 2.0 {
                s.intensity -= 0.20 * (s.age - (s.maxAge - 2.0)) * dt
            }
            s.intensity = clampf(s.intensity, 0, 1.25)
            storms[idx] = s
        }
        storms.removeAll { $0.intensity < 0.10 || $0.age >= $0.maxAge || abs($0.lat) >= 65.5 }

        // 2. Spawn new storms when the climate can support more than currently exist.
        let targetMean = gases.equilibriumMeanC
        let hf = gases.h2oFactor
        let expected = clampf(
            Float(2.2 + 7.2 * clampd((targetMean - 12.0) / 22.0, 0, 1.4) + 2.0 * clampd(hf - 1.0, 0, 2.0))
                * Float(clampd(0.22 + 0.78 * hf, 0.08, 1.25)),
            0.5, 10.0
        )
        if Float(storms.count) < expected && storms.count < 12 {
            let deficit = expected - Float(storms.count)
            let p = min(0.30, dt * 0.95 * deficit + (storms.isEmpty ? dt * 2.5 : 0))
            if rng.nextFloat() < p, let cand = findSpawnCandidate() {
                let maxAge = rng.range(8.0, 15.0)
                storms.append(Cyclone(
                    lat: cand.lat,
                    lon: cand.lon,
                    radius: rng.range(8.0, 12.2),
                    intensity: 0.28,
                    age: 0,
                    maxAge: maxAge,
                    phase: rng.range(0, 6.28)
                ))
            }
        }
    }

    private func findSpawnCandidate() -> (lat: Float, lon: Float)? {
        for _ in 0..<70 {
            let lat = rng.range(-38, 38)
            let lon = rng.range(-180, 180)
            let idx = cellIndex(latDeg: lat, lonDeg: lon)
            guard ocean[idx] > 0.5, temp[idx] > 21.0, q[idx] > 0.50 else { continue }
            var tooClose = false
            for s in storms {
                let dx = wrapLonDelta(lon - s.lon) * cosf(lat * .pi / 180)
                let dy = lat - s.lat
                if sqrtf(dx * dx + dy * dy) < s.radius * 1.7 + 9.0 {
                    tooClose = true
                    break
                }
            }
            if !tooClose { return (lat, lon) }
        }
        return nil
    }

    private func fillStormOverlays() {
        for i in 0..<N {
            stormCloud[i] = 0
            stormRain[i] = 0
            stormInt[i] = 0
        }
        for s in storms {
            let cosS = max(cosf(s.lat * .pi / 180), 0.20)
            let reach = s.radius * 2.5
            let rMin = max(0, Int((90.0 - (s.lat + reach)) / cellLatDeg))
            let rMax = min(H - 1, Int((90.0 - (s.lat - reach)) / cellLatDeg))
            let dLon = min(90.0, reach / cosS)
            let cMin = Int(floorf((s.lon - dLon + 180.0) / cellLonDeg))
            let cMax = Int(ceilf((s.lon + dLon + 180.0) / cellLonDeg))
            let rot = s.rot
            let logPhase = s.phase
            for rr in rMin...rMax {
                let lat = rowLat[rr]
                let dy = lat - s.lat
                for ccU in cMin...cMax {
                    let cc = ((ccU % W) + W) % W
                    let dx = wrapLonDelta(rowLon[cc] - s.lon) * cosS
                    let rad = sqrtf(dx * dx + dy * dy) / s.radius
                    if rad > 2.5 { continue }
                    let idx = rr * W + cc
                    let ang = atan2f(dy, dx)
                    let spiralArg = 2.0 * ang - rot * (5.2 * logf(rad + 0.16) + logPhase)
                    let band = 0.5 + 0.5 * sinf(spiralArg)
                    let env = 1.0 - smoothstepf(1.0, 2.4, rad)
                    let eye = smoothstepf(0.055, 0.20, rad)
                    let core = expf(-rad * rad / 0.42)
                    let c = s.intensity * env * (0.70 * core * eye + 0.45 * powf(band, 1.4) * eye * smoothstepf(0.10, 0.45, rad) + 0.20 * eye)
                    let ra = s.intensity * env * eye * expf(-rad * rad / 1.15) * (0.50 + 0.50 * band)
                    let si = s.intensity * env * (0.40 + 0.60 * expf(-rad * rad / 1.0))
                    if c > stormCloud[idx] { stormCloud[idx] = c }
                    let raSafe = biome[idx] == Biome.desert.rawValue ? 0 : ra
                    if raSafe > stormRain[idx] { stormRain[idx] = raSafe }
                    if si > stormInt[idx] { stormInt[idx] = si }
                }
            }
        }
    }

    // MARK: Diagnostics / dynamics

    private func computeGlobalMeans() {
        var st: Float = 0
        var sq: Float = 0
        var sw: Float = 0
        for r in 0..<H {
            let w = areaW[r]
            let base = r * W
            for c in 0..<W {
                st += w * temp[base + c]
                sq += w * q[base + c]
            }
            sw += w * Float(W)
        }
        meanT = st / max(sw, 0.0001)
        meanQ = sq / max(sw, 0.0001)
    }

    private func computePressure() {
        let base = Float(gases.surfacePressureHPa)
        for i in 0..<N {
            pressure[i] = base - 0.62 * (temp[i] - meanT) - 1.2 * (q[i] - meanQ)
        }
    }

    private func computeWinds() {
        let tTarget = Float(gases.equilibriumMeanC)
        let circScale = clampf(1.00 + 0.024 * (tTarget - 14.5), 0.55, 1.7)
        let geoK: Float = 0.0
        let gamma: Float = 0.22
        let g2 = gamma * gamma

        for r in 0..<H {
            let bg = bgZonalWind(latDeg: rowLat[r]) * circScale
            let bm = bgMeridionalWind(latDeg: rowLat[r]) * circScale
            let sinL = rowSinLat[r]
            let cosL = max(rowCosLat[r], 0.16)
            let dxM = 111320.0 * cellLonDeg * max(cosL, 0.15)
            let dyM = 111320.0 * cellLatDeg
            let denom = sinL * sinL + g2
            let nRow = max(r - 1, 0) * W
            let sRow = min(r + 1, H - 1) * W
            let base = r * W
            for c in 0..<W {
                let i = base + c
                let wI = c == 0 ? i + W - 1 : i - 1
                let eI = c == W - 1 ? i - W + 1 : i + 1
                let nI = nRow + c
                let sI = sRow + c
                let dpdx = (pressure[eI] - pressure[wI]) * 0.5
                let dpdy = (pressure[nI] - pressure[sI]) * 0.5
                // Friction-regularised geostrophic balance: pressure gradients are
                // in hPa per grid cell, so geoK folds in the constant unit factors.
                let uA = -geoK * (sinL * dpdy + gamma * dpdx / cosL) / denom
                let vA = geoK * (sinL * dpdx / cosL - gamma * dpdy) / denom
                var uu = bg + onshoreU[i] + clampf(uA, -38, 38)
                var vv = bm + onshoreV[i] + clampf(vA, -32, 32)
                // Mountains slow and deflect the low-level flow.
                let gx = (elevation[eI] - elevation[wI]) * 0.5 * 3000.0 / dxM
                let gy = (elevation[nI] - elevation[sI]) * 0.5 * 3000.0 / dyM
                ClimateModel.deflectWind(u: &uu, v: &vv, gradEast: gx, gradNorth: gy)
                u[i] = uu
                v[i] = vv
            }
        }
        addStormWinds()
    }

    private func addStormWinds() {
        for s in storms {
            let cosS = max(cosf(s.lat * .pi / 180), 0.20)
            let reach = s.radius * 2.4
            let rMin = max(0, Int((90.0 - (s.lat + reach)) / cellLatDeg))
            let rMax = min(H - 1, Int((90.0 - (s.lat - reach)) / cellLatDeg))
            let dLon = min(90.0, reach / cosS)
            let cStart = Int(floorf((s.lon - dLon + 180.0) / cellLonDeg))
            let cEnd = Int(ceilf((s.lon + dLon + 180.0) / cellLonDeg))
            let rot = s.rot
            let vmax = 46.0 * s.intensity
            for rr in rMin...rMax {
                let lat = rowLat[rr]
                let dy = lat - s.lat
                for ccU in cStart...cEnd {
                    let cc = ((ccU % W) + W) % W
                    let dx = wrapLonDelta(rowLon[cc] - s.lon) * cosS
                    let rad = sqrtf(dx * dx + dy * dy) / s.radius
                    if rad > 2.45 || rad < 0.001 { continue }
                    let profile = (rad / 0.55) * expf(1.0 - rad / 0.55)
                    let fade = smoothstepf(2.5, 1.5, rad)
                    let vt = vmax * profile * fade
                    let idx = rr * W + cc
                    u[idx] += vt * (-dy / (rad * s.radius) * rot - 0.22 * dx / (rad * s.radius))
                    v[idx] += vt * (dx / (rad * s.radius) * rot - 0.22 * dy / (rad * s.radius))
                }
            }
        }
    }

    // MARK: Time integration

    /// Advance the model. `speed` is the user-selected time multiplier, from 1 (real time) to a year per second.
    /// The clock, the sun, the weather, plant life and the nations all move on by exactly the same span.
    func advance(realDt: Double, speed: Double) -> Bool {
        let days = min(max(realDt, 0), 0.25) * max(speed, 0) / 86400
        guard days > 0 else { return false }
        simSeconds += days * 86400
        updateSolarPosition()
        // Steps of up to three hours while that can be kept up with. In a month or a year a second the air is carried the
        // full way in a few long strides, and settles at the end of each: it forgets what it was like within a day.
        let n = min(2, max(1, Int((days / 0.12).rounded(.up)))), dayless = speed > SimClock.dayless
        for _ in 0..<n { stepWeather(dt: Float(days / Double(n)), dailyMeanOnly: dayless) }
        // What is seen of weather that changes from frame to frame is the average of the last third of a second.
        passSystems(days: days, longest: dayless ? realDt * 3 : .infinity)
        exposure = dayless ? 1 - expf(-Float(realDt) / 0.35) : 1
        passSnow(days: days, live: !dayless)
        stormsSeen = Float(min(1, max(0, 1.35 - speed / 86400 / 30)))
        advanceEcology(days: Float(days))
        civilization?.advance(dtDays: days, weather: self)
        return true
    }
    /// Snow falls, thaws and runs off. While days can be told apart it follows the passing weather, by day and by night;
    /// past that, and over a leap in the calendar, the usual weather of each date.
    private func passSnow(days: Double, live: Bool) {
        guard var s = snow, days > 0 else { return }; snow = nil; defer { snow = s }
        let end = simSeconds / 86400, n = max(1, Int((days / 6).rounded(.up))), d = days / Double(n), water = Float(min(1.6, gases.h2oFactor)), mean = Float(gases.equilibriumMeanC)
        if live && seen.count == 7 && rainsFrom.count == N {
            // While it is raining or snowing there falls as much as makes up, over the month, what the month brings.
            let doy = Double(dayOfYear).truncatingRemainder(dividingBy: 365.2425); var fall = [Float](repeating: 0, count: N)
            for r in 0..<H { let wet = Float(Self.wetSeason(latitude: Double(rowLat[r]), dayOfYear: doy)) * 12 * water
                for i in r * W..<(r + 1) * W where ocean[i] < 0.5 && seen[1][i] > 0.10 { fall[i] = rainsFrom[i] < 3.5 ? max(0, terrainRain[i]) * wet / max(0.004, 0.5 * erfcf(rainsFrom[i] * 0.70710678)) : 600 * powf(seen[1][i], 2.2) } }
            s.pass(days: Float(days), swing: 0.5, temp: temp, fall: fall); return
        }
        var t = temp, fall = temp
        for k in 0..<n {
            let doy = (Double(Self.startDayOfYear) + end - days + (Double(k) + 0.5) * d).truncatingRemainder(dividingBy: 365.2425), season = Float(sin(2 * .pi * (doy - 105) / 365))
            for r in 0..<H { let wet = Float(Self.wetSeason(latitude: Double(rowLat[r]), dayOfYear: doy)) * 12 * water
                for i in r * W..<(r + 1) * W where ocean[i] < 0.5 {
                    let arid = biome[i] == Biome.desert.rawValue ? max(aridity[i], 0.85) : aridity[i] * 0.25
                    t[i] = mean + staticClimateField[i] + zonalSeasonAmp[r] * (0.85 + 0.35 * arid) * season; fall[i] = max(0, terrainRain[i]) * wet } }
            s.pass(days: Float(d), swing: 4, temp: t, fall: fall)
        }
    }
    /// The snow that would lie at this date after some usual years.
    private func settleSnow() { passSnow(days: 3 * 365.2425, live: false) }
    private var exposure: Float = 1, stormsSeen: Float = 1
    /// The weather as it is seen: cloud, rain, storm, temperature, instability, wind.
    private var seen: [[Float]] = []
    /// The weather as it stands, for whoever looks without drawing the globe.
    func look() { expose() }
    /// Passing weather, and the date it has come to. In a month or a year a second it goes by more slowly than the
    /// calendar, so that rain and dry spells can still be told apart.
    private var systems: WeatherSystems?, systemsDay: Double?
    private func passSystems(days: Double, longest: Double = .infinity) { systemsDay = (systemsDay ?? simSeconds / 86400 - days) + min(days, longest) }
    /// For every cell, how deep inside a system it starts to rain and to cloud over, and how hard it rains; kept for a few days.
    private var rainsFrom: [Float] = [], cloudsFrom: [Float] = [], limitsFor: (day: Double, water: Double) = (-1e9, 0)
    private func setLimits(_ sys: WeatherSystems) {
        let day = simSeconds / 86400, water = min(1.6, gases.h2oFactor); if rainsFrom.count == N, abs(day - limitsFor.day) < 2, water == limitsFor.water { return }
        limitsFor = (day, water); if rainsFrom.count != N { rainsFrom = [Float](repeating: 9, count: N); cloudsFrom = rainsFrom }
        let doy = Double(dayOfYear).truncatingRemainder(dividingBy: 365.2425)
        for r in 0..<H {
            let f = Float(Self.wetSeason(latitude: Double(rowLat[r]), dayOfYear: doy)), perDay = f * 12 / Float(Self.rainyDayMM) * Float(water)
            for i in r * W..<(r + 1) * W {
                // The same sums as in the table of the year.
                let rainy = min(0.92, max(0, terrainRain[i]) * perDay), cover = clampf(terrainCloud[i], 0.02, 0.98) * clampf(0.85 + 0.35 * (f - 1), 0.55, 1.45) * 0.78 * min(1, Float(water))
                rainsFrom[i] = rainy < 0.012 ? 9 : sys.limit(row: r, days: rainy); cloudsFrom[i] = WeatherSystems.spread(1 - clampf(cover, 0.01, 0.9))
            }
        }
    }
    private func expose() {
        var sys = systems ?? WeatherSystems(w: W, h: H, seed: worldSeed); systems = nil; if systemsDay == nil { systemsDay = simSeconds / 86400 }
        sys.move(to: systemsDay!); setLimits(sys); let deep = sys.depth; systems = sys
        let k = seen.isEmpty ? 1 : exposure; exposure = 1; if seen.isEmpty { seen = Array(repeating: [Float](repeating: 0, count: N), count: 7) }
        func take(_ j: Int, _ k: Float, _ f: (Int) -> Float) { seen[j].withUnsafeMutableBufferPointer { b in if k >= 1 { for i in 0..<N { b[i] = f(i) } } else { for i in 0..<N { b[i] += (f(i) - b[i]) * k } } } }
        // The sky closes ahead of the rain and breaks up behind it.
        let quick = k >= 1 ? 1 : max(k, 0.5)
        take(0, quick) { let z = deep[$0], c = smoothstepf(-1.0, 0.7, z - cloudsFrom[$0]) * 0.92, wet = smoothstepf(-0.35, 0.2, z - rainsFrom[$0]) * 0.9; return clampf(max(c, wet) + stormCloud[$0] * 0.9, 0, 1) }
// Mostly it rains lightly; hard only in the heart of a strong system, and harder in hot, unsettled air.
        take(1, quick) {
            let e = deep[$0] - rainsFrom[$0]; var fall = max(0, 0.10 + e * 0.5); if e > 0 { let x = e / (0.8 * expf(-0.42 * rainsFrom[$0])) * (0.85 + 0.3 * instab[$0]); fall = 0.101 + 0.05 * x + 0.013 * x * x }
            return clampf(fall + stormRain[$0] * 1.15, 0, 1)
        }
        take(2, k) { clampf(stormInt[$0], 0, 1) }
        take(3, k) { temp[$0] }; take(4, k) { instab[$0] }; take(5, k) { u[$0] }; take(6, k) { v[$0] }
    }

    /// Advances the weather by a single coarse step of `seconds` simulated time
    /// (used by the +1 hour jump): stable up to a few hours and immediate.
    func advanceCoarse(seconds: Double) {
        guard seconds > 0 else { return }
        simSeconds += seconds
        updateSolarPosition()
        passSystems(days: seconds / 86400)
        let d = min(seconds / 86400.0, 0.12)
        stepWeather(dt: Float(d), dailyMeanOnly: false)
        passSnow(days: seconds / 86400, live: seconds < 86400)
        advanceEcology(days: Float(seconds / 86400.0))
    }

    /// Advance the simulation by a span of simulated seconds, split into
    /// substeps no longer than five simulated minutes. This keeps cloud and
    /// storm positions, hydrology, temperature accurate at Day/s and for +1 hour
    /// jumps.
    func advanceSimulated(seconds: Double) {
        guard seconds > 0 else { return }
        let n = max(1, Int(ceil(seconds / maxSubstepSeconds)))
        let stepSeconds = Float(seconds / Double(n))
        for _ in 0..<n {
            step(dt: stepSeconds / 86400.0)
        }
    }

    /// Advects the fast weather layers — cloud and rain (and optionally humidity)
    /// — semi-Lagrangian, stable for any step, using the current upper-level winds.
    /// Used by month/year jumps so weather systems actually
    /// travel across the globe instead of drifting back to their old places.
    private func advectCloudsOnly(dtDays: Float, includeHumidity: Bool = false) {
        adCW = cloudWater
        if includeHumidity { adQ = q }
        let dtSec: Float = dtDays * 86400.0
        let invLat: Float = 1.0 / cellLatDeg
        let invLon: Float = 1.0 / cellLonDeg
        let metersPerDeg: Float = 111320.0
        let rMax: Float = Float(H - 1)
        let flow = ClimateModel.atmoFlowScale
        for r in 0..<H {
            let cosL = max(rowCosLat[r], 0.15)
            let base = r * W
            let lonMetersPerDeg = metersPerDeg * cosL
            for c in 0..<W {
                let i = base + c
                // Positive v is northward; rows increase southward, so a
                // northward-moving parcel traces back to a larger row index.
                let rowShift = v[i] * flow * dtSec / metersPerDeg * invLat
                let colShift = u[i] * flow * dtSec / lonMetersPerDeg * invLon
                let rf = clampf(Float(r) + rowShift, 0, rMax)
                let cf = Float(c) - colShift
                cloudWater[i] = sampleWrap(adCW, rf, cf)
                cloud[i] = smoothstepf(0.035, 0.34, cloudWater[i])
                if includeHumidity { q[i] = sampleWrap(adQ, rf, cf) }
            }
        }
    }

    private func step(dt: Float) {
        simSeconds += Double(dt) * 86400.0
        passSystems(days: Double(dt))
        updateSolarPosition()
        stepWeather(dt: dt, dailyMeanOnly: false)
        passSnow(days: Double(dt), live: true)
        advanceEcology(days: dt)
        civilization?.advance(dtDays: Double(dt), weather: self)
    }

    /// Jumps the whole simulation forward by a calendar span — one month or one
    /// year at the push of a button. The clock, the sun and the axial tilt move
    /// to the new date and the civilisation layer advances by the full span
    /// (population, research, expansion, cities, wars). Weather cannot integrate
    /// weeks of five-minute substeps in an instant, so the weather fields take a
    /// small number of ordinary daily-mean steps (the same coarse step used by
    /// Year/s) and then relax normally from the new date.
    func jumpCalendar(days: Double) {
        guard days > 0 else { return }
        simSeconds += days * 86400.0
        passSystems(days: days)
        updateSolarPosition()
        // 1. Coarse thermodynamic adjustment to the new date (temperature,
        //    clouds, rain and soil settle toward the new seasonal equilibrium).
        stepWeather(dt: min(Float(days), 0.35), dailyMeanOnly: false)
        // 2. Storms live at most ~15 days: clear the old ones and seed fresh
        //    systems for the new date/climate.
        if days >= 3.0 {
            storms.removeAll()
            spawnInitialStorms()
        }
        // 3. Sweep the cloud and rain layers through the upper-level winds by a
        //    span proportional to the jump (capped) so a month/year jump visibly
        //    relocates the cloud systems instead of barely nudging them.
        let sweep = min(3.5, max(0.0, Float(days) * 0.06))
        if sweep > 0.01 { advectCloudsOnly(dtDays: sweep, includeHumidity: true) }
        // 4. Let the swept clouds and rain settle physically: over dry deserts the
        //    moved cloud dissipates instead of raining there, while humid regions
        //    keep their weather; this also refreshes storms, pressure and winds.
        stepWeather(dt: 0.35, dailyMeanOnly: false)
        stepWeather(dt: 0.25, dailyMeanOnly: false)
        passSnow(days: days, live: false)
        updateEcology(dtDays: Float(days), updateRainAvg: false)
        ecologyAccumDays = 0
        civilization?.advance(dtDays: days, weather: self)
    }

    // MARK: Slow ecology / biome patches

    /// Initialises the slow vegetation, drought and patch state from the climate
    /// map generated with the world.
    private func initializeEcology() {
        for i in 0..<N {
            let oc = ocean[i] > 0.5
            let b = Biome(rawValue: biome[i]) ?? .ocean
            wetness[i] = clampf(moisture[i], 0, 1)
            ecoRainAvg[i] = oc ? max(0.02, terrainRainfall(i)) : terrainRainfall(i)
            if oc {
                greenness[i] = 0
                aridity[i] = 0
                droughtYears[i] = 0
                continue
            }
            switch b {
            case .desert:
                droughtYears[i] = 10
                greenness[i] = 0.04
                aridity[i] = 1
            case .savanna:
                droughtYears[i] = 2.5
                greenness[i] = clampf(0.18 + moisture[i] * 0.75, 0, 0.75)
                aridity[i] = clampf(0.45 - moisture[i] * 0.45, 0, 0.55)
            case .grassland:
                droughtYears[i] = 1.5
                greenness[i] = clampf(0.15 + moisture[i] * 1.1, 0, 0.70)
                aridity[i] = clampf(0.40 - moisture[i] * 0.55, 0, 0.50)
            case .rainforest:
                droughtYears[i] = 0
                greenness[i] = clampf(0.75 + moisture[i] * 0.25, 0, 1)
                aridity[i] = 0
            case .temperateForest, .borealForest:
                droughtYears[i] = 0
                greenness[i] = clampf(0.55 + moisture[i] * 0.42, 0, 1)
                aridity[i] = 0
            case .tundra:
                droughtYears[i] = 2
                greenness[i] = clampf(0.12 + moisture[i] * 0.35, 0, 0.45)
                aridity[i] = 0
            case .alpine, .iceCap, .seaIce:
                droughtYears[i] = 0
                greenness[i] = 0
                aridity[i] = 0
            case .ocean:
                greenness[i] = 0
                aridity[i] = 0
                droughtYears[i] = 0
            }
        }
    }

    @inline(__always) private func terrainRainfall(_ i: Int) -> Float {
        terrainRain[i]
    }

    /// Advances the slow ecology patches: rainfall greens the land quickly,
    /// prolonged drought accumulates over years and after 10+ dry years drives
    /// the biome toward desert. Called with calendar days so patches change in
    /// real time at every speed including Year/s and calendar jumps.
    private func updateEcology(dtDays: Float, updateRainAvg: Bool = true) {
        guard dtDays > 0 else { return }
        let dtYears = dtDays / 365.2425
        for r in 0..<H {
            let absLat = abs(rowLat[r])
            let base = r * W
            for c in 0..<W {
                let i = base + c
                if ocean[i] > 0.5 { continue }
                let b = Biome(rawValue: biome[i]) ?? .ocean
                if b == .seaIce || b == .iceCap || b == .alpine { continue }

                let rainNow = max(0, rain[i] + stormRain[i] * 1.15)
                // Smoothed monthly rain amount: drives long-term wetness/drought
                // rather than a single shower or dry afternoon.
                if updateRainAvg {
                    let kr = 1.0 - expf(-dtDays / 30.0)
                    ecoRainAvg[i] += (rainNow - ecoRainAvg[i]) * kr
                }
                let avgRain = max(0, ecoRainAvg[i])
                let pet = ClimateModel.potentialEvap(temp: temp[i])
                let ratioAvg = avgRain / max(pet, 0.004)

                // Drought memory: months with less rain than evaporation demand
                // accumulate dry years; sustained rain relieves the deficit.
                if ratioAvg < 0.85 {
                    let deficit = clampf((0.85 - ratioAvg) / 0.85, 0, 1)
                    droughtYears[i] = min(15, droughtYears[i] + dtYears * deficit)
                } else if ratioAvg > 1.0 {
                    let surplus = min(ratioAvg - 1.0, 2.0)
                    droughtYears[i] = max(0, droughtYears[i] - dtYears * surplus * 2.0)
                } else {
                    droughtYears[i] = max(0, droughtYears[i] - dtYears * 0.25)
                }

                // Slow wetness state: anchored to the climate map this world was
                // generated with, so unchanged weather keeps the same biomes and
                // only a real increase/decrease in rainfall shifts them.
                let wetNow = powf(clampf(avgRain / 0.42, 0, 1.15), 0.62)
                let wetClim = powf(clampf(terrainRain[i] / 0.42, 0, 1.15), 0.62)
                let wetTarget = clampf(terrainMoisture[i] + (wetNow - wetClim), 0, 1)
                let tau: Float = wetTarget >= wetness[i] ? 0.9 : 4.0
                let k = 1.0 - expf(-dtYears / tau)
                wetness[i] = clampf(wetness[i] + (wetTarget - wetness[i]) * k, 0, 1)

                // After long drought (ramping 7→10 years) the effective moisture
                // collapses and the cell becomes desert-like.
                let stress = smoothstepf(7.0, 10.0, droughtYears[i])
                let m = clampf(wetness[i] * (1.0 - 0.90 * stress), 0, 1)
                moisture[i] = m

                // Green patches respond to rain: a wet spell brightens them,
                // while severe multi-year drought fades the green toward sand.
                let ratioNow = updateRainAvg ? rainNow / max(pet, 0.004) : ratioAvg
                let pulse = clampf((ratioNow - 1.0) * 0.22, 0, 0.30)
                let greenTarget = clampf((wetness[i] * 0.80 + pulse) * (1.0 - 0.30 * stress), 0, 1)
                let kg = 1.0 - expf(-dtYears / 0.30)
                greenness[i] = clampf(greenness[i] + (greenTarget - greenness[i]) * kg, 0, 1)

                // Dryness used by cloud physics and rendering: lush land dries
                // clouds only weakly, desert air strongly.
                let aridTarget = clampf(max(stress, 1.0 - wetness[i] * 1.6), 0, 1)
                let ka = 1.0 - expf(-dtYears / 0.8)
                aridity[i] = clampf(aridity[i] + (aridTarget - aridity[i]) * ka, 0, 1)

                // Update biome from the new moisture/drought state. Only warm
                // dry climates can become desert; a dry spell in a cool
                // mid-latitude belt degrades to grassland/tundra instead of
                // turning into an impossible high-latitude desert.
                var nb = ClimateModel.classifyBiome(ocean: 0, ice: 0, elev: elevation[i],
                                                    temp: terrainTemp[i], moist: m, absLat: absLat)
                if b == .desert && m < 0.34 && droughtYears[i] > 7 { nb = .desert }
                if nb != b && nb != .alpine && nb != .iceCap && nb != .seaIce {
                    biome[i] = nb.rawValue
                }
            }
        }
    }

    private func advanceEcology(days: Float) {
        guard days > 0 else { return }
        ecologyAccumDays += days
        if ecologyAccumDays >= 0.25 {
            updateEcology(dtDays: ecologyAccumDays)
            ecologyAccumDays = 0
        }
    }

    /// One integration step of the weather model alone (the caller owns the
    /// clock and advances the civilisation layer).
    private func stepWeather(dt: Float, dailyMeanOnly: Bool) {
        var left = dt; while left > 0 { let d = min(left, 0.25); updateStorms(dt: d); left -= d }
        fillStormOverlays()
        computeGlobalMeans()
        computePressure()
        computeWinds()
        advect(dt: dt)
        thermodynamics(dt: min(dt, 0.35), dailyMeanOnly: dailyMeanOnly)
        constrainHumidity(dt: dt)
    }

    /// Humidity weight of a cell for the global moisture inventory: open ocean
    /// and well-watered land count fully, arid desert ground barely participates.
    @inline(__always) private func humidityWeight(_ i: Int) -> Float {
        ocean[i] > 0.5 ? 1.0 : smoothstepf(0.20, 0.58, moisture[i])
    }

    private func weightedHumidityMean() -> Float {
        var sq: Float = 0
        var sw: Float = 0
        for r in 0..<H {
            let w = areaW[r]
            let base = r * W
            for c in 0..<W {
                let i = base + c
                let ww = w * humidityWeight(i)
                sq += ww * q[i]
                sw += ww
            }
        }
        return sq / max(sw, 0.0001)
    }

    /// Gently anchors the moisture of the ocean and well-watered land to its
    /// climatological mean (scaled by the current H2O setting) so evaporation
    /// cannot slowly saturate every desert while rain drains the oceans. Arid
    /// ground is left out, so deserts are not re-moistened by this correction.
    private func constrainHumidity(dt: Float) {
        let cur = weightedHumidityMean()
        let hf = max(Float(gases.h2oFactor), 0.05)
        let target = meanQWetTarget * clampf(hf / max(hfAtLoad, 0.05), 0.35, 2.2)
        let d = (target - cur) * (1.0 - expf(-dt / 20.0))
        guard abs(d) > 0.0000005 else { return }
        for r in 0..<H {
            let base = r * W
            for c in 0..<W {
                let i = base + c
                let ww = humidityWeight(i)
                if ww > 0.001 { q[i] = clampf(q[i] + d * ww, 0.0, 1.15) }
            }
        }
    }

    /// Test/benchmark helper using the same substepped integration as the app.
    func advanceForTesting(simulatedSeconds: Double) {
        advanceSimulated(seconds: simulatedSeconds)
    }

    private func advect(dt: Float) {
        adT = temp
        adQ = q
        adCW = cloudWater

        let dtSec: Float = dt * 86400.0
        let invLat: Float = 1.0 / cellLatDeg
        let invLon: Float = 1.0 / cellLonDeg
        let metersPerDeg: Float = 111320.0
        let rMax: Float = Float(H - 1)
        let flow = ClimateModel.atmoFlowScale
        let thermalScale = thermalFlowScale

        for r in 0..<H {
            let cosL = max(rowCosLat[r], 0.15)
            let base = r * W
            let lonMetersPerDeg = metersPerDeg * cosL
            for c in 0..<W {
                let i = base + c
                // Vapour and cloud water travel together in the upper flow.
                let rowShift = v[i] * flow * dtSec / metersPerDeg * invLat
                let colShift = u[i] * flow * dtSec / lonMetersPerDeg * invLon
                let rfA = clampf(Float(r) + rowShift, 0, rMax)
                let cfA = Float(c) - colShift
                q[i] = sampleWrap(adQ, rfA, cfA)
                cloudWater[i] = sampleWrap(adCW, rfA, cfA)
                cloud[i] = smoothstepf(0.035, 0.34, cloudWater[i])
                // Rain and soil moisture are local fluxes/state, not tracers:
                // precipitation falls where it is produced from cloud water,
                // and soil water stays in the ground instead of blowing away.

                // Heat mixes more slowly with the surface flow.
                let tRow = v[i] * thermalScale * dtSec / metersPerDeg * invLat
                let tCol = u[i] * thermalScale * dtSec / lonMetersPerDeg * invLon
                let rfT = clampf(Float(r) + tRow, 0, rMax)
                let cfT = Float(c) - tCol
                temp[i] = sampleWrap(adT, rfT, cfT)
            }
        }

        // Remove any drift in the global mean temperature introduced by
        // transport. Humidity is left to the evaporation/rain budget so dry
        // deserts are not re-moistened by a global correction.
        var sT: Float = 0
        var sW: Float = 0
        for r in 0..<H {
            let w = areaW[r]
            let base = r * W
            for c in 0..<W { sT += w * temp[base + c] }
            sW += w * Float(W)
        }
        let dT = meanT - sT / max(sW, 0.0001)
        if abs(dT) > 0.00001 {
            for i in 0..<N { temp[i] += dT }
        }
    }

    /// Derives cloud coverage from the cloud-water reservoir (and any storm
    /// shield), used after advection/jumps and when restoring older snapshots.
    private func refreshCloudCover() {
        for i in 0..<N {
            cloud[i] = clampf(max(smoothstepf(0.035, 0.34, cloudWater[i]), stormCloud[i] * 0.9), 0, 1)
        }
    }

    private func thermodynamics(dt: Float, dailyMeanOnly: Bool = false) {
        let tMeanTarget = Float(gases.equilibriumMeanC)
        let hf = Float(gases.h2oFactor)
        // Seasonal thermal lag: land ~25 days, ocean ~45 days.
        let seasonLand = sinf(2 * .pi * (dayOfYear - 105.0) / 365.0)
        let seasonOcean = sinf(2 * .pi * (dayOfYear - 125.0) / 365.0)
        let sinDec = sinf(declinationRad)
        let cosDec = cosf(declinationRad)
        let tanDec = sinDec / max(cosDec, 0.0001)
        // Daily temperature peak lags noon by ~3 hours (mid-afternoon).
        let sunLonThermalRad = (sunLonDeg + 45.0) * .pi / 180
        let cosSunT = cosf(sunLonThermalRad)
        let sinSunT = sinf(sunLonThermalRad)

        let dyM = 111320.0 * cellLatDeg
        let dxMBase = 111320.0 * cellLonDeg
        let convK: Float = 26000.0

        for r in 0..<H {
            let lat = rowLat[r]
            let sinL = rowSinLat[r]
            let cosLGeo = max(rowCosLat[r], 0.05)
            let cosL = max(rowCosLat[r], 0.18)
            let dxM = dxMBase * cosL
            let nRow = max(r - 1, 0) * W
            let sRow = min(r + 1, H - 1) * W
            let base = r * W
            let planetaryRow = ClimateModel.planetaryLift(lat)
            let dailyMean = dailyMeanInsolation(sinL: sinL, cosL: cosLGeo, sinDec: sinDec, cosDec: cosDec, tanDec: tanDec)
            let insolNoon = max(0, sinL * sinDec + cosLGeo * cosDec)
            let insolMid = max(0, sinL * sinDec - cosLGeo * cosDec)
            let insolRange = max(0.05, insolNoon - insolMid)

            for c in 0..<W {
                let i = base + c
                let wI = c == 0 ? i + W - 1 : i - 1
                let eI = c == W - 1 ? i - W + 1 : i + 1
                let nI = nRow + c
                let sI = sRow + c

                let oc = ocean[i]
                let el = elevation[i]
                let uu = u[i]
                let vv = v[i]
                let windSp = sqrtf(uu * uu + vv * vv)

                // Horizontal convergence (positive = air piling up / rising).
                let div = ((u[eI] - u[wI]) * 0.5) / dxM
                    + ((v[nI] - v[sI]) * 0.5) / dyM
                let conv = clampf(-div * convK, -1.2, 1.2)

                // Orographic lift from wind crossing terrain slopes (m/m).
                let gradE = (elevation[eI] - elevation[wI]) * 0.5 * 3000.0 / dxM
                let gradN = (elevation[nI] - elevation[sI]) * 0.5 * 3000.0 / dyM
                let oro = ClimateModel.orographicLift(windU: uu, windV: vv,
                                                      gradEast: gradE, gradNorth: gradN)

                let rawDry = clampf(aridity[i], 0, 1)
                let dry: Float = oc > 0.5 ? 0.0
                    : (biome[i] == Biome.desert.rawValue ? max(rawDry, 0.85) : rawDry * 0.25)
                let arid: Float = dry

                // --- Temperature ---
                let landAmpFactor: Float = oc > 0.5 ? 0.42 : (0.85 + 0.35 * arid)
                let season = zonalSeasonAmp[r] * landAmpFactor * (oc > 0.5 ? seasonOcean : seasonLand)
                let cosHourT = colCosLon[c] * cosSunT + colSinLon[c] * sinSunT
                let insolT = max(0, sinL * sinDec + cosLGeo * cosDec * cosHourT)
                let dtr: Float = oc > 0.5 ? 1.8 : (7.5 + 9.5 * arid)
                let diurnal = dailyMeanOnly ? 0 : (dtr / insolRange) * (insolT - dailyMean)
                let tEq = tMeanTarget + staticClimateField[i] + season + diurnal
                let tau: Float = oc > 0.5 ? tauTempOcean : tauTempLand
                let relax = 1.0 - expf(-dt / tau)
                let tNew = temp[i] + (tEq - temp[i]) * relax
                temp[i] = tNew

                // --- Unified water cycle: sea/land evaporation, lifting,
                // condensation into finite cloud water, rain-out and subsidence.
                let sCloud = stormCloud[i]
                let planetary = planetaryRow * (oc > 0.5 ? 1.0 : 0.72)
                let res = ClimateModel.stepColumn(
                    q: q[i], cw: cloudWater[i], temp: tNew,
                    ocean: oc > 0.5, soil: soil[i], windSpeed: windSp,
                    conv: conv, oro: oro, stormCloud: sCloud,
                    planetary: planetary, dryness: dry,
                    elevation: el, hf: hf, hydroScale: hydroScale, dt: dt)
                q[i] = res.q
                cloudWater[i] = res.cw
                cloud[i] = res.cloud
                instab[i] = res.instab
                let newRain = rain[i] + (res.rain - rain[i]) * (1.0 - expf(-dt / tauRain))
                let rClamped = clampf(newRain, 0, 1.5)
                rain[i] = rClamped < 0.006 ? 0 : rClamped

                // --- Soil moisture ---
                if oc > 0.5 {
                    soil[i] = 0
                } else {
                    let staticTarget = clampf(moisture[i] * 0.74 + 0.14 * (1.0 - dry), 0.05, 1.0)
                    var ss = soil[i] + dt * (res.rain * 0.55 * hydroScale - res.evap * 0.10)
                    ss += (staticTarget - ss) * (1.0 - expf(-dt / tauSoil))
                    soil[i] = clampf(ss, 0.05, 1.0)
                }
                _ = lat
            }
        }
    }

    // MARK: Session snapshot

    private func encodeFloats(_ values: [Float]) -> Data {
        values.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    private func decodeFloats(_ data: Data, count: Int) -> [Float]? {
        guard data.count == count * MemoryLayout<Float>.size else { return nil }
        return data.withUnsafeBytes { raw in Array(raw.bindMemory(to: Float.self)) }
    }

    /// Captures clock, random state, storms and every dynamic grid field needed
    /// to resume the simulation exactly.
    func makeSnapshot() -> SimSnapshot {
        SimSnapshot(
            simSeconds: simSeconds,
            rngState: rng.state,
            storms: storms.map {
                StormSnapshot(lat: $0.lat, lon: $0.lon, radius: $0.radius, intensity: $0.intensity, age: $0.age, maxAge: $0.maxAge, phase: $0.phase)
            },
            temp: encodeFloats(temp),
            q: encodeFloats(q),
            cloud: encodeFloats(cloud),
            cloudWater: encodeFloats(cloudWater),
            rain: encodeFloats(rain),
            soil: encodeFloats(soil),
            instab: encodeFloats(instab),
            wetness: encodeFloats(wetness),
            greenness: encodeFloats(greenness),
            droughtYears: encodeFloats(droughtYears),
            aridity: encodeFloats(aridity),
            ecoRainAvg: encodeFloats(ecoRainAvg),
            biomes: Data(biome),
            snow: snow?.saved
        )
    }

    func restore(snapshot: SimSnapshot) -> Bool {
        guard let t = decodeFloats(snapshot.temp, count: N),
              let qq = decodeFloats(snapshot.q, count: N),
              let cl = decodeFloats(snapshot.cloud, count: N),
              let rn = decodeFloats(snapshot.rain, count: N),
              let sl = decodeFloats(snapshot.soil, count: N),
              let ins = decodeFloats(snapshot.instab, count: N) else {
            return false
        }
        simSeconds = snapshot.simSeconds
        systemsDay = nil; seen = []; limitsFor.day = -1e9
        updateSolarPosition()
        rng.state = snapshot.rngState
        storms = snapshot.storms.map {
            Cyclone(lat: $0.lat, lon: $0.lon, radius: $0.radius, intensity: $0.intensity, age: $0.age, maxAge: $0.maxAge, phase: $0.phase)
        }
        temp = t
        q = qq
        cloud = cl
        if let d = snapshot.cloudWater, let cwv = decodeFloats(d, count: N) {
            cloudWater = cwv
        } else {
            cloudWater = cl.map { clampf($0 * 0.45, 0, 1.0) }
        }
        rain = rn
        soil = sl
        instab = ins
        if let d = snapshot.wetness, let v = decodeFloats(d, count: N) { wetness = v } else { wetness = moisture }
        if let d = snapshot.greenness, let v = decodeFloats(d, count: N) { greenness = v } else { initializeEcology() }
        if let d = snapshot.droughtYears, let v = decodeFloats(d, count: N) { droughtYears = v }
        if let d = snapshot.aridity, let v = decodeFloats(d, count: N) { aridity = v }
        if let d = snapshot.ecoRainAvg, let v = decodeFloats(d, count: N) { ecoRainAvg = v }
        if let b = snapshot.biomes, b.count == N { biome = Array(b) }
        ecologyAccumDays = 0
        rebalanceRestoredWeather()
        fillStormOverlays()
        computeGlobalMeans()
        computePressure()
        computeWinds()
        if let d = snapshot.snow, snow?.restore(d) == true {} else { settleSnow() }
        return true
    }

    /// Heals weather fields restored from an older save made before the aridity
    /// fixes: deserts are dried back toward their climate humidity, their cloud
    /// and rain are cleared, and the wet-region humidity inventory is re-anchored.
    private func rebalanceRestoredWeather() {
        let tMeanTarget = Float(gases.equilibriumMeanC)
        let seasonLand = sinf(2 * .pi * (dayOfYear - 105.0) / 365.0)
        let seasonOcean = sinf(2 * .pi * (dayOfYear - 125.0) / 365.0)
        let sinDec = sinf(declinationRad)
        let cosDec = cosf(declinationRad)
        let tanDec = sinDec / max(cosDec, 0.0001)
        let sunLonThermalRad = (sunLonDeg + 45.0) * .pi / 180
        let cosSunT = cosf(sunLonThermalRad)
        let sinSunT = sinf(sunLonThermalRad)
        for r in 0..<H {
            let absRowLat = abs(rowLat[r])
            let subTropRow = expf(-powf((absRowLat - 27.0) / 11.0, 2.0))
            let itczRow = expf(-powf((absRowLat - 6.0) / 12.0, 2.0))
            let midLatRow = expf(-powf((absRowLat - 50.0) / 15.0, 2.0))
            let sinL = rowSinLat[r]
            let cosLGeo = max(rowCosLat[r], 0.05)
            let dailyMean = dailyMeanInsolation(sinL: sinL, cosL: cosLGeo, sinDec: sinDec, cosDec: cosDec, tanDec: tanDec)
            let insolNoon = max(0, sinL * sinDec + cosLGeo * cosDec)
            let insolMid = max(0, sinL * sinDec - cosLGeo * cosDec)
            let insolRange = max(0.05, insolNoon - insolMid)
            let base = r * W
            for c in 0..<W {
                let i = base + c
                let oc = ocean[i]
                let isDesert = Biome(rawValue: biome[i]) == .desert
                let arid = oc > 0.5 ? 0.0 : (isDesert ? 1.0 : (1.0 - smoothstepf(0.14, 0.42, moisture[i])))
                // Re-equilibrate old saved temperatures to the accurate climate
                // model for the current date, latitude, season and local time.
                let landAmpFactor: Float = oc > 0.5 ? 0.42 : (0.85 + 0.35 * arid)
                let season = zonalSeasonAmp[r] * landAmpFactor * (oc > 0.5 ? seasonOcean : seasonLand)
                let cosHourT = colCosLon[c] * cosSunT + colSinLon[c] * sinSunT
                let insolT = max(0, sinL * sinDec + cosLGeo * cosDec * cosHourT)
                let dtr: Float = oc > 0.5 ? 1.8 : (7.5 + 9.5 * arid)
                temp[i] = tMeanTarget + staticClimateField[i] + season + (dtr / insolRange) * (insolT - dailyMean)
                if oc < 0.5 {
                    q[i] = clampf(q[i], 0.08, 1.05)
                    let staticTarget = moisture[i] * 0.78 + 0.04
                    soil[i] = clampf(soil[i] * 0.35 + staticTarget * 0.65, 0.02, 1.0)
                }
            }
        }
        let cur = weightedHumidityMean()
        let hf = max(Float(gases.h2oFactor), 0.05)
        let target = meanQWetTarget * clampf(hf / max(hfAtLoad, 0.05), 0.35, 2.2)
        let d = (target - cur) * 0.75
        if abs(d) > 0.00001 {
            for i in 0..<N {
                let ww = humidityWeight(i)
                if ww > 0.001 { q[i] = clampf(q[i] + d * ww, 0.0, 1.15) }
            }
        }
        refreshCloudCover()
    }

    // MARK: Outputs

    func buildTextures(weather: inout [UInt8], fields: inout [UInt8]) {
        if weather.count != N * 4 { weather = [UInt8](repeating: 0, count: N * 4) }
        if fields.count != N * 4 { fields = [UInt8](repeating: 0, count: N * 4) }
        expose()
        let (cl, rn, st, te, ins, uu, vv) = (seen[0], seen[1], seen[2], seen[3], seen[4], seen[5], seen[6])
        for i in 0..<N {
            let cloudOut = cl[i], rainOut = rn[i], stormOut = st[i]
            let snowOut = te[i] < 0.6 ? clampf(rainOut * 1.15 + cloudOut * 0.18, 0, 1) : 0
            let o = i * 4
            weather[o + 0] = UInt8(cloudOut * 255.0 + 0.5)
            weather[o + 1] = UInt8(rainOut * 255.0 + 0.5)
            weather[o + 2] = UInt8(stormOut * 255.0 + 0.5)
            weather[o + 3] = UInt8(snowOut * 255.0 + 0.5)

            let tN = clampf((te[i] + 60.0) / 120.0, 0, 1)
            let uN = clampf(uu[i] / 60.0 * 0.5 + 0.5, 0, 1)
            let vN = clampf(vv[i] / 60.0 * 0.5 + 0.5, 0, 1)
            let iN = clampf(ins[i], 0, 1)
            fields[o + 0] = UInt8(tN * 255.0 + 0.5)
            fields[o + 1] = UInt8(uN * 255.0 + 0.5)
            fields[o + 2] = UInt8(vN * 255.0 + 0.5)
            fields[o + 3] = UInt8(iN * 255.0 + 0.5)
        }
    }

    /// RGBA texture for the globe shader:
    /// R = lush/greenness, G = effective moisture, B = aridity/desert patches,
    /// A = active dynamic land mask (0 for ocean, ice and alpine).
    /// Biome of every cell for the globe's land colours. Sea cells next to land
    /// borrow a neighbour's biome so that the shore is coloured like its hinterland.
    func buildLandCover(_ out: inout [UInt8]) {
        out = biome
        // Ice lasts only where the summer is too cold to thaw it; elsewhere stony ground or moss shows when the snow has gone.
        let mean = Float(gases.equilibriumMeanC)
        for i in 0..<N where out[i] == Biome.iceCap.rawValue && mean + staticClimateField[i] + abs(zonalSeasonAmp[i / W]) * 0.85 > 1.2 { out[i] = (elevation[i] > 0.5 ? Biome.alpine : .tundra).rawValue }
        for i in 0..<N where ocean[i] > 0.5 || out[i] == Biome.seaIce.rawValue { out[i] = 0 }
        for _ in 0..<2 {
            let src = out
            for r in 0..<H { for c in 0..<W where src[r * W + c] == 0 {
                search: for (dr, dc) in [(0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)] where r + dr >= 0 && r + dr < H {
                    let b = src[(r + dr) * W + (c + dc + W) % W]; if b != 0 { out[r * W + c] = b; break search }
                }
            } }
        }
    }

    func buildEcologyTexture(_ out: inout [UInt8]) {
        if out.count != N * 4 { out = [UInt8](repeating: 0, count: N * 4) }
        for i in 0..<N {
            let b = Biome(rawValue: biome[i]) ?? .ocean
            var g = greenness[i]
            var d = aridity[i]
            var active: Float = 1
            if ocean[i] > 0.5 || b == .seaIce || b == .iceCap || b == .alpine {
                g = 0; d = 0; active = 0
            } else if b == .desert {
                d = max(d, 0.85)
                g = min(g, 0.18)
            } else if b == .tundra {
                g = min(g, 0.35)
                d *= 0.35
            }
            let o = i * 4
            out[o + 0] = UInt8(clampf(g, 0, 1) * 255.0 + 0.5)
            out[o + 1] = UInt8(clampf(moisture[i], 0, 1) * 255.0 + 0.5)
            out[o + 2] = UInt8(clampf(d, 0, 1) * 255.0 + 0.5)
            out[o + 3] = UInt8(clampf(active, 0, 1) * 255.0 + 0.5)
        }
    }

    func stormUniforms() -> [SIMD4<Float>] {
        let sorted = storms.sorted { $0.intensity > $1.intensity }.prefix(4)
        var out: [SIMD4<Float>] = []
        for s in sorted {
            out.append(SIMD4<Float>(s.lon, s.lat, s.radius, s.intensity * stormsSeen))
        }
        while out.count < 4 { out.append(SIMD4<Float>(0, 0, 1, 0)) }
        return out
    }

    func stats() -> GlobalStats {
        var st: Float = 0
        var sp: Float = 0
        var swind: Float = 0
        var scloud: Float = 0
        var srain: Float = 0
        var sw: Float = 0
        if seen.isEmpty { expose() }
        for r in 0..<H {
            let w = areaW[r]
            let base = r * W
            for c in 0..<W {
                let i = base + c
                st += w * temp[i]
                sp += w * pressure[i]
                swind += w * sqrtf(u[i] * u[i] + v[i] * v[i])
                let co = seen[0][i]
                let ro = seen[1][i]
                scloud += w * co
                srain += w * (ro > 0.10 ? 1.0 : 0.0)
            }
            sw += w * Float(W)
        }
        let meanTemp = Double(st / max(sw, 0.0001))
        let doy = Double(dayOfYear).truncatingRemainder(dividingBy: 365.0)
        let seasonName = "N. " + CitySeason.on(dayOfYear: doy, latitude: 1).name

        var active = 0
        for s in storms where s.intensity > 0.30 { active += 1 }
        return GlobalStats(
            meanTempC: meanTemp,
            targetTempC: gases.equilibriumMeanC,
            anomalyC: meanTemp - 14.5,
            pressureHPa: Double(sp / max(sw, 0.0001)),
            meanWindMS: Double(swind / max(sw, 0.0001)),
            cloudPct: Double(scloud / max(sw, 0.0001)) * 100.0,
            rainPct: Double(srain / max(sw, 0.0001)) * 100.0,
            stormCount: active,
            simDays: Double(simDays),
            seasonName: seasonName,
            forcing: gases.forcing
        )
    }

    func regionInfo(latDeg: Double, lonDeg: Double) -> RegionInfo {
        let lat = Float(latDeg)
        let lonWrapped = wrapLon(Float(lonDeg))
        let r = min(max(Int((90.0 - lat) / cellLatDeg), 0), H - 1)
        let c = ((Int(floorf((lonWrapped + 180.0) / cellLonDeg)) % W) + W) % W
        let i = r * W + c

        if seen.isEmpty { expose() }
        let qq = q[i], cl = seen[0][i], rn = seen[1][i], si = seen[2][i], t = seen[3][i], inst = seen[4][i], uu = seen[5][i], vv = seen[6][i]
        let sp = sqrtf(uu * uu + vv * vv)
        // Meteorological direction: where the wind is coming from.
        var dir = atan2f(-uu, -vv) * 180.0 / .pi
        if dir < 0 { dir += 360 }
        let sfcP = pressure[i]

        let condition: WeatherCondition
        if si > 0.42 {
            condition = .cyclone
        } else if t < 0.5 && rn > 0.62 {
            condition = .blizzard
        } else if t < 0.5 && rn > 0.10 {
            condition = .snow
        } else if rn > 0.62 && inst > 0.34 {
            condition = .thunderstorm
        } else if rn > 0.55 {
            condition = .heavyRain
        } else if rn > 0.26 {
            condition = .rain
        } else if rn > 0.10 {
            condition = .lightRain
        } else if cl > 0.68 {
            condition = .cloudy
        } else if cl > 0.34 {
            condition = .partlyCloudy
        } else {
            condition = .clear
        }

        let bio = Biome(rawValue: biome[i]) ?? .ocean
        let cellLon = rowLon[c]
        let local = localTime(forLon: Double(cellLon))
        let latR = rowLat[r] * .pi / 180
        let lonR = cellLon * .pi / 180
        let sunR = sunLonDeg * .pi / 180
        let sinElev = sinf(latR) * sinf(declinationRad) + cosf(latR) * cosf(declinationRad) * cosf(lonR - sunR)
        let solarElevDeg = asinf(clampf(sinElev, -1, 1)) * 180.0 / .pi
        return RegionInfo(
            lat: Double(rowLat[r]),
            lon: Double(cellLon),
            biome: bio.displayName,
            condition: condition,
            tempC: Double(t),
            windSpeedMS: Double(sp),
            windDirDeg: Double(dir),
            humidityPct: Double(clampf(qq, 0, 1) * 100),
            precipMM: rn <= 0.10 ? 0.0 : Double(25 * powf(rn, 2.2)),
            pressureHPa: Double(sfcP),
            cloudPct: Double(cl * 100),
            stormIntensity: Double(si),
            localSeconds: local.seconds,
            localDay: local.day,
            solarElevationDeg: Double(solarElevDeg),
            isNight: solarElevDeg < -0.5,
            altitudeM: Double(max(0, elevation[i])) * 3000.0,
            isWater: bio.isWater,
            biomeType: bio
        )
    }

    /// What falls on a day of rain, on average.
    static let rainyDayMM = 9.0
    /// How wet this time of year is against the whole of it: tropical ITCZ wet season in local summer; mid-latitude
    /// westerly storm track a little wetter in local winter; subtropics slightly drier in summer.
    private static func wetSeason(latitude: Double, dayOfYear: Double) -> Double {
        let a = abs(latitude), season = sin(2 * .pi * (dayOfYear - 105) / 365.2425) * (latitude >= 0 ? 1 : -1)
        return max(0.25, 1 + (0.36 * exp(-pow(a / 24, 2)) - 0.14 * exp(-pow((a - 48) / 16, 2)) - 0.10 * exp(-pow((a - 27) / 11, 2))) * season)
    }

    /// Complete twelve-month climatology for the selected region cell:
    /// monthly max/min temperatures from the same seasonal/diurnal model used
    /// by the live weather, monthly rain in millimetres and rainy days, plus
    /// cloudy and clear days per month. Used by the Selected Region button.
    func regionYearSummary(latDeg: Double, lonDeg: Double) -> RegionYearSummary {
        let lat = Float(latDeg)
        let lonWrapped = wrapLon(Float(lonDeg))
        let r = min(max(Int((90.0 - lat) / cellLatDeg), 0), H - 1)
        let c = ((Int(floorf((lonWrapped + 180.0) / cellLonDeg)) % W) + W) % W
        let i = r * W + c
        let oc = ocean[i] > 0.5
        let bio = Biome(rawValue: biome[i]) ?? .ocean
        let arid = oc ? 0.0 : clampf(aridity[i], 0, 1)
        let landAmp: Float = oc ? 0.42 : (0.85 + 0.35 * arid)
        let dtr: Float = oc ? 1.8 : (7.5 + 9.5 * arid)
        let tMean = Float(gases.equilibriumMeanC)
        let sinL = rowSinLat[r]
        let cosLGeo = max(rowCosLat[r], 0.05)
        let absLat = abs(Double(rowLat[r]))

        let monthDays = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        let monthNames = ["January", "February", "March", "April", "May", "June",
                          "July", "August", "September", "October", "November", "December"]
        var monthStart = [Double](repeating: 0, count: 12)
        var monthMid = [Double](repeating: 0, count: 12)
        var cursor: Double = 0
        for m in 0..<12 {
            monthStart[m] = cursor
            monthMid[m] = cursor + Double(monthDays[m]) * 0.5
            cursor += Double(monthDays[m])
        }

        let wetFactor = monthMid.map { Self.wetSeason(latitude: latDeg >= 0 ? absLat : -absLat, dayOfYear: $0) }
        let avgFactor = wetFactor.reduce(0, +) / 12.0
        let mmPerDay = max(0, Double(terrainRain[i])) * 12.0
        let cloudBase = clampd(Double(terrainCloud[i]), 0.02, 0.98)

        var months: [RegionMonthSummary] = []
        var annualMax = -Double.greatestFiniteMagnitude
        var annualMin = Double.greatestFiniteMagnitude
        var annualAvgSum = 0.0
        var totalRain = 0.0
        var totalRainy = 0, totalCloudy = 0, totalClear = 0

        for m in 0..<12 {
            let days = monthDays[m]
            let f = wetFactor[m] / max(avgFactor, 0.0001)
            let monthRain = mmPerDay * Double(days) * f
            let cloudM = clampd(cloudBase * clampd(0.85 + 0.35 * (f - 1.0), 0.55, 1.45), 0.02, 0.98)

            var rainy = 0
            if monthRain >= 0.4 {
                rainy = min(days, Int((monthRain / Self.rainyDayMM).rounded()))
            }
            var cloudy = Int((Double(days) * clampd(cloudM * 0.78, 0, 0.90)).rounded())
            cloudy = max(cloudy, rainy)
            cloudy = min(cloudy, days)
            var clear = Int((Double(days) * clampd((1.0 - cloudM) * 0.55 + 0.08, 0, 1)).rounded())
            clear = min(clear, days - cloudy)

            var mMax = -Double.greatestFiniteMagnitude
            var mMin = Double.greatestFiniteMagnitude
            var mMeanSum = 0.0
            for d in 0..<days {
                let doy = Float(monthStart[m] + Double(d)) + 0.5
                let seasonAngle = 2.0 * Double.pi * (Double(doy) - 80.0) / 365.2425
                let decl = Float(23.44 * Double.pi / 180.0 * sin(seasonAngle))
                let sinDec = sinf(decl)
                let cosDec = cosf(decl)
                let tanDec = sinDec / max(cosDec, 0.0001)
                let dailyMean = dailyMeanInsolation(sinL: sinL, cosL: cosLGeo,
                                                    sinDec: sinDec, cosDec: cosDec, tanDec: tanDec)
                let insolNoon = max(0, sinL * sinDec + cosLGeo * cosDec)
                let insolMid = max(0, sinL * sinDec - cosLGeo * cosDec)
                let insolRange = max(0.05, insolNoon - insolMid)
                let seasonLand = sinf(2 * .pi * (doy - 105.0) / 365.0)
                let seasonOcean = sinf(2 * .pi * (doy - 125.0) / 365.0)
                let seasonTerm = zonalSeasonAmp[r] * landAmp * (oc ? seasonOcean : seasonLand)
                let base = tMean + staticClimateField[i] + seasonTerm
                let diurMax = (dtr / insolRange) * (insolNoon - dailyMean)
                let diurMin = (dtr / insolRange) * (insolMid - dailyMean)
                let tMax = Double(base + diurMax)
                let tMin = Double(base + diurMin)
                if tMax > mMax { mMax = tMax }
                if tMin < mMin { mMin = tMin }
                mMeanSum += Double(base)
            }
            let mAvg = mMeanSum / Double(days)
            months.append(RegionMonthSummary(
                id: m, name: monthNames[m], maxTempC: mMax, minTempC: mMin,
                avgTempC: mAvg, rainMM: monthRain, rainyDays: rainy,
                cloudyDays: cloudy, clearDays: clear))
            if mMax > annualMax { annualMax = mMax }
            if mMin < annualMin { annualMin = mMin }
            annualAvgSum += mAvg * Double(days)
            totalRain += monthRain
            totalRainy += rainy
            totalCloudy += cloudy
            totalClear += clear
        }

        return RegionYearSummary(
            lat: Double(rowLat[r]), lon: Double(rowLon[c]), biome: bio.displayName,
            isWater: oc, altitudeM: Double(max(0, elevation[i])) * 3000.0,
            annualMaxTempC: annualMax, annualMinTempC: annualMin,
            annualAvgTempC: annualAvgSum / 365.0, totalRainMM: totalRain,
            totalRainyDays: totalRainy, totalCloudyDays: totalCloudy,
            totalClearDays: totalClear, months: months)
    }

    /// Finds mountains beside a city's grid cell (alpine/high-elevation terrain
    /// within two grid cells) and returns their direction in the city map's
    /// local coordinates (x = east, z = south), elevation and visual size.
    /// Elevation and local ruggedness around a city's cell, used by the 3D
    /// city scene to make hilly places visibly uneven and flat plains gently
    /// rolling instead of perfectly flat.
    func cityTerrainProfile(forCellIndex idx: Int) -> (elevation: Float, ruggedness: Float) {
        guard idx >= 0, idx < N else { return (0.35, 0.18) }
        let r0 = idx / W, c0 = idx % W
        let e = clampf(elevation[idx], 0, 1)
        var maxDiff: Float = 0
        var sumDiff: Float = 0
        var count: Float = 0
        for dr in -1...1 {
            let rr = min(max(r0 + dr, 0), H - 1)
            for dc in -1...1 {
                if dr == 0 && dc == 0 { continue }
                let cc = ((c0 + dc) % W + W) % W
                let ej = clampf(elevation[rr * W + cc], 0, 1)
                let d = abs(ej - e)
                maxDiff = max(maxDiff, d)
                sumDiff += d
                count += 1
            }
        }
        let avgDiff = count > 0 ? sumDiff / count : 0
        var rugged = clampf(maxDiff * 4.5 + avgDiff * 3.5 + max(0, e - 0.48) * 1.4, 0, 1)
        // Coastal/river lowlands stay lower-relief than uplands.
        if ocean[idx] > 0.5 { rugged *= 0.6 }
        return (e, rugged)
    }

    func nearbyMountains(forCellIndex idx: Int, maxCount: Int = 3) -> [CityMountain] {
        guard idx >= 0, idx < N else { return [] }
        let r0 = idx / W, c0 = idx % W
        var best: [(score: Float, m: CityMountain)] = []
        for dr in -2...2 {
            for dc in -2...2 {
                if dr == 0 && dc == 0 { continue }
                let dist = sqrtf(Float(dr * dr + dc * dc))
                guard dist <= 2.4 else { continue }
                let rr = min(max(r0 + dr, 0), H - 1)
                let cc = ((c0 + dc) % W + W) % W
                let j = rr * W + cc
                let e = elevation[j]
                let bio = Biome(rawValue: biome[j]) ?? .grassland
                if bio.isWater || bio.isFrozen { continue }
                guard bio == .alpine || e >= 0.58 else { continue }
                let dirLen = max(sqrtf(Float(dc * dc + dr * dr)), 0.001)
                let strength = (bio == .alpine ? 1.05 : max(0, (e - 0.52) / 0.36)) + e
                let score = strength / (dist + 0.45)
                let radius = 0.72 + 0.70 * e + (bio == .alpine ? 0.22 : 0.0)
                let m = CityMountain(dirX: Float(dc) / dirLen, dirZ: Float(dr) / dirLen,
                                     elevation: e, radius: radius, permanentSnow: bio == .alpine)
                best.append((score: score, m: m))
            }
        }
        best.sort { $0.score > $1.score }
        var out: [CityMountain] = []
        for cand in best {
            if out.contains(where: { $0.dirX * cand.m.dirX + $0.dirZ * cand.m.dirZ > 0.86 }) { continue }
            out.append(cand.m)
            if out.count >= maxCount { break }
        }
        return out
    }

    /// Picks a pleasant land cell near the default view for the initial inspection pin.
    func defaultSelection() -> (lat: Double, lon: Double) {
        var bestIdx = -1
        var bestScore: Float = .greatestFiniteMagnitude
        for r in 0..<H {
            let lat = rowLat[r]
            for c in 0..<W {
                let i = r * W + c
                let bio = Biome(rawValue: biome[i]) ?? .ocean
                if bio.isWater || bio.isFrozen || bio == .alpine { continue }
                let lon = rowLon[c]
                // Favour a pleasant region in the late-afternoon light, so the
                // default pin shows sunset arriving soon after launch.
                let dLat = lat - 22.0
                let dLon = wrapLonDelta(lon - 46.0) * 0.85
                var score = dLat * dLat + dLon * dLon
                if bio == .desert || bio == .rainforest { score += 120 }
                if abs(lat) > 55 { score += 300 }
                if score < bestScore {
                    bestScore = score
                    bestIdx = i
                }
            }
        }
        if bestIdx < 0 {
            return (12.0, 46.0)
        }
        return (Double(rowLat[bestIdx / W]), Double(rowLon[bestIdx % W]))
    }
}
