import Foundation
import simd

extension SplitMix64: RandomNumberGenerator {}

// MARK: - Who fights, and with what

/// One nation as it takes the field.
struct BattleSide {
    var name = "", color = SIMD3<Float>(0.8, 0.2, 0.2)      // linear
    var era = 3
    /// Navy and air force technology, with how many ships and aircraft are left.
    var naval = 0, air = 0, ships = 0, planes = 0
    /// Share of the land army on horseback, with the guns and in tanks.
    var infantry: Float = 0.6, missile: Float = 0.2, cavalry: Float = 0.2, guns: Float = 0, armour: Float = 0
    /// Fighting strength relative to the other side (1 = equal).
    var strength: Float = 1
    var climate = CityWardrobe.Climate(latitude: 40, longitude: 0, biome: .temperateForest, temperature: 15, era: 3)
    /// Who commands: their intelligence decides how the army is drawn up.
    var leader = BattleLeader()
}

struct BattleSetup {
    var seed: UInt64 = 1
    var sides = [BattleSide(), BattleSide()]        // attacker, defender
    var coastal = false
}

enum BattleClip: Int, CaseIterable {
    case Stand1, Walk1, Run1, Slash, Stab, Throw, StandB, WalkB, RunB, Bow, RideLance, RideBow, Stand2, Walk2, Run2, Thrust, StandG, WalkG, RunG, Fire, Kneel, Ram, Crew, Cheer, Ride, RideSlash, RideGun, DieBack, DieFront
    case Stand, Walk, Run, Die          // horses
    case Flee, Yield, YieldDown, YieldKneel      // running for dear life; hands up, going down, on the knees with hands behind the head
    var name: String { "\(self)" }
}

/// A kind of soldier, gun or vehicle: how it is equipped, moves and fights.
struct BattleTroop {
    enum Body { case foot, rider, chariot, gun, vehicle }
    enum Role: Int { case infantry, missile, cavalry, guns, armour, antiAir }
    enum Grip { case hand, stab, pole, bow, gun, throwing }
    enum Shot { case none, arrow, javelin, stone, bolt, ball, bullet, burst, shell, rocket, beam, flak, sam, laser }
    var name: String, role: Role, body = Body.foot, weight: Float = 1
    var weapon: BattleMesh?, shield: BattleMesh?, head: [BattleMesh] = [], chest: [BattleMesh] = []
    var grip = Grip.hand, shot = Shot.none
    var range: Float = 1.7, cycle: Float = 1.6, damage: Float = 45, accuracy: Float = 0.5, splash: Float = 0
    var hp: Float = 100, guardUp: Float = 0           // chance that a shield or armour turns a blow or arrow
    var count = 20, rows = 4, gap: Float = 1.25, points: Float = 1
    var walk: Float = 1.7, run: Float = 3.9
    var mesh: BattleMesh?, turret: BattleMesh?, turretAt = SIMD3<Float>.zero, muzzle = SIMD3<Float>(0, 1.45, 0.9), crew = 0
    var smoky: Float = 0.25                          // black powder fouls the field
    var size: Float { body == .foot ? 0.42 : body == .rider ? 1.15 : body == .chariot ? 1.9 : body == .gun ? 1.6 : 2.4 }

    /// The order of battle of one nation, by era.
    static func army(_ s: BattleSide, airThreat: Bool) -> [BattleTroop] {
        typealias T = BattleTroop; let e = min(max(s.era, 0), 13)
        func foot(_ n: String, _ w: BattleMesh, _ g: Grip, shield: BattleMesh? = nil, head: [BattleMesh] = [], chest: [BattleMesh] = [], weight: Float = 1, _ f: (inout T) -> Void = { _ in }) -> T {
            var t = T(name: n, role: .infantry, weight: weight, weapon: w, shield: shield, head: head, chest: chest, grip: g); t.guardUp = (shield == nil ? 0 : 0.30) + (chest.contains { $0 == .plate || $0 == .cuirass || $0 == .scaleShirt } ? 0.15 : 0); if g == .pole { t.range = 2.2 }; f(&t); return t }
        func archer(_ n: String, _ w: BattleMesh, _ g: Grip, _ shot: Shot, range: Float, cycle: Float, head: [BattleMesh] = [], chest: [BattleMesh] = [.quiver], weight: Float = 1, _ f: (inout T) -> Void = { _ in }) -> T {
            var t = T(name: n, role: .missile, weight: weight, weapon: w, head: head, chest: chest, grip: g, shot: shot, range: range, cycle: cycle, damage: 48, accuracy: 0.55); t.rows = 3; t.count = 18; t.gap = 1.5; f(&t); return t }
        func rider(_ n: String, _ w: BattleMesh, _ g: Grip, shield: BattleMesh? = nil, head: [BattleMesh] = [], chest: [BattleMesh] = [], weight: Float = 1, _ f: (inout T) -> Void = { _ in }) -> T {
            var t = T(name: n, role: .cavalry, body: .rider, weight: weight, weapon: w, shield: shield, head: head, chest: chest, grip: g); t.range = g == .pole ? 3.1 : 2.4; t.cycle = 1.3; t.damage = 80; t.accuracy = 0.62; t.hp = 170; t.guardUp = 0.25; t.count = 10; t.rows = 2; t.gap = 2.7; t.points = 2.6; t.walk = 3.0; t.run = 8.8; t.muzzle = SIMD3(0, 2.4, 0.9); f(&t); return t }
        func piece(_ n: String, _ m: BattleMesh, _ shot: Shot, range: Float, cycle: Float, damage: Float, splash: Float, muzzle: SIMD3<Float>, crew: Int = 3, weight: Float = 1, _ f: (inout T) -> Void = { _ in }) -> T {
            var t = T(name: n, role: .guns, body: .gun, weight: weight); t.mesh = m; t.shot = shot; t.range = range; t.cycle = cycle; t.damage = damage; t.accuracy = 0.8; t.splash = splash; t.hp = 260; t.count = 2; t.rows = 1; t.gap = 13; t.points = 9; t.walk = 1.3; t.run = 2.2; t.muzzle = muzzle; t.crew = crew; f(&t); return t }
        func tank(_ n: String, _ m: BattleMesh, _ turret: BattleMesh?, at: SIMD3<Float>, muzzle: SIMD3<Float>, hp: Float, damage: Float, cycle: Float, range: Float = 125, shot: Shot = .shell, weight: Float = 1, _ f: (inout T) -> Void = { _ in }) -> T {
            var t = T(name: n, role: .armour, body: .vehicle, weight: weight); t.mesh = m; t.turret = turret; t.turretAt = at; t.muzzle = muzzle; t.hp = hp; t.damage = damage; t.cycle = cycle; t.range = range; t.shot = shot; t.splash = 3.2; t.accuracy = 0.72; t.count = 3; t.rows = 1; t.gap = 13; t.points = 13; t.walk = 4.0; t.run = 7.0; f(&t); return t }
        let line: (inout T) -> Void = { $0.role = .infantry; $0.rows = 2; $0.count = 24; $0.gap = 1.0; $0.chest = [.crossbelts]; $0.smoky = 1 }
        var a: [T]
        switch e {
        case 0: a = [foot("Clubmen", .club, .hand, shield: .hideShield, weight: 0.5), foot("Spear levy", .stoneSpear, .stab, shield: .hideShield, weight: 0.5), archer("Hunters", .bow, .bow, .arrow, range: 62, cycle: 5.0, weight: 0.7), archer("Slingers", .sling, .throwing, .stone, range: 45, cycle: 4.2, chest: [], weight: 0.3) { $0.damage = 32 }]
        case 1: a = [foot("Bronze spearmen", .spear, .stab, shield: .roundShield, head: [.bronzeCap], weight: 0.65), foot("Swordsmen", .shortSword, .hand, shield: .roundShield, head: [.bronzeCap], weight: 0.35), archer("Archers", .bow, .bow, .arrow, range: 78, cycle: 4.6, head: [.leatherCap]), chariots()]
        case 2: a = [foot("Iron infantry", .shortSword, .hand, shield: .roundShield, head: [.bronzeCap, .nasalHelm], chest: [.scaleShirt], weight: 0.6), foot("Spearmen", .spear, .stab, shield: .roundShield, head: [.bronzeCap], weight: 0.4), archer("Archers", .bow, .bow, .arrow, range: 82, cycle: 4.6, head: [.leatherCap]), rider("Cavalry", .lance, .pole, shield: .roundShield, head: [.bronzeCap], chest: [.scaleShirt], weight: 0.6), chariots(0.4)]
        case 3: a = [foot("Legionaries", .shortSword, .hand, shield: .scutum, head: [.crestHelm], chest: [.scaleShirt], weight: 0.75) { $0.guardUp = 0.55 }, foot("Skirmishers", .javelin, .throwing, shield: .roundShield, head: [.bronzeCap], weight: 0.25) { $0.shot = .javelin; $0.range = 30; $0.cycle = 4.5; $0.damage = 60; $0.accuracy = 0.6 }, archer("Archers", .bow, .bow, .arrow, range: 88, cycle: 4.4, head: [.leatherCap]), rider("Cavalry", .lance, .pole, shield: .roundShield, head: [.crestHelm], chest: [.scaleShirt]), catapults(0.5), piece("Ballistae", .ballista, .bolt, range: 150, cycle: 6.5, damage: 160, splash: 1.3, muzzle: SIMD3(0, 1.4, 1.3), crew: 2, weight: 0.5)]
        case 4: a = [foot("Axemen", .axe, .hand, shield: .roundShield, head: [.nasalHelm], chest: [.scaleShirt], weight: 0.5), foot("Levy spears", .spear, .stab, shield: .kiteShield, head: [.nasalHelm], weight: 0.5), archer("Bowmen", .bow, .bow, .arrow, range: 86, cycle: 4.4, head: [.leatherCap], weight: 0.6), archer("Crossbowmen", .crossbow, .gun, .arrow, range: 78, cycle: 6.8, head: [.nasalHelm], weight: 0.4) { $0.damage = 70 }, rider("Knights", .lance, .pole, shield: .kiteShield, head: [.nasalHelm], chest: [.scaleShirt], weight: 0.7) { $0.hp = 200 }, rider("Mounted sergeants", .longSword, .hand, shield: .roundShield, head: [.nasalHelm], weight: 0.3)]
        case 5: a = [foot("Men-at-arms", .longSword, .hand, shield: .heaterShield, head: [.greatHelm], chest: [.plate], weight: 0.6) { $0.hp = 130 }, foot("Halberdiers", .halberd, .pole, head: [.nasalHelm], chest: [.cuirass], weight: 0.4), archer("Longbowmen", .bow, .bow, .arrow, range: 105, cycle: 4.0, head: [.leatherCap]), rider("Knights", .lance, .pole, shield: .heaterShield, head: [.greatHelm], chest: [.plate]) { $0.hp = 230; $0.guardUp = 0.4 }, piece("Trebuchets", .trebuchet, .stone, range: 260, cycle: 13, damage: 240, splash: 3.6, muzzle: SIMD3(0, 13, 2), crew: 3) { $0.count = 1; $0.points = 14; $0.turret = .trebuchetArm; $0.turretAt = SIMD3(0, 6.4, 0) }]
        case 6: a = [foot("Pikemen", .pike, .pole, head: [.morion], chest: [.cuirass]) { $0.range = 4.0; $0.count = 25; $0.rows = 5 }, archer("Musketeers", .matchlock, .gun, .bullet, range: 66, cycle: 9.5, head: [.morion], chest: []) { $0.role = .missile; $0.rows = 3; $0.count = 21; $0.smoky = 1; $0.accuracy = 0.30; $0.damage = 110 }, rider("Cuirassiers", .sabre, .hand, head: [.morion], chest: [.cuirass], weight: 0.7), rider("Pistoliers", .pistol, .gun, head: [.morion], chest: [.cuirass], weight: 0.3) { $0.shot = .bullet; $0.range = 22; $0.cycle = 4; $0.smoky = 1; $0.accuracy = 0.4 }, cannons(.cannon, "Field cannons")]
        case 7: a = [archer("Line infantry", .musket, .gun, .bullet, range: 68, cycle: 8.0, head: [.tricorne], weight: 1) { line(&$0); $0.accuracy = 0.30; $0.damage = 115 }, rider("Dragoons", .sabre, .hand, head: [.tricorne]), cannons(.cannon, "Field guns")]
        case 8: a = [archer("Line infantry", .musket, .gun, .bullet, range: 74, cycle: 7.2, head: [.shako], weight: 1) { line(&$0); $0.chest = [.crossbelts, .knapsack]; $0.accuracy = 0.32; $0.damage = 115 }, rider("Hussars", .sabre, .hand, head: [.shako]), cannons(.cannon, "Foot artillery")]
        case 9: a = [archer("Rifle infantry", .boltRifle, .gun, .bullet, range: 98, cycle: 4.6, head: [.kepi], weight: 1) { line(&$0); $0.chest = [.knapsack]; $0.count = 20; $0.gap = 1.35; $0.smoky = 0.5; $0.accuracy = 0.24; $0.damage = 115 }, rider("Cavalry", .sabre, .hand, head: [.kepi]), cannons(.fieldGun, "Field artillery"), machineGuns(0.4)]
        case 10: a = [rifles("Rifle infantry", .boltRifle, .bullet, cycle: 3.4, head: [.brodie], accuracy: 0.20), rider("Cavalry", .boltRifle, .gun, head: [.brodie]) { $0.shot = .bullet; $0.range = 45; $0.cycle = 3; $0.accuracy = 0.35 }, howitzers(0.6), machineGuns(0.4), tank("Landships", .landship, nil, at: .zero, muzzle: SIMD3(2.5, 1.4, 2.5), hp: 1100, damage: 150, cycle: 5.0, range: 95) { $0.walk = 1.9; $0.run = 2.6; $0.points = 18; $0.count = 2; $0.gap = 16 }]
        case 11: a = [rifles("Infantry", .assaultRifle, .burst, cycle: 2.6, head: [.combatHelm], accuracy: 0.16), howitzers(1), tank("Tanks", .tank2, .tank2Turret, at: SIMD3(0, 1.58, 0.3), muzzle: SIMD3(0, 0.4, 4.2), hp: 900, damage: 260, cycle: 5.0)]
        case 12: a = [rifles("Mechanised infantry", .assaultRifle, .burst, cycle: 2.2, head: [.combatHelm], accuracy: 0.19), tank("Self-propelled guns", .spg, .spgTurret, at: SIMD3(0, 1.65, -0.6), muzzle: SIMD3(0, 2.9, 5.6), hp: 420, damage: 320, cycle: 7, range: 380, weight: 0.6) { $0.role = .guns; $0.splash = 5; $0.count = 2; $0.gap = 18 }, tank("Rocket artillery", .rocketTruck, nil, at: .zero, muzzle: SIMD3(0, 4.2, 0.6), hp: 260, damage: 150, cycle: 9, range: 400, shot: .rocket, weight: 0.4) { $0.role = .guns; $0.splash = 4; $0.count = 1 }, tank("Main battle tanks", .tank3, .tank3Turret, at: SIMD3(0, 1.45, -0.1), muzzle: SIMD3(0, 0.42, 6.2), hp: 1200, damage: 380, cycle: 4.4, range: 140, weight: 0.7), tank("Armoured carriers", .carrier, nil, at: .zero, muzzle: SIMD3(0, 2.4, 2.6), hp: 480, damage: 45, cycle: 1.0, range: 105, shot: .burst, weight: 0.3) { $0.splash = 0; $0.accuracy = 0.4; $0.points = 9 }]
        default: a = [rifles("Orbital troopers", .beamRifle, .beam, cycle: 1.9, head: [.exoHelm], accuracy: 0.22) { $0.chest = [.exo]; $0.hp = 170 }, tank("Mass drivers", .massDriver, nil, at: .zero, muzzle: SIMD3(0, 4.8, 5.3), hp: 700, damage: 420, cycle: 6.5, range: 400) { $0.role = .guns; $0.splash = 5; $0.count = 1 }, tank("Fusion tanks", .tank4, .tank4Turret, at: SIMD3(0, 1.45, -0.2), muzzle: SIMD3(0, 0.3, 5.5), hp: 1400, damage: 420, cycle: 3.2, range: 145, shot: .beam)]
        }
        // Guns that look up, once there is something to shoot down.
        if airThreat, e >= 9 { a.append(e >= 13 ? tank("Laser defence", .laserTower, nil, at: .zero, muzzle: SIMD3(0, 3.6, 0.8), hp: 500, damage: 30, cycle: 2.4, range: 330, shot: .laser) { $0.role = .antiAir; $0.count = 1 } : e == 12 ? tank("Air-defence missiles", .samTruck, nil, at: .zero, muzzle: SIMD3(0, 4.3, -0.2), hp: 300, damage: 75, cycle: 7, range: 400, shot: .sam) { $0.role = .antiAir; $0.count = 1 } : piece("Anti-aircraft guns", .flak, .flak, range: 280, cycle: 1.1, damage: 16, splash: 0, muzzle: SIMD3(0, 3.4, 1.6), crew: 2) { $0.role = .antiAir; $0.accuracy = 0.35 }) }
        // Direct fire is fought closer than in life, so that both lines stay in view.
        for i in a.indices where [.bullet, .burst, .beam, .shell].contains(a[i].shot) && a[i].range < 200 && a[i].body != .rider { a[i].range *= 0.64 }
        // Shares of the army list, split between the types that fill each role.
        let shares: [Role: Float] = [.infantry: s.infantry, .missile: s.missile, .cavalry: s.cavalry, .guns: s.guns, .armour: s.armour, .antiAir: 0.10]
        for r in shares.keys { let sum = a.filter { $0.role == r }.reduce(0) { $0 + $1.weight }; for i in a.indices where a[i].role == r { a[i].weight *= (shares[r] ?? 0) / max(sum, 0.001) } }
        let total = max(0.001, a.reduce(0) { $0 + $1.weight }); for i in a.indices { a[i].weight /= total }
        return a.filter { $0.weight > 0.005 }

        func chariots(_ w: Float = 1) -> T { var t = T(name: "Chariots", role: .cavalry, body: .chariot, weight: w, weapon: .bow, head: [.bronzeCap], chest: [.quiver], grip: .bow, shot: .arrow); t.range = 52; t.cycle = 2.9; t.damage = 50; t.accuracy = 0.55; t.hp = 260; t.count = 4; t.rows = 1; t.gap = 5; t.points = 6; t.walk = 3.4; t.run = 8.2; t.muzzle = SIMD3(0, 2.2, 0.5); t.mesh = .chariot; return t }
        func catapults(_ w: Float) -> T { piece("Catapults", .catapult, .stone, range: 170, cycle: 9, damage: 190, splash: 2.6, muzzle: SIMD3(0, 3.0, 0.4), crew: 2, weight: w) { $0.turret = .catapultArm; $0.turretAt = SIMD3(0, 0.65, 0) } }
        func cannons(_ m: BattleMesh, _ n: String) -> T { piece(n, m, m == .cannon ? .ball : .shell, range: 230, cycle: m == .cannon ? 9 : 6.5, damage: 210, splash: m == .cannon ? 2.2 : 3.2, muzzle: SIMD3(0, 1.0, 1.6)) { $0.smoky = m == .cannon ? 1 : 0.6 } }
        func howitzers(_ w: Float) -> T { piece("Howitzers", .howitzer, .shell, range: 380, cycle: 7, damage: 300, splash: 4.6, muzzle: SIMD3(0, 2.5, 3.0), weight: w) }
        func machineGuns(_ w: Float) -> T { piece("Machine guns", .maxim, .burst, range: 115, cycle: 1.1, damage: 80, splash: 0, muzzle: SIMD3(0, 0.78, 1.0), crew: 2, weight: w) { $0.accuracy = 0.16; $0.hp = 190; $0.points = 7; $0.gap = 9 } }
        func rifles(_ n: String, _ w: BattleMesh, _ s: Shot, cycle: Float, head: [BattleMesh], accuracy: Float, _ f: (inout T) -> Void = { _ in }) -> T { archer(n, w, .gun, s, range: 108, cycle: cycle, head: head, chest: e == 10 ? [.knapsack] : []) { $0.role = .infantry; $0.count = 14; $0.rows = 2; $0.gap = 2.9; $0.points = 1.15; $0.accuracy = accuracy * 0.8; $0.damage = 95; $0.smoky = 0.12; f(&$0) } }
    }
}

// MARK: - What is on the field

struct BattleFighter {
    /// Fights on, runs for it, has laid down arms, or was taken and is free again because the own side won.
    enum Heart: Int { case fights, runs, yields, freed }
    var heart = Heart.fights, since: Float = 0, armed = true
    /// When a fighter who has lost heart gives up, if so; a gunner or driver who has left gun or vehicle; the prisoner a victor watches over.
    var doubt: Float = -1, afoot = false, duty = -1
    var side = 0, squad = 0, troop = 0, alive = true
    var pos = SIMD2<Float>.zero, vel = SIMD2<Float>.zero, yaw: Float = 0, slot = SIMD2<Float>.zero
    var hp: Float = 100, target: Int = -1, think: Float = 0
    var attack: Float = -1, struck = false, reload: Float = 0, pass: Float = 0, burst = 0, burstT: Float = 0
    var travelled: Float = 0, idle: Float = 0, seed: Float = 0, look = 0, row = 0
    var turret: Float = 0, kick: Float = 0, bearer = false
}
struct BattleSquad {
    enum Mode { case advance, hold, charge, cheer, rest }
    var side = 0, troop = 0, pos = SIMD2<Float>.zero, heading: Float = 0, mode = Mode.advance, target = -1, think: Float = 0, dist: Float = 999, alive = 0, lane: Float = 0, full = 0, broken = false
    /// How long it is held back after the armies set off, and a point it makes for first.
    var wait: Float = 0, via: SIMD2<Float>? = nil
}
struct BattleShot {
    var kind: BattleTroop.Shot, mesh: BattleMesh?, side: Int, pos: SIMD3<Float>, vel: SIMD3<Float>, gravity: Float, life: Float, damage: Float, splash: Float, accuracy: Float
    var plane = -1, trail = false, sea = false
}
struct BattleCorpse { var side: Int, troop: Int, look: Int, horse: Bool, clip: BattleClip, pos: SIMD2<Float>, yaw: Float, age: Float = 0, y: Float = 0, seed: Float = 0, armed = true }
struct BattleWreck { var side: Int, mesh: BattleMesh, turret: BattleMesh?, turretAt: SIMD3<Float>, pos: SIMD3<Float>, yaw: Float, turretYaw: Float, pitch: Float = 0, age: Float = 0, burn: Float, left = false }
/// A weapon thrown away.
struct BattleLitter { var side: Int, mesh: BattleMesh, pos: SIMD2<Float>, yaw: Float }
struct BattleShip {
    var side: Int, mesh: BattleMesh, level: Int, phase: Float, pos = SIMD2<Float>.zero, yaw: Float = 0, hp: Float, full: Float, reload: Float = 2, salvo = 0, salvoT: Float = 0, sinking: Float = -1, target = -1
}
struct BattlePlane {
    var side: Int, mesh: BattleMesh, level: Int, bomber: Bool, pos: SIMD3<Float>, dir: SIMD3<Float>, speed: Float, bank: Float = 0, hp: Float, reload: Float = 0, gun: Float = 0, falling = false, think: Float = 0, target = -1, ground = -1, seed: Float, age: Float = 0
}
struct BattlePuff {
    enum Kind: Int { case ring, scorch, smoke, dust, foam, fire, flash, spark, streak }
    var kind: Kind, pos: SIMD3<Float>, vel = SIMD3<Float>.zero, size: Float, grow: Float = 0, life: Float, age: Float = 0, color: SIMD4<Float>, rot: Float = 0, seed: Float = 0, axis = SIMD3<Float>.zero
}

/// How things stand, for the heads-up display.
/// Men, riders, guns and tanks are those still fighting; the rest have fallen, run away or surrendered (heads, crews included).
struct BattleCount { var standing = 0, fled = 0, captured = 0, freed = 0; var men = 0, riders = 0, guns = 0, tanks = 0, ships = 0, planes = 0, fallen = 0, shipsLost = 0, planesLost = 0, vehiclesLost = 0 }

// MARK: - The battle

/// Real-time battle between two nations, in metres. The attacker comes from -x,
/// the defender from +x; the sea, when there is one, lies towards -z.
final class BattleSim {
    let setup: BattleSetup, armies: [[BattleTroop]]
    private(set) var fighters: [BattleFighter] = [], squads: [BattleSquad] = [], shots: [BattleShot] = [], corpses: [BattleCorpse] = [], wrecks: [BattleWreck] = [], ships: [BattleShip] = [], planes: [BattlePlane] = [], puffs: [BattlePuff] = [], stuck: [(SIMD3<Float>, SIMD3<Float>)] = []
    private(set) var count = [BattleCount(), BattleCount()], time: Float = 0
    /// Strength of each side relative to the other; follows the war on the map.
    var strength: [Float]
    /// Set when the battle or the war is over: the side that won, or 2 when nobody did.
    var outcome: Int?
    /// The side that won on this field, before the war was over.
    private(set) var fought: Int?
    /// How each side is drawn up, and how long both stand before they set off.
    private(set) var plans = [BattlePlan(), BattlePlan()]
    static let setOff: Float = 6
    /// Armies that have lost heart, when the battle ended, and weapons thrown away.
    private(set) var broken = [false, false], ended: Float = -1, litter: [BattleLitter] = []
    private var gone = [0, 0], force0: [Float] = [1, 1], pace: Float = 0.5
    /// Everyone and everything that took the field. Nothing is added later.
    private(set) var start = [BattleCount(), BattleCount()]
    var wind = SIMD2<Float>(1.5, 0.4), wet: Float = 0, snow: Float = 0, dustColor = SIMD3<Float>(0.36, 0.28, 0.19)
    /// Height of the ground (metres) and where the sea starts (distance towards -z), if any.
    let ground: (SIMD2<Float>) -> Float, shore: Float?
    static let looks = 48, halfLength: Float = 235, halfDepth: Float = 70

    private var rng: SplitMix64, members: [[Int]] = []
    private let cell: Float = 6, gw = 96, gh = 48
    private var heads: [Int32], nexts: [Int32] = []

    init(_ s: BattleSetup, ground g: @escaping (SIMD2<Float>) -> Float, shore sh: Float?) {
        setup = s; ground = g; shore = sh; rng = SplitMix64(seed: s.seed ^ 0x4241_5454_4C45); strength = s.sides.map(\.strength)
        armies = (0..<2).map { BattleTroop.army(s.sides[$0], airThreat: s.sides[1 - $0].air > 0 && s.sides[1 - $0].planes > 0) }
        heads = Array(repeating: -1, count: 96 * 48)
        for side in 0..<2 { deploy(side); for i in 0..<fleet(side) { launch(side, Float(i)) }; for i in 0..<wing(side) { sortie(side, i) } }
        tally(); start = count; force0 = (0..<2).map(force)
    }

    func r(_ a: Float = 0, _ b: Float = 1) -> Float { a + (b - a) * rng.nextFloat() }
    private func forward(_ side: Int) -> Float { side == 0 ? 1 : -1 }
    private func at(_ p: SIMD2<Float>, _ h: Float) -> SIMD3<Float> { SIMD3(p.x, ground(p) + h, p.y) }
    private func facing(_ v: SIMD2<Float>) -> Float { atan2f(v.x, v.y) }
    private func dirOf(_ yaw: Float) -> SIMD2<Float> { SIMD2(sinf(yaw), cosf(yaw)) }
    private func turn(_ a: Float, _ b: Float, _ m: Float) -> Float { var d = (b - a).truncatingRemainder(dividingBy: 2 * .pi); if d > .pi { d -= 2 * .pi }; if d < -.pi { d += 2 * .pi }; return a + min(max(d, -m), m) }
    /// A point of the unit's own frame (x left, z ahead) in the world.
    private func local(_ p: SIMD2<Float>, _ yaw: Float, _ o: SIMD3<Float>) -> SIMD3<Float> { let c = cosf(yaw), s = sinf(yaw), q = SIMD2(p.x + o.x * c + o.z * s, p.y - o.x * s + o.z * c); return SIMD3(q.x, ground(p) + o.y, q.y) }

    // MARK: Raising troops

    private func budget(_ side: Int) -> Float { 540 * min(1.25, max(0.72, powf(max(strength[side], 0.05), 0.30))) }
    private func points(_ side: Int, troop: Int? = nil) -> Float { var p: Float = 0; for s in squads where s.side == side && s.alive > 0 && (troop == nil || s.troop == troop) { p += Float(s.alive) * armies[side][s.troop].points }; return p }

    private func deploy(_ side: Int) {
        let counts = armies[side].map { max(1, Int((budget(side) * $0.weight / (Float($0.count) * $0.points)).rounded())) }, f = forward(side), ground = self.ground
        plans[side] = BattlePlan.draw(troops: armies[side], counts: counts, own: setup.sides[side], foe: setup.sides[1 - side], attacks: side == 0, seed: setup.seed ^ UInt64(side * 7919 + 101)) { ground(SIMD2(-f * $0, $1)) }
        for p in plans[side].posts { raise(side, p.troop, SIMD2(-f * p.back, p.z)); squads[squads.count - 1].wait = p.wait; squads[squads.count - 1].via = p.via.map { SIMD2(f * $0.x, $0.y) } }
    }
    private func raise(_ side: Int, _ k: Int, _ at: SIMD2<Float>) {
        let t = armies[side][k]; var q = BattleSquad(side: side, troop: k, pos: at); q.heading = forward(side) > 0 ? .pi / 2 : -.pi / 2; q.alive = t.count; q.full = t.count; q.lane = at.y; q.think = r(0, 0.4)
        let id = squads.count; squads.append(q); members.append([])
        let cols = (t.count + t.rows - 1) / t.rows
        for i in 0..<t.count {
            let row = i / cols, col = i % cols
            var f = BattleFighter(side: side, squad: id, troop: k); f.slot = SIMD2((Float(col) - Float(cols - 1) / 2) * t.gap + (row % 2 == 0 ? 0 : t.gap * 0.5) + r(-0.12, 0.12) * t.gap, -Float(row) * t.gap * 1.25 + r(-0.1, 0.1) * t.gap)
            f.row = row; f.hp = t.hp * r(0.85, 1.15); f.seed = r(); f.look = Int(r(0, Float(Self.looks) - 0.01)); f.yaw = q.heading; f.reload = t.body == .foot ? r(0, 0.7) + Float(row) * (t.shot == .bullet && t.rows == 3 ? t.cycle / 3 : 0) : r(0.5, t.cycle); f.think = r(0, 0.4)
            f.bearer = t.body == .foot && setup.sides[side].era <= 9 && i == cols / 2
            let c = cosf(q.heading), s = sinf(q.heading); f.pos = at + SIMD2(f.slot.x * c + f.slot.y * s, -f.slot.x * s + f.slot.y * c)
            fighters.append(f)
        }
    }
    /// Nobody joins a battle once it has begun: it is over as soon as one side has no one left who still fights, the others having fallen, run or surrendered. Flak cannot fight on alone.
    private func decide() {
        guard outcome == nil else { return }; let left = (0..<2).map { side in squads.contains { $0.side == side && $0.alive > 0 && armies[side][$0.troop].role != .antiAir } }
        if left[0] != left[1] { outcome = left[0] ? 0 : 1; fought = outcome } else if !left[0] { outcome = 2; fought = 2 }
    }

    // MARK: One moment

    func step(_ dt: Float) {
        time += dt
        grid(); think(dt); courage(dt)
        for i in fighters.indices where fighters[i].alive { act(i, dt) }
        decide(); fly(dt); sail(dt); flight(dt); settle(dt)
    }

    private func grid() {
        for i in heads.indices { heads[i] = -1 }; if nexts.count < fighters.count { nexts = Array(repeating: -1, count: fighters.count + 64) }
        for k in members.indices { members[k].removeAll(keepingCapacity: true) }
        for i in fighters.indices where fighters[i].alive { let c = index(fighters[i].pos); nexts[i] = heads[c]; heads[c] = Int32(i); if fighters[i].heart == .fights { members[fighters[i].squad].append(i) } }
    }
    // MARK: Losing heart

    /// People stay longer with a leader who knows what they are doing: the part of an army left when it gives way, and the losses at which a unit does.
    private static let nerve: [Float] = [0.56, 0.48, 0.42, 0.36], grit: [Float] = [0.60, 0.68, 0.75, 0.80]
    private func wit(_ side: Int) -> Int { BattlePlan.skill(setup.sides[side].leader.intelligence).rawValue }
    private func force(_ side: Int) -> Float { var p: Float = 0; for f in fighters where f.alive && f.side == side && f.heart == .fights && armies[side][f.troop].role != .antiAir { p += armies[side][f.troop].points }; return p }
    private func heads(_ f: BattleFighter) -> Int { let t = armies[f.side][f.troop]; return f.afoot || t.body == .foot || t.body == .rider ? 1 : t.body == .chariot ? 2 : max(2, t.crew) }
    private func foes(_ i: Int, _ rad: Float) -> Int { let f = fighters[i]; var n = 0; around(f.pos, rad) { j in let g = fighters[j]; if g.side != f.side, g.alive, g.heart == .fights, simd_distance_squared(g.pos, f.pos) < rad * rad { n += 1 } }; return n }

    /// Few armies fight to the last man. Units that bleed lose people one by one; a side that has lost too much against a stronger enemy breaks as a whole.
    private func courage(_ dt: Float) {
        if let w = outcome { if ended < 0 { ended = time }; if w < 2, !broken[1 - w] { give(1 - w, within: 2.5) } }
        pace -= dt
        if pace <= 0 { pace = 0.5
            if outcome == nil {
                let p = [force(0), force(1)]
                for side in 0..<2 where !broken[side] { let left = p[side] / max(1, force0[side]), odds = p[side] / max(1, p[1 - side]); if (left < Self.nerve[wit(side)] && odds < 0.85) || (left < 0.20 && odds < 1) || (left < 0.65 && odds < 0.30) { give(side, within: 6) } }
                for k in squads.indices where squads[k].full >= 8 && squads[k].alive > 0 && !squads[k].broken && !broken[squads[k].side] {
                    let lost = 1 - Float(squads[k].alive) / Float(squads[k].full)
                    if lost > Self.grit[wit(squads[k].side)] { squads[k].broken = true; for i in members[k] { fighters[i].doubt = time + r(0, 4) } } else if lost > 0.35 { for i in members[k] where r() < 0.010 * lost { fighters[i].doubt = time } }
                }
            } else { watch() }
            // Whoever is caught while running may still give up.
            for i in fighters.indices where fighters[i].alive && fighters[i].heart == .runs && (fighters[i].afoot || [.foot, .rider].contains(armies[fighters[i].side][fighters[i].troop].body)) && foes(i, 4.5) > 0 && r() < 0.16 { yield(i) }
        }
        for i in fighters.indices where fighters[i].alive && fighters[i].heart == .fights && fighters[i].doubt >= 0 && time >= fighters[i].doubt { lose(i) }
    }
    /// The whole side loses heart; a few hold out a little longer than the rest.
    private func give(_ side: Int, within s: Float) { broken[side] = true; for i in fighters.indices where fighters[i].alive && fighters[i].side == side && fighters[i].heart == .fights { let t = time + (r() < 0.07 ? r(1, 2.2) * s : r(0.05, 1) * s); fighters[i].doubt = fighters[i].doubt < 0 ? t : min(fighters[i].doubt, t) } }
    /// Runs or surrenders: with the enemy upon them, or under modern fire, more people raise their hands.
    private func lose(_ i: Int) {
        let f = fighters[i], t = armies[f.side][f.troop], n = foes(i, 13), late = setup.sides[f.side].era >= 7; var p: Float = n > 0 ? min(0.80, 0.34 + 0.07 * Float(n)) : late ? 0.32 : 0.10
        switch t.body { case .rider: p *= 0.35; case .chariot: p = 0; case .gun: p = max(p, 0.40); default: break }
        if r() < p { yield(i) } else if t.body == .gun { bail(i, .runs) } else { turnTail(i) }
    }
    private func stop(_ i: Int, _ h: BattleFighter.Heart) { fighters[i].heart = h; fighters[i].since = time; fighters[i].doubt = -1; fighters[i].attack = -1; fighters[i].burst = 0; fighters[i].target = -1; fighters[i].pass = 0 }
    private func disarm(_ i: Int) { let f = fighters[i], t = armies[f.side][f.troop]; guard f.armed else { return }; fighters[i].armed = false; if !f.afoot, t.body == .foot || t.body == .rider { let p = f.pos + dirOf(f.yaw + 0.5) * 0.75; if let w = f.bearer ? .pole : t.weapon { litter.append(BattleLitter(side: f.side, mesh: w, pos: p, yaw: f.yaw + r(0.6, 2.4))) }; if let s = t.shield { litter.append(BattleLitter(side: f.side, mesh: s, pos: p - dirOf(f.yaw - 1) * 1.1, yaw: r(0, 6))) } } }
    private func turnTail(_ i: Int) { stop(i, .runs); if armies[fighters[i].side][fighters[i].troop].body == .foot, r() < 0.55 { disarm(i) } }
    private func yield(_ i: Int) { let b = armies[fighters[i].side][fighters[i].troop].body; if !fighters[i].afoot, b == .gun || b == .vehicle { bail(i, .yields); return }; stop(i, .yields); disarm(i) }
    /// The crew leaves its gun or vehicle standing, to run or to give itself up. They are the people who served it all along.
    private func bail(_ i: Int, _ h: BattleFighter.Heart) {
        let f = fighters[i], t = armies[f.side][f.troop], n = heads(f), ahead = dirOf(f.yaw), left = SIMD2(ahead.y, -ahead.x); fighters[i].alive = false
        for k in 0..<n { var g = f; g.afoot = true; g.armed = false; g.heart = h; g.since = time + Float(k) * 0.25; g.doubt = -1; g.attack = -1; g.burst = 0; g.target = -1; g.vel = .zero; g.hp = 100; g.seed = r(); g.look = (f.look + k * 5) % Self.looks; g.pos = f.pos - ahead * (Float(k) * 1.1 - 0.4) + left * (k % 2 == 0 ? 1 : -1) * (t.size + 0.7); fighters.append(g) }
        wrecks.append(BattleWreck(side: f.side, mesh: t.mesh!, turret: t.turret, turretAt: t.turretAt, pos: at(f.pos, 0), yaw: f.yaw, turretYaw: f.turret, burn: 0, left: true))
    }
    /// Once it is over, some of the victors walk up to the prisoners and stand guard.
    private func watch() {
        guard let w = outcome, time - ended > 3 else { return }; for i in fighters.indices where fighters[i].alive && (fighters[i].side == w || w == 2) && fighters[i].heart == .yields { fighters[i].heart = .freed }; if w == 2 { return }; let held = Set(fighters.lazy.filter { $0.alive && $0.duty >= 0 }.map(\.duty)); var all = 0
        for c in fighters.indices where fighters[c].alive && fighters[c].side != w && fighters[c].heart == .yields { all += 1; if all % 3 != 1 || held.contains(c) { continue }
            var best: Float = 150 * 150, pick = -1; for i in fighters.indices where fighters[i].alive && fighters[i].side == w && fighters[i].heart == .fights && fighters[i].duty < 0 && armies[w][fighters[i].troop].body == .foot && !fighters[i].bearer { let d = simd_distance_squared(fighters[i].pos, fighters[c].pos); if d < best { best = d; pick = i } }
            if pick >= 0 { fighters[pick].duty = c } }
    }

    private func index(_ p: SIMD2<Float>) -> Int { min(gh - 1, max(0, Int(p.y / cell + Float(gh) / 2))) * gw + min(gw - 1, max(0, Int(p.x / cell + Float(gw) / 2))) }
    @inline(__always) private func around(_ p: SIMD2<Float>, _ rad: Float, _ body: (Int) -> Void) {
        let x0 = max(0, Int((p.x - rad) / cell + Float(gw) / 2)), x1 = min(gw - 1, Int((p.x + rad) / cell + Float(gw) / 2)), z0 = max(0, Int((p.y - rad) / cell + Float(gh) / 2)), z1 = min(gh - 1, Int((p.y + rad) / cell + Float(gh) / 2)); if x1 < x0 || z1 < z0 { return }
        for z in z0...z1 { for x in x0...x1 { var i = heads[z * gw + x]; while i >= 0 { body(Int(i)); i = nexts[Int(i)] } } }
    }

    // MARK: Squads

    private func think(_ dt: Float) {
        // With nobody left before them, the guns have to go to the enemy themselves.
        let alone = (0..<2).map { side in !squads.contains { $0.side == side && $0.alive > 0 && ![.guns, .antiAir].contains(armies[side][$0.troop].role) } }
        for k in squads.indices {
            let m = members[k]; squads[k].alive = m.count; if m.isEmpty { continue }
            var c = SIMD2<Float>.zero; for i in m { c += fighters[i].pos }; c /= Float(m.count)
            let side = squads[k].side, t = armies[side][squads[k].troop]
            if let w = outcome { squads[k].mode = (w == side || w == 2) && (ended < 0 || time - ended < 20 + Float(k % 7) * 2) ? .cheer : .rest; continue }
            if time < Self.setOff { squads[k].mode = .rest; continue }; let wit = wit(side)
            squads[k].think -= dt
            if squads[k].think <= 0 || squads[k].target < 0 || squads[squads[k].target].alive == 0 {
                squads[k].think = r(0.5, 1.0) * (t.role == .guns ? 6 : 1); var best: Float = 1e9, pick = -1
                for j in squads.indices where squads[j].side != side && squads[j].alive > 0 {
                    let d = squads[j].pos - c, foe = armies[1 - side][squads[j].troop].role; var s = simd_length(SIMD2(d.x, d.y * 1.5))
                    if t.role == .cavalry, wit > 0, foe == .missile || foe == .guns { s *= wit > 1 ? 0.55 : 0.75 }; if wit == 0 { s *= r(0.7, 1.4) }; if t.role == .armour, foe == .armour { s *= 0.75 }; if t.role == .guns { s *= r(0.4, 1.4) }
                    if s < best { best = s; pick = j }
                }
                squads[k].target = pick
            }
            let j = squads[k].target
            guard j >= 0 else { squads[k].mode = .advance; if abs(squads[k].pos.x) > 20 || squads[k].pos.x * forward(side) < 0 { squads[k].pos.x += forward(side) * t.walk * dt }; continue }
            let d = squads[j].pos - c, far = simd_length(d), dir = far > 0.01 ? d / far : dirOf(squads[k].heading); squads[k].dist = far
            let want = facing(d), reach = t.shot == .none ? 34 : t.role == .antiAir ? 400 : t.range * 0.86; squads[k].heading = turn(squads[k].heading, want, dt * (t.body == .foot ? 0.7 : 0.5))
            // Held back until their time comes, the enemy is upon them, or the enemy breaks.
            if time < Self.setOff + squads[k].wait, far > (t.shot == .none ? 36 : reach), !broken[1 - side] { squads[k].mode = .hold; continue }
            // On the way round the enemy's flank.
            if let v = squads[k].via { let w = v - c, l = simd_length(w); if l < 15 || far < 20 || broken[1 - side] { squads[k].via = nil } else { let n = w / l; squads[k].mode = .advance; squads[k].heading = turn(squads[k].heading, facing(n), dt * 1.2); if simd_dot(squads[k].pos - c, n) < 9 { squads[k].pos += n * t.run * 0.85 * dt }; continue } }
            // Guns and flak stay behind the line; everyone else closes to where their weapons tell.
            let post = -forward(side) * (t.role == .antiAir ? 104 : 84)
            if t.role == .guns || t.role == .antiAir { if squads[k].pos.x * forward(side) < post * forward(side) { squads[k].pos.x += forward(side) * t.walk * 1.5 * dt; squads[k].mode = .advance } else if t.role == .guns, alone[side], far > t.range * 0.8 { squads[k].pos += dir * t.walk * 1.5 * dt; squads[k].mode = .advance } else { squads[k].mode = .hold }; continue }
            if far > reach {
                let edge = squads[k].pos.x * forward(side) > 150 && dir.x * forward(side) > 0
                squads[k].mode = .advance; let v = far > reach + 45 ? t.run * 0.80 : t.walk; if !edge { let ahead = simd_dot(squads[k].pos - c, dir); if ahead < 7 { squads[k].pos += simd_normalize(dir + SIMD2(forward(side) * 0.35, 0)) * v * dt } }
            } else if t.shot == .none { squads[k].mode = .charge; squads[k].pos = c } else { squads[k].mode = .hold }
            squads[k].pos.y = min(max(squads[k].pos.y, -Self.halfDepth - 6), Self.halfDepth + 14)
        }
    }

    // MARK: Soldiers

    private func nearest(_ i: Int, _ rad: Float) -> Int {
        let f = fighters[i]; var best = rad * rad, pick = -1
        around(f.pos, rad) { j in let g = fighters[j]; if g.side != f.side, g.alive, g.heart.rawValue < 2 { let d = simd_length_squared(g.pos - f.pos) * (g.heart == .runs ? 3 : 1); if d < best { best = d; pick = j } } }; return pick
    }

    private func act(_ i: Int, _ dt: Float) {
        var f = fighters[i]; let t = armies[f.side][f.troop], q = squads[f.squad], kind = f.afoot ? .foot : t.body, flees = f.heart == .runs, yields = f.heart == .yields || f.heart == .freed, over = q.mode == .cheer || q.mode == .rest
        f.reload -= dt; f.think -= dt; f.kick *= expf(-dt * 5); f.idle += dt
        let c = cosf(q.heading), s = sinf(q.heading), home = q.pos + SIMD2(f.slot.x * c + f.slot.y * s, -f.slot.x * s + f.slot.y * c)
        var goal = home, speed = t.run, face = q.heading, hurry = false
        let ranged = t.shot != .none, up = t.role == .antiAir
        if f.target >= 0, !fighters[f.target].alive || fighters[f.target].side == f.side || fighters[f.target].heart == .yields { f.target = -1 }
        if f.duty >= 0, !fighters[f.duty].alive { f.duty = -1 }; if over, !flees, !yields { f.target = -1; f.attack = -1; f.burst = 0 }

        if yields { goal = f.pos; face = f.yaw }
        else if flees {      // back where they came from, and away from whoever is close
            if f.pos.x * forward(f.side) < -Self.halfLength { gone[f.side] += heads(f); drop(i, fallen: false); return }
            var d = SIMD2(-forward(f.side), (f.seed - 0.5) * 0.7); let n = nearest(i, 11); if n >= 0 { let e = f.pos - fighters[n].pos; d += e / max(1, simd_length_squared(e)) * 3.5 }; if d.x * forward(f.side) > -0.15 { d.x = -forward(f.side) * 0.15 }
            goal = f.pos + simd_normalize(d) * 14; hurry = true
        } else if f.duty >= 0 { let c = fighters[f.duty].pos, e = f.pos - c; goal = c + e / max(simd_length(e), 0.1) * 2.1 }
        else { switch q.mode {
        case .cheer, .rest: goal = f.pos
        default:
            // Pick someone to fight.
            if f.think <= 0 { f.think = r(0.3, 0.6)
                if up { f.target = -1 }
                else if ranged {
                    let close = t.body == .foot ? nearest(i, 7) : -1
                    if close >= 0 { f.target = close } else if q.target >= 0, let m = members[q.target].randomElement(using: &rng), fighters[m].alive, simd_distance(fighters[m].pos, f.pos) < t.range { f.target = m } else { f.target = -1 }
                } else if q.mode == .charge || q.dist < 40 { let n = nearest(i, t.body == .foot ? 16 : 26); if n >= 0 { f.target = n } else if q.mode == .charge, q.target >= 0, let m = members[q.target].randomElement(using: &rng) { f.target = m } else { f.target = -1 } }
                else { f.target = -1 }
            }
            if f.target >= 0 {
                let g = fighters[f.target], d = g.pos - f.pos, far = simd_length(d), reach = t.range + armies[g.side][g.troop].size - 0.3, melee = !ranged || (far < 2.6 && t.body == .foot)
                face = facing(d)
                if melee {
                    if t.body == .rider, f.pass > 0 { f.pass -= dt; goal = f.pos + dirOf(f.yaw) * 10; hurry = true; face = f.yaw }      // ride through and wheel round
                    else if far > max(reach, 1.6) * 0.92 { goal = g.pos; hurry = q.mode == .charge } else { goal = f.pos; if f.reload <= 0, f.attack < 0 { f.attack = 0; f.struck = false } }
                    if t.body == .rider, far < reach, f.attack < 0, f.reload <= 0 { f.attack = 0; f.struck = false }
                } else if t.body == .rider || t.body == .chariot {
                    // Horse archers and chariots wheel past the enemy instead of standing still.
                    let side: Float = f.seed > 0.5 ? 1 : -1, n = d / max(far, 0.1); goal = f.pos + (SIMD2(-n.y, n.x) * side + n * (far > t.range * 0.7 ? 0.7 : -0.6)) * 12; hurry = true
                    if f.reload <= 0, f.attack < 0 { f.attack = 0; f.struck = false }; face = facing(goal - f.pos)
                } else if f.reload <= 0, f.attack < 0, simd_length(home - f.pos) < 4 || t.body != .foot { f.attack = 0; f.struck = false }
            } else if up, f.reload <= 0, f.attack < 0, planes.contains(where: { $0.side != f.side && !$0.falling && simd_distance(SIMD2($0.pos.x, $0.pos.z), f.pos) < t.range }) { f.attack = 0; f.struck = false }
        } }

        // Move, keeping clear of comrades and wreckage.
        var v = SIMD2<Float>.zero; let to = goal - f.pos, left = simd_length(to), slack: Float = kind == .foot ? 0.25 : 0.8
        let planted = f.attack >= 0 && t.body != .rider && t.body != .chariot
        if left > slack, !planted, !over || flees || f.duty >= 0 {
            speed = flees ? (f.afoot ? 3.9 : t.run * (f.armed ? 1 : 1.08)) : hurry || left > 7 ? t.run : min(t.run, max(t.walk, left * 1.1)); if q.mode == .advance, left < 5 { speed = min(t.run, max(t.walk, left * 0.9 + (q.dist > t.range + 45 ? t.run * 0.75 : t.walk * 0.6))) }
            v = to / left * min(speed * (0.92 + 0.16 * f.seed), left / max(dt, 0.001)); face = facing(v)
        }
        let R = t.size; var push = SIMD2<Float>.zero
        around(f.pos, R + 2.4) { j in if j == i { return }; let g = fighters[j], d = f.pos - g.pos, m = R + armies[g.side][g.troop].size, l = simd_length(d); if l < m { push += (l > 0.01 ? d / l : SIMD2(f.seed - 0.5, 0.3)) * (m - l) * (g.side == f.side ? 2.2 : 3.2) } }
        if kind == .gun && q.mode == .hold || yields && time - f.since > 1 { push = .zero }
        let ease = 1 - expf(-dt * (kind == .foot ? 8 : t.body == .vehicle ? 1.6 : 3)); f.vel += (v - f.vel) * ease
        // Vehicles and horses go where they point.
        var step = f.vel * dt; if kind != .foot { let h = dirOf(f.yaw); step = h * max(0, simd_dot(f.vel, h)) * dt }
        f.pos += step + push * dt; f.travelled += simd_length(step)
        f.pos.y = min(max(f.pos.y, -(shore ?? 200) + 6), 135)
        let moving = simd_length(step) / max(dt, 0.0001) > 0.35; if !moving && f.target < 0 { face = f.duty >= 0 ? facing(fighters[f.duty].pos - f.pos) : yields || flees || over ? f.yaw : q.heading }
        f.yaw = turn(f.yaw, face, dt * (kind == .foot ? 7 : t.body == .rider ? 2.6 : t.body == .chariot ? 1.9 : t.body == .vehicle ? 0.7 : (q.mode == .hold ? 0.8 : 1.5)))
        if t.turret != nil, kind == .vehicle { var aim: Float = 0; if f.target >= 0 { aim = facing(fighters[f.target].pos - f.pos) - f.yaw }; f.turret = turn(f.turret, aim, dt * 1.1) }
        if kind != .foot, moving, r() < dt * (t.body == .vehicle ? 7 : 2.2), snow < 0.5 || r() < 0.5 { dust(f.pos - dirOf(f.yaw) * R, t.body == .vehicle ? 1.5 : 0.9) }

        // Swing, loose or fire.
        if f.attack >= 0 {
            let long: Float = t.body == .gun || t.body == .vehicle ? 0.5 : t.grip == .bow ? 2.4 : t.grip == .throwing ? 1.6 : t.grip == .stab ? 1.0 : 1.2, hit: Float = t.grip == .bow ? 0.61 : t.grip == .throwing ? 0.56 : 0.5
            f.attack += dt / long
            if !f.struck, f.attack >= hit {
                f.struck = true; let cyc = t.cycle * r(0.94, 1.08), near = f.target >= 0 && simd_distance(fighters[f.target].pos, f.pos) < 3.4
                f.reload = cyc
                if ranged, !(near && t.body == .foot) { fighters[i] = f; loose(i, t); f = fighters[i]; if t.shot == .burst || t.shot == .flak { f.burst = t.shot == .flak ? 1 : 2; f.burstT = 0.10 } }
                else if f.target >= 0, near || t.body != .foot {
                    let odds = t.accuracy * powf(max(strength[f.side], 0.05), 0.22); if t.body == .rider { f.pass = r(1.0, 1.9) }; f.reload = ranged ? 1.4 : cyc
                    let j = f.target; fighters[i] = f; let hit = r() < odds, iron = t.grip != .throwing && setup.sides[f.side].era > 0; sound(hit && Float.random(in: 0...1) < 0.5 ? "stab" : iron && ranged == false ? "sword" : "swordwood", at(f.pos, 1.3), 0.62, 6); if Float.random(in: 0...1) < 0.16 { sound("grunt", at(f.pos, 1.6), 0.35, 4) }; if hit { hurt(j, ranged ? 40 : t.damage * r(0.75, 1.3), from: f.pos, blow: true) }; return
                }
            }
            if f.attack >= 1 { f.attack = -1 }
        }
        if f.burst > 0 { f.burstT -= dt; if f.burstT <= 0 { f.burst -= 1; f.burstT = 0.10; fighters[i] = f; loose(i, t); f = fighters[i] } }
        fighters[i] = f
    }

    /// Takes a fighter off the field; the fallen stay behind.
    private func drop(_ i: Int, fallen: Bool, from: SIMD2<Float>? = nil) {
        let f = fighters[i], t = armies[f.side][f.troop], kind = f.afoot ? .foot : t.body; fighters[i].alive = false; if !fallen { return }
        let spot = at(f.pos, 1), luck = Float.random(in: 0...1); switch kind { case .foot: sound("bodyfall", spot, 0.38, 5); if luck < 0.34 { sound(luck < 0.17 ? "scream" : "grunt", spot, 0.42, 9) }; case .rider: sound("neigh", spot, 0.55, 15); sound("bodyfall", spot, 0.5, 6, rate: 0.8); case .chariot: sound("neigh", spot, 0.55, 15); sound("crash", spot, 0.5, 15); default: sound("crash", spot, 0.6, 22) }
        func body(_ p: SIMD2<Float>, horse: Bool = false, _ y: Float = 0) { let front = from.map { simd_dot($0 - f.pos, dirOf(f.yaw)) < 0 } ?? false; corpses.append(BattleCorpse(side: f.side, troop: f.troop, look: f.look, horse: horse, clip: horse ? .Die : front ? .DieFront : .DieBack, pos: p, yaw: f.yaw + r(-0.3, 0.3), y: y, seed: f.seed, armed: f.armed)) }
        count[f.side].fallen += heads(f)
        let left = SIMD2(cosf(f.yaw), -sinf(f.yaw)), ahead = dirOf(f.yaw)
        switch kind {
        case .foot: body(f.pos)
        case .rider: body(f.pos, horse: true); body(f.pos + left * r(0.9, 1.3), 1.2)
        case .chariot: for sg in [Float(-1), 1] { body(f.pos + ahead * 2.5 + left * sg * 0.55, horse: true); body(f.pos + left * sg * 1.3) }; wrecks.append(BattleWreck(side: f.side, mesh: .chariot, turret: nil, turretAt: .zero, pos: at(f.pos, 0), yaw: f.yaw + 0.3, turretYaw: 0, pitch: 0.28, burn: 0)); count[f.side].vehiclesLost += 1
        case .gun: for k in 0..<t.crew { body(f.pos + ahead * r(-2.2, -0.6) + left * (Float(k) - 1) * 1.0) }; wrecks.append(BattleWreck(side: f.side, mesh: t.mesh!, turret: t.turret, turretAt: t.turretAt, pos: at(f.pos, 0), yaw: f.yaw + r(-0.4, 0.4), turretYaw: 0.4, pitch: 0.10, burn: setup.sides[f.side].era >= 6 ? 0.4 : 0.1)); count[f.side].vehiclesLost += 1
        case .vehicle: wrecks.append(BattleWreck(side: f.side, mesh: t.mesh!, turret: t.turret, turretAt: t.turretAt, pos: at(f.pos, 0), yaw: f.yaw, turretYaw: f.turret + 0.3, burn: 1)); count[f.side].vehiclesLost += 1; blast(at(f.pos, 1.2), 5)
        }
        if corpses.count > 420 { for k in 0..<(corpses.count - 420) { corpses[k].age = max(corpses[k].age, 60) } }
    }
    private func hurt(_ j: Int, _ dmg: Float, from: SIMD2<Float>, blow: Bool = false, blast: Bool = false) {
        guard fighters[j].alive, fighters[j].heart != .yields else { return }; let t = armies[fighters[j].side][fighters[j].troop], kind = fighters[j].afoot ? .foot : t.body
        // Shields and breastplates face forward: whoever is struck from the side or from behind has little to ward it off.
        let e = from - fighters[j].pos, open = blast || t.body == .gun ? false : simd_dot(e / max(simd_length(e), 0.01), dirOf(fighters[j].yaw)) < -0.1
        if !blast, fighters[j].armed, !open, r() < t.guardUp * (blow ? 1 : 0.8) { return }
        var d = open ? dmg * 1.35 : dmg; if kind == .vehicle { d *= blast ? 1 : 0.06 } else if kind == .gun, !blast { d *= 0.7 }
        fighters[j].hp -= d; if fighters[j].hp <= 0 { drop(j, fallen: true, from: from) }
    }

    // MARK: Shooting

    private func loose(_ i: Int, _ t: BattleTroop) {
        let f = fighters[i], era = setup.sides[f.side].era, edge = powf(max(strength[f.side], 0.05), 0.22)
        var muzzle = t.muzzle, yaw = f.yaw; if t.turret != nil, t.body == .vehicle { yaw += f.turret; let a = local(.zero, 0, .zero).y; _ = a; let p = local(f.pos, f.yaw, t.turretAt); muzzle = SIMD3(0, p.y - ground(f.pos) + t.muzzle.y, t.muzzle.z) }
        var from = local(f.pos, yaw, muzzle); let ahead = dirOf(yaw); fighters[i].kick = 1
        if t.shot == .flak || t.shot == .sam || t.shot == .laser { aim(i, t, from); return }
        guard f.target >= 0, fighters[f.target].alive else { return }
        let g = fighters[f.target], foe = armies[g.side][g.troop], to = at(g.pos, foe.body == .foot ? 1.1 : 1.4), far = simd_distance(from, to)
        func lob(_ k: BattleTroop.Shot, _ m: BattleMesh, _ v: Float, miss: Float, high: Float = 0) {
            let lead = g.vel * (far / v) * 0.8, e = SIMD2(r(-1, 1), r(-1, 1)) * miss, p = g.pos + lead + e, T = max(0.15, far / v + high), end = at(p, k == .arrow || k == .javelin ? 0.9 : 0.1); var vel = (end - from) / T; vel.y += 4.9 * T
            shots.append(BattleShot(kind: k, mesh: m, side: f.side, pos: from, vel: vel, gravity: 9.8, life: T, damage: t.damage, splash: t.splash, accuracy: t.accuracy * edge, trail: false))
        }
        switch t.shot {
        case .arrow: sound("bow", from, 0.34, 5); if Float.random(in: 0...1) < 0.3 { sound("arrowby", to + SIMD3(0, 2, 0), 0.24, 6) }; lob(.arrow, .arrow, 44, miss: 1.0 + far * 0.022, high: t.grip == .gun ? 0 : far * 0.006)
        case .javelin: sound("arrowby", from, 0.30, 5, rate: 0.8); lob(.javelin, .bolt, 24, miss: 0.8)
        case .stone where t.body == .foot: sound("arrowby", from, 0.28, 5); lob(.arrow, .ball, 34, miss: 1.2)
        case .stone: sound("catapult", from, 0.7, 20); lob(.stone, .stone, 38, miss: 3.0, high: 1.2); fighters[i].kick = 1
        case .bolt: sound("catapult", from, 0.5, 15, rate: 1.3); lob(.stone, .bolt, 75, miss: 1.6)
        case .ball: sound("cannon", from, 0.70, 45); lob(.ball, .ball, 130, miss: 2.2); smokeOut(from, ahead, 1.7 * t.smoky); flash(from, 1.8)
        case .shell: sound(t.range > 200 ? "howitzer" : "cannon", from, 0.70, 48, rate: t.body == .vehicle ? 1.15 : 1); if t.range > 200 { sound("shellby", to + SIMD3(0, 14, 0), 0.4, 18) }; lob(.shell, .shell, t.range > 200 ? 95 : 170, miss: t.range > 200 ? 6 : 1.6, high: t.range > 200 ? 0.9 : 0); smokeOut(from, ahead, t.body == .vehicle ? 1.0 : 1.3 * max(0.6, t.smoky)); flash(from, t.body == .vehicle ? 2.2 : 2.0); dust(f.pos + ahead * 2, 1.6)
        case .rocket: sound("rocket", from, 0.8, 40); for k in 0..<4 { from = local(f.pos, yaw, muzzle + SIMD3((Float(k) - 1.5) * 0.4, 0, 0)); lob(.rocket, .missile, 85, miss: 11, high: 1.2 + Float(k) * 0.3); shots[shots.count - 1].trail = true }; smokeOut(from, -ahead, 2.4); flash(from, 2)
        case .bullet, .burst, .beam:
            let old = t.smoky > 0.3, roll = Float.random(in: 0...1); if t.shot == .beam { sound("laser", from, 0.5, 20) } else if t.shot == .burst { if roll < 0.34 { sound("mg", from, 0.45, 26) } } else { sound(old ? "musket" : era >= 10 && roll < 0.3 ? "auto" : "rifle", from, 0.40, 24) }
            if t.shot != .beam, Float.random(in: 0...1) < 0.10 { sound(Float.random(in: 0...1) < 0.5 ? "bulletby" : "ricochet", to + SIMD3(0, 0.5, 0), 0.30, 6) }
            let hit = r() < t.accuracy * edge * min(1.5, 0.75 + 12 / max(far, 6)) * (t.body == .foot && masked(i, to: g.pos, far) ? 0.35 : 1), end = hit ? to : to + SIMD3(r(-2, 2), r(-0.9, 1.3), r(-2, 2)), d = end - from
            if t.shot == .beam { puffs.append(BattlePuff(kind: .streak, pos: (from + end) * 0.5, size: t.body == .vehicle ? 0.20 : 0.07, life: 0.14, color: SIMD4(setup.sides[f.side].color * 3 + SIMD3(0.4, 0.9, 1.6), 1), axis: d)); flash(from, t.body == .vehicle ? 1.3 : 0.35); if t.splash > 0 { blast(end, 2.6); splashDamage(SIMD2(end.x, end.z), t.splash, t.damage, side: f.side) } }
            else { if era >= 9 || r() < 0.3 { let L = min(9, simd_length(d)); puffs.append(BattlePuff(kind: .streak, pos: from + simd_normalize(d) * r(4, max(5, far * 0.7)), vel: simd_normalize(d) * 260, size: 0.035, life: min(0.12, far / 260), color: SIMD4(2.6, 1.7, 0.7, 0.8), axis: simd_normalize(d) * L)) }
                flash(from, t.body == .foot ? 0.45 : 0.7); if t.smoky > 0.3 || r() < 0.35 { smokeOut(from, ahead, 0.75 * t.smoky + 0.08) }; if !hit, r() < 0.4 { dust(SIMD2(end.x, end.z), 0.4) } }
            if hit, t.splash == 0 || t.shot == .burst { hurt(f.target, t.damage * r(0.8, 1.2), from: f.pos, blast: foe.body == .vehicle && t.body == .vehicle) }
            if hit, foe.body == .vehicle { spark(to, 4) }
        default: break
        }
    }
    /// Comrades from another unit stand in the line of fire, so that hardly anyone can take aim.
    private func masked(_ i: Int, to p: SIMD2<Float>, _ far: Float) -> Bool {
        let f = fighters[i], d = (p - f.pos) / max(far, 0.1); var block = false
        for q in [Float(5), 11, 18, 26] where q < far - 6 && !block { let c = f.pos + d * q; around(c, 1.1) { j in let g = fighters[j]; if g.side == f.side, g.squad != f.squad, g.heart == .fights, simd_distance_squared(g.pos, c) < 1.2 { block = true } } }
        return block
    }
    /// Fire at aircraft.
    private func aim(_ i: Int, _ t: BattleTroop, _ from: SIMD3<Float>) {
        let f = fighters[i]; var best = t.range, pick = -1; for (k, p) in planes.enumerated() where p.side != f.side && !p.falling { let d = simd_distance(p.pos, from); if d < best { best = d; pick = k } }; guard pick >= 0 else { return }
        let p = planes[pick], lead = p.pos + p.dir * p.speed * (best / 260), d = lead - from; fighters[i].yaw = turn(f.yaw, facing(SIMD2(d.x, d.z)), 0.5)
        switch t.shot {
        case .sam: sound("rocket", from, 0.7, 40); shots.append(BattleShot(kind: .sam, mesh: .missile, side: f.side, pos: from, vel: simd_normalize(SIMD3(d.x, abs(d.y) + 40, d.z)) * 70, gravity: 0, life: 7, damage: t.damage, splash: 0, accuracy: t.accuracy, plane: pick, trail: true)); smokeOut(from, -dirOf(f.yaw), 1.8); flash(from, 1.5)
        case .laser: sound("laser", from, 0.6, 30); puffs.append(BattlePuff(kind: .streak, pos: (from + p.pos) * 0.5, size: 0.22, life: 0.35, color: SIMD4(5, 0.9, 0.5, 1), axis: p.pos - from)); spark(p.pos, 6); strike(pick, t.damage)
        default: sound("cannon", from, 0.55, 40, rate: 1.45); sound("blastfar", p.pos, 0.35, 45, rate: 1.4); flash(from, 1.0); puffs.append(BattlePuff(kind: .streak, pos: from + simd_normalize(d) * 20, vel: simd_normalize(d) * 260, size: 0.05, life: 0.3, color: SIMD4(3, 1.8, 0.7, 1), axis: simd_normalize(d) * 9)); let q = lead + SIMD3(r(-1, 1), r(-1, 1), r(-1, 1)) * 9; puffs.append(BattlePuff(kind: .smoke, pos: q, vel: SIMD3(wind.x, 0, wind.y), size: 2.2, grow: 1.2, life: 3.2, color: SIMD4(0.035, 0.035, 0.038, 0.85), rot: r(0, 6), seed: r())); flash(q, 1.4); if r() < t.accuracy { strike(pick, t.damage) }
        }
    }
    private func splashDamage(_ p: SIMD2<Float>, _ rad: Float, _ dmg: Float, side: Int) {
        var hits: [(Int, Float)] = []; around(p, rad + 2.5) { j in let g = fighters[j]; if g.side == side { return }; let d = max(0, simd_distance(g.pos, p) - armies[g.side][g.troop].size); if d < rad { hits.append((j, 1 - 0.75 * d / rad)) } }; for (j, k) in hits { hurt(j, dmg * k, from: p, blast: true) }
    }

    private func flight(_ dt: Float) {
        var keep: [BattleShot] = []; keep.reserveCapacity(shots.count)
        for var s in shots {
            s.life -= dt
            if s.kind == .sam { if s.plane >= 0, s.plane < planes.count, planes[s.plane].side != s.side { let d = planes[s.plane].pos - s.pos, l = simd_length(d); s.vel = simd_normalize(simd_normalize(s.vel) + simd_normalize(d) * dt * 5) * 105; if l < 5 { strike(s.plane, s.damage); burst(s.pos, 2.6); continue } }; if s.life <= 0 { burst(s.pos, 1.6); continue } }
            s.vel.y -= s.gravity * dt; s.pos += s.vel * dt
            if s.trail { puffs.append(BattlePuff(kind: .smoke, pos: s.pos - s.vel * 0.02, vel: SIMD3(wind.x, 0.3, wind.y) * 0.5, size: 0.62, grow: 1.1, life: 2.4, color: SIMD4(0.62, 0.62, 0.62, 0.42), rot: r(0, 6), seed: r())); puffs.append(BattlePuff(kind: .smoke, pos: s.pos - s.vel * (0.02 + dt * 0.5), vel: SIMD3(wind.x, 0.3, wind.y) * 0.5, size: 0.62, grow: 1.1, life: 2.2, color: SIMD4(0.62, 0.62, 0.62, 0.42), rot: r(0, 6), seed: r())); if r() < 0.5 { puffs.append(BattlePuff(kind: .fire, pos: s.pos - simd_normalize(s.vel) * 1.8, size: 0.5, life: 0.07, color: SIMD4(5, 2.4, 0.8, 1), rot: r(0, 6), seed: r())) } }
            let p = SIMD2(s.pos.x, s.pos.z), sea = shore.map { -s.pos.z > $0 } ?? false, floor = sea ? 0 : ground(p)
            if s.kind != .sam, s.life <= 0 || s.pos.y <= floor { land(s, p, floor, sea: sea) } else { keep.append(s) }
        }
        shots = keep
    }
    private func land(_ s: BattleShot, _ p: SIMD2<Float>, _ floor: Float, sea: Bool) {
        if s.sea { // naval gunfire
            if let k = ships.indices.first(where: { ships[$0].side != s.side && ships[$0].sinking < 0 && abs(simd_dot(p - ships[$0].pos, dirOf(ships[$0].yaw))) < 30 && abs(simd_dot(p - ships[$0].pos, SIMD2(cosf(ships[$0].yaw), -sinf(ships[$0].yaw)))) < 8 }) { ships[k].hp -= s.damage; let q = SIMD3(p.x, 3.5, p.y); s.damage < 40 ? spark(q, 5) : blast(q, s.damage > 200 ? 4.5 : 2.6, ground: false); if ships[k].hp <= 0 { ships[k].sinking = 0; count[ships[k].side].shipsLost += 1; count[ships[k].side].fallen += 30; blast(SIMD3(ships[k].pos.x, 5, ships[k].pos.y), 9, ground: false) }; return }
            if sea { splash(SIMD3(p.x, 0, p.y), s.splash > 2 ? 3.2 : 1.6); return }
        }
        if sea { splash(SIMD3(p.x, 0, p.y), s.kind == .arrow ? 0.4 : 2); return }
        switch s.kind {
        case .arrow, .javelin:
            if Float.random(in: 0...1) < 0.5 { sound("arrowhit", SIMD3(p.x, floor + 0.3, p.y), 0.26, 4) }
            var best: Float = 1.1, pick = -1; around(p, 2.6) { j in let g = fighters[j]; if g.side != s.side { let d = simd_distance(g.pos, p) - (armies[g.side][g.troop].size - 0.42); if d < best { best = d; pick = j } } }
            if pick >= 0, r() < s.accuracy { hurt(pick, s.damage * r(0.8, 1.25), from: p - SIMD2(s.vel.x, s.vel.z) * 0.1) } else if s.mesh != .ball { stuck.append((SIMD3(p.x, floor + 0.12, p.y), simd_normalize(s.vel))); if stuck.count > 420 { stuck.removeFirst(60) } }
        case .stone, .ball: sound("rubble", SIMD3(p.x, floor, p.y), 0.55, 14, rate: 0.85); splashDamage(p, s.splash, s.damage, side: s.side); for _ in 0..<5 { dust(p + SIMD2(r(-1, 1), r(-1, 1)), 1.5) }; scorch(p, s.kind == .stone ? 1.3 : 0.9); spray(SIMD3(p.x, floor, p.y), 6)
        default: splashDamage(p, s.splash, s.damage, side: s.side); blast(SIMD3(p.x, floor, p.y), max(2.4, s.splash)); scorch(p, s.splash * 0.75)
        }
    }

    // MARK: Smoke and fire

    private func add(_ p: BattlePuff) { if puffs.count < 5200 { puffs.append(p) } }
    private func smokeOut(_ p: SIMD3<Float>, _ d: SIMD2<Float>, _ k: Float) {
        for i in 0..<max(1, Int(k * 3.2)) { let v = Float(i) * 1.1 + r(0.6, 2.2); add(BattlePuff(kind: .smoke, pos: p + SIMD3(d.x, 0, d.y) * Float(i) * 0.35 * k, vel: SIMD3(d.x * v + wind.x * 0.4, r(0.1, 0.5), d.y * v + wind.y * 0.4), size: 0.40 + 0.45 * k, grow: 0.55 + 0.5 * k, life: r(2.5, 5) + 2 * k, color: SIMD4(0.66, 0.65, 0.63, min(0.75, 0.32 + 0.28 * k)), rot: r(0, 6), seed: r())) } }
    private func flash(_ p: SIMD3<Float>, _ s: Float) { add(BattlePuff(kind: .flash, pos: p, size: s, life: 0.07, color: SIMD4(9, 5.2, 2.0, 1), rot: r(0, 6), seed: r())) }
    private func dust(_ p: SIMD2<Float>, _ s: Float) {
        if wet > 0.3, r() < wet * 0.8 { return }; let c = snow > 0.5 ? SIMD3<Float>(0.72, 0.76, 0.82) : dustColor
        add(BattlePuff(kind: .dust, pos: at(p, 0.25 * s), vel: SIMD3(wind.x * 0.3 + r(-0.4, 0.4), r(0.2, 0.7), wind.y * 0.3 + r(-0.4, 0.4)), size: 0.55 * s, grow: 0.7 * s, life: r(1.4, 2.8), color: SIMD4(c, 0.30), rot: r(0, 6), seed: r())) }
    private func spark(_ p: SIMD3<Float>, _ n: Int) { for _ in 0..<n { let v = SIMD3(r(-1, 1), r(0, 1.3), r(-1, 1)) * r(4, 11); add(BattlePuff(kind: .spark, pos: p, vel: v, size: 0.05, life: r(0.2, 0.6), color: SIMD4(6, 3, 1, 1), axis: v * 0.05)) } }
    private func spray(_ p: SIMD3<Float>, _ n: Int) { let c = snow > 0.5 ? SIMD3<Float>(0.6, 0.64, 0.7) : dustColor * 0.45; for _ in 0..<n { add(BattlePuff(kind: .dust, pos: p + SIMD3(0, 0.3, 0), vel: SIMD3(r(-3, 3), r(4, 9), r(-3, 3)), size: 0.5, grow: 0.9, life: r(0.8, 1.6), color: SIMD4(c, 0.8), rot: r(0, 6), seed: r())) } }
    private func scorch(_ p: SIMD2<Float>, _ s: Float) { let n = puffs.lazy.filter { $0.kind == .scorch }.count; if n > 160, let k = puffs.firstIndex(where: { $0.kind == .scorch }) { puffs.remove(at: k) }; puffs.append(BattlePuff(kind: .scorch, pos: at(p, 0.05), size: s, life: 150, color: SIMD4(0.05, 0.04, 0.032, 0.85), rot: r(0, 6), seed: r())) }
    private func burst(_ p: SIMD3<Float>, _ s: Float) { sound("blastfar", p, 0.7, 50, rate: 1.2); flash(p, s * 1.6); for _ in 0..<4 { add(BattlePuff(kind: .fire, pos: p + SIMD3(r(-1, 1), r(-1, 1), r(-1, 1)) * s * 0.3, vel: SIMD3(r(-2, 2), r(-1, 2), r(-2, 2)), size: s * 0.6, grow: s, life: r(0.3, 0.6), color: SIMD4(6, 2.6, 0.7, 1), rot: r(0, 6), seed: r())) }; for _ in 0..<4 { add(BattlePuff(kind: .smoke, pos: p, vel: SIMD3(r(-2, 2) + wind.x, r(-0.5, 1.5), r(-2, 2) + wind.y), size: s * 0.7, grow: s * 0.6, life: r(2, 4), color: SIMD4(0.07, 0.068, 0.066, 0.75), rot: r(0, 6), seed: r())) } }
    private func blast(_ p: SIMD3<Float>, _ s: Float, ground g: Bool = true) {
        sound("blast", p, min(0.85, 0.42 + s * 0.08), 18 + s * 7, rate: s > 4.5 ? 0.9 : 1.08); if g { sound("debris", p, 0.35, 12) }; flash(p + SIMD3(0, s * 0.3, 0), s * 1.7)
        for _ in 0..<6 { add(BattlePuff(kind: .fire, pos: p + SIMD3(r(-1, 1), r(0.2, 1), r(-1, 1)) * s * 0.32, vel: SIMD3(r(-1, 1) * s, r(1, 2.2) * s * 0.8, r(-1, 1) * s), size: s * 0.42, grow: s * 0.9, life: r(0.3, 0.7), color: SIMD4(6, 2.6, 0.7, 1), rot: r(0, 6), seed: r())) }
        for _ in 0..<7 { add(BattlePuff(kind: .smoke, pos: p + SIMD3(r(-1, 1), r(0.3, 1.4), r(-1, 1)) * s * 0.35, vel: SIMD3(r(-1, 1) * s * 0.35 + wind.x * 0.5, r(0.8, 2.4), r(-1, 1) * s * 0.35 + wind.y * 0.5), size: s * 0.55, grow: s * 0.32, life: r(2.5, 6), color: SIMD4(SIMD3(repeating: r(0.05, 0.14)), 0.72), rot: r(0, 6), seed: r())) }
        if g { spray(p, 8) }; spark(p + SIMD3(0, 0.5, 0), 6)
    }
    private func splash(_ p: SIMD3<Float>, _ s: Float) { if s > 1.2 { sound("splash", p, min(0.8, 0.25 * s), 12, rate: 0.75) }; for _ in 0..<7 { add(BattlePuff(kind: .foam, pos: p, vel: SIMD3(r(-1, 1) * s * 0.7, r(2.2, 5.0) * s, r(-1, 1) * s * 0.7), size: s * 0.45, grow: s * 0.7, life: r(0.7, 1.5), color: SIMD4(0.80, 0.86, 0.90, 0.75), rot: r(0, 6), seed: r())) } }
    private func fire(_ p: SIMD3<Float>, _ k: Float, _ dt: Float) {
        if r() < dt * 14 * k { add(BattlePuff(kind: .fire, pos: p + SIMD3(r(-0.8, 0.8), 0.3, r(-0.8, 0.8)) * k, vel: SIMD3(wind.x * 0.3, r(1.2, 2.6), wind.y * 0.3), size: 0.7 * k, grow: 0.3, life: r(0.4, 0.8), color: SIMD4(5, 2.0, 0.5, 1), rot: r(0, 6), seed: r())) }
        if r() < dt * 7 * k { add(BattlePuff(kind: .smoke, pos: p + SIMD3(0, 1.4 * k, 0), vel: SIMD3(wind.x * 0.8 + r(-0.3, 0.3), r(1.6, 2.8), wind.y * 0.8 + r(-0.3, 0.3)), size: 0.9 * k, grow: 0.9, life: r(5, 9), color: SIMD4(0.045, 0.043, 0.042, 0.62), rot: r(0, 6), seed: r())) } }
    /// What could be heard since someone last listened.
    var noises: [BattleNoise] = []
    private func sound(_ s: String, _ p: SIMD3<Float>, _ g: Float, _ near: Float, rate: Float = 1) { if noises.count < 500 { noises.append(BattleNoise(sound: s, at: p, gain: g, near: near, rate: rate)) } }
    /// Fires that burn all the time: camps behind the lines.
    var campfires: [SIMD2<Float>] = []

    private func settle(_ dt: Float) {
        for i in corpses.indices { corpses[i].age += dt; corpses[i].y = max(0, corpses[i].y - dt * 3) }; corpses.removeAll { $0.age > 66 }
        for i in wrecks.indices where !wrecks[i].left { wrecks[i].age += dt; if wrecks[i].burn > 0, wrecks[i].age < 38 { fire(wrecks[i].pos + SIMD3(0, 1.0, 0), wrecks[i].burn * (wrecks[i].age < 25 ? 1 : 0.5), dt) } }; wrecks.removeAll { $0.age > 60 }
        for c in campfires { fire(at(c, 0.1), 0.42, dt) }
        let drag = expf(-dt * 1.3), w3 = SIMD3(wind.x, 0, wind.y)
        for i in puffs.indices { puffs[i].age += dt; switch puffs[i].kind { case .ring, .scorch: continue; case .streak: puffs[i].pos += puffs[i].vel * dt; case .spark: puffs[i].vel.y -= 9.8 * dt; puffs[i].pos += puffs[i].vel * dt; case .foam: puffs[i].vel.y -= 9.8 * dt; puffs[i].pos += puffs[i].vel * dt; puffs[i].size += puffs[i].grow * dt
        default: let v = puffs[i].vel; puffs[i].vel = v * drag + (puffs[i].kind == .smoke ? w3 * (1 - drag) : .zero); if puffs[i].kind == .dust, v.y > 1.5 { puffs[i].vel.y -= 7 * dt }; puffs[i].pos += puffs[i].vel * dt; puffs[i].size += puffs[i].grow * dt; puffs[i].grow *= expf(-dt * 0.45) } }
        puffs.removeAll { $0.age >= $0.life }; tally()
    }
    private func tally() {
        for side in 0..<2 { count[side].standing = 0; count[side].fled = gone[side]; count[side].captured = 0; count[side].freed = 0; count[side].men = 0; count[side].riders = 0; count[side].guns = 0; count[side].tanks = 0; count[side].ships = ships.filter { $0.side == side && $0.sinking < 0 }.count; count[side].planes = planes.filter { $0.side == side && !$0.falling }.count }
        for f in fighters where f.alive { let n = heads(f); if f.heart == .runs { count[f.side].fled += n; continue }; if f.heart == .yields { count[f.side].captured += n; continue }; count[f.side].standing += n; if f.heart == .freed { count[f.side].freed += n; continue }; switch armies[f.side][f.troop].body { case .foot: count[f.side].men += 1; case .rider: count[f.side].riders += 1; case .chariot: count[f.side].riders += 2; case .gun: count[f.side].guns += 1; case .vehicle: armies[f.side][f.troop].role == .armour ? (count[f.side].tanks += 1) : (count[f.side].guns += 1) } }
    }

    // MARK: At sea

    private func fleet(_ side: Int) -> Int { guard shore != nil, setup.sides[side].naval > 0 else { return 0 }; return min(setup.sides[side].ships, setup.sides[side].naval >= 4 ? 3 : 4) }
    /// Each fleet sails its own long oval; the two pass broadside to broadside.
    private func course(_ side: Int, _ phase: Float) -> (SIMD2<Float>, Float) {
        let half: Float = 105, rad: Float = 24, z0 = -(shore ?? 116) - (side == 0 ? 62 : 158), L = 4 * half + 2 * .pi * rad; var s = phase.truncatingRemainder(dividingBy: L); if s < 0 { s += L }
        let x0 = -forward(side) * 22, d: Float = side == 0 ? 1 : -1
        func out(_ x: Float, _ z: Float, _ y: Float) -> (SIMD2<Float>, Float) { (SIMD2(x0 + x * d, z0 + z * d), d > 0 ? y : y + .pi) }
        if s < 2 * half { return out(-half + s, rad, .pi / 2) }; s -= 2 * half
        if s < .pi * rad { let a = s / rad; return out(half + sinf(a) * rad, cosf(a) * rad, .pi / 2 + a) }; s -= .pi * rad
        if s < 2 * half { return out(half - s, -rad, -.pi / 2) }; s -= 2 * half
        let a = s / rad; return out(-half - sinf(a) * rad, -cosf(a) * rad, -.pi / 2 + a)
    }
    private func launch(_ side: Int, _ i: Float) {
        let lv = setup.sides[side].naval, m: [BattleMesh] = [.galley, .galley, .cog, .shipOfLine, .ironclad, .battleship, .destroyer, .missileShip, .fusionShip]; let hp: Float = [1, 570, 750, 2000, 2900, 5000, 3300, 3500, 5200][min(lv, 8)]
        ships.append(BattleShip(side: side, mesh: m[min(lv, 8)], level: lv, phase: 30 + i * (lv >= 4 ? 185 : 88) + r(0, 10), hp: hp, full: hp, reload: r(1, 6)))
    }
    private func sail(_ dt: Float) {
        guard let sh = shore else { return }
        for k in ships.indices {
            var s = ships[k]; let v: Float = s.level <= 2 ? 4.6 : s.level == 3 ? 4.2 : 6.5
            if s.sinking >= 0 { s.sinking += dt; if r() < dt * 6 { fire(SIMD3(s.pos.x + r(-8, 8), max(0.5, 4 - s.sinking * 0.3), s.pos.y + r(-3, 3)), 1.6, 0.2) }; if r() < dt * 3 { splash(SIMD3(s.pos.x + r(-12, 12), 0, s.pos.y + r(-4, 4)), 1.0) }; ships[k] = s; continue }
            s.phase += v * dt; (s.pos, s.yaw) = course(s.side, s.phase); s.reload -= dt; let long: Float = [0, 15, 12, 23, 29, 47, 41, 47, 45][min(s.level, 8)]
            if r() < dt * 5 { let h = dirOf(s.yaw), n = SIMD2(h.y, -h.x) * (r() < 0.5 ? 1 : -1); let p = s.pos + h * long * r(0.5, 0.92) + n * 2.5; add(BattlePuff(kind: .foam, pos: SIMD3(p.x, 0.1, p.y), vel: SIMD3(n.x * 0.8, 0.7, n.y * 0.8), size: 0.8, grow: 1.0, life: 1.6, color: SIMD4(0.75, 0.8, 0.83, 0.45), rot: r(0, 6), seed: r())); let q = s.pos - h * long * 0.95; add(BattlePuff(kind: .foam, pos: SIMD3(q.x + r(-2, 2), 0.05, q.y + r(-2, 2)), vel: SIMD3(0, 0.45, 0), size: 1.1, grow: 1.0, life: 2.2, color: SIMD4(0.72, 0.78, 0.80, 0.38), rot: r(0, 6), seed: r())) }
            if s.level >= 4, s.level <= 6, r() < dt * 5 { let h = dirOf(s.yaw), f = SIMD2(s.pos.x, s.pos.y) + h * (s.level == 4 ? 0 : -2); add(BattlePuff(kind: .smoke, pos: SIMD3(f.x, s.level == 4 ? 14 : 15, f.y), vel: SIMD3(wind.x, 1.4, wind.y), size: 1.4, grow: 1.0, life: 7, color: SIMD4(0.06, 0.058, 0.056, 0.5), rot: r(0, 6), seed: r())) }
            if s.hp < s.full * 0.45 { fire(SIMD3(s.pos.x, 5, s.pos.y), 1.4, dt) }
            // Broadsides, turret salvoes or missiles; with no fleet to fight, the guns turn on the shore.
            if s.reload <= 0, outcome == nil {
                let foes = ships.indices.filter { ships[$0].side != s.side && ships[$0].sinking < 0 }; s.target = foes.min { simd_distance(ships[$0].pos, s.pos) < simd_distance(ships[$1].pos, s.pos) } ?? -1
                s.salvo = [0, 9, 9, 13, 2, 6, 3, 2, 4][min(s.level, 8)]; s.reload = [9, 5, 6, 9, 8, 7.5, 5, 7, 4.5][min(s.level, 8)] * r(0.9, 1.15); s.salvoT = 0 }
            if s.salvo > 0 { s.salvoT -= dt; if s.salvoT <= 0 { s.salvo -= 1; s.salvoT = [0.1, 0.09, 0.09, 0.13, 0.9, 0.3, 0.45, 0.8, 0.35][min(s.level, 8)]; ships[k] = s; gunfire(k); s = ships[k] } }
            ships[k] = s
        }
        ships.removeAll { $0.sinking > 17 }
        _ = sh
    }
    private func gunfire(_ k: Int) {
        let s = ships[k], h = dirOf(s.yaw), left = SIMD2(h.y, -h.x); var end: SIMD2<Float>, height: Float = 2, shore = false
        if s.target >= 0, s.target < ships.count, ships[s.target].side != s.side { let e = ships[s.target]; end = e.pos + dirOf(e.yaw) * r(-22, 22) * (s.level < 3 ? 0.5 : 1) } else if s.level >= 3, let j = squads.indices.filter({ squads[$0].side != s.side && squads[$0].alive > 0 }).randomElement(using: &rng) { end = squads[j].pos; height = ground(end); shore = true } else { return }
        let d0 = simd_distance(end, s.pos), over: Float = [0, 150, 150, 170, 330, 420, 420, 500, 500][min(s.level, 8)]; if d0 > over { return }
        let sg: Float = simd_dot(end - s.pos, left) > 0 ? 1 : -1, along: Float, up: Float, wide: Float
        switch s.level { case 1, 2: along = r(-7, 7); up = 3; wide = 2; case 3: along = -14 + Float(s.salvo) * 2.25; up = [1.4, 3.0, 4.6][s.salvo % 3]; wide = 6.4; case 4: along = s.salvo % 2 == 0 ? 15 : -14; up = 4.6; wide = 6; case 5: along = [29, 20.5, -22, -31][s.salvo % 4]; up = 8; wide = 9; case 6: along = [27, 20.5, -29][s.salvo % 3]; up = 6; wide = 6; case 7: along = 24; up = 6; wide = 0; default: along = s.salvo % 2 == 0 ? 24 : -27; up = 8; wide = 6 }
        let p = s.pos + h * along + left * sg * wide, from = SIMD3(p.x, up, p.y), miss = SIMD2(r(-1, 1), r(-1, 1)) * (shore ? 9 : 3 + d0 * 0.055), v: Float = [0, 40, 40, 95, 110, 150, 150, 80, 260][min(s.level, 8)], T = max(0.2, d0 / v + (s.level >= 5 && s.level < 8 ? 0.8 : s.level < 3 ? 0.3 : 0.1)); end += miss; var vel = (SIMD3(end.x, height, end.y) - from) / T; vel.y += 4.9 * T
        let dmg: Float = [0, 5, 7, 24, 85, 130, 90, 260, 150][min(s.level, 8)] * powf(max(strength[s.side], 0.05), 0.22), dir = simd_normalize(end - s.pos)
        if s.level == 8 { let e3 = SIMD3(end.x, height + 1.5, end.y); puffs.append(BattlePuff(kind: .streak, pos: (from + e3) * 0.5, size: 0.35, life: 0.25, color: SIMD4(0.8, 2.6, 5, 1), axis: e3 - from)) }
        shots.append(BattleShot(kind: shore ? .shell : s.level < 3 ? .arrow : s.level == 7 ? .rocket : .ball, mesh: s.level < 3 ? .arrow : s.level == 7 ? .missile : s.level == 3 ? .ball : .shell, side: s.side, pos: from, vel: vel, gravity: 9.8, life: T, damage: shore ? 260 : dmg, splash: shore ? 5 : s.level >= 4 ? 4 : 1.5, accuracy: 1, trail: s.level == 7, sea: !shore))
        sound(s.level < 3 ? "bow" : s.level == 7 ? "rocket" : s.level == 8 ? "laser" : s.level >= 5 ? "howitzer" : "cannon", from, s.level < 3 ? 0.4 : 0.95, s.level < 3 ? 6 : 65, rate: s.level == 3 ? 1.05 : 0.95)
        if s.level >= 3, s.level != 8 { flash(from, s.level == 3 ? 1.6 : 3.4); smokeOut(from, dir, s.level == 3 ? 1.25 : 2.0) }
    }

    // MARK: In the air

    private func wing(_ side: Int) -> Int { setup.sides[side].air > 0 ? min(setup.sides[side].planes, 5) : 0 }
    private func sortie(_ side: Int, _ i: Int) {
        let lv = min(setup.sides[side].air, 5), bomber = i % 3 == 2; let m: BattleMesh = [.biplane, .biplane, bomber ? .bomber : .monoplane, .jetFighter, bomber ? .drone : .stealthJet, .spaceplane][lv]
        planes.append(BattlePlane(side: side, mesh: m, level: lv, bomber: bomber, pos: SIMD3(-forward(side) * (330 + Float(i) * 45), r(55, 85), r(-90, 90)), dir: SIMD3(forward(side), 0, 0), speed: ([0, 33, 48, 78, 84, 96][lv] as Float) * (bomber ? (m == .drone ? 0.42 : 0.8) : 1), hp: ([0, 110, 165, 200, 235, 340][lv] as Float) * (bomber && lv == 2 ? 2 : 1), seed: r()))
    }
    private func strike(_ k: Int, _ d: Float) {
        guard k >= 0, k < planes.count, !planes[k].falling else { return }; planes[k].hp -= d
        if planes[k].hp <= 0 { planes[k].falling = true; planes[k].age = 0; burst(planes[k].pos, 3); count[planes[k].side].planesLost += 1; count[planes[k].side].fallen += 1 } }
    private func fly(_ dt: Float) {
        for k in planes.indices {
            var p = planes[k]; p.age += dt; p.reload -= dt; p.think -= dt; p.gun -= dt
            if p.falling {
                p.dir = simd_normalize(p.dir + SIMD3(sinf(p.age * 2 + p.seed * 6) * 0.3, -0.55, cosf(p.age * 2 + p.seed * 6) * 0.3) * dt); p.bank += dt * 2.6; p.pos += p.dir * p.speed * dt * 0.9
                if r() < dt * 40 { add(BattlePuff(kind: .smoke, pos: p.pos, vel: SIMD3(wind.x, 0.5, wind.y), size: 1.1, grow: 1.6, life: 5, color: SIMD4(0.04, 0.038, 0.037, 0.75), rot: r(0, 6), seed: r())); add(BattlePuff(kind: .fire, pos: p.pos, size: 1.3, life: 0.25, color: SIMD4(5, 2, 0.5, 1), rot: r(0, 6), seed: r())) }
                planes[k] = p; continue
            }
            // Bombers fly straight runs over the enemy; fighters chase aircraft, or strafe when the sky is clear.
            var goal: SIMD3<Float>, w: Float = [0, 0.75, 0.80, 0.85, 0.95, 1.0][p.level]; let fwd = forward(p.side)
            if outcome != nil { goal = SIMD3(-fwd * 2000, 220, p.pos.z) }
            else if p.bomber {
                w *= 0.7; let home = p.ground == 1; if !home, p.pos.x * fwd > 240 { p.ground = 1 } else if home, p.pos.x * fwd < -300 { p.ground = 0; p.seed = r() }
                goal = SIMD3(p.ground == 1 ? -fwd * 420 : fwd * 420, p.mesh == .drone ? 62 : 72, (p.seed - 0.5) * 150 + (p.ground == 1 ? 110 : 0))
                if p.ground != 1, p.reload <= 0 { let T = sqrtf(2 * p.pos.y / 9.8), hit = SIMD2(p.pos.x, p.pos.z) + SIMD2(p.dir.x, p.dir.z) * p.speed * T; var n = 0; around(hit, 9) { j in if fighters[j].side != p.side, fighters[j].heart != .yields { n += 1 } }
                    if n > 0 { p.reload = p.level >= 4 ? 1.3 : 0.32; let smart = p.level >= 4; shots.append(BattleShot(kind: .shell, mesh: smart ? .missile : .bomb, side: p.side, pos: p.pos - SIMD3(0, 1, 0), vel: p.dir * p.speed + SIMD3(r(-1, 1), 0, r(-1, 1)) * (smart ? 0.3 : 1.6), gravity: 9.8, life: 20, damage: p.level == 1 ? 150 : 330, splash: p.level == 1 ? 3 : 5.5, accuracy: 1)) } }
            } else {
                if p.think <= 0 { p.think = r(0.7, 1.5); var best: Float = 1e9; p.target = -1; for (j, e) in planes.enumerated() where e.side != p.side && !e.falling { let d = simd_distance(e.pos, p.pos) * (0.7 + 0.6 * r()); if d < best { best = d; p.target = j } }; if p.target < 0 { p.ground = squads.indices.filter { squads[$0].side != p.side && squads[$0].alive > 0 }.randomElement(using: &rng) ?? -1; if p.pos.y < 26 || simd_dot(p.dir, SIMD3(fwd, 0, 0)) < -0.2 { p.think = 3.5; p.ground = -2 } } }
                if p.target >= 0, p.target < planes.count, planes[p.target].side != p.side {
                    let e = planes[p.target], d = e.pos + e.dir * e.speed * 0.25 - p.pos, far = simd_length(d), dead = simd_dot(d / max(far, 0.1), p.dir); goal = e.pos + e.dir * 8 + SIMD3(sinf(time * 0.6 + p.seed * 20) * 14, sinf(time * 0.5 + p.seed * 30) * 9, cosf(time * 0.7 + p.seed * 40) * 14); if far < 22 { goal = p.pos + p.dir * 80 + SIMD3(r(-40, 40), 30, r(-40, 40)) }
                    if dead > 0.965, far < 150 {
                        if p.level >= 3, far > 45, p.reload <= 0 { p.reload = 6; shots.append(BattleShot(kind: .sam, mesh: .missile, side: p.side, pos: p.pos - SIMD3(0, 1, 0), vel: p.dir * 90, gravity: 0, life: 4, damage: 60, splash: 0, accuracy: 1, plane: p.target, trail: true)) }
                        else if p.gun <= 0 { p.gun = 0.09; tracer(p, far); if r() < 0.17 * powf(max(strength[p.side], 0.05), 0.2) { planes[k] = p; strike(p.target, 11); spark(e.pos, 2) } }
                    }
                } else if p.ground >= 0, p.ground < squads.count, squads[p.ground].alive > 0 {
                    let g = squads[p.ground].pos, far = simd_distance(g, SIMD2(p.pos.x, p.pos.z)); goal = SIMD3(g.x, ground(g) + (far > 130 ? 60 : 10), g.y); let d = goal - p.pos
                    if far < 130, simd_dot(simd_normalize(d), p.dir) > 0.93, p.gun <= 0 { p.gun = 0.10; tracer(p, 90); let q = g + SIMD2(r(-7, 7), r(-7, 7)); dust(q, 0.7); splashDamage(q, 1.0, 70, side: p.side) }; if far < 45 { p.ground = -2; p.think = 3.5 }
                } else { goal = p.pos + SIMD3(p.dir.x * 60 + (abs(p.pos.x) > 260 ? -p.pos.x : 0), 0, p.dir.z * 60 + (abs(p.pos.z) > 170 ? -p.pos.z : 0) + sinf(p.seed * 6 + time * 0.3) * 40); goal.y = 78 }
            }
            let low = ground(SIMD2(p.pos.x, p.pos.z)) + (p.ground >= 0 && p.target < 0 ? 13 : 32); goal.y = min(max(goal.y, low), outcome != nil ? 300 : 112)
            if abs(p.pos.x) > 360 || abs(p.pos.z) > 290, outcome == nil { goal = SIMD3(0, 70, 0) }
            let want = simd_normalize(goal - p.pos), axis = simd_cross(p.dir, want), ang = atan2f(simd_length(axis), simd_dot(p.dir, want)); var side: Float = 0
            if ang > 0.001 { let a = min(ang, w * dt), q = simd_quatf(angle: a, axis: simd_length(axis) > 1e-4 ? simd_normalize(axis) : SIMD3(0, 1, 0)); p.dir = simd_normalize(q.act(p.dir)); side = axis.y * min(1, ang * 3) }
            p.dir.y = min(max(p.dir.y, -0.5), 0.5); p.dir = simd_normalize(p.dir); p.bank += (min(max(-side * 1.5, -1.25), 1.25) - p.bank) * min(1, dt * 2.6); p.pos += p.dir * p.speed * dt; p.pos.y = max(p.pos.y, ground(SIMD2(p.pos.x, p.pos.z)) + 7)
            if p.hp < 40, r() < dt * 14 { add(BattlePuff(kind: .smoke, pos: p.pos, vel: SIMD3(wind.x, 0.2, wind.y), size: 0.6, grow: 1, life: 2.5, color: SIMD4(0.25, 0.25, 0.25, 0.4), rot: r(0, 6), seed: r())) }
            planes[k] = p
        }
        for p in planes where p.falling && p.pos.y <= max(0, ground(SIMD2(p.pos.x, p.pos.z))) + 1 { let g = SIMD2(p.pos.x, p.pos.z); if shore.map({ -g.y > $0 }) ?? false { splash(SIMD3(g.x, 0, g.y), 6) } else { blast(at(g, 0), 6); scorch(g, 3.5) } }
        let gone = planes.indices.filter { let p = planes[$0]; return (p.falling && p.pos.y <= max(0, ground(SIMD2(p.pos.x, p.pos.z))) + 1) || (outcome != nil && abs(p.pos.x) > 700) }
        if !gone.isEmpty { let map = Dictionary(uniqueKeysWithValues: planes.indices.filter { !gone.contains($0) }.enumerated().map { ($1, $0) }); for i in shots.indices where shots[i].plane >= 0 { shots[i].plane = map[shots[i].plane] ?? -1 }; for i in planes.indices { planes[i].target = map[planes[i].target] ?? -1 }; planes = planes.indices.filter { map[$0] != nil }.map { planes[$0] } }
    }
    private func tracer(_ p: BattlePlane, _ far: Float) { if Float.random(in: 0...1) < 0.16 { sound(p.level >= 5 ? "laser" : "mg", p.pos, 0.6, 35, rate: 1.1) }; for sg in [Float(-1), 1] { let l = simd_normalize(simd_cross(SIMD3(0, 1, 0), p.dir)), from = p.pos + l * sg * (p.level <= 1 ? 0.3 : 1.8) + p.dir * 3; add(BattlePuff(kind: .streak, pos: from + p.dir * r(6, 20), vel: p.dir * 320, size: 0.06, life: min(0.3, far / 320), color: p.level >= 5 ? SIMD4(0.6, 2.4, 5, 1) : SIMD4(3.4, 2.0, 0.7, 1), axis: p.dir * 9)); if r() < 0.4 { flash(from, 0.6) } } }

    // MARK: For the camera

    /// The living figure closest to a view ray, in metres.
    func pick(origin o: SIMD3<Float>, dir d: SIMD3<Float>) -> (Int, SIMD3<Float>)? {
        var best: (Int, SIMD3<Float>)?, score: Float = 1
        for i in fighters.indices where fighters[i].alive { let q = at(fighters[i].pos, 1), t = simd_dot(q - o, d); if t <= 0 { continue }; let off = simd_distance(q, o + d * t) / (0.7 + t * 0.03); if off < score { score = off; best = (i, q) } }
        return best
    }
}
