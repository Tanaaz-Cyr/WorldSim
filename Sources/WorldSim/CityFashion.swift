import Foundation
import simd

/// What people wore in each age: the cut of the clothes, their colours and their cloth.
enum CityFashion {
    typealias C = SIMD3<Float>
    /// Colours are linear; w names the material (0 plain weave, 1 stripes, 2 checks, 3 fur, 5 straw, 6 felt, 7 technical, 8 glowing; 4 stretched umbrella cloth, 10 polished wood or metal).
    struct Look { var wear: CityWear; var main: SIMD4<Float>, second: SIMD4<Float>, trim: SIMD4<Float>, top: SIMD4<Float>; var sleeve: C, legs: C, split: Float?; var tight = false, bareLegs = false, bareArms = false }

    private static let linen = [C(0.50, 0.45, 0.35), C(0.42, 0.36, 0.26), C(0.58, 0.54, 0.46)], wool = [C(0.24, 0.17, 0.10), C(0.33, 0.27, 0.19), C(0.15, 0.10, 0.065), C(0.20, 0.18, 0.15)]
    private static let hide = [C(0.24, 0.145, 0.08), C(0.32, 0.21, 0.12), C(0.155, 0.095, 0.055), C(0.36, 0.28, 0.19), C(0.11, 0.075, 0.05)], straw = C(0.50, 0.38, 0.18), leather = C(0.085, 0.045, 0.024), white = C(0.62, 0.60, 0.55), black = C(0.022, 0.021, 0.022)
    private static let plant = [C(0.33, 0.10, 0.045), C(0.36, 0.23, 0.065), C(0.085, 0.125, 0.19), C(0.17, 0.19, 0.075), C(0.26, 0.14, 0.09)]                          // madder, weld, woad, both, bark
    private static let rich = [C(0.24, 0.028, 0.030), C(0.035, 0.065, 0.19), C(0.045, 0.115, 0.055), C(0.30, 0.17, 0.035), C(0.13, 0.035, 0.095), C(0.11, 0.065, 0.040)]
    private static let silk = [C(0.36, 0.16, 0.16), C(0.17, 0.24, 0.33), C(0.42, 0.36, 0.24), C(0.20, 0.27, 0.16), C(0.40, 0.27, 0.13), C(0.27, 0.05, 0.06), C(0.30, 0.22, 0.32)]
    private static let sober = [C(0.030, 0.029, 0.032), C(0.055, 0.045, 0.038), C(0.040, 0.050, 0.070), C(0.095, 0.075, 0.055), C(0.070, 0.070, 0.068), C(0.075, 0.025, 0.028)]
    private static let print = [C(0.42, 0.07, 0.07), C(0.10, 0.24, 0.40), C(0.52, 0.40, 0.12), C(0.12, 0.30, 0.22), C(0.50, 0.24, 0.26), C(0.50, 0.48, 0.44), C(0.07, 0.09, 0.20)]

    /// `nil` leaves the person in the clothes they were scanned in.
    static func look(era: Int, female f: Bool, child kid: Bool, headscarf: Bool, suit: Bool, climate c: CityWardrobe.Climate, east: Bool, rng: inout SplitMix64) -> Look? {
        func r() -> Float { rng.nextFloat() }
        func one(_ p: [C]) -> C { let c = p[min(p.count - 1, Int(rng.nextFloat() * Float(p.count)))] * (0.72 + 0.42 * rng.nextFloat()), l = simd_dot(c, C(0.3, 0.6, 0.1)); return l + (c - l) * (era < 10 ? 0.74 : 0.86) }
        func v(_ c: C, _ k: Float = 0) -> SIMD4<Float> { SIMD4(c, k) }
        let cold = c.temperature < 9, hot = c.temperature > 24, dry = c.biome == .desert, longSleeve: Float = 0.97
        var w = CityWear(), main = v(one(wool)), second = v(one(linen)), trim = v(leather), top = v(one(wool)), sleeve = one(linen), legs = one(wool), split: Float?, tight = false, bareLegs = false, bareArms = false
        func body(_ s: CityWear.Shell) { w.shells.append(s) }

        // Warm Stone Age: both men and women go topless in a simple hide/plant
        // wrap round the waist. The scan body is rendered as bare skin and the
        // garment carries only the lower wrap.
        let warmStone = era == 0 && !kid && (c.biome == .rainforest || c.biome == .savanna
            || (c.biome == .desert && c.temperature >= 15) || abs(c.latitude) < 24 || c.temperature >= 21)
        if warmStone {
            w.wrapOnly = true
            // Short Stone Age wrap around the hips/upper thighs (slot 1 material);
            // slot 0 is the bare torso skin, slot 2 the darker areolae.
            body(.init(hem: f ? 0.34 : 0.32, slot: 1, ease: 0.024, flare: 0.08, folds: 1.8, trim: false, belt: true, waist: 0.98))
            w.sleeve = nil
            w.cloak = 0
            w.drape = false
            w.apron = 0
            w.hood = false
            w.collar = false
            w.hat = .none
            main = v(one(hide), 3)
            second = v(one(hide + plant), 3)
            trim = v(leather)
            top = v(one(hide), 3)
            sleeve = one(hide)
            legs = one(hide)
            split = nil
            tight = true
            bareLegs = true
            bareArms = true
            return Look(wear: w, main: main, second: second, trim: trim, top: top,
                        sleeve: sleeve, legs: legs, split: split, tight: tight,
                        bareLegs: bareLegs, bareArms: bareArms)
        }
        func tunic(_ hem: Float, _ sl: Float, flare: Float = 0.07, folds: Float = 1, trim t: Bool = false) { body(.init(hem: hem, flare: flare, folds: folds, trim: t, belt: true, waist: 0.95)); w.sleeve = .init(length: sl, trim: t) }
        func gown(_ hem: Float, flare: Float, waist: Float = 0.90, hoop: Float = 0, belt: Bool = false, tiers: Int = 0, trim t: Bool = false) { body(.init(hem: hem, flare: flare, folds: 1.3, trim: t, belt: belt, waist: waist, hoop: hoop, tiers: tiers)) }

        if era >= 2, era < 10, dry || (hot && c.biome == .savanna && r() < 0.4) {      // the desert dresses alike for three thousand years: loose, long and light
            body(.init(hem: 0.055, ease: 0.026, flare: 0.09, folds: 1.2, trim: r() < 0.4, belt: !f && r() < 0.6)); w.sleeve = .init(length: longSleeve, ease: 0.018, bell: 0.035)
            main = v(f ? one(plant + [C(0.03, 0.03, 0.035), C(0.10, 0.10, 0.17)]) : one(linen + [white, C(0.36, 0.31, 0.22)]), !f && r() < 0.25 ? 1 : 0); trim = v(one(plant)); top = v(f ? one(plant + linen) : one([white, C(0.42, 0.36, 0.26), C(0.30, 0.09, 0.05)]))
            if f || kid && r() < 0.3 { w.hood = !headscarf } else if !kid || r() < 0.4 { w.hat = .turban }; if !f, !kid, r() < 0.35 { w.cloak = 0.12; second = v(one(wool)) }
            if headscarf { w.hood = false }; return Look(wear: w, main: main, second: second, trim: trim, top: top, sleeve: sleeve, legs: one(linen), split: nil)
        }
        if era >= 2, era < 10, east, r() < 0.92 {      // crossed robes and wide sleeves
            body(.init(hem: f ? 0.05 : kid ? 0.24 : 0.16, ease: 0.020, flare: 0.05, folds: 0.8, trim: true, belt: true, waist: 0.93)); w.sleeve = .init(length: 0.93, ease: 0.02, bell: 0.075, trim: true); w.collar = true
            main = v(one(era < 5 ? plant + linen : silk + rich)); trim = v(one(f ? silk : sober)); second = v(one(linen)); if r() < 0.4, !f || hot { w.hat = .cone; top = v(straw, 5) } else if !f, !kid, r() < 0.5 { w.hat = .cap; top = v(black, 6) }
            return Look(wear: w, main: main, second: second, trim: trim, top: top, sleeve: sleeve, legs: one(linen), split: nil)
        }
        switch era {
        case 0:      // hides and furs, sewn with sinew
            body(.init(hem: f ? 0.20 : 0.27 + 0.06 * r(), ease: 0.022, flare: 0.05, folds: 2.4, belt: r() < 0.7)); w.sleeve = .init(length: cold ? 0.9 : 0.30 + 0.2 * r(), ease: 0.018); main = v(one(hide), 3); second = v(one(hide), 3); trim = v(leather); sleeve = one(hide); legs = one(hide); tight = true
            bareLegs = !cold && r() < 0.6; bareArms = !cold; if cold || (!hot && !kid && r() < 0.45) { w.cloak = 0.30 }; if cold, r() < 0.6 { w.hat = .furCap; top = v(one(hide), 3) } else if r() < 0.35 { w.hat = .band }
        case 1:      // first woven wool and flax
            if f { gown(0.06, flare: 0.13, waist: 0.92, belt: true, tiers: r() < 0.55 ? 4 : 0, trim: true); w.sleeve = .init(length: 0.42, trim: true); if r() < 0.45 { w.cloak = 0.42 } } else { tunic(kid ? 0.33 : 0.27, 0.40, trim: r() < 0.5); if !hot, !kid, r() < 0.45 { w.cloak = 0.24 }; if r() < 0.4 { w.hat = .cap; top = v(one(wool), 6) } }
            main = v(one(linen + wool)); second = v(one(wool + [plant[0]])); trim = v(one(f ? plant : [leather, plant[0]])); sleeve = main.xyz; legs = one(wool); tight = true; bareLegs = !cold; bareArms = !cold
        case 2:      // checked wool, bright borders, cloaks pinned at the shoulder
            if f { gown(0.05, flare: 0.12, belt: true, trim: true); w.sleeve = .init(length: 0.50, trim: true); if r() < 0.6 { w.cloak = 0.34 } } else { tunic(kid ? 0.36 : 0.32, hot ? 0.45 : longSleeve, trim: true); if !hot, !kid, r() < 0.55 { w.cloak = 0.20 } }
            main = v(one(plant + wool), r() < 0.30 ? 2 : 0); second = v(one(plant + wool), 2); trim = v(one(plant)); sleeve = one(linen); legs = one(wool + plant)
        case 3:      // draped white and ochre cloth
            if f { gown(0.045, flare: 0.13, waist: 0.93, belt: true, trim: true); w.sleeve = .init(length: 0.46); w.drape = !kid && r() < 0.65 } else { tunic(kid ? 0.32 : 0.28, 0.44, flare: 0.06, folds: 1.5, trim: r() < 0.6); w.drape = !kid && r() < 0.45 }
            main = v(one(linen + [white, white, plant[1], plant[0]])); second = v(one([white, white, plant[0], plant[2], plant[1]])); trim = v(one([C(0.25, 0.03, 0.05), plant[2], plant[1]])); sleeve = main.xyz; legs = one(linen); tight = true; bareLegs = !cold || f; bareArms = !cold; if !f, !w.drape, r() < 0.25 { w.hat = .straw; top = v(straw, 5) }
        case 4:      // long-sleeved tunics, veils and hooded cloaks
            if f { gown(0.045, flare: 0.13, belt: true, trim: r() < 0.6); w.sleeve = .init(length: longSleeve, bell: 0.02); if !kid || r() < 0.3 { w.hood = !headscarf }; if r() < 0.35 { w.apron = 0.10 } } else { tunic(kid ? 0.36 : 0.30, longSleeve, flare: 0.09, trim: r() < 0.6); if r() < 0.35 { w.hood = true } else if !hot, !kid, r() < 0.5 { w.cloak = 0.22 } else if r() < 0.3 { w.hat = .cap } }
            tight = true; main = v(one(wool + plant)); second = v(one(wool + plant)); trim = v(one(plant + [leather])); top = v(f ? one(linen + [white]) : one(wool + plant), 0); legs = one(wool)
        case 5:      // fitted kirtles, hoods with shoulder capes, deep dyes
            if f { gown(0.035, flare: 0.17, waist: 0.86, trim: r() < 0.6); w.sleeve = .init(length: longSleeve, bell: r() < 0.4 ? 0.07 : 0.004); if !kid || r() < 0.3 { w.hood = !headscarf && r() < 0.75 }; if r() < 0.3 { w.apron = 0.09 }; if !w.hood, !kid { w.hat = .bonnet } } else { tunic(kid ? 0.40 : r() < 0.3 ? 0.10 : 0.36, longSleeve, flare: 0.08, trim: r() < 0.5); if r() < 0.5 { w.hood = true } else { w.hat = r() < 0.45 ? .straw : .cap; } }
            tight = true; main = v(one(rich + plant)); second = v(one(rich)); trim = v(w.hat == .bonnet ? white : one([leather, plant[1], white])); top = w.hat == .straw ? v(straw, 5) : v(f ? one([white, linen[2]]) : one(rich + wool), w.hood ? 0 : 6); legs = one(wool + rich)
        case 6:      // doublets with full sleeves, square-cut gowns
            if f { gown(0.03, flare: 0.20, waist: 0.84, hoop: 0.05, trim: true); w.sleeve = .init(length: longSleeve, puff: 0.020, trim: true); w.apron = r() < 0.4 ? 0.06 : 0; if r() < 0.6, !headscarf { w.hood = true } else { w.hat = .bonnet } } else { body(.init(hem: 0.43, ease: 0.018, flare: 0.05, folds: 1.6, trim: true, belt: true, waist: 0.90)); w.sleeve = .init(length: longSleeve, puff: 0.024, trim: true); w.collar = true; w.hat = r() < 0.7 ? .beret : .cap; if !hot, !kid, r() < 0.4 { w.cloak = 0.42 } }
            main = v(one(rich + silk)); second = v(one(rich)); trim = v(one([C(0.32, 0.22, 0.07), white, black])); top = v(f ? one([white, linen[2], black]) : one([black, rich[0], rich[1], rich[5]]), w.hood ? 0 : 6); legs = one(rich + sober); tight = true
        case 7, 8:      // open coats over waistcoats, breeches and stockings; stays, petticoats and caps
            let late = era == 8
            if f { gown(0.03, flare: 0.16, waist: 0.80, hoop: kid ? 0.05 : late ? 0.14 : 0.09, trim: r() < 0.5); w.sleeve = .init(length: 0.70, bell: 0.035, trim: true); if r() < (late ? 0.35 : 0.6) { w.apron = 0.06 }; if !late, !kid, r() < 0.35 { w.cloak = 0.52 }; if !headscarf { w.hat = w.apron > 0 || r() < 0.6 ? .bonnet : .straw }
                main = v(one(silk + (late ? print : rich)), r() < 0.25 ? 1 : 0); second = v(one(rich + linen)); trim = v(white); top = w.hat == .straw ? v(straw, 5) : v(white); legs = white }
            else { body(.init(hem: late ? 0.45 : 0.40, slot: 1, ease: 0.008, flare: 0.02, folds: 0.4)); body(.init(hem: late ? 0.29 : 0.25, ease: 0.018, flare: late ? 0.06 : 0.11, folds: 1.1, trim: r() < 0.5, open: late ? 1.15 : 0.62, openTop: 0.42)); w.sleeve = .init(length: longSleeve, ease: 0.012, bell: late ? 0.006 : 0.022, trim: true); w.collar = true
                w.hat = r() < 0.72 && !kid ? .tricorne : r() < 0.5 ? .straw : .none; main = v(one(late ? silk + sober + rich : rich + sober)); second = v(one(silk + linen)); trim = v(one([white, C(0.32, 0.22, 0.07), black])); top = w.hat == .straw ? v(straw, 5) : v(black, 6); sleeve = one(sober + linen); legs = white * 0.85; split = -1; tight = true }
        case 9:      // frock coats and top hats, shirtsleeves and caps, dark full dresses
            if f { gown(0.025, flare: 0.17, waist: 0.80, hoop: kid ? 0.04 : 0.13, trim: r() < 0.5); w.sleeve = .init(length: longSleeve, puff: 0.012, trim: true); w.collar = true; if r() < 0.35 { w.apron = 0.06 }; if !kid, r() < 0.4 { w.cloak = 0.50 }; if !headscarf { w.hat = .bonnet }; main = v(one(sober + rich), r() < 0.3 ? (r() < 0.5 ? 1 : 2) : 0); second = v(one(sober + wool), 2); trim = v(one([white, black])); top = v(one([white, black, C(0.24, 0.17, 0.10)])); legs = black * 1.6 }
            else if !kid, r() < 0.55 { body(.init(hem: 0.475, slot: 1, ease: 0.006, flare: 0.01, folds: 0.2)); body(.init(hem: 0.29, ease: 0.018, flare: 0.05, folds: 0.6, open: 0.50, openTop: 0.40)); w.sleeve = .init(length: longSleeve, ease: 0.010); w.collar = true; w.hat = r() < 0.62 ? .topHat : .bowler; main = v(one(sober)); second = v(one(silk + sober)); trim = v(white); top = v(black, 6); legs = one(sober); sleeve = main.xyz }
            else { body(.init(hem: 0.475, slot: 1, ease: 0.012, flare: 0.01, folds: 0.4)); body(.init(hem: 0.46, ease: 0.020, flare: 0.012, folds: 0.2, openTop: 0.36, waist: 0.95)); w.sleeve = .init(length: longSleeve, slot: 1, ease: 0.010); w.hat = r() < 0.85 ? .flatCap : .none; main = v(one(sober + wool), r() < 0.35 ? 2 : 0); second = v(one([white, linen[0], C(0.30, 0.34, 0.38)]), r() < 0.35 ? 1 : 0); top = v(one(sober + wool), r() < 0.4 ? 2 : 6); legs = one(sober + wool); sleeve = second.xyz }
        case 10 where suit && !f, 11 where suit && !f:      // the scanned suits are right as they are; they only lack a hat
            guard r() < (era == 10 ? 0.85 : 0.5) else { return nil }
            w.hat = r() < 0.65 ? .fedora : era == 10 ? .bowler : .fedora; top = v(one(sober + [C(0.16, 0.12, 0.08)]), 6)
        case 10:     // 1880s to 1940s: calf-length dresses, coats, waistcoats, caps
            if f { gown(kid ? 0.29 : 0.19, flare: 0.07, waist: 0.92, belt: r() < 0.6, trim: r() < 0.4); w.sleeve = .init(length: cold ? longSleeve : 0.5 + 0.47 * r()); w.collar = r() < 0.6; if !headscarf, r() < 0.7, !kid { w.hat = .cloche }; main = v(one(silk + sober + print), r() < 0.25 ? 2 : r() < 0.2 ? 1 : 0); trim = v(one([white, black, leather])); top = v(one(sober + silk), 6); bareLegs = !cold; bareArms = !cold; legs = one(sober); sleeve = main.xyz }
            else if cold && r() < 0.7 || r() < 0.40 { body(.init(hem: 0.475, slot: 1, ease: 0.006, flare: 0.01, folds: 0.2)); body(.init(hem: cold ? 0.24 : 0.42, ease: 0.018, flare: 0.035, folds: 0.4, open: 0.22, openTop: 0.40, waist: 0.96)); w.sleeve = .init(length: longSleeve, ease: 0.010); w.collar = true; w.hat = kid ? .flatCap : r() < 0.6 ? .fedora : .bowler; main = v(one(sober + wool), r() < 0.2 ? 2 : 0); second = v(one([white, sober[2], sober[4]])); trim = v(white); top = v(one(sober), 6); legs = one(sober); sleeve = main.xyz }
            else { body(.init(hem: 0.475, slot: 1, ease: 0.012, flare: 0.01, folds: 0.4)); body(.init(hem: 0.46, ease: 0.018, flare: 0.01, folds: 0.2, openTop: 0.38, waist: 0.95)); w.sleeve = .init(length: longSleeve, slot: 1, ease: 0.010); w.collar = true; w.hat = r() < 0.75 ? .flatCap : .none; main = v(one(sober + wool), r() < 0.3 ? 2 : 0); second = v(one([white, white, C(0.30, 0.34, 0.38)])); trim = v(one([white, rich[0], sober[2]])); top = v(one(sober + wool), 2); legs = one(sober + wool); sleeve = second.xyz }
        case 11:     // 1940s to 1970s: swing skirts, prints, coats and hats
            if f { if r() < 0.25 { return nil }; gown(kid ? 0.33 : 0.27, flare: 0.15, waist: 0.84, hoop: 0.03, belt: true); w.sleeve = .init(length: cold ? longSleeve : 0.30); w.collar = true; if !headscarf, !kid, r() < 0.3 { w.hood = true }; main = v(one(print), [0, 0, 1, 2][Int(r() * 3.99)]); trim = v(one([white, black, print[0]])); top = v(one(print)); bareLegs = !cold; bareArms = !cold; legs = one(sober); sleeve = main.xyz }
            else { if r() < (cold ? 0.3 : 0.6) { return nil }; body(.init(hem: 0.475, slot: 1, ease: 0.006, flare: 0.01, folds: 0.2)); body(.init(hem: cold ? 0.27 : 0.43, ease: 0.018, flare: 0.02, folds: 0.3, open: 0.18, openTop: 0.32)); w.sleeve = .init(length: longSleeve, ease: 0.010); w.collar = true; w.hat = kid || r() < 0.4 ? .none : .fedora; main = v(one(sober + [C(0.22, 0.18, 0.12), C(0.14, 0.15, 0.16)]), r() < 0.2 ? 2 : 0); second = v(one([white, C(0.30, 0.36, 0.42)])); trim = v(one([white, rich[0]])); top = v(one(sober + [C(0.16, 0.12, 0.08)]), 6); legs = main.xyz; sleeve = main.xyz }
        case 13:     // clean technical cloth with lit seams
            if r() < 0.30 { return nil }; let pale = r() < 0.6, tone = pale ? one([C(0.52, 0.53, 0.55), C(0.34, 0.37, 0.41), C(0.48, 0.45, 0.40)]) : one([C(0.030, 0.034, 0.042), C(0.035, 0.070, 0.105), C(0.10, 0.035, 0.030)])
            body(.init(hem: f ? 0.34 + 0.10 * r() : 0.44, ease: 0.006, flare: f ? 0.05 : 0.015, folds: 0.15, trim: true, waist: 0.95, neck: -0.010, band: 0.010)); w.sleeve = .init(length: longSleeve, ease: 0.003, bell: 0)
            main = v(tone, 7); second = v(pale ? C(0.055, 0.062, 0.075) : tone * 0.45, 7); trim = v(one([C(0.10, 0.55, 0.75), C(0.75, 0.42, 0.10), C(0.55, 0.60, 0.65), C(0.25, 0.65, 0.35)]), 8); legs = pale ? C(0.10, 0.105, 0.115) : tone * 1.4; sleeve = second.xyz; if cold, r() < 0.5 { w.cloak = 0.36 }
        default: return nil }
        if hot, w.cloak > 0 { w.cloak = 0 }
        if kid { if w.hat == .topHat || w.hat == .tricorne || w.hat == .fedora || w.hat == .bowler { w.hat = .none }; if w.hat != .none, r() < 0.45 { w.hat = .none } }
        if w.hood { w.hat = .none }
        return Look(wear: w, main: main, second: second, trim: trim, top: top, sleeve: sleeve, legs: legs, split: split, tight: tight, bareLegs: bareLegs, bareArms: bareArms)
    }
}
private extension SIMD4 where Scalar == Float { var xyz: SIMD3<Float> { SIMD3(x, y, z) } }
