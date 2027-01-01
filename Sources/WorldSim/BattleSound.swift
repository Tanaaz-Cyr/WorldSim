import Foundation
import simd

/// Something loud that just happened on a battlefield.
struct BattleNoise { var sound: String, at: SIMD3<Float>, gain: Float, near: Float, rate: Float = 1 }

/// What a battle sounds like from where the camera, or the soldier followed, is: every blow, shot and shell of the fight itself,
/// over the tramp of feet, hooves, tracks and engines. Sound takes its time to cross the field.
final class BattleSoundscape {
    private typealias V = SIMD3<Float>; private typealias Bed = SoundEngine.Bed; private typealias Shot = SoundEngine.Shot
    private var ears = SoundEngine.Ears(), started = false, slow: Float = 0, beds: [Bed] = [], budget: Float = 0, modes: [BattleSquad.Mode] = [], walked: (Int, Float) = (-1, 0), storm: Float = 5, told = false
    private func r(_ a: Float = 0, _ b: Float = 1) -> Float { Float.random(in: a...b) }

    func hear(_ b: BattleScene, _ sim: BattleSim, snap: CityMapSnapshot?, dt: Float, target: SIMD3<Float>, eye: SIMD3<Float>, yaw: Float, distance: Float, follow: Int?) -> (ears: SoundEngine.Ears, beds: [SoundEngine.Bed], shots: [SoundEngine.Shot], voices: [UInt64: SIMD3<Float>]) {
        if !told { told = true; CityTongue.shared.speak(of: sim.setup.seed) }
        let back = eye - target, far = max(simd_length(back), 1e-4), who = follow.flatMap { b.head($0) }; let at = (who?.0 ?? target + back / far * min(far * 0.35, 0.8)) / cityMetre, face = who?.1 ?? yaw + .pi
        if !started || simd_distance(at, ears.at) > 120 { ears.at = at; ears.yaw = face; started = true } else { ears.at += (at - ears.at) * min(1, dt * 9); var a = (face - ears.yaw).truncatingRemainder(dividingBy: 2 * .pi); if a > .pi { a -= 2 * .pi }; if a < -.pi { a += 2 * .pi }; ears.yaw += a * min(1, dt * 6) }
        ears.reach = who != nil ? 1 : 1 + min(2.5, distance * 0.6); let here = ears.at, eras = sim.setup.sides.map(\.era), e = eras.max()!; var shots: [Shot] = []
        func now(_ n: Float) -> Bool { r() < n / 60 * dt }
        func late(_ p: V) -> Float { let d = simd_distance(p, here); return d < 15 ? 0 : d / 343 }
        func ground(_ p: SIMD2<Float>, _ h: Float = 1.2) -> V { V(p.x, sim.ground(p) + h, p.y) }
        func shot(_ s: String, _ p: V, _ g: Float, _ near: Float, rate: Float = 1, wobble: Float = 0.06) { shots.append(Shot(sound: s, at: p, gain: g * r(0.8, 1.1), near: near, rate: rate * r(1 - wobble, 1 + wobble), late: late(p))) }

        // ---- what the fight itself threw up since the last frame: the loudest first, and no more than an ear can tell apart
        budget = min(14, budget + dt * 42); let events = sim.noises; sim.noises.removeAll(keepingCapacity: true)
        let ranked = events.map { q -> (BattleNoise, Float) in let d = simd_distance(q.at, here), n = q.near * ears.reach; return (q, q.gain * (d <= n ? 1 : n / d)) }.filter { $0.1 > 0.012 }.sorted { $0.1 > $1.1 }
        for (q, _) in ranked.prefix(Int(budget)) { budget -= 1; shot(q.sound, q.at, q.gain, q.near, rate: q.rate) }

        // ---- masses of men, horses and engines, four times a second
        slow -= dt; if slow <= 0 {
            slow = 0.25; beds = []; struct Mass { var c = V.zero, w: Float = 0, n: Float = 0; mutating func add(_ p: V, _ o: V) { let k = 1 / (simd_distance_squared(p, o) + 250); c += p * k; w += k; n += 1 }; var at: V { w > 0 ? c / w : c } }
            var march = [Mass(), Mass()], gallop = Mass(), melee = Mass(), roar = [Mass(), Mass()], guns = Mass()
            for f in sim.fighters where f.alive { let t = sim.armies[f.side][f.troop], p = ground(f.pos), q = sim.squads[f.squad], v = simd_length(f.vel)
                if t.body == .foot { if v > 0.6 { march[f.side].add(p, here) }; if f.heart == .fights, q.mode == .charge || q.mode == .cheer { roar[f.side].add(p, here) } } else if t.body == .rider || t.body == .chariot, v > 1.5 { gallop.add(p, here) }
                if f.attack >= 0, t.shot == .none { melee.add(p, here) }; if [.bullet, .burst].contains(t.shot), q.mode == .hold { guns.add(p, here) } }
            func bed(_ id: String, _ s: String, _ m: Mass, _ full: Float, _ g: Float, _ near: Float, rate: Float = 1) { if m.n >= 2 { beds.append(Bed(id: id, sound: s, at: m.at, gain: g * min(1, sqrtf(m.n / full)), rate: rate, near: near)) } }
            for k in 0..<2 { bed("march\(k)", "march", march[k], 60, 0.42, 16, rate: k == 0 ? 1 : 0.94); bed("roar\(k)", "roar", roar[k], 70, 0.42, 26, rate: k == 0 ? 1 : 0.95) }; bed("gallop", "gallop", gallop, 16, 0.55, 18)
            if e < 9 || melee.n > 4 { bed("melee", "melee", melee, 40, 0.5, 14) }; if e >= 6, e <= 9 { bed("muskets", "muskets", guns, 40, 0.20, 45) }; if e >= 9, sim.outcome == nil { beds.append(Bed(id: "farguns", sound: "farguns", at: nil, gain: 0.15)) }
            var tanks = sim.fighters.filter { $0.alive && sim.armies[$0.side][$0.troop].body == .vehicle }.map { (simd_distance(ground($0.pos), here), $0) }; tanks.sort { $0.0 < $1.0 }; for (_, f) in tanks.prefix(3) { beds.append(Bed(id: "tank\(f.seed)", sound: "tank", at: ground(f.pos), gain: 0.28 + 0.25 * min(1, simd_length(f.vel) / 4), rate: 0.9 + 0.25 * min(1, simd_length(f.vel) / 6), near: 14)) }
            for (i, w) in sim.wrecks.enumerated().filter({ $0.element.burn > 0.2 && $0.element.age < 34 }).sorted(by: { simd_distance($0.element.pos, here) < simd_distance($1.element.pos, here) }).prefix(2) { beds.append(Bed(id: "wreck\(Int(w.pos.x * 10))\(i)", sound: "bigfire", at: w.pos, gain: 0.4 * w.burn, near: 7)) }
            if let c = sim.campfires.min(by: { simd_distance(ground($0), here) < simd_distance(ground($1), here) }) { beds.append(Bed(id: "camp", sound: "fire", at: ground(c, 0.3), gain: 0.35, near: 4)) }
            let windy: Float = [.cyclone: 0.5, .blizzard: 0.45, .thunderstorm: 0.34, .heavyRain: 0.24][snap?.condition ?? .clear] ?? 0.10; beds.append(Bed(id: "wind", sound: windy > 0.3 ? "storm" : sim.snow > 0.3 ? "windcold" : "wind", at: nil, gain: windy)); if sim.wet > 0.15, sim.snow < 0.3 { beds.append(Bed(id: "rain", sound: sim.wet > 0.5 ? "rain" : "rainlight", at: nil, gain: 0.22 + 0.25 * sim.wet)) }
            if let s = sim.shore { beds.append(Bed(id: "sea", sound: "sea", at: V(here.x, 0, -s - 8), gain: 0.42, near: 30)) }
        }
        var all = beds
        // What flies and sails is followed from frame to frame, so that it is heard to come and go.
        for p in sim.planes.sorted(by: { simd_distance($0.pos, here) < simd_distance($1.pos, here) }).prefix(4) { all.append(Bed(id: "plane\(p.seed)\(p.side)", sound: p.level <= 2 ? "prop" : "jet", at: p.pos, gain: p.falling ? 0.75 : p.bomber ? 0.6 : 0.5, rate: p.level == 1 ? 0.85 : p.falling ? 1.25 : 1, near: p.level <= 2 ? 26 : 40, doppler: true)) }
        for s in sim.ships.sorted(by: { simd_distance(ground($0.pos), here) < simd_distance(ground($1.pos), here) }).prefix(3) { all.append(Bed(id: "ship\(s.side)\(s.full)\(s.mesh.rawValue)\(Int(s.pos.y / 40))", sound: s.sinking >= 0 ? "bigfire" : s.level <= 2 ? "oars" : s.level == 3 ? "creak" : "engineship", at: V(s.pos.x, 3, s.pos.y), gain: 0.38, near: 20)) }

        // ---- voices: horns when a charge begins, shouting while it runs, cheering when it is over
        if modes.count != sim.squads.count { modes = sim.squads.map(\.mode) }
        for (k, q) in sim.squads.enumerated() where q.alive > 0 { defer { modes[k] = q.mode }; let p = ground(q.pos, 1.7); if q.mode == .charge, modes[k] != .charge { if e < 10, r() < 0.45 { shot("warhorn", p, 0.45, 45) }; for _ in 0..<3 { shot("warcry", p + V(r(-8, 8), 0, r(-8, 8)), 0.42, 12, wobble: 0.1) } }; if q.mode == .cheer, now(16) { shot("cheer", p, 0.5, 22) } else if q.mode == .charge, now(20) { shot("warcry", p + V(r(-9, 9), 0, r(-9, 9)), 0.36, 10, wobble: 0.12) } }
        if now(9), sim.outcome == nil { let near = sim.squads.indices.filter { sim.squads[$0].alive > 2 && simd_distance(ground(sim.squads[$0].pos), here) < 90 }; if let k = near.randomElement() { let q = sim.squads[k]; if let v = CityTongue.shared.says(.init(key: UInt64(k), female: false, child: false, elder: false), .order) { let p = ground(q.pos, 1.7); shots.append(Shot(sound: "", at: p, gain: 0.75, near: 8, late: late(p), buffer: v, voice: UInt64(900 + k))) } } }
        // ---- the soldier followed: boots or hooves, in step
        if let i = follow, sim.fighters.indices.contains(i) { let f = sim.fighters[i], t = sim.armies[f.side][f.troop], stride: Float = t.body == .rider || t.body == .chariot ? 1.1 : 0.78; if t.body == .foot || t.body == .rider { if walked.0 == i, floorf(f.travelled / stride) > floorf(walked.1 / stride) { shot(sim.snow > 0.3 ? "stepsnow" : sim.wet > 0.4 ? "stepwater" : "stepgrass", ground(f.pos, 0.1), t.body == .foot ? 0.10 : 0.55, 3, rate: t.body == .foot ? 1 : 0.7); if t.body == .rider, r() < 0.04 { shot("snort", ground(f.pos, 1.8), 0.4, 4) } } }; walked = (i, f.travelled) }
        if snap?.condition == .thunderstorm { storm -= dt; if storm < 0 { storm = r(7, 24); let g = r(0, 6.28); shots.append(Shot(sound: "thunder", at: here + V(cosf(g), 0.7, sinf(g)) * 600, gain: 0.9, near: 500)) } }
        return (ears, all, shots, [:])
    }
}

/// Whether there is sound, and how loud.
enum SoundSettings {
    static var volume: Float { let d = UserDefaults.standard; if d.object(forKey: "soundOn") != nil, !d.bool(forKey: "soundOn") { return 0 }; return d.object(forKey: "soundVolume") == nil ? 0.8 : Float(d.double(forKey: "soundVolume")) }
}
