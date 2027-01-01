import Foundation
import simd

/// What people wore in each age: the cut of the clothes, their colours and their cloth.
enum CityFashion {
    typealias C = SIMD3<Float>
    /// Colours are linear; w names the material (0 plain weave, 1 stripes, 2 checks, 3 fur, 5 straw, 6 felt, 7 technical, 8 glowing; 4 stretched umbrella cloth, 10 polished wood or metal).
    struct Look: Equatable, Codable { var wear: CityWear; var main: SIMD4<Float>, second: SIMD4<Float>, trim: SIMD4<Float>, top: SIMD4<Float>; var sleeve: C, legs: C, split: Float?; var tight = false, bareLegs = false, bareArms = false, bare = C(0.3, 0.2, 0.15)
        /// Colours of a cloak and of an apron; without them a cloak takes the second colour and an apron that of the hat.
        var over: SIMD4<Float>?, apron: SIMD4<Float>?
        /// Aprons are of cloth, whatever the hat is made of.
        var bib: SIMD4<Float> { apron ?? ([3, 5, 6].contains(Int(top.w + 0.5)) ? top.w > 4.5 && top.w < 5.5 ? SIMD4(0.24, 0.17, 0.10, 0) : SIMD4(top.x, top.y, top.z, 0) : top) } }

    private static let linen = [C(0.50, 0.45, 0.35), C(0.42, 0.36, 0.26), C(0.58, 0.54, 0.46)], wool = [C(0.24, 0.17, 0.10), C(0.33, 0.27, 0.19), C(0.15, 0.10, 0.065), C(0.20, 0.18, 0.15)]
    private static let hide = [C(0.24, 0.145, 0.08), C(0.32, 0.21, 0.12), C(0.155, 0.095, 0.055), C(0.36, 0.28, 0.19), C(0.11, 0.075, 0.05)], straw = C(0.50, 0.38, 0.18), leather = C(0.085, 0.045, 0.024), white = C(0.62, 0.60, 0.55), black = C(0.022, 0.021, 0.022)
    private static let plant = [C(0.33, 0.10, 0.045), C(0.36, 0.23, 0.065), C(0.085, 0.125, 0.19), C(0.17, 0.19, 0.075), C(0.26, 0.14, 0.09)]                          // madder, weld, woad, both, bark
    private static let rich = [C(0.24, 0.028, 0.030), C(0.035, 0.065, 0.19), C(0.045, 0.115, 0.055), C(0.30, 0.17, 0.035), C(0.13, 0.035, 0.095), C(0.11, 0.065, 0.040)]
    private static let silk = [C(0.36, 0.16, 0.16), C(0.17, 0.24, 0.33), C(0.42, 0.36, 0.24), C(0.20, 0.27, 0.16), C(0.40, 0.27, 0.13), C(0.27, 0.05, 0.06), C(0.30, 0.22, 0.32)]
    private static let sober = [C(0.030, 0.029, 0.032), C(0.055, 0.045, 0.038), C(0.040, 0.050, 0.070), C(0.095, 0.075, 0.055), C(0.070, 0.070, 0.068), C(0.075, 0.025, 0.028)]
    private static let print = [C(0.42, 0.07, 0.07), C(0.10, 0.24, 0.40), C(0.52, 0.40, 0.12), C(0.12, 0.30, 0.22), C(0.50, 0.24, 0.26), C(0.50, 0.48, 0.44), C(0.07, 0.09, 0.20)]

    /// Every age dresses in its own way, everywhere. `nil` leaves people in the clothes they were scanned in: those of the Information Age.
    static func look(era: Int, female f: Bool, child kid: Bool, headscarf: Bool, climate c: CityWardrobe.Climate, east: Bool, rng: inout SplitMix64) -> Look? {
        func r() -> Float { rng.nextFloat() }
        func one(_ p: [C]) -> C { let c = p[min(p.count - 1, Int(rng.nextFloat() * Float(p.count)))] * (0.72 + 0.42 * rng.nextFloat()), l = simd_dot(c, C(0.3, 0.6, 0.1)); return l + (c - l) * (era < 10 ? 0.74 : 0.86) }
        func v(_ c: C, _ k: Float = 0) -> SIMD4<Float> { SIMD4(c, k) }
        let cold = c.temperature < 9, hot = c.temperature > 24, dry = c.biome == .desert, longSleeve: Float = 0.97
        var w = CityWear(), main = v(one(wool)), second = v(one(linen)), trim = v(leather), top = v(one(wool)), sleeve = one(linen), legs = one(wool), split: Float?, tight = false, bareLegs = false, bareArms = false
        func body(_ s: CityWear.Shell) { w.shells.append(s) }

        // Warm Stone Age: a hide round the hips, and for women another wound round the chest.
        let warmStone = era == 0 && !kid && (c.biome == .rainforest || c.biome == .savanna
            || (c.biome == .desert && c.temperature >= 15) || abs(c.latitude) < 24 || c.temperature >= 21)
        if warmStone {
            w.wrapOnly = true
            // Short Stone Age wrap around the hips/upper thighs (slot 1 material);
            // slot 0 is the skin, slot 2 the belt.
            body(.init(hem: f ? 0.34 : 0.32, slot: 1, ease: 0.018, flare: 0.05, folds: 1.5, trim: false, belt: true, waist: 0.98))
            w.sleeve = nil
            w.cloak = 0
            w.drape = false
            w.apron = 0
            w.hood = false
            w.collar = false
            w.hat = .none
            main = v(one(hide), 3)
            second = v(one(hide), 3)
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

        let ochre = C(0.36, 0.23, 0.065), indigo = C(0.045, 0.060, 0.15), gilt = C(0.32, 0.22, 0.07)
        func done() -> Look { if w.hood || headscarf { w.hat = .none }; if hot { w.cloak = 0 }; if headscarf { w.hood = false }; return Look(wear: w, main: main, second: second, trim: trim, top: top, sleeve: sleeve, legs: legs, split: split, tight: tight, bareLegs: bareLegs, bareArms: bareArms) }
        /// A robe from neck to ankle; `over` adds an open coat in the main cloth over a robe in the second.
        func robe(_ hem: Float, ease: Float = 0.022, flare: Float = 0.08, folds: Float = 1.2, belt: Bool = false, trim t: Bool = false, over: Float? = nil, open: Float = 0.5) {
            if let o = over { body(.init(hem: hem, slot: 1, ease: 0.012, flare: flare * 0.6, folds: folds, belt: belt)); body(.init(hem: o, ease: ease + 0.008, flare: flare, folds: folds, trim: t, open: open, openTop: 0.38)) }
            else { body(.init(hem: hem, ease: ease, flare: flare, folds: folds, trim: t, belt: belt)) }
        }
        // The desert dresses loose, long and light, but no two ages alike.
        if era >= 2, era < 12, dry && (era < 10 || r() < 0.6) || (hot && c.biome == .savanna && era < 10 && r() < 0.4) {
            legs = one(linen); let pale = v(one(linen + [white, C(0.36, 0.31, 0.22)]))
            switch era {
            case 2:      // short belted tunics with fringed, chequered wraps
                if f { robe(0.06, flare: 0.05, folds: 0.5, belt: true, trim: true); w.sleeve = .init(length: 0.40, trim: true); w.drape = !kid && r() < 0.4 } else { tunic(kid ? 0.33 : 0.29, 0.40, trim: true); w.cloak = kid ? 0 : 0.24; w.hat = .band; bareLegs = true; tight = true; bareArms = true }
                main = v(one(f ? [plant[0], ochre, plant[4]] : linen + [ochre])); second = v(one(plant), 2); trim = v(one([plant[0], indigo])); top = v(one([plant[0], ochre]))
            case 3:      // white cloth to the ankle, a coloured mantle over the shoulder
                robe(f ? 0.045 : 0.10, flare: 0.07, folds: 1.5, belt: true, trim: true); w.sleeve = .init(length: 0.55, trim: true); w.drape = !kid; if f, r() < 0.4 { w.hood = true; w.drape = false } else if !f, r() < 0.4 { w.hat = .band }
                main = v(one([white, white, linen[2]])); second = v(one(plant + [ochre])); trim = v(one([plant[0], indigo, ochre])); top = v(one(f ? [white, ochre] : [plant[0], indigo]))
            case 4:      // plain loose robes, turbans and veils
                robe(0.055, ease: 0.026, flare: 0.09); w.sleeve = .init(length: longSleeve, ease: 0.018, bell: 0.035); if f { w.hood = true } else if !kid { w.hat = .turban; if r() < 0.35 { w.cloak = 0.12 } }
                main = f ? v(one([C(0.10, 0.10, 0.17), plant[4], plant[3]])) : pale; second = v(one(wool)); trim = v(one(plant)); top = v(one(f ? plant + linen : [white, white, linen[2]]))
            case 5:      // broad sleeves with woven bands, wide sashes
                robe(0.05, ease: 0.028, flare: 0.11, belt: true, trim: true); w.sleeve = .init(length: 0.92, ease: 0.020, bell: 0.085, trim: true); if f { w.hood = r() < 0.75 } else if !kid { w.hat = .turban; if r() < 0.4 { w.cloak = 0.08 } }
                main = v(one(rich + [indigo])); second = v(one(rich)); trim = v(one([gilt, ochre, white])); top = v(one(f ? [white, linen[2], rich[4]] : [white, rich[0], rich[2]]))
            case 6:      // long kaftans hanging open over a striped robe
                robe(0.05, over: 0.07, open: 0.55); w.sleeve = .init(length: longSleeve, ease: 0.016, bell: 0.030, trim: true); if f { w.hat = .cap } else if !kid { w.hat = .turban }
                main = v(one(silk + rich)); second = v(one([white, linen[2], silk[2]]), 1); trim = v(one([gilt, black])); top = v(one(f ? rich : [white, C(0.45, 0.42, 0.36)]), f ? 6 : 0)
            case 7:      // knee-length coats over full trousers, a bright sash
                if f { robe(0.05, flare: 0.10, belt: true); w.apron = 0.09; w.hood = true; w.sleeve = .init(length: longSleeve, bell: 0.012) } else { body(.init(hem: kid ? 0.36 : 0.30, ease: 0.020, flare: 0.09, folds: 1.0, trim: true, belt: true, openTop: 0.18, waist: 0.92)); w.sleeve = .init(length: longSleeve, ease: 0.012, bell: 0.004, trim: true); w.hat = kid ? .cap : r() < 0.7 ? .turban : .cap }
                main = v(one(f ? plant + silk : [rich[1], rich[2], C(0.20, 0.13, 0.05), rich[5]])); second = v(one(silk), 1); trim = v(one([rich[0], ochre])); top = v(one(f ? [white, silk[0]] : [C(0.40, 0.34, 0.22), rich[0]]), w.hat == .cap ? 6 : 0); legs = one([white, linen[0], linen[2]])
            case 8:      // striped robes under a sleeveless mantle
                robe(0.045, belt: !f, over: 0.05, open: 0.9); w.sleeve = .init(length: longSleeve, slot: 1, ease: 0.016, bell: 0.045); w.collar = true; if f { w.hood = true } else if !kid { w.hat = .turban }
                main = v(one(f ? [black, rich[4], indigo] : [C(0.16, 0.10, 0.05), black, C(0.30, 0.24, 0.15)])); second = v(one(silk + [white]), 1); trim = v(one([gilt, white])); top = v(one(f ? [black, C(0.10, 0.10, 0.17)] : [C(0.46, 0.44, 0.38), rich[2]]))
            case 9:      // a short braided jacket over a white robe, a red felt cap
                body(.init(hem: 0.05, slot: 1, ease: 0.016, flare: 0.07, folds: 1.2, belt: !f)); body(.init(hem: 0.52, ease: 0.024, flare: 0.02, folds: 0.3, trim: true, open: 0.42, openTop: 0.34)); w.sleeve = .init(length: longSleeve, ease: 0.014, bell: 0.010, trim: true); w.collar = !f; if f { w.hood = true } else { w.hat = .cap }
                main = v(one([black, rich[1], C(0.10, 0.06, 0.04)])); second = v(one([white, white, linen[2]])); trim = v(one([gilt, rich[0]])); top = f ? v(one([white, black])) : v(C(0.22, 0.020, 0.022), 6); if f { second = v(one(print), r() < 0.5 ? 1 : 0) }
            case 10:      // a town jacket over the robe
                body(.init(hem: 0.06, slot: 1, ease: 0.014, flare: 0.05, folds: 0.8)); body(.init(hem: 0.43, ease: 0.022, flare: 0.02, folds: 0.3, open: 0.22, openTop: 0.40)); w.sleeve = .init(length: longSleeve, ease: 0.010); w.collar = true; if f { w.hood = true } else { w.hat = r() < 0.5 ? .cap : .turban }
                main = v(one(sober)); second = v(one(f ? silk + sober : [white, linen[2], C(0.30, 0.32, 0.34)])); trim = v(white); top = w.hat == .cap ? v(C(0.20, 0.02, 0.022), 6) : v(one([white, black]))
            default:      // collared shirt-robes and printed scarves
                robe(f ? 0.10 : 0.07, ease: 0.016, flare: 0.04, folds: 0.4, belt: f); w.sleeve = .init(length: longSleeve, ease: 0.010, bell: 0.002); w.collar = true; if f { w.hood = r() < 0.7 }
                main = v(one(f ? print : [white, C(0.36, 0.40, 0.42), C(0.40, 0.35, 0.26), C(0.22, 0.24, 0.26)]), f && r() < 0.5 ? 1 : 0); trim = v(one([white, black])); top = v(one(print))
            }
            if !bareArms { sleeve = w.sleeve?.slot == 1 ? second.xyz : main.xyz }; return done()
        }
        // Crossed robes and wide sleeves in the east, cut anew in every age.
        if era >= 2, era < 10, east, r() < 0.92 {
            legs = one(linen); w.collar = true
            switch era {
            case 2:      // plain wrapped tunics tied at the waist
                body(.init(hem: f ? 0.10 : kid ? 0.32 : 0.28, ease: 0.016, flare: 0.05, folds: 0.8, trim: true, belt: true, waist: 0.93)); w.sleeve = .init(length: 0.80, ease: 0.014, bell: 0.02, trim: true); if !f { if hot || r() < 0.4 { w.hat = .cone; top = v(straw, 5) } else { w.hat = .band; top = v(one(plant)) } }; main = v(one(plant + linen + wool)); trim = v(one([plant[2], plant[4], leather])); tight = !f
            case 3:      // layered robes to the ground with sleeves like bags
                body(.init(hem: f ? 0.035 : 0.06, ease: 0.024, flare: 0.09, folds: 1.0, trim: true, belt: true, waist: 0.93)); w.sleeve = .init(length: 0.93, ease: 0.022, bell: 0.11, trim: true); if !f, !kid, r() < 0.6 { w.hat = .cap; top = v(black, 6) }; main = v(one([plant[0], plant[2], C(0.10, 0.03, 0.03), linen[0], black])); trim = v(one([plant[0], black, ochre])); second = v(one(linen))
            case 4:      // high-waisted skirts and shawls; round-necked robes with a leather belt
                if f { body(.init(hem: 0.035, ease: 0.016, flare: 0.14, folds: 1.6, trim: false, belt: true, waist: 0.98)); w.sleeve = .init(length: longSleeve, ease: 0.010, bell: 0.045); w.drape = !kid; main = v(one([rich[0], silk[0], rich[2], ochre]), r() < 0.5 ? 1 : 0); second = v(one(silk)) } else { body(.init(hem: kid ? 0.24 : 0.14, ease: 0.018, flare: 0.05, folds: 0.6, belt: true, waist: 0.94)); w.sleeve = .init(length: longSleeve, ease: 0.012, bell: 0.012); w.collar = false; w.hat = kid ? .none : .cap; top = v(black, 6); main = v(one([rich[0], rich[1], rich[2], C(0.30, 0.17, 0.035)])) }; trim = v(leather)
            case 5:      // a long open coat over a pale robe
                robe(f ? 0.04 : 0.08, ease: 0.018, flare: 0.05, folds: 0.7, belt: true, trim: true, over: f ? 0.08 : 0.12, open: 0.42); w.sleeve = .init(length: 0.95, ease: 0.016, bell: 0.055, trim: true); main = v(one(f ? silk : sober + [rich[1], rich[2]])); second = v(one([white, linen[2], silk[1]])); trim = v(one(f ? rich : [black, white])); if !f, !kid, r() < 0.6 { w.hat = .cap; top = v(black, 6) }
            case 6:      // short jackets over pleated skirts; broad robes with a panel
                if f { body(.init(hem: 0.03, slot: 1, ease: 0.014, flare: 0.19, folds: 2.0, trim: true)); body(.init(hem: 0.50, ease: 0.018, flare: 0.03, folds: 0.4, trim: true, waist: 0.95)); w.sleeve = .init(length: longSleeve, ease: 0.012, bell: 0.050, trim: true); main = v(one(silk)); second = v(one([rich[0], rich[1], rich[2], rich[4]])) } else { body(.init(hem: 0.07, ease: 0.026, flare: 0.10, folds: 0.7, trim: true, belt: true)); w.sleeve = .init(length: longSleeve, ease: 0.020, bell: 0.070, trim: true); w.apron = kid ? 0 : 0.30; w.hat = kid ? .none : .cap; top = v(black, 6); main = v(one([rich[0], rich[1], rich[5]])); second = v(one([gilt, silk[4]])) }; trim = v(one([gilt, white, black]))
            case 7:      // slim, side-fastened gowns with horse-hoof cuffs
                body(.init(hem: f ? 0.05 : kid ? 0.20 : 0.10, ease: 0.012, flare: 0.05, folds: 0.3, trim: true, waist: 0.96)); w.sleeve = .init(length: longSleeve, ease: 0.008, bell: 0.020, trim: true); main = v(one(f ? silk + rich : [indigo, rich[1], C(0.12, 0.08, 0.05), rich[2]])); trim = v(one(f ? [black, gilt] : [black, indigo])); if !f, !kid { w.hat = r() < 0.6 ? .cone : .furCap; top = w.hat == .cone ? v(C(0.26, 0.03, 0.03), 6) : v(black, 3) }
            case 8:      // broad embroidered tunics over skirts and trousers
                if f { body(.init(hem: 0.03, slot: 1, ease: 0.012, flare: 0.13, folds: 1.8)); body(.init(hem: 0.34, ease: 0.024, flare: 0.07, folds: 0.3, trim: true)); w.sleeve = .init(length: 0.80, ease: 0.020, bell: 0.080, trim: true) } else { body(.init(hem: 0.08, slot: 1, ease: 0.012, flare: 0.05, folds: 0.4)); body(.init(hem: 0.44, ease: 0.022, flare: 0.03, folds: 0.3, trim: true, openTop: 0.0)); w.sleeve = .init(length: 0.90, ease: 0.014, bell: 0.030, trim: true); w.hat = kid ? .none : .cap }
                main = v(one(f ? silk + print : [rich[1], black, C(0.16, 0.08, 0.10)])); second = v(one(f ? rich : [silk[1], indigo, C(0.24, 0.24, 0.25)])); trim = v(one([gilt, white, black])); top = v(black, 6)
            default:      // dark gowns under a sleeveless waistcoat, western hats
                body(.init(hem: f ? 0.12 : 0.09, slot: 1, ease: 0.012, flare: 0.04, folds: 0.3)); body(.init(hem: 0.50, ease: 0.020, flare: 0.01, folds: 0.2, trim: f, openTop: f ? 0 : 0.12, waist: 0.96)); w.sleeve = .init(length: longSleeve, slot: 1, ease: 0.010, bell: f ? 0.030 : 0.008); w.hat = f || kid ? .none : r() < 0.5 ? .bowler : .cap
                main = v(one(f ? rich + sober : sober)); second = v(one(f ? silk + print : [indigo, C(0.20, 0.21, 0.22), C(0.10, 0.12, 0.17)]), f && r() < 0.4 ? 1 : 0); trim = v(one([black, white])); top = v(black, 6)
            }
            sleeve = w.sleeve?.slot == 1 ? second.xyz : main.xyz; return done()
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
        case 7:      // long full-skirted coats with great cuffs and sashes; aprons, caps and capes
            if f { gown(0.035, flare: 0.17, waist: 0.84, hoop: kid ? 0.03 : 0.06); w.sleeve = .init(length: 0.72, bell: 0.050, trim: true); w.apron = r() < 0.65 ? 0.06 : 0; if !kid, r() < 0.45 { w.cloak = 0.50 }; w.hat = .bonnet; main = v(one(rich + plant)); second = v(one([white, linen[2], rich[1]])); trim = v(white); top = v(white); legs = white }
            else { body(.init(hem: 0.40, slot: 1, ease: 0.008, flare: 0.02, folds: 0.4)); body(.init(hem: 0.22, ease: 0.020, flare: 0.13, folds: 1.4, trim: true, belt: r() < 0.6, open: 0.50, openTop: 0.36)); w.sleeve = .init(length: longSleeve, ease: 0.014, bell: 0.040, trim: true); w.hat = r() < 0.75 && !kid ? .tricorne : .none
                main = v(one([rich[0], rich[1], rich[2], C(0.13, 0.08, 0.045), C(0.20, 0.13, 0.07)])); second = v(one([linen[0], C(0.32, 0.24, 0.12), rich[5]])); trim = v(one([gilt, gilt, white])); top = v(black, 6); sleeve = one(linen); legs = one([linen[1], sober[1]]); split = -1; tight = true }
        case 8:      // light silks: wide flounced gowns and straw hats, slim striped coats cut away at the front
            if f { gown(0.03, flare: 0.15, waist: 0.78, hoop: kid ? 0.05 : 0.16, tiers: r() < 0.6 ? 3 : 0, trim: true); w.sleeve = .init(length: 0.55, bell: 0.060, trim: true); w.hat = r() < 0.55 ? .straw : .none; w.collar = true; main = v(one(silk + [C(0.46, 0.44, 0.38), silk[1]]), r() < 0.5 ? 1 : 0); second = v(one(silk)); trim = v(one([white, silk[0]])); top = v(straw, 5); legs = white }
            else { body(.init(hem: 0.46, slot: 1, ease: 0.008, flare: 0.02, folds: 0.4)); body(.init(hem: 0.30, ease: 0.013, flare: 0.04, folds: 0.6, trim: r() < 0.4, open: 1.25, openTop: 0.44, waist: 0.93)); w.sleeve = .init(length: longSleeve, ease: 0.009, bell: 0.002, trim: true); w.collar = true; w.hat = kid ? .none : r() < 0.25 ? .topHat : r() < 0.35 ? .tricorne : .none
                main = v(one(silk + [C(0.12, 0.16, 0.24), C(0.16, 0.20, 0.12)]), r() < 0.45 ? 1 : 0); second = v(one([white, silk[2], silk[0]])); trim = v(white); top = v(black, 6); sleeve = one(silk); legs = white * 0.85; split = -1; tight = true }
        case 9:      // frock coats and top hats, shirtsleeves and caps, dark full dresses
            if f { gown(0.025, flare: 0.17, waist: 0.80, hoop: kid ? 0.04 : 0.13, trim: r() < 0.5); w.sleeve = .init(length: longSleeve, puff: 0.012, trim: true); w.collar = true; if r() < 0.35 { w.apron = 0.06 }; if !kid, r() < 0.4 { w.cloak = 0.50 }; if !headscarf { w.hat = .bonnet }; main = v(one(sober + rich), r() < 0.3 ? (r() < 0.5 ? 1 : 2) : 0); second = v(one(sober + wool), 2); trim = v(one([white, black])); top = v(one([white, black, C(0.24, 0.17, 0.10)])); legs = black * 1.6 }
            else if !kid, r() < 0.55 { body(.init(hem: 0.475, slot: 1, ease: 0.006, flare: 0.01, folds: 0.2)); body(.init(hem: 0.29, ease: 0.018, flare: 0.05, folds: 0.6, open: 0.50, openTop: 0.40)); w.sleeve = .init(length: longSleeve, ease: 0.010); w.collar = true; w.hat = r() < 0.62 ? .topHat : .bowler; main = v(one(sober)); second = v(one(silk + sober)); trim = v(white); top = v(black, 6); legs = one(sober); sleeve = main.xyz }
            else { body(.init(hem: 0.475, slot: 1, ease: 0.012, flare: 0.01, folds: 0.4)); body(.init(hem: 0.46, ease: 0.020, flare: 0.012, folds: 0.2, openTop: 0.36, waist: 0.95)); w.sleeve = .init(length: longSleeve, slot: 1, ease: 0.010); w.hat = r() < 0.85 ? .flatCap : .none; main = v(one(sober + wool), r() < 0.35 ? 2 : 0); second = v(one([white, linen[0], C(0.30, 0.34, 0.38)]), r() < 0.35 ? 1 : 0); top = v(one(sober + wool), r() < 0.4 ? 2 : 6); legs = one(sober + wool); sleeve = second.xyz }
        case 10:     // 1880s to 1940s: calf-length dresses, coats, waistcoats, caps
            if f { gown(kid ? 0.29 : 0.19, flare: 0.07, waist: 0.92, belt: r() < 0.6, trim: r() < 0.4); w.sleeve = .init(length: cold ? longSleeve : 0.5 + 0.47 * r()); w.collar = r() < 0.6; if !headscarf, r() < 0.7, !kid { w.hat = .cloche }; main = v(one(silk + sober + print), r() < 0.25 ? 2 : r() < 0.2 ? 1 : 0); trim = v(one([white, black, leather])); top = v(one(sober + silk), 6); bareLegs = !cold; bareArms = !cold; legs = one(sober); sleeve = main.xyz }
            else if cold && r() < 0.7 || r() < 0.40 { body(.init(hem: 0.475, slot: 1, ease: 0.006, flare: 0.01, folds: 0.2)); body(.init(hem: cold ? 0.24 : 0.42, ease: 0.018, flare: 0.035, folds: 0.4, open: 0.22, openTop: 0.40, waist: 0.96)); w.sleeve = .init(length: longSleeve, ease: 0.010); w.collar = true; w.hat = kid ? .flatCap : r() < 0.6 ? .fedora : .bowler; main = v(one(sober + wool), r() < 0.2 ? 2 : 0); second = v(one([white, sober[2], sober[4]])); trim = v(white); top = v(one(sober), 6); legs = one(sober); sleeve = main.xyz }
            else { body(.init(hem: 0.475, slot: 1, ease: 0.012, flare: 0.01, folds: 0.4)); body(.init(hem: 0.46, ease: 0.018, flare: 0.01, folds: 0.2, openTop: 0.38, waist: 0.95)); w.sleeve = .init(length: longSleeve, slot: 1, ease: 0.010); w.collar = true; w.hat = r() < 0.75 ? .flatCap : .none; main = v(one(sober + wool), r() < 0.3 ? 2 : 0); second = v(one([white, white, C(0.30, 0.34, 0.38)])); trim = v(one([white, rich[0], sober[2]])); top = v(one(sober + wool), 2); legs = one(sober + wool); sleeve = second.xyz }
        case 11:     // 1940s to 1970s: swing skirts, prints, coats and hats
            if f { gown(kid ? 0.33 : 0.27, flare: 0.15, waist: 0.84, hoop: 0.03, belt: true); w.sleeve = .init(length: cold ? longSleeve : 0.30); w.collar = true; if !headscarf, !kid, r() < 0.3 { w.hood = true }; main = v(one(print), [0, 0, 1, 2][Int(r() * 3.99)]); trim = v(one([white, black, print[0]])); top = v(one(print)); bareLegs = !cold; bareArms = !cold; legs = one(sober); sleeve = main.xyz }
            else if !cold, r() < 0.40 {      // a printed or plain shirt worn loose
                body(.init(hem: 0.46, ease: 0.016, flare: 0.015, folds: 0.4, openTop: 0.16)); w.sleeve = .init(length: 0.36, ease: 0.014); w.collar = true; bareArms = true; main = v(one(print + [white]), [0, 1, 2, 2][Int(r() * 3.99)]); second = main; trim = v(one([white, black])); legs = one([C(0.24, 0.20, 0.13), C(0.10, 0.11, 0.13), C(0.05, 0.075, 0.13)]); sleeve = main.xyz }
            else { body(.init(hem: 0.475, slot: 1, ease: 0.006, flare: 0.01, folds: 0.2)); body(.init(hem: cold ? 0.27 : 0.43, ease: 0.014, flare: 0.02, folds: 0.3, open: 0.18, openTop: 0.32)); w.sleeve = .init(length: longSleeve, ease: 0.008); w.collar = true; w.hat = kid || r() < 0.4 ? .none : .fedora; main = v(one(sober + [C(0.22, 0.18, 0.12), C(0.14, 0.15, 0.16)]), r() < 0.2 ? 2 : 0); second = v(one([white, C(0.30, 0.36, 0.42)])); trim = v(one([white, rich[0]])); top = v(one(sober + [C(0.16, 0.12, 0.08)]), 6); legs = main.xyz; sleeve = main.xyz }
        case 13:     // clean technical cloth with lit seams
            let pale = r() < 0.6, tone = pale ? one([C(0.52, 0.53, 0.55), C(0.34, 0.37, 0.41), C(0.48, 0.45, 0.40)]) : one([C(0.030, 0.034, 0.042), C(0.035, 0.070, 0.105), C(0.10, 0.035, 0.030)])
            let cut = r(); body(.init(hem: cut < 0.25 ? 0.16 : f ? 0.26 + 0.06 * r() : 0.40 + 0.05 * r(), ease: 0.006, flare: cut < 0.25 ? 0.06 : f ? 0.05 : 0.015, folds: 0.15, trim: true, belt: cut > 0.7, waist: 0.95, neck: -0.010, band: 0.010)); if cut > 0.35, cut < 0.6 { w.cloak = 0.30 }; w.sleeve = .init(length: longSleeve, ease: 0.003, bell: 0)
            main = v(tone, 7); second = v(pale ? C(0.055, 0.062, 0.075) : tone * 0.45, 7); trim = v(one([C(0.10, 0.55, 0.75), C(0.75, 0.42, 0.10), C(0.55, 0.60, 0.65), C(0.25, 0.65, 0.35)]), 8); legs = pale ? C(0.10, 0.105, 0.115) : tone * 1.4; sleeve = second.xyz
        default: return nil }
        if hot, w.cloak > 0 { w.cloak = 0 }
        if kid { if w.hat == .topHat || w.hat == .tricorne || w.hat == .fedora || w.hat == .bowler { w.hat = .none }; if w.hat != .none, r() < 0.45 { w.hat = .none } }
        if w.hood { w.hat = .none }
        return Look(wear: w, main: main, second: second, trim: trim, top: top, sleeve: sleeve, legs: legs, split: split, tight: tight, bareLegs: bareLegs, bareArms: bareArms)
    }
}
private extension SIMD4 where Scalar == Float { var xyz: SIMD3<Float> { SIMD3(x, y, z) } }
