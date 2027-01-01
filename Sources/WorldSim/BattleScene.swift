import Foundation
import Metal
import simd

struct BattleItemInstance { var m: simd_float4x4; var color: SIMD4<Float>; var misc: SIMD4<Float> }
struct BattleSprite { var pos: SIMD4<Float>; var color: SIMD4<Float>; var misc: SIMD4<Float>; var axis: SIMD4<Float> }

/// Turns the running battle into figures, weapons, engines, smoke and fire for the city renderer.
final class BattleScene {
    struct Item { var mesh: Int; var first: Int; var count: Int; var small: Bool }
    /// Where a battle is fought.
    struct Place { var seed: UInt64 = 1; var biome = Biome.grassland; var elevation: Float = 0.2; var ruggedness: Float = 0.1; var mountains: [CityMountain] = []; var coastal = false }

    let setup: BattleSetup, camps: [[SIMD2<Float>]]
    private(set) var sim: BattleSim!
    var showMarkers = true
    /// Both armies are drawn up and the field is on screen.
    var ready = false
    private var world: CityWorld!, avatars: [String: CityAvatar] = [:], clips: [String: [CityAvatar.Clip?]] = [:], casts: [[String]] = [[], []]
    private struct Look { var avatar: String; var skin, hair, cloth, cloth2: SIMD4<Float>; var scale: Float; var headgear: Int; var beard: CityBeard? = nil, beardColor = SIMD4<Float>.zero }
    private var looks: [[[Look]]] = [[], []]                // side, troop, variant
    private struct Pose { var clip = -1; var frame: Float = 0; var old: Float = 0; var since: Float = 9 }
    private var poses: [Pose] = []
    private static let horseNames = ["Horse_Brown_Saddle_01", "Horse_LightBrown_Saddle_01"]
    private static var meshes: [(MTLBuffer, Int)] = []
    private(set) var itemMeshes: [(MTLBuffer, Int)] = []

    // MARK: The field

    static func layout(_ p: Place) -> CityMapLayout {
        CityMapLayout(seed: p.seed, sizeClass: 0, foundingEra: 0, radius: 5.6, footprint: [], mountains: p.mountains, terrainElevation: min(p.elevation, 0.35), terrainRuggedness: min(p.ruggedness, 0.16), settlementClass: .village, population: 0, dwellingTarget: 0, farmTarget: 0, farms: [], crops: [], blocks: [], streets: [], pedestrians: [], cars: [], loiterers: [], residents: [], biome: p.biome, waterKind: p.coastal ? 2 : 0, waterSide: 2, shoreDistance: 2.95, shoreHalfSpan: 0, riverWidth: 0, stationBlock: nil, airportBlocks: [], minX: -7, maxX: 7, minZ: -7, maxZ: 7,
                      shore: p.coastal ? CityShore(kind: 2, side: 2, base: 2.95, radius: 5.6, halfSpan: 4, width: 0, seed: p.seed, calm: 0.42, level: 0.0045) : nil)
    }

    init(_ s: BattleSetup) {
        setup = s; var r = SplitMix64(seed: s.seed ^ 0x43414D50)
        camps = (0..<2).map { side in (0..<4).map { i in SIMD2((side == 0 ? -1 : 1) * (224 + 22 * r.nextFloat()), -66 + Float(i) * 45 + 16 * r.nextFloat()) } }
    }
    var campLamps: [SIMD2<Float>] { camps.flatMap { $0 }.map { ($0 + SIMD2(0, 6)) * cityMetre } }

    /// Loads soldiers, horses and models and draws up both armies. Runs off the main thread.
    func prepare(world w: CityWorld, materials m: CityMaterials) {
        world = w; let g = w.ground, sea = w.input.layout.waterKind == 2 ? w.input.layout.shoreDistance / cityMetre : nil
        if Self.meshes.isEmpty { Self.meshes = BattleMesh.allCases.map { k in let v = BattleModels.make(k); return (m.device.makeBuffer(bytes: v, length: max(64, v.count * 64))!, v.count) } }; itemMeshes = Self.meshes
        sim = BattleSim(setup, ground: { g.height($0 * cityMetre) / cityMetre }, shore: sea); sim.campfires = camps.flatMap { $0 }.map { $0 + SIMD2(0, 6) }
        for side in 0..<2 { casts[side] = Self.cast(setup.sides[side]) }
        var names = Set(casts.flatMap { $0 }); if sim.armies.joined().contains(where: { $0.body == .rider || $0.body == .chariot }) { names.formUnion(Self.horseNames) }
        let list = names.sorted(), lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: list.count) { i in guard let a = autoreleasepool(invoking: { CityAvatar(name: list[i], materials: m, motions: true) }) else { return }; lock.lock(); avatars[list[i]] = a; lock.unlock() }
        for (n, a) in avatars { clips[n] = BattleClip.allCases.map { a.clips[$0.name] } }
        for side in 0..<2 { casts[side] = casts[side].filter { avatars[$0] != nil }; looks[side] = sim.armies[side].map { t in outfit(side, t) } }
        for l in looks.joined().joined() { if let b = l.beard { _ = avatars[l.avatar]?.beard(b, close: false, wait: true) } }
    }

    // MARK: Uniforms

    private static func cast(_ s: BattleSide) -> [String] {
        switch s.era { case ...6: return ["Male_Adult_18", "Gardener_Male_01", "Male_Adult_02", "Male_Adult_08"]; case 7...9: return ["Business_Male_02", "Business_Male_05", "Male_Adult_03"]; default: return ["Military_Male_01", "Military_Male_02", "Military_Male_04", "Military_Male_05", "Military_Male_06"] }
    }
    private func outfit(_ side: Int, _ t: BattleTroop) -> [Look] {
        let s = setup.sides[side], e = s.era; guard !casts[side].isEmpty else { return [] }; var rng = SplitMix64(seed: setup.seed ^ UInt64(side * 977 + 13) &+ UInt64(t.name.utf8.reduce(0) { $0 &* 31 &+ Int($1) } & 0xFFFF))
        func r(_ a: Float = 0, _ b: Float = 1) -> Float { a + (b - a) * rng.nextFloat() }
        func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ k: Float) -> SIMD3<Float> { a + (b - a) * k }
        let dark = CityWardrobe.melanin(s.climate), team = s.color, y = team.x * 0.2126 + team.y * 0.7152 + team.z * 0.0722, coat = mix(SIMD3(repeating: y), team, 0.84) * min(1, 0.095 / max(y, 0.02)) * 0.9        // cloth never glows
        return (0..<BattleSim.looks).map { i in
            let n = casts[side][i % casts[side].count], m = min(1, max(0.02, dark + (r() + r() - 1) * 0.16)), own = CityAvatar.skin[n] ?? CityAvatar.soldiers[n]?.skin ?? SIMD3(0.4, 0.17, 0.09)
            let skin = simd_clamp(CityWardrobe.skinTone(m) / simd_max(own, SIMD3(repeating: 0.01)), SIMD3(repeating: 0.12), SIMD3(3.2, 3.6, 3.8)), lum = own.x * 0.2126 + own.y * 0.7152 + own.z * 0.0722
            let h = r(), hair: SIMD3<Float> = m < 0.34 && h < 0.6 ? (h < 0.2 ? SIMD3(0.30, 0.17, 0.075) : SIMD3(0.075, 0.038, 0.018)) : SIMD3(0.012, 0.009, 0.007); var hm = simd_min(hair / max(CityAvatar.look[n]?.hair ?? 0.01, 0.006) * 0.9, SIMD3(repeating: 7))
            let linen = [SIMD3<Float>(0.42, 0.36, 0.26), SIMD3(0.30, 0.23, 0.15), SIMD3(0.20, 0.14, 0.09)][Int(r(0, 2.99))], shade = r(0.82, 1.15); var a: SIMD3<Float>, b: SIMD3<Float>, k: Float = 0.94, split = r(0.80, 0.98)
            switch e {
            case 0: a = mix(SIMD3(0.20, 0.125, 0.07), coat, 0.45); b = SIMD3(0.15, 0.095, 0.055)
            case 1...3: a = mix(linen, coat, i % 4 == 0 ? 0.55 : 0.90); b = linen * 0.8
            case 4...6: a = mix(linen, coat, 0.90); b = i % 2 == 0 ? linen * 0.6 : coat * 0.5
            case 7, 8: a = coat; b = SIMD3(0.52, 0.50, 0.45); k = 0.92; split = 0.93
            case 9: a = coat * 0.75; b = mix(SIMD3(0.10, 0.12, 0.17), coat, 0.25); k = 0.90; split = 0.93
            case 10: a = mix(SIMD3(0.155, 0.135, 0.075), coat, 0.38); b = a * 0.9; k = 0.80
            case 13: a = mix(SIMD3(0.16, 0.165, 0.17), coat, 0.50); b = SIMD3(0.05, 0.052, 0.056); k = 0.85
            default: a = mix(SIMD3(0.125, 0.130, 0.075), coat, 0.34); b = a * 0.92; k = 0.62 }
            if e >= 10 { hm = (e == 13 ? SIMD3(0.5, 0.5, 0.52) : a / 0.13) }
            // Hair on their faces as at home; gas masks and orders put an end to it.
            let lot = setup.seed &+ UInt64(side * 131 + i) &* 0x9E37_79B9 &+ UInt64(t.name.utf8.count) &* 977, beard = e > 9 ? nil : CityBeard.worn(lot: lot, age: 20 + Double(lot % 23), era: e, east: CityWardrobe.east(s.climate))
            return Look(avatar: n, skin: SIMD4(skin, lum), hair: SIMD4(hm, 1), cloth: SIMD4(a * shade, k), cloth2: SIMD4(b * shade, split), scale: r(0.965, 1.045), headgear: t.head.isEmpty ? -1 : (n.hasPrefix("Military") && avatars[n]!.lods[0][2][1] > 0 && e != 13 ? -1 : t.head[i % t.head.count].rawValue), beard: beard, beardColor: SIMD4(simd_max(hair, SIMD3(0.010, 0.007, 0.005)), 1))
        }
    }
    /// Colour of painted things: shields, plumes, flags and hulls.
    private func paint(_ side: Int, _ t: BattleTroop?, drab: Bool = false) -> SIMD3<Float> {
        let s = setup.sides[side], c = s.color; guard drab || t.map({ $0.body == .vehicle || $0.body == .gun || s.era >= 10 }) == true else { return c * 0.75 }
        let base: SIMD3<Float> = s.era == 13 ? SIMD3(0.30, 0.31, 0.32) : world.input.layout.biome == .desert ? SIMD3(0.36, 0.27, 0.16) : world.input.layout.biome.rawValue <= 3 ? SIMD3(0.45, 0.46, 0.46) : SIMD3(0.115, 0.125, 0.070); return base + (c * 0.40 - base) * 0.18
    }

    // MARK: One frame

    private func m4(_ p: SIMD3<Float>, yaw: Float, scale k: Float, up: SIMD3<Float>? = nil) -> simd_float4x4 {
        let f = SIMD3(sinf(yaw), 0, cosf(yaw)); guard let u = up else { return simd_float4x4(columns: (SIMD4(cosf(yaw) * k, 0, -sinf(yaw) * k, 0), SIMD4(0, k, 0, 0), SIMD4(f * k, 0), SIMD4(p, 1))) }
        let z = simd_normalize(f - u * simd_dot(f, u)), x = simd_cross(u, z); return simd_float4x4(columns: (SIMD4(x * k, 0), SIMD4(u * k, 0), SIMD4(z * k, 0), SIMD4(p, 1)))
    }
    private func along(_ p: SIMD3<Float>, _ d: SIMD3<Float>, scale k: Float) -> simd_float4x4 { let z = simd_normalize(d), x = simd_normalize(simd_cross(abs(z.y) > 0.98 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0), z)), y = simd_cross(z, x); return simd_float4x4(columns: (SIMD4(x * k, 0), SIMD4(y * k, 0), SIMD4(z * k, 0), SIMD4(p, 1))) }
    private func spin(_ a: Float, _ axis: SIMD3<Float>, at o: SIMD3<Float> = .zero) -> simd_float4x4 { var m = simd_float4x4(simd_quatf(angle: a, axis: axis)); m.columns.3 = SIMD4(o, 1); return m }
    private func shift(_ o: SIMD3<Float>) -> simd_float4x4 { var m = matrix_identity_float4x4; m.columns.3 = SIMD4(o, 1); return m }
    private func ss(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }

    /// Everything visible this frame: people (grouped for drawing), items by model, and sprites sorted from far to near.
    func collect(eye: SIMD3<Float>, planes: [SIMD4<Float>], sharpness: Float, people out: inout [CityPersonInstance], items: inout [BattleItemInstance], sprites: inout [BattleSprite]) -> ([CityCrowd.Draw], [Item]) {
        out.removeAll(keepingCapacity: true); items.removeAll(keepingCapacity: true); sprites.removeAll(keepingCapacity: true)
        let cm = cityMetre, ground = world.ground, time = sim.time; var groups: [String: [[CityPersonInstance]]] = [:], beards: [ObjectIdentifier: (CityAvatar, CityGarment, [[CityPersonInstance]])] = [:], byMesh: [[BattleItemInstance]] = Array(repeating: [], count: BattleMesh.allCases.count)
        func seen(_ p: SIMD3<Float>, _ r: Float) -> Bool { for q in planes where simd_dot(q, SIMD4(p, 1)) < -r { return false }; return true }
        func put(_ m: BattleMesh, _ t: simd_float4x4, _ c: SIMD3<Float>, char: Float = 0, wave: Float = 0, phase: Float = 0, mud: Float = 0) { byMesh[m.rawValue].append(BattleItemInstance(m: t, color: SIMD4(c, 1), misc: SIMD4(char, wave, phase, mud))) }
        func on(_ p: SIMD2<Float>) -> SIMD3<Float> { let q = p * cm; return SIMD3(q.x, ground.height(q) + 0.0002, q.y) }
        func slope(_ p: SIMD2<Float>, _ d: Float) -> SIMD3<Float> { let q = p * cm, e = d * cm; return simd_normalize(SIMD3(ground.height(q - SIMD2(e, 0)) - ground.height(q + SIMD2(e, 0)), 2 * e, ground.height(q - SIMD2(0, e)) - ground.height(q + SIMD2(0, e)))) }
        let windYaw = atan2f(sim.wind.x, sim.wind.y), gust = min(1.4, 0.55 + simd_length(sim.wind) * 0.12)
        func flag(_ p: SIMD3<Float>, _ c: SIMD3<Float>, _ k: Float, _ seed: Float) { put(.flag, m4(p, yaw: windYaw, scale: cm * k), c, wave: gust, phase: seed * 6) }

        /// Adds one figure; returns where its hands, head, chest and hips are.
        func figure(_ look: Look, _ model: simd_float4x4, clip c0: BattleClip, phase: Float, loop: Bool, pose id: Int?) -> (CityAvatar, Float, Float, Float)? {
            guard let a = avatars[look.avatar], let cl = clips[look.avatar] else { return nil }
            var c = c0; if cl[c.rawValue] == nil { switch c { case .Stand1, .StandB: c = .Stand2; case .Walk1, .WalkB: c = .Walk2; case .Run1, .RunB: c = .Run2; case .Slash, .Stab, .Throw: c = .Thrust; case .Bow: c = .Fire; case .RideLance: c = .RideSlash; case .RideBow: c = .RideGun; case .Ram: c = .StandG; default: break } }
            guard let clip = cl[c.rawValue] else { return nil }
            let u = loop ? phase - floorf(phase) : min(phase, 0.9999), f = u * Float(clip.frames), i0 = min(Int(f), clip.frames - 1), i1 = loop ? (i0 + 1) % clip.frames : min(i0 + 1, clip.frames - 1)
            var f0 = Float(clip.start + i0), f1 = Float(clip.start + i1), b = f - Float(i0)
            if let id {      // ease from one motion into the next
                var p = poses[id]; if p.clip != c.rawValue { p = Pose(clip: c.rawValue, frame: f0, old: p.clip < 0 ? -1 : p.frame, since: time) }; let t = (time - p.since) / 0.20
                if t < 1, p.old >= 0 { f1 = b < 0.5 ? f0 : f1; f0 = p.old; b = t * t * (3 - 2 * t) } else { p.frame = b < 0.5 ? f0 : f1 }; poses[id] = p }
            let d = simd_distance(SIMD3(model.columns.3.x, model.columns.3.y, model.columns.3.z), eye) * sharpness, lod = d < 0.42 ? 0 : d < 1.15 ? 1 : 2
            groups[look.avatar, default: [[], [], []]][lod].append(CityPersonInstance(model: model, skin: look.skin, hair: look.hair, cloth: look.cloth, cloth2: look.cloth2, anim: SIMD4(f0, f1, b, a.clothLuminance)))
            if d < 5, let w = look.beard, let g = a.beard(w, close: false, wait: false) { beards[ObjectIdentifier(g), default: (a, g, [[], [], []])].2[lod].append(CityPersonInstance(model: model, skin: look.skin, hair: .one, cloth: look.beardColor, cloth2: .zero, anim: SIMD4(f0, f1, b, 0))) }
            return (a, f0, f1, b)
        }
        func track(_ r: (CityAvatar, Float, Float, Float), _ slot: Int, _ model: simd_float4x4) -> simd_float4x4? {
            let a = r.0, i = (Int(r.1) - a.trackStart) * 15 + slot * 3, j = (Int(r.2) - a.trackStart) * 15 + slot * 3; guard i >= 0, j >= 0, i + 2 < a.tracks.count, j + 2 < a.tracks.count, a.tracks[i] != .zero, a.tracks[j] != .zero else { return nil }
            let x = a.tracks[i] + (a.tracks[j] - a.tracks[i]) * r.3, y = a.tracks[i + 1] + (a.tracks[j + 1] - a.tracks[i + 1]) * r.3, z = a.tracks[i + 2] + (a.tracks[j + 2] - a.tracks[i + 2]) * r.3
            return model * simd_float4x4(columns: (SIMD4(x.x, y.x, z.x, 0), SIMD4(x.y, y.y, z.y, 0), SIMD4(x.z, y.z, z.z, 0), SIMD4(x.w, y.w, z.w, 1)))
        }
        func dress(_ r: (CityAvatar, Float, Float, Float), _ look: Look, _ model: simd_float4x4, _ t: BattleTroop, _ side: Int, armed: Bool, bearer: Bool = false, seed: Float = 0, far: Bool) {
            let skirts = setup.sides[side].era <= 6 && t.body != .rider && !t.chest.contains(.plate) && !far, c = paint(side, t); if look.headgear >= 0, let m = track(r, 2, model) { put(BattleMesh(rawValue: look.headgear)!, m, setup.sides[side].era >= 10 ? SIMD3(look.cloth.x, look.cloth.y, look.cloth.z) * 1.1 : c) }
            if skirts, let m = track(r, 4, model) { put(setup.sides[side].era == 0 ? .furTunic : .tunic, m, SIMD3(look.cloth.x, look.cloth.y, look.cloth.z) * 1.0) }
            if !t.chest.isEmpty, let m = track(r, 3, model) { for k in t.chest where !far || k == .plate || k == .cuirass || k == .scaleShirt || k == .crossbelts || k == .exo { put(k, m, c) } }
            guard armed else { return }
            if bearer { if let m = track(r, 0, model) { put(.pole, m, c); let top = m * SIMD4(0, 2.62, 0, 1); flag(SIMD3(top.x, top.y, top.z), setup.sides[side].color * 0.8, 1, seed) } }
            else if let w = t.weapon { if (t.grip == .bow), let m = track(r, 1, model) { put(w, m, c) } else if t.grip != .bow, let m = track(r, 0, model) { put(w, m, c) } }
            if let s = t.shield, let m = track(r, 1, model) { put(s, m, c) }
        }
        let horseLook = Self.horseNames.map { Look(avatar: $0, skin: SIMD4(1, 1, 1, 0.2), hair: SIMD4(1, 1, 1, 1), cloth: .zero, cloth2: SIMD4(-1, -1, -1, 0), scale: 1, headgear: -1) }

        // ---- the living
        if poses.count < sim.fighters.count * 2 + 8 { poses += Array(repeating: Pose(), count: sim.fighters.count * 2 + 8 - poses.count) }
        for (i, f) in sim.fighters.enumerated() { if !f.alive { poses[i * 2].clip = -1; poses[i * 2 + 1].clip = -1; continue }
            let t = sim.armies[f.side][f.troop], p = on(f.pos); if !seen(p + SIMD3(0, 0.03, 0), t.body == .foot ? 0.10 : 0.30) { continue }
            let side = f.side, set = looks[side][f.troop], look = set.isEmpty ? horseLook[0] : set[f.look % set.count], k = cm * look.scale, v = simd_length(f.vel), far = simd_distance(p, eye) * sharpness > 2.6, c = paint(side, t), mode = sim.squads[f.squad].mode, kind = f.afoot ? .foot : t.body, flees = f.heart == .runs, yields = f.heart == .yields || f.heart == .freed, era = setup.sides[side].era
            if showMarkers { let q = SIMD2(p.x, p.z); sprites.append(BattleSprite(pos: SIMD4(p + SIMD3(0, 0.0012, 0), (kind == .foot ? 0.62 : t.size * 1.05) * cm), color: SIMD4(setup.sides[side].color, f.heart == .fights ? 0.55 : 0.22), misc: SIMD4(0, 0, 0, 0), axis: SIMD4(slope(f.pos, 1), 0))); _ = q }
            switch kind {
            case .foot:
                let M = m4(p, yaw: f.yaw, scale: k); var clip: BattleClip, u: Float, loop = true; if f.heart == .yields || (flees && !f.armed && v > 0.5) { let (c, u, loop) = f.heart == .yields ? beaten(f) : (.Flee, f.travelled / 2.5 + f.seed, true); if let r = figure(look, M, clip: c, phase: u, loop: loop, pose: i * 2) { dress(r, look, M, t, side, armed: false, far: far) }; continue }
                if f.heart == .freed { if let r = figure(look, M, clip: mode == .cheer ? .Cheer : .Stand1, phase: mode == .cheer ? time / 1.4 + f.seed : time / 2 + f.seed, loop: true, pose: i * 2) { dress(r, look, M, t, side, armed: false, far: far) }; continue }
                let near = f.target >= 0 && sim.fighters[f.target].alive && simd_distance(sim.fighters[f.target].pos, f.pos) < 3.4, gun = t.grip == .gun, bow = t.grip == .bow
                let stand: BattleClip = gun ? .StandG : bow ? .StandB : t.grip == .pole ? .Stand2 : .Stand1, walk: BattleClip = gun ? .WalkG : bow ? .WalkB : t.grip == .pole ? .Walk2 : .Walk1, run: BattleClip = gun ? .RunG : bow ? .RunB : t.grip == .pole ? .Run2 : .Run1
                let kneel = gun && era >= 7 && f.row == 0
                if mode == .cheer, f.duty < 0, !flees { clip = .Cheer; u = time / 1.4 + f.seed }
                else if f.attack >= 0 { u = f.attack; loop = false; switch t.grip { case .gun where !near: clip = kneel ? .Kneel : .Fire; case .bow where !near: clip = .Bow; case .throwing: clip = near ? .Stab : .Throw; case .hand: clip = f.seed > 0.7 ? .Stab : .Slash; case .stab: clip = .Stab; default: clip = .Thrust } }
                else if v > 2.4 { clip = run; u = f.travelled / 2.11 + f.seed } else if v > 0.35 { clip = walk; u = f.travelled / 1.21 + f.seed }
                else if gun, f.target >= 0, f.reload < 1.4 || t.cycle < 4 { clip = kneel ? .Kneel : .Fire; u = 0.40; loop = false } else if gun, t.cycle > 6, f.reload > 1.4 { clip = .Ram; u = f.idle / 3 + f.seed } else { clip = stand; u = time / 2 + f.seed }
                let pole = f.bearer && f.armed && !(f.attack >= 0); if pole { clip = v > 2.4 ? .Run2 : v > 0.35 ? .Walk2 : mode == .cheer ? .Cheer : .Stand2 }
                if let r = figure(look, M, clip: clip, phase: u, loop: loop, pose: i * 2) { dress(r, look, M, t, side, armed: f.armed && (clip != .Cheer || t.shield == nil), bearer: f.bearer && f.armed, seed: f.seed, far: far) }
            case .rider:
                let up = slope(f.pos, 1.2), M = m4(p, yaw: f.yaw, scale: cm * 1.04, up: up), hk: BattleClip = v > 2.0 ? .Run : v > 0.4 ? .Walk : .Stand
                guard let h = figure(horseLook[Int(f.seed * 97) % 2], M, clip: hk, phase: hk == .Run ? f.travelled / 3.62 + f.seed : hk == .Walk ? f.travelled / 1.1 + f.seed : time / 2 + f.seed, loop: true, pose: i * 2 + 1), let saddle = track(h, 0, M) else { continue }
                if yields {      // out of the saddle, and hands up beside the horse
                    let g = min(1, max(0, (sim.time - f.since) / 0.9)), e = g * g * (3 - 2 * g), D = m4(on(f.pos + SIMD2(cosf(f.yaw), -sinf(f.yaw)) * 1.15 * e), yaw: f.yaw, scale: k), y = saddle.columns.3.y - D.columns.3.y; var X = D; X.columns.3.y += y * (1 - e) * (1 - e * 0.3)
                    let (c, u, loop) = g < 1 ? (.Ride, 0, true) : f.heart == .freed ? (mode == .cheer ? .Cheer : .Stand1, time / 1.4 + f.seed, true) : beaten(f); if let r = figure(look, X, clip: c, phase: u, loop: loop, pose: i * 2) { dress(r, look, X, t, side, armed: false, far: far) }; continue }
                let R = saddle * simd_float4x4(diagonal: SIMD4(look.scale / 1.04, look.scale / 1.04, look.scale / 1.04, 1)); var clip = BattleClip.Ride, u = time + f.seed, loop = true; let charging = !flees && (mode == .charge || f.target >= 0)
                if mode == .cheer, !flees { clip = .RideSlash } else if t.grip == .pole { if charging { clip = .RideLance } } else if f.attack >= 0 { clip = t.grip == .gun ? .RideGun : .RideSlash; u = f.attack; loop = false } else if t.grip == .gun, charging { clip = .RideGun; u = 0.35; loop = false }
                if let r = figure(look, R, clip: clip, phase: u, loop: loop, pose: i * 2) { dress(r, look, R, t, side, armed: true, far: far) }
            case .chariot:
                let up = slope(f.pos, 1.5), M = m4(p, yaw: f.yaw, scale: cm, up: up); put(.chariot, M, c)
                for sg in [Float(-1), 1] { let H = M * shift(SIMD3(sg * 0.55, 0, 2.45)) * simd_float4x4(diagonal: SIMD4(0.95, 0.95, 0.95, 1)); _ = figure(horseLook[Int(f.seed * 97) % 2], H, clip: v > 2 ? .Run : v > 0.4 ? .Walk : .Stand, phase: v > 2 ? f.travelled / 3.62 + f.seed + sg * 0.08 : v > 0.4 ? f.travelled / 1.1 + f.seed : time / 2 + f.seed, loop: true, pose: nil) }
                let D = M * shift(SIMD3(0.24, 0.68, 0.15)); if let r = figure(look, D, clip: .StandG, phase: time / 2, loop: true, pose: nil) { dress(r, look, D, t, side, armed: false, far: far) }
                let other = set[(f.look + 7) % set.count]; var aim: Float = 0; if f.target >= 0 { let d = sim.fighters[f.target].pos - f.pos; aim = atan2f(d.x, d.y) - f.yaw }; let A = M * shift(SIMD3(-0.22, 0.68, -0.1)) * spin(aim, SIMD3(0, 1, 0)); if let r = figure(other, A, clip: f.attack >= 0 ? .Bow : .StandB, phase: f.attack >= 0 ? f.attack : time / 2, loop: f.attack < 0, pose: nil) { dress(r, other, A, t, side, armed: true, far: far) }
            case .gun:
                let up = slope(f.pos, 1.5), M = m4(p, yaw: f.yaw, scale: cm, up: up), G = t.turret == nil ? M * shift(SIMD3(0, 0, -f.kick * (t.mesh == .maxim || t.mesh == .flak || t.mesh == .ballista ? 0.03 : 0.75))) : M; put(t.mesh!, G, c); if t.turret != nil { engine(t, f.reload, f.attack, M, c) }
                let places: [SIMD3<Float>] = t.mesh == .maxim ? [SIMD3(0, 0, -0.75), SIMD3(-0.75, 0, -0.45)] : t.mesh == .trebuchet ? [SIMD3(2.2, 0, -2.4), SIMD3(-2.1, 0, -1.0), SIMD3(2.0, 0, 1.6)] : [SIMD3(1.15, 0, -1.0), SIMD3(-1.15, 0, -0.6), SIMD3(-0.75, 0, -2.4)]
                for j in 0..<min(t.crew, places.count) { let w = set[(f.look + j * 5) % set.count], q = places[j], rolling = v > 0.35, low = t.mesh == .maxim && j == 0, X = M * shift(low ? q - SIMD3(0, 0, 0.1) : q) * spin(rolling || j != 1 ? 0 : -0.9, SIMD3(0, 1, 0)) * simd_float4x4(diagonal: SIMD4(w.scale, w.scale, w.scale, 1))
                    if let r = figure(w, X, clip: rolling ? .WalkG : low ? .Kneel : .Crew, phase: rolling ? f.travelled / 1.21 + Float(j) * 0.3 : low ? 0.4 : time / 3 + Float(j) * 0.37 + f.seed, loop: !low || rolling, pose: nil) { dress(r, w, X, t, side, armed: false, far: far) } }
            case .vehicle:
                let up = slope(f.pos, 2.6), M = m4(p, yaw: f.yaw, scale: cm, up: up) * spin(-f.kick * (t.turret == nil ? 0.01 : 0.022), SIMD3(1, 0, 0)); let mud: Float = era >= 11 ? 2 : 1; put(t.mesh!, M, c, mud: mud); if let g = t.turret { put(g, M * spin(f.turret, SIMD3(0, 1, 0), at: t.turretAt), c, mud: mud + 2) }
                let pole = M * SIMD4(0.9, 2.2, -2.0, 1); flag(SIMD3(pole.x, pole.y, pole.z), setup.sides[side].color * 0.8, 0.45, f.seed)
            }
        }
        /// Hands up at first; after a while the beaten go down on their knees, most of them.
        func beaten(_ f: BattleFighter) -> (BattleClip, Float, Bool) { let t = sim.time - f.since - 2.5 - f.seed * 6; if t < 0 || f.seed * 13 - floorf(f.seed * 13) < 0.2 { return (.Yield, time / 2.6 + f.seed, true) }; return t < 1.5 ? (.YieldDown, t / 1.5, false) : (.YieldKneel, time / 4 + f.seed, true) }
        /// Throwing arms swing up as they loose and are wound down again afterwards.
        func engine(_ t: BattleTroop, _ reload: Float, _ attack: Float, _ M: simd_float4x4, _ c: SIMD3<Float>) {
            let long: Float = t.mesh == .trebuchet ? 2.3 : 1.35, over: Float = t.mesh == .trebuchet ? -0.25 : -0.05; var a = long
            if attack >= 0 { a = attack < 0.5 ? long + (over - long) * ss(0.30, 0.5, attack) : over } else { let u = 1 - reload / t.cycle; a = over + (long - over) * ss(0.12, 0.70, u) }
            put(t.turret!, M * spin(-a, SIMD3(1, 0, 0), at: t.turretAt), c)
        }

        // ---- the fallen
        for q in sim.corpses { var p = on(q.pos); p.y += q.y * cm - max(0, q.age - 54) * 0.0022; if !seen(p, 0.10) { continue }
            let t = sim.armies[q.side][q.troop], set = looks[q.side][q.troop], look = q.horse || set.isEmpty ? horseLook[Int(q.seed * 97) % 2] : set[q.look % set.count], M = m4(p, yaw: q.yaw, scale: cm * look.scale, up: slope(q.pos, 0.8))
            if let r = figure(look, M, clip: q.clip, phase: q.age / 1.4, loop: false, pose: nil), !q.horse { dress(r, look, M, t, q.side, armed: q.armed, far: simd_distance(p, eye) * sharpness > 2.6) } }
        for w in sim.wrecks { let q = SIMD2(w.pos.x, w.pos.z), p = on(q) - SIMD3(0, max(0, w.age - 50) * 0.008, 0); if !seen(p, 0.3) { continue }; let ch = w.burn > 0 ? min(1, w.age / 6) * min(1, w.burn + 0.35) * 0.86 : 0.1, c = paint(w.side, nil, drab: setup.sides[w.side].era >= 10) * 0.7, M = m4(p, yaw: w.yaw, scale: cm, up: slope(q, 2)) * spin(w.pitch, simd_normalize(SIMD3(0.4, 0, 1))); put(w.mesh, M, c, char: ch); if let g = w.turret { put(g, M * spin(w.turretYaw, SIMD3(0, 1, 0), at: w.turretAt) * spin(g == .catapultArm || g == .trebuchetArm ? -1.4 : w.left ? 0 : 0.12, SIMD3(1, 0, 0)), c, char: ch) } }
        for l in sim.litter { let p = on(l.pos) + SIMD3(0, 0.04 * cm, 0); if seen(p, 0.05), simd_distance(p, eye) * sharpness < 4 { put(l.mesh, m4(p, yaw: l.yaw, scale: cm, up: slope(l.pos, 0.6)) * spin(.pi / 2, SIMD3(1, 0, 0)), paint(l.side, nil)) } }
        for (p, d) in sim.stuck { let q = p * cm; if simd_distance(q, eye) * sharpness < 3, seen(q, 0.03) { put(.arrow, along(q, d, scale: cm), .one) } }
        for s in sim.shots { if let m = s.mesh { let q = s.pos * cm; if seen(q, 0.1) { put(m, along(q, s.vel, scale: cm * (m == .arrow ? 1.25 : s.kind == .sam ? 0.62 : 1)), .one) } } }

        // ---- ships and aircraft
        for s in sim.ships { let c = setup.sides[s.side].color * 0.55, sink = max(0, s.sinking), big = s.level >= 4, t = time * (big ? 0.55 : 0.9) + s.phase * 0.0 + Float(s.side) * 2; let p = SIMD3(s.pos.x, sinf(t) * (big ? 0.15 : 0.25) - powf(sink, 1.5) * (big ? 0.20 : 0.14), s.pos.y) * cm; if !seen(p + SIMD3(0, 0.2, 0), 1.6) { continue }
            let M = m4(p, yaw: s.yaw, scale: cm) * spin(sinf(t * 0.8) * (big ? 0.012 : 0.045) + min(0.6, sink * 0.05), SIMD3(0, 0, 1)) * spin(sinf(t * 0.6 + 1) * 0.012 - min(0.35, sink * 0.028), SIMD3(1, 0, 0)); put(s.mesh, M, c, char: s.sinking >= 0 ? min(0.7, sink * 0.12) : max(0, 0.45 - s.hp / s.full) * 0.8)
            let top: SIMD3<Float> = [SIMD3(0, 11, 1), SIMD3(0, 11, 1), SIMD3(0, 17, 0), SIMD3(0, 39.5, -1.5), SIMD3(0, 21, 10.5), SIMD3(0, 26, 8), SIMD3(0, 21, 6), SIMD3(0, 27, 7.5), SIMD3(0, 15, -8)][min(s.level, 8)], h = M * SIMD4(top, 1); flag(SIMD3(h.x, h.y, h.z), setup.sides[s.side].color * 0.8, 2.6, 0.3) }
        for s in sim.ships where s.level <= 4 && s.sinking < 4 { let p = SIMD3(s.pos.x, 0, s.pos.y) * cm; if !seen(p, 0.9) || simd_distance(p, eye) * sharpness > 7 { continue }      // the crew at work on deck
            let t = time * (s.level >= 4 ? 0.55 : 0.9) + Float(s.side) * 2, big = s.level >= 4, M = m4(p + SIMD3(0, sinf(t) * (big ? 0.15 : 0.25) * cm, 0), yaw: s.yaw, scale: cm) * spin(sinf(t * 0.8) * (big ? 0.012 : 0.045), SIMD3(0, 0, 1)), set = looks[s.side][0]; if set.isEmpty { continue }
            let deck: Float = [0, 1.5, 2.3, 5.2, 3.1][s.level], span: Float = [0, 9, 5, 15, 5][s.level], wide: Float = [0, 1.2, 2.2, 3.6, 4.6][s.level], n = [0, 12, 10, 22, 10][s.level]
            for j in 0..<n { let w = set[(j * 7 + s.level) % set.count], sg: Float = j % 2 == 0 ? 1 : -1, z = -span + 2 * span * (Float(j) + 0.5) / Float(n), X = M * shift(SIMD3(sg * wide, deck, z)) * spin(sg * .pi / 2 + Float(j % 3 - 1) * 0.3, SIMD3(0, 1, 0)); if let r = figure(w, X, clip: j % 5 == 4 ? .Cheer : s.level <= 2 && j % 2 == 0 ? .Bow : .Crew, phase: time / (j % 5 == 4 ? 1.4 : 2.8) + Float(j) * 0.37, loop: true, pose: nil) { dress(r, w, X, sim.armies[s.side][0], s.side, armed: false, far: false) } } }
        for a in sim.planes { let q = a.pos * cm; if !seen(q, 0.4) { continue }
            let base = along(q, a.dir, scale: cm) * spin(a.bank, SIMD3(0, 0, 1)), c = a.level <= 2 ? paint(a.side, nil) * 0.6 : setup.sides[a.side].era == 13 ? setup.sides[a.side].color * 0.6 : SIMD3(0.27, 0.29, 0.31) + (setup.sides[a.side].color * 0.6 - SIMD3(0.27, 0.29, 0.31)) * 0.45; put(a.mesh, base, c, char: a.falling ? 0.75 : 0)
            let noses: [(SIMD3<Float>, Float)] = a.mesh == .biplane ? [(SIMD3(0, 0, 2.96), 0.95)] : a.mesh == .monoplane ? [(SIMD3(0, 0, 3.75), 1.15)] : a.mesh == .drone ? [(SIMD3(0, 0, -3.5), 0.7)] : a.mesh == .bomber ? [-7.2, -3.6, 3.6, 7.2].map { (SIMD3($0, abs($0) > 5 ? 0.55 : 0.28, 4.5), 1.25) } : []
            for (n, r) in noses { for j in 0..<2 { put(.propeller, base * shift(n) * spin(time * 31 + Float(j) * 1.571, SIMD3(0, 0, 1)) * simd_float4x4(diagonal: SIMD4(r, r, r, 1)), c) } } }

        // ---- camps and field works
        for side in 0..<2 { let e = setup.sides[side].era, c = setup.sides[side].color * 0.6, fwd: Float = side == 0 ? 1 : -1
            for (i, q) in camps[side].enumerated() { let modern = e >= 9; for j in 0..<3 { let o = q + SIMD2(-fwd * Float(j % 2) * 8, Float(j) * 8 - 10), p = on(o); if seen(p, 0.15) { put(modern ? .tentModern : .tent, m4(p, yaw: fwd * .pi / 2 + Float(i + j) * 0.3, scale: cm * (modern ? 1 : 0.9)), c) } }
                let fire = on(q + SIMD2(0, 6)); if seen(fire, 0.1) { put(.campfire, m4(fire, yaw: Float(i), scale: cm), c) }; let P = on(q + SIMD2(fwd * 6, 0)); if seen(P, 0.2) { put(.pole, m4(P + SIMD3(0, 0.9 * 2 * cm, 0), yaw: 0, scale: cm * 2), c); flag(P + SIMD3(0, 7.0 * cm, 0), setup.sides[side].color * 0.8, 2, Float(i)) } }
            for i in 0..<9 { let z = -72 + Float(i) * 18, q = SIMD2(-fwd * (106 + 5 * sinf(Float(i) * 2.3)), z), p = on(q); if !seen(p, 0.12) { continue }; put(e <= 6 ? .stakes : e <= 8 ? (i % 3 == 0 ? .stakes : .wreckWheel) : i % 3 == 2 && e >= 10 ? .hedgehog : .sandbags, m4(p, yaw: fwd * .pi / 2, scale: cm, up: slope(q, 2)), c) } }

        // ---- smoke, fire and scorched ground
        for q in sim.puffs { let p = q.pos * cm; if !seen(p, q.size * cm + (q.kind == .streak ? simd_length(q.axis) * cm * 0.5 : 0)) { continue }
            sprites.append(BattleSprite(pos: SIMD4(p, q.size * cm), color: q.color, misc: SIMD4(q.kind == .ring ? 0 : q.kind == .scorch ? 1 : q.kind == .smoke ? 2 : q.kind == .dust ? 3 : q.kind == .foam ? 4 : q.kind == .fire ? 5 : q.kind == .flash ? 6 : q.kind == .spark ? 7 : 8, min(1, q.age / q.life), q.rot, q.seed), axis: q.kind == .scorch ? SIMD4(slope(SIMD2(q.pos.x, q.pos.z), 1.5), 0) : SIMD4(q.axis * cm, 0))) }
        // Dust and smoke of the whole fight hang in long banks and drift off with the wind.
        do { let old = setup.sides.map(\.era).max()! < 6, thick = min(1, 0.25 + time / 45) * (1 - 0.6 * min(1, sim.wet)), tint = sim.snow > 0.5 ? SIMD3<Float>(0.70, 0.74, 0.80) : old ? sim.dustColor * 1.1 : SIMD3(0.50, 0.48, 0.45)
            func h(_ i: Int, _ k: Float) -> Float { let x = sinf(Float(i) * 12.9898 + k * 78.233) * 43758.547; return x - floorf(x) }
            for i in 0..<9 { let span: Float = 300, drift = sim.wind * time * 0.55; var x = (h(i, 1) * span + drift.x).truncatingRemainder(dividingBy: span); if x < 0 { x += span }; let u = x / span, q = SIMD2(x - span / 2, (h(i, 2) - 0.5) * 130 + sinf(time * 0.05 + Float(i)) * 6), size = 13 + 13 * h(i, 3), p = on(q) + SIMD3(0, size * 0.22 * cm, 0); if !seen(p, size * cm) { continue }
                sprites.append(BattleSprite(pos: SIMD4(p, size * cm), color: SIMD4(tint, (old ? 0.17 : 0.22) * thick * min(1, u * 6) * min(1, (1 - u) * 6)), misc: SIMD4(3, 0.25, Float(i), h(i, 4)), axis: .zero)) } }
        let marks = sprites.partition { $0.misc.x > 1.5 }; let f = sprites[marks...].map { s -> (Float, BattleSprite) in (simd_distance_squared(SIMD3(s.pos.x, s.pos.y, s.pos.z), eye), s) }.sorted { $0.0 > $1.0 }.map(\.1); sprites.replaceSubrange(marks..., with: f)

        var draws: [CityCrowd.Draw] = []; for (n, g) in groups { for l in 0..<3 where !g[l].isEmpty { draws.append(CityCrowd.Draw(avatar: avatars[n]!, lod: l, first: out.count, count: g[l].count)); out += g[l] } }
        for (_, g) in beards { for l in 0..<3 where !g.2[l].isEmpty { draws.append(CityCrowd.Draw(avatar: g.0, lod: l, first: out.count, count: g.2[l].count, wear: g.1)); out += g.2[l] } }
        var list: [Item] = []; for (k, g) in byMesh.enumerated() where !g.isEmpty { list.append(Item(mesh: k, first: items.count, count: g.count, small: BattleMesh(rawValue: k)!.small)); items += g }
        return (draws, list)
    }

    /// For following a fighter with the camera.
    func pick(origin: SIMD3<Float>, dir: SIMD3<Float>) -> Int? { sim?.pick(origin: origin / cityMetre, dir: dir)?.0 }
    func head(_ i: Int) -> (SIMD3<Float>, Float)? { guard let s = sim, s.fighters.indices.contains(i), s.fighters[i].alive else { return nil }; let f = s.fighters[i], q = f.pos * cityMetre; return (SIMD3(q.x, world.ground.height(q) + (f.heart == .yields ? 1.2 : f.afoot || s.armies[f.side][f.troop].body == .foot ? 1.58 : 2.2) * cityMetre, q.y), f.yaw) }
}
