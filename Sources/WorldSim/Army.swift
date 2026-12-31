import Foundation

// MARK: - The army a nation raises, equips and pays for

/// One body of soldiers of a fixed type, as the nation has bought and equipped it.
struct ArmyUnit: Codable, Equatable, Identifiable {
    var name: String
    var role: String
    var movement: String
    /// Era of its weapons and armour (technology level for crews at sea and in the air).
    var grade: Int
    var soldiers: Double
    var id: String { "\(name)-\(grade)" }
}

/// What the army cost over the last step, in gold per day, and how it changed.
struct ArmyLedger: Codable, Equatable {
    /// Pay, food and the care of weapons, horses and machines.
    var upkeep: Double = 0
    /// Weapons and armour for new soldiers, new weapons for old units, and ships and aircraft.
    var recruits: Double = 0
    var refits: Double = 0
    var craft: Double = 0
    /// Soldiers taken on and gone (retired, discharged or unpaid) a year, at the present pace.
    var hiredPerYear: Double = 0
    var leftPerYear: Double = 0
    /// Share of what the army was owed that the treasury really paid.
    var paid: Double = 1
    /// Soldiers the military budget can keep.
    var target: Double = 0
    /// Share of the soldiers who carry the weapons and armour of their own time.
    var modern: Double = 1
    var purchases: Double { recruits + refits + craft }
}

/// A unit type of an era with its price and upkeep for one nation.
struct ArmyRosterEntry {
    var name: String, role: String, movement: String, weapons: [String], armed: Double, share: Double, grade: Int
    /// Gold a day for one soldier in peace, and gold to equip a new one.
    var upkeep: Double, kit: Double
    /// What the kit is made of and what each part costs.
    var items: [(name: String, cost: Double)]
}

/// A price in gold, e.g. "0.4", "12", "3.2k".
func goldText(_ x: Double) -> String { x >= 1000 ? formatCompactNumber(x) : x >= 10 ? "\(Int(x.rounded()))" : x >= 1 ? String(format: "%.1f", x) : String(format: "%.2f", x) }

extension CivilizationSimulation {
    /// Part of the military budget set aside for buying rather than keeping.
    static let armyPurchaseShare = 0.10
    /// Veterans retire after about twenty-five years, and are replaced by newly equipped recruits.
    static let armyRetirement = 0.04 / 365.2425

    private static func upkeepWeight(_ role: String) -> Double {
        switch role {
        case "Light infantry", "Support": return 0.70
        case "Missile": return 0.80
        case "Gunpowder infantry": return 0.92
        case "Heavy infantry": return 1.05
        case "Support weapons": return 1.10
        case "Elite infantry": return 1.25
        case "Artillery": return 1.35
        case "Cavalry", "Missile defence": return 1.60
        case "Navy": return 1.30
        case "Air Force": return 1.80
        case "Armour": return 2.00
        default: return 0.85
        }
    }
    /// Price of a full kit, in days of that soldier's upkeep.
    private static func kitDays(_ role: String) -> Double {
        switch role {
        case "Support", "Navy": return 60
        case "Missile", "Light infantry": return 100
        case "Air Force": return 120
        case "Heavy infantry", "Elite infantry": return 190
        case "Support weapons": return 210
        case "Cavalry": return 270
        case "Artillery", "Missile defence": return 330
        case "Armour": return 520
        default: return 130
        }
    }
    /// Helmets, armour and uniforms that come on top of the weapons.
    private static func protection(_ era: Int, _ role: String) -> [(String, Double)] {
        let light = role == "Missile" || role == "Light infantry" || role == "Artillery" || role == "Support"
        switch era {
        case 0: return [("Hide cloak", 0.8)]
        case 1: return light ? [("Linen tunic", 0.7)] : [("Bronze helmet", 1.8), ("Linen armour", 1.6)]
        case 2: return light ? [("Leather cap & jerkin", 0.8)] : [("Iron helmet", 1.7)]
        case 3: return light ? [("Leather cap & jerkin", 0.8)] : [("Iron helmet", 1.6), ("Plate or mail cuirass", 3.0)]
        case 4: return light ? [("Padded jacket", 0.9)] : [("Iron helmet", 1.6), ("Padded coat", 1.0)]
        case 5: return light ? [("Padded jacket & kettle hat", 1.2)] : [("Steel helmet", 1.8)]
        case 6: return light ? [("Buff coat", 1.0)] : [("Breastplate", 2.4)]
        case 7, 8: return [("Uniform coat & cross-belts", 1.0)]
        case 9: return [("Uniform, boots & pack", 1.0)]
        case 10: return [("Steel helmet", 0.7), ("Uniform, boots & pack", 1.0)]
        case 11: return [("Steel helmet & flak vest", 1.4), ("Field uniform", 0.8)]
        case 12: return [("Body armour & helmet", 2.6), ("Night vision & radio", 1.8)]
        default: return [("Powered armour suit", 6.0)]
        }
    }
    private static func partWeight(_ weapon: String) -> Double {
        let w = weapon.lowercased()
        func has(_ s: String...) -> Bool { s.contains { w.contains($0) } }
        if has("satellite", "tank") { return 14 }
        if has("chariot", "siege", "ballista", "mangonel", "trebuchet", "catapult", "cannon", "howitzer", "field gun", "self-propelled", "mass driver", "missile", "apc", "rocket") { return 8 }
        if has("truck", "horse armour", "plate", "mail", "cuirass", "scale", "exosuit") { return 3 }
        if has("sword", "gladi", "spatha", "sabre", "machine gun", "drone", "beam", "rail", "maxim", "gatling") { return 1.8 }
        if has("knives", "knife", "dagger", "arrow", "club", "sling", "grenade", "tools") { return 0.5 }
        return 1.1
    }

    /// The fixed unit types of a nation's era, what one soldier of each costs to
    /// equip and to keep, and the share of the army each makes up.
    static func armyRoster(for n: Nation) -> [ArmyRosterEntry] {
        let era = min(max(n.era, 0), TechTree.eras.count - 1), base = standingArmyDailyCost(for: n)
        // The army follows the era; the navy and air force follow their own technology.
        let sea = navyLevel(of: n), sky = airForceLevel(of: n), seaShare = SeaAir.navalShare(sea), airShare = SeaAir.airShare(sky)
        let landUnits = militaryTemplates(for: era).filter { $0.movement != "Ship" && $0.movement != "Aircraft" }
        let land = max(0.0001, landUnits.reduce(0.0) { $0 + $1.share }), rest = 1 - seaShare - airShare
        var r = landUnits.map { ArmyRosterEntry(name: $0.name, role: $0.role, movement: $0.movement, weapons: $0.weapons, armed: $0.armed, share: $0.share / land * rest, grade: era, upkeep: 0, kit: 0, items: []) }
        if sky > 0 { let c = SeaAir.air[sky]; r.append(ArmyRosterEntry(name: c.crews, role: "Air Force", movement: "Aircraft", weapons: [c.craft] + c.weapons, armed: 0.90, share: airShare, grade: sky, upkeep: 0, kit: 0, items: [])) }
        if sea > 0 { let c = SeaAir.naval[sea]; r.append(ArmyRosterEntry(name: c.crews, role: "Navy", movement: "Ship", weapons: [c.craft] + c.weapons, armed: 0.87, share: seaShare, grade: sea, upkeep: 0, kit: 0, items: [])) }
        // Dearer and cheaper arms average out to the nation's cost per soldier.
        let mean = max(0.0001, r.reduce(0.0) { $0 + $1.share * upkeepWeight($1.role) })
        for i in r.indices {
            let role = r[i].role; r[i].upkeep = base * upkeepWeight(role) / mean; r[i].kit = r[i].upkeep * kitDays(role)
            var parts: [(String, Double)]
            if role == "Navy" || role == "Air Force" { parts = [("Uniform", 1), (role == "Navy" ? "Sidearms & sea kit" : "Flying kit & sidearm", 1.4)] }
            else {
                let worn = r[i].weapons.contains { w in ["mail", "scale", "plate", "cuirass"].contains { w.lowercased().contains($0) } }
                parts = r[i].weapons.map { ($0, partWeight($0)) } + protection(era, role).filter { !(worn && $0.0.contains("cuirass")) }
                if r[i].movement == "Horseback", !r[i].weapons.contains(where: { $0.contains("chariot") || $0 == "Horses" }) { parts.insert(("War horse & tack", 6), at: 0) }
                else if r[i].movement == "Horseback", era <= 2 { parts.insert(("Chariot horses", 5), at: 0) }
            }
            let sum = parts.reduce(0.0) { $0 + $1.1 }; r[i].items = parts.map { (name: $0.0, cost: r[i].kit * $0.1 / sum) }
        }
        return r
    }

    /// Gold for one new ship or aircraft.
    static func shipPrice(of n: Nation) -> Double { standingArmyDailyCost(for: n) * SeaAir.naval[navyLevel(of: n)].people * 200 }
    static func aircraftPrice(of n: Nation) -> Double { standingArmyDailyCost(for: n) * SeaAir.air[airForceLevel(of: n)].people * 250 }

    /// The army of a nation that has none on its books yet: its present strength
    /// in the unit types of its era, already equipped.
    static func foundingArmy(for n: Nation) -> [ArmyUnit] {
        let size = max(2, n.standingArmy ?? standingArmy(for: n))
        return armyRoster(for: n).map { ArmyUnit(name: $0.name, role: $0.role, movement: $0.movement, grade: $0.grade, soldiers: size * $0.share) }
    }

    /// Gold a day the whole army costs to keep.
    static func armyUpkeep(_ units: [ArmyUnit], roster: [ArmyRosterEntry], scale: Double) -> Double {
        units.reduce(0.0) { sum, u in
            let e = roster.first { $0.name == u.name && $0.grade == u.grade } ?? roster.first { $0.role == u.role } ?? roster[0]
            return sum + u.soldiers * e.upkeep
        } * scale
    }

    /// Orders for one step: what a military budget buys once the soldiers already
    /// serving are paid. Nothing is taken on that cannot be equipped.
    struct ArmyOrders { var hire: [Double], refit: [Double], ships = 0.0, planes = 0.0, hireCost = 0.0, refitCost = 0.0, craftCost = 0.0, target = 0.0; var cost: Double { hireCost + refitCost + craftCost } }

    static func armyOrders(for n: Nation, units: [ArmyUnit], roster: [ArmyRosterEntry], budget: Double, scale: Double, atWar: Bool, dtDays dt: Double) -> ArmyOrders {
        let base = standingArmyDailyCost(for: n), upkeep = armyUpkeep(units, roster: roster, scale: scale), total = units.reduce(0.0) { $0 + $1.soldiers }
        var o = ArmyOrders(hire: Array(repeating: 0, count: roster.count), refit: Array(repeating: 0, count: units.count))
        o.target = max(2, min(budget * (1 - armyPurchaseShare) / max(1e-6, base * scale), n.population * (atWar ? 0.16 : 0.12)))
        var gold = max(0, budget - upkeep) * dt; guard gold > 0, dt > 0 else { return o }

        // Ships and aircraft leave the yards one after another, faster in war.
        func build(_ level: Int, _ have: Double?, _ target: Double, _ years: Double, _ price: Double, _ cap: Double) -> Double {
            guard level > 0, price > 0, target > (have ?? 0) else { return 0 }
            return min(target - (have ?? 0), target * dt / (years * 365.2425) * (atWar ? 1.6 : 1), cap / price)
        }
        let nl = navyLevel(of: n), al = airForceLevel(of: n), yard = gold * 0.4
        o.ships = build(nl, n.navyShips, navyTarget(of: n), nl <= 3 ? 12 : 8, shipPrice(of: n), yard); o.craftCost = o.ships * shipPrice(of: n)
        o.planes = build(al, n.warplanes, airTarget(of: n), 6, aircraftPrice(of: n), yard - min(yard, o.craftCost) + gold * 0.1); o.craftCost += o.planes * aircraftPrice(of: n); gold -= o.craftCost

        // New weapons for units that still carry those of an earlier age…
        let old = units.indices.filter { i in !roster.contains { $0.name == units[i].name && $0.grade == units[i].grade } }
        func refitPrice(_ u: ArmyUnit) -> Double { (roster.first { $0.role == u.role } ?? roster.first { $0.movement == u.movement } ?? roster[0]).kit * 0.6 }
        let due = old.reduce(0.0) { $0 + units[$1].soldiers * refitPrice(units[$1]) }
        // …and full kits for recruits, for the types that are shortest of men.
        let missing = roster.map { e in max(0, o.target * e.share - (units.first { $0.name == e.name && $0.grade == e.grade }?.soldiers ?? 0)) }, short = missing.reduce(0, +), room = max(0, o.target - total)
        let wanted = short > 0 ? missing.map { $0 / short * room } : missing, price = zip(wanted, roster).reduce(0.0) { $0 + $1.0 * $1.1.kit }
        var forKits = min(price, due > 0 ? gold * 0.5 : gold); let forRefits = min(due, gold - forKits); forKits = min(price, gold - forRefits)
        if price > 0 { let k = forKits / price; o.hire = wanted.map { $0 * k }; o.hireCost = forKits }
        if due > 0 { let k = forRefits / due; for i in old { o.refit[i] = units[i].soldiers * k }; o.refitCost = forRefits }
        return o
    }

    /// Carries the orders out as far as they were paid for, and lets soldiers go:
    /// veterans retire, a smaller budget discharges, and men who are not paid leave.
    static func runArmy(_ n: inout Nation, units start: [ArmyUnit], roster: [ArmyRosterEntry], orders o: ArmyOrders, upkeep: Double, paid: Double, bought: Double, atWar: Bool, dtDays dt: Double) {
        var units = start; let before = units.reduce(0.0) { $0 + $1.soldiers }, year = 365.2425 / max(dt, 1e-6); var hired = 0.0
        func add(_ e: ArmyRosterEntry, _ x: Double) { guard x > 0 else { return }
            if let i = units.firstIndex(where: { $0.name == e.name && $0.grade == e.grade }) { units[i].soldiers += x } else { units.append(ArmyUnit(name: e.name, role: e.role, movement: e.movement, grade: e.grade, soldiers: x)) } }
        for i in start.indices where o.refit[i] > 0 {
            let x = min(units[i].soldiers, o.refit[i] * bought); units[i].soldiers -= x
            // They stay in their own arm where the new roster has one, and fill the ranks elsewhere.
            let same = roster.filter { $0.role == start[i].role }, to = !same.isEmpty ? same : roster.filter { $0.movement == start[i].movement }, pick = to.isEmpty ? roster : to, w = max(1e-9, pick.reduce(0.0) { $0 + $1.share })
            for e in pick { add(e, x * e.share / w) }
        }
        for (e, x) in zip(roster, o.hire) { add(e, x * bought); hired += x * bought }
        // Over the budget in peace: discharged within the year. Unpaid: gone within months.
        let total = units.reduce(0.0) { $0 + $1.soldiers }, over = atWar || o.target <= 0 ? 0 : max(0, total - o.target * 1.03) / max(total, 1e-6)
        let keep = exp(-dt * (armyRetirement + over / 120 + (paid < 0.985 ? (1 - paid) / 100 : 0)))
        for i in units.indices { units[i].soldiers *= keep }
        units.removeAll { u in u.soldiers < 0.02 && !roster.contains { $0.name == u.name && $0.grade == u.grade } }
        let after = max(0.0001, units.reduce(0.0) { $0 + $1.soldiers }); if after < 2 { for i in units.indices { units[i].soldiers *= 2 / after } }
        if o.ships > 0 { n.navyShips = (n.navyShips ?? 0) + o.ships * bought }; if o.planes > 0 { n.warplanes = (n.warplanes ?? 0) + o.planes * bought }
        n.armyUnits = units; n.standingArmy = max(2, after); n.standingArmyCost = upkeep * paid
        n.armyLedger = ArmyLedger(upkeep: upkeep * paid, recruits: o.hireCost / max(dt, 1e-6) * bought, refits: o.refitCost / max(dt, 1e-6) * bought, craft: o.craftCost / max(dt, 1e-6) * bought,
                                  hiredPerYear: hired * year, leftPerYear: max(0, before + hired - after) * year, paid: paid, target: o.target,
                                  modern: min(1, units.reduce(0.0) { s, u in s + (roster.contains { $0.name == u.name && $0.grade == u.grade } ? u.soldiers : 0) } / max(0.0001, units.reduce(0.0) { $0 + $1.soldiers })))
    }

    /// Soldiers killed in a war leave their units; the ranks are filled again only
    /// as fast as the nation can equip new men.
    static func removeFallen(_ deaths: Double, from n: inout Nation, troops: Double) {
        guard deaths > 0, var units = n.armyUnits, let army = n.standingArmy, army > 2 else { return }
        // Levies and militia fight beside the regulars and share the losses.
        let lost = min(0.5, deaths * min(1, army / max(troops, 1)) / army)
        for i in units.indices { units[i].soldiers *= 1 - lost }; n.armyUnits = units; n.standingArmy = max(2, army * (1 - lost))
    }

    /// What the army a nation really keeps does to its strength: 1 for a full,
    /// modern, paid army of the size usual for its people; less for a neglected one.
    static func armyPowerFactor(_ n: Nation) -> Double {
        guard n.armyUnits != nil, let army = n.standingArmy else { return 1 }
        let size = army / max(2, standingArmy(for: n)) * (0.7 + 0.3 * (n.armyLedger?.modern ?? 1)), pay = 0.75 + 0.25 * clampd(n.armyLedger?.paid ?? 1, 0, 1)
        return clampd(0.55 + 0.45 * size, 0.55, 1.25) * pay
    }
    /// The army's books in a few words for an AI ruler.
    static func armyFacts(_ n: Nation) -> String? {
        guard let l = n.armyLedger, let units = n.armyUnits else { return nil }
        func r(_ x: Double) -> String { x < 10 ? String(format: "%.1f", x) : "\(Int(x.rounded()))" }
        let list = units.filter { $0.soldiers >= 0.5 }.sorted { $0.soldiers > $1.soldiers }.prefix(7).map { "\($0.name) \(Int($0.soldiers.rounded()))" }.joined(separator: ", ")
        return "\(list); upkeep \(r(l.upkeep)) gold/day, new weapons, armour and craft \(r(l.purchases)) gold/day; \(Int((n.armyLedger?.modern ?? 1) * 100))% carry up-to-date weapons; budget supports \(Int(l.target)) soldiers" + (l.paid < 0.985 ? "; only \(Int(l.paid * 100))% of their pay arrived and soldiers are leaving" : "")
    }
}
