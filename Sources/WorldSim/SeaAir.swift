import Foundation

// MARK: - Navy and Air Force

/// The two branches a nation founds once it has the technology for them: a Navy
/// (needs a coast as well) and an Air Force. Both are built up ship by ship and
/// aircraft by aircraft, defend the realm, and lose hulls and airframes in war.
enum SeaAir {
    struct Class {
        /// Name of the branch's crews, its vessels, and what they carry.
        let crews: String, craft: String, weapons: [String]
        /// People needed per ship or aircraft, crew and ground staff together.
        let people: Double
        /// Fighting value of one ship or aircraft.
        let quality: Double
    }

    /// Ships by naval level; level 0 is no navy.
    static let naval: [Class] = [
        Class(crews: "", craft: "", weapons: [], people: 1, quality: 0),
        Class(crews: "Galley Crews", craft: "War galleys", weapons: ["Rams", "Archers", "Boarding spears"], people: 90, quality: 1),
        Class(crews: "Cog Crews", craft: "Fighting cogs", weapons: ["Crossbows", "Boarding axes", "Early bombards"], people: 90, quality: 2),
        Class(crews: "Ship Crews", craft: "Ships of the line", weapons: ["Broadside cannons", "Carronades", "Boarding pikes"], people: 350, quality: 9),
        Class(crews: "Ironclad Crews", craft: "Ironclads", weapons: ["Rifled naval guns", "Ironclad armour"], people: 300, quality: 26),
        Class(crews: "Naval Crews", craft: "Battleships & cruisers", weapons: ["Turret guns", "Torpedoes", "Depth charges"], people: 600, quality: 90),
        Class(crews: "Naval Crews", craft: "Destroyers & carriers", weapons: ["Naval missiles", "Submarines", "Carrier aircraft"], people: 400, quality: 170),
        Class(crews: "Naval Crews", craft: "Guided-missile fleet", weapons: ["Cruise missiles", "Aircraft carriers", "Submarines"], people: 300, quality: 330),
        Class(crews: "Fleet Crews", craft: "Fusion fleet", weapons: ["Directed-energy guns", "Rail cannons", "Drone carriers"], people: 200, quality: 650)
    ]
    /// Aircraft by air level; level 0 is no air force.
    static let air: [Class] = [
        Class(crews: "", craft: "", weapons: [], people: 1, quality: 0),
        Class(crews: "Air Corps", craft: "Biplanes", weapons: ["Machine guns", "Hand-dropped bombs"], people: 15, quality: 1),
        Class(crews: "Air Force", craft: "Monoplane fighters & bombers", weapons: ["Cannons", "Heavy bombs"], people: 25, quality: 4),
        Class(crews: "Jet Wings", craft: "Jet fighters", weapons: ["Air-to-air missiles", "Bombs"], people: 40, quality: 14),
        Class(crews: "Fighter & Drone Wings", craft: "Stealth fighters & drones", weapons: ["Precision bombs", "UAVs", "Guided missiles"], people: 45, quality: 34),
        Class(crews: "Orbital Interceptors", craft: "Spaceplanes", weapons: ["Beam weapons", "Combat drones"], people: 45, quality: 80)
    ]

    /// Share of the standing army that serves at sea and in the air.
    static func navalShare(_ level: Int) -> Double { level <= 0 ? 0 : level <= 2 ? 0.10 : 0.16 }
    static func airShare(_ level: Int) -> Double { level <= 0 ? 0 : level == 1 ? 0.08 : 0.14 }
}

/// How the fight at sea and in the air stands in one war, from -1 (the defender
/// rules it) to 1 (the attacker does), and what it adds to each side's strength.
struct WarSeaAirInfo {
    var coastal = false
    var sea = 0.0, air = 0.0
    var attackerBonus = 0.0, defenderBonus = 0.0
}

extension CivilizationSimulation {
    /// Naval technology a nation has reached (0 = none), coast or not.
    static func navalLevel(forResearched r: [Bool]) -> Int {
        let steps: [(String, Int)] = [("Orbital Defense", 8), ("Precision Strikes", 7), ("Mechanized Divisions", 6), ("Alloy Steels", 5),
                                      ("Bessemer Converters", 4), ("Ship of the Line", 3), ("Compass Routing", 2), ("Maritime Trade", 1)]
        return steps.first { hasBaseTech($0.0, researched: r) }?.1 ?? 0
    }
    /// Aviation technology a nation has reached (0 = none). Flight needs both a
    /// light engine and light strong metal; the monoplane needs both perfected.
    static func airLevel(forResearched r: [Bool]) -> Int {
        if hasBaseTech("Orbital Defense", researched: r) { return 5 }
        if hasBaseTech("Precision Strikes", researched: r) { return 4 }
        if hasBaseTech("Jet Aviation", researched: r) { return 3 }
        let engine = baseTechTier("Automobiles", researched: r), metal = baseTechTier("Alloy Steels", researched: r)
        return min(engine, metal) >= 3 ? 2 : min(engine, metal) >= 1 ? 1 : 0
    }

    /// Naval level a nation can actually use: none without a coast.
    static func navyLevel(of n: Nation) -> Int { n.hasCoast == true ? navalLevel(forResearched: n.researched) : 0 }
    static func airForceLevel(of n: Nation) -> Int { airLevel(forResearched: n.researched) }

    /// Ships and aircraft a nation's standing army can man.
    static func navyTarget(of n: Nation) -> Double {
        let l = navyLevel(of: n); guard l > 0 else { return 0 }
        return max(1, ((n.standingArmy ?? standingArmy(for: n)) * SeaAir.navalShare(l) / SeaAir.naval[l].people).rounded())
    }
    static func airTarget(of n: Nation) -> Double {
        let l = airForceLevel(of: n); guard l > 0 else { return 0 }
        return max(1, ((n.standingArmy ?? standingArmy(for: n)) * SeaAir.airShare(l) / SeaAir.air[l].people).rounded())
    }
    /// How complete a branch is, 0…1.
    static func navyReadiness(of n: Nation) -> Double { let t = navyTarget(of: n); return t > 0 ? clampd((n.navyShips ?? 0) / t, 0, 1) : 0 }
    static func airReadiness(of n: Nation) -> Double { let t = airTarget(of: n); return t > 0 ? clampd((n.warplanes ?? 0) / t, 0, 1) : 0 }
    /// Fighting value of a whole fleet or air force.
    static func seaStrength(of n: Nation) -> Double { (n.navyShips ?? 0) * SeaAir.naval[navyLevel(of: n)].quality }
    static func airStrength(of n: Nation) -> Double { (n.warplanes ?? 0) * SeaAir.air[airForceLevel(of: n)].quality }

    /// Overall military strength gained from having the two branches.
    static func seaAirPowerFactor(_ n: Nation) -> Double {
        1.0 + 0.10 * navyReadiness(of: n) + 0.15 * airReadiness(of: n)
    }

    /// Who rules the sea and the sky in a war. Command of the sky always counts,
    /// command of the sea only where the front is near a coast; a defender fights
    /// over home waters and home airfields and gets more out of both.
    static func seaAirInfo(attacker a: Nation, defender d: Nation, coastal: Bool) -> WarSeaAirInfo {
        func lead(_ x: Double, _ y: Double) -> Double { x + y > 0 ? (x - y) / (x + y) : 0 }
        var i = WarSeaAirInfo(); i.coastal = coastal
        i.air = lead(airStrength(of: a), airStrength(of: d))
        i.sea = coastal ? lead(seaStrength(of: a), seaStrength(of: d)) : 0
        i.attackerBonus = 0.25 * max(0, i.air) * airReadiness(of: a) + 0.18 * max(0, i.sea) * navyReadiness(of: a)
        i.defenderBonus = 0.35 * max(0, -i.air) * airReadiness(of: d) + 0.28 * max(0, -i.sea) * navyReadiness(of: d)
        return i
    }

    /// One line about each branch for the nation sheet: what it sails or flies, or what it still lacks.
    static func branchStatus(_ n: Nation) -> (navy: String, air: String) {
        func built(_ ready: Double, _ since: Double?) -> String { (since.map { " · founded \(civilYearLabel(elapsedDays: $0))" } ?? "") + (ready >= 0.995 ? " · full strength" : " · \(Int(ready * 100))% of full strength, still building") }
        let nl = navyLevel(of: n), al = airForceLevel(of: n)
        let navy = nl > 0 ? SeaAir.naval[nl].craft + built(navyReadiness(of: n), n.navyFoundedDay) : n.hasCoast == true ? "None yet — a Navy is founded with Maritime Trade" : n.hasCoast == false && navalLevel(forResearched: n.researched) > 0 ? "None — the realm has no coast" : "None yet — needs a coast and Maritime Trade"
        let air = al > 0 ? SeaAir.air[al].craft + built(airReadiness(of: n), n.airForceFoundedDay) : "None yet — an Air Force is founded with Automobiles (engines) and Alloy Steels (airframes)"
        return (navy, air)
    }
    /// The two branches in a few words for an AI ruler; nil when there are none.
    static func branchFacts(_ n: Nation) -> String? {
        var a: [String] = []; let nl = navyLevel(of: n), al = airForceLevel(of: n)
        if nl > 0 { a.append("navy \(Int((n.navyShips ?? 0).rounded())) ships (\(SeaAir.naval[nl].craft.lowercased()))") }
        if al > 0 { a.append("air force \(Int((n.warplanes ?? 0).rounded())) aircraft (\(SeaAir.air[al].craft.lowercased()))") }
        return a.isEmpty ? nil : a.joined(separator: ", ")
    }
}
