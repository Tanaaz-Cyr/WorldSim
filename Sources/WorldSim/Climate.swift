import Foundation
import simd

/// Shared atmospheric physics used by both the world-generation climate pass
/// (which runs the cloud/rain system before biomes and terrain colours are
/// produced) and the live WeatherSimulation. Keeping the wind belts, moisture
/// budget and orographic rain-out in one place makes the generated deserts and
/// forests match the weather the player later sees.
enum ClimateModel {
    /// Upper-level flow factor for moisture and cloud-water transport. Clouds
    /// and the air carrying them move together, so moisture cannot outrun the
    /// cloud that is raining from it.
    static let atmoFlowScale: Float = 1.55
    /// Conversion from vertical wind speed on terrain (m/s) to normalised lift.
    static let orographicLiftScale: Float = 8.0

    /// Prevailing zonal surface wind (m/s, positive eastward) at a latitude:
    /// tropical trade easterlies, mid-latitude westerlies and polar easterlies.
    @inline(__always)
    static func zonalWind(_ latDeg: Float) -> Float {
        let a = abs(latDeg)
        let trades = -7.5 * expf(-powf((a - 14.0) / 13.0, 2))
        let westerlies = 15.0 * expf(-powf((a - 48.0) / 15.0, 2))
        let polar = -3.5 * expf(-powf((a - 76.0) / 12.0, 2))
        let eq = -2.5 * expf(-powf(a / 8.0, 2))
        return trades + westerlies + polar + eq
    }

    /// Prevailing meridional surface wind (m/s, positive northward). In each
    /// hemisphere the trades blow toward the equator, the mid-latitude
    /// westerlies blow poleward, and the polar easterlies blow equatorward.
    @inline(__always)
    static func meridionalWind(_ latDeg: Float) -> Float {
        let a = abs(latDeg)
        let hemi: Float = latDeg >= 0 ? 1 : -1
        let trades = 4.2 * expf(-powf((a - 15.0) / 12.0, 2))
        let westerlies = 4.8 * expf(-powf((a - 47.0) / 14.0, 2))
        let polar = 2.4 * expf(-powf((a - 78.0) / 11.0, 2))
        return hemi * (-trades + westerlies - polar)
    }

    /// Planetary vertical motion (positive = rising air, negative = subsidence).
    /// Rising branches over the equatorial ITCZ and the mid-latitude storm
    /// tracks produce cloud and rain; descending air in the subtropics and near
    /// the poles warms and dries, creating the desert belts.
    @inline(__always)
    static func planetaryLift(_ latDeg: Float) -> Float {
        let a = abs(latDeg)
        let itcz = 0.62 * expf(-powf((a - 6.0) / 10.0, 2))
        let mid = 0.54 * expf(-powf((a - 48.0) / 17.0, 2))
        let subtrop = 0.54 * expf(-powf((a - 27.0) / 11.0, 2))
        let polar = 0.26 * expf(-powf((a - 82.0) / 10.0, 2))
        return itcz + mid - subtrop - polar
    }

    /// Large-scale land/sea/monsoon circulation: blurred ocean influence gives a
    /// pressure/thermal gradient pushing low-level air from nearby ocean onto
    /// land. This is what brings ocean cloud onto eastern continental margins
    /// (e.g. eastern China and the eastern USA), where the zonal westerlies
    /// alone blow offshore.
    static func buildOnshoreWind(ocean: [Float], w: Int, h: Int) -> (u: [Float], v: [Float]) {
        let n = w * h
        var b = ocean
        var tmp = [Float](repeating: 0, count: n)
        for _ in 0..<4 {
            for r in 0..<h {
                let rN = max(r - 1, 0), rS = min(r + 1, h - 1)
                let row = r * w, rowN = rN * w, rowS = rS * w
                for c in 0..<w {
                    let cW = (c - 1 + w) % w, cE = (c + 1) % w
                    let sum = b[row + c] * 2.0
                        + b[row + cW] + b[row + cE]
                        + b[rowN + c] + b[rowS + c]
                        + 0.5 * (b[rowN + cW] + b[rowN + cE] + b[rowS + cW] + b[rowS + cE])
                    tmp[row + c] = sum / 7.0
                }
            }
            b = tmp
        }
        var u = [Float](repeating: 0, count: n)
        var v = [Float](repeating: 0, count: n)
        let scale: Float = 29.0
        for r in 0..<h {
            let rN = max(r - 1, 0), rS = min(r + 1, h - 1)
            let row = r * w, rowN = rN * w, rowS = rS * w
            for c in 0..<w {
                let cW = (c - 1 + w) % w, cE = (c + 1) % w
                let dE = (b[row + cE] - b[row + cW]) * 0.5
                let dN = (b[rowN + c] - b[rowS + c]) * 0.5
                u[row + c] = clampf(-dE * scale, -7.0, 7.0)
                v[row + c] = clampf(-dN * scale, -7.0, 7.0)
            }
        }
        return (u, v)
    }

    /// Orographic vertical velocity from horizontal wind crossing terrain.
    /// `gradEast`/`gradNorth` are terrain slope (m/m). Positive values are
    /// upslope (lifting, condensing) and negative values are downslope
    /// (subsiding, warming and drying in the rain shadow).
    @inline(__always)
    static func orographicLift(windU: Float, windV: Float,
                               gradEast: Float, gradNorth: Float) -> Float {
        let w = windU * gradEast + windV * gradNorth
        return clampf(w * orographicLiftScale, -1.5, 2.0)
    }

    /// Mountains change the wind direction. Flow blowing into a steep slope is
    /// blocked from climbing straight over it and turns to run along the
    /// barrier (contour-parallel deflection), with roughness drag on top.
    @inline(__always)
    static func deflectWind(u: inout Float, v: inout Float,
                            gradEast: Float, gradNorth: Float) {
        let slope = sqrtf(gradEast * gradEast + gradNorth * gradNorth)
        guard slope > 0.0008 else { return }
        let steep = clampf(slope * 34.0, 0, 0.90)
        let inv = 1.0 / slope
        let ux = gradEast * inv
        let uy = gradNorth * inv
        let speed = max(sqrtf(u * u + v * v), 0.01)
        let up = u * ux + v * uy
        if up > 0 {
            // Direction along the mountain contour closest to the incoming flow.
            let along = u * (-uy) + v * ux
            let sgn: Float = along >= 0 ? 1 : -1
            let tx = (-uy) * sgn
            let ty = ux * sgn
            let turn = steep * clampf(up / speed, 0, 1) * 0.78
            u = u * (1.0 - turn) + tx * speed * turn
            v = v * (1.0 - turn) + ty * speed * turn
        }
        let drag = 1.0 - 0.22 * steep
        u *= drag
        v *= drag
    }

    /// Potential evapotranspiration proxy used by the slow ecology layer:
    /// warm air demands much more water than cold polar air.
    @inline(__always)
    static func potentialEvap(temp: Float) -> Float {
        clampf(0.018 * expf((temp - 5.0) / 18.0), 0.005, 0.11)
    }

    /// Shared biome classification from annual temperature, elevation and the
    /// long-term plant-available moisture state (0 = desert-dry, 1 = lush).
    @inline(__always)
    static func classifyBiome(ocean: Float, ice: Float, elev: Float, temp: Float,
                              moist: Float, absLat: Float) -> Biome {
        if ocean > 0.5 {
            return ice > 0.5 ? .seaIce : .ocean
        }
        if ice > 0.55 || absLat > 75 { return .iceCap }
        if elev > 0.76 { return .alpine }
        if temp < 2.5 { return .tundra }
        if temp < 8.5 { return moist > 0.34 ? .borealForest : .tundra }
        if temp < 15.0 { return moist > 0.52 ? .temperateForest : .grassland }
        if temp < 22.0 {
            if moist > 0.58 { return .temperateForest }
            if moist < 0.30 { return .desert }
            if moist < 0.46 { return .grassland }
            return .savanna
        }
        if moist > 0.60 { return .rainforest }
        if moist < 0.30 { return .desert }
        return .savanna
    }

    struct ColumnResult {
        var q: Float
        var cw: Float
        var rain: Float
        var cloud: Float
        var evap: Float
        var instab: Float
    }

    /// One column physics step. The water cycle is driven by clouds that form
    /// over the ocean and are carried by the wind: sea evaporation and warm
    /// moist air build cloud water, lifting (convergence, mountain windward
    /// slopes, storm bands) makes clouds rain efficiently, and rain removes
    /// cloud water from the finite reservoir. Clouds that arrive over land rain
    /// according to how much cloud water actually reaches them; depleted
    /// interiors stay dry, and dry air (dryness ~ 1) evaporates thin cloud
    /// while only a thick cloud shield can still force useful rain.
    @inline(__always)
    static func stepColumn(q inQ: Float, cw inCW: Float, temp: Float,
                           ocean: Bool, soil: Float, windSpeed: Float,
                           conv: Float, oro: Float, stormCloud: Float,
                           planetary: Float, dryness: Float,
                           elevation: Float, hf: Float, hydroScale: Float, dt: Float) -> ColumnResult {
        let windF = 0.55 + min(windSpeed, 35.0) / 25.0
        let warmF = clampf(expf((temp - 8.0) / 24.0), 0.15, 1.7)
        let dry = clampf(dryness, 0, 1)
        let evap: Float
        if ocean {
            evap = 1.10 * warmF * windF * max(0, 1.02 - inQ) * hf * hydroScale
        } else {
            evap = 0.65 * warmF * windF * clampf(soil, 0.04, 1.0)
                * max(0, 0.98 - inQ) * (1.0 - 0.75 * dry) * hf * hydroScale
        }
        var qq = inQ + evap * dt

        // Mountains force air up and cool it: high terrain generates extra
        // orographic cloud/rain even when the regional flow is dry or crosses
        // a ridge from the lee side. Lowlands keep only the wind/lift terms.
        let mtn = smoothstepf(0.08, 0.55, elevation)
        let elevationLift = 0.55 * mtn
        let lift = planetary + 0.85 * conv + 0.80 * oro + 0.30 * stormCloud + elevationLift
        let liftPos = max(0, min(lift, 1.8))
        let subs = max(0, min(-lift, 1.8))
        if subs > 0.001 {
            let dryRate = (0.25 + 0.70 * dry) * subs
            qq *= expf(-dryRate * dt)
        }

        // Relative-humidity saturation threshold: cold air saturates more
        // easily; lifting cools the air and lowers the threshold; subsidence
        // raises it.
        let satBase: Float = 0.80
        let qCond = clampf(satBase - 0.22 * liftPos + 0.12 * subs - 0.14 * mtn, 0.35, 1.08)

        var w = max(0, inCW)
        // Ocean cloud source: warm, windy, moist sea air feeds low cloud.
        // Subtropical subsidence suppresses it, keeping the desert belts dry.
        if ocean {
            let warmSrc = clampf(expf((temp - 5.0) / 22.0), 0.20, 1.8)
            let subsFactor = 1.0 - clampf(subs * 0.75, 0, 0.70)
            let seaCloud = 0.62 * warmSrc * windF * max(0, 1.05 - inQ)
                * subsFactor * (1.0 - 0.55 * dry) * hf * hydroScale
            let add = seaCloud * dt
            w += add
            qq = max(0, qq - add * 0.25)
        }
        // Cloud droplets evaporate in dry or subsiding air.
        if w > 0 {
            let dryAir = max(0, qCond - qq)
            let evapCloud = (0.50 * subs + 0.72 * dryAir + 1.40 * dry) * dt
            let frac = 1.0 - expf(-clampf(evapCloud, 0, 2.0))
            let ev = w * frac
            w -= ev
            qq = min(qq + ev * 0.55, 1.15)
        }
        // Condensation by lifting (and over land by local evapotranspiration).
        if qq > qCond {
            let cond = (qq - qCond) * (1.0 - expf(-dt / 0.16))
            qq -= cond
            w += cond
        }
        w = clampf(w, 0, 1.4)

        // Rain amount comes from the cloud water present: thick cloud rain
        // more, lifting/mountain slopes rain much more, and rain depletes the
        // reservoir so cloud moving on downstream has less left to give.
        let tempRain = clampf((temp + 8.0) / 26.0, 0.30, 1.35)
        let liftRain = 0.34 + 0.62 * liftPos + 0.35 * mtn
        let surfaceF: Float = ocean ? 0.70 : 1.0
        let thickBoost = smoothstepf(0.32, 0.85, w) * 0.75
        let dryFactor = clampf(1.0 - 0.98 * dry + thickBoost * dry, 0, 1)
        var rainRate = w * liftRain * tempRain * surfaceF * hydroScale * dryFactor
        rainRate += max(0, w - 0.55) * 0.35 * tempRain * surfaceF * dryFactor
        if hydroScale > 0 {
            let requested = rainRate * dt
            let loss = min(w, requested)
            w -= loss
            if requested > 1e-9 {
                rainRate *= loss / requested
            } else {
                rainRate = 0
            }
        } else {
            rainRate = 0
        }

        let cov = smoothstepf(0.03, 0.32, w) * 0.92
        let cloud = clampf(max(cov, stormCloud * 0.95 * (1.0 - 0.25 * dry)), 0, 1)
        let instab = clampf((temp - 10.0) / 18.0, 0, 1.2)
            * clampf(qq, 0, 1)
            * (0.55 + 0.45 * clampf(0.5 + lift, 0, 1.25))
        return ColumnResult(q: clampf(qq, 0, 1.15), cw: w, rain: clampf(rainRate, 0, 2.0),
                            cloud: cloud, evap: evap, instab: clampf(instab, 0, 1))
    }
}
