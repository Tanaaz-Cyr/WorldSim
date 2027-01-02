import Foundation
import simd

// MARK: - Basic types

struct NationColor: Codable, Equatable, Hashable {
    var r: Float
    var g: Float
    var b: Float

    var simd: SIMD3<Float> { SIMD3<Float>(r, g, b) }
}

let nationPalette: [NationColor] = [
    NationColor(r: 0.98, g: 0.82, b: 0.22), // yellow
    NationColor(r: 0.88, g: 0.24, b: 0.26), // crimson
    NationColor(r: 0.22, g: 0.46, b: 0.92), // royal blue
    NationColor(r: 0.18, g: 0.68, b: 0.38), // emerald
    NationColor(r: 0.62, g: 0.36, b: 0.88), // violet
    NationColor(r: 0.96, g: 0.52, b: 0.18), // orange
    NationColor(r: 0.12, g: 0.66, b: 0.68), // teal
    NationColor(r: 0.94, g: 0.42, b: 0.62), // rose
    NationColor(r: 0.62, g: 0.82, b: 0.22), // lime
    NationColor(r: 0.28, g: 0.28, b: 0.72), // indigo
    NationColor(r: 0.92, g: 0.88, b: 0.74), // ivory
    NationColor(r: 0.58, g: 0.38, b: 0.22), // brown
    NationColor(r: 0.24, g: 0.78, b: 0.92), // cyan
    NationColor(r: 0.86, g: 0.30, b: 0.74), // magenta
    NationColor(r: 0.78, g: 0.36, b: 0.20), // rust
    NationColor(r: 0.46, g: 0.54, b: 0.64), // slate
    // 16 additional distinct nation colours (32 total) so every nation can have
    // its own colour on the map.
    NationColor(r: 0.35, g: 0.72, b: 0.98), // sky blue
    NationColor(r: 0.45, g: 0.90, b: 0.75), // mint
    NationColor(r: 1.00, g: 0.55, b: 0.45), // coral pink
    NationColor(r: 0.95, g: 0.70, b: 0.10), // amber gold
    NationColor(r: 0.58, g: 0.28, b: 0.58), // plum
    NationColor(r: 0.16, g: 0.28, b: 0.58), // navy
    NationColor(r: 0.56, g: 0.62, b: 0.22), // olive
    NationColor(r: 0.82, g: 0.74, b: 0.52), // sand
    NationColor(r: 0.98, g: 0.48, b: 0.38), // salmon
    NationColor(r: 0.20, g: 0.80, b: 0.75), // turquoise
    NationColor(r: 0.72, g: 0.64, b: 0.98), // lavender
    NationColor(r: 0.16, g: 0.50, b: 0.30), // forest green
    NationColor(r: 0.66, g: 0.16, b: 0.34), // wine
    NationColor(r: 0.64, g: 0.86, b: 0.94), // ice blue
    NationColor(r: 0.74, g: 0.50, b: 0.22), // bronze
    NationColor(r: 0.97, g: 0.40, b: 0.62)  // bright rose
]

func nearestPaletteIndex(_ c: NationColor) -> Int {
    var best = 0
    var bestD = Float.greatestFiniteMagnitude
    for (i, p) in nationPalette.enumerated() {
        let dr = p.r - c.r, dg = p.g - c.g, db = p.b - c.b
        let d = dr * dr + dg * dg + db * db
        if d < bestD { bestD = d; best = i }
    }
    return best
}

enum GovernmentType: String, CaseIterable, Codable, Identifiable {
    case tribalCouncil
    case chiefdom
    case monarchy
    case theocracy
    case merchantRepublic
    case oligarchy
    case feudalRealm
    case bureaucracy
    case republic
    case technocracy

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .tribalCouncil: return "Tribal Council"
        case .chiefdom: return "Chiefdom"
        case .monarchy: return "Monarchy"
        case .theocracy: return "Theocracy"
        case .merchantRepublic: return "Merchant Republic"
        case .oligarchy: return "Oligarchy"
        case .feudalRealm: return "Feudal Realm"
        case .bureaucracy: return "Bureaucracy"
        case .republic: return "Republic"
        case .technocracy: return "Technocracy"
        }
    }

    var blurb: String {
        switch self {
        case .tribalCouncil: return "Egalitarian elders; happy and cooperative, slower to organize."
        case .chiefdom: return "A hereditary chief with loyal kin and balanced customs."
        case .monarchy: return "Crowned rule; strong armies and taxes, restless commoners."
        case .theocracy: return "Temple law; devout and orderly, slower to innovate."
        case .merchantRepublic: return "Guilds and trade houses drive wealth and discovery."
        case .oligarchy: return "A wealthy few rule; rich and productive, unpopular."
        case .feudalRealm: return "Landed lords and levies; warlike and expansive."
        case .bureaucracy: return "Scribes and provinces; stable, orderly and administratively strong."
        case .republic: return "Citizens and assemblies; inventive, prosperous and content."
        case .technocracy: return "Scholars and engineers govern; exceptional research."
        }
    }

    var researchMult: Double {
        switch self {
        case .tribalCouncil: return 0.95
        case .chiefdom: return 1.0
        case .monarchy: return 0.95
        case .theocracy: return 1.05
        case .merchantRepublic: return 1.12
        case .oligarchy: return 1.0
        case .feudalRealm: return 0.9
        case .bureaucracy: return 1.12
        case .republic: return 1.18
        case .technocracy: return 1.35
        }
    }
    var economyMult: Double {
        switch self {
        case .tribalCouncil: return 0.95
        case .chiefdom: return 1.0
        case .monarchy: return 1.05
        case .theocracy: return 0.95
        case .merchantRepublic: return 1.25
        case .oligarchy: return 1.18
        case .feudalRealm: return 0.95
        case .bureaucracy: return 1.02
        case .republic: return 1.12
        case .technocracy: return 1.12
        }
    }
    var militaryMult: Double {
        switch self {
        case .tribalCouncil: return 0.95
        case .chiefdom: return 1.05
        case .monarchy: return 1.15
        case .theocracy: return 1.05
        case .merchantRepublic: return 0.95
        case .oligarchy: return 1.0
        case .feudalRealm: return 1.22
        case .bureaucracy: return 1.0
        case .republic: return 1.0
        case .technocracy: return 1.05
        }
    }
    var expansionMult: Double {
        switch self {
        case .tribalCouncil: return 1.10
        case .chiefdom: return 1.05
        case .monarchy: return 1.10
        case .theocracy: return 0.95
        case .merchantRepublic: return 0.95
        case .oligarchy: return 0.95
        case .feudalRealm: return 1.12
        case .bureaucracy: return 1.12
        case .republic: return 0.98
        case .technocracy: return 1.0
        }
    }
    var happinessBonus: Double {
        switch self {
        case .tribalCouncil: return 6
        case .chiefdom: return 3
        case .monarchy: return -3
        case .theocracy: return 5
        case .merchantRepublic: return 2
        case .oligarchy: return -5
        case .feudalRealm: return -2
        case .bureaucracy: return -1
        case .republic: return 4
        case .technocracy: return 1
        }
    }
    var stabilityBonus: Double {
        switch self {
        case .tribalCouncil: return 1
        case .chiefdom: return 1
        case .monarchy: return 4
        case .theocracy: return 3
        case .merchantRepublic: return 0
        case .oligarchy: return 1
        case .feudalRealm: return 2
        case .bureaucracy: return 5
        case .republic: return 2
        case .technocracy: return 2
        }
    }
    var taxRate: Double {
        switch self {
        case .tribalCouncil: return 0.11
        case .chiefdom: return 0.12
        case .monarchy: return 0.16
        case .theocracy: return 0.13
        case .merchantRepublic: return 0.14
        case .oligarchy: return 0.17
        case .feudalRealm: return 0.14
        case .bureaucracy: return 0.15
        case .republic: return 0.13
        case .technocracy: return 0.14
        }
    }
    var cityCapacityBonus: Int {
        switch self {
        case .tribalCouncil, .chiefdom, .theocracy, .merchantRepublic, .oligarchy: return 0
        case .monarchy, .feudalRealm, .bureaucracy, .republic, .technocracy: return 1
        }
    }
    var assimilationBonus: Double {
        switch self {
        case .theocracy: return 0.0025
        case .bureaucracy, .republic, .technocracy: return 0.0012
        default: return 0
        }
    }
    /// How strongly the government keeps order in its cities (lower = less crime).
    var crimeMult: Double {
        switch self {
        case .bureaucracy, .technocracy: return 0.86
        case .republic: return 0.92
        case .merchantRepublic: return 0.95
        case .monarchy: return 0.96
        case .theocracy: return 0.98
        case .tribalCouncil, .chiefdom: return 1.00
        case .oligarchy: return 1.05
        case .feudalRealm: return 1.08
        }
    }
}

struct NationAttributes: Codable, Equatable {
    var hardWork: Double = 0.55
    var intelligence: Double = 0.55
    var strength: Double = 0.55
    var creativity: Double = 0.55
    var discipline: Double = 0.55
    var cooperation: Double = 0.55
    var aggression: Double = 0.45
    var fertility: Double = 0.55
}

// MARK: - Nations, cities, wars

/// The public works and institutions a settlement has actually built and pays
/// to maintain. Levels (paths/roads/water/power/defences/docks) and counts
/// (schools, colleges, universities, hospitals, parks, banks, civic buildings)
/// all require capital from the national treasury and daily upkeep; if a
/// nation hoards or runs short, nothing here is free and unbuilt/unpaid
/// facilities do not provide services.
enum FacilityKind: Int, CaseIterable {
    case paths = 0, roads, water, power, defenses, schools, colleges, universities, hospitals, parks, banks, civic, docks

    var displayName: String {
        switch self {
        case .paths: return "Footpaths"
        case .roads: return "Roads"
        case .water: return "Water supply"
        case .power: return "Electrical grid"
        case .defenses: return "Defences"
        case .schools: return "School"
        case .colleges: return "College"
        case .universities: return "University"
        case .hospitals: return "Hospital"
        case .parks: return "Park"
        case .banks: return "Bank"
        case .civic: return "Town hall"
        case .docks: return "Dock"
        }
    }

    /// Construction priority: basic life/education needs first, prestige and
    /// higher learning later.
    static let buildOrder: [FacilityKind] = [
        .paths, .water, .schools, .civic, .roads, .hospitals, .power,
        .defenses, .docks, .parks, .banks, .colleges, .universities
    ]
}

struct CityFacilities: Codable, Equatable {
    var paths: Int = 0
    var roads: Int = 0
    var water: Int = 0
    var power: Int = 0
    var defenses: Int = 0
    var schools: Int = 0
    var colleges: Int = 0
    var universities: Int = 0
    var hospitals: Int = 0
    var parks: Int = 0
    var banks: Int = 0
    var civic: Int = 0
    var docks: Int = 0
    /// Fractional unpaid-upkeep backlog; when it reaches 1 a facility closes.
    var disrepair: Double = 0
    /// Days until this city can start its next construction project.
    var buildCooldown: Double = 0

    init() {}

    enum CodingKeys: String, CodingKey {
        case paths, roads, water, power, defenses, schools, colleges, universities,
             hospitals, parks, banks, civic, docks, disrepair, buildCooldown
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        paths = try c.decodeIfPresent(Int.self, forKey: .paths) ?? 0
        roads = try c.decodeIfPresent(Int.self, forKey: .roads) ?? 0
        water = try c.decodeIfPresent(Int.self, forKey: .water) ?? 0
        power = try c.decodeIfPresent(Int.self, forKey: .power) ?? 0
        defenses = try c.decodeIfPresent(Int.self, forKey: .defenses) ?? 0
        schools = try c.decodeIfPresent(Int.self, forKey: .schools) ?? 0
        colleges = try c.decodeIfPresent(Int.self, forKey: .colleges) ?? 0
        universities = try c.decodeIfPresent(Int.self, forKey: .universities) ?? 0
        hospitals = try c.decodeIfPresent(Int.self, forKey: .hospitals) ?? 0
        parks = try c.decodeIfPresent(Int.self, forKey: .parks) ?? 0
        banks = try c.decodeIfPresent(Int.self, forKey: .banks) ?? 0
        civic = try c.decodeIfPresent(Int.self, forKey: .civic) ?? 0
        docks = try c.decodeIfPresent(Int.self, forKey: .docks) ?? 0
        disrepair = try c.decodeIfPresent(Double.self, forKey: .disrepair) ?? 0
        buildCooldown = try c.decodeIfPresent(Double.self, forKey: .buildCooldown) ?? 0
    }

    func value(_ kind: FacilityKind) -> Int {
        switch kind {
        case .paths: return paths
        case .roads: return roads
        case .water: return water
        case .power: return power
        case .defenses: return defenses
        case .schools: return schools
        case .colleges: return colleges
        case .universities: return universities
        case .hospitals: return hospitals
        case .parks: return parks
        case .banks: return banks
        case .civic: return civic
        case .docks: return docks
        }
    }

    mutating func setValue(_ kind: FacilityKind, _ v: Int) {
        switch kind {
        case .paths: paths = v
        case .roads: roads = v
        case .water: water = v
        case .power: power = v
        case .defenses: defenses = v
        case .schools: schools = v
        case .colleges: colleges = v
        case .universities: universities = v
        case .hospitals: hospitals = v
        case .parks: parks = v
        case .banks: banks = v
        case .civic: civic = v
        case .docks: docks = v
        }
    }

    mutating func add(_ o: CityFacilities) {
        paths += o.paths; roads += o.roads; water += o.water; power += o.power
        defenses += o.defenses; schools += o.schools; colleges += o.colleges
        universities += o.universities; hospitals += o.hospitals; parks += o.parks
        banks += o.banks; civic += o.civic; docks += o.docks
    }

    /// Closes one unit/level in reverse construction priority (used when the
    /// treasury cannot pay upkeep).
    mutating func closeOne() -> Bool {
        for kind in FacilityKind.buildOrder.reversed() {
            let v = value(kind)
            if v > 0 { setValue(kind, v - 1); return true }
        }
        return false
    }

    var isEmpty: Bool {
        FacilityKind.allCases.allSatisfy { value($0) <= 0 }
    }
}

/// Daily gold cost of the infrastructure a city maintains (per day): built
/// footpaths, roads, water works, power grid, defences, schools, colleges,
/// universities, hospitals, parks, banks, civic buildings and docks.
struct InfrastructureExpenses: Codable, Equatable {
    var footpaths: Double = 0
    var roads: Double = 0
    var waterSupply: Double = 0
    var powerPlants: Double = 0
    /// City walls and fortifications upkeep.
    var walls: Double = 0
    var schools: Double = 0
    var colleges: Double = 0
    var universities: Double = 0
    var hospitals: Double = 0
    var parks: Double = 0
    var banks: Double = 0
    var civic: Double = 0
    var docks: Double = 0
    /// Graveyards, halls, arenas, theatres and the like (see CityVenues.swift).
    var venues: Double = 0
    var total: Double {
        footpaths + roads + waterSupply + powerPlants + walls + schools + colleges
            + universities + hospitals + parks + banks + civic + docks + venues
    }

    init() {}

    enum CodingKeys: String, CodingKey {
        case footpaths, roads, waterSupply, powerPlants, walls, schools, colleges,
             universities, hospitals, parks, banks, civic, docks, venues
    }

    /// Tolerant decoding for saves made before a category existed.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        footpaths = try c.decodeIfPresent(Double.self, forKey: .footpaths) ?? 0
        roads = try c.decodeIfPresent(Double.self, forKey: .roads) ?? 0
        waterSupply = try c.decodeIfPresent(Double.self, forKey: .waterSupply) ?? 0
        powerPlants = try c.decodeIfPresent(Double.self, forKey: .powerPlants) ?? 0
        walls = try c.decodeIfPresent(Double.self, forKey: .walls) ?? 0
        schools = try c.decodeIfPresent(Double.self, forKey: .schools) ?? 0
        colleges = try c.decodeIfPresent(Double.self, forKey: .colleges) ?? 0
        universities = try c.decodeIfPresent(Double.self, forKey: .universities) ?? 0
        hospitals = try c.decodeIfPresent(Double.self, forKey: .hospitals) ?? 0
        parks = try c.decodeIfPresent(Double.self, forKey: .parks) ?? 0
        banks = try c.decodeIfPresent(Double.self, forKey: .banks) ?? 0
        civic = try c.decodeIfPresent(Double.self, forKey: .civic) ?? 0
        docks = try c.decodeIfPresent(Double.self, forKey: .docks) ?? 0
        venues = try c.decodeIfPresent(Double.self, forKey: .venues) ?? 0
    }

    mutating func add(_ other: InfrastructureExpenses) {
        footpaths += other.footpaths; roads += other.roads; waterSupply += other.waterSupply
        powerPlants += other.powerPlants; walls += other.walls
        schools += other.schools; colleges += other.colleges; universities += other.universities
        hospitals += other.hospitals; parks += other.parks; banks += other.banks
        civic += other.civic; docks += other.docks; venues += other.venues
    }

    func scaled(by f: Double) -> InfrastructureExpenses {
        var e = InfrastructureExpenses()
        e.footpaths = footpaths * f; e.roads = roads * f; e.waterSupply = waterSupply * f
        e.powerPlants = powerPlants * f; e.walls = walls * f
        e.schools = schools * f; e.colleges = colleges * f; e.universities = universities * f
        e.hospitals = hospitals * f; e.parks = parks * f; e.banks = banks * f
        e.civic = civic * f; e.docks = docks * f; e.venues = venues * f
        return e
    }
}

/// Government budget for one nation, in gold per day: taxes and other income
/// minus everything the state must pay for — city maintenance, infrastructure,
/// military, administration, education, health, religion/culture, law & order,
/// welfare and science. The net balance is added to the treasury every step.
struct GovernmentBudget: Codable, Equatable {
    var taxIncome: Double = 0
    var goldMining: Double = 0
    var resourceTrade: Double = 0
    var manufacturingTrade: Double = 0
    var cityMaintenance: Double = 0
    var infrastructure = InfrastructureExpenses()
    var militaryMaintenance: Double = 0
    /// Weapons and armour for recruits, re-equipment, ships and aircraft.
    var militaryPurchases: Double = 0
    var administration: Double = 0
    var education: Double = 0
    var healthCare: Double = 0
    var religionCulture: Double = 0
    var lawOrder: Double = 0
    var welfare: Double = 0
    var scienceResearch: Double = 0
    /// One-off capital spent on building facilities (schools, roads, docks...).
    var facilityConstruction: Double = 0
    var netBalance: Double = 0
    var totalIncome: Double { taxIncome + goldMining + resourceTrade + manufacturingTrade }
    var totalExpenses: Double {
        cityMaintenance + infrastructure.total + militaryMaintenance + militaryPurchases + administration
            + education + healthCare + religionCulture + lawOrder + welfare + scienceResearch
            + facilityConstruction
    }

    init(taxIncome: Double = 0, goldMining: Double = 0, resourceTrade: Double = 0,
         manufacturingTrade: Double = 0, cityMaintenance: Double = 0,
         infrastructure: InfrastructureExpenses = InfrastructureExpenses(),
         militaryMaintenance: Double = 0, militaryPurchases: Double = 0, administration: Double = 0,
         education: Double = 0, healthCare: Double = 0, religionCulture: Double = 0,
         lawOrder: Double = 0, welfare: Double = 0, scienceResearch: Double = 0,
         facilityConstruction: Double = 0, netBalance: Double = 0) {
        self.taxIncome = taxIncome
        self.goldMining = goldMining
        self.resourceTrade = resourceTrade
        self.manufacturingTrade = manufacturingTrade
        self.cityMaintenance = cityMaintenance
        self.infrastructure = infrastructure
        self.militaryMaintenance = militaryMaintenance
        self.militaryPurchases = militaryPurchases
        self.administration = administration
        self.education = education
        self.healthCare = healthCare
        self.religionCulture = religionCulture
        self.lawOrder = lawOrder
        self.welfare = welfare
        self.scienceResearch = scienceResearch
        self.facilityConstruction = facilityConstruction
        self.netBalance = netBalance
    }

    enum CodingKeys: String, CodingKey {
        case taxIncome, goldMining, resourceTrade, manufacturingTrade, cityMaintenance,
             infrastructure, militaryMaintenance, militaryPurchases, administration, education, healthCare,
             religionCulture, lawOrder, welfare, scienceResearch, facilityConstruction, netBalance
    }

    /// Tolerant decoding: budgets saved before a category existed load with 0
    /// for the missing lines instead of failing the whole session file.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        taxIncome = try c.decodeIfPresent(Double.self, forKey: .taxIncome) ?? 0
        goldMining = try c.decodeIfPresent(Double.self, forKey: .goldMining) ?? 0
        resourceTrade = try c.decodeIfPresent(Double.self, forKey: .resourceTrade) ?? 0
        manufacturingTrade = try c.decodeIfPresent(Double.self, forKey: .manufacturingTrade) ?? 0
        cityMaintenance = try c.decodeIfPresent(Double.self, forKey: .cityMaintenance) ?? 0
        infrastructure = try c.decodeIfPresent(InfrastructureExpenses.self, forKey: .infrastructure) ?? InfrastructureExpenses()
        militaryMaintenance = try c.decodeIfPresent(Double.self, forKey: .militaryMaintenance) ?? 0
        militaryPurchases = try c.decodeIfPresent(Double.self, forKey: .militaryPurchases) ?? 0
        administration = try c.decodeIfPresent(Double.self, forKey: .administration) ?? 0
        education = try c.decodeIfPresent(Double.self, forKey: .education) ?? 0
        healthCare = try c.decodeIfPresent(Double.self, forKey: .healthCare) ?? 0
        religionCulture = try c.decodeIfPresent(Double.self, forKey: .religionCulture) ?? 0
        lawOrder = try c.decodeIfPresent(Double.self, forKey: .lawOrder) ?? 0
        welfare = try c.decodeIfPresent(Double.self, forKey: .welfare) ?? 0
        scienceResearch = try c.decodeIfPresent(Double.self, forKey: .scienceResearch) ?? 0
        facilityConstruction = try c.decodeIfPresent(Double.self, forKey: .facilityConstruction) ?? 0
        netBalance = try c.decodeIfPresent(Double.self, forKey: .netBalance) ?? 0
    }
}

/// One branch of a nation's armed forces (infantry, cavalry, armour, air,
/// naval, artillery or support) with its personnel, armed count and weapons.
struct MilitaryUnit: Codable, Equatable, Identifiable {
    var name: String
    var role: String
    var personnel: Double
    var armed: Double
    var weapons: String
    var movement: String
    var equipment: Double? = nil
    /// Gold a day to keep one soldier, gold to equip a new one and what that buys;
    /// `outdated` marks a unit still waiting for the weapons of the present era.
    var upkeepEach: Double? = nil
    var kitCost: Double? = nil
    var kit: String? = nil
    var outdated: Bool? = nil
    var id: String { outdated == true ? name + " (old)" : name }
}

/// Detailed standing military of a nation, recomputed from its era, research,
/// standing army and shipping capability.
struct MilitaryDetails: Codable, Equatable {
    var eraName: String = ""
    var personnel: Double = 0
    var armedPersonnel: Double = 0
    var unarmedPersonnel: Double = 0
    var onHorseback: Double = 0
    var inTanks: Double = 0
    var inAircraft: Double = 0
    var inShips: Double = 0
    var tanks: Double = 0
    var artilleryPieces: Double = 0
    var aircraft: Double = 0
    var ships: Double = 0
    var units: [MilitaryUnit] = []
    var weapons: [String] = []
}

/// AI-chosen spending policy: each value is the share of daily GDP (0…0.25)
/// the government devotes to that policy category.
struct SpendingPolicy: Codable, Equatable {
    var military: Double = 0
    var administration: Double = 0
    var education: Double = 0
    var health: Double = 0
    var culture: Double = 0
    var lawOrder: Double = 0
    var welfare: Double = 0
    var science: Double = 0
}

/// Effective funding multipliers derived from the spending policy relative to
/// the era's baseline need; 1.0 = baseline funding, >1 more, <1 less.
struct SpendingEffects: Codable, Equatable {
    var education: Double = 1
    var health: Double = 1
    var lawOrder: Double = 1
    var science: Double = 1
    var administration: Double = 1
    var culture: Double = 1
    var welfare: Double = 1
}

struct Nation: Codable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var color: NationColor
    var attributes: NationAttributes
    var government: GovernmentType

    var isFounded: Bool = false
    var isAlive: Bool = false
    var foundedDay: Double? = nil
    var capitalCityID: UUID? = nil

    var researched: [Bool]
    var invested: [Float]
    var currentTech: Int? = nil
    var bonuses = TechEffects()
    var researchedCount: Int = 0
    var era: Int = 0
    var agriTech: Int = 0

    var treasury: Double = 0
    var gdp: Double = 0
    /// Total gold per day the nation's cities cost to maintain, as last computed.
    var cityMaintenance: Double? = nil
    /// Detailed government income and expenses, in gold per day.
    var budget: GovernmentBudget? = nil
    /// Professional standing army size (soldiers) and its daily gold cost.
    var standingArmy: Double? = nil
    var standingArmyCost: Double? = nil
    /// The units it is made of, each bought and equipped by the state, and their books.
    var armyUnits: [ArmyUnit]? = nil
    var armyLedger: ArmyLedger? = nil
    /// Detailed military organisation: units, weapons, personnel, mounted/armour/air/naval.
    var military: MilitaryDetails? = nil
    /// Navy and Air Force: ships and aircraft in service (nil until the nation has
    /// the technology, and for the navy a coast), the day each branch was founded
    /// and the technology level it was last built to.
    var navyShips: Double? = nil
    var warplanes: Double? = nil
    var navyFoundedDay: Double? = nil
    var airForceFoundedDay: Double? = nil
    var navyLevelBuilt: Int? = nil
    var airLevelBuilt: Int? = nil
    var hasCoast: Bool? = nil
    /// AI-chosen policy spending rates (share of daily GDP); nil = legacy baseline.
    var spendingPolicy: SpendingPolicy? = nil
    /// Effective funding multipliers from the current spending policy.
    var spendingEffects: SpendingEffects? = nil
    /// Life expectancy in years, driven by era, medical research, health spending and food.
    var lifeExpectancy: Double? = nil
    var happiness: Double = 58
    var stability: Double = 58
    var foodProduction: Double = 0
    var foodSecurity: Double = 1.0
    var crops: [String] = []
    /// How the nation's food is produced, e.g. "Farming 58% · Herding 24% · Fishing 18%".
    var foodMix: String? = nil
    /// Combined strength of this nation's trade links with its neighbours.
    var tradeStrength: Double? = nil
    /// Shipping level reached from researched shipping technologies (0 = no
    /// shipping, 1…6 = longer and longer sea routes).
    var shippingLevel: Int? = nil
    /// Farms the player has built with ideas from farming research. Each farm
    /// lifts food yield and city population capacity.
    var farms: Int? = nil
    /// Inexhaustible fish output per day from the nation's fishing activity, as
    /// last computed from its coastal and river fisheries.
    var fishingOutput: Double? = nil
    /// Last day the nation's rulers automatically built a farm.
    var lastFarmDay: Double? = nil
    /// Tax rate chosen by the AI ruler (fraction of GDP, e.g. 0.15 = 15 %);
    /// nil uses the government's default tax rate.
    var taxRateOverride: Double? = nil

    /// The tax rate actually charged: the AI ruler's chosen rate if set,
    /// otherwise the government's default.
    var effectiveTaxRate: Double {
        hasTreasury ? clampd(taxRateOverride ?? government.taxRate, 0.02, 0.45) : 0
    }
    /// The rate a city of this nation pays: its own, or the nation's.
    func taxRate(in c: City) -> Double {
        hasTreasury ? clampd(c.taxRate ?? effectiveTaxRate, 0.02, 0.45) : 0
    }

    /// Cities held, as last counted.
    var cityTally: Int? = nil
    var knowsTaxation: Bool { researched.indices.contains(TechTree.taxation) && researched[TechTree.taxation] }
    /// A nation is managed as a state once it holds two cities and knows Taxation.
    /// Before that it has no taxes, no treasury and nothing to maintain.
    var hasTreasury: Bool { knowsTaxation && (cityTally ?? 0) >= 2 }
    /// Gold the state can use.
    var gold: Double { hasTreasury ? treasury : 0 }
    /// Migration: last rates in people per day and cumulative totals moved in/out.
    var immigrationRate: Double? = nil
    var emigrationRate: Double? = nil
    var immigrationTotal: Double? = nil
    var emigrationTotal: Double? = nil
    /// Manufacturing state of every item this nation has unlocked (index →
    /// research progress, experience level, surplus, production cost, etc.).
    var manufactured: [Int: ManufacturedItemState]? = nil
    /// Manufactured goods imported per day from other nations (item index → units/day).
    var manufacturedImports: [Int: Double]? = nil
    /// GDP bonus (0…0.45) earned from the resources mined, used and imported in
    /// its territory, as last computed.
    var resourceBonus: Double? = nil
    /// Technology indices granted for free that are still waiting for their prerequisites.
    var gifted: [Int]? = nil
    /// Ollama/MLX model that decides for this nation while AI mode is on (nil = the default model).
    var aiModel: String? = nil
    /// Engine that serves `aiModel` (AIProvider raw value); nil = default engine.
    var aiModelProvider: String? = nil
    var territoryCount: Int = 0
    var population: Double = 0
    /// Annual fractional growth of the population (births minus deaths), as last computed.
    var annualGrowth: Double? = nil
    /// Research points per day, as last computed.
    var researchPerDay: Double? = nil
    /// Literacy rate (0…1) and the schools / colleges / universities the
    /// nation's cities have actually built and maintained.
    var literacyRate: Double? = nil
    var schools: Int? = nil
    var colleges: Int? = nil
    var universities: Int? = nil
    /// Sum of every city's built facilities and the services they deliver.
    var publicFacilities: CityFacilities? = nil
    /// Fraction of facility upkeep the treasury actually paid last step (0…1).
    var facilityFunding: Double? = nil
    /// Quality-of-life coverage from water, power, hospitals, parks, civic
    /// buildings and banks (0…1); missing facilities lower happiness and health.
    var facilityQuality: Double? = nil
    /// Health/water/power road/dock coverage and productivity multiplier from
    /// built public facilities, recomputed each step.
    var facilityHealthCoverage: Double? = nil
    var facilityProductivity: Double? = nil
    var expansionBudget: Double = 0
    var cityFoundBudget: Double = 0
    var lastWarDay: Double? = nil
    var citiesFounded: Int = 0
    var citiesCaptured: Int = 0
    /// Who leads the nation, and the ten people who could (see NationLeader.swift).
    var leader: CityLeader? = nil
    var leaderCandidates: [CityLeader]? = nil
    var leaderSerial: Int? = nil
    /// What God has ordered and still holds, and what came of God's words (see NationOrders.swift).
    var decrees: [NationDecree]? = nil
    var deeds: [NationDeed]? = nil

    func ordered(_ k: NationDecree.Kind, _ other: UUID? = nil) -> Bool { decrees?.contains { $0.kind == k && (other == nil || $0.nation == other) } ?? false }

    init(name: String, color: NationColor, attributes: NationAttributes, government: GovernmentType) {
        self.name = name
        self.color = color
        self.attributes = attributes
        self.government = government
        self.researched = [Bool](repeating: false, count: TechTree.count)
        self.invested = [Float](repeating: 0, count: TechTree.count)
    }

    var isDraft: Bool { !isFounded }
}

struct City: Codable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var cellIndex: Int
    var lat: Double
    var lon: Double
    var ownerIndex: Int
    var founderIndex: Int
    var isCapital: Bool
    var wasCapital: Bool = false
    var population: Double
    /// Crude annual birth and death rates (fractions of the population per year).
    var birthRate: Double? = nil
    var deathRate: Double? = nil
    var founderShare: Double = 1.0
    var foundedDay: Double
    var level: Int = 1
    var gdp: Double = 0
    /// Per-day city finance, as last computed: taxes generated by this city,
    /// its maintenance and its infrastructure upkeep.
    var taxIncomePerDay: Double? = nil
    var maintenancePerDay: Double? = nil
    var infrastructureExpenses: InfrastructureExpenses? = nil
    /// Public works/institutions actually built by this settlement (paid for
    /// from the national treasury).
    var facilities: CityFacilities? = nil
    /// City walls tier (0 none, 1 mudbrick … 5 reinforced) and name, as
    /// unlocked by the owner's researched technologies, with their upkeep.
    var wallsLevel: Int? = nil
    var wallsName: String? = nil
    var wallsMaintenancePerDay: Double? = nil
    /// Total city defense strength (garrison, military knowledge and walls).
    var defense: Double? = nil
    /// Individual city tax rate set by its ruler/AI (nil = the nation's rate).
    var taxRate: Double? = nil
    /// Net people moving into (+) or out of (−) this city per day, driven by
    /// city taxes, happiness, housing room, wealth and crime.
    var netMigrationPerDay: Double? = nil
    var buildings: [String] = []
    var captureCount: Int = 0
    var lastCapturedDay: Double? = nil
    var lastCapturedFromIndex: Int? = nil
    /// Name of the technology inherited by the capturing nation when this city
    /// was last captured (nil if none was available to inherit).
    var lastCapturedTech: String? = nil
    /// Resentment in the foreign-origin quarters of a captured/foreign-founded
    /// city (0…1). Large empires with unhappy, unstable rule let it build until
    /// the city can revolt back to its old nation.
    var unrest: Double? = nil
    /// When this city last revolted (and the old nation it returned to/revived).
    var lastRevoltDay: Double? = nil
    var lastRevoltNationIndex: Int? = nil
    var happiness: Double = 58
    var foodShare: Double = 0
    /// Pressure steps an attacking army has spent besieging this city.
    var siegeProgress: Double? = nil
    /// Number of neighbouring towns this city has absorbed as transport and
    /// administration developed, and their names.
    var absorbedTowns: Int? = nil
    var absorbedNames: [String]? = nil
    /// Extra holding capacity contributed by the absorbed towns' old districts.
    var absorbedCapacity: Double? = nil
    /// Crime rate (0…1) of the city, as last computed.
    var crimeRate: Double? = nil
    /// Persistence of the city's generated street map: seed, size class (from the
    /// population when the map was first made) and the era the core was built in.
    /// The layout is regenerated from these, so it never changes between visits.
    var mapSeed: UInt64? = nil
    /// Set once the leader and the candidates have been put forward by the shares in `CityLeadership.womenShare`.
    var leadersByAge: Bool? = nil
    var mapSize: Int? = nil
    var mapFoundingEra: Int? = nil
    /// Who leads the city, and the ten people who could (see CityLeader.swift).
    var leader: CityLeader? = nil
    /// People of the city whom the player has talked with, and the places left empty by those who went away for good.
    var souls: [CitySoul]? = nil
    var gone: [CityGone]? = nil
    var leaderCandidates: [CityLeader]? = nil
    /// People put forward so far: seeds the next one.
    var leaderSerial: Int? = nil
    /// What its people believe (see CityFaith.swift), the largest faith first.
    var faiths: [FaithShare]? = nil
    /// Its people and what they believed, counted again and again since it was founded (see CitySaint.swift).
    var census: [FaithCount]? = nil
    /// Graveyard, halls, arenas and the like, and what the city can carry of them (see CityVenues.swift).
    var venues: VenueBooks? = nil

    init(name: String, cellIndex: Int, lat: Double, lon: Double, ownerIndex: Int, founderIndex: Int, isCapital: Bool, population: Double, foundedDay: Double) {
        self.name = name
        self.cellIndex = cellIndex
        self.lat = lat
        self.lon = lon
        self.ownerIndex = ownerIndex
        self.founderIndex = founderIndex
        self.isCapital = isCapital
        self.population = population
        self.foundedDay = foundedDay
    }
}

extension City {
    /// Gives every city tastes of its own.
    var venueSeed: UInt64 { UInt64(bitPattern: Int64(cellIndex)) &* 0x9E37_79B9_7F4A_7C15 ^ UInt64(bitPattern: Int64(foundedDay)) }
}

struct CivWar: Codable, Identifiable {
    var id: UUID = UUID()
    var attacker: Int
    var defender: Int
    var startDay: Double
    var pressureAttacker: Double = 0
    var pressureDefender: Double = 0
    var cellsTakenByAttacker: Int = 0
    var cellsTakenByDefender: Int = 0
    var citiesTakenByAttacker: Int = 0
    var citiesTakenByDefender: Int = 0
    /// Front-line cell where the two armies meet (position of the crossed-swords marker).
    var frontCell: Int? = nil
    /// People still under arms on each side.
    var troopsAttacker: Double? = nil
    var troopsDefender: Double? = nil
    /// Battle deaths suffered by each side so far (subtracted from the population).
    var deathsAttacker: Double? = nil
    var deathsDefender: Double? = nil
    /// Brief reason why the war / battle happened and why the peoples fight.
    var cause: String? = nil
    /// Ships sunk and aircraft shot down on each side so far.
    var shipsLostAttacker: Double? = nil
    var shipsLostDefender: Double? = nil
    var planesLostAttacker: Double? = nil
    var planesLostDefender: Double? = nil
}

/// Terrain familiarity for one battle: the battlefield's land type, the land type
/// each side's capital city area sits on, and whether each side is fighting on
/// ground it is used to (which gives that side a battle advantage).
struct WarTerrainInfo {
    var battleCell: Int? = nil
    var battleBiome: Biome? = nil
    var battleTerrain: String = "Unknown"
    var attackerCapitalBiome: Biome? = nil
    var defenderCapitalBiome: Biome? = nil
    var attackerHomeTerrain: String = "Unknown"
    var defenderHomeTerrain: String = "Unknown"
    var attackerFamiliar: Bool = false
    var defenderFamiliar: Bool = false
    var attackerBonus: Double = 0
    var defenderBonus: Double = 0
}

/// A finished (or ongoing, when built from a live CivWar) war record for the
/// Wars tab: who fought, who won, what it was about, and what each side gained
/// or lost.
struct CivWarRecord: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var attackerIndex: Int
    var defenderIndex: Int
    var attackerName: String
    var defenderName: String
    var attackerColor: NationColor
    var defenderColor: NationColor
    var cause: String
    var startDay: Double
    var endDay: Double? = nil
    var winnerIndex: Int? = nil
    var attackerCellsTaken: Int = 0
    var defenderCellsTaken: Int = 0
    var attackerCitiesTaken: Int = 0
    var defenderCitiesTaken: Int = 0
    var deathsAttacker: Double = 0
    var deathsDefender: Double = 0
    var attackerCollapsed: Bool = false
    var defenderCollapsed: Bool = false
    var endReason: String? = nil
    var isActive: Bool = false
}

/// A trade relationship between two neighbouring nations at peace. Trade makes
/// both peoples richer and happier and makes war between them very unlikely.
struct CivTradeLink: Codable, Identifiable {
    var id: UUID = UUID()
    var a: Int
    var b: Int
    var strength: Double = 0
    var sinceDay: Double = 0
    /// True for a sea route between coastal nations with shipping (nil/false for
    /// a land trade link; older saves decode as land links).
    var sea: Bool? = nil
    /// True for an overland trade route to a nation on the same landmass without
    /// a shared border (nil/false for a border link; older saves decode fine).
    var overland: Bool? = nil
}

/// A nation's shipping capability and port, for the nation sheet.
struct NationShippingInfo {
    var level: Int = 0
    var levelName: String = "No shipping"
    var routeKind: String = "no sea routes"
    var maxRouteDegrees: Double = 0
    var hasPort: Bool = false
    var portLat: Double? = nil
    var portLon: Double? = nil
    var seaRoutes: Int = 0
}

// MARK: - Resource economy reports

/// One resource line in a nation's resource report: how much it mines per day,
/// how much its people use, and how much it exports or imports through trade.
struct NationResourceLine: Identifiable, Equatable {
    var type: ResourceType
    /// Units/day dug from the nation's deposits (0 for farmed/fished outputs).
    var mined: Double
    /// Units/day produced by farming or fishing (0 for mined resources). These
    /// outputs are inexhaustible and grow with farming research and built farms.
    var farmed: Double
    var used: Double
    var exported: Double
    var imported: Double
    /// Units still in the ground in this nation's deposits of this resource.
    var remaining: Double
    /// Units originally registered in those deposits when they were placed.
    var initial: Double
    var id: ResourceType { type }
}

struct ResourceTradeItem: Identifiable, Equatable {
    var type: ResourceType
    var amount: Double
    var id: ResourceType { type }
    var value: Double { amount * type.baseValue }
}

/// Resource trade with one partner: what is exported to them and imported from them.
struct NationTradeFlow: Identifiable, Equatable {
    var partnerIndex: Int
    var strength: Double
    var exports: [ResourceTradeItem]
    var imports: [ResourceTradeItem]
    var id: Int { partnerIndex }
    var exportValue: Double { exports.reduce(0) { $0 + $1.value } }
    var importValue: Double { imports.reduce(0) { $0 + $1.value } }
}

/// Everything a nation gains from resources inside its territory, what it uses,
/// and what it trades with other nations.
struct NationResourceReport {
    var lines: [NationResourceLine]
    var tradeFlows: [NationTradeFlow]
    var depositCount: Int
    var gdpBonus: Double
    var totalMined: Double
    var totalFarmed: Double
    var totalUsed: Double
    var totalExported: Double
    var totalImported: Double
    var valueMined: Double
    var valueFarmed: Double
    var valueUsed: Double
    var valueExported: Double
    var valueImported: Double
    var totalRemaining: Double
    var valueRemaining: Double
}

struct NationDraftLocation: Equatable {
    var cellIndex: Int
    var lat: Double
    var lon: Double
    var landSummary: String
    var farmRating: String
}

// MARK: - Snapshots

struct CivSnapshot: Codable {
    var version: Int = 1
    var elapsedDays: Double?
    var nations: [Nation]
    var cities: [City]
    var wars: [CivWar]
    var tradeLinks: [CivTradeLink]? = nil
    var owners: Data
    var rngState: UInt64
    var pendingSpatialDays: Double
    var revision: Int
    var warHistory: [CivWarRecord]? = nil
    var faiths: [Faith]? = nil
}

// MARK: - Civilization simulation

final class CivilizationSimulation {
    static let W = SimConst.W
    static let H = SimConst.H
    static let N = SimConst.N
    private let W = CivilizationSimulation.W
    private let H = CivilizationSimulation.H
    private let N = CivilizationSimulation.N

    weak var weather: WeatherSimulation?

    private(set) var nations: [Nation] = []
    private(set) var cities: [City] = []
    /// Every religion there has been.
    private(set) var faiths: [Faith] = []
    private var faithDay: Double?
    private(set) var wars: [CivWar] = []
    /// Called the moment any war breaks out.
    var onWarStarted: (() -> Void)?
    /// History of finished wars (newest last), shown in the Wars tab.
    private(set) var warHistory: [CivWarRecord] = []
    private(set) var tradeLinks: [CivTradeLink] = []
    /// World resource deposits (set by the controller whenever the map's deposits
    /// change). Deposits inside a nation's territory belong to that nation.
    private(set) var resourceDeposits: [ResourceDeposit] = []
    /// Nation index that works each deposit (in whose territory it lies, or the
    /// nearest living nation's territory within reach). Cached until borders or
    /// deposits change.
    private var depositOwnerCache: [Int] = []
    private var depositOwnersDirty: Bool = true
    /// Port cell (nearest owned coastal cell to the capital) per living nation,
    /// cached until borders or cities change.
    private var portCellCache: [Int] = []
    private var portCacheDirty: Bool = true
    /// Connected landmass id of every grid cell (-1 for ocean), cached for the
    /// world. Nations on the same landmass trade overland without a shared border.
    private var landComponentCache: [Int] = []
    /// Cached grid cells of resource deposits (for expansion attraction).
    private struct DepositPoint {
        var index: Int
        var cell: Int
        var r: Int
        var c: Int
        var type: ResourceType
        var concentration: Double
    }
    private var depositPointsCache: [DepositPoint] = []
    private var depositPointsDirty: Bool = true
    /// Day on which territory outside city reach was last trimmed.
    private var lastCityBoundsDay: Double = -Double.greatestFiniteMagnitude
    /// Manufacturing simulation pacing and last-step balances (per day).
    private var pendingManufacturingDays: Double = 0
    private var lastManufacturingBalance: [Double] = []
    private var lastResourceTradeBalance: [Double] = []
    private var lastGoldMiningIncome: [Double] = []
    private var manufacturingInputDemand: [Double] = []
    private var lastSupplyRatios: [Double] = []
    /// Daily value of resource + farming/fishing production and manufacturing
    /// output per nation, folded into annual GDP.
    private var lastResourceProductionValue: [Double] = []
    private var lastManufacturingProductionValue: [Double] = []
    /// Nations currently driven by the AI layer: they make their own war
    /// decisions (automatic border war declarations skip them), and AI decisions
    /// can pause their town founding. Transient — set by the controller.
    var aiControlled: Set<UUID> = []
    var aiPausedCityFounding: Set<UUID> = []
    private(set) var owners: [Int16] = []
    private(set) var revision: Int = 0

    private var baseFarm: [Float] = []
    /// Food potential of each cell: crops (rainfed or river-watered, reduced by
    /// altitude and barred in deserts without a river), grazing (limited by frost
    /// and altitude) and fishing (sea coasts and rivers).
    private var cropBase: [Float] = []
    private var pastureBase: [Float] = []
    private var fishBase: [Float] = []
    private var landFood: [Float] = []
    private var habitable: [Bool] = []
    private var rng = SplitMix64(seed: 1)
    private var pendingSpatialDays: Double = 0
    private var elapsedDays: Double = 0
    private var worldLoaded = false
    private let cellLat = 180.0 / Double(CivilizationSimulation.H)
    private let cellLon = 360.0 / Double(CivilizationSimulation.W)

    private static let cropNames: [String] = [
        "Wheat", "Barley", "Oats", "Rye", "Millet", "Sorghum", "Rice", "Lentils", "Peas",
        "Chickpeas", "Flax", "Olives", "Grapes", "Dates", "Figs", "Turnips", "Potatoes",
        "Maize", "Bananas", "Taro", "Sugarcane", "Pastoral Herding", "Soybeans", "Vegetables",
        "Fishing"
    ]

    private static let nationRoots: [String] = [
        "Akkad", "Amur", "Anshan", "Assur", "Athens", "Axum", "Bactria", "Babylon", "Byblos", "Caledon",
        "Carthage", "Chavin", "Colchis", "Crete", "Cyrene", "Dacia", "Dilmun", "Ebla", "Elam", "Eridu",
        "Etruria", "Funan", "Ganges", "Goguryeo", "Harappa", "Hatti", "Hibernia", "Illyria", "Jomon", "Kalinga",
        "Kemet", "Kerma", "Kish", "Knossos", "Kush", "Lagash", "Latium", "Lydia", "Magadha", "Mari",
        "Media", "Minoa", "Mitanni", "Mohenjo", "Mycenae", "Napata", "Nippur", "Nok", "Nubia", "Olmec",
        "Oxus", "Parthia", "Persia", "Pictland", "Punt", "Qatna", "Sabaea", "Sarmatia", "Scythia", "Shang",
        "Sogdia", "Sumer", "Tartessos", "Thebes", "Thrace", "Tibet", "Troy", "Ur", "Uratu", "Uruk",
        "Vedic", "Yayoi", "Zhou", "Ziggurat", "Aurelia", "Borealis", "Cythera", "Elysia", "Halcyon", "Nerida",
        "Orinth", "Pelagia", "Solara", "Thalassa", "Vesperia", "Zephyra"
    ]

    private static let nationSuffixes: [String] = [
        "Realm", "Kingdom", "Dominion", "Confederacy", "League", "Chiefdom", "Hegemony", "Commonwealth"
    ]

    private static let cityRoots: [String] = [
        "Ur", "Uruk", "Lagash", "Nippur", "Kish", "Eridu", "Babylon", "Nineveh", "Assur", "Mari",
        "Ebla", "Ugarit", "Byblos", "Tyre", "Sidon", "Jericho", "Damascus", "Memphis", "Thebes", "Abydos",
        "Kerma", "Napata", "Meroe", "Axum", "Mohenjo", "Harappa", "Anyang", "Yinxu", "Knossos", "Phaistos",
        "Mycenae", "Tiryns", "Troy", "Hattusa", "Athens", "Sparta", "Corinth", "Miletus", "Ephesus", "Sardis",
        "Susa", "Persepolis", "Ecbatana", "Bactra", "Samarkand", "Merv", "Taxila", "Pataliputra", "Varanasi", "Ujjain",
        "Loyang", "Kaifeng", "Chengdu", "Linzi", "Xianyang", "Asuka", "Nara", "Kyoto", "Gyeongju", "Buyeo",
        "Tikal", "Palenque", "Copan", "Teotihuacan", "Monte Alban", "Caral", "Cusco", "Tiwanaku", "Chan Chan", "Quito",
        "Lagos", "Ife", "Benin", "Timbuktu", "Gao", "Kumbi", "Aksum", "Harar", "Mogadishu", "Kilwa",
        "Aden", "Mecca", "Yathrib", "Muscat", "Sanaa", "Petra", "Palmyra", "Antioch", "Alexandria", "Cyrene"
    ]

    private static let cityPrefixes: [String] = ["New ", "Port ", "Fort ", "Upper ", "Lower ", "Old ", "Great ", "Saint "]
    private static let citySuffixes: [String] = ["ford", "burgh", "haven", "field", "stead", "watch", "gate", "bridge", "mouth", "vale", "holm", "crest"]

    init(weather: WeatherSimulation) {
        self.weather = weather
        resetStorage()
    }

    private func resetStorage() {
        owners = [Int16](repeating: -1, count: N)
        baseFarm = [Float](repeating: 0, count: N)
        cropBase = [Float](repeating: 0, count: N)
        pastureBase = [Float](repeating: 0, count: N)
        fishBase = [Float](repeating: 0, count: N)
        landFood = [Float](repeating: 0, count: N)
        habitable = [Bool](repeating: false, count: N)
        nations = []
        cities = []
        wars = []
        warHistory = []
        tradeLinks = []
        resourceDeposits = []
        depositOwnerCache = []
        depositOwnersDirty = true
        portCellCache = []
        portCacheDirty = true
        landComponentCache = []
        pendingManufacturingDays = 0
        lastManufacturingBalance = []
        lastResourceTradeBalance = []
        lastGoldMiningIncome = []
        manufacturingInputDemand = []
        lastSupplyRatios = []
        lastResourceProductionValue = []
        lastManufacturingProductionValue = []
        depositPointsCache = []
        depositPointsDirty = true
        aiControlled = []
        aiPausedCityFounding = []
        pendingSpatialDays = 0
        elapsedDays = 0
        worldLoaded = false
    }

    /// Resets the civilisation layer for a newly loaded world.
    func reset(terrain: TerrainData) {
        resetStorage()
        rng = SplitMix64(seed: terrain.seed ^ 0xC1A1_1A2B_3C4D_5E6F)
        if let w = weather {
            computeBaseFarm(weather: w)
        }
        worldLoaded = true
        revision += 1
    }

    /// Gives the civilisation layer the map's current resource deposits (auto-seeded
    /// or hand-placed). Called after reset/restore and whenever the player places one.
    func setResourceDeposits(_ deposits: [ResourceDeposit]) {
        resourceDeposits = deposits
        depositOwnersDirty = true
        depositPointsDirty = true
        if worldLoaded && !nations.isEmpty { refreshResourceBonuses() }
    }

    /// Classifies every cell for the civilisation layer: whether people can live
    /// there and what the land can feed them. Location, climate and altitude all
    /// matter: a desert can only be farmed along a river and otherwise relies on
    /// herding and (near a sea) fishing; frost lands can farm hardy crops but
    /// keep few animals; high ground is cold and thin for both.
    private func computeBaseFarm(weather w: WeatherSimulation) {
        for i in 0..<N {
            let bio = Biome(rawValue: w.biome[i]) ?? .ocean
            if w.ocean[i] > 0.5 || bio == .ocean || bio == .seaIce {
                habitable[i] = false
                baseFarm[i] = 0
                cropBase[i] = 0; pastureBase[i] = 0; fishBase[i] = 0; landFood[i] = 0
                continue
            }
            let base: Float
            switch bio {
            case .grassland: base = 0.95
            case .temperateForest: base = 0.70
            case .savanna: base = 0.78
            case .rainforest: base = 0.55
            case .desert: base = 0.14
            case .tundra: base = 0.28
            case .borealForest: base = 0.38
            case .alpine: base = 0.18
            case .iceCap: base = 0.04
            default: base = 0.0
            }
            let moist = w.moisture[i]
            let river = w.river[i]
            let elev = clampf(w.elevation[i], 0, 1)
            // River valleys are settled and farmed even in desert and mountain country.
            var effective = base
            if river > 0.25 && bio != .iceCap {
                effective = max(effective, bio == .alpine ? 0.32 : 0.62)
            }
            habitable[i] = true
            baseFarm[i] = effective * (0.62 + 0.38 * moist) * (1.0 + 0.45 * river)

            // Altitude: thin air, steep slopes and a short growing season cut
            // crops more than grazing (which reaches high summer pastures).
            let cropAlt = clampf(1.15 - max(0, elev - 0.25) * 0.9, 0.30, 1.0)
            let pastureAlt = clampf(1.15 - max(0, elev - 0.40) * 0.7, 0.35, 1.0)

            // Farming: rainfed where the climate allows; in the desert only a
            // river valley can be farmed. Frost lands can grow hardy crops.
            let desertNoRiver = (bio == .desert && river <= 0.25)
            let crop = desertNoRiver ? 0 : baseFarm[i] * 0.50 * cropAlt

            // Animal husbandry: the mainstay of deserts and steppe, modest in
            // forests, and much limited by frost and high mountains.
            let pBiome: Float
            switch bio {
            case .grassland: pBiome = 0.15
            case .savanna: pBiome = 0.15
            case .desert: pBiome = 0.28
            case .temperateForest: pBiome = 0.09
            case .rainforest: pBiome = 0.04
            case .tundra: pBiome = 0.028          // frost: herding is limited
            case .borealForest: pBiome = 0.045
            case .alpine: pBiome = 0.06
            case .iceCap: pBiome = 0.004
            default: pBiome = 0.0
            }
            let pasture = pBiome * pastureAlt

            // Fishing: a cell next to the sea (any of its eight neighbours) is a
            // fishing coast; rivers give a little inland fishing too. Frozen
            // coasts are scaled down by temperature when food is gathered.
            let r = i / W, c = i % W
            var sea = false
            for dr in -1...1 {
                let rr = r + dr
                if rr < 0 || rr >= H { continue }
                for dc in -1...1 {
                    if dr == 0 && dc == 0 { continue }
                    let cc = ((c + dc) % W + W) % W
                    if w.ocean[rr * W + cc] > 0.5 { sea = true; break }
                }
                if sea { break }
            }
            let fish = (sea ? 0.28 : 0) + 0.04 * river

            cropBase[i] = crop
            pastureBase[i] = pasture
            fishBase[i] = fish
            landFood[i] = crop + pasture + fish
        }
    }

    // MARK: Snapshot

    func makeSnapshot() -> CivSnapshot {
        let data = owners.withUnsafeBufferPointer { Data(buffer: $0) }
        return CivSnapshot(
            elapsedDays: elapsedDays,
            nations: nations,
            cities: cities,
            wars: wars,
            tradeLinks: tradeLinks,
            owners: data,
            rngState: rng.state,
            pendingSpatialDays: pendingSpatialDays,
            revision: revision,
            warHistory: warHistory,
            faiths: faiths
        )
    }

    @discardableResult
    func restore(snapshot: CivSnapshot, terrain: TerrainData) -> Bool {
        guard snapshot.owners.count == N * MemoryLayout<Int16>.size else { return false }
        resetStorage()
        rng = SplitMix64(seed: terrain.seed ^ 0xC1A1_1A2B_3C4D_5E6F)
        if let w = weather { computeBaseFarm(weather: w) }
        let arr = snapshot.owners.withUnsafeBytes { raw in Array(raw.bindMemory(to: Int16.self)) }
        owners = arr
        nations = snapshot.nations
        // Older save files predate newer technology effects (such as communication);
        // rebuild every founded nation's bonuses from the technologies it knows.
        for i in nations.indices {
            // Saves from before Taxation: every nation taxed its people then. Those
            // with two cities or more carry on; the others have yet to learn it.
            let old = nations[i].researched.count
            nations[i].cityTally = snapshot.cities.filter { $0.ownerIndex == i }.count
            guard old < TechTree.count else { continue }
            nations[i].researched += [Bool](repeating: false, count: TechTree.count - old)
            nations[i].invested += [Float](repeating: 0, count: max(0, TechTree.count - nations[i].invested.count))
            if nations[i].isFounded, nations[i].cityTally! >= 2 { nations[i].researched[TechTree.taxation] = true }
        }
        for i in nations.indices where nations[i].isFounded {
            recomputeBonuses(for: &nations[i])
            var n = nations[i]
            activateGiftedTechnologies(&n)
            n.schools = Self.schoolsCount(for: n)
            n.universities = Self.universitiesCount(for: n)
            n.literacyRate = Self.literacy(for: n, schools: n.schools, universities: n.universities)
            n.shippingLevel = Self.shippingLevel(forResearched: n.researched)
            nations[i] = n
        }
        cities = snapshot.cities
        for ci in cities.indices where cities[ci].facilities == nil {
            cities[ci].facilities = CityFacilities()
        }
        wars = snapshot.wars
        warHistory = snapshot.warHistory ?? []
        faiths = snapshot.faiths ?? []; faithDay = nil
        tradeLinks = snapshot.tradeLinks ?? []
        for i in tradeLinks.indices {
            tradeLinks[i].a = min(tradeLinks[i].a, tradeLinks[i].b)
            tradeLinks[i].b = max(tradeLinks[i].a, tradeLinks[i].b)
        }
        rng.state = snapshot.rngState
        elapsedDays = snapshot.elapsedDays ?? 0
        pendingSpatialDays = snapshot.pendingSpatialDays
        revision = max(revision + 1, snapshot.revision)
        worldLoaded = true
        // Borders only exist around cities: immediately give back any old
        // far-flung territory that lies outside every city's reach.
        enforceCityBounds()
        updateLeaders()      // saves from before cities had leaders
        updateHouses()
        updateFaiths()
        lastCityBoundsDay = elapsedDays
        for i in nations.indices where nations[i].isFounded {
            refreshNationFacilities(index: i)
        }
        if let w = weather { computeFoodSummaries(weather: w, onlyNation: nil) }
        return true
    }

    /// Rebuilds a nation's accumulated technology bonuses from its researched list.
    private func recomputeBonuses(for n: inout Nation) {
        var b = TechEffects()
        var count = 0
        var agri = 0
        var era = 0
        for t in TechTree.technologies where t.index < n.researched.count && n.researched[t.index] {
            b.add(t.effects)
            count += 1
            if t.category == .agriculture { agri += 1 }
            era = max(era, t.era)
        }
        n.bonuses = b
        n.researchedCount = count
        n.agriTech = agri
        n.era = max(n.era, era)
    }

    /// Living nation that owns the territory at a geographic point, if any.
    func nationOwner(atLat lat: Double, lon: Double) -> Int? {
        guard worldLoaded else { return nil }
        let idx = indexFor(lat: lat, lon: lon)
        let o = Int(owners[idx])
        guard o >= 0, o < nations.count, nations[o].isFounded, nations[o].isAlive else { return nil }
        return o
    }

    // MARK: Helpers

    private func indexFor(lat: Double, lon: Double) -> Int {
        let r = min(max(Int((90.0 - lat) / cellLat), 0), H - 1)
        var x = (lon + 180.0).truncatingRemainder(dividingBy: 360.0)
        if x < 0 { x += 360.0 }
        let c = min(max(Int(x / cellLon), 0), W - 1)
        return r * W + c
    }

    private func cellCenter(_ idx: Int) -> (lat: Double, lon: Double) {
        let r = idx / W
        let c = idx % W
        return (90.0 - (Double(r) + 0.5) * cellLat, -180.0 + (Double(c) + 0.5) * cellLon)
    }

    private func wrapLonDeg(_ d: Double) -> Double {
        var x = d.truncatingRemainder(dividingBy: 360.0)
        if x > 180 { x -= 360 }
        if x < -180 { x += 360 }
        return x
    }

    private func civDay() -> Double {
        elapsedDays
    }

    /// Calendar year as a number, negative for BC.
    private func civYear() -> Double { elapsedDays / 365.2425 - 3000.0 }

    /// Civil days elapsed since the 3000 BC start.
    var elapsedDayCount: Double { elapsedDays }

    func yearString(forDay day: Double) -> String {
        let displayYear = 3000 - Int(floor(max(0, day) / 365.2425))
        if displayYear > 0 { return "\(displayYear) BC" }
        return "\(1 - displayYear) AD"
    }

    var currentYearString: String { yearString(forDay: civDay()) }

    private func neighborIndices(_ idx: Int) -> [Int] {
        let r = idx / W
        let c = idx % W
        var out: [Int] = []
        out.reserveCapacity(4)
        out.append(r * W + (c == 0 ? W - 1 : c - 1))
        out.append(r * W + (c == W - 1 ? 0 : c + 1))
        if r > 0 { out.append((r - 1) * W + c) }
        if r < H - 1 { out.append((r + 1) * W + c) }
        return out
    }

    private func clampResearch(_ v: Double, _ hi: Double = 12) -> Double { clampd(v, 0, hi) }

    // MARK: Random creation & names

    private func uniqueNationName(_ base: String) -> String {
        let existing = Set(nations.map { $0.name.lowercased() })
        if !existing.contains(base.lowercased()) { return base }
        var k = 2
        while existing.contains("\(base) \(k)") { k += 1 }
        return "\(base) \(k)"
    }

    private func uniqueCityName() -> String {
        let existing = Set(cities.map { $0.name.lowercased() })
        for _ in 0..<80 {
            let base = CivilizationSimulation.cityRoots[rng.int(CivilizationSimulation.cityRoots.count)]
            let candidate: String
            if rng.nextFloat() < 0.22 {
                candidate = CivilizationSimulation.cityPrefixes[rng.int(CivilizationSimulation.cityPrefixes.count)] + base
            } else {
                candidate = base
            }
            if !existing.contains(candidate.lowercased()) { return candidate }
        }
        var n = 2
        while true {
            let base = CivilizationSimulation.cityRoots[rng.int(CivilizationSimulation.cityRoots.count)]
            let candidate = base + " " + CivilizationSimulation.citySuffixes[rng.int(CivilizationSimulation.citySuffixes.count)] + (n > 2 ? " \(n)" : "")
            if !existing.contains(candidate.lowercased()) { return candidate }
            n += 1
        }
    }

    private func randomGovernment() -> GovernmentType {
        let weighted: [(GovernmentType, Int)] = [
            (.tribalCouncil, 5), (.chiefdom, 5), (.monarchy, 4), (.theocracy, 3),
            (.merchantRepublic, 2), (.oligarchy, 2), (.feudalRealm, 2), (.bureaucracy, 2),
            (.republic, 2), (.technocracy, 1)
        ]
        let total = weighted.reduce(0) { $0 + $1.1 }
        var pick = rng.int(total)
        for (g, w) in weighted {
            if pick < w { return g }
            pick -= w
        }
        return .chiefdom
    }

    private func randomAttributes() -> NationAttributes {
        func r() -> Double { Double(clampf(rng.range(0.28, 0.88), 0, 1)) }
        return NationAttributes(hardWork: r(), intelligence: r(), strength: r(), creativity: r(), discipline: r(), cooperation: r(), aggression: Double(rng.range(0.22, 0.8)), fertility: r())
    }

    private func makeNation(name: String, color: NationColor, attributes: NationAttributes, government: GovernmentType) -> Nation {
        var n = Nation(name: name, color: color, attributes: attributes, government: government)
        for idx in TechTree.startingTechIndices where idx >= 0 && idx < TechTree.count {
            n.researched[idx] = true
            n.researchedCount += 1
            n.bonuses.add(TechTree.technologies[idx].effects)
            if TechTree.technologies[idx].category == .agriculture { n.agriTech += 1 }
        }
        n.agriTech = max(n.agriTech, 1)
        n.currentTech = autoPickAvailable(&n)
        n.era = 0
        n.happiness = 58
        n.stability = 58
        return n
    }

    /// Creates a new, unplaced nation with a random identity. The player selects
    /// it and clicks the globe to choose where to found it.
    @discardableResult
    func createRandomNation() -> Nation {
        let rootIndex = rng.int(CivilizationSimulation.nationRoots.count)
        let root = CivilizationSimulation.nationRoots[rootIndex]
        let suffix = CivilizationSimulation.nationSuffixes[rng.int(CivilizationSimulation.nationSuffixes.count)]
        let baseName: String
        if rng.nextFloat() < 0.45 {
            baseName = root
        } else {
            baseName = "\(root) \(suffix)"
        }
        let name = uniqueNationName(baseName)
        // Prefer a colour not already used by any existing or draft nation; only
        // fall back to the whole palette if every colour is taken.
        let usedColors = Set(nations.filter { $0.isFounded || $0.isDraft }.map { $0.color })
        let unused = nationPalette.filter { !usedColors.contains($0) }
        let choices = unused.isEmpty ? nationPalette : unused
        let color = choices[rng.int(choices.count)]
        let gov = randomGovernment()
        let attrs = randomAttributes()
        let n = makeNation(name: name, color: color, attributes: attrs, government: gov)
        nations.append(n)
        revision += 1
        return n
    }

    // MARK: Land / founding

    func snapToUnownedLand(lat: Double, lon: Double) -> NationDraftLocation? {
        guard worldLoaded, let w = weather else { return nil }
        let r0 = min(max(Int((90.0 - lat) / cellLat), 0), H - 1)
        var c0 = Int((lon + 180.0) / cellLon)
        c0 = ((c0 % W) + W) % W
        let cosLat = max(cosf(Float(lat) * .pi / 180), 0.15)
        var best: (score: Float, r: Int, c: Int)? = nil
        let maxRing = 16
        for ring in 0...maxRing {
            for dr in -ring...ring {
                let r = r0 + dr
                if r < 0 || r >= H { continue }
                let span = ring
                for dc in -span...span {
                    if abs(dr) != ring && abs(dc) != ring { continue }
                    let c = ((c0 + dc) % W + W) % W
                    let idx = r * W + c
                    if !habitable[idx] || owners[idx] >= 0 { continue }
                    let cLat = 90.0 - (Float(r) + 0.5) * Float(cellLat)
                    let cLon = -180.0 + (Float(c) + 0.5) * Float(cellLon)
                    let dx = wrapLonDeg(Double(cLon) - lon) * Double(cosLat)
                    let dy = Double(cLat) - lat
                    let dist = sqrt(dx * dx + dy * dy)
                    let score = Float(dist) - baseFarm[idx] * 0.6
                    if best == nil || score < best!.score {
                        best = (score, r, c)
                    }
                }
            }
            if let b = best, Float(ring) > 1.5 {
                let _ = b
                break
            }
        }
        guard let hit = best else { return nil }
        let idx = hit.r * W + hit.c
        let center = cellCenter(idx)
        let summary = landSummary(cellIndex: idx, w: w)
        return NationDraftLocation(cellIndex: idx, lat: center.lat, lon: center.lon, landSummary: summary.0, farmRating: summary.1)
    }

    private func landSummary(cellIndex idx: Int, w: WeatherSimulation) -> (String, String) {
        let bio = Biome(rawValue: w.biome[idx]) ?? .grassland
        let base = baseFarm[idx]
        let rating: String
        if base >= 0.65 { rating = "Fertile land" }
        else if base >= 0.45 { rating = "Good farmland" }
        else if base >= 0.28 { rating = "Modest farmland" }
        else if base >= 0.12 { rating = "Poor farmland" }
        else { rating = "Barren land" }
        return (bio.displayName, rating)
    }

    @discardableResult
    func foundNation(nationID: UUID, name rawName: String, color: NationColor, government: GovernmentType, attributes: NationAttributes, location: NationDraftLocation) -> Bool {
        guard worldLoaded, let w = weather, let idx = nations.firstIndex(where: { $0.id == nationID }), nations[idx].isDraft else { return false }
        let cell = location.cellIndex
        guard cell >= 0, cell < N, habitable[cell], owners[cell] < 0 else { return false }
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        var n = nations[idx]
        n.name = trimmed.isEmpty ? n.name : trimmed
        n.color = color
        n.government = government
        n.attributes = attributes
        n.isFounded = true
        n.isAlive = true
        let day = civDay()
        n.foundedDay = day
        n.treasury = 0
        n.cityTally = 1
        n.cityFoundBudget = 0
        n.expansionBudget = 0

        let cityName = uniqueCityName()
        let center = cellCenter(cell)
        var pop = 190.0 + attributes.fertility * 130.0 + attributes.hardWork * 70.0
        if pop.isNaN { pop = 240 }
        // Claim an initial homeland around the capital: a compact 3 × 3 cluster
        // of fields and hamlets, not an empire. Everything beyond it is settled
        // only as the people living nearby grow (see expansion below).
        let capR = cell / W, capC = cell % W
        for rr in max(0, capR - 2)...min(H - 1, capR + 2) {
            for dc in -3...3 {
                let cc = ((capC + dc) % W + W) % W
                let dr = rr - capR
                if Double(dr * dr + dc * dc) > 3.4 { continue }
                let j = rr * W + cc
                if habitable[j] && owners[j] < 0 {
                    owners[j] = Int16(idx)
                    n.territoryCount += 1
                }
            }
        }
        if owners[cell] < 0 { owners[cell] = Int16(idx); n.territoryCount += 1 }
        var capital = City(name: cityName, cellIndex: cell, lat: center.lat, lon: center.lon, ownerIndex: idx, founderIndex: idx, isCapital: true, population: pop, foundedDay: day)
        capital.happiness = 60
        capital.facilities = CityFacilities()
        capital.buildings = buildingsFor(city: &capital, nation: n)
        capital.gdp = cityGDP(pop: pop, nation: n)
        capital.crimeRate = cityCrimeRate(capital, n)
        cities.append(capital)
        defer { updateLeaders(); updateFaiths() }
        n.capitalCityID = capital.id
        n.citiesFounded = 1
        n.population = pop
        n.schools = 0
        n.colleges = 0
        n.universities = 0
        n.facilityFunding = 1.0
        n.literacyRate = Self.literacy(for: n, schools: 0, universities: 0, colleges: 0)
        nations[idx] = n
        refreshNationFacilities(index: idx)
        recomputeDerived(weather: w)
        computeFoodSummaries(weather: w, onlyNation: idx)
        revision += 1
        return true
    }

    // MARK: Tech / attributes helpers

    /// The available technology that would be finished soonest: the cheapest one
    /// once the slowdown for being ahead of its time is counted.
    private func autoPickAvailable(_ nation: inout Nation) -> Int? {
        // What God told them to find out comes first, with everything it rests on.
        if let goal = nation.decrees?.last(where: { $0.kind == .goal })?.tech, let next = TechTree.chain(to: goal).first(where: { techIsAvailable(nation, index: $0) }) { return next }
        var best: Int? = nil
        var bestCost = Double.greatestFiniteMagnitude
        let year = civYear()
        for tech in TechTree.technologies {
            if nation.researched[tech.index] { continue }
            guard TechTree.isReady(tech, for: nation) else { continue }
            let cost = tech.cost * TechTree.leadSlowdown(for: tech, year: year)
            if cost < bestCost {
                bestCost = cost
                best = tech.index
            }
        }
        return best
    }

    func techIsAvailable(_ nation: Nation, index: Int) -> Bool {
        guard index >= 0, index < TechTree.count, !nation.researched[index] else { return false }
        return TechTree.isReady(TechTree.technologies[index], for: nation)
    }

    enum ResearchSelectionResult {
        case started(String)
        case message(String)
    }

    func selectResearch(nationID: UUID, techIndex: Int) -> ResearchSelectionResult {
        guard let idx = nations.firstIndex(where: { $0.id == nationID }), nations[idx].isFounded, nations[idx].isAlive else {
            return .message("Select a living nation first.")
        }
        guard let tech = TechTree.tech(techIndex) else { return .message("Unknown technology.") }
        if nations[idx].researched[techIndex] {
            return .message("\(tech.name) is already researched.")
        }
        let missing = TechTree.missing(for: tech, nations[idx])
        if let g = nations[idx].gifted, g.contains(techIndex) {
            return .message("\(tech.name) was granted for free — it unlocks instantly once its prerequisites are known" + (missing.isEmpty ? "." : ": " + missing.prefix(3).joined(separator: ", ") + (missing.count > 3 ? "…" : "")))
        }
        if !missing.isEmpty {
            return .message("Requires: " + missing.prefix(2).joined(separator: ", "))
        }
        nations[idx].currentTech = techIndex
        revision += 1
        return .started("Researching \(tech.name) — \(String(format: "%.1f", Double(nations[idx].invested[techIndex])))/\(String(format: "%.0f", tech.cost)) RP")
    }

    // MARK: Free technology grants

    /// True when a technology has been granted to a nation for free and is still
    /// waiting for its prerequisites.
    func isGiftedPending(_ nation: Nation, techIndex: Int) -> Bool {
        guard techIndex >= 0, techIndex < TechTree.count else { return false }
        return !nation.researched[techIndex] && (nation.gifted?.contains(techIndex) ?? false)
    }

    /// Instantly activates every granted technology whose prerequisites are now
    /// all known. Called when a grant is made and whenever research completes;
    /// chained grants (A unlocks B) cascade in the same call.
    private func activateGiftedTechnologies(_ n: inout Nation) {
        var guardCount = 0
        var changed = false
        while guardCount < TechTree.count {
            guardCount += 1
            guard let gifted = n.gifted, !gifted.isEmpty else { break }
            var activated = false
            for idx in gifted.sorted() {
                guard idx >= 0, idx < TechTree.count, !n.researched[idx] else { continue }
                let tech = TechTree.technologies[idx]
                if TechTree.isReady(tech, for: n) {
                    n.researched[idx] = true
                    n.invested[idx] = Float(tech.cost)
                    n.researchedCount += 1
                    n.bonuses.add(tech.effects)
                    if tech.category == .agriculture { n.agriTech += 1 }
                    n.era = max(n.era, tech.era)
                    if n.currentTech == idx { n.currentTech = nil }
                    changed = true
                    activated = true
                }
            }
            // Drop the technologies that are now known from the pending grant list.
            n.gifted = gifted.filter { !n.researched[$0] }
            if activated, n.currentTech == nil { n.currentTech = autoPickAvailable(&n) }
            if !activated { break }
        }
        if changed { revision += 1 }
    }

    enum GrantResult {
        case grantedActive(String)
        case grantedPending(String)
        case message(String)
    }

    /// Gives a nation a technology for free. If every prerequisite is already
    /// known (including by earlier grants) it takes effect immediately; otherwise
    /// it waits — listed as granted — and activates the instant its prerequisite
    /// chain is complete.
    func grantTechnology(nationID: UUID, techIndex: Int) -> GrantResult {
        guard let idx = nations.firstIndex(where: { $0.id == nationID }), nations[idx].isFounded, nations[idx].isAlive else {
            return .message("Select a living nation first.")
        }
        guard let tech = TechTree.tech(techIndex) else { return .message("Unknown technology.") }
        if nations[idx].researched[techIndex] { return .message("\(tech.name) is already known.") }
        var n = nations[idx]
        var gifted = n.gifted ?? []
        if !gifted.contains(techIndex) { gifted.append(techIndex) }
        n.gifted = gifted
        activateGiftedTechnologies(&n)
        nations[idx] = n
        revision += 1
        if n.researched[techIndex] {
            return .grantedActive("\(tech.name) granted to \(n.name) — active immediately.")
        }
        let missing = TechTree.missing(for: tech, n)
        return .grantedPending("\(tech.name) granted to \(n.name) — it will activate automatically once its prerequisites are known (" + missing.prefix(3).joined(separator: ", ") + (missing.count > 3 ? "…" : "") + ").")
    }

    /// Gives a nation a technology together with every technology it rests on, all known at once.
    /// Taxation may be among them: a people of one city then knows it, but still has no treasury
    /// until it holds a second (`Nation.hasTreasury`).
    func grantChain(nationID: UUID, techIndex: Int) -> GrantResult {
        guard let idx = nations.firstIndex(where: { $0.id == nationID }), nations[idx].isFounded, nations[idx].isAlive else {
            return .message("Select a living nation first.")
        }
        guard let tech = TechTree.tech(techIndex) else { return .message("Unknown technology.") }
        if nations[idx].researched[techIndex] { return .message("\(tech.name) is already known.") }
        var n = nations[idx]
        let new = TechTree.chain(to: techIndex).filter { !n.researched[$0] }
        for i in new {
            let t = TechTree.technologies[i]
            n.researched[i] = true
            n.invested[i] = Float(t.cost)
            n.researchedCount += 1
            n.bonuses.add(t.effects)
            if t.category == .agriculture { n.agriTech += 1 }
            n.era = max(n.era, t.era)
        }
        n.gifted = n.gifted?.filter { !n.researched[$0] }
        if let c = n.currentTech, n.researched[c] { n.currentTech = nil }
        activateGiftedTechnologies(&n)      // earlier gifts that were waiting for one of these
        if n.currentTech == nil { n.currentTech = autoPickAvailable(&n) }
        n.shippingLevel = Self.shippingLevel(forResearched: n.researched)
        nations[idx] = n
        revision += 1
        let before = new.count - 1
        return .grantedActive("\(tech.name) granted to \(n.name)" + (before == 0 ? "" : " with the \(before) \(before == 1 ? "technology" : "technologies") it rests on") + " — active immediately.")
    }

    /// Base research output (RP/day) of a founding-sized people of 300 with oral
    /// tradition, average talent and no bonuses; everything else scales from here.
    /// Reduced from the original 0.0031 (and then from 0.00031) so research is
    /// much slower to earn and advances only gradually; the current value is
    /// ~26% slower than 0.00031.
    static let researchBaseRate = 0.00023

    // MARK: Schools, universities and literacy

    /// Baseline (legacy) share of daily GDP each policy category would receive
    /// if the AI had no custom spending policy. Used both as the fallback for
    /// non-AI nations and as the reference for funding multipliers.
    private static func fundingRatio(_ actual: Double?, baseline: Double) -> Double {
        guard let a = actual else { return 1.0 }
        return clampd(a / max(baseline, 0.0002), 0.20, 5.0)
    }

    static func baselineEducationRate(for n: Nation) -> Double {
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        let lit = clampd(n.literacyRate ?? 0.0, 0.0, 1.0)
        return max(0.0003, 0.0004 + 0.0007 * era + 0.0040 * lit)
    }

    static func baselineHealthRate(for n: Nation) -> Double {
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        return max(0.00025, 0.0003 + 0.0006 * era + 0.0010 * min(max(n.bonuses.health, 0.0), 2.5))
    }

    static func baselineCultureRate(for n: Nation) -> Double {
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        return max(0.0008, (0.0015 + 0.0002 * era) * (n.government == .theocracy ? 1.20 : 1.0))
    }

    static func baselineLawRate(for n: Nation, cityCount: Int) -> Double {
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        return max(0.00015, 0.0002 + 0.00004 * era * era + 0.0003 * Double(max(1, cityCount)))
    }

    static func baselineWelfareRate(for n: Nation) -> Double {
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        let lit = clampd(n.literacyRate ?? 0.0, 0.0, 1.0)
        let active = era >= 8.0 ? 0.0012 * (era - 7.0) * (0.6 + 0.4 * lit) : 0.0
        return max(0.0002, active)
    }

    static func baselineScienceRate(for n: Nation) -> Double {
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        return max(0.00015, 0.0002 + 0.0003 * era)
    }

    static func baselineAdministrationRate(for n: Nation, cityCount: Int) -> Double {
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        return max(0.001, 0.0020 + 0.0005 * era + 0.0003 * Double(max(1, cityCount)))
    }

    static func baselineSpendingPolicy(for n: Nation, dailyGDP: Double, cityCount: Int, atWar: Bool) -> SpendingPolicy {
        let army = standingArmy(for: n)
        let cost = standingArmyDailyCost(for: n)
        let warF = atWar ? 1.5 : 1.0
        let milSpend = army * cost * n.government.militaryMult * warF / (1 - armyPurchaseShare)      // keep it, and buy what it needs
        var p = SpendingPolicy()
        p.military = max(0.0004, milSpend / max(dailyGDP, 1e-6))
        p.administration = baselineAdministrationRate(for: n, cityCount: cityCount)
        p.education = baselineEducationRate(for: n)
        p.health = baselineHealthRate(for: n)
        p.culture = baselineCultureRate(for: n)
        p.lawOrder = baselineLawRate(for: n, cityCount: cityCount)
        p.welfare = baselineWelfareRate(for: n)
        p.science = baselineScienceRate(for: n)
        return p
    }

    /// The AI's need-based spending proposal (used when the model does not
    /// specify rates, and as the starting point merged with model choices).
    static func suggestedAISpendingPolicy(for n: Nation, baseline: SpendingPolicy, cityCount: Int, atWar: Bool, avgCrime: Double) -> SpendingPolicy {
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        let lit = clampd(n.literacyRate ?? 0.0, 0.0, 1.0)
        var p = baseline
        // Education: invest more when literacy is low; keep a meaningful floor.
        let eduNeed = 1.0 + max(0.0, 0.75 - lit) * 1.2
        p.education = max(0.0040, p.education * eduNeed)
        // Health / medication: spend more when life expectancy lags the era.
        let targetLife = 30.0 + 4.0 * era
        let life = n.lifeExpectancy ?? targetLife
        let healthNeed = life < targetLife * 0.95 ? 1.45 : (life > targetLife * 1.05 ? 0.90 : 1.0)
        p.health = max(0.0030, p.health * healthNeed)
        // Science: more when behind the era's knowledge.
        let expectedTechs = max(1, Int(era + 1.0) * 40 / 2)
        let scienceNeed = n.researchedCount < expectedTechs ? 1.25 : 1.0
        p.science = max(0.0020, p.science * scienceNeed)
        // Administration, culture, law and welfare: cover urgent needs.
        p.administration = max(0.0030, p.administration)
        let cultureNeed = n.happiness < 55 ? 1.25 : 1.0
        p.culture = max(0.0020, p.culture * cultureNeed)
        let lawNeed = avgCrime > 0.12 ? 1.35 : 1.0
        p.lawOrder = max(0.0015, p.lawOrder * lawNeed)
        let welfareNeed = n.happiness < 55 ? 1.40 : 1.0
        p.welfare = max(era >= 8.0 ? 0.0060 : 0.0005, p.welfare * welfareNeed)
        // Military: keep at least a small force; increase while at war.
        let militaryNeed = atWar ? 1.30 : 1.0
        p.military = max(0.0030, p.military * militaryNeed)
        // Clamp each share to 0…25 % of GDP.
        p.military = clampd(p.military, 0.0, 0.25)
        p.administration = clampd(p.administration, 0.0, 0.25)
        p.education = clampd(p.education, 0.0, 0.25)
        p.health = clampd(p.health, 0.0, 0.25)
        p.culture = clampd(p.culture, 0.0, 0.25)
        p.lawOrder = clampd(p.lawOrder, 0.0, 0.25)
        p.welfare = clampd(p.welfare, 0.0, 0.25)
        p.science = clampd(p.science, 0.0, 0.25)
        return p
    }

    /// Schools a nation has established. One tribal school can serve a founding
    /// band; thereafter roughly one school per ~1,200 people in the Stone Age,
    /// falling to several hundred per school in later eras as administration,
    /// research and public education grow (floor 120 people per school).
    /// Schools actually built and maintained by the nation's cities. Nothing
    /// is created for free: if the treasury has not funded schools, this is 0.
    static func schoolsCount(for n: Nation) -> Int { n.schools ?? 0 }

    /// Universities actually built and maintained by the nation's cities.
    static func universitiesCount(for n: Nation) -> Int { n.universities ?? 0 }

    /// Literacy rate (0…1). Schools (and universities) directly teach literacy:
    /// a Stone Age school still reaches about 20 pupils, so a nation with many
    /// schools never gets 0 % merely because formal communication bonuses are
    /// still small. Knowledge from writing, printing and media multiplies the
    /// result, the people's intelligence scales it, and universities add students.
    static func literacy(for n: Nation, schools: Int? = nil, universities: Int? = nil, colleges: Int? = nil) -> Double {
        let c = max(0.0, n.bonuses.communication)
        let sc = Double(schools ?? (n.schools ?? 0))
        let un = Double(universities ?? (n.universities ?? 0))
        let col = Double(colleges ?? (n.colleges ?? 0))
        let population = max(n.population, 1.0)
        // Even with almost no formal communication bonus, schooling gives basic
        // literacy; a floor of 1.0 in the knowledge term prevents literacy from
        // collapsing to 0 % when schools exist.
        let knowledge = 1.0 - exp(-pow(max(c, 1.0) / 30.0, 1.3))
        let intelF = clampd(0.70 + 0.60 * n.attributes.intelligence, 0.70, 1.30)
        // Each school reaches ~20 pupils in the Stone Age, growing as knowledge
        // advances; each university reaches ~80 students early and more later.
        let pupilsPerSchool = 20.0 + 3.0 * min(c, 60.0)
        let pupilsPerCollege = 60.0 + 3.5 * min(c, 60.0)
        let studentsPerUniversity = 80.0 + 4.0 * min(c, 60.0)
        let coverage = clampd((sc * pupilsPerSchool + col * pupilsPerCollege + un * studentsPerUniversity) / population, 0.0, 1.0)
        let coverageF = 0.45 + 0.55 * coverage
        // Schooling alone contributes literacy even without advanced knowledge;
        // knowledge (writing, printing, media) then amplifies what schools achieve.
        let schooledLiteracy = 0.45 * coverage * intelF
        return clampd(schooledLiteracy + knowledge * intelF * coverageF, 0.0, 0.985)
    }

    /// Research output in research points per day.
    ///
    /// Science is done by people, so output follows population size (diminishing
    /// returns) and growth. Education is the main engine: research rises with the
    /// nation's literacy (built from writing, printing, schools, universities,
    /// communication and the people's intelligence) and with the number of
    /// universities. Creativity fuels research even where few can read, and
    /// intelligence both sharpens scholarship and lifts literacy. Government,
    /// contentment and Research technologies scale the total.
    private func researchRate(_ n: Nation) -> Double {
        let a = n.attributes
        let people = max(n.population, 1.0)
        // Beyond a million people extra numbers add little: half as much again
        // for every tenfold.
        let popFactor = pow(min(people, 1_000_000.0) / 300.0, 0.45)
            * (1.0 + 0.5 * log10(max(people, 1_000_000.0) / 1_000_000.0))
        let growth = n.annualGrowth ?? 0.0
        let growthFactor = 0.78 + 0.22 * clampd(growth / 0.008, 0.0, 1.6)
        let communication = pow(max(1.0, 1.0 + n.bonuses.communication), 0.80)
        let lit = n.literacyRate ?? CivilizationSimulation.literacy(for: n)
        let education = 0.85 + 0.55 * lit
        let unis = Double(n.universities ?? 0)
        let colleges = Double(n.colleges ?? 0)
        let universityFactor = 1.0 + 0.35 * (1.0 - exp(-unis / 5.0)) + 0.12 * (1.0 - exp(-colleges / 4.0))
        let facilityFund = clampd(n.facilityFunding ?? 1.0, 0.25, 1.0)
        let creativity = 0.55 + 0.80 * a.creativity
        let intelligence = 0.85 + 0.30 * a.intelligence
        let happy = 0.70 + 0.35 * clampd(n.happiness / 80.0, 0, 1.3)
        let tech = 1.0 + min(n.bonuses.research, 12.0) * 0.12
        let warPenalty = activeWarIndices(for: n).count > 0 ? 0.80 : 1.0
        let sciFund = CivilizationSimulation.fundingRatio(n.spendingPolicy?.science, baseline: CivilizationSimulation.baselineScienceRate(for: n))
        let scienceMult = clampd(0.75 + 0.25 * sciFund, 0.75, 1.75)
        return CivilizationSimulation.researchBaseRate * popFactor * growthFactor * communication
            * education * universityFactor * creativity * intelligence * n.government.researchMult * happy * tech * warPenalty * scienceMult * facilityFund
    }

    /// Research points per day for a nation index (used by the UI sheets).
    func researchPointsPerDay(forNationIndex index: Int) -> Double {
        guard index >= 0, index < nations.count else { return 0 }
        return nations[index].researchPerDay ?? researchRate(nations[index])
    }

    /// Communication multiplier of a nation: 1 with oral tradition only, rising
    /// with writing, trade, roads, libraries, printing, schools, media, internet.
    func communicationFactor(forNationIndex index: Int) -> Double {
        guard index >= 0, index < nations.count else { return 1 }
        return max(1.0, 1.0 + nations[index].bonuses.communication)
    }

    private func activeWarIndices(for n: Nation) -> [Int] {
        guard let idx = nations.firstIndex(where: { $0.id == n.id }) else { return [] }
        return wars.indices.filter { wars[$0].attacker == idx || wars[$0].defender == idx }
    }

    // MARK: Derived nation stats

    private func computeHappinessTarget(_ n: Nation) -> Double {
        let a = n.attributes
        var h = 48.0
        h += (a.cooperation - 0.5) * 30.0
        h += (a.discipline - 0.5) * 12.0
        h -= (a.aggression - 0.5) * 12.0
        h += n.government.happinessBonus
        h += min(n.bonuses.happiness, 30.0) * 0.8
        h += (clampd(n.foodSecurity, 0.35, 1.25) - 0.82) * 42.0
        h += min(n.tradeStrength ?? 0.0, 2.0) * 2.5
        h -= Double(activeWarIndices(for: n).count) * 9.0
        if n.government == .oligarchy { h -= 3 }
        if n.government == .republic { h += 2 }
        // Policy spending links: health/medication, culture, welfare and law
        // & order raise contentment; life expectancy adds a small lift.
        let eff = n.spendingEffects
        let healthFund = clampd(eff?.health ?? 1.0, 0.2, 5.0)
        let cultureFund = clampd(eff?.culture ?? 1.0, 0.2, 5.0)
        let welfareFund = clampd(eff?.welfare ?? 1.0, 0.2, 5.0)
        let lawFund = clampd(eff?.lawOrder ?? 1.0, 0.2, 5.0)
        h += clampd((healthFund - 1.0) * 10.0, -5.0, 12.0)
        h += clampd((cultureFund - 1.0) * 7.0, -4.0, 9.0)
        h += clampd((welfareFund - 1.0) * 6.0, -3.0, 8.0)
        h += clampd((lawFund - 1.0) * 4.0, -3.0, 5.0)
        h += clampd(((n.lifeExpectancy ?? 50.0) - 50.0) * 0.10, -4.0, 7.0)
        // Quality of life from real facilities: water, power, hospitals, parks,
        // civic buildings and banks. A nation that hoards instead of building
        // them suffers lower contentment.
        let quality = clampd(n.facilityQuality ?? 0.0, 0.0, 1.0)
        h += clampd((quality - 0.40) * 20.0, -10.0, 10.0)
        return clampd(h, 4, 98)
    }

    private func computeStabilityTarget(_ n: Nation) -> Double {
        let a = n.attributes
        var s = 46.0
        s += a.discipline * 16.0
        s += n.government.stabilityBonus
        s += min(n.bonuses.stability, 25.0) * 0.8
        s += min(n.bonuses.administration, 20.0) * 0.45
        s += (clampd(n.foodSecurity, 0.35, 1.2) - 0.8) * 22.0
        s -= Double(activeWarIndices(for: n).count) * 6.0
        let eff = n.spendingEffects
        let adminFund = clampd(eff?.administration ?? 1.0, 0.2, 5.0)
        let lawFund = clampd(eff?.lawOrder ?? 1.0, 0.2, 5.0)
        let welfareFund = clampd(eff?.welfare ?? 1.0, 0.2, 5.0)
        s += clampd((adminFund - 1.0) * 6.0, -4.0, 8.0)
        s += clampd((lawFund - 1.0) * 5.0, -3.0, 6.0)
        s += clampd((welfareFund - 1.0) * 4.0, -2.0, 5.0)
        return clampd(s, 5, 98)
    }

    /// Crime rate of a city (fraction 0…1): driven by crowding, discontent,
    /// instability, lack of discipline and poverty, tempered by the rule of law
    /// and the institutions of later eras and by the government.
    private func cityCrimeRate(_ c: City, _ n: Nation) -> Double {
        let cap = cityPopulationCap(n, city: c)
        let crowd = clampd(c.population / max(cap, 40.0), 0.0, 1.4)
        let discontent = clampd(1.0 - c.happiness / 100.0, 0.0, 1.0)
        let unrest = clampd(1.0 - n.stability / 100.0, 0.0, 1.0)
        let indiscipline = clampd(1.0 - n.attributes.discipline, 0.0, 1.0)
        let perCapita = c.population > 1.0 ? cityGDP(pop: c.population, nation: n) / c.population / 365.2425 : 0.0
        let poverty = clampd(1.30 - 0.32 * perCapita, 0.45, 1.25)
        let order = max(0.25, 1.0 - 0.038 * Double(min(max(n.era, 0), 13)) - 0.012 * min(n.bonuses.stability, 20.0))
        // Law & order spending reduces crime; starving it lets crime rise.
        let lawFund = clampd(n.spendingEffects?.lawOrder ?? 1.0, 0.2, 5.0)
        let lawEnforcement = clampd(1.30 - 0.30 * min(lawFund, 2.5), 0.50, 1.30)
        let raw = (0.030 + 0.070 * crowd + 0.070 * discontent + 0.060 * unrest + 0.050 * indiscipline) * poverty * order * lawEnforcement * n.government.crimeMult
        return clampd(raw, 0.01, 0.60)
    }

    /// The nation's continuous development level: current era plus how far the
    /// people have progressed through that era's 40 technologies (0…1). Used by
    /// the city maps to upgrade buildings gradually around era changes.
    static func developmentLevel(for n: Nation) -> (era: Int, progress: Double, level: Double) {
        let era = min(max(n.era, 0), TechTree.eras.count - 1)
        let perEra = TechCategory.allCases.count * TechTree.tiersPerCategory
        let progress = clampd(Double(n.researchedCount - era * perEra) / Double(perEra), 0.0, 1.0)
        return (era, progress, Double(era) + progress)
    }

    /// Size class of a city's street map from its population when the map is
    /// first generated (2 = hamlet, 7 = metropolis).
    static func mapSizeClass(forPopulation pop: Double) -> Int {
        let s = 2.0 + log10(max(pop, 100.0) / 100.0) * 1.9
        return min(7, max(2, Int(s.rounded())))
    }

    /// Returns the persistent map identity of a city (its seed, map size class
    /// taken from the population when first generated, and the era its core
    /// layout was built in), assigning and storing them on first use. The street
    /// layout is regenerated from these values, so it stays the same on every
    /// visit even as the era and population change.
    func ensureCityMap(id: UUID) -> (seed: UInt64, size: Int, foundingEra: Int, waterKind: Int, waterSide: Int, biome: Biome)? {
        guard let ci = cityIndex(id: id) else { return nil }
        var c = cities[ci]
        var changed = false
        if c.mapSeed == nil {
            // Stable hash of the city's identity (FNV-1a), so old saves get a
            // deterministic map without changing their saved data format.
            var h: UInt64 = 0xcbf2_9ce4_8422_2325
            for b in (c.name + "|" + c.id.uuidString).utf8 {
                h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01b3
            }
            c.mapSeed = h == 0 ? 1 : h
            changed = true
        }
        if c.mapSize == nil {
            c.mapSize = Self.mapSizeClass(forPopulation: c.population)
            changed = true
        }
        if c.mapFoundingEra == nil {
            let era = (c.ownerIndex >= 0 && c.ownerIndex < nations.count) ? nations[c.ownerIndex].era : 0
            let years = max(0.0, (elapsedDays - c.foundedDay) / 365.2425)
            c.mapFoundingEra = max(0, min(era, era - Int(years / 160.0)))
            changed = true
        }
        if changed {
            cities[ci] = c
            revision += 1
        }
        let water = cityWaterInfo(cellIndex: c.cellIndex)
        var biome: Biome = .grassland
        if let w = weather, c.cellIndex >= 0, c.cellIndex < N {
            biome = Biome(rawValue: w.biome[c.cellIndex]) ?? .grassland
        }
        return (c.mapSeed!, c.mapSize!, c.mapFoundingEra!, water.kind, water.side, biome)
    }

    /// Whether a city sits on the sea coast or a river, and on which side of the
    /// map its water lies: side 0 = +Z/south, 1 = +X/east, 2 = -Z/north, 3 = -X/west.
    /// Derived from the terrain field, so it is the same every time the city map
    /// is opened.
    private func cityWaterInfo(cellIndex idx: Int) -> (kind: Int, side: Int) {
        let W = SimConst.W, H = SimConst.H
        guard idx >= 0, idx < N, let w = weather else { return (0, 0) }
        let r = idx / W, c = idx % W
        let dirs: [(dr: Int, dc: Int, side: Int)] = [(1, 0, 0), (0, 1, 1), (-1, 0, 2), (0, -1, 3)]
        // Sea coast: prefer a direct cardinal neighbour, then diagonals.
        var seaSide = -1
        for d in dirs {
            let rr = r + d.dr
            guard rr >= 0, rr < H else { continue }
            let cc = ((c + d.dc) % W + W) % W
            if w.ocean[rr * W + cc] > 0.5 { seaSide = d.side; break }
        }
        if seaSide < 0 {
            for dr in -1...1 {
                for dc in -1...1 where !(dr == 0 && dc == 0) {
                    let rr = r + dr
                    guard rr >= 0, rr < H else { continue }
                    let cc = ((c + dc) % W + W) % W
                    if w.ocean[rr * W + cc] > 0.5 {
                        if abs(dr) >= abs(dc) { seaSide = dr > 0 ? 0 : 2 } else { seaSide = dc > 0 ? 1 : 3 }
                    }
                }
                if seaSide >= 0 { break }
            }
        }
        if seaSide >= 0 { return (2, seaSide) }
        // River: settle on the side where the river is strongest (or where one
        // of the neighbours carries a river).
        if w.river[idx] > 0.2 {
            var best = -1
            var bestV = w.river[idx] * 0.85
            for d in dirs {
                let rr = r + d.dr
                guard rr >= 0, rr < H else { continue }
                let cc = ((c + d.dc) % W + W) % W
                let v = w.river[rr * W + cc]
                if v > bestV { bestV = v; best = d.side }
            }
            return (1, best >= 0 ? best : 0)
        }
        return (0, 0)
    }

    private func cityGDP(pop: Double, nation n: Nation) -> Double {
        let attr = 0.9 + 0.5 * n.attributes.hardWork + 0.35 * n.attributes.intelligence + 0.15 * n.attributes.creativity
        let tech = 1.0 + min(n.bonuses.economy, 8.0) * 0.35
        let happy = 0.72 + 0.34 * clampd(n.happiness / 100.0, 0, 1.1)
        let atWar = activeWarIndices(for: n).count > 0 ? 0.86 : 1.0
        let trade = 1.0 + 0.07 * min(n.tradeStrength ?? 0.0, 2.5)
        let resource = 1.0 + clampd(n.resourceBonus ?? 0.0, 0, 0.45)
        let facilities = clampd(n.facilityProductivity ?? 1.0, 0.65, 1.35)
        // Annual GDP contribution: gross production per year (365.2425 days).
        return pop * attr * tech * n.government.economyMult * happy * atWar * trade * resource * facilities * 365.2425
    }

    private func eraName(for n: Nation) -> String {
        TechTree.eraName(min(max(n.era, 0), TechTree.eras.count - 1))
    }

    func eraTitle(for n: Nation) -> String { eraName(for: n) }

    private func militaryPower(_ n: Nation, index: Int) -> Double {
        guard n.isAlive else { return 0 }
        let a = n.attributes
        let attr = 0.55 + 1.35 * a.strength + 0.75 * a.discipline + 0.55 * a.aggression + 0.25 * a.hardWork
        let tech = 1.0 + min(n.bonuses.military, 6.0) * 0.55
        let gov = n.government.militaryMult
        let econ = 0.55 + 0.45 * clampd(n.gold / max(180 + (n.gdp / 365.2425) * 0.6, 1), 0, 1)
        let morale = 0.6 + 0.4 * clampd(n.happiness / 75.0, 0, 1.2)
        let warCount = wars.filter { $0.attacker == index || $0.defender == index }.count
        let wear = 1.0 / (1.0 + 0.10 * Double(max(0, warCount - 1)))
        return pow(max(n.population, 40), 0.62) * attr * tech * gov * econ * morale * wear * Self.seaAirPowerFactor(n) * Self.armyPowerFactor(n)
    }

    /// Human-paced outward settlement, in regions per day.
    ///
    /// People that must live near a frontier region before a nation can hold and
    /// settle one more. A region is a large tract of land (≈150 km across), so a
    /// small early people only holds the cluster around its capital, and the
    /// frontier advances only as fast as the nearby population actually grows.
    static let peoplePerRegion: Double = 42.0
    /// Neighbourhood radius (in grid cells) within which residents count as
    /// "living nearby" when supporting a frontier region.
    static let regionSupportRadius: Double = 4.0

    /// Radius (in grid cells; one cell is about 150 km) around a city within which
    /// its nation's territory may grow. A small town holds only its own
    /// neighbourhood; as the city's population grows its reach expands slowly, and
    /// technology adds a little administrative reach. The border therefore stays
    /// close to a city instead of wandering hundreds or thousands of kilometres
    /// away: about 1.2 cells (≈180 km) at 300 people, 1.8 at 1,000, 2.25 at 3,000 and
    /// 2.75 at 10,000, capped at 3.2 cells (≈480 km) for a huge metropolis.
    static func cityTerritoryReach(population: Double, nation n: Nation) -> Double {
        let pop = max(population, 60.0)
        let base = 0.90 + 1.05 * log10(pop / 100.0)
        let admin = 0.04 * min(n.bonuses.administration + n.bonuses.expansion, 10.0)
        return clampd(base + admin, 0.85, 3.40)
    }

    /// People of a nation living near a cell, and the number of regions that
    /// nation already holds in the same neighbourhood. Residents of cities within
    /// `regionSupportRadius` cells count in full; people living further away still
    /// count, but less the further they are, so a large capital can sustain the
    /// gradual settling of the land around it while a small people cannot sprawl.
    private func nearbySupport(forNation index: Int, around cell: Int) -> (people: Double, regions: Int) {
        let r = cell / W, c = cell % W
        let rad = Int(Self.regionSupportRadius.rounded(.up))
        let rad2 = Self.regionSupportRadius * Self.regionSupportRadius
        var people = 0.0
        for city in cities where city.ownerIndex == index {
            let cr = city.cellIndex / W, cc = city.cellIndex % W
            var dc = cc - c
            if dc > W / 2 { dc -= W } else if dc < -W / 2 { dc += W }
            let dr = cr - r
            let d2 = Double(dr * dr + dc * dc)
            if d2 <= rad2 {
                people += city.population
            } else {
                let d = sqrt(d2)
                let overshoot = d - Self.regionSupportRadius
                let weight = 1.0 / (1.0 + (overshoot * overshoot) / 9.0)
                people += city.population * weight
            }
        }
        var regions = 0
        for dr in -rad...rad {
            let rr = r + dr
            if rr < 0 || rr >= H { continue }
            for dc in -rad...rad {
                if Double(dr * dr + dc * dc) > rad2 { continue }
                let cc = ((c + dc) % W + W) % W
                if owners[rr * W + cc] == Int16(index) { regions += 1 }
            }
        }
        return (people, regions)
    }

    /// True when the people living around a frontier cell are enough to hold and
    /// settle one more region there (one region per `peoplePerRegion` residents).
    private func hasPopulationSupport(forNation index: Int, region cell: Int) -> Bool {
        let s = nearbySupport(forNation: index, around: cell)
        return s.people >= Self.peoplePerRegion * Double(s.regions + 1)
    }

    /// Expansion pace in regions per day. Nations push their borders outward as
    /// fast as their population can hold and settle the land: there is no
    /// multi-year waiting pace and no growth requirement any more, so every
    /// frontier region the people living nearby can support (see
    /// `hasPopulationSupport`) and that lies within a city's reach is taken up
    /// promptly. Population and city reach are the real limits.
    private func expansionRate(_ n: Nation) -> Double {
        let a = n.attributes
        let drive = 0.85 + 0.35 * a.cooperation + 0.30 * a.hardWork + 0.10 * a.aggression
        let tech = 1.0 + min(n.bonuses.expansion, 3.5) * 0.20
        let food = 0.70 + 0.30 * clampd(n.foodSecurity, 0.2, 1.15)
        let war = activeWarIndices(for: n).count > 0 ? 0.75 : 1.0
        let perDay = drive * n.government.expansionMult * tech * food * war
        return max(0.0, perDay)
    }

    /// Years that pass between a nation founding new cities: a generation-scale
    /// decision driven by fertility, hard work, cooperation, government and
    /// administration/expansion knowledge.
    private func cityFoundingInterval(_ n: Nation) -> Double {
        let a = n.attributes
        let drive = (0.55 + 0.80 * a.fertility) * (0.65 + 0.60 * a.hardWork) * (0.75 + 0.50 * a.cooperation)
        let tech = 1.0 + min(n.bonuses.administration + n.bonuses.expansion, 10.0) * 0.10
        let gov: Double
        switch n.government {
        case .bureaucracy, .technocracy: gov = 1.15
        case .republic, .merchantRepublic, .monarchy: gov = 1.08
        case .tribalCouncil: gov = 1.02
        case .feudalRealm, .theocracy: gov = 0.95
        case .chiefdom, .oligarchy: gov = 1.0
        }
        // Population and treasury, not a long generation timer, now gate new
        // towns: once the people can spare settlers and pay, a town can leave
        // within about a year (fertile, organised peoples slightly faster).
        return 1.0 / max(0.35, drive * tech * gov)
    }

    /// How many people a new non-capital city is allowed to hold when it is
    /// founded: its housing capacity (health, administration and farms) or the
    /// food-supported population, whichever is greater.
    private func newCityAllowedPopulation(for n: Nation, expectedPopulation: Double) -> Double {
        let health = 1.0 + min(n.bonuses.health, 2.5) * 0.55
        let admin = 1.0 + min(n.bonuses.administration, 20.0) * 0.03
        let farmCap = 1.0 + Self.farmYieldPerFarm * Double(max(0, n.farms ?? 0))
        let housing = 600.0 * health * admin * farmCap
        let foodRatio = n.population > 0.01
            ? clampd(n.foodProduction / (n.population * 0.022), 0.0, 3.0)
            : 1.0
        return max(housing, expectedPopulation * foodRatio)
    }

    /// Cost (in gold) of sending out settlers to found one more city. It depends
    /// on the expected population of the new city, how many people the city is
    /// allowed to hold (its housing capacity and food support), the amount of
    /// research the nation has conducted (`1 + 0.006 · technologies known`) and
    /// the age (`1 + 0.30 · era²`): a small Stone Age settlement is cheap, while
    /// a modern city with a large planned capacity and a research-heavy state is
    /// very expensive. Each additional city also raises the cost (`1.22^(cities−1)`).
    private func cityFoundingCost(_ n: Nation, existingCities: Int, expectedPopulation: Double) -> Double {
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        let eraMult = 1.0 + 0.30 * era * era
        let researchMult = 1.0 + 0.006 * Double(max(0, n.researchedCount))
        let allowed = newCityAllowedPopulation(for: n, expectedPopulation: expectedPopulation)
        let base = 50.0 + 4.0 * expectedPopulation + 0.30 * allowed
        return base * pow(1.22, Double(max(0, existingCities - 1))) * eraMult * researchMult
    }

    /// Infrastructure levels unlocked by a nation's researched technologies.
    private struct InfrastructureLevels {
        var footpaths = 0
        var roads = 0
        var water = 0
        var power = 0
        var walls = 0
        var wallsName = ""
    }

    /// Base technology names that unlock city infrastructure upkeep.
    private static let infrastructureBaseNames: [String] = [
        "Maritime Trade", "Compass Routing", "Ship of the Line", "Bessemer Converters", "Alloy Steels",
        "Mechanized Divisions", "Precision Strikes", "Orbital Defense", "Jet Aviation",
        "Trails", "Road Networks", "Paved Highways", "Automobiles", "High-Speed Rail", "Maglev Networks",
        "Aqueducts", "Public Health", "Reinforced Concrete",
        "Coal Power", "Power Grids", "Nuclear Fission", "Solar Power", "Fusion Power",
        "Mudbrick Walls", "Stone Masonry", "Castles", "Star Forts"
    ]

    /// Cached technology indices for each infrastructure base name.
    private static let infrastructureTechIndices: [String: [Int]] = {
        var map: [String: [Int]] = [:]
        for base in infrastructureBaseNames { map[base] = [] }
        for t in TechTree.technologies {
            for base in infrastructureBaseNames where t.name.hasSuffix(base) {
                map[base, default: []].append(t.index)
            }
        }
        return map
    }()

    static func hasBaseTech(_ base: String, researched: [Bool]) -> Bool {
        guard let indices = infrastructureTechIndices[base] else { return false }
        for idx in indices where idx < researched.count && researched[idx] { return true }
        return false
    }
    /// How many of a base technology's four tiers are known.
    static func baseTechTier(_ base: String, researched: [Bool]) -> Int {
        (infrastructureTechIndices[base] ?? []).filter { $0 < researched.count && researched[$0] }.count
    }

    private static func infrastructureLevels(for n: Nation) -> InfrastructureLevels {
        let r = n.researched
        var lv = InfrastructureLevels()
        lv.footpaths = hasBaseTech("Trails", researched: r) ? 1 : 0
        if hasBaseTech("Road Networks", researched: r) { lv.roads = 1 }
        if hasBaseTech("Paved Highways", researched: r) { lv.roads = 2 }
        if hasBaseTech("Automobiles", researched: r) { lv.roads = 3 }
        if hasBaseTech("High-Speed Rail", researched: r) { lv.roads = 4 }
        if hasBaseTech("Maglev Networks", researched: r) { lv.roads = 5 }
        if hasBaseTech("Aqueducts", researched: r) { lv.water = 1 }
        if hasBaseTech("Public Health", researched: r) { lv.water = 2 }
        if hasBaseTech("Reinforced Concrete", researched: r) { lv.water = 3 }
        if hasBaseTech("Coal Power", researched: r) { lv.power = 1 }
        if hasBaseTech("Power Grids", researched: r) { lv.power = 2 }
        if hasBaseTech("Nuclear Fission", researched: r) { lv.power = 3 }
        if hasBaseTech("Solar Power", researched: r) { lv.power = 4 }
        if hasBaseTech("Fusion Power", researched: r) { lv.power = 5 }
        if hasBaseTech("Mudbrick Walls", researched: r) { lv.walls = 1; lv.wallsName = "Mudbrick Walls" }
        if hasBaseTech("Stone Masonry", researched: r) { lv.walls = 2; lv.wallsName = "Stone Walls" }
        if hasBaseTech("Castles", researched: r) { lv.walls = 3; lv.wallsName = "Castle Walls" }
        if hasBaseTech("Star Forts", researched: r) { lv.walls = 4; lv.wallsName = "Star Forts" }
        if hasBaseTech("Reinforced Concrete", researched: r) { lv.walls = 5; lv.wallsName = "Reinforced Concrete Walls" }
        return lv
    }

    // MARK: Public facility construction, upkeep and coverage

    private static func wallsNameForLevel(_ level: Int) -> String? {
        switch level {
        case 1: return "Mudbrick Walls"
        case 2: return "Stone Walls"
        case 3: return "Castle Walls"
        case 4: return "Star Forts"
        case 5: return "Reinforced Concrete Walls"
        default: return nil
        }
    }

    /// Target number/level of each facility for a settlement, given its
    /// population, the nation's era/research, unlocked technologies and the
    /// government's education/health funding priorities. Facilities are only
    /// built when the treasury can pay their capital cost.
    private func desiredFacilityCount(_ kind: FacilityKind, city c: City, nation n: Nation,
                                      levels: InfrastructureLevels, eduFund: Double, healthFund: Double) -> Int {
        let pop = max(c.population, 1.0)
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        let settlement = SettlementClass.classify(pop)
        let admin = min(max(n.bonuses.administration, 0.0), 10.0)
        let research = min(max(n.bonuses.research, 0.0), 12.0)
        // Infrastructure level a settlement of this size can actually use
        // (tiny villages have footpaths and a simple landing, not maglev/fusion).
        let devCap = min(5, max(1, 1 + (c.level - 1) / 2))
        switch kind {
        case .paths:
            return levels.footpaths > 0 ? 1 : 0
        case .roads:
            return settlement == .village ? 0 : min(levels.roads, devCap)
        case .water:
            return min(levels.water, devCap)
        case .power:
            return min(levels.power, devCap)
        case .defenses:
            return min(levels.walls, devCap)
        case .schools:
            let per = max(300.0, 1200.0 / (1.0 + 0.25 * era + 0.12 * admin + 0.08 * research))
            let base = max(1, Int((pop / per).rounded()))
            return max(0, Int((Double(base) * clampd(eduFund, 0.0, 4.0)).rounded()))
        case .colleges:
            guard era >= 3.0 else { return 0 }
            let per = max(3500.0, 9000.0 / (1.0 + 0.45 * era + 0.20 * research + 0.12 * admin))
            let base = Int((pop / per).rounded())
            return max(0, Int((Double(base) * clampd(eduFund, 0.0, 2.5)).rounded()))
        case .universities:
            guard era >= 5.0 else { return 0 }
            let per = max(6000.0, 14000.0 / (1.0 + 0.40 * era + 0.20 * research + 0.12 * admin))
            let base = Int((pop / per).rounded())
            return max(0, Int((Double(base) * clampd(eduFund, 0.0, 2.5)).rounded()))
        case .hospitals:
            guard era >= 4.0 else { return 0 }
            let per = max(450.0, 1600.0 / (1.0 + 0.20 * era + 0.10 * min(max(n.bonuses.health, 0.0), 2.5)))
            let base = Int((pop / per).rounded())
            return max(0, Int((Double(base) * clampd(healthFund, 0.0, 2.5)).rounded()))
        case .parks:
            guard pop >= 600.0 else { return 0 }
            return max(1, Int((pop / 2500.0).rounded()))
        case .banks:
            guard era >= 2.0, settlement != .village else { return 0 }
            let per = max(1500.0, 5000.0 / (1.0 + 0.15 * era + 0.10 * min(max(n.bonuses.economy, 0.0), 4.0)))
            return max(1, Int((pop / per).rounded()))
        case .civic:
            let per = max(1500.0, 4000.0 / (1.0 + 0.15 * era))
            return max(1, Int((pop / per).rounded()))
        case .docks:
            let water = cityWaterInfo(cellIndex: c.cellIndex)
            guard water.kind > 0 else { return 0 }
            switch settlement {
            case .village: return pop >= 140.0 ? 1 : 0
            case .town: return pop >= 500.0 ? min(2, max(1, devCap)) : 0
            default: return min(5, max(1, devCap + (pop > 20000.0 ? 1 : 0)))
            }
        }
    }

    /// Capital cost of building one more unit/level of a facility, paid from
    /// the national treasury.
    private func facilityConstructionCost(_ kind: FacilityKind, city c: City, nation n: Nation,
                                          targetLevel: Int, existing: Int) -> Double {
        let pop = max(c.population, 1.0)
        let dailyGDP = max(c.gdp / 365.2425, 1.0)
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        let eraCost = 1.0 + 0.03 * era
        let countFactor = 1.0 + 0.10 * Double(max(0, existing))
        let base: Double
        switch kind {
        case .paths: base = 8.0 + 0.015 * pop + 0.05 * dailyGDP
        case .roads: base = (15.0 + 0.04 * pop + 0.13 * dailyGDP) * Double(max(1, targetLevel))
        case .water: base = (14.0 + 0.035 * pop + 0.11 * dailyGDP) * Double(max(1, targetLevel))
        case .power: base = (24.0 + 0.06 * pop + 0.22 * dailyGDP) * Double(max(1, targetLevel))
        case .defenses: base = (12.0 + 0.03 * pop + 0.09 * dailyGDP) * Double(max(1, targetLevel))
        case .schools: base = 12.0 + 0.03 * pop + 0.08 * dailyGDP
        case .colleges: base = 26.0 + 0.06 * pop + 0.20 * dailyGDP
        case .universities: base = 45.0 + 0.10 * pop + 0.40 * dailyGDP
        case .hospitals: base = 22.0 + 0.05 * pop + 0.18 * dailyGDP
        case .parks: base = 9.0 + 0.015 * pop + 0.06 * dailyGDP
        case .banks: base = 18.0 + 0.025 * pop + 0.11 * dailyGDP
        case .civic: base = 16.0 + 0.035 * pop + 0.12 * dailyGDP
        case .docks: base = (16.0 + 0.04 * pop + 0.14 * dailyGDP) * Double(max(1, targetLevel))
        }
        return base * eraCost * countFactor
    }

    /// Daily upkeep of the facilities a city has actually built.
    private func cityFacilityUpkeep(c: City, nation n: Nation) -> InfrastructureExpenses {
        let f = c.facilities ?? CityFacilities()
        let pop = max(c.population, 1.0)
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        // Upkeep scales with settlement size and era rather than raw GDP, so a
        // small Stone Age village still feels its school/water bills while a
        // productive modern city can afford a broad network of services.
        let unit = (0.8 + 0.18 * pow(pop, 0.65)) * (1.0 + 0.015 * era)
        var e = InfrastructureExpenses()
        e.footpaths = Double(f.paths) * unit * 0.70
        e.roads = Double(f.roads) * unit * 0.90
        e.waterSupply = Double(f.water) * unit * 0.85
        e.powerPlants = Double(f.power) * unit * 1.10
        e.walls = Double(f.defenses) * unit * 0.80
        e.schools = Double(f.schools) * unit * 1.00
        e.colleges = Double(f.colleges) * unit * 1.20
        e.universities = Double(f.universities) * unit * 1.70
        e.hospitals = Double(f.hospitals) * unit * 1.15
        e.parks = Double(f.parks) * unit * 0.60
        e.banks = Double(f.banks) * unit * 0.70
        e.civic = Double(f.civic) * unit * 0.90
        e.docks = Double(f.docks) * unit * 0.80
        if let v = c.venues { e.venues = v.weight() * VenueBooks.purse(people: pop, era: n.era) }
        return e
    }

    private struct FacilityCoverage {
        var water: Double
        var power: Double
        var roads: Double
        var docks: Double
        var hospitals: Double
        var education: Double
        var parks: Double
        var banks: Double
        var civic: Double
        var health: Double
        var quality: Double
        var productivity: Double
    }

    /// Services delivered by the built facilities of a nation, scaled by the
    /// fraction of upkeep the treasury actually paid.
    private func facilityCoverage(sum: CityFacilities, population: Double, cityCount: Int,
                                  nation n: Nation, levels: InfrastructureLevels, funding: Double) -> FacilityCoverage {
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        let pop = max(population, 1.0)
        let cityN = Double(max(1, cityCount))
        let fund = clampd(funding, 0.15, 1.0)
        let waterCov = clampd((Double(sum.water) / cityN) / Double(max(1, levels.water)), 0, 1) * fund
        let powerCov = clampd((Double(sum.power) / cityN) / Double(max(1, levels.power)), 0, 1) * fund
        let roadCov = clampd((Double(sum.roads) / cityN) / Double(max(1, levels.roads)), 0, 1) * fund
        let dockCov = clampd(Double(sum.docks) * 1200.0 / pop, 0, 1) * fund
        let perHosp = max(450.0, 1600.0 / (1.0 + 0.20 * era + 0.10 * min(max(n.bonuses.health, 0.0), 2.5)))
        let hospCov = clampd(Double(sum.hospitals) * perHosp / pop, 0, 1.25) * fund
        let perSchool = max(300.0, 1200.0 / (1.0 + 0.25 * era + 0.12 * min(max(n.bonuses.administration, 0.0), 10.0) + 0.08 * min(max(n.bonuses.research, 0.0), 12.0)))
        let schoolUnits = Double(sum.schools) + 2.0 * Double(sum.colleges) + 4.0 * Double(sum.universities)
        let educCov = clampd(schoolUnits * perSchool / pop, 0, 1.0) * fund
        let parkCov = clampd(Double(sum.parks) * 2500.0 / pop, 0, 1.0) * fund
        let bankCov = clampd(Double(sum.banks) * 5000.0 / pop, 0, 1.0) * fund
        let civicCov = clampd(Double(sum.civic) * 4000.0 / pop, 0, 1.0) * fund
        let healthCov = clampd(0.65 * hospCov + 0.35 * waterCov, 0, 1.2)
        let quality = clampd(0.22 * waterCov + 0.14 * powerCov + 0.20 * hospCov + 0.22 * educCov
                             + 0.10 * parkCov + 0.07 * civicCov + 0.05 * bankCov, 0, 1)
        let productivity = 1.0 + 0.05 * roadCov + 0.05 * powerCov + 0.04 * waterCov
            + 0.05 * dockCov + 0.04 * min(1.0, bankCov) + 0.04 * min(1.0, civicCov)
        return FacilityCoverage(water: waterCov, power: powerCov, roads: roadCov, docks: dockCov,
                                hospitals: hospCov, education: educCov, parks: parkCov, banks: bankCov, civic: civicCov,
                                health: healthCov, quality: quality, productivity: clampd(productivity, 0.8, 1.35))
    }

    /// Adds built facility names to a city's display list.
    private func facilityBuildingNames(_ f: CityFacilities) -> [String] {
        var names: [String] = []
        if f.paths > 0 { names.append("Footpaths") }
        if f.roads > 0 {
            let name: String
            switch f.roads {
            case 1: name = "Road Network"
            case 2: name = "Paved Highways"
            case 3: name = "Motor Roads"
            case 4: name = "High-Speed Rail"
            default: name = "Maglev Network"
            }
            names.append(name)
        }
        if f.water > 0 { names.append(f.water >= 3 ? "Modern Water Supply" : (f.water == 2 ? "Public Water Works" : "Aqueduct")) }
        if f.power > 0 { names.append(f.power >= 4 ? "Power Grid" : "Power Plant") }
        if f.defenses > 0, let wn = Self.wallsNameForLevel(f.defenses) { names.append(wn) }
        if f.schools > 0 { names.append(f.schools == 1 ? "School" : "\(f.schools) Schools") }
        if f.colleges > 0 { names.append(f.colleges == 1 ? "College" : "\(f.colleges) Colleges") }
        if f.universities > 0 { names.append(f.universities == 1 ? "University" : "\(f.universities) Universities") }
        if f.hospitals > 0 { names.append(f.hospitals == 1 ? "Hospital" : "\(f.hospitals) Hospitals") }
        if f.parks > 0 { names.append(f.parks == 1 ? "Park" : "\(f.parks) Parks") }
        if f.banks > 0 { names.append(f.banks == 1 ? "Bank" : "\(f.banks) Banks") }
        if f.civic > 0 { names.append(f.civic == 1 ? "Town Hall" : "Civic Buildings") }
        if f.docks > 0 { names.append("Harbour Docks") }
        return names
    }

    /// Next facility this city should build (nil if all desired facilities are
    /// built or none is currently affordable is checked by the caller).
    private func nextFacilityProject(for c: City, nation n: Nation, levels: InfrastructureLevels,
                                     eduFund: Double, healthFund: Double) -> (kind: FacilityKind, cost: Double)? {
        var f = c.facilities ?? CityFacilities()
        for kind in FacilityKind.buildOrder {
            let target = desiredFacilityCount(kind, city: c, nation: n, levels: levels, eduFund: eduFund, healthFund: healthFund)
            let cur = f.value(kind)
            if cur < target {
                let cost = facilityConstructionCost(kind, city: c, nation: n, targetLevel: cur + 1, existing: cur)
                return (kind, cost)
            }
        }
        _ = f
        return nil
    }

    /// Recomputes a nation's built-facility totals and the services they
    /// provide (schools/colleges/universities, literacy, health coverage,
    /// quality of life and productivity). Facilities only work to the extent
    /// their upkeep was actually paid from the treasury.
    @discardableResult
    private func refreshNationFacilities(index i: Int) -> CityFacilities {
        var n = nations[i]
        let levels = Self.infrastructureLevels(for: n)
        var sum = CityFacilities()
        var cityCount = 0
        for c in cities where c.ownerIndex == i {
            cityCount += 1
            if let f = c.facilities { sum.add(f) }
        }
        let fund = clampd(n.facilityFunding ?? 1.0, 0.15, 1.0)
        n.publicFacilities = sum
        n.schools = sum.schools
        n.colleges = sum.colleges
        n.universities = sum.universities
        let effS = Int((Double(sum.schools) * fund).rounded())
        let effC = Int((Double(sum.colleges) * fund).rounded())
        let effU = Int((Double(sum.universities) * fund).rounded())
        n.literacyRate = Self.literacy(for: n, schools: effS, universities: effU, colleges: effC)
        let cov = facilityCoverage(sum: sum, population: n.population, cityCount: cityCount,
                                   nation: n, levels: levels, funding: fund)
        n.facilityQuality = cov.quality
        n.facilityProductivity = cov.productivity
        n.facilityHealthCoverage = cov.health
        nations[i] = n
        return sum
    }

    /// Standing army size for a nation: professional soldiers maintained even in
    /// peace, growing with the era, research and military knowledge (plus a small
    /// coastal fleet levy once shipping exists).
    static func standingArmy(for n: Nation) -> Double {
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        let research = Double(max(0, n.researchedCount))
        let share = 0.012 + 0.0022 * era + 0.0015 * n.attributes.strength + 0.000006 * research
        return max(2.0, n.population * clampd(share, 0.006, 0.075))
    }

    /// Daily gold cost per standing soldier: rises with era and research level
    /// (better weapons, equipment, training, supply and administration).
    static func standingArmyDailyCost(for n: Nation) -> Double {
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        let research = Double(max(0, n.researchedCount))
        return 0.18 + 0.09 * era + 0.05 * min(n.bonuses.military, 6.0) + 0.0008 * research
    }

    struct MilitaryTemplate {
        let name: String
        let role: String
        let share: Double
        let movement: String
        let weapons: [String]
        let armed: Double
    }

    /// Era-appropriate military roster templates (shares of the standing army).
    static func militaryTemplates(for era: Int) -> [MilitaryTemplate] {
        switch era {
        case 0:
            return [
                MilitaryTemplate(name: "Spear Levy", role: "Infantry", share: 0.72, movement: "Foot", weapons: ["Stone-tipped spears", "Clubs", "Hide shields"], armed: 0.88),
                MilitaryTemplate(name: "Hunters & Scouts", role: "Light infantry", share: 0.28, movement: "Foot", weapons: ["Bows", "Slings", "Stone knives"], armed: 0.82)
            ]
        case 1:
            return [
                MilitaryTemplate(name: "Bronze Spearmen", role: "Infantry", share: 0.52, movement: "Foot", weapons: ["Bronze spears", "Bronze swords", "Round shields"], armed: 0.92),
                MilitaryTemplate(name: "Archers", role: "Missile", share: 0.20, movement: "Foot", weapons: ["Composite bows", "Bronze daggers"], armed: 0.88),
                MilitaryTemplate(name: "Chariot Raiders", role: "Cavalry", share: 0.28, movement: "Horseback", weapons: ["War chariots", "Bronze lances", "Axes"], armed: 0.90)
            ]
        case 2:
            return [
                MilitaryTemplate(name: "Iron Infantry", role: "Infantry", share: 0.48, movement: "Foot", weapons: ["Iron swords", "Spears", "Scale armour"], armed: 0.93),
                MilitaryTemplate(name: "Archers", role: "Missile", share: 0.14, movement: "Foot", weapons: ["Longbows", "Iron arrowheads"], armed: 0.88),
                MilitaryTemplate(name: "Cavalry", role: "Cavalry", share: 0.24, movement: "Horseback", weapons: ["Lances", "Swords", "Horse armour"], armed: 0.93),
                MilitaryTemplate(name: "Chariot Archers", role: "Cavalry", share: 0.14, movement: "Horseback", weapons: ["War chariots", "Composite bows"], armed: 0.88)
            ]
        case 3:
            return [
                MilitaryTemplate(name: "Legionaries", role: "Heavy infantry", share: 0.44, movement: "Foot", weapons: ["Gladii", "Javelins", "Large shields"], armed: 0.95),
                MilitaryTemplate(name: "Auxiliary Archers", role: "Missile", share: 0.14, movement: "Foot", weapons: ["Composite bows", "Slings"], armed: 0.88),
                MilitaryTemplate(name: "Cavalry", role: "Cavalry", share: 0.28, movement: "Horseback", weapons: ["Lances", "Spathae", "Scale armour"], armed: 0.94),
                MilitaryTemplate(name: "Siege Engineers", role: "Artillery", share: 0.14, movement: "Foot", weapons: ["Ballistae", "Catapults", "Siege towers"], armed: 0.80)
            ]
        case 4:
            return [
                MilitaryTemplate(name: "Feudal Levies", role: "Infantry", share: 0.45, movement: "Foot", weapons: ["Spears", "Axes", "Wooden shields"], armed: 0.86),
                MilitaryTemplate(name: "Bowmen", role: "Missile", share: 0.18, movement: "Foot", weapons: ["Shortbows", "Crossbows"], armed: 0.88),
                MilitaryTemplate(name: "Knights", role: "Cavalry", share: 0.25, movement: "Horseback", weapons: ["Lances", "Swords", "Mail armour"], armed: 0.95),
                MilitaryTemplate(name: "Mounted Sergeants", role: "Cavalry", share: 0.12, movement: "Horseback", weapons: ["Spears", "Mail", "Round shields"], armed: 0.93)
            ]
        case 5:
            return [
                MilitaryTemplate(name: "Men-at-Arms", role: "Heavy infantry", share: 0.34, movement: "Foot", weapons: ["Swords", "Poleaxes", "Mail"], armed: 0.94),
                MilitaryTemplate(name: "Longbowmen", role: "Missile", share: 0.24, movement: "Foot", weapons: ["Longbows", "Bodkin arrows"], armed: 0.90),
                MilitaryTemplate(name: "Knights", role: "Cavalry", share: 0.28, movement: "Horseback", weapons: ["Lances", "Plate armour", "Swords"], armed: 0.95),
                MilitaryTemplate(name: "Siege Crew", role: "Artillery", share: 0.14, movement: "Foot", weapons: ["Trebuchets", "Mangonels"], armed: 0.78)
            ]
        case 6:
            return [
                MilitaryTemplate(name: "Pikemen", role: "Infantry", share: 0.34, movement: "Foot", weapons: ["Pikes", "Morion helmets"], armed: 0.92),
                MilitaryTemplate(name: "Musketeers", role: "Gunpowder infantry", share: 0.30, movement: "Foot", weapons: ["Matchlock muskets", "Swords"], armed: 0.90),
                MilitaryTemplate(name: "Cuirassiers", role: "Cavalry", share: 0.20, movement: "Horseback", weapons: ["Pistols", "Sabres", "Cuirasses"], armed: 0.94),
                MilitaryTemplate(name: "Cannoneers", role: "Artillery", share: 0.16, movement: "Foot", weapons: ["Field cannons"], armed: 0.80)
            ]
        case 7:
            return [
                MilitaryTemplate(name: "Line Infantry", role: "Gunpowder infantry", share: 0.38, movement: "Foot", weapons: ["Flintlock muskets", "Bayonets"], armed: 0.92),
                MilitaryTemplate(name: "Grenadiers", role: "Elite infantry", share: 0.13, movement: "Foot", weapons: ["Flintlocks", "Grenades", "Sabres"], armed: 0.94),
                MilitaryTemplate(name: "Dragoons", role: "Cavalry", share: 0.18, movement: "Horseback", weapons: ["Carbines", "Sabres"], armed: 0.93),
                MilitaryTemplate(name: "Artillery", role: "Artillery", share: 0.16, movement: "Foot", weapons: ["Field guns", "Howitzers"], armed: 0.80),
                MilitaryTemplate(name: "Ship Crews", role: "Naval", share: 0.15, movement: "Ship", weapons: ["Ship-of-the-line cannons", "Boarding pikes"], armed: 0.86)
            ]
        case 8:
            return [
                MilitaryTemplate(name: "Line Infantry", role: "Gunpowder infantry", share: 0.40, movement: "Foot", weapons: ["Muskets", "Bayonets"], armed: 0.93),
                MilitaryTemplate(name: "Cavalry", role: "Cavalry", share: 0.16, movement: "Horseback", weapons: ["Sabres", "Carbines"], armed: 0.93),
                MilitaryTemplate(name: "Foot Artillery", role: "Artillery", share: 0.18, movement: "Foot", weapons: ["Cannons", "Howitzers"], armed: 0.82),
                MilitaryTemplate(name: "Engineers", role: "Support", share: 0.10, movement: "Foot", weapons: ["Sappers' tools", "Carbines"], armed: 0.55),
                MilitaryTemplate(name: "Marines", role: "Naval", share: 0.16, movement: "Ship", weapons: ["Muskets", "Cutlasses", "Naval cannon"], armed: 0.88)
            ]
        case 9:
            return [
                MilitaryTemplate(name: "Rifle Infantry", role: "Infantry", share: 0.38, movement: "Foot", weapons: ["Rifled muskets", "Bayonets"], armed: 0.95),
                MilitaryTemplate(name: "Cavalry", role: "Cavalry", share: 0.10, movement: "Horseback", weapons: ["Carbines", "Sabres"], armed: 0.92),
                MilitaryTemplate(name: "Field Artillery", role: "Artillery", share: 0.17, movement: "Foot", weapons: ["Rifled cannons", "Gatling guns"], armed: 0.84),
                MilitaryTemplate(name: "Machine Gun Crews", role: "Support weapons", share: 0.09, movement: "Foot", weapons: ["Maxim machine guns"], armed: 0.85),
                MilitaryTemplate(name: "Rail Logistics", role: "Support", share: 0.10, movement: "Foot", weapons: ["Rail transport", "Carbines"], armed: 0.45),
                MilitaryTemplate(name: "Ironclad Crews", role: "Naval", share: 0.16, movement: "Ship", weapons: ["Naval rifles", "Ironclad armour"], armed: 0.86)
            ]
        case 10:
            return [
                MilitaryTemplate(name: "Rifle Infantry", role: "Infantry", share: 0.33, movement: "Foot", weapons: ["Bolt-action rifles", "Machine guns"], armed: 0.96),
                MilitaryTemplate(name: "Cavalry", role: "Cavalry", share: 0.06, movement: "Horseback", weapons: ["Carbines", "Sabres", "Horses"], armed: 0.90),
                MilitaryTemplate(name: "Tank Crews", role: "Armour", share: 0.16, movement: "Tank", weapons: ["Early tanks", "Machine guns", "Light cannon"], armed: 0.92),
                MilitaryTemplate(name: "Artillery", role: "Artillery", share: 0.13, movement: "Foot", weapons: ["Howitzers", "Field guns"], armed: 0.84),
                MilitaryTemplate(name: "Air Corps", role: "Air", share: 0.10, movement: "Aircraft", weapons: ["Early bombers", "Fighter aircraft"], armed: 0.88),
                MilitaryTemplate(name: "Naval Crews", role: "Naval", share: 0.22, movement: "Ship", weapons: ["Battleships", "Cruisers", "Torpedoes"], armed: 0.86)
            ]
        case 11:
            return [
                MilitaryTemplate(name: "Infantry", role: "Infantry", share: 0.30, movement: "Foot", weapons: ["Assault rifles", "Machine guns", "Mortars"], armed: 0.96),
                MilitaryTemplate(name: "Tank Crews", role: "Armour", share: 0.15, movement: "Tank", weapons: ["Main battle tanks"], armed: 0.93),
                MilitaryTemplate(name: "Artillery", role: "Artillery", share: 0.10, movement: "Foot", weapons: ["Self-propelled guns", "Rocket artillery"], armed: 0.86),
                MilitaryTemplate(name: "Airborne", role: "Infantry", share: 0.07, movement: "Foot", weapons: ["Rifles", "Light mortars"], armed: 0.95),
                MilitaryTemplate(name: "Jet Fighters", role: "Air", share: 0.12, movement: "Aircraft", weapons: ["Jet fighters", "Bombers"], armed: 0.90),
                MilitaryTemplate(name: "Naval Crews", role: "Naval", share: 0.16, movement: "Ship", weapons: ["Destroyers", "Submarines", "Carriers"], armed: 0.86),
                MilitaryTemplate(name: "Signals & Logistics", role: "Support", share: 0.10, movement: "Foot", weapons: ["Radios", "Trucks", "Carbines"], armed: 0.45)
            ]
        case 12:
            return [
                MilitaryTemplate(name: "Mechanized Infantry", role: "Infantry", share: 0.27, movement: "Foot", weapons: ["Assault rifles", "APCs", "Drones"], armed: 0.96),
                MilitaryTemplate(name: "Main Battle Tanks", role: "Armour", share: 0.14, movement: "Tank", weapons: ["Composite-armour tanks", "Autocannons"], armed: 0.93),
                MilitaryTemplate(name: "Artillery & Missiles", role: "Artillery", share: 0.09, movement: "Foot", weapons: ["Howitzers", "Guided missiles"], armed: 0.86),
                MilitaryTemplate(name: "Special Forces", role: "Elite infantry", share: 0.08, movement: "Foot", weapons: ["Carbines", "Precision rifles"], armed: 0.97),
                MilitaryTemplate(name: "Fighter & Drone Wings", role: "Air", share: 0.14, movement: "Aircraft", weapons: ["Fighters", "UAVs", "Precision bombs"], armed: 0.90),
                MilitaryTemplate(name: "Naval Crews", role: "Naval", share: 0.14, movement: "Ship", weapons: ["Aircraft carriers", "Destroyers", "Submarines"], armed: 0.86),
                MilitaryTemplate(name: "Cyber & Logistics", role: "Support", share: 0.14, movement: "Foot", weapons: ["Communications", "Cyber warfare", "Trucks"], armed: 0.50)
            ]
        default:
            return [
                MilitaryTemplate(name: "Orbital Troopers", role: "Infantry", share: 0.26, movement: "Foot", weapons: ["Railguns", "Exosuits", "Beam rifles"], armed: 0.97),
                MilitaryTemplate(name: "Fusion Tanks", role: "Armour", share: 0.12, movement: "Tank", weapons: ["Fusion-powered tanks", "Rail cannons"], armed: 0.94),
                MilitaryTemplate(name: "Orbital Artillery", role: "Artillery", share: 0.08, movement: "Foot", weapons: ["Mass drivers", "Beam weapons"], armed: 0.88),
                MilitaryTemplate(name: "Orbital Defense", role: "Missile defence", share: 0.10, movement: "Foot", weapons: ["Defence satellites", "Lasers"], armed: 0.85),
                MilitaryTemplate(name: "Orbital Interceptors", role: "Air", share: 0.14, movement: "Aircraft", weapons: ["Spaceplanes", "Combat drones"], armed: 0.90),
                MilitaryTemplate(name: "Fleet Crews", role: "Naval", share: 0.13, movement: "Ship", weapons: ["Orbital carriers", "Submarines", "Directed-energy guns"], armed: 0.86),
                MilitaryTemplate(name: "Cyber & Space Support", role: "Support", share: 0.17, movement: "Foot", weapons: ["AI networks", "Space logistics"], armed: 0.50)
            ]
        }
    }

    /// Builds the full standing-military breakdown for a nation from its era,
    /// research, standing army and shipping capability.
    static func militaryDetails(for n: Nation) -> MilitaryDetails {
        let era = min(max(n.era, 0), TechTree.eras.count - 1)
        let roster = armyRoster(for: n), units = n.armyUnits ?? foundingArmy(for: n)
        // The roster of the era first, then units that still carry older weapons.
        func mine(_ e: ArmyRosterEntry) -> Double { units.first { $0.name == e.name && $0.grade == e.grade }?.soldiers ?? 0 }
        var templates = roster.map { (t: $0, soldiers: mine($0), old: false) }
        for u in units where u.soldiers >= 0.05 && !roster.contains(where: { $0.name == u.name && $0.grade == u.grade }) {
            guard let now = roster.first(where: { $0.role == u.role }) ?? roster.first(where: { $0.movement == u.movement }) ?? roster.first else { continue }
            var e = now; e.name = u.name; e.role = u.role; e.movement = u.movement; e.grade = u.grade
            let sea = u.role == "Navy", sky = u.role == "Air Force", list = sea ? SeaAir.naval : SeaAir.air
            if sea || sky { e.weapons = list[min(max(u.grade, 0), list.count - 1)].weapons } else if let t = militaryTemplates(for: u.grade).first(where: { $0.name == u.name }) { e.weapons = t.weapons; e.armed = t.armed }
            e.kit = now.kit * 0.6; e.items = []; templates.append((t: e, soldiers: u.soldiers, old: true))
        }
        let army = units.reduce(0.0) { $0 + $1.soldiers }
        var details = MilitaryDetails()
        details.eraName = TechTree.eraName(era)
        details.personnel = army
        var weaponSet = Set<String>()
        for (t, personnel, old) in templates {
            let armed = personnel * t.armed
            var equipment: Double? = nil
            switch t.movement {
            case "Horseback":
                details.onHorseback += personnel
            case "Tank":
                details.inTanks += personnel
                let vehicles = max(1.0, (personnel / 3.5).rounded())
                details.tanks += vehicles
                equipment = vehicles
            case "Aircraft":
                details.inAircraft += personnel
                let craft = old ? 0 : (n.warplanes ?? 0).rounded()
                details.aircraft += craft
                equipment = craft
            case "Ship":
                details.inShips += personnel
                let hulls = old ? 0 : (n.navyShips ?? 0).rounded()
                details.ships += hulls
                equipment = hulls
            default:
                break
            }
            if t.role == "Artillery" {
                let pieces = max(1.0, (personnel / 4.0).rounded())
                details.artilleryPieces += pieces
                equipment = (equipment ?? 0) + pieces
            }
            details.armedPersonnel += armed
            for w in t.weapons { weaponSet.insert(w) }
            details.units.append(MilitaryUnit(name: t.name, role: t.role, personnel: personnel, armed: armed, weapons: t.weapons.joined(separator: ", "), movement: t.movement, equipment: equipment,
                                              upkeepEach: n.hasTreasury ? t.upkeep : nil, kitCost: n.hasTreasury ? t.kit : nil, kit: t.items.map { "\($0.name) \(goldText($0.cost))" }.joined(separator: " · "), outdated: old ? true : nil))
        }
        details.unarmedPersonnel = max(0.0, details.personnel - details.armedPersonnel)
        details.weapons = weaponSet.sorted()
        return details
    }

    /// Total city defense strength from its population/garrison, the nation's
    /// military knowledge and strength, its standing army, and its walls.
    static func cityDefense(for c: City, nation n: Nation) -> Double {
        let walls = Double(max(0, c.wallsLevel ?? 0))
        let standing = n.standingArmy ?? Self.standingArmy(for: n)
        return 80.0 + c.population * 0.16 + min(n.bonuses.military, 6.0) * 45.0
            + n.attributes.strength * 80.0 + walls * 120.0 + standing * 0.35
            + 70.0 * Double(airForceLevel(of: n)) * airReadiness(of: n)
            + ((c.facilities?.docks ?? 0) > 0 ? 50.0 * Double(navyLevel(of: n)) * navyReadiness(of: n) : 0)
    }

    /// Daily gold cost for one city's infrastructure: footpaths (Trails),
    /// roads (Road Networks and later road transport), water supply (Aqueducts
    /// and modern water systems) and power plants (Coal Power and later energy),
    /// scaling with the city's population.
    private func cityInfrastructureExpenses(c: City, levels: InfrastructureLevels) -> InfrastructureExpenses {
        let pop = max(c.population, 1.0)
        var e = InfrastructureExpenses()
        if levels.footpaths > 0 { e.footpaths = 1.5 + 0.004 * pop }
        if levels.roads > 0 { e.roads = Double(levels.roads) * (2.5 + 0.008 * pop) }
        if levels.water > 0 { e.waterSupply = Double(levels.water) * (1.5 + 0.010 * pop) }
        if levels.power > 0 { e.powerPlants = Double(levels.power) * (3.0 + 0.022 * pop) }
        if levels.walls > 0 { e.walls = Double(levels.walls) * (1.5 + 0.006 * pop) }
        return e
    }

    /// Gold per day required to maintain one city. It has a fixed overhead that
    /// grows with the number of cities the nation runs (each extra city raises
    /// maintenance for the whole realm) and with the era (modern infrastructure
    /// costs far more than a Stone Age settlement), plus a small share of the
    /// city's own daily GDP. A brand-new, small city therefore costs more to
    /// maintain than it earns in taxes and production until its population grows
    /// enough to cover its upkeep.
    private func cityMaintenancePerDay(_ c: City, nation n: Nation, cityCount: Int) -> Double {
        let era = Double(min(max(n.era, 0), TechTree.eras.count - 1))
        let eraMult = 1.0 + 0.04 * era * era
        let count = Double(max(1, cityCount))
        let fixed = 24.0 * (1.0 + 0.04 * (count - 1.0)) * eraMult
        let variable = 0.015 * (c.gdp / 365.2425)
        return max(0.0, fixed + variable)
    }

    /// Farm ideas unlocked by farming research and land: every Agriculture
    /// technology beyond the starting one develops a new idea, and every 3
    /// regions of territory the nation holds supports another farm plot.
    static func farmIdeas(for n: Nation) -> Int {
        max(0, n.agriTech - 1) + max(0, n.territoryCount / 3)
    }

    /// Gold cost of the next farm (rises with the number already built).
    /// Without a treasury the villagers clear the land themselves.
    static func farmCost(for n: Nation) -> Double {
        !n.hasTreasury ? 0 : 40.0 + 25.0 * Double(max(0, n.farms ?? 0))
    }

    /// Builds one farm for a nation, spending a new farming-research idea and gold
    /// from the treasury. Returns false if no idea is available, the treasury
    /// cannot pay, or the nation is not alive.
    @discardableResult
    func buildFarm(nationID: UUID) -> Bool {
        guard let idx = nations.firstIndex(where: { $0.id == nationID }) else { return false }
        var n = nations[idx]
        guard n.isFounded, n.isAlive else { return false }
        let built = max(0, n.farms ?? 0)
        guard built < Self.farmIdeas(for: n) else { return false }
        let cost = Self.farmCost(for: n)
        guard n.treasury >= cost else { return false }
        n.treasury -= cost
        n.farms = built + 1
        nations[idx] = n
        revision += 1
        return true
    }

    /// Applies a trade deal agreed between two AI rulers: strengthens an existing
    /// trade link or opens a new one (overland if they share a landmass, or a sea
    /// route if both have shipping within range; otherwise declines).
    @discardableResult
    func makeTradeDeal(a: Int, b: Int) -> String {
        guard a >= 0, a < nations.count, b >= 0, b < nations.count, a != b,
              nations[a].isFounded, nations[a].isAlive, nations[b].isFounded, nations[b].isAlive else {
            return "No deal — nation unavailable"
        }
        if hasWar(a, b) { return "No deal — the two nations are at war" }
        if barred(a, b) { return "No deal — God has forbidden this trade" }
        let lo = min(a, b), hi = max(a, b)
        if let ti = tradeLinks.firstIndex(where: { $0.a == lo && $0.b == hi }) {
            tradeLinks[ti].strength = min(1.0, tradeLinks[ti].strength + 0.20)
            revision += 1
            return "Trade deal agreed — trade link between \(nations[lo].name) and \(nations[hi].name) strengthened"
        }
        var isSea = false
        if let w = weather {
            let comps = landComponents(weather: w)
            let ca = nations[lo].capitalCityID.flatMap { city(id: $0) }.map { $0.cellIndex >= 0 && $0.cellIndex < N ? comps[$0.cellIndex] : -1 } ?? -1
            let cb = nations[hi].capitalCityID.flatMap { city(id: $0) }.map { $0.cellIndex >= 0 && $0.cellIndex < N ? comps[$0.cellIndex] : -1 } ?? -1
            if ca >= 0, cb >= 0, ca != cb {
                var alive = [Bool](repeating: false, count: nations.count)
                for i in 0..<nations.count { alive[i] = nations[i].isFounded && nations[i].isAlive }
                let ports = computePortCellsIfNeeded(alive: alive, weather: w)
                guard seaRouteAllowed(lo, hi, alive: alive, ports: ports) else {
                    return "No deal — no sea route within shipping range"
                }
                isSea = true
            }
        }
        tradeLinks.append(CivTradeLink(a: lo, b: hi, strength: 0.35, sinceDay: civDay(), sea: isSea, overland: !isSea))
        revision += 1
        return "Trade deal agreed — new \(isSea ? "sea " : "")trade link between \(nations[lo].name) and \(nations[hi].name)"
    }

    /// Sets a nation's tax rate (fraction of GDP) chosen by its AI ruler.
    func setTaxRate(nationID: UUID, rate: Double) {
        guard let idx = nations.firstIndex(where: { $0.id == nationID }), nations[idx].isFounded else { return }
        nations[idx].taxRateOverride = clampd(rate, 0.02, 0.45)
        revision += 1
    }

    /// Sets one city's own tax rate (fraction of its GDP). nil restores the
    /// national tax rate for that city.
    func setCityTaxRate(cityID: UUID, rate: Double?) {
        guard let ci = cities.firstIndex(where: { $0.id == cityID }) else { return }
        cities[ci].taxRate = rate.map { clampd($0, 0.02, 0.45) }
        revision += 1
    }

    /// The AI's balancing tax suggestion for one city: crowded or very content
    /// cities are taxed more; roomy or unhappy cities are taxed less, so people
    /// move out of overfull high-tax cities into low-tax cities with room.
    func suggestedCityTaxRate(nationIndex idx: Int, cityIndex ci: Int) -> Double {
        guard idx >= 0, idx < nations.count, ci >= 0, ci < cities.count else { return 0.12 }
        let n = nations[idx]
        let c = cities[ci]
        let base = n.effectiveTaxRate
        let cap = cityPopulationCap(n, city: c)
        let crowding = clampd(c.population / max(cap, 40.0), 0.0, 1.5)
        let happinessAdj = (c.happiness - 55.0) * 0.0008
        let offset = clampd((crowding - 0.60) * 0.16 + happinessAdj, -0.09, 0.16)
        return clampd(base + offset, 0.03, 0.44)
    }

    /// Current capacity (allowed population) of one city, used by the AI prompt.
    func cityCapacity(cityID: UUID) -> Double {
        guard let ci = cities.firstIndex(where: { $0.id == cityID }) else { return 0 }
        let o = cities[ci].ownerIndex
        guard o >= 0, o < nations.count else { return 0 }
        return cityPopulationCap(nations[o], city: cities[ci])
    }

    /// Applies an AI-chosen spending policy. `overrides` maps policy keys
    /// (military, administration, education, health, culture, law_order,
    /// welfare, science) to shares of daily GDP (0…0.25). Any category the model
    /// leaves out receives the AI's need-based suggestion. Returns the policy.
    @discardableResult
    func applyAISpendingPolicy(nationID: UUID, overrides: [String: Double]) -> SpendingPolicy? {
        guard let idx = nations.firstIndex(where: { $0.id == nationID }),
              nations[idx].isFounded, nations[idx].isAlive else { return nil }
        let n = nations[idx]
        let cityCount = cities.filter { $0.ownerIndex == idx }.count
        let dailyGDP = max(n.gdp / 365.2425, 1.0)
        let atWar = activeWarIndices(for: n).count > 0
        let base = Self.baselineSpendingPolicy(for: n, dailyGDP: dailyGDP, cityCount: cityCount, atWar: atWar)
        let owned = cities.filter { $0.ownerIndex == idx }
        let avgCrime = owned.isEmpty ? 0.05 : owned.reduce(0.0) { $0 + ($1.crimeRate ?? 0.05) } / Double(owned.count)
        var p = Self.suggestedAISpendingPolicy(for: n, baseline: base, cityCount: cityCount, atWar: atWar, avgCrime: avgCrime)
        for (rawKey, value) in overrides {
            let v = clampd(value, 0.0, 0.25)
            switch rawKey.lowercased().replacingOccurrences(of: " ", with: "_") {
            case "military", "defense", "defence", "army": p.military = v
            case "administration", "admin": p.administration = v
            case "education", "schools": p.education = v
            case "health", "healthcare", "health_care", "medication", "medicine": p.health = v
            case "culture", "religion", "religion_culture", "arts": p.culture = v
            case "law_order", "law", "order", "police": p.lawOrder = v
            case "welfare", "poor_relief": p.welfare = v
            case "science", "research", "science_research": p.science = v
            default: break
            }
        }
        p.military = clampd(p.military, 0.0, 0.25)
        p.administration = clampd(p.administration, 0.0, 0.25)
        p.education = clampd(p.education, 0.0, 0.25)
        p.health = clampd(p.health, 0.0, 0.25)
        p.culture = clampd(p.culture, 0.0, 0.25)
        p.lawOrder = clampd(p.lawOrder, 0.0, 0.25)
        p.welfare = clampd(p.welfare, 0.0, 0.25)
        p.science = clampd(p.science, 0.0, 0.25)
        nations[idx].spendingPolicy = p
        revision += 1
        return p
    }

    /// Applies AI city tax rates for a nation: explicit model-provided rates by
    /// city name take priority; any other city gets the AI balancing suggestion.
    @discardableResult
    func applyAICityTaxRates(nationID: UUID, overrides: [String: Double]) -> Int {
        guard let idx = nations.firstIndex(where: { $0.id == nationID }), nations[idx].isFounded, nations[idx].hasTreasury else { return 0 }
        var changed = 0
        for ci in cities.indices where cities[ci].ownerIndex == idx {
            let name = cities[ci].name
            var rate: Double? = nil
            if let key = overrides.keys.first(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
                rate = clampd(overrides[key]! / 100.0, 0.02, 0.45)
            } else {
                rate = suggestedCityTaxRate(nationIndex: idx, cityIndex: ci)
            }
            if let r = rate, abs((cities[ci].taxRate ?? -1) - r) > 0.0005 {
                cities[ci].taxRate = r
                changed += 1
            }
        }
        if changed > 0 { revision += 1 }
        return changed
    }

    /// Sets a nation's treasury to any non-negative gold amount (player control).
    func setTreasury(nationID: UUID, amount: Double) {
        guard let idx = nations.firstIndex(where: { $0.id == nationID }), nations[idx].isFounded, nations[idx].hasTreasury else { return }
        nations[idx].treasury = max(0.0, amount)
        revision += 1
    }

    /// The nation's AI rulers decide for themselves whether a farm is needed: when
    /// food security is below 110 %, cities are getting crowded, or the population
    /// is growing with food below 125 %, and the treasury can comfortably pay for
    /// it, a farm is built automatically (at most one every 90 days).
    private func autoBuildFarms() {
        let day = civDay()
        for i in nations.indices where nations[i].isFounded && nations[i].isAlive {
            // When an AI model is ruling, it decides farm building in its own
            // decision; the automatic fallback only runs for non-AI nations.
            if aiControlled.contains(nations[i].id) { continue }
            var n = nations[i]
            let built = max(0, n.farms ?? 0)
            guard built < Self.farmIdeas(for: n) else { continue }
            let cost = Self.farmCost(for: n)
            guard n.treasury >= cost * 1.25 else { continue }
            if let last = n.lastFarmDay, day - last < 90.0 { continue }
            let foodNeeds = n.foodSecurity < 1.10
            let crowded = cities.contains { c in
                c.ownerIndex == i && c.population > 0.80 * cityPopulationCap(n, city: c)
            }
            let growing = (n.annualGrowth ?? 0) > 0.001
            guard foodNeeds || crowded || (growing && n.foodSecurity < 1.25) else { continue }
            n.treasury -= cost
            n.farms = built + 1
            n.lastFarmDay = day
            nations[i] = n
            revision += 1
        }
    }

    /// Share of food and city capacity added by each built farm (+8 % per farm).
    static let farmYieldPerFarm: Double = 0.08

    private func cityPopulationCap(_ n: Nation, city: City) -> Double {
        let health = 1.0 + min(n.bonuses.health, 2.5) * 0.55
        let admin = 1.0 + min(n.bonuses.administration, 20.0) * 0.03
        let farmCap = 1.0 + Self.farmYieldPerFarm * Double(max(0, n.farms ?? 0))
        let base = city.isCapital ? 760.0 : 600.0
        let levelBonus = 1.0 + Double(max(0, city.level - 1)) * 0.38
        // Absorbed towns become districts of the city and keep their housing.
        let housingCap = base * levelBonus * health * admin * farmCap + (city.absorbedCapacity ?? 0.0)
        // Food sets the real carrying capacity: when farms and fisheries produce
        // more than the people eat (food security above 100 %), the city can hold
        // and feed proportionally more people, so population keeps growing with
        // the food supply instead of hitting a housing ceiling while food is
        // still abundant. Housing still matters when food is short.
        let foodRatio = n.population > 0.01
            ? clampd(n.foodProduction / (n.population * 0.022), 0.0, 3.0)
            : 1.0
        let foodCarry = city.population * foodRatio
        return max(housingCap, foodCarry)
    }

    private func buildingsFor(city: inout City, nation n: Nation) -> [String] {
        var b: [String] = []
        if city.isCapital { b.append("Seat of Elders") }
        if n.bonuses.farm > 0.22 { b.append("Granary") }
        if n.bonuses.irrigation > 0.18 { b.append("Water Channels") }
        if n.bonuses.administration > 0.25 { b.append("Record Hall") }
        if n.bonuses.research > 0.3 { b.append("House of Learning") }
        if n.bonuses.military > 0.3 { b.append("Watchtower") }
        if Self.knowsMarkets(n) { b.append("Market") }
        if n.bonuses.health > 0.25 { b.append("Healing House") }
        if n.bonuses.happiness > 0.25 { b.append("Temple") }
        if n.bonuses.stability > 0.3 { b.append("Courthouse") }
        if let wn = city.wallsName, !wn.isEmpty { b.append(wn) }
        if city.level >= 5 { b.append("Grand Plaza") }
        if city.level >= 7 { b.append("Academy") }
        for v in city.venues?.list ?? [] where v.open(elapsedDays) { b.append(v.kind.title(era: n.era)) }
        for name in facilityBuildingNames(city.facilities ?? CityFacilities()) where !b.contains(name) {
            b.append(name)
        }
        if b.isEmpty { b.append("Huts") }
        return b
    }

    // MARK: Resource economy

    private struct ResourceTransfer {
        var exporter: Int
        var importer: Int
        var resourceIndex: Int
        var amount: Double
    }

    private struct DepositDraw {
        var depositIndex: Int
        var nation: Int
        var resourceIndex: Int
        /// Units/day this deposit can supply (capped by what is left in the ground).
        var rate: Double
        /// Units in the ground before this step.
        var remaining: Double
    }

    private struct ResourceEconomyData {
        var types: [ResourceType]
        var R: Int
        var count: Int
        var alive: [Bool]
        var mined: [Double]
        var farmed: [Double]
        var used: [Double]
        var exported: [Double]
        var imported: [Double]
        var transfers: [ResourceTransfer]
        var depositCountByNation: [Int]
        var remaining: [Double]
        var initial: [Double]
        var gdpBonus: [Double]
        var supplyRatio: [Double]
        var netTradeBalance: [Double]
        var productionValue: [Double]
    }

    /// Resolves which living nation owns each deposit: only deposits lying inside
    /// a living nation's own territory are worked — nothing outside its borders.
    /// Cached until borders or deposits change.
    private func resolveDepositOwners(alive: [Bool]) -> [Int] {
        let count = nations.count
        if !depositOwnersDirty && depositOwnerCache.count == resourceDeposits.count {
            return depositOwnerCache
        }
        var out = [Int](repeating: -1, count: resourceDeposits.count)
        for (di, d) in resourceDeposits.enumerated() {
            let r = Int(floor((90.0 - d.lat) / 180.0 * Double(H)))
            guard r >= 0, r < H else { continue }
            let c = Int(floor((d.lon + 180.0) / 360.0 * Double(W)))
            let cc = ((c % W) + W) % W
            let o = Int(owners[r * W + cc])
            if o >= 0, o < count, alive[o] { out[di] = o }
        }
        depositOwnerCache = out
        depositOwnersDirty = false
        return out
    }

    /// Works out, from the current borders and deposits, how much of every resource
    /// each nation mines, uses, exports and imports each day, how much is left in
    /// the ground, and the GDP bonus the available resources give it.
    ///
    ///  - Deposits: every deposit holds a finite registered amount
    ///    (`ResourceDeposit.baseUnits × concentration`: 8,000,000 units at 100 %,
    ///    80,000 at 1 %). Mining removes units from the deposit until it is exhausted.
    ///  - Mining: each deposit inside a nation's own territory can supply
    ///    `concentration × 12 × tech × hard-work` units/day, where technology grows
    ///    with era and research and hard-working peoples work deposits faster,
    ///    capped by the units still in the ground. Deposits of resources the
    ///    nation's era cannot use are not mined.
    ///  - Demand: a fixed national need plus a per-person need, both rising with era
    ///    and research, and only for resources the nation's era can use.
    ///  - Use: mined output is used first; the rest is surplus. Only what is actually
    ///    used (or sold) is extracted, so deposits are never spent for nothing.
    ///  - Trade: along existing trade links (at peace), a nation's surplus is shared
    ///    among its partners by link strength and sold (at most 85 %) to partners
    ///    short of that resource; imports fill the remaining deficit.
    ///
    /// With `deplete` true (a simulation step of `dtDays` days) the amount actually
    /// mined is subtracted from each deposit's remaining units.
    private func computeResourceEconomy(dtDays: Double = 0, deplete: Bool = false) -> ResourceEconomyData? {
        let types = ResourceType.allCases
        let R = types.count
        let count = nations.count
        guard count > 0, R > 0 else { return nil }
        var alive = [Bool](repeating: false, count: count)
        for i in 0..<count { alive[i] = nations[i].isFounded && nations[i].isAlive }

        // Potential mining from deposits inside each nation's own borders.
        var mined = [Double](repeating: 0, count: count * R)
        var draws: [DepositDraw] = []
        let depositOwners = resourceDeposits.isEmpty ? [] : resolveDepositOwners(alive: alive)
        if !resourceDeposits.isEmpty {
            draws.reserveCapacity(resourceDeposits.count)
            for (di, d) in resourceDeposits.enumerated() {
                let o = di < depositOwners.count ? depositOwners[di] : -1
                guard o >= 0, o < count, alive[o] else { continue }
                let n = nations[o]
                // A nation only mines what its era can use (e.g. no iron before
                // the Iron Age); deposits of unusable resources stay untouched.
                guard d.type.minimumEra <= n.era else { continue }
                let remaining = d.remainingUnits
                guard remaining > 0.0001 else { continue }   // exhausted deposit
                let techMine = 0.55 + 0.20 * Double(n.era) + 0.012 * Double(min(n.researchedCount, 500))
                let hardWork = 0.65 + 0.55 * n.attributes.hardWork
                let conc = clampd(d.concentration, 0.2, 1.0)
                let baseRate = conc * 12.0 * techMine * hardWork
                // Cap by what is left: over a step of dtDays at most `remaining`
                // can be taken out; with no step (report) cap at `remaining`/day.
                let availableRate = dtDays > 0 ? remaining / dtDays : remaining
                let rate = min(baseRate, availableRate)
                guard rate > 1e-9 else { continue }
                let ri = d.type.atlasIndex
                mined[o * R + ri] += rate
                draws.append(DepositDraw(depositIndex: di, nation: o, resourceIndex: ri, rate: rate, remaining: remaining))
            }
        }

        // Farming outputs and fishing: produced every day, inexhaustible, never
        // dug from a deposit. Agriculture research (and the era's farming
        // knowledge, farm-tech bonuses and built farms) raises the output.
        var farmed = [Double](repeating: 0, count: count * R)
        let fishIndex = ResourceType.fish.atlasIndex
        for i in 0..<count where alive[i] {
            let n = nations[i]
            let research = 1.0 + 0.12 * Double(min(n.agriTech, 60)) + 0.04 * Double(n.era)
                + 0.25 * min(max(n.bonuses.farm, 0), 4.0)
            let farmScale = research * (1.0 + 0.12 * Double(max(0, n.farms ?? 0)))
            for ri in 0..<R where types[ri].isFarmOutput && types[ri].minimumEra <= n.era {
                farmed[i * R + ri] = types[ri].farmOutputBase * farmScale
            }
            // Fishing: inexhaustible catch from coastal and river fisheries.
            let fish = Double(max(0, n.fishingOutput ?? 0)) * (1.0 + 0.05 * Double(max(0, n.farms ?? 0)))
            farmed[i * R + fishIndex] = max(0, fish)
        }

        // Demand.
        var demand = [Double](repeating: 0, count: count * R)
        for i in 0..<count where alive[i] {
            let n = nations[i]
            let techDemand = 1.0 + 0.10 * Double(n.era) + 0.015 * Double(min(n.researchedCount, 400))
            let pop = max(n.population, 0)
            for ri in 0..<R {
                let t = types[ri]
                // The people can only need and use resources their era knows;
                // manufacturing also consumes input resources (iron, coal, ...).
                var d: Double = t.minimumEra <= n.era
                    ? (t.baseDemand + pop * t.demandPerCapita) * techDemand
                    : 0
                if t.minimumEra <= n.era && manufacturingInputDemand.count == count * R {
                    d += manufacturingInputDemand[i * R + ri]
                }
                demand[i * R + ri] = d
            }
        }

        // Domestic use, surplus and deficit.
        var used = [Double](repeating: 0, count: count * R)
        var surplus = [Double](repeating: 0, count: count * R)
        var deficit = [Double](repeating: 0, count: count * R)
        for idx in 0..<(count * R) {
            let supply = mined[idx] + farmed[idx]
            let d = demand[idx]
            used[idx] = min(supply, d)
            surplus[idx] = max(supply - d, 0)
            deficit[idx] = max(d - supply, 0)
        }

        // Trade links among living, peaceful nations.
        var totalStrength = [Double](repeating: 0, count: count)
        for link in tradeLinks {
            let a = min(link.a, link.b), b = max(link.a, link.b)
            guard a >= 0, b < count, a != b, alive[a], alive[b], link.strength > 0 else { continue }
            if hasWar(a, b) { continue }
            totalStrength[a] += link.strength
            totalStrength[b] += link.strength
        }
        var exported = [Double](repeating: 0, count: count * R)
        var imported = [Double](repeating: 0, count: count * R)
        var transfers: [ResourceTransfer] = []
        // Goods that God told a nation to trade go to that partner before anyone else has a share.
        for a in 0..<count where alive[a] { for d in nations[a].decrees ?? [] where d.kind == .trade && d.goods?.isEmpty == false {
            guard let b = d.nation.flatMap({ nationIndex(id: $0) }), b < count, alive[b], !hasWar(a, b), tradeLinks.contains(where: { $0.a == min(a, b) && $0.b == max(a, b) && $0.strength > 0 }) else { continue }
            for t in d.goods!.compactMap(ResourceType.init(rawValue:)) { let ri = t.atlasIndex; for (x, y) in [(a, b), (b, a)] { let f = min(surplus[x * R + ri], deficit[y * R + ri]); guard f > 1e-6 else { continue }
                surplus[x * R + ri] -= f; deficit[y * R + ri] -= f; exported[x * R + ri] += f; imported[y * R + ri] += f; transfers.append(ResourceTransfer(exporter: x, importer: y, resourceIndex: ri, amount: f)) } } } }
        for link in tradeLinks {
            let a = min(link.a, link.b), b = max(link.a, link.b)
            guard a >= 0, b < count, a != b, alive[a], alive[b], link.strength > 0 else { continue }
            if hasWar(a, b) { continue }
            let shareA = totalStrength[a] > 1e-9 ? link.strength / totalStrength[a] : 0
            let shareB = totalStrength[b] > 1e-9 ? link.strength / totalStrength[b] : 0
            guard shareA > 1e-9, shareB > 1e-9 else { continue }
            for ri in 0..<R {
                let ia = a * R + ri, ib = b * R + ri
                let surA = surplus[ia], defB = deficit[ib]
                if surA > 1e-6 && defB > 1e-6 {
                    let flow = min(surA * shareA, defB * shareB) * 0.85
                    if flow > 1e-6 {
                        exported[ia] += flow
                        imported[ib] += flow
                        transfers.append(ResourceTransfer(exporter: a, importer: b, resourceIndex: ri, amount: flow))
                    }
                }
                let surB = surplus[ib], defA = deficit[ia]
                if surB > 1e-6 && defA > 1e-6 {
                    let flow = min(surB * shareB, defA * shareA) * 0.85
                    if flow > 1e-6 {
                        exported[ib] += flow
                        imported[ia] += flow
                        transfers.append(ResourceTransfer(exporter: b, importer: a, resourceIndex: ri, amount: flow))
                    }
                }
            }
        }

        // Actual supply taken: used at home plus sold abroad. Inexhaustible farmed
        // and fishing output is used first; deposits supply only the remainder, so
        // farms and fisheries never deplete any deposit.
        var extracted = [Double](repeating: 0, count: count * R)   // deposit extraction
        for idx in 0..<(count * R) {
            let taken = min(used[idx] + exported[idx], mined[idx] + farmed[idx])
            extracted[idx] = max(0, taken - farmed[idx])
        }
        // Gold is money: every nugget dug from a gold deposit is minted into the
        // nation's treasury, so all gold mining potential is extracted (the part
        // not exported or used as a good is credited as treasury gold).
        let goldIndex = ResourceType.gold.atlasIndex
        for i in 0..<count where alive[i] {
            let gi = i * R + goldIndex
            extracted[gi] = mined[gi]
        }

        // Deplete deposits by the amount actually dug during this step.
        if deplete && dtDays > 0 && !draws.isEmpty {
            var updated = resourceDeposits
            var changed = false
            for draw in draws {
                let idx = draw.nation * R + draw.resourceIndex
                let potential = mined[idx]
                let share = potential > 1e-9 ? clampd(extracted[idx] / potential, 0, 1) : 0
                let units = draw.rate * share * dtDays
                let after = max(0, draw.remaining - units)
                if after < draw.remaining - 1e-9 || updated[draw.depositIndex].remaining == nil {
                    updated[draw.depositIndex].remaining = after
                    changed = true
                }
            }
            if changed { resourceDeposits = updated }
        }

        // Remaining registered amounts and productive deposits per nation/resource.
        var remaining = [Double](repeating: 0, count: count * R)
        var initial = [Double](repeating: 0, count: count * R)
        var depositCountByNation = [Int](repeating: 0, count: count)
        if !resourceDeposits.isEmpty {
            for (di, d) in resourceDeposits.enumerated() {
                let o = di < depositOwners.count ? depositOwners[di] : -1
                guard o >= 0, o < count, alive[o] else { continue }
                let n = nations[o]
                guard d.type.minimumEra <= n.era, d.type.isDepositable else { continue }
                let ri = d.type.atlasIndex
                initial[o * R + ri] += d.initialUnits
                let rem = d.remainingUnits
                remaining[o * R + ri] += rem
                if rem > 0.0001 { depositCountByNation[o] += 1 }
            }
        }

        // GDP bonus from the value of resources the nation actually uses.
        var gdpBonus = [Double](repeating: 0, count: count)
        for i in 0..<count where alive[i] {
            var value = 0.0
            for ri in 0..<R {
                let consumed = used[i * R + ri] + imported[i * R + ri]
                value += consumed * types[ri].baseValue
            }
            let pop = max(nations[i].population, 1.0)
            gdpBonus[i] = clampd(value / pop * 4.5, 0, 0.45)
        }

        // Supply satisfaction per nation/resource (for manufacturing input
        // availability) and net trade value per nation (exports − imports, per day):
        // a nation short of goods pays its partners from the treasury.
        var supplyRatio = [Double](repeating: 1.0, count: count * R)
        for idx in 0..<(count * R) where demand[idx] > 1e-9 {
            let avail = mined[idx] + farmed[idx] + imported[idx]
            supplyRatio[idx] = clampd(avail / demand[idx], 0.0, 1.0)
        }
        var netTradeBalance = [Double](repeating: 0, count: count)
        for i in 0..<count where alive[i] {
            var net = 0.0
            for ri in 0..<R {
                let idx = i * R + ri
                net += (exported[idx] - imported[idx]) * types[ri].baseValue
            }
            netTradeBalance[i] = net
        }

        // Daily value of total resource, farming and fishing production.
        var productionValue = [Double](repeating: 0, count: count)
        for i in 0..<count where alive[i] {
            var v = 0.0
            for ri in 0..<R {
                let idx = i * R + ri
                v += (extracted[idx] + farmed[idx]) * types[ri].baseValue
            }
            productionValue[i] = v
        }

        return ResourceEconomyData(
            types: types, R: R, count: count, alive: alive,
            mined: extracted, farmed: farmed, used: used, exported: exported, imported: imported,
            transfers: transfers, depositCountByNation: depositCountByNation,
            remaining: remaining, initial: initial, gdpBonus: gdpBonus,
            supplyRatio: supplyRatio, netTradeBalance: netTradeBalance,
            productionValue: productionValue
        )
    }

    private func refreshResourceBonuses(dtDays: Double = 0) {
        guard let data = computeResourceEconomy(dtDays: dtDays, deplete: dtDays > 0) else { return }
        for i in 0..<nations.count where nations[i].isFounded {
            nations[i].resourceBonus = data.alive[i] ? data.gdpBonus[i] : 0.0
        }
        lastSupplyRatios = data.supplyRatio
        lastResourceProductionValue = data.productionValue
        // Treasury gold also receives every unit of mined gold not exported: the
        // exported part is already credited through the net trade balance. Keep
        // the gold-minting income separate so the government budget can show it
        // alongside taxes and trade.
        let goldIndex = ResourceType.gold.atlasIndex
        let goldValue = ResourceType.gold.baseValue
        let R = ResourceType.allCases.count
        var goldIncome = [Double](repeating: 0, count: nations.count)
        if goldIndex < R {
            for i in 0..<nations.count where i < data.alive.count && data.alive[i] {
                let gi = i * R + goldIndex
                if gi < data.mined.count {
                    let minted = max(0.0, data.mined[gi] - data.exported[gi])
                    goldIncome[i] = minted * goldValue
                }
            }
        }
        lastGoldMiningIncome = goldIncome
        lastResourceTradeBalance = data.netTradeBalance
    }

    /// Detailed resource report for one nation (mining, use, trade, amounts left
    /// in the ground and GDP bonus). Does not change any deposit.
    func resourceReport(forNationIndex idx: Int) -> NationResourceReport? {
        guard idx >= 0, idx < nations.count, let data = computeResourceEconomy(dtDays: 0, deplete: false) else { return nil }
        let types = data.types
        let R = data.R
        let base = idx * R
        var lines: [NationResourceLine] = []
        var totalMined = 0.0, totalFarmed = 0.0, totalUsed = 0.0, totalExported = 0.0, totalImported = 0.0
        var valueMined = 0.0, valueFarmed = 0.0, valueUsed = 0.0, valueExported = 0.0, valueImported = 0.0
        var totalRemaining = 0.0, valueRemaining = 0.0
        for ri in 0..<R {
            let t = types[ri]
            let m = data.mined[base + ri]
            let f = data.farmed[base + ri]
            let e = data.exported[base + ri]
            let im = data.imported[base + ri]
            let u = data.used[base + ri] + im
            let rem = data.remaining[base + ri]
            let initU = data.initial[base + ri]
            if m + f + u + e + im > 1e-6 || initU > 1e-6 {
                lines.append(NationResourceLine(type: t, mined: m, farmed: f, used: u, exported: e, imported: im, remaining: rem, initial: initU))
            }
            totalMined += m; totalFarmed += f; totalUsed += u; totalExported += e; totalImported += im
            valueMined += m * t.baseValue
            valueFarmed += f * t.baseValue
            valueUsed += u * t.baseValue
            valueExported += e * t.baseValue
            valueImported += im * t.baseValue
            totalRemaining += rem
            valueRemaining += rem * t.baseValue
        }
        lines.sort { a, b in
            let ca = ResourceCategory.allCases.firstIndex(of: a.type.category) ?? 0
            let cb = ResourceCategory.allCases.firstIndex(of: b.type.category) ?? 0
            if ca != cb { return ca < cb }
            return a.type.atlasIndex < b.type.atlasIndex
        }

        // Partner-by-partner flows, seeded with every trade link so partners with
        // no resource movement still show their link strength.
        var flows: [Int: (exports: [ResourceType: Double], imports: [ResourceType: Double], strength: Double)] = [:]
        for link in tradeLinks {
            let partner: Int
            if link.a == idx { partner = link.b }
            else if link.b == idx { partner = link.a }
            else { continue }
            guard partner >= 0, partner < nations.count else { continue }
            if var f = flows[partner] {
                f.strength = max(f.strength, link.strength)
                flows[partner] = f
            } else {
                flows[partner] = ([:], [:], link.strength)
            }
        }
        for tr in data.transfers {
            if tr.exporter == idx {
                let partner = tr.importer
                var f = flows[partner] ?? ([:], [:], 0)
                f.exports[types[tr.resourceIndex], default: 0] += tr.amount
                flows[partner] = f
            } else if tr.importer == idx {
                let partner = tr.exporter
                var f = flows[partner] ?? ([:], [:], 0)
                f.imports[types[tr.resourceIndex], default: 0] += tr.amount
                flows[partner] = f
            }
        }
        let tradeFlows: [NationTradeFlow] = flows.compactMap { (partner, f) -> NationTradeFlow? in
            guard partner >= 0, partner < nations.count else { return nil }
            let ex = f.exports.filter { $0.value > 1e-6 }
                .sorted { $0.key.atlasIndex < $1.key.atlasIndex }
                .map { ResourceTradeItem(type: $0.key, amount: $0.value) }
            let im = f.imports.filter { $0.value > 1e-6 }
                .sorted { $0.key.atlasIndex < $1.key.atlasIndex }
                .map { ResourceTradeItem(type: $0.key, amount: $0.value) }
            return NationTradeFlow(partnerIndex: partner, strength: f.strength, exports: ex, imports: im)
        }.sorted { ($0.exportValue + $0.importValue) > ($1.exportValue + $1.importValue) }

        return NationResourceReport(
            lines: lines,
            tradeFlows: tradeFlows,
            depositCount: data.depositCountByNation[idx],
            gdpBonus: data.alive[idx] ? data.gdpBonus[idx] : 0.0,
            totalMined: totalMined,
            totalFarmed: totalFarmed,
            totalUsed: totalUsed,
            totalExported: totalExported,
            totalImported: totalImported,
            valueMined: valueMined,
            valueFarmed: valueFarmed,
            valueUsed: valueUsed,
            valueExported: valueExported,
            valueImported: valueImported,
            totalRemaining: totalRemaining,
            valueRemaining: valueRemaining
        )
    }

    // MARK: Manufacturing

    /// Advances the manufacturing sector for all living nations: unlocks items
    /// whose technology is known, runs their small item research, produces goods
    /// from labour, experience and available input resources, records experience
    /// levels, surplus and production costs, and trades manufactured goods along
    /// trade links — buyers prefer experienced, cheaper producers and pay from
    /// their treasury when they have nothing to barter.
    private func updateManufacturing(dtDays: Double) {
        pendingManufacturingDays += dtDays
        guard pendingManufacturingDays >= 1.0 else { return }
        let dt = pendingManufacturingDays
        pendingManufacturingDays = 0
        let count = nations.count
        let types = ResourceType.allCases
        let R = types.count
        guard count > 0, R > 0 else { return }
        var alive = [Bool](repeating: false, count: count)
        for i in 0..<count { alive[i] = nations[i].isFounded && nations[i].isAlive }
        if manufacturingInputDemand.count != count * R {
            manufacturingInputDemand = [Double](repeating: 0, count: count * R)
        }
        var inputDemand = [Double](repeating: 0, count: count * R)
        var manufProductionValue = [Double](repeating: 0, count: count)
        let itemList = ManufacturingCatalog.items
        let supplyRatios = lastSupplyRatios.count == count * R ? lastSupplyRatios : []

        var states = [[Int: ManufacturedItemState]](repeating: [:], count: count)
        var imports = [[Int: Double]](repeating: [:], count: count)
        var populations = [Double](repeating: 0, count: count)
        var eras = [Int](repeating: 0, count: count)
        for i in 0..<count where alive[i] {
            states[i] = nations[i].manufactured ?? [:]
            populations[i] = max(nations[i].population, 50)
            eras[i] = nations[i].era
        }

        // Production for every unlocked item, keeping only the current item of
        // each product line: once a newer item in the same line finishes its small
        // item research and enters production, the older superseded item is dropped
        // from the nation's manufacturing list and its remaining stock.
        for i in 0..<count where alive[i] {
            let n = nations[i]
            let pop = populations[i]
            // Manufacturing is proportional to population: a 25-person settlement
            // makes roughly a hundredth of what a 2,500-person city makes.
            let labor = clampd(pop / 1000.0, 0.02, 60.0)
            let xpLabor = clampd(pow(pop / 1000.0, 0.35) * 1.2, 0.08, 4.0)

            var bestByLine: [Int: Int] = [:]
            for it in itemList {
                guard it.techIndex >= 0, it.techIndex < n.researched.count, n.researched[it.techIndex] else { continue }
                if let cur = bestByLine[it.line], cur > it.index { continue }
                bestByLine[it.line] = it.index
            }
            var bestActive: [Int: Bool] = [:]
            for (line, bidx) in bestByLine {
                guard bidx >= 0, bidx < itemList.count else { continue }
                let it = itemList[bidx]
                var st = states[i][bidx] ?? ManufacturedItemState(researchLeft: it.researchDays)
                if st.researchLeft > 0 { st.researchLeft = max(0.0, st.researchLeft - dt) }
                states[i][bidx] = st
                bestActive[line] = st.researchLeft <= 0
            }

            for it in itemList {
                guard it.techIndex >= 0, it.techIndex < n.researched.count, n.researched[it.techIndex] else { continue }
                guard let bidx = bestByLine[it.line] else { continue }
                let newestIsActive = bestActive[it.line] ?? false
                if newestIsActive && it.index != bidx {
                    states[i].removeValue(forKey: it.index)
                    imports[i].removeValue(forKey: it.index)
                    continue
                }
                if it.index == bidx && !newestIsActive {
                    continue   // new item is still in its small research; old item keeps producing
                }
                var st = states[i][it.index] ?? ManufacturedItemState(researchLeft: 0)
                if st.researchLeft > 0 {
                    st.researchLeft = max(0.0, st.researchLeft - dt)
                    if st.researchLeft > 0 {
                        states[i][it.index] = st
                        continue
                    }
                    st.researchLeft = 0
                }
                let internalDemand = it.demandPerCapita * pop
                var sat = 1.0
                for (res, qty) in it.inputs where qty > 0 {
                    let rr = supplyRatios.isEmpty ? 1.0 : supplyRatios[i * R + res.atlasIndex]
                    if rr < sat { sat = rr }
                }
                let expFactor = 1.0 + 0.03 * Double(min(st.level, 15))
                let planned = it.baseOutput * labor * expFactor
                // No free production without inputs: a nation must own, farm or
                // import every input resource an item needs. If the input supply is
                // short, production scales down proportionally (zero when absent).
                let actual = planned * clampd(sat, 0.0, 1.0)
                st.produced = actual
                let homeUse = min(actual, internalDemand)
                st.internalUse = homeUse
                st.surplus = max(0.0, actual - homeUse)
                st.exported = 0
                // Longer production and more people making the item build mastery.
                st.experience += actual * dt * xpLabor
                st.level = min(100, Int(sqrt(max(0.0, st.experience) / 5.0)))
                let quality = 1.0 - exp(-Double(st.level) / 10.0)
                let inputCostMult = 0.75 + 0.50 * (1.0 - sat)
                let expDiscount = 1.0 - 0.20 * min(Double(st.level) / 15.0, 1.0)
                st.cost = max(0.05, it.baseCost * inputCostMult * expDiscount)
                st.exportPrice = max(0.05, st.cost * (1.12 - 0.15 * quality))
                states[i][it.index] = st
                // Resource demand reflects what full production would need, so
                // missing inputs create demand that trade and the treasury can fill.
                manufProductionValue[i] += actual * st.exportPrice
                for (res, qty) in it.inputs where qty > 0 {
                    inputDemand[i * R + res.atlasIndex] += planned * qty
                }
            }
        }

        // Trade links (land, overland and sea) as partner adjacency.
        var partners = [Set<Int>](repeating: [], count: count)
        for link in tradeLinks {
            let a = min(link.a, link.b), b = max(link.a, link.b)
            guard a >= 0, b < count, a != b, alive[a], alive[b], !hasWar(a, b) else { continue }
            partners[a].insert(b)
            partners[b].insert(a)
        }

        // Manufactured-goods trade: for each item, importers short of goods (or
        // facing a cheaper import) buy from the best connected exporter by
        // experience quality per gold — so experienced, larger producers and cheap
        // local-resource producers win the export market.
        var balance = [Double](repeating: 0, count: count)
        for it in itemList {
            var exporters: [(nation: Int, price: Double, quality: Double)] = []
            for i in 0..<count where alive[i] {
                if let st = states[i][it.index], st.researchLeft <= 0, st.surplus > 0.005, st.exportPrice > 0 {
                    let q = 1.0 - exp(-Double(st.level) / 10.0)
                    exporters.append((i, st.exportPrice, q))
                }
            }
            if exporters.isEmpty { continue }
            let bestAnyPrice = exporters.map { $0.price }.min() ?? 0
            for j in 0..<count where alive[j] {
                if eras[j] < it.era { continue }
                let pop = populations[j]
                let demand = it.demandPerCapita * pop
                let stLocal = states[j][it.index]
                let localActive = (stLocal?.researchLeft ?? 1) <= 0
                let localProduced = localActive ? (stLocal?.produced ?? 0) : 0
                let localCost = localActive ? (stLocal?.cost ?? Double.greatestFiniteMagnitude) : Double.greatestFiniteMagnitude
                var need = max(0.0, demand - localProduced)
                if need <= 0.0001, localCost < Double.greatestFiniteMagnitude, bestAnyPrice < localCost * 0.90 {
                    need = demand * 0.20
                }
                if need <= 0.0001 { continue }
                var candidates = exporters.filter { $0.nation != j && partners[j].contains($0.nation) }
                if candidates.isEmpty { continue }
                candidates.sort { a, b in
                    let sa = (1.0 + 0.12 * a.quality) / max(a.price, 0.01)
                    let sb = (1.0 + 0.12 * b.quality) / max(b.price, 0.01)
                    return sa > sb
                }
                var remaining = need
                for c in candidates {
                    guard remaining > 0.0001 else { break }
                    guard var est = states[c.nation][it.index], est.surplus > 0.005 else { continue }
                    let take = min(remaining, est.surplus)
                    if take > 0.0001 {
                        est.surplus -= take
                        est.exported += take
                        states[c.nation][it.index] = est
                        imports[j][it.index, default: 0] += take
                        let value = take * c.price
                        balance[c.nation] += value
                        balance[j] -= value
                        remaining -= take
                    }
                }
            }
        }

        for i in 0..<count where alive[i] {
            var n = nations[i]
            n.manufactured = states[i]
            n.manufacturedImports = imports[i].isEmpty ? nil : imports[i]
            nations[i] = n
        }
        manufacturingInputDemand = inputDemand
        lastManufacturingBalance = balance
        lastManufacturingProductionValue = manufProductionValue
        revision += 1
    }

    // MARK: Advance

    func advance(dtDays: Double, weather w: WeatherSimulation) {
        guard worldLoaded, dtDays > 0 else { return }
        elapsedDays += dtDays
        guard !nations.isEmpty else { return }
        let hasLiving = nations.contains { $0.isFounded && $0.isAlive }
        guard hasLiving else { return }
        countCities()
        defer { countCities(); updateLeaders(); updateHouses(); updateFaiths() }
        advanceContinuous(dtDays: dtDays, weather: w)
        pendingSpatialDays += dtDays
        // Spatial work normally runs in 0.125-day chunks. Very large steps (year
        // speed: several days arrive per frame) widen the chunk so one call still
        // performs at most eight spatial updates instead of falling behind.
        let chunk = max(0.125, dtDays / 8.0)
        var loops = 0
        while pendingSpatialDays >= chunk && loops < 8 {
            let step = min(chunk, pendingSpatialDays)
            pendingSpatialDays -= step
            loops += 1
            spatialUpdate(dtDays: step, weather: w)
        }
    }

    /// Leaders grow old and die; the best of the candidates takes over at once.
    private func updateLeaders() {
        var pictured: [String: Int]?
        func faces() -> [String: Int] { var p: [String: Int] = [:]; for l in cities.compactMap(\.leader) + nations.compactMap(\.leader) { p[l.portrait, default: 0] += 1 }; return p }
        for ci in cities.indices {
            let owner = cities[ci].ownerIndex, era = nations.indices.contains(owner) ? nations[owner].era : 0
            guard CityLeadership.needsAttention(cities[ci], day: elapsedDays, era: era) else { continue }
            if pictured == nil { pictured = faces() }
            let before = cities[ci].leader?.portrait, cell = cities[ci].cellIndex, biome = weather.flatMap { $0.biome.indices.contains(cell) ? Biome(rawValue: $0.biome[cell]) : nil } ?? .grassland
            CityLeadership.attend(&cities[ci], day: elapsedDays, era: era, biome: biome, pictured: pictured!)
            if let now = cities[ci].leader?.portrait, now != before { pictured![now, default: 0] += 1; if let b = before { pictured![b, default: 1] -= 1 } }
            revision += 1
        }
        for i in nations.indices where NationLeadership.needsAttention(nations[i], day: elapsedDays) {
            let home = nations[i].capitalCityID.flatMap { city(id: $0) } ?? cities.first { $0.ownerIndex == i }; if home == nil, nations[i].isAlive { continue }
            if pictured == nil { pictured = faces() }; NationLeadership.attend(&nations[i], capital: home, day: elapsedDays, biome: home.map(biome(ofCity:)) ?? .grassland, pictured: pictured!); if let l = nations[i].leader { pictured![l.portrait, default: 0] += 1 }
            revision += 1
        }
    }

    private func biome(ofCity c: City) -> Biome { weather.flatMap { $0.biome.indices.contains(c.cellIndex) ? Biome(rawValue: $0.biome[c.cellIndex]) : nil } ?? .grassland }
    /// Gives every new city the beliefs of those who founded it and, once a month, lets faiths spread, fade and arise.
    private func updateFaiths() {
        walkSouls()
        func alive(_ i: Int) -> Bool { nations.indices.contains(i) && nations[i].isFounded && nations[i].isAlive }
        for ci in cities.indices where cities[ci].faiths?.isEmpty != false && alive(cities[ci].ownerIndex) {
            let c = cities[ci], kin = cities.indices.filter { $0 != ci && cities[$0].ownerIndex == c.ownerIndex && cities[$0].faiths?.isEmpty == false }
            func d(_ k: Int) -> Double { let a = cities[k], x = abs(a.lon - c.lon); return abs(a.lat - c.lat) + min(x, 360 - x) * cos(c.lat * .pi / 180) }
            if let k = kin.min(by: { d($0) < d($1) }) { cities[ci].faiths = cities[k].faiths!.map { FaithShare(faith: $0.faith, share: $0.share, since: c.foundedDay) } }
            else {
                var h: UInt64 = 0xcbf2_9ce4_8422_2325; for b in c.id.uuidString.utf8 { h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01b3 }; var r = SplitMix64(seed: h)
                let f = FaithHistory.first(era: nations[c.ownerIndex].era, biome: biome(ofCity: c), city: c.name, day: c.foundedDay, &r); faiths.append(f); cities[ci].faiths = [FaithShare(faith: f.id, share: 1, since: c.foundedDay)]
            }
            FaithHistory.settle(&cities[ci].faiths!, day: c.foundedDay); revision += 1
        }
        if cities.contains(where: { $0.faiths != nil && $0.census == nil }) { count() }
        guard let last = faithDay, elapsedDays >= last else { faithDay = elapsedDays; return }
        let years = (elapsedDays - last) / 365.2425; guard years >= 1.0 / 12 else { return }; faithDay = elapsedDays
        let known = Dictionary(faiths.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), before = cities
        // Where a saint is, people listen; and a faith whose saint lives, or that is young, is not forgotten for being small.
        let told = Set(cities.flatMap { ($0.souls ?? []).filter { $0.preaching(elapsedDays) }.compactMap(\.faith) })
        var gifts: [UUID: [UUID: Double]] = [:]; for f in faiths { if let s = f.saint { gifts[s.city, default: [:]][f.id] = Saint.gift(s.persuasion) } }; for c in cities { for s in c.souls ?? [] { if let f = s.faith, s.preaching(elapsedDays) { gifts[c.id, default: [:]][f] = max(gifts[c.id]?[f] ?? 0, 0.6 * Saint.gift(s.persuasion)) } } }; let keep = Set(faiths.filter { told.contains($0.id) || $0.saint != nil || $0.byPlayer == true && elapsedDays - $0.bornDay < 80 * 365.2425 }.map(\.id))
        for ci in cities.indices where alive(cities[ci].ownerIndex) {
            guard var mine = cities[ci].faiths else { continue }; let c = before[ci]; var near: [([FaithShare], Double)] = []
            for (k, o) in before.enumerated() where k != ci { guard let f = o.faiths else { continue }; let x = abs(o.lon - c.lon), d = abs(o.lat - c.lat) + min(x, 360 - x) * cos(c.lat * .pi / 180), own = o.ownerIndex == c.ownerIndex; if own || d < 18 { near.append((f, (own ? 1 : 0.25) / (1 + d / 6))) } }
            FaithHistory.step(&mine, faiths: known, era: nations[c.ownerIndex].era, day: elapsedDays, years: years, near: near, city: c.id, gift: gifts[c.id] ?? [:], keep: keep); cities[ci].faiths = mine
        }
        walkSaints(years); walkPreachers(years)
        // Now and then someone somewhere hears a new voice.
        for i in nations.indices where alive(i) && nations[i].population > 400 {
            var r = SplitMix64(seed: UInt64(bitPattern: Int64(elapsedDays * 24)) ^ UInt64(i) &* 0x9E37_79B9_7F4A_7C15); guard Double(r.nextFloat()) < years * 0.0016 else { continue }
            let own = cities.indices.filter { cities[$0].ownerIndex == i }; guard !own.isEmpty else { continue }; let ci = own[Int(r.next() % UInt64(own.count))], now = known[cities[ci].faiths?.first?.faith ?? UUID()]?.form ?? .spirits, e = nations[i].era, x = r.nextFloat()
            let form: FaithForm = now == .spirits ? .idols : now == .idols ? (e >= 1 ? .gods : .spirits) : now == .gods ? (e >= 2 ? .one : .gods) : x < 0.7 ? .one : .gods
            bring(FaithHistory.make(form, biome: biome(ofCity: cities[ci]), city: cities[ci].name, day: elapsedDays, &r), to: ci, share: 0.04)
        }
        count(); let held = Set(cities.flatMap { ($0.faiths ?? []).map(\.faith) + ($0.census ?? []).flatMap { $0.shares.keys } }).union(faiths.filter { $0.saint != nil }.map(\.id)).union(cities.flatMap { ($0.souls ?? []).compactMap(\.faith) }); faiths.removeAll { !held.contains($0.id) }; revision += 1
    }
    private func bring(_ f: Faith, to ci: Int, share: Double) {
        faiths.append(f); var c = cities[ci].faiths ?? []; for i in c.indices { c[i].share *= 1 - share }; c.append(FaithShare(faith: f.id, share: share, since: elapsedDays)); FaithHistory.settle(&c, day: elapsedDays); cities[ci].faiths = c; revision += 1
    }
    /// Writes down how many live in each city and what they believe.
    private func count() { for ci in cities.indices { guard let f = cities[ci].faiths, cities[ci].population >= 1 else { continue }; var l = cities[ci].census ?? []; FaithCensus.add(&l, day: elapsedDays, people: cities[ci].population, faiths: f); if l != cities[ci].census { cities[ci].census = l } } }
    private func share(_ ci: Int, _ f: UUID) -> Double { cities[ci].faiths?.first { $0.faith == f }?.share ?? 0 }
    /// `more` of everyone joins a faith, out of all the others alike.
    private func win(_ ci: Int, _ f: UUID, _ more: Double) {
        guard var c = cities[ci].faiths, more > 0 else { return }; let old = share(ci, f), new = min(0.97, old + more), k = (1 - new) / max(1e-9, 1 - old); for i in c.indices where c[i].faith != f { c[i].share *= k }
        if let i = c.firstIndex(where: { $0.faith == f }) { c[i].share = new } else { c.append(FaithShare(faith: f, share: new, since: elapsedDays)) }; FaithHistory.settle(&c, day: elapsedDays, keep: [f]); cities[ci].faiths = c
    }
    /// People whom God sent to preach win others where they live, for as long as they live.
    private func walkPreachers(_ years: Double) {
        for ci in cities.indices { for si in (cities[ci].souls ?? []).indices { let s = cities[ci].souls![si]; guard s.preaching(elapsedDays), let id = s.faith, let f = faith(id) else { continue }
            let p = max(1, cities[ci].population), now = share(ci, id), room = max(0, 1 - now / FaithHistory.reach(f, city: cities[ci].id)); win(ci, id, min(0.004 * years, (2 + 8 * s.persuasion) * years / p) * room)
            cities[ci].souls![si].won += max(0, share(ci, id) - now) * p + now * p * (1 - exp(-FaithHistory.pace * 0.6 * Saint.gift(s.persuasion) * room * years)) } }
    }

    // MARK: People who have talked with God

    /// Where someone is remembered: the place in the list of cities, and in the list of its people.
    private func soulAt(_ key: UInt64) -> (Int, Int)? { for ci in cities.indices { if let k = cities[ci].souls?.firstIndex(where: { $0.key == key }) { return (ci, k) } }; return nil }
    func soul(_ key: UInt64) -> CitySoul? { soulAt(key).map { cities[$0.0].souls![$0.1] } }
    func soulCity(_ key: UInt64) -> City? { soulAt(key).map { cities[$0.0] } }

    /// Something said between God and someone of a city. Whoever is spoken to for the first time is remembered from then on.
    @discardableResult
    func addSoulWord(cityID: UUID, key: UInt64, life: CityLife?, byGod: Bool, text: String) -> Bool {
        if soulAt(key) == nil, let life, let ci = cityIndex(id: cityID) {
            var s = CitySoul(key: key, life: life), r = SplitMix64(seed: key ^ 0xFA17), x = Double(r.nextFloat()); s.faith = (cities[ci].faiths ?? []).first { x -= $0.share; return x <= 0 }?.faith ?? cities[ci].faiths?.first?.faith
            var all = cities[ci].souls ?? []; if all.count >= 80, let i = all.indices.filter({ all[$0].life.dies < elapsedDays || !all[$0].moved && all[$0].preaches == nil }).min(by: { (all[$0].talk.last?.day ?? 0) < (all[$1].talk.last?.day ?? 0) }) { all.remove(at: i) }; all.append(s); cities[ci].souls = all
        }
        guard let (ci, k) = soulAt(key) else { return false }
        if let w = life?.who, let c = w.closet, cities[ci].souls![k].life.who.closet?.fits(era: w.era, child: w.child, female: w.female) != true { cities[ci].souls![k].life.own(c) }
        // What the city has seen of them since is part of their life too.
        if let life, life.events.count > cities[ci].souls![k].life.events.count { cities[ci].souls![k].life = life; cities[ci].souls![k].stamp += 1 }
        cities[ci].souls![k].talk = Array((cities[ci].souls![k].talk + [LeaderWord(visitor: byGod, text: text, day: elapsedDays)]).suffix(80)); revision += 1; return true
    }

    /// The nearest cities of other peoples, as someone in this city would have heard of them.
    func peoples(near c: City, most: Int = 6) -> [City] {
        func d(_ q: City) -> Double { Self.distanceDegrees(lat1: c.lat, lon1: c.lon, lat2: q.lat, lon2: q.lon) }
        var seen = Set<Int>(); return cities.filter { $0.id != c.id && $0.ownerIndex != c.ownerIndex && nations.indices.contains($0.ownerIndex) && nations[$0.ownerIndex].isAlive }.sorted { d($0) < d($1) }.filter { seen.insert($0.ownerIndex).inserted }.prefix(most).map { $0 }
    }
    private func destination(_ name: String, from c: City) -> City? {
        func plain(_ s: String) -> String { s.lowercased().folding(options: .diacriticInsensitive, locale: nil).replacingOccurrences(of: "^the ", with: "", options: .regularExpression) }
        func d(_ q: City) -> Double { Self.distanceDegrees(lat1: c.lat, lon1: c.lon, lat2: q.lat, lon2: q.lon) }
        let n = plain(name), others = cities.filter { $0.id != c.id && nations.indices.contains($0.ownerIndex) }.sorted { d($0) < d($1) }; func fits(_ s: String) -> Bool { let p = plain(s); return n.count > 2 && (p == n || p.contains(n) || n.contains(p) || n.contains(p.split(separator: " ").first.map(String.init) ?? p)) }
        return others.first { plain($0.name) == n } ?? others.first { $0.ownerIndex != c.ownerIndex && fits(nations[$0.ownerIndex].name) } ?? others.first { fits($0.name) } ?? peoples(near: c, most: 1).first ?? others.first
    }

    /// Carries out what God asked of someone, and tells what there is to be seen of it.
    /// `spouse`: whoever of the town the streets have found for a marriage.
    func obey(_ key: UInt64, _ orders: [SoulOrder], spouse: CityLife? = nil) -> [SoulTask] {
        guard let (ci, k) = soulAt(key) else { return [] }; var s = cities[ci].souls![k], out: [SoulTask] = []; let day = elapsedDays, c = cities[ci], era = nations.indices.contains(c.ownerIndex) ? nations[c.ownerIndex].era : 0, before = s.stamp; guard day < s.life.dies else { return [] }
        var bond: (UInt64, CityLife)?, closet = s.life.who.closet, lacks: [String] = [], on: [String] = [], off: [String] = []
        for o in orders {
            switch o {
            case .wear(let t): if let r = closet?.wear(t) { on += r.on; lacks += r.lacks }
            case .takeOff(let t): if let r = closet?.takeOff(t) { off += r.off; lacks += r.lacks }
            case .act(let a): if let q = SoulOrder.acts[a], s.journey == nil { out.append(.act(q.clips, q.doing, q.seconds)) }
            case .deed(let t): s.life.note(day, t.prefix(1).uppercased() + t.dropFirst() + (t.lowercased().contains("god") ? "" : ", as God had asked"), "sun.max.fill")
            case .secret(let t): let new = s.secret == nil; s.secret = t; if new { s.life.note(day, "Told God a secret", "lock.open.fill") }
            case .nameChild(let n, let girl):
                if s.life.age(day) < 14 || s.life.who.child { continue }
                if s.life.nameNext(n, female: girl, day: day) { s.nextChild = nil; s.life.note(day, "God chose the name \(n) for the next child", "sparkles") } else { s.nextChild = .init(name: n, female: girl); s.life.note(day, "God chose the name \(n) for a child yet to come", "sparkles") }
            case .marry(let n):
                guard s.journey == nil || spouse == nil, s.life.marry(n, day: day, to: spouse?.kin) else { continue }; if let w = s.nextChild, s.life.nameNext(w.name, female: w.female, day: day) { s.nextChild = nil }
                // The other marries as well, and is remembered from now on.
                if var q = spouse, q.who.key != key { let k2 = q.who.key; if let old = soul(k2) { q = old.life }; if q.marry(nil, day: day, to: s.life.kin, brood: s.life.children.filter { $0.born > day }) {
                    bond = (k2, q); out.append(.wed(SoulWedding(name: s.life.name, mate: q.name, mateKey: k2, worship: s.faith.flatMap { creed($0, ci) }, persuasion: s.persuasion))) } }
            case .gather, .centre: break
            case .preach(let n, let form):
                func plain(_ t: String) -> String { t.lowercased().replacingOccurrences(of: "^the ", with: "", options: .regularExpression) }; let id: UUID, name: String
                if let f = faiths.first(where: { plain($0.name) == plain(n) }) ?? faiths.first(where: { plain($0.name).count > 3 && (plain(n).contains(plain($0.name)) || plain($0.name).contains(plain(n))) }) { id = f.id; name = f.name; if s.journey == nil { win(ci, id, FaithHistory.handful(c.population, 3)) } }
                else { var r = SplitMix64(seed: key ^ UInt64(bitPattern: Int64(day))); var f = FaithHistory.make(form ?? .one, biome: biome(ofCity: c), city: c.name, day: day, &r); f.name = n; guard introduceFaith(f, cityID: c.id) else { continue }; id = f.id; name = n }
                if s.faith != id { s.won = 0 }; s.faith = id; s.preaches = day; s.life.note(day, "God sent \(s.life.who.female ? "her" : "him") to spread \(name)", "megaphone.fill"); if s.journey == nil { out.append(.act(["Hail", "Talk", "Bless", "Talk"], "telling people about \(name)", 150)) }
            case .leave, .join:
                guard s.journey == nil else { continue }; var to: City?; if case .join(let n) = o { to = destination(n, from: c) }
                // Children do not go alone, and the youngest go with their parents.
                let party = s.life.who.child ? 1 + (s.life.who.parent == nil ? 0 : 1) : 1 + s.life.who.children.count, far = to.map { Self.distanceDegrees(lat1: c.lat, lon1: c.lon, lat2: $0.lat, lon2: $0.lon) * 111 } ?? 0, people = to.map { nations[$0.ownerIndex].name } ?? ""
                s.journey = .init(day: day, from: c.name, to: to?.id, place: to?.name ?? "the wild", people: people, arrives: day + far / (era < 9 ? 25 : era < 11 ? 250 : 900), ran: to == nil, party: party)
                s.life.note(day, to.map { "Left \(c.name) to join the \(people) at \($0.name), because God had asked it" } ?? "Ran away from \(c.name), because God had asked it", "figure.run")
                cities[ci].population = max(25, cities[ci].population - Double(party)); let keys = [key] + (s.life.who.child ? [s.life.who.parent].compactMap { $0 } : s.life.who.children.map(\.key)); cities[ci].gone = Array(((cities[ci].gone ?? []).filter { day - $0.day < 120 * 365.2425 } + keys.map { CityGone(key: $0, day: day) }).suffix(300))
                out.append(.go(run: to == nil, doing: to.map { "leaving for \($0.name)" } ?? "running away from \(c.name)"))
            }
        }
        // Calling people together, for the religion they were sent to spread or the one they hold.
        for o in orders { guard s.journey == nil else { break }; switch o {
            case .gather(let t):
                let low = t.lowercased(), named = faiths.first { $0.name.count > 3 && low.contains($0.name.lowercased()) }, holy = ["god", "gods", "faith", "religion", "spirit", "spirits", "pray", "prayer", "heaven"].contains { w in low.range(of: "\\b\(w)\\b", options: .regularExpression) != nil }, f = named?.id ?? (holy || orders.contains { if case .preach = $0 { return true }; return false } ? s.faith : nil)
                out.removeAll { if case .act(let c, _, _) = $0 { return c.first == "Hail" && c.contains("Talk") }; return false }; s.life.note(day, "Called the people of \(c.name) together to speak about \(t), as God had asked", "person.3.fill"); out.append(.gather(SoulGathering(name: s.life.name, topic: t, worship: f.flatMap { creed($0, ci) }, persuasion: s.persuasion)))
            case .centre: out.append(.gather(SoulGathering(name: s.life.name, topic: "", worship: nil, persuasion: s.persuasion, invites: false)))
            default: break } }
        // Clothes that are owned are changed; for the rest there is nothing to be done.
        if let c = closet, c != s.life.who.closet {
            s.life.own(c); let new = on.filter { n in c.wearing.contains { $0.name == n } }; s.life.note(day, (new.isEmpty ? "Took off the \(off.joined(separator: " and the "))" : "Put on the \(new.joined(separator: " and the "))") + " at God's word", "tshirt.fill"); if s.journey == nil { out.append(.dress(c)) }
        }
        if !lacks.isEmpty { out.append(.lacks(lacks.joined(separator: " or "))) }
        if orders.contains(where: { if case .act = $0 { return false }; return true }) { s.stamp = before + 1 }; cities[ci].souls![k] = s
        if let (k2, l) = bond { if soulAt(k2) == nil { addSoulWord(cityID: c.id, key: k2, life: l, byGod: true, text: "You shall marry \(s.life.name).") }; if let (cj, j) = soulAt(k2) { cities[cj].souls![j].life = l; cities[cj].souls![j].stamp += 1 } }
        count(); revision += 1; return out
    }
    private func creed(_ id: UUID, _ ci: Int) -> CityWorship? { faith(id).map { f in CityWorship(faith: f.id, name: f.name, form: f.form, house: f.worship, teachings: f.teachings, share: ((cities[ci].faiths?.first { $0.faith == id }?.share ?? 0) * 20).rounded() / 20, begun: -1e6) } }
    /// What came of a gathering or a wedding: written into the lives of those who called it, and those who were won over count.
    func gathered(_ r: SoulReport) {
        for k in [r.host, r.mate].compactMap({ $0 }) { guard let (ci, j) = soulAt(k) else { continue }; var s = cities[ci].souls![j]; guard elapsedDays < s.life.dies else { continue }
            if r.wedding { s.life.note(elapsedDays, r.came == 0 ? "Nobody came to the wedding" : "\(r.came) \(r.came == 1 ? "guest" : "guests") came to the wedding at \(r.place)", "heart") }
            else { s.life.note(elapsedDays, r.came == 0 ? "Nobody of the \(r.asked) who were asked came to listen" : "\(r.came) of \(r.asked) came to \(r.place) to listen\(r.won > 0 ? "; \(r.won) \(r.won == 1 ? "was" : "were") won over" : "")", "person.3.fill"); if let f = r.faith, r.won > 0 { win(ci, f, Double(r.won) / max(1, cities[ci].population)); if s.faith == f { s.won += Double(r.won) } } }
            s.stamp += 1; cities[ci].souls![j] = s }
        count(); revision += 1
    }
    /// Writes into the life of someone who is remembered. False when nobody has talked with them.
    func remember(_ m: SoulMemory) -> Bool { guard let (ci, j) = soulAt(m.key) else { return false }; cities[ci].souls![j].life.note(elapsedDays, m.text, m.mark); cities[ci].souls![j].stamp += 1; revision += 1; return true }
    /// Those on the road arrive and settle down.
    private func walkSouls() {
        for ci in cities.indices { guard let all = cities[ci].souls, all.contains(where: { $0.journey?.to != nil }) else { continue }
            for s0 in all { guard let j = s0.journey, let to = j.to, elapsedDays >= j.arrives || cityIndex(id: to) == nil else { continue }; var s = s0
                guard elapsedDays < s.life.dies else { continue }
                guard let di = cityIndex(id: to), di != ci else { if let k = cities[ci].souls?.firstIndex(where: { $0.key == s.key }) { cities[ci].souls![k].journey?.to = nil; cities[ci].souls![k].stamp += 1 }; continue }
                s.journey = nil; s.moved = true; s.stamp += 1; s.life.note(j.arrives, "Came to \(cities[di].name) and was taken in by the \(nations.indices.contains(cities[di].ownerIndex) ? nations[cities[di].ownerIndex].name : j.people)", "hand.wave.fill")
                cities[ci].souls!.removeAll { $0.key == s.key }; cities[di].souls = (cities[di].souls ?? []) + [s]; cities[di].population += Double(j.party)
                if let f = s.faith, s.preaches != nil, share(di, f) <= 0 { win(di, f, FaithHistory.handful(cities[di].population, 3)) }; revision += 1 } }
    }
    /// Someone of a city whom God sent to preach: the last one who was.
    func herald(cityID: UUID) -> CityPreacher? {
        guard let ci = cityIndex(id: cityID) else { return nil }; let c = cities[ci]; guard let s = (c.souls ?? []).filter({ $0.preaching(elapsedDays) && !$0.life.who.child }).max(by: { $0.preaches! < $1.preaches! }), let f = s.faith.flatMap({ faith($0) }) else { return nil }
        return CityPreacher(name: s.life.name, female: s.life.who.female, worship: CityWorship(faith: f.id, name: f.name, form: f.form, house: f.worship, teachings: f.teachings, share: ((c.faiths?.first { $0.faith == f.id }?.share ?? 0) * 20).rounded() / 20, begun: -1e6), key: s.key)
    }

    /// Saints win people one by one where they are, go on to the next city when their word has taken root, grow old and die.
    private func walkSaints(_ years: Double) {
        func gap(_ a: City, _ b: City) -> Double { let x = abs(a.lon - b.lon); return abs(a.lat - b.lat) + min(x, 360 - x) * cos(b.lat * .pi / 180) }
        for fi in faiths.indices {
            guard var s = faiths[fi].saint, let last = faiths[fi].saints?.indices.last else { continue }; let f = faiths[fi]; defer { faiths[fi].saints![last] = s }
            if elapsedDays >= s.person.diesDay { s.died = s.person.diesDay; continue }
            guard let ci = cities.firstIndex(where: { $0.id == s.city }) ?? cities.indices.max(by: { share($0, f.id) < share($1, f.id) }) else { continue }; if cities[ci].id != s.city { s.city = cities[ci].id; s.place = cities[ci].name; s.arrived = elapsedDays }
            let c = cities[ci], p = max(1, c.population), now = share(ci, f.id), room = max(0, 1 - now / FaithHistory.reach(f, city: c.id)), heard = min(0.005 * years, (4 + 16 * s.persuasion) * years / p) * room; win(ci, f.id, heard)
            s.won += max(0, share(ci, f.id) - now) * p + now * p * (1 - exp(-FaithHistory.pace * Saint.gift(s.persuasion) * room * years)); let stay = (elapsedDays - s.arrived) / 365.2425; guard now > 0.10 && stay > 4 || stay > 7 else { continue }
            // To the nearest place that has not heard it yet: the saint's own people first, then the neighbours.
            let open = cities.indices.filter { k in k != ci && cities[k].faiths != nil && nations.indices.contains(cities[k].ownerIndex) && nations[cities[k].ownerIndex].isAlive && (cities[k].ownerIndex == c.ownerIndex || gap(c, cities[k]) < 55 + 16 * Double(nations[c.ownerIndex].era)) }; if open.isEmpty { continue }
            let fresh = open.filter { !s.visited.contains(cities[$0].id) }; if fresh.isEmpty { s.visited = [c.id] }; let next = (fresh.isEmpty ? open : fresh).min { a, b in func cost(_ k: Int) -> Double { (gap(c, cities[k]) + 1) * (cities[k].ownerIndex == c.ownerIndex ? 1 : 1.6) * (1 + 4 * share(k, f.id)) }; return cost(a) < cost(b) }!
            s.city = cities[next].id; s.place = cities[next].name; s.arrived = elapsedDays; s.visited.append(s.city); let few = FaithHistory.handful(cities[next].population, 4); if share(next, f.id) < few { win(next, f.id, few) }
        }
    }
    /// People of whom the player can make a saint.
    func saintCandidates(cityID: UUID) -> [CityLeader] {
        guard let ci = cityIndex(id: cityID) else { return [] }; let c = cities[ci]; return CityLeadership.saints(for: c, day: elapsedDays, era: nations.indices.contains(c.ownerIndex) ? nations[c.ownerIndex].era : 0, biome: biome(ofCity: c))
    }
    /// The player brings a new religion to a city: at first only the saint and a handful of others follow it.
    @discardableResult
    func introduceFaith(_ f: Faith, cityID: UUID, saint p: CityLeader? = nil) -> Bool {
        guard let ci = cityIndex(id: cityID) else { return false }; var f = f; f.bornDay = elapsedDays; f.birthplace = cities[ci].name; f.byPlayer = true; f.saints = nil; if let p { f.saints = [saint(p, in: cities[ci])] }
        faiths.append(f); let few = FaithHistory.handful(cities[ci].population); var c = cities[ci].faiths ?? []; for i in c.indices { c[i].share *= 1 - few }; c.append(FaithShare(faith: f.id, share: few, since: elapsedDays)); FaithHistory.settle(&c, day: elapsedDays, keep: [f.id]); cities[ci].faiths = c; count(); revision += 1; return true
    }
    private func saint(_ p: CityLeader, in c: City) -> Saint { Saint(person: p, since: elapsedDays, city: c.id, place: c.name, arrived: elapsedDays, visited: [c.id]) }
    /// Chooses who carries a religion on when it has nobody.
    @discardableResult
    func canonize(_ p: CityLeader, faith id: UUID, cityID: UUID) -> Bool {
        guard let i = faiths.firstIndex(where: { $0.id == id }), faiths[i].saint == nil, let ci = cityIndex(id: cityID) else { return false }; faiths[i].saints = ((faiths[i].saints ?? []) + [saint(p, in: cities[ci])]).suffix(12); revision += 1; return true
    }
    /// The saint who is in a city now.
    func preacher(cityID: UUID) -> CityPreacher? {
        guard let f = faiths.first(where: { $0.saint?.city == cityID }), let s = f.saint, let c = cityIndex(id: cityID).map({ cities[$0] }) else { return nil }
        return CityPreacher(name: s.name, female: s.person.female, worship: CityWorship(faith: f.id, name: f.name, form: f.form, house: f.worship, teachings: f.teachings, share: ((c.faiths?.first { $0.faith == f.id }?.share ?? 0) * 20).rounded() / 20, begun: -1e6))
    }
    /// The player teaches the followers of a religion something new, or has them give something up.
    @discardableResult
    func teach(_ id: UUID, teachings: [FaithTeaching], sayings: [String]) -> Bool {
        guard let i = faiths.firstIndex(where: { $0.id == id }) else { return false }; faiths[i].teachings = teachings; faiths[i].sayings = sayings.isEmpty ? nil : sayings; faiths[i].byPlayer = true; revision += 1; return true
    }
    func faith(_ id: UUID) -> Faith? { faiths.first { $0.id == id } }
    /// The places of worship a city has, in the order in which they were begun.
    func cityWorship(id: UUID) -> [CityWorship] {
        guard let ci = cityIndex(id: id) else { return [] }; let c = cities[ci], shift = Double(WeatherSimulation.startDayOfYear) + (c.lat >= 0 ? 0 : 182.5)
        return (c.faiths ?? []).compactMap { s in guard let b = s.housed, let f = faith(s.faith) else { return nil }; return CityWorship(faith: f.id, name: f.name, form: f.form, house: f.worship, teachings: f.teachings, share: (s.share * 20).rounded() / 20, begun: b + shift) }.sorted { ($0.begun, $1.share) < ($1.begun, $0.share) }.prefix(5).map { $0 }
    }

    /// Halls, arenas, graveyards and the like, in the order in which they were begun.
    func cityVenues(id: UUID) -> [CityVenueSite] {
        guard let ci = cityIndex(id: id) else { return [] }; let c = cities[ci], shift = Double(WeatherSimulation.startDayOfYear) + (c.lat >= 0 ? 0 : 182.5)
        return (c.venues?.list ?? []).map { CityVenueSite(kind: $0.kind, begun: $0.begun + shift, worn: $0.condition < 0.6) }.sorted { $0.begun < $1.begun }
    }

    /// The player hands a city to one of its candidates. The former leader joins the candidates in turn.
    @discardableResult
    func selectLeader(cityID: UUID, candidateID: UUID) -> Bool {
        guard let ci = cityIndex(id: cityID), CityLeadership.appoint(candidateID, in: &cities[ci], day: elapsedDays) else { return false }
        updateLeaders(); revision += 1
        return true
    }

    /// The player puts one of the candidates at the head of a nation. The former leader joins the candidates in turn.
    @discardableResult
    func selectNationLeader(nationID: UUID, candidateID: UUID) -> Bool {
        guard let i = nations.firstIndex(where: { $0.id == nationID }), let home = nations[i].capitalCityID.flatMap({ city(id: $0) }) ?? cities.first(where: { $0.ownerIndex == i }), NationLeadership.appoint(candidateID, in: &nations[i], capital: home, day: elapsedDays) else { return false }
        updateLeaders(); revision += 1
        return true
    }

    // MARK: The word of God to those who lead nations

    private func bound(_ a: Int, _ k: NationDecree.Kind, _ b: Int) -> Bool { nations[a].ordered(k, nations[b].id) }
    /// Whether God's word keeps one nation from attacking another.
    func forbidden(attacker a: Int, defender b: Int) -> Bool { nations[a].ordered(.peaceful) || bound(a, .spare, b) || bound(a, .friend, b) || bound(b, .friend, a) }
    private func barred(_ a: Int, _ b: Int) -> Bool { bound(a, .embargo, b) || bound(b, .embargo, a) }
    private func commanded(_ w: CivWar) -> Bool { bound(w.attacker, .war, w.defender) || bound(w.defender, .war, w.attacker) }
    private func living(_ i: Int) -> Bool { nations[i].isFounded && nations[i].isAlive }

    /// Trade that God ordered stays strong, and trade that God forbade does not grow again.
    private func keepTrade() {
        for a in nations.indices where living(a) { for d in nations[a].decrees ?? [] { guard let b = d.nation.flatMap({ nationIndex(id: $0) }) else { continue }; let lo = min(a, b), hi = max(a, b)
            switch d.kind {
            case .embargo: tradeLinks.removeAll { $0.a == lo && $0.b == hi }
            case .trade, .friend: if let k = tradeLinks.firstIndex(where: { $0.a == lo && $0.b == hi }) { tradeLinks[k].strength = max(tradeLinks[k].strength, d.kind == .trade ? 0.7 : 0.4) }
            default: break } } }
    }

    /// Something said between God and the leader of a nation. False when that leader no longer leads.
    @discardableResult
    func addNationWord(nationID: UUID, leaderID: UUID, byGod: Bool, text: String) -> Bool {
        guard let i = nationIndex(id: nationID), nations[i].leader?.id == leaderID else { return false }
        nations[i].leader!.talk = Array(((nations[i].leader!.talk ?? []) + [LeaderWord(visitor: byGod, text: text, day: elapsedDays)]).suffix(120)); revision += 1; return true
    }
    /// Writes under a leader's last words what came of them.
    func noteDone(nationID: UUID, leaderID: UUID, _ done: [String]) {
        guard !done.isEmpty, let i = nationIndex(id: nationID) else { return }
        func mark(_ l: inout CityLeader) { if let k = l.talk?.indices.last { l.talk![k].done = done } }
        if nations[i].leader?.id == leaderID { mark(&nations[i].leader!) } else if let k = nations[i].leaderCandidates?.firstIndex(where: { $0.id == leaderID }) { mark(&nations[i].leaderCandidates![k]) }; revision += 1
    }
    private func deed(_ i: Int, _ text: String) { nations[i].deeds = Array(((nations[i].deeds ?? []) + [NationDeed(day: elapsedDays, text: text)]).suffix(80)) }

    /// The nations someone means: by name, or everyone and the neighbours.
    private func meant(_ s: String, by i: Int) -> [Int] {
        func plain(_ s: String) -> String { s.lowercased().folding(options: .diacriticInsensitive, locale: nil).replacingOccurrences(of: "^the ", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
        let n = plain(s), others = nations.indices.filter { $0 != i && living($0) }; guard !n.isEmpty else { return [] }
        if n.contains("neighbo") { return landNeighbours(ofNationIndex: i) }; if ["everyone", "everybody", "all", "all nations", "anyone", "others"].contains(n) { return others }
        let first = { (k: Int) in RoyalHouse.first(plain(self.nations[k].name)) }
        return (others.first { plain(nations[$0].name) == n } ?? others.first { plain(nations[$0].name).contains(n) && n.count > 2 || n.contains(plain(nations[$0].name)) } ?? others.first { first($0) == RoyalHouse.first(n) } ?? others.first { k in nations[k].leader.map { plain($0.name) == n } ?? false }).map { [$0] } ?? []
    }
    private func decree(_ i: Int, _ k: NationDecree.Kind, _ b: Int? = nil, goods: [String]? = nil, tech: Int? = nil, key: String? = nil, value: Double? = nil) {
        let other = b.map { nations[$0].id }; var l = nations[i].decrees ?? []; l.removeAll { $0.kind == k && $0.nation == other && $0.key == key }
        l.append(NationDecree(kind: k, nation: other, goods: goods, tech: tech, key: key, value: value, day: elapsedDays)); nations[i].decrees = l
    }
    private func lift(_ i: Int, _ kinds: [NationDecree.Kind], _ b: Int? = nil) { let other = b.map { nations[$0].id }; nations[i].decrees?.removeAll { kinds.contains($0.kind) && (b == nil || $0.nation == other) } }
    /// Lifts one standing order.
    func liftDecree(nationID: UUID, _ id: UUID) { guard let i = nationIndex(id: nationID), let d = nations[i].decrees?.first(where: { $0.id == id }) else { return }; nations[i].decrees!.removeAll { $0.id == id }; deed(i, "God lifted an order: \(d.words(nations))"); revision += 1 }
    private func endWar(_ a: Int, _ b: Int, _ why: String) -> Bool {
        let l = wars.filter { $0.attacker == a && $0.defender == b || $0.attacker == b && $0.defender == a }; guard !l.isEmpty else { return false }
        for w in l { recordWarEnd(w, winner: nil, endDay: elapsedDays, reason: why) }; wars.removeAll { w in l.contains { $0.id == w.id } }; nations[a].lastWarDay = elapsedDays; nations[b].lastWarDay = elapsedDays; lift(a, [.war], b); lift(b, [.war], a); return true
    }

    /// Carries out what God asked of a nation's leader. Tells what was done, and plainly what could not be.
    func obeyNation(_ id: UUID, _ orders: [NationOrder]) -> [String] {
        guard let i = nationIndex(id: id), living(i), nations[i].leader != nil else { return [] }; var out: [String] = []; let day = elapsedDays, me = nations[i].name
        func say(_ s: String) { out.append(s); deed(i, s) }
        func not(_ s: String) { out.append("Not done: " + s) }
        func each(_ s: String, _ act: (Int) -> Void) { let l = meant(s, by: i); if l.isEmpty { not(s.isEmpty ? "no nation was named" : "there is no nation called \(s)") } else { l.forEach(act) } }
        for o in orders { switch o {
            case .spare(let s):
                if s.isEmpty || ["everyone", "everybody", "anyone", "all"].contains(s.lowercased()) { for b in nations.indices where b != i { _ = endWar(i, b, "God told \(me) to fight nobody") }; lift(i, [.war]); decree(i, .peaceful); say("\(me) will attack nobody"); continue }
                each(s) { b in let w = endWar(i, b, "God told \(me) to let \(nations[b].name) be"); lift(i, [.war], b); if !bound(i, .friend, b) { decree(i, .spare, b) }; say("\(me) will not attack \(nations[b].name)\(w ? "; their war is over" : "")") }
            case .peace(let s):
                let foes = nations.indices.filter { $0 != i && hasWar(i, $0) }, l = s.isEmpty || ["everyone", "all", "everybody"].contains(s.lowercased()) ? foes : meant(s, by: i); if l.isEmpty { not(s.isEmpty || !foes.isEmpty ? "no such nation to make peace with" : "\(me) is not at war") }
                for b in l { if endWar(i, b, "God told \(me) to make peace") { say("Peace between \(me) and \(nations[b].name)") } else { if !bound(i, .friend, b) { decree(i, .spare, b) }; say("\(me) keeps the peace with \(nations[b].name)") } }
            case .friend(let s): each(s) { b in let w = endWar(i, b, "God made \(me) and \(nations[b].name) friends"); lift(i, [.war, .spare, .embargo], b); lift(b, [.war, .embargo], i); decree(i, .friend, b); let t = makeTradeDeal(a: i, b: b).hasPrefix("Trade"); deed(b, "\(me) became friends with \(nations[b].name) at God's word"); say("\(me) and \(nations[b].name) are friends\(w ? "; their war is over" : "")\(t ? " and trade with each other" : ", though no trade route reaches yet")") }
            case .attack(let s): each(s) { b in
                lift(i, [.spare, .friend, .trade, .peaceful], b); lift(i, [.peaceful]); lift(b, [.friend, .trade], i); decree(i, .war, b); let n = nations[b].name
                if hasWar(i, b) { say("\(me) fights on against \(n)") } else { beginWar(attacker: i, defender: b, day: day, cause: "God told the leader of \(me) to go to war with \(n)."); say("\(me) is at war with \(n)\(sharesBorder(i, b) ? "" : "; they share no border, so no land can change hands")") } }
            case .trade(let s, let w):
                let g = w.flatMap(NationOrder.goods), lost = w.filter { NationOrder.goods($0).isEmpty }; each(s.isEmpty ? "neighbours" : s) { b in let n = nations[b].name; if hasWar(i, b) { not("\(me) is at war with \(n)"); return }
                    lift(i, [.embargo], b); lift(b, [.embargo], i); let open = makeTradeDeal(a: i, b: b).hasPrefix("Trade"); decree(i, .trade, b, goods: g.isEmpty ? nil : g.map(\.rawValue)); keepTrade()
                    func spare(_ k: Int, _ t: ResourceType) -> Bool { resourceReport(forNationIndex: k)?.lines.contains { $0.type == t && $0.mined + $0.farmed - $0.used > 0.005 } ?? false }; let none = g.filter { !spare(i, $0) && !spare(b, $0) }
                    say(open ? "\(me) trades with \(n)\(g.isEmpty ? "" : ", first of all in \(g.map { $0.displayName.lowercased() }.joined(separator: ", "))")" : "\(me) will trade with \(n) as soon as a route reaches them"); if !none.isEmpty { out.append("Neither has any \(none.map { $0.displayName.lowercased() }.joined(separator: " or ")) to spare yet") } }
                if !lost.isEmpty { not("\(lost.joined(separator: ", ")) \(lost.count == 1 ? "is" : "are") not among the goods nations trade") }
            case .embargo(let s): each(s) { b in lift(i, [.trade], b); lift(b, [.trade], i); decree(i, .embargo, b); keepTrade(); say("\(me) no longer trades with \(nations[b].name)") }
            case .give(let s, let x): each(s) { b in
                guard nations[i].hasTreasury, nations[b].hasTreasury else { not("\(nations[i].hasTreasury ? nations[b].name : me) has no treasury"); return }; let g = min(x, max(0, nations[i].treasury)).rounded(); guard g >= 1 else { not("the treasury of \(me) is empty"); return }
                nations[i].treasury -= g; nations[b].treasury += g; deed(b, "\(me) gave \(nations[b].name) \(Int(g)) gold at God's word"); say("\(me) gave \(nations[b].name) \(Int(g)) gold\(g < x ? ", all it had" : "")") }
            case .lift(let s):
                if ["everything", "all", "everyone", ""].contains(s.lowercased()) { nations[i].decrees = nil; say("God lifted every order from \(me)") } else { each(s) { b in lift(i, [.spare, .friend, .war, .embargo, .trade], b); say("God's orders about \(nations[b].name) no longer hold") } }
            case .marry(let n, let from): wed(i, n, from, say, not)
            case .children(let k):
                if nations[i].leader!.family?.partner(day) == nil { wed(i, nil, nil, say, not) }; guard var f = nations[i].leader!.family, f.partner(day) != nil else { continue }
                var r = SplitMix64(seed: UInt64(bitPattern: Int64(day * 8)) ^ UInt64(i)); f.wish = min(20, k); f.next = min(f.next ?? .infinity, day + 280 + 90 * Double(r.nextFloat())); nations[i].leader!.family = f; say("\(nations[i].leader!.name) will have \(k == 1 ? "another child" : "\(k) more children")")
            case .nameChild(let n, let girl): var f = nations[i].leader!.family ?? LeaderFamily(); f.name = n; f.girl = girl; nations[i].leader!.family = f; say("The next child of \(nations[i].leader!.name) will be called \(n)")
            case .tax(let c):
                guard nations[i].hasTreasury else { not("\(me) has no taxes yet; they come with Taxation and a second city"); continue }; let old = nations[i].effectiveTaxRate, r: Double; switch c { case .to(let p): r = clampd(p / 100, 0.02, 0.45); case .more: r = clampd(old + 0.05, 0.02, 0.45); case .less: r = clampd(old - 0.05, 0.02, 0.45) }
                nations[i].taxRateOverride = r; for ci in cities.indices where cities[ci].ownerIndex == i { cities[ci].taxRate = nil }; decree(i, .tax, value: r); say("Taxes in \(me) go from \(Int((old * 100).rounded()))% to \(Int((r * 100).rounded()))%")
            case .spend(let k, let c):
                guard nations[i].hasTreasury else { not("\(me) has no treasury yet; it comes with Taxation and a second city"); continue }; if nations[i].spendingPolicy == nil { applyAISpendingPolicy(nationID: id, overrides: [:]) }; guard var p = nations[i].spendingPolicy else { continue }
                let path: WritableKeyPath<SpendingPolicy, Double> = ["military": \.military, "education": \.education, "health": \.health, "science": \.science, "culture": \.culture, "law_order": \.lawOrder, "welfare": \.welfare][k] ?? \.administration, old = p[keyPath: path], v: Double
                switch c { case .to(let x): v = clampd(x / 100, 0, 0.25); case .more: v = clampd(max(old * 1.6, old + 0.01), 0, 0.25); case .less: v = old * 0.5 }; p[keyPath: path] = v; nations[i].spendingPolicy = p; decree(i, .spend, key: k, value: v); say("\(me) spends \(String(format: "%.1f", v * 100))% of its income on \(k.replacingOccurrences(of: "law_order", with: "law and order")) instead of \(String(format: "%.1f", old * 100))%")
            case .research(let s):
                guard let t = art(s, for: nations[i]) else { not("\"\(s)\" is nothing the people could find out"); continue }; decree(i, .goal, tech: t.index)
                let steps = TechTree.chain(to: t.index).filter { !nations[i].researched[$0] }; if let g = autoPickAvailable(&nations[i]) { nations[i].currentTech = g }; say("The people of \(me) set out to find \(t.name)\(steps.count > 1 ? ", with \(steps.count - 1) other \(steps.count == 2 ? "thing" : "things") that must come first" : "")")
            case .farm: let free = Self.farmIdeas(for: nations[i]) - (nations[i].farms ?? 0); if buildFarm(nationID: id) { say("\(me) laid out a new farm") } else { not(free <= 0 ? "the people know no way to farm more land yet" : "a farm costs \(Int(Self.farmCost(for: nations[i]))) gold, more than \(me) has") }
            case .town(let yes):
                if !yes { lift(i, [.newTown]); decree(i, .noTowns); say("\(me) founds no more towns"); continue }
                lift(i, [.noTowns]); let n = nations[i], held = cities.filter { $0.ownerIndex == i }.count; decree(i, .newTown, value: Double(held)); nations[i].cityFoundBudget = max(n.cityFoundBudget, cityFoundingInterval(n) * 365.2425); let settlers = 85 + n.attributes.fertility * 65 + n.attributes.hardWork * 35 + 260, most = cities.filter { $0.ownerIndex == i }.map(\.population).max() ?? 0
                let wait = held >= 2 + Int(n.population / 500) + n.government.cityCapacityBonus ? "once there are more people to fill it" : most < settlers ? "once the largest city has \(Int(settlers)) people" : held >= 2 && !n.hasTreasury ? "once there is a treasury to pay for it" : ""
                say(wait.isEmpty ? "Settlers of \(me) look for a place for a new town" : "\(me) will found a new town \(wait)")
            case .land(let yes): if yes { lift(i, [.noLand]); nations[i].expansionBudget = 12; say("The people of \(me) spread to new land where there is any") } else { decree(i, .noLand); say("\(me) settles no more land") }
            case .births(let more): nations[i].attributes.fertility = clampd(nations[i].attributes.fertility + (more ? 0.25 : -0.25), 0.05, 1); say("The families of \(me) have \(more ? "more" : "fewer") children from now on")
            case .government(let s): guard let g = NationOrder.rule(s) else { not("nobody knows a government called \(s)"); continue }; if g == nations[i].government { not("\(me) is already ruled as a \(g.displayName)"); continue }; nations[i].government = g; say("\(me) is now a \(g.displayName)")
            case .temper(let s): guard let t = NationOrder.temper(s) else { continue }; nations[i].attributes[keyPath: t.path] = clampd(nations[i].attributes[keyPath: t.path] + t.by, 0.02, 1); say("\(me) becomes \(t.now)")
            case .faith(let n, let form):
                func plain(_ t: String) -> String { t.lowercased().replacingOccurrences(of: "^the ", with: "", options: .regularExpression) }; let mine = cities.indices.filter { cities[$0].ownerIndex == i }; guard let home = mine.first(where: { cities[$0].id == nations[i].capitalCityID }) ?? mine.first else { continue }; let fid: UUID, name: String
                if let f = faiths.first(where: { plain($0.name) == plain(n) }) ?? faiths.first(where: { plain($0.name).count > 3 && (plain(n).contains(plain($0.name)) || plain($0.name).contains(plain(n))) }) { fid = f.id; name = f.name }
                else { var r = SplitMix64(seed: UInt64(bitPattern: Int64(day)) ^ UInt64(i * 977)); var f = FaithHistory.make(form ?? .one, biome: biome(ofCity: cities[home]), city: cities[home].name, day: day, &r); f.name = n; guard introduceFaith(f, cityID: cities[home].id) else { continue }; fid = f.id; name = n }
                for c in mine { win(c, fid, c == home ? 0.45 : 0.3) }; count(); say("\(nations[i].leader!.name) and many of the people of \(me) took up \(name)")
            case .nameNation(let n): if nations.contains(where: { $0.name.lowercased() == n.lowercased() }) { not("there is already a nation called \(n)"); continue }; nations[i].name = n; say("\(me) is now called \(n)")
            case .nameCity(let a, let b): guard let c = cities.indices.first(where: { cities[$0].ownerIndex == i && cities[$0].name.lowercased() == a.lowercased() }) ?? cities.indices.first(where: { cities[$0].ownerIndex == i && ["capital", "the capital", "your city", ""].contains(a.lowercased()) && cities[$0].id == nations[i].capitalCityID }) else { not("\(me) has no city called \(a)"); continue }; let was = cities[c].name; cities[c].name = b; say("\(was) is now called \(b)")
            case .stepDown(let n):
                guard let l = nations[i].leaderCandidates, let home = nations[i].capitalCityID.flatMap({ city(id: $0) }) ?? cities.first(where: { $0.ownerIndex == i }) else { continue }; let old = nations[i].leader!.name, next = n.flatMap { n in l.first { $0.name.lowercased() == n.lowercased() } ?? l.first { RoyalHouse.first($0.name).lowercased() == RoyalHouse.first(n).lowercased() } } ?? l.max { $0.traits.overall < $1.traits.overall }
                guard let next, NationLeadership.appoint(next.id, in: &nations[i], capital: home, day: day) else { continue }; updateLeaders(); updateHouses(); say("\(old) stepped down and \(next.name) leads \(me)")
            case .deed(let t): say(t.prefix(1).uppercased() + t.dropFirst())
            } }
        updateHouses(); revision += 1; return out
    }

    /// Writes down a leader's answer and has done what God asked. False when nothing was said.
    func answer(nationID id: UUID, leaderID: UUID, asked: String, raw: String) -> Bool {
        guard let i = nationIndex(id: id), let l = nations[i].leader, l.id == leaderID else { return true }
        let (read, words) = NationOrder.read(raw), said = LeaderMind.spoken(words, name: l.name), others = nations.indices.filter { $0 != i && living($0) }.map { nations[$0].name }, orders = NationOrder.complete(read, with: NationOrder.guess(NationOrder.pointing(asked, earlier: (l.talk ?? []).dropLast().map(\.text), nations: others), nations: others))
        if said.isEmpty, orders.isEmpty { return false }
        addNationWord(nationID: id, leaderID: leaderID, byGod: false, text: said.isEmpty ? "It is done." : said); noteDone(nationID: id, leaderID: leaderID, obeyNation(id, orders)); return true
    }

    /// Everything a leader knows of the nation they lead; `town` is the city they live in.
    func brief(_ i: Int, town: LeaderBrief) -> NationBrief {
        let n = nations[i]; var b = NationBrief(nation: n, town: town); let near = Set(landNeighbours(ofNationIndex: i)), links = Dictionary(tradePartners(ofNationIndex: i).map { ($0.nationIndex, $0.strength) }, uniquingKeysWith: max), mine = militaryPower(forNationIndex: i)
        func far(_ k: Int) -> Double { guard let a = n.capitalCityID.flatMap({ city(id: $0) }), let b = nations[k].capitalCityID.flatMap({ city(id: $0) }) else { return 999 }; return Self.distanceDegrees(lat1: a.lat, lon1: a.lon, lat2: b.lat, lon2: b.lon) }
        let all = nations.indices.filter { $0 != i && living($0) }.sorted { far($0) < far($1) }, known = Set(all.filter { near.contains($0) || hasWar(i, $0) || links[$0] != nil || n.decrees?.contains { [id = nations[$0].id] d in d.nation == id } ?? false }.prefix(14) + all.prefix(6))
        b.others = all.filter(known.contains).map { k in let m = nations[k], p = militaryPower(forNationIndex: k); return "\(m.name), led by \(m.leader.map { "\(m.leaderTitle) \($0.name) (\($0.female ? "woman" : "man"))" } ?? "someone unknown"): \(near.contains(k) ? "a neighbour" : "further off"), \(hasWar(i, k) ? "AT WAR with you" : bound(i, .friend, k) || bound(k, .friend, i) ? "your friends" : "at peace with you")\(links[k].map { $0 > 0.5 ? ", much trade" : ", some trade" } ?? ""), \(p > mine * 1.3 ? "stronger than you" : p < mine * 0.75 ? "weaker than you" : "about as strong as you")" }
        b.far = all.filter { !known.contains($0) }.map { nations[$0].name }; b.decrees = (n.decrees ?? []).map { $0.words(nations) }; b.cities = cities.filter { $0.ownerIndex == i }.map(\.name)
        if let r = resourceReport(forNationIndex: i) { b.spare = r.lines.filter { $0.mined + $0.farmed - $0.used > 0.01 }.prefix(8).map { $0.type.displayName.lowercased() }; b.lack = r.lines.filter { $0.mined + $0.farmed < 0.01 && $0.imported > 0.005 }.prefix(6).map { $0.type.displayName.lowercased() } }
        var seen = Set<String>(); b.studies = TechTree.technologies.filter { techIsAvailable(n, index: $0.index) }.sorted { $0.cost < $1.cost }.map { TechTree.baseName($0.name) }.filter { seen.insert($0).inserted }.prefix(14).map { $0 }; return b
    }

    /// What someone means by the name of an art: the first step of it that is not known yet.
    private func art(_ s: String, for n: Nation) -> Technology? {
        let w = s.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .\"'")), open = TechTree.technologies.filter { !n.researched[$0.index] }; guard w.count > 2 else { return nil }; func base(_ t: Technology) -> String { TechTree.baseName(t.name).lowercased() }
        let near = open.sorted { ($0.era, $0.tier, $0.index) < ($1.era, $1.tier, $1.index) }, stem = w.hasSuffix("s") ? String(w.dropLast()) : w
        return near.first { $0.name.lowercased() == w } ?? near.first { base($0) == w } ?? near.first { base($0).contains(stem) } ?? near.first { base($0).count > 4 && w.contains(base($0)) } ?? near.first { t in w.split(separator: " ").contains { $0.count > 4 && base(t).split(separator: " ").contains($0) } }
    }

    /// Marries a leader to whoever God named: another ruler, someone of the cities who is known by name, or a grown-up of that name.
    private func wed(_ i: Int, _ name: String?, _ from: String?, _ say: (String) -> Void, _ not: (String) -> Void) {
        let day = elapsedDays, l = nations[i].leader!, y = RoyalHouse.year; var f = l.family ?? RoyalHouse.begin(l, day: day); let old = f.partner(day)
        let asked = name.flatMap { n -> String? in let p = n.replacingOccurrences(of: "^(queen|king|chief|elder|president|consul|high priestess|high priest|lady|lord|princess|prince|the) ", with: "", options: [.regularExpression, .caseInsensitive]); return ["anyone", "someone", "a woman", "a man", "this woman", "this man", "woman", "man", "somebody"].contains(p.lowercased()) ? nil : p }, low = asked?.lowercased(), one = low.map(RoyalHouse.first)
        func called(_ n: String) -> Bool { low == n.lowercased() || one == RoyalHouse.first(n).lowercased() && !(low!.contains(" ") && n.contains(" ")) }
        var s: LeaderFamily.Member?; let there = from.flatMap { meant($0, by: i).first }
        if low != nil, let b = nations.indices.first(where: { $0 != i && living($0) && (there == nil || there == $0) && nations[$0].leader.map { called($0.name) } ?? false }) {
            let q = nations[b].leader!; s = .init(name: q.name, female: q.female, born: q.bornDay, dies: q.diesDay, portrait: q.portrait, from: nations[b].name, rules: nations[b].id)
            var g = q.family ?? RoyalHouse.begin(q, day: day); g.spouse = .init(name: l.name, female: l.female, born: l.bornDay, dies: l.diesDay, portrait: l.portrait, from: nations[i].name, rules: nations[i].id); g.next = nil; g.wish = 0; nations[b].leader!.family = g; deed(b, "\(q.name) married \(l.name) of \(nations[i].name) at God's word")
        }
        if s == nil, low != nil { for ci in cities.indices where cities[ci].ownerIndex == there ?? i { guard let k = cities[ci].souls?.firstIndex(where: { called($0.life.name) && day < $0.life.dies && !$0.wild(day) }) else { continue }; var q = cities[ci].souls![k].life
            guard !q.who.child, q.age(day) >= 18 else { not("\(q.name) is a child and cannot be married"); return }
            _ = q.marry(nil, day: day, to: .init(name: l.name, female: l.female, born: l.bornDay, dies: l.diesDay, trade: nil), brood: []); cities[ci].souls![k].life = q; cities[ci].souls![k].stamp += 1; s = .init(name: q.name, female: q.who.female, born: q.born, dies: q.dies, from: cities[ci].name); break } }
        if s == nil, low != nil, there == nil, let q = nations[i].leaderCandidates?.first(where: { called($0.name) }) { s = .init(name: q.name, female: q.female, born: q.bornDay, dies: q.diesDay, portrait: q.portrait, from: nil) }
        if s == nil, var c = nations[there ?? i].capitalCityID.flatMap({ city(id: $0) }) ?? cities.first(where: { $0.ownerIndex == there ?? i }) {
            c.id = l.id; c.leader = l; c.leaderSerial = 9000 + Int(day.truncatingRemainder(dividingBy: 80_000)); let era = nations[there ?? i].era, place = PortraitLibrary.region(latitude: c.lat, longitude: c.lon, biome: biome(ofCity: c)); var q: CityLeader
            repeat { q = CityLeadership.person(for: &c, among: [], day: day, era: era, region: place, pictured: [:], women: l.female ? -1 : 2) } while (day - q.bornDay) / y > 36 && c.leaderSerial! % 40 != 0
            s = .init(name: asked ?? RoyalHouse.first(q.name) + RoyalHouse.surname(l), female: q.female, born: q.bornDay, dies: q.diesDay, portrait: q.portrait, from: there.map { nations[$0].name })
        }
        guard let s else { not("nobody could be found"); return }; if let o = old, o.name == s.name, o.born == s.born { not("\(l.name) is already married to \(s.name)"); return }
        f.spouse = s; if f.wish > 0 { f.next = max(f.next ?? 0, day + 290) } else { f.next = nil }; nations[i].leader!.family = f; say("\(l.name) married \(s.name)\(s.from.map { " of \($0)" } ?? "")\(old.map { "; the marriage with \($0.name) ended" } ?? "")")
    }

    /// Families of those who lead nations: children are born to them, and orders that are fulfilled are crossed off.
    private func updateHouses() {
        for i in nations.indices where nations[i].isFounded && nations[i].isAlive { guard let l = nations[i].leader else { continue }
            if l.family == nil { nations[i].leader!.family = RoyalHouse.begin(l, day: elapsedDays); revision += 1 }
            var turns = 0; while let at = nations[i].leader!.family!.next, elapsedDays >= at, turns < 20 { turns += 1; var f = nations[i].leader!.family!; f.next = nil; defer { nations[i].leader!.family = f; revision += 1 }
                guard f.wish > 0, let s = f.partner(at) else { continue }; var r = SplitMix64(seed: UInt64(bitPattern: Int64(at * 16)) ^ UInt64(i &* 7919)); var c = RoyalHouse.child(l, at: at, f, &r); let mother = l.female ? l.bornDay : s.female ? s.born : -.infinity
                // Beyond the age of bearing, or without a mother, they take in a child.
                let given = l.female == s.female || (at - mother) / RoyalHouse.year > 46; if given { c.adopted = true }; f.children.append(c); f.name = nil; f.girl = nil; f.wish -= 1; f.next = f.wish > 0 ? at + 380 + 330 * Double(r.nextFloat()) : nil
                nations[i].deeds = Array(((nations[i].deeds ?? []) + [NationDeed(day: at, text: "\(l.name) and \(s.name) \(given ? "took in" : "had") a \(c.female ? "daughter" : "son"), \(RoyalHouse.first(c.name))")]).suffix(80))
                if let b = s.rules.flatMap({ nationIndex(id: $0) }), nations[b].leader?.name == s.name { nations[b].leader!.family?.children.append(c) } }
            guard let all = nations[i].decrees, !all.isEmpty else { continue }
            let keep = all.filter { d in
                if let n = d.nation { guard let b = nationIndex(id: n), living(b) else { return false }; if d.kind == .war { return hasWar(i, b) } }
                if d.kind == .goal, let t = d.tech { return !(nations[i].researched.indices.contains(t) && nations[i].researched[t]) }
                if d.kind == .newTown { return cities.filter { $0.ownerIndex == i }.count <= Int(d.value ?? 0) }; return true }
            if keep.count != all.count {
                for d in all where !keep.contains(d) { if d.kind == .goal, let t = d.tech.flatMap(TechTree.tech) { deed(i, "The people found out \(t.name), as God had asked") } else if d.kind == .newTown, let c = cities.last(where: { $0.ownerIndex == i }) { deed(i, "\(c.name) was founded, as God had asked") } }
                nations[i].decrees = keep.isEmpty ? nil : keep; revision += 1 }
        }
    }

    /// Something said between the player and the leader of a city. False when that leader is no longer there.
    @discardableResult
    func addLeaderWord(cityID: UUID, leaderID: UUID, visitor: Bool, text: String) -> Bool {
        guard let ci = cityIndex(id: cityID), cities[ci].leader?.id == leaderID else { return false }
        cities[ci].leader!.talk = Array(((cities[ci].leader!.talk ?? []) + [LeaderWord(visitor: visitor, text: text, day: elapsedDays)]).suffix(120)); revision += 1
        return true
    }

    private func countCities() {
        var held = [Int](repeating: 0, count: nations.count)
        for c in cities where nations.indices.contains(c.ownerIndex) { held[c.ownerIndex] += 1 }
        for i in nations.indices where nations[i].cityTally != held[i] { nations[i].cityTally = held[i] }
    }

    private func advanceContinuous(dtDays: Double, weather w: WeatherSimulation) {
        let count = nations.count
        if count == 0 { return }
        var alive = [Bool](repeating: false, count: count)
        for i in 0..<count {
            let n = nations[i]
            alive[i] = n.isFounded && n.isAlive
        }

        // Resource economy: territory deposits supply and enrich the owner, are
        // depleted by the amount mined, and surpluses are traded along existing
        // trade links before city GDP is set.
        refreshResourceBonuses(dtDays: dtDays)
        updateManufacturing(dtDays: dtDays)
        var infraLevels = [InfrastructureLevels](repeating: InfrastructureLevels(), count: count)
        for i in 0..<count where alive[i] {
            infraLevels[i] = Self.infrastructureLevels(for: nations[i])
        }

        // Number of cities each living nation currently owns, used for the
        // imperial-overextension factor in city unrest below.
        var ownerCityCount = [Int](repeating: 0, count: count)
        for c in cities where c.ownerIndex >= 0 && c.ownerIndex < count && alive[c.ownerIndex] {
            ownerCityCount[c.ownerIndex] += 1
        }
        var pendingRevolts: [(cityIndex: Int, oldNation: Int, hazard: Double)] = []

        // Services from facilities built by each city (paid for from the
        // treasury); used for mortality in the city growth loop.
        var citiesByOwner = [[Int]](repeating: [], count: count)
        var natFacilitySum = [CityFacilities](repeating: CityFacilities(), count: count)
        for ci in cities.indices {
            let o = cities[ci].ownerIndex
            guard o >= 0, o < count, alive[o] else { continue }
            citiesByOwner[o].append(ci)
            if let f = cities[ci].facilities { natFacilitySum[o].add(f) }
        }
        var priorHealthCoverage = [Double](repeating: 0, count: count)
        for i in 0..<count where alive[i] {
            let fund = clampd(nations[i].facilityFunding ?? 1.0, 0.15, 1.0)
            let cov = facilityCoverage(sum: natFacilitySum[i], population: nations[i].population,
                                       cityCount: citiesByOwner[i].count,
                                       nation: nations[i], levels: infraLevels[i], funding: fund)
            priorHealthCoverage[i] = cov.health
        }

        // City growth, population replacement, GDP.
        for ci in cities.indices {
            let owner = cities[ci].ownerIndex
            guard owner >= 0, owner < count, alive[owner] else { continue }
            let n = nations[owner]
            var c = cities[ci]
            // People are born and people die. Both are modelled as crude annual
            // rates applied to the city's population:
            //  - Births rise with fertility, food, contentment and room to grow.
            //  - Deaths fall with health knowledge (medicine, clean water, food
            //    security) and rise with famine, crowding and war.
            // In the early ages the two nearly cancel, so growth is slow; better
            // food, health and later-era knowledge open a widening surplus.
            let cap = cityPopulationCap(n, city: c)
            let fertF = 0.78 + 0.48 * n.attributes.fertility                    // 0.90 … 1.20
            let food = clampd(n.foodSecurity, 0.10, 1.40)
            let foodBirthF = 0.66 + 0.38 * clampd(food, 0.0, 1.40)              // 0.66 … 1.19; abundant food lifts births
            let happyBirthF = 0.85 + 0.25 * clampd(c.happiness / 100.0, 0.0, 1.05)
            let occupancy = clampd(c.population / max(cap, 40.0), 0.0, 1.5)
            let crowding = occupancy * occupancy
            let crowdBirthF = max(0.45, 1.0 - 0.30 * crowding)
            let atWar = activeWarIndices(for: n).count > 0
            // Population change runs 5× slower than before: births and deaths are
            // both scaled by the same pace factor, so net growth is about 0.2–0.6 %
            // a year under ordinary conditions (instead of 1–3 %), slowing further as
            // cities near capacity or hunger sets in. Soft crowding leaves growth
            // while food security is above 100 %.
            // Demographic transition: literacy strongly determines the birth rate —
            // at high literacy families have far fewer children (births fall by up
            // to 65 % at full literacy, with a 35 % floor).
            let popPace = 0.20                                  // 5× slower population growth
            let literacyF = max(0.35, 1.0 - 0.65 * clampd(n.literacyRate ?? 0.0, 0.0, 1.0))
            // City tax: heavier taxes lower births; low taxes raise them.
            let cityTax = n.taxRate(in: c)
            let taxBirthF = clampd(1.0 - (cityTax - 0.12) * 1.4, 0.45, 1.25)
            let birthRate = 0.056 * popPace * fertF * foodBirthF * happyBirthF * crowdBirthF * literacyF * taxBirthF
            // Medical research (medicine and health technologies) lowers the death
            // rate strongly: each point of health knowledge reduces mortality by
            // 1 / (1 + 0.12 × health bonus), down to a 12 % floor.
            let medicalResearch = max(n.bonuses.health, 0.0)
            // Health/medication spending raises or lowers mortality around baseline.
            let healthFund = clampd(n.spendingEffects?.health ?? 1.0, 0.2, 5.0)
            let healthSpendF = clampd(1.25 - 0.25 * healthFund, 0.70, 1.20)
            let baseHealthF = max(0.08, (1.0 / (1.0 + 0.12 * medicalResearch)) * healthSpendF)
            // Hospitals and clean water built and maintained by the cities cut
            // mortality; without them people die younger.
            let facilityHealthF = max(0.55, 1.0 - 0.32 * clampd(priorHealthCoverage[owner], 0, 1.2))
            let healthF = baseHealthF * facilityHealthF
            let famineF = 1.0 + 1.4 * max(0.0, 0.30 - food)                     // famine below 30 % food security
            let crowdDeathF = 1.0 + 0.18 * crowding
            let warF = atWar ? 1.12 : 1.0
            let deathRate = 0.028 * popPace * healthF * famineF * crowdDeathF * warF
            let netRate = birthRate - deathRate                                  // per year
            c.population = max(25.0, c.population * exp(netRate * dtDays / 365.2425))
            c.birthRate = birthRate
            c.deathRate = deathRate

            if c.founderIndex != owner {
                let replaceRate = 0.004 + 0.006 * n.attributes.aggression + 0.003 * n.attributes.discipline + n.government.assimilationBonus + min(n.bonuses.assimilation, 0.05)
                c.founderShare *= exp(-replaceRate * dtDays)
                if c.founderShare < 0.012 { c.founderShare = 0 }
            } else {
                c.founderShare += (1.0 - c.founderShare) * (1.0 - exp(-0.008 * dtDays))
            }
            // A place people like to come to: some stay, and visitors leave their money there.
            let charm = (c.venues?.attraction ?? 0) / 100
            if charm > 0 { let come = 0.0015 * charm * max(0, 1 - occupancy) / 365.2425 * c.population; c.population += come * dtDays; c.venues?.settlers = come }
            c.gdp = cityGDP(pop: c.population, nation: n) * (c.venues?.trade ?? 1)
            let taxHappy = (cityTax - 0.12) * 55.0
            let cityHappyTarget = clampd(n.happiness - (c.founderIndex != owner ? (1.0 - c.founderShare) * 10.0 : 0) + (c.isCapital ? 3.0 : 0) - taxHappy + 10 * charm, 3, 98)
            c.happiness += (cityHappyTarget - c.happiness) * (1.0 - exp(-dtDays / 5.0))
            let newLevel = min(12, 1 + Int(log2(max(c.population / 130.0, 1.0))))
            if newLevel != c.level {
                c.level = newLevel
                revision += 1
            }
            c.crimeRate = cityCrimeRate(c, n)
            // Foreign-origin quarters in an overextended empire: resentment builds
            // when the city was founded by (or taken from) another nation, the
            // realm is large/stretched, rule is unhappy/unstable and the old
            // nation is still remembered. Original-population share fades with
            // assimilation, which softens unrest but never removes the old
            // nation's claim while the city was founded by another people.
            var unrest = clampd(c.unrest ?? 0.0, 0.0, 1.0)
            if c.founderIndex != owner,
               let oldIdx = oldNationIndex(for: c, owner: owner, count: count) {
                let imperial = clampd((Double(ownerCityCount[owner]) - 4.0) / 14.0, 0.0, 1.0)
                let sprawl = clampd(Double(n.territoryCount) / 80.0, 0.0, 1.0) * 0.25
                var far: Double = 0
                if let cap = n.capitalCityID.flatMap({ city(id: $0) }), cap.id != c.id {
                    let dLat = c.lat - cap.lat
                    var dLon = c.lon - cap.lon
                    if dLon > 180 { dLon -= 360 }
                    if dLon < -180 { dLon += 360 }
                    let cosLat = cos(c.lat * .pi / 180.0)
                    let distDeg = sqrt(dLat * dLat + dLon * cosLat * dLon * cosLat)
                    far = clampd((distDeg - 12.0) / 55.0, 0.0, 1.0) * 0.35
                }
                let overextension = min(1.0, imperial + sprawl + far)
                let foreignPressure = clampd(0.30 + 0.70 * c.founderShare, 0.0, 1.0)
                let misrule = clampd(1.0 - (n.stability * 0.55 + n.happiness * 0.45) / 100.0, 0.0, 1.0)
                let strain = 0.30 + 0.70 * misrule
                let admin = clampd(n.spendingEffects?.administration ?? 1.0, 0.2, 5.0)
                let law = clampd(n.spendingEffects?.lawOrder ?? 1.0, 0.2, 5.0)
                let control = clampd(1.18 - 0.12 * admin - 0.16 * law - 0.45 * n.government.assimilationBonus, 0.38, 1.15)
                let desired = clampd(overextension * foreignPressure * strain * control, 0.0, 1.0)
                let k = 1.0 - exp(-dtDays / 520.0)
                unrest = clampd(unrest + (desired - unrest) * k, 0.0, 1.0)
                if desired > 0.08, unrest > 0.22 {
                    // Small daily hazard, rising with resentment; at unrest 0.8
                    // this is roughly 1–2 % per year for that city.
                    let hazard = 0.00012 * pow(unrest - 0.22, 1.7)
                    if hazard > 0 {
                        pendingRevolts.append((cityIndex: ci, oldNation: oldIdx, hazard: hazard))
                    }
                }
            } else {
                let k = 1.0 - exp(-dtDays / 160.0)
                unrest = clampd(unrest * (1.0 - k), 0.0, 1.0)
            }
            if abs(unrest - (c.unrest ?? 0.0)) > 0.0005 { revision += 1 }
            c.unrest = unrest
            cities[ci] = c
        }

        // Resolve revolts after the city loop so all city figures above are up to
        // date. Each candidate gets a tiny chance scaled by its unrest hazard.
        for cand in pendingRevolts {
            let ci = cand.cityIndex
            guard ci >= 0, ci < cities.count else { continue }
            let owner = cities[ci].ownerIndex
            guard owner >= 0, owner < count, alive[owner], nations[owner].isAlive else { continue }
            guard cities[ci].founderIndex != owner else { continue }
            let prob = 1.0 - exp(-cand.hazard * dtDays)
            if rng.nextDouble() < prob {
                revoltCity(cityIndex: ci, oldNation: cand.oldNation, from: owner)
            }
        }

        // Aggregate city figures into nations.
        var pop = [Double](repeating: 0, count: count)
        var gdp = [Double](repeating: 0, count: count)
        var cityCount = [Int](repeating: 0, count: count)
        var growthWeighted = [Double](repeating: 0, count: count)
        for o in 0..<count { citiesByOwner[o].removeAll(keepingCapacity: true); natFacilitySum[o] = CityFacilities() }
        for (ci, c) in cities.enumerated() {
            let o = c.ownerIndex
            if o >= 0 && o < count && alive[o] {
                pop[o] += c.population
                gdp[o] += c.gdp
                cityCount[o] += 1
                growthWeighted[o] += c.population * ((c.birthRate ?? 0) - (c.deathRate ?? 0))
                citiesByOwner[o].append(ci)
                if let f = c.facilities { natFacilitySum[o].add(f) }
            }
        }

        // City maintenance and infrastructure: each city costs gold per day; more
        // cities raise the overhead for every city, and each researched
        // infrastructure type adds upkeep for roads/footpaths/water/power.
        var maintenance = [Double](repeating: 0, count: count)
        var infraTotal = [InfrastructureExpenses](repeating: InfrastructureExpenses(), count: count)
        var cityTaxTotal = [Double](repeating: 0, count: count)
        for ci in cities.indices {
            let c = cities[ci]
            let o = c.ownerIndex
            guard o >= 0, o < count, alive[o] else { continue }
            let state = nations[o].hasTreasury      // before that nobody pays or is paid
            let m = state ? cityMaintenancePerDay(c, nation: nations[o], cityCount: cityCount[o]) : 0
            let inf = state ? cityFacilityUpkeep(c: c, nation: nations[o]) : InfrastructureExpenses()
            maintenance[o] += m
            infraTotal[o].add(inf)
            cities[ci].maintenancePerDay = m
            cities[ci].infrastructureExpenses = inf
            let cityRate = nations[o].taxRate(in: c)
            let cityTax = (c.gdp / 365.2425) * cityRate
            cities[ci].taxIncomePerDay = cityTax
            cityTaxTotal[o] += cityTax
            let fac = c.facilities ?? CityFacilities()
            let builtDef = fac.defenses
            cities[ci].wallsLevel = builtDef
            cities[ci].wallsName = builtDef > 0 ? Self.wallsNameForLevel(builtDef) : nil
            cities[ci].wallsMaintenancePerDay = inf.walls
            cities[ci].defense = Self.cityDefense(for: cities[ci], nation: nations[o])
        }

        let day = civDay()
        for i in 0..<count where alive[i] {
            var n = nations[i]
            let state = n.hasTreasury      // taxes, a treasury and upkeep, or none of them
            n.population = pop[i]
            let resDay = i < lastResourceProductionValue.count ? lastResourceProductionValue[i] : 0.0
            let manDay = i < lastManufacturingProductionValue.count ? lastManufacturingProductionValue[i] : 0.0
            // GDP is the annual gross domestic production: city output plus the
            // yearly value of all mining, farming, fishing and manufacturing.
            n.gdp = gdp[i] + (resDay + manDay) * 365.2425
            n.annualGrowth = pop[i] > 1.0 ? growthWeighted[i] / pop[i] : 0.0
            // Education comes only from schools/colleges/universities the
            // cities have actually built and kept funded.
            let preFac = natFacilitySum[i]
            let preFund = clampd(n.facilityFunding ?? 1.0, 0.15, 1.0)
            let preSchools = Int((Double(preFac.schools) * preFund).rounded())
            let preColleges = Int((Double(preFac.colleges) * preFund).rounded())
            let preUnis = Int((Double(preFac.universities) * preFund).rounded())
            n.publicFacilities = preFac
            n.schools = preFac.schools
            n.colleges = preFac.colleges
            n.universities = preFac.universities
            n.literacyRate = Self.literacy(for: n, schools: preSchools, universities: preUnis, colleges: preColleges)

            // Research. Points earned over a long step carry through as many
            // projects as they can pay for (year speed delivers many days per frame);
            // at ordinary speeds this is a single project at most.
            // Work on a technology ahead of its historical date is slowed down, so
            // the step is spent as days rather than points.
            let rate = researchRate(n)
            let year = civYear()
            if let cur = n.currentTech.flatMap({ TechTree.tech($0) }), cur.needsCities > (n.cityTally ?? 0) { n.currentTech = nil }
            if n.currentTech == nil {
                n.currentTech = autoPickAvailable(&n)
            }
            var remainingDays = dtDays
            var guardCount = 0
            while guardCount < 64, let cur = n.currentTech, cur >= 0, cur < TechTree.count, !n.researched[cur] {
                let tech = TechTree.technologies[cur]
                let pace = rate / TechTree.leadSlowdown(for: tech, year: year)
                let inv = Double(n.invested[cur]) + pace * remainingDays
                if inv >= tech.cost {
                    remainingDays = pace > 0 ? min(remainingDays, (inv - tech.cost) / pace) : 0
                    n.researched[cur] = true
                    n.invested[cur] = Float(tech.cost)
                    n.researchedCount += 1
                    n.bonuses.add(tech.effects)
                    if tech.category == .agriculture { n.agriTech += 1 }
                    n.era = max(n.era, tech.era)
                    n.currentTech = nil
                    // Granted technologies whose prerequisites just completed
                    // become active instantly (and may cascade).
                    activateGiftedTechnologies(&n)
                    if n.currentTech == nil { n.currentTech = autoPickAvailable(&n) }
                    revision += 1
                    guardCount += 1
                } else {
                    n.invested[cur] = Float(inv)
                    break
                }
            }
            // The output shown is what actually reaches the current project.
            let slowdown = n.currentTech.flatMap { TechTree.tech($0) }.map { TechTree.leadSlowdown(for: $0, year: year) } ?? 1
            n.researchPerDay = rate / slowdown

            // Shipping: the highest shipping milestone the nation has researched.
            n.shippingLevel = Self.shippingLevel(forResearched: n.researched)
            // Government budget: taxes from GDP, gold mining, resource and
            // manufactured trade are income. Everything a real state must pay for
            // comes out of the treasury: city maintenance and infrastructure, the
            // army and navy, administration and courts, schools, health care,
            // religion/culture, law and order, welfare (later eras) and science.
            let dailyGDP = n.gdp / 365.2425
            let eraD = Double(min(max(n.era, 0), TechTree.eras.count - 1))
            let cityD = Double(max(1, cityCount[i]))
            let atWarNow = activeWarIndices(for: n).count > 0
            let baselinePolicy = Self.baselineSpendingPolicy(for: n, dailyGDP: dailyGDP, cityCount: cityCount[i], atWar: atWarNow)
            // Without a treasury custom takes the place of policy, and costs nothing.
            let policy = state ? n.spendingPolicy ?? baselinePolicy : baselinePolicy
            let adminFund = Self.fundingRatio(policy.administration, baseline: baselinePolicy.administration)
            let healthFund = Self.fundingRatio(policy.health, baseline: baselinePolicy.health)
            let eduFund = Self.fundingRatio(policy.education, baseline: baselinePolicy.education)
            let cultureFund = Self.fundingRatio(policy.culture, baseline: baselinePolicy.culture)
            let lawFund = Self.fundingRatio(policy.lawOrder, baseline: baselinePolicy.lawOrder)
            let welfareFund = Self.fundingRatio(policy.welfare, baseline: baselinePolicy.welfare)
            let scienceFund = Self.fundingRatio(policy.science, baseline: baselinePolicy.science)
            // Administration spending improves tax collection and stability.
            let collection = clampd(0.80 + 0.20 * adminFund, 0.80, 1.20)
            // Taxes: each city's own rate applies to its GDP; the rest of GDP
            // (resources, farming, fishing, manufacturing) uses the national rate.
            let nonCityGdp = max(0.0, n.gdp - gdp[i])
            let rawTax = cityTaxTotal[i] + (nonCityGdp / 365.2425) * n.effectiveTaxRate
            let taxIncome = state ? rawTax * collection : 0
            let goldIncome = state && i < lastGoldMiningIncome.count ? lastGoldMiningIncome[i] : 0.0
            let resourceTrade = state && i < lastResourceTradeBalance.count ? lastResourceTradeBalance[i] : 0.0
            let manufacturingTrade = state && i < lastManufacturingBalance.count ? lastManufacturingBalance[i] : 0.0
            let infra = infraTotal[i]
            // Standing army: every nation keeps its own professional soldiers in the
            // unit types of its era. Their pay and upkeep is owed whatever the budget
            // says; what the military budget has left buys weapons and armour for
            // recruits, new weapons for old units, and ships and aircraft.
            let roster = Self.armyRoster(for: n), armyUnits = n.armyUnits ?? Self.foundingArmy(for: n)
            let armyScale = n.government.militaryMult * (atWarNow ? 1.5 : 1.0)
            let armyKeep = state ? Self.armyUpkeep(armyUnits, roster: roster, scale: armyScale) : 0      // warriors arm and feed themselves
            let orders = Self.armyOrders(for: n, units: armyUnits, roster: roster, budget: dailyGDP * clampd(policy.military, 0.0, 0.25),
                                         scale: armyScale, atWar: atWarNow, dtDays: dtDays)
            // Policy spending: the AI chooses each share of GDP; the actual
            // expense is paid from the treasury and linked to outcomes.
            let spendable = state ? dailyGDP : 0
            let admin = spendable * clampd(policy.administration, 0.0, 0.25)
            let education = spendable * clampd(policy.education, 0.0, 0.25)
            let healthCare = spendable * clampd(policy.health, 0.0, 0.25)
            let culture = spendable * clampd(policy.culture, 0.0, 0.25)
            let law = spendable * clampd(policy.lawOrder, 0.0, 0.25)
            let welfare = spendable * clampd(policy.welfare, 0.0, 0.25)
            let science = spendable * clampd(policy.science, 0.0, 0.25)
            let policyPlanned = admin + education + healthCare + culture + law + welfare + science

            // Every payment must actually come from the treasury. Income arrives
            // over this step; only what is in the treasury can be spent. Priority:
            // city maintenance, then facility upkeep, then the soldiers' pay, then
            // policy spending with new weapons and armour, then new construction from
            // whatever surplus remains.
            let tradeBalance = (resourceTrade + manufacturingTrade + goldIncome) * dtDays
            var availableGold = max(0.0, n.treasury + taxIncome * dtDays + tradeBalance)

            let maintAsked = maintenance[i] * dtDays
            let maintPaid = min(availableGold, maintAsked)
            availableGold -= maintPaid

            let infraAsked = infra.total * dtDays
            let infraPaid = min(availableGold, infraAsked)
            availableGold -= infraPaid
            let infraPayRatio = infra.total > 0.000001 ? clampd(infraPaid / infraAsked, 0, 1) : 1.0

            let armyPaid = min(availableGold, armyKeep * dtDays), armyPay = armyKeep * dtDays > 1e-9 ? clampd(armyPaid / (armyKeep * dtDays), 0, 1) : 1.0
            availableGold -= armyPaid

            var constructionSpent = 0.0
            // Halls, arenas, graveyards and gardens: each city weighs what they draw against what they cost,
            // and lays by for the next one before the realm spends the rest.
            for ci in citiesByOwner[i] {
                let c = cities[ci], means = VenueBooks.Means(day: elapsedDays, days: dtDays, era: n.era, people: c.population, seed: c.venueSeed, founded: c.foundedDay, state: state,
                                                             tax: c.taxIncomePerDay ?? 0, costs: (c.maintenancePerDay ?? 0) + (c.infrastructureExpenses.map { $0.total - $0.venues } ?? 0), paid: infraPayRatio, culture: cultureFund)
                var books = c.venues ?? VenueBooks.inherited(means)
                if books.tend(means, gold: &availableGold, spent: &constructionSpent) { revision += 1 }
                cities[ci].venues = books
            }

            // Weapons and armour are one policy among the others: short of gold, all are
            // cut alike. Nobody is taken on while the men already serving go unpaid.
            let armsPlanned = state && armyPay > 0.985 ? orders.cost / max(dtDays, 1e-6) : 0
            let policyAsked = (policyPlanned + armsPlanned) * dtDays
            let policyPaid = min(availableGold, policyAsked)
            availableGold -= policyPaid
            let policyPayRatio = policyAsked > 0.000001 ? clampd(policyPaid / policyAsked, 0, 1) : 1.0

            let armsBought = !state ? 1 : armsPlanned > 0 ? policyPayRatio : 0, armsPaid = state ? orders.cost * armsBought : 0

            // Unpaid upkeep closes facilities and slows services; paid upkeep
            // clears disrepair. Surplus treasury is invested in new facilities
            // one project at a time per settlement.
            n.facilityFunding = infra.total > 0.000001 ? infraPayRatio : 1.0
            if state { for ci in citiesByOwner[i] {
                var c = cities[ci]
                var fac = c.facilities ?? CityFacilities()
                var cooldown = max(0.0, fac.buildCooldown - dtDays)
                if infraPayRatio < 0.99 {
                    fac.disrepair += (1.0 - infraPayRatio) * dtDays * 2.5
                    if fac.disrepair >= 1.0 {
                        if fac.closeOne() { revision += 1 }
                        fac.disrepair = 0
                    }
                } else if fac.disrepair > 0 {
                    fac.disrepair = max(0.0, fac.disrepair - dtDays * 0.5)
                }
                fac.buildCooldown = cooldown
                c.facilities = fac
                if cooldown <= 0.0001 {
                    // Facilities above current need (e.g. because education or
                    // health funding was cut) close or are decommissioned.
                    var closedExcess = false
                    for kind in FacilityKind.buildOrder.reversed() {
                        let target = desiredFacilityCount(kind, city: c, nation: n, levels: infraLevels[i],
                                                           eduFund: eduFund, healthFund: healthFund)
                        if fac.value(kind) > target {
                            fac.setValue(kind, fac.value(kind) - 1)
                            fac.buildCooldown = 1.0
                            c.facilities = fac
                            closedExcess = true
                            revision += 1
                            break
                        }
                    }
                    if !closedExcess,
                       let proj = nextFacilityProject(for: c, nation: n, levels: infraLevels[i],
                                                      eduFund: eduFund, healthFund: healthFund),
                       proj.cost <= availableGold + 1e-9 {
                        availableGold -= proj.cost
                        constructionSpent += proj.cost
                        fac.setValue(proj.kind, fac.value(proj.kind) + 1)
                        fac.buildCooldown = 0.75
                        c.facilities = fac
                        revision += 1
                    }
                }
                cities[ci] = c
            } }
            n.treasury = max(0.0, availableGold)

            // Actual paid expenses per day for the budget display and net balance.
            let maintActual = dtDays > 0 ? maintPaid / dtDays : 0
            let infraActualScale = infra.total > 0.000001 && dtDays > 0 ? infraPaid / (infra.total * dtDays) : 1.0
            let infraActual = infra.scaled(by: clampd(infraActualScale, 0, 1))
            let policyActualScale = policyPayRatio
            let pScale = clampd(policyActualScale, 0, 1)
            let facilityConstructionPerDay = dtDays > 0 ? constructionSpent / dtDays : 0
            let paidPerDay = dtDays > 0 ? (maintPaid + infraPaid + armyPaid + policyPaid + constructionSpent) / dtDays : 0
            let netBalance = taxIncome + goldIncome + resourceTrade + manufacturingTrade - paidPerDay
            n.cityMaintenance = maintActual
            // Policy outcomes only work to the extent the treasury actually paid;
            // hoarded money buys no schools, hospitals or services.
            let payEffect = clampd(policyPayRatio, 0.10, 1.0)
            let effEduFund = eduFund * (0.25 + 0.75 * payEffect)
            let effHealthFund = healthFund * (0.25 + 0.75 * payEffect)
            n.spendingEffects = SpendingEffects(education: effEduFund, health: effHealthFund,
                                                lawOrder: lawFund * payEffect, science: scienceFund * payEffect,
                                                administration: adminFund * payEffect,
                                                culture: cultureFund * payEffect,
                                                welfare: welfareFund * payEffect)

            // Refresh built-facility totals after this step's construction and
            // closures; these drive literacy, health, life expectancy and QoL.
            var builtNow = CityFacilities()
            for ci in citiesByOwner[i] {
                if let f = cities[ci].facilities { builtNow.add(f) }
            }
            let fundNow = clampd(n.facilityFunding ?? 1.0, 0.15, 1.0)
            let cov = facilityCoverage(sum: builtNow, population: n.population,
                                       cityCount: citiesByOwner[i].count,
                                       nation: n, levels: infraLevels[i], funding: fundNow)
            n.publicFacilities = builtNow
            n.schools = builtNow.schools
            n.colleges = builtNow.colleges
            n.universities = builtNow.universities
            let effS = Int((Double(builtNow.schools) * fundNow).rounded())
            let effC = Int((Double(builtNow.colleges) * fundNow).rounded())
            let effU = Int((Double(builtNow.universities) * fundNow).rounded())
            n.literacyRate = Self.literacy(for: n, schools: effS, universities: effU, colleges: effC)
            n.facilityQuality = cov.quality
            n.facilityProductivity = cov.productivity
            n.facilityHealthCoverage = cov.health

            // Life expectancy: era and medical research set the base; health
            // spending/medication, food, hospitals, clean water and power lift
            // it further. Without those facilities people live shorter lives.
            let medicalLift = min(20.0, max(n.bonuses.health, 0.0) * 1.5)
            let healthSpendLift = clampd((healthFund - 1.0) * 7.0, -6.0, 10.0) * (0.35 + 0.65 * payEffect)
            let foodLift = (clampd(n.foodSecurity, 0.3, 1.3) - 0.8) * 8.0
            let hospitalLift = 8.0 * clampd(cov.hospitals, 0, 1.2)
            let waterLift = 5.0 * cov.water
            let powerLift = 2.0 * cov.power
            let neglectPenalty = -2.5 * (1.0 - clampd(cov.quality, 0, 1))
            let life = clampd(24.0 + 3.2 * eraD + medicalLift * 0.9 + healthSpendLift + foodLift
                              + hospitalLift + waterLift + powerLift + neglectPenalty, 20.0, 96.0)
            n.lifeExpectancy = life
            n.budget = GovernmentBudget(
                taxIncome: taxIncome,
                goldMining: goldIncome,
                resourceTrade: resourceTrade,
                manufacturingTrade: manufacturingTrade,
                cityMaintenance: maintActual,
                infrastructure: infraActual,
                militaryMaintenance: armyKeep * armyPay,
                militaryPurchases: armsPaid / max(dtDays, 1e-6),
                administration: admin * pScale,
                education: education * pScale,
                healthCare: healthCare * pScale,
                religionCulture: culture * pScale,
                lawOrder: law * pScale,
                welfare: welfare * pScale,
                scienceResearch: science * pScale,
                facilityConstruction: facilityConstructionPerDay,
                netBalance: netBalance
            )
            Self.runArmy(&n, units: armyUnits, roster: roster, orders: orders, upkeep: armyKeep, paid: armyPay, bought: armsBought, atWar: atWarNow, dtDays: dtDays)
            if !state { n.armyLedger?.recruits = 0; n.armyLedger?.refits = 0; n.armyLedger?.craft = 0 }
            n.military = Self.militaryDetails(for: n)

            // Happiness and stability drift toward their targets.
            let ht = computeHappinessTarget(n)
            let st = computeStabilityTarget(n)
            let k = 1.0 - exp(-dtDays / 6.0)
            n.happiness += (ht - n.happiness) * k
            n.stability += (st - n.stability) * k
            n.happiness = clampd(n.happiness, 3, 98)
            n.stability = clampd(n.stability, 3, 98)

            // Refresh city buildings when techs may have unlocked them.
            _ = cityCount[i]
            nations[i] = n
        }

        // Buildings / defense refresh (cheap; only when arrays differ).
        for ci in cities.indices {
            let o = cities[ci].ownerIndex
            guard o >= 0, o < count, alive[o] else { continue }
            var c = cities[ci]
            let b = buildingsFor(city: &c, nation: nations[o])
            if b != c.buildings {
                c.buildings = b
                revision += 1
            }
            let n = nations[o]
            c.foodShare = n.population > 0.01 ? n.foodProduction * (c.population / n.population) : 0
            cities[ci] = c
        }
        _ = day
    }

    // MARK: Periodic spatial update

    private func spatialUpdate(dtDays: Double, weather w: WeatherSimulation) {
        guard !nations.isEmpty else { return }
        computeFoodSummaries(weather: w, onlyNation: nil)

        // Keep every border close to a city: land that has fallen outside the reach
        // of all of a nation's cities (e.g. old far-flung claims, or a town that was
        // absorbed into a larger city) is released back to the wild. Re-checked
        // every 30 simulated days so city growth and mergers slowly reshape borders.
        let today = civDay()
        if today - lastCityBoundsDay >= 30.0 {
            lastCityBoundsDay = today
            enforceCityBounds()
        }

        // Expansion into unowned land: slow settler advance from the frontier,
        // held in check by the people actually living around each frontier region
        // (checked in expandNation) and only within reach of one of the nation's
        // cities (also checked in expandNation).
        for i in nations.indices where nations[i].isFounded && nations[i].isAlive {
            // The budget may bank up to the cost of the hardest habitable frontier
            // (alpine/desert/tundra), so a people can save for a push across
            // difficult ground toward a resource instead of being trapped on the
            // cheapest coastal or river strip.
            if nations[i].ordered(.noLand) { continue }
            var budget = min(nations[i].expansionBudget + expansionRate(nations[i]) * dtDays, 12.0)
            var claims = 0
            while budget >= 0.55 && claims < 4 {
                let spent = expandNation(index: i, budget: budget, weather: w)
                if spent <= 0 { break }
                budget = max(0, budget - spent)
                claims += 1
            }
            nations[i].expansionBudget = budget
        }

        // Found new towns close to their mother city.
        for i in nations.indices where nations[i].isFounded && nations[i].isAlive {
            attemptCityFounding(index: i, dtDays: dtDays)
        }

        // As transport and administration develop, towns near a larger city are
        // absorbed into it and become part of the main city.
        absorbTowns()

        // Diplomacy and warfare.
        updateNavyAndAirForce(dtDays: dtDays, ports: computePortCellsIfNeeded(alive: nations.map { $0.isFounded && $0.isAlive }, weather: w))
        updateWars(dtDays: dtDays, weather: w)

        // People move to neighbouring nations with better food conditions.
        updateMigration(dtDays: dtDays)

        // People also move between cities of the same nation: away from
        // high-tax, crowded or unhappy cities toward lower-tax cities with room.
        updateCityMigration(dtDays: dtDays)

        // The rulers decide automatically whether the realm needs another farm.
        autoBuildFarms()

        // Refresh buildings after any changes.
        for ci in cities.indices {
            let o = cities[ci].ownerIndex
            guard o >= 0, o < nations.count, nations[o].isAlive else { continue }
            var c = cities[ci]
            let b = buildingsFor(city: &c, nation: nations[o])
            if b != c.buildings {
                c.buildings = b
                revision += 1
            }
            cities[ci] = c
        }

        // Borders may have moved (expansion, conquest, new towns): re-resolve
        // which nation works each deposit and where each nation's port is.
        depositOwnersDirty = true
        portCacheDirty = true
    }

    /// Releases territory that lies clearly beyond the reach of every city of the
    /// owning nation, so borders only exist around cities (within their population-
    /// based reach plus a small border margin) and never hundreds of kilometres out
    /// in empty country. Also handles towns merged into a larger city: land that
    /// belonged to the merged town's far outskirts is returned to the wild unless
    /// another city's reach covers it.
    private func enforceCityBounds() {
        let count = nations.count
        if count == 0 { return }
        var reachPoints = [[(r: Int, c: Int, reach: Double)]](repeating: [], count: count)
        for i in 0..<count where nations[i].isFounded && nations[i].isAlive {
            for city in cities where city.ownerIndex == i {
                guard city.cellIndex >= 0, city.cellIndex < N else { continue }
                let cr = city.cellIndex / W, cc = city.cellIndex % W
                let reach = Self.cityTerritoryReach(population: city.population, nation: nations[i])
                reachPoints[i].append((cr, cc, reach))
            }
        }
        let margin = 0.50
        var released = [Int](repeating: 0, count: count)
        for cell in 0..<N {
            let o = Int(owners[cell])
            guard o >= 0, o < count, nations[o].isFounded, nations[o].isAlive else { continue }
            let pts = reachPoints[o]
            if pts.isEmpty { continue }
            let r = cell / W, c = cell % W
            var keep = false
            for cp in pts {
                var dx = abs(cp.c - c)
                if dx > W / 2 { dx = W - dx }
                let dy = cp.r - r
                let d = sqrt(Double(dx * dx + dy * dy))
                if d <= cp.reach + margin + 1e-9 { keep = true; break }
            }
            if !keep {
                owners[cell] = -1
                released[o] += 1
            }
        }
        var any = false
        for i in 0..<count where released[i] > 0 {
            nations[i].territoryCount = max(0, nations[i].territoryCount - released[i])
            any = true
        }
        if any {
            depositOwnersDirty = true
            portCacheDirty = true
            revision += 1
        }
    }

    /// Grid cells of every deposit, cached until the deposits themselves change.
    private func depositPoints() -> [DepositPoint] {
        if !depositPointsDirty && depositPointsCache.count == resourceDeposits.count {
            return depositPointsCache
        }
        var out: [DepositPoint] = []
        out.reserveCapacity(resourceDeposits.count)
        for (i, d) in resourceDeposits.enumerated() {
            let r = Int(floor((90.0 - d.lat) / 180.0 * Double(H)))
            guard r >= 0, r < H else { continue }
            let cRaw = Int(floor((d.lon + 180.0) / 360.0 * Double(W)))
            let c = ((cRaw % W) + W) % W
            out.append(DepositPoint(index: i, cell: r * W + c, r: r, c: c,
                                    type: d.type, concentration: d.concentration))
        }
        depositPointsCache = out
        depositPointsDirty = false
        return out
    }

    /// Settler effort to hold a frontier region, set by the land itself: open
    /// grassland, plains and woodland are easy; rainforest, desert, tundra and
    /// alpine country take much more. Coastlines and riverbanks get no special
    /// discount — a nation expands inland, not along the water.
    private func expansionCost(forCell idx: Int, weather w: WeatherSimulation) -> Double {
        let bio = Biome(rawValue: w.biome[idx]) ?? .grassland
        switch bio {
        case .grassland, .savanna: return 0.70
        case .temperateForest: return 0.78
        case .borealForest: return 0.88
        case .rainforest: return 1.05
        case .desert: return 1.45
        case .tundra: return 1.55
        case .alpine: return 2.20
        default: return 1.0
        }
    }

    // MARK: Migration

    private struct MigrationFlow {
        var from: Int
        var to: Int
        var amount: Double
    }

    private func addPopulation(to nationIdx: Int, amount: Double) {
        guard amount > 0 else { return }
        let indices = cities.indices.filter { cities[$0].ownerIndex == nationIdx }
        guard !indices.isEmpty else { return }
        let total = indices.reduce(0.0) { $0 + cities[$1].population }
        guard total > 0 else { return }
        for ci in indices {
            let before = cities[ci].population
            cities[ci].population = before + amount * (before / total)
        }
    }

    private func removePopulation(from nationIdx: Int, amount: Double) -> Double {
        let indices = cities.indices.filter { cities[$0].ownerIndex == nationIdx && cities[$0].population > 25.0 }
        guard !indices.isEmpty, amount > 0 else { return 0 }
        let total = indices.reduce(0.0) { $0 + cities[$1].population }
        let room = indices.reduce(0.0) { $0 + max(0.0, cities[$1].population - 25.0) }
        let take = min(amount, room)
        guard take > 0, total > 0 else { return 0 }
        let share = take / total
        var removed = 0.0
        for ci in indices {
            let before = cities[ci].population
            let after = max(25.0, before * (1.0 - share))
            cities[ci].population = after
            removed += before - after
        }
        return removed
    }

    /// People migrate from a nation to its land neighbours when those neighbours
    /// have better food conditions (food production relative to need). Each
    /// migration step is capped so no nation gains or loses more than **30 % of
    /// its original (pre-migration) population**, and the rates/totals are stored
    /// on the nation for display as immigration / emigration.
    private func updateMigration(dtDays: Double) {
        let count = nations.count
        guard count > 1, dtDays > 0 else { return }
        var alive = [Bool](repeating: false, count: count)
        var beforePop = [Double](repeating: 0, count: count)
        var foodCondition = [Double](repeating: 0, count: count), charm = [Double](repeating: 0, count: count)
        for c in cities where nations.indices.contains(c.ownerIndex) { charm[c.ownerIndex] += (c.venues?.attraction ?? 0) * c.population / max(25, nations[c.ownerIndex].population) }
        for i in 0..<count {
            alive[i] = nations[i].isFounded && nations[i].isAlive
            if alive[i] {
                beforePop[i] = max(25.0, nations[i].population)
                foodCondition[i] = nations[i].foodProduction / max(beforePop[i] * 0.022, 0.15)
            }
        }
        var flows: [MigrationFlow] = []
        for a in 0..<count where alive[a] {
            for b in landNeighbours(ofNationIndex: a) where b > a && b < count && alive[b] {
                if hasWar(a, b) { continue }
                let diff = foodCondition[b] - foodCondition[a] + (min(charm[b], 100) - min(charm[a], 100)) * 0.004      // food first, then a fine place to live
                guard abs(diff) > 0.05 else { continue }
                let from = diff > 0 ? a : b
                let to = diff > 0 ? b : a
                // Better food attracts people: up to 5 % of the source population a
                // year, scaled by how much better the destination's food is.
                let ratePerYear = min(0.05, 0.030 * abs(diff))
                let amount = beforePop[from] * ratePerYear * dtDays / 365.2425
                if amount > 1e-6 { flows.append(MigrationFlow(from: from, to: to, amount: amount)) }
            }
        }
        guard !flows.isEmpty else {
            for i in 0..<count where alive[i] {
                nations[i].immigrationRate = 0
                nations[i].emigrationRate = 0
            }
            return
        }
        var incoming = [Double](repeating: 0, count: count)
        var outgoing = [Double](repeating: 0, count: count)
        for f in flows { incoming[f.to] += f.amount; outgoing[f.from] += f.amount }
        // Never more than 30 % of the original (pre-migration) population.
        var inScale = [Double](repeating: 1, count: count)
        var outScale = [Double](repeating: 1, count: count)
        for i in 0..<count where alive[i] {
            let cap = 0.30 * beforePop[i]
            if incoming[i] > cap, incoming[i] > 0 { inScale[i] = cap / incoming[i] }
            if outgoing[i] > cap, outgoing[i] > 0 { outScale[i] = cap / outgoing[i] }
        }
        for k in flows.indices {
            flows[k].amount *= min(inScale[flows[k].to], outScale[flows[k].from])
        }
        var movedIn = [Double](repeating: 0, count: count)
        var movedOut = [Double](repeating: 0, count: count)
        for f in flows {
            let actual = removePopulation(from: f.from, amount: f.amount)
            if actual > 0 {
                addPopulation(to: f.to, amount: actual)
                movedOut[f.from] += actual
                movedIn[f.to] += actual
            }
        }
        for i in 0..<count where alive[i] {
            nations[i].immigrationRate = movedIn[i] / dtDays
            nations[i].emigrationRate = movedOut[i] / dtDays
            if movedIn[i] > 0 { nations[i].immigrationTotal = (nations[i].immigrationTotal ?? 0) + movedIn[i] }
            if movedOut[i] > 0 { nations[i].emigrationTotal = (nations[i].emigrationTotal ?? 0) + movedOut[i] }
            if movedIn[i] > 0 || movedOut[i] > 0 {
                nations[i].population = max(25.0, nations[i].population + movedIn[i] - movedOut[i])
            }
        }
        if movedIn.contains(where: { $0 > 0 }) || movedOut.contains(where: { $0 > 0 }) { revision += 1 }
    }

    /// City attractiveness score used for internal migration: tax rate has a
    /// strong effect, along with happiness, housing room, wealth and crime.
    private func cityAttractiveness(_ c: City, nation n: Nation, taxRate: Double, capacity: Double) -> Double {
        let tax = clampd(taxRate, 0.02, 0.45)
        let crowding = clampd(c.population / max(capacity, 40.0), 0.0, 1.6)
        let perCapita = c.population > 1.0 ? c.gdp / c.population / 365.2425 : 0.0
        var score = 0.0
        score += (c.happiness - 55.0) * 0.85
        score -= (tax - 0.12) * 240.0
        score += (0.85 - min(crowding, 1.5)) * 34.0
        score += (perCapita - 1.5) * 9.0
        score -= (c.crimeRate ?? 0.05) * 80.0
        score += (c.venues?.attraction ?? 0) * 0.35      // halls, arenas, theatres, gardens
        return score
    }

    /// Internal city-to-city migration driven by taxation and living conditions.
    /// Tax differences are deliberately weighty: a city taxing 30 % versus 8 %
    /// loses roughly 53 attractiveness points (more than the happiness and
    /// housing terms combined), so people move out of heavily taxed cities into
    /// lightly taxed ones until the populations and tax bases rebalance.
    private func updateCityMigration(dtDays: Double) {
        guard dtDays > 0 else { return }
        let count = nations.count
        guard count > 0 else { return }
        for i in 0..<count where nations[i].isFounded && nations[i].isAlive {
            let owned = cities.indices.filter { cities[$0].ownerIndex == i }
            guard owned.count > 1 else {
                for ci in owned { cities[ci].netMigrationPerDay = 0 }
                continue
            }
            let n = nations[i]
            var caps = [Double](repeating: 0, count: owned.count)
            var rates = [Double](repeating: 0, count: owned.count)
            var scores = [Double](repeating: 0, count: owned.count)
            var pops = [Double](repeating: 0, count: owned.count)
            var totalPop = 0.0
            for (k, ci) in owned.enumerated() {
                let c = cities[ci]
                caps[k] = cityPopulationCap(n, city: c)
                rates[k] = n.taxRate(in: c)
                scores[k] = cityAttractiveness(c, nation: n, taxRate: rates[k], capacity: caps[k])
                pops[k] = c.population
                totalPop += c.population
            }
            guard totalPop > 1.0 else { continue }
            var avgScore = 0.0
            for k in 0..<owned.count { avgScore += scores[k] * pops[k] }
            avgScore /= totalPop
            var sendAmounts = [Double](repeating: 0, count: owned.count)
            var recvWeights = [Double](repeating: 0, count: owned.count)
            var totalOut = 0.0
            var totalIn = 0.0
            for k in 0..<owned.count {
                let delta = scores[k] - avgScore
                let ratePerDay = clampd(delta * 0.00004, -0.004, 0.004)
                if ratePerDay < 0 {
                    let want = pops[k] * (-ratePerDay) * dtDays
                    let can = max(0.0, pops[k] - 25.0)
                    let amt = min(want, can)
                    sendAmounts[k] = amt
                    totalOut += amt
                } else if ratePerDay > 0 {
                    recvWeights[k] = pops[k] * ratePerDay * dtDays
                    totalIn += recvWeights[k]
                }
            }
            guard totalOut > 1e-6, totalIn > 1e-6 else {
                for k in 0..<owned.count { cities[owned[k]].netMigrationPerDay = 0 }
                continue
            }
            // Move the smaller of requested inflow/outflow, scaling the other side.
            let moved = min(totalOut, totalIn)
            let outScale = totalOut > 0 ? moved / totalOut : 0
            let inScale = totalIn > 0 ? moved / totalIn : 0
            var net = [Double](repeating: 0, count: owned.count)
            for k in 0..<owned.count {
                if sendAmounts[k] > 0 {
                    let amt = sendAmounts[k] * outScale
                    cities[owned[k]].population = max(25.0, pops[k] - amt)
                    net[k] -= amt
                } else if recvWeights[k] > 0 {
                    let amt = recvWeights[k] * inScale
                    cities[owned[k]].population = pops[k] + amt
                    net[k] += amt
                }
            }
            for k in 0..<owned.count {
                cities[owned[k]].netMigrationPerDay = net[k] / dtDays
            }
            // Total population is conserved; city shares change.
            if moved > 1e-5 { revision += 1 }
        }
    }

    /// Claims at most one new region, if the nation's settler budget can pay for
    /// it. Returns the budget spent (0 if nothing was claimed).
    ///
    /// Expansion grows the realm as a compact body from its borders, preferring
    /// frontier cells that fill in around existing territory and that lie toward
    /// unclaimed resource deposits the nation can use (richer deposits pull the
    /// frontier harder). Food potential is only a minor pull — and fishing is
    /// excluded so a people no longer creeps in one-cell ribbons along coasts and
    /// rivers — while the cost of the land itself decides how long it takes to
    /// save up and settle harder ground inland.
    private func expandNation(index: Int, budget: Double, weather w: WeatherSimulation) -> Double {
        guard budget > 0 else { return 0 }
        let me = Int16(index)
        var candidates: [Int32] = []
        candidates.reserveCapacity(128)
        for i in 0..<N where owners[i] == me {
            let r = i / W, c = i % W
            // West / east / north / south.
            let wI = r * W + (c == 0 ? W - 1 : c - 1)
            if owners[wI] < 0 && habitable[wI] { candidates.append(Int32(wI)) }
            let eI = r * W + (c == W - 1 ? 0 : c + 1)
            if owners[eI] < 0 && habitable[eI] { candidates.append(Int32(eI)) }
            if r > 0 {
                let nI = (r - 1) * W + c
                if owners[nI] < 0 && habitable[nI] { candidates.append(Int32(nI)) }
            }
            if r < H - 1 {
                let sI = (r + 1) * W + c
                if owners[sI] < 0 && habitable[sI] { candidates.append(Int32(sI)) }
            }
        }
        if candidates.isEmpty { return 0 }
        // Only land with some food potential is worth settling at all.
        candidates.removeAll { landFood[Int($0)] < 0.05 }
        if candidates.isEmpty { return 0 }
        // Keep only frontier regions the people living nearby can actually hold.
        candidates.removeAll { !hasPopulationSupport(forNation: index, region: Int($0)) }
        if candidates.isEmpty { return 0 }
        // Only cells within the territory reach of one of the nation's own cities
        // may be claimed: the border grows around cities and with them, never
        // hundreds of kilometres away from the nearest city. A new town starts
        // small and its reach grows as its population grows.
        var cityPoints: [(r: Int, c: Int, reach: Double)] = []
        for city in cities where city.ownerIndex == index {
            let cr = city.cellIndex / W, cc = city.cellIndex % W
            let reach = Self.cityTerritoryReach(population: city.population, nation: nations[index])
            cityPoints.append((cr, cc, reach))
        }
        if cityPoints.isEmpty { return 0 }
        candidates.removeAll { c in
            let idx = Int(c)
            let r = idx / W, col = idx % W
            for cp in cityPoints {
                var dx = abs(cp.c - col)
                if dx > W / 2 { dx = W - dx }
                let dy = cp.r - r
                let d = sqrt(Double(dx * dx + dy * dy))
                if d <= cp.reach + 1e-9 { return false }
            }
            return true
        }
        if candidates.isEmpty { return 0 }

        // Unclaimed, non-exhausted deposits within reach of the frontier attract
        // expansion toward them. Filter by the frontier's row span first so each
        // candidate only checks the deposits nearby.
        var minR = H, maxR = 0
        for c in candidates {
            let rr = Int(c) / W
            if rr < minR { minR = rr }
            if rr > maxR { maxR = rr }
        }
        let pullRadius = 4
        let nationEra = nations[index].era
        var nearby: [DepositPoint] = []
        for p in depositPoints() {
            if p.r < minR - pullRadius || p.r > maxR + pullRadius { continue }
            if p.index < resourceDeposits.count && resourceDeposits[p.index].isDepleted { continue }
            if owners[p.cell] >= 0 { continue }   // only wilderness resources pull
            nearby.append(p)
        }

        var bestIdx = -1
        var bestValue = -Double.greatestFiniteMagnitude
        var bestCost = 1.0
        for c in candidates {
            let idx = Int(c)
            let cost = expansionCost(forCell: idx, weather: w)
            // Unaffordable right now: keep saving for it while cheaper ground may
            // still be settled in the meantime.
            if cost > budget + 1e-9 { continue }
            let r = idx / W, col = idx % W
            // Compactness: how many of the eight surrounding cells already belong
            // to this nation. A cell with several owned neighbours fills out the
            // realm's body; a lone tip with one neighbour would make a thin arm.
            var support = 0
            for dr in -1...1 {
                let rr = r + dr
                if rr < 0 || rr >= H { continue }
                for dc in -1...1 {
                    if dr == 0 && dc == 0 { continue }
                    let cc = ((col + dc) % W + W) % W
                    if owners[rr * W + cc] == me { support += 1 }
                }
            }
            // Strongly prefer filling bays and rounding the border: a lone tip
            // (1 owned neighbour) scores ~1.02 while a rounded edge (3-4 owned
            // neighbours) scores ~1.86-2.28, so territory grows as a bubble
            // instead of stretching out in a line.
            let compact = 0.60 + 0.42 * Double(support)     // 1 neighbour → 1.02, 4 → 2.28
            // Farming and herding appeal only (fishing is deliberately excluded so
            // coasts do not become ribbons); a minor term next to compactness and
            // resources.
            let landAppeal = Double(cropBase[idx] + pastureBase[idx])
            // Resource pull: richer, more usable deposits nearby draw the frontier.
            var pull = 0.0
            for p in nearby {
                let dy = p.r - r
                if abs(dy) > pullRadius { continue }
                var dx = abs(p.c - col)
                if dx > W / 2 { dx = W - dx }
                if dx > pullRadius { continue }
                let dist = sqrt(Double(dx * dx + dy * dy))
                if dist > Double(pullRadius) + 0.01 { continue }
                let usable = p.type.minimumEra <= nationEra
                let worth = min(p.type.baseValue, 8.0) * (0.45 + 0.55 * clampd(p.concentration, 0.2, 1.0))
                let decay = 1.0 / (1.0 + 0.55 * dist)
                pull += worth * decay * (usable ? 1.0 : 0.45)
            }
            let jitter = Double(rng.nextFloat()) * 0.18
            // Resources still attract the frontier, but capped so they bend the
            // bubble toward rich ground rather than pulling it into a thin arm.
            let value = (compact * (1.0 + 0.30 * min(pull, 6.0)) + 0.20 * landAppeal + jitter) / cost
            if value > bestValue {
                bestValue = value
                bestIdx = idx
                bestCost = cost
            }
        }
        guard bestIdx >= 0, budget >= bestCost, owners[bestIdx] < 0 else { return 0 }
        owners[bestIdx] = me
        nations[index].territoryCount += 1
        revision += 1
        return bestCost
    }

    /// Civ V-style city spacing, adapted so borders touch: a new city must be
    /// at least 2 tiles (grid cells) from another city of its own nation and
    /// at least 3 tiles from a foreign city.
    static let minOwnCitySeparationCells: Int = 2
    static let minForeignCitySeparationCells: Int = 3
    /// Civ V-style workable ring used when scoring a city site (rings 1–3).
    static let cityWorkableRadius: Int = 3

    /// A rough production yield for a tile, used only when scoring city sites:
    /// forest, hills and mountains are productive; open plains and grassland are
    /// moderate; desert, tundra and ice are poor.
    private static func cityProductionPotential(cell: Int, weather w: WeatherSimulation) -> Double {
        let bio = Biome(rawValue: w.biome[cell]) ?? .ocean
        var p: Double
        switch bio {
        case .alpine: p = 0.95
        case .temperateForest: p = 0.65
        case .borealForest: p = 0.55
        case .rainforest: p = 0.45
        case .grassland: p = 0.50
        case .savanna: p = 0.45
        case .desert: p = 0.22
        case .tundra: p = 0.22
        case .iceCap: p = 0.05
        default: p = 0.0
        }
        let elev = clampd(Double(w.elevation[cell]), 0.0, 1.0)
        if elev > 0.42 { p += (elev - 0.42) * 1.4 }
        return p
    }

    /// How favourable the live weather and ground are for growing food at a
    /// cell: mild warmth (not frost or scorching heat), moist/fertile soil and
    /// river water. Used by the AI when choosing where to found a new village:
    /// it prefers good growing weather and moves toward rivers rather than
    /// dropping a settlement at random.
    private func cityGrowingWeather(cell: Int, weather w: WeatherSimulation) -> Double {
        let t = Double(w.temp[cell])
        let soil = Double(w.soil[cell])
        let moist = Double(w.moisture[cell])
        let river = Double(w.river[cell])
        let bio = Biome(rawValue: w.biome[cell]) ?? .grassland
        // Crops do best around 22 °C; growth falls off in frost or extreme heat.
        let tempF = exp(-pow((t - 22.0) / 15.0, 2.0))
        let coldF = t < 3.0 ? (0.55 + 0.15 * max(0.0, t + 3.0)) : 1.0
        let waterF = clampd(0.22 + 0.58 * soil + 0.38 * moist + 0.55 * river, 0.0, 1.25)
        let bioF: Double
        switch bio {
        case .desert: bioF = 0.55
        case .tundra, .iceCap, .alpine: bioF = 0.55
        case .rainforest: bioF = 0.85
        default: bioF = 1.0
        }
        return clampd(tempF * coldF * waterF * bioF, 0.0, 1.25)
    }

    /// Civ V-style site evaluator: scores a candidate city site by the food and
    /// production of the workable rings around it, nearby resource deposits,
    /// fresh water (river), coastal access, hills, and the overlap/penalty of
    /// settling close to existing cities, with a gentle push toward the frontier.
    private func citySiteScore(cell j: Int, nationIndex idx: Int, weather w: WeatherSimulation,
                               deposits: [DepositPoint], capital: City, bubbleSpread: Bool = true) -> Double {
        let sr = j / W, sc = j % W
        // Water availability: river on the site or close by. The AI prefers a
        // site on/next to a river, and if none is adjacent prefers the candidate
        // that moves closest toward one.
        var riverDist = 99
        for dr in -6...6 {
            let rr = sr + dr
            if rr < 0 || rr >= H { continue }
            for dc in -6...6 {
                let cc = ((sc + dc) % W + W) % W
                if w.river[rr * W + cc] > 0.25 {
                    riverDist = min(riverDist, max(abs(dr), abs(dc)))
                }
            }
        }
        let fresh = riverDist == 0 ? 1.0 : (riverDist == 1 ? 0.85 : 0.0)
        let riverPull: Double
        switch riverDist {
        case 0: riverPull = 1.0
        case 1: riverPull = 0.85
        case 2: riverPull = 0.55
        case 3: riverPull = 0.32
        case 4: riverPull = 0.15
        case 5: riverPull = 0.08
        default: riverPull = riverDist <= 6 ? 0.04 : 0.0
        }
        let coastal = isCoastalCell(j, w: w) ? 1.0 : 0.0
        let hill = w.elevation[j] > 0.45 ? 1.0 : 0.0

        var food = Double(landFood[j])
        var prod = Self.cityProductionPotential(cell: j, weather: w)
        let weatherCenter = cityGrowingWeather(cell: j, weather: w)
        var weatherRing = 0.0
        var weatherWeight = 0.0
        let radius = Self.cityWorkableRadius
        for dr in -radius...radius {
            let rr = sr + dr
            if rr < 0 || rr >= H { continue }
            for dc in -radius...radius {
                if dr == 0 && dc == 0 { continue }
                let d = max(abs(dr), abs(dc))
                let weight: Double
                switch d {
                case 1: weight = 0.70
                case 2: weight = 0.40
                default: weight = 0.18
                }
                let cc = ((sc + dc) % W + W) % W
                let k = rr * W + cc
                if w.ocean[k] > 0.5 { continue }
                food += Double(landFood[k]) * weight
                prod += Self.cityProductionPotential(cell: k, weather: w) * weight
                weatherRing += cityGrowingWeather(cell: k, weather: w) * weight
                weatherWeight += weight
            }
        }
        let weatherAvg = weatherWeight > 0.0001 ? weatherRing / weatherWeight : weatherCenter
        var resource = 0.0
        for p in deposits {
            if p.index >= 0, p.index < resourceDeposits.count, resourceDeposits[p.index].isDepleted { continue }
            let dr = abs(p.r - sr)
            if dr > radius { continue }
            var dc = abs(p.c - sc)
            if dc > W / 2 { dc = W - dc }
            if dc > radius { continue }
            let d = max(dr, dc)
            let weight: Double = d <= 1 ? 1.0 : (d == 2 ? 0.65 : 0.30)
            let worth = min(p.type.baseValue, 8.0) * (0.45 + 0.55 * clampd(p.concentration, 0.2, 1.0))
            resource += worth * weight
        }
        var nearestOwn = 99
        var nearestForeign = 99
        var nearOwn = 0
        var ownOffsets: [(dx: Double, dy: Double)] = []
        let capLat = capital.lat, capLon = capital.lon
        for oc in cities {
            let or = oc.cellIndex / W, ocol = oc.cellIndex % W
            let dRow = abs(or - sr)
            var dCol = abs(ocol - sc)
            if dCol > W / 2 { dCol = W - dCol }
            let d = max(dRow, dCol)
            if oc.ownerIndex == idx {
                nearestOwn = min(nearestOwn, d)
                if d <= 5 { nearOwn += 1 }
                let dx = wrapLonDeg(oc.lon - capLon) * cos(capLat * .pi / 180)
                let dy = oc.lat - capLat
                ownOffsets.append((dx, dy))
            } else {
                nearestForeign = min(nearestForeign, d)
            }
        }
        let capR = capital.cellIndex / W, capC = capital.cellIndex % W
        let capDR = abs(capR - sr)
        var capDC = abs(capC - sc)
        if capDC > W / 2 { capDC = W - capDC }
        let capitalDist = Double(max(capDR, capDC))

        // Bubble spread around the realm's centroid: penalise a candidate that
        // lies in the same direction from the realm as existing cities (which
        // would stack new cities into a line) or far beyond the average city
        // radius (which would stretch the realm into a thin arm). This is used
        // for land border towns; overseas seafaring colonies are exempt.
        var anglePenalty = 0.0
        var radialPenalty = 0.0
        if bubbleSpread && ownOffsets.count >= 2 {
            let ownN = Double(ownOffsets.count)
            var centX = 0.0, centY = 0.0, meanR = 0.0
            for o in ownOffsets {
                centX += o.dx; centY += o.dy
                meanR += sqrt(o.dx * o.dx + o.dy * o.dy)
            }
            centX /= ownN; centY /= ownN; meanR /= ownN
            let center = cellCenter(j)
            let candDX = wrapLonDeg(center.lon - capLon) * cos(capLat * .pi / 180)
            let candDY = center.lat - capLat
            let relX = candDX - centX
            let relY = candDY - centY
            let candR = sqrt(relX * relX + relY * relY)
            let candAngle = atan2(relY, relX)
            var angleCrowd = 0.0
            for o in ownOffsets {
                let ox = o.dx - centX, oy = o.dy - centY
                if ox * ox + oy * oy < 0.04 { continue }
                let ang = atan2(oy, ox)
                var diff = abs(candAngle - ang)
                if diff > Double.pi { diff = 2.0 * Double.pi - diff }
                angleCrowd += exp(-pow(diff / 0.62, 2.0))
            }
            anglePenalty = angleCrowd * 24.0
            let radialLimit = max(2.8, meanR + 2.2)
            radialPenalty = max(0.0, candR - radialLimit) * 5.0
        }

        // How many already-owned cells surround this border site. A site that
        // fills a bay of the realm (2-3 owned neighbours) is preferred over a
        // lone tip (1 owned neighbour), which keeps the realm growing as a
        // rounded bubble instead of stretching out in a thin line/arm.
        var ownSupport = 0
        for dr in -1...1 {
            let rr = sr + dr
            if rr < 0 || rr >= H { continue }
            for dc in -1...1 {
                if dr == 0 && dc == 0 { continue }
                let cc = ((sc + dc) % W + W) % W
                if owners[rr * W + cc] == Int16(idx) { ownSupport += 1 }
            }
        }

        // Overlapping workable land with existing cities is less attractive;
        // many own cities already near the site (crowding one side of the realm)
        // are penalised so new cities spread around the whole border in a bubble.
        let ownPenalty = max(0.0, 7.0 - Double(nearestOwn)) * 0.30
        let crowdPenalty = Double(max(0, nearOwn - 1)) * 0.55
        let borderSupport = Double(ownSupport) * 0.40
        let foreignPenalty = nearestForeign < 99 ? max(0.0, 5.0 - Double(nearestForeign)) * 0.45 : 0.0
        let outward = min(Double(nearestOwn), 8.0) * 0.05 + min(capitalDist, 12.0) * 0.005
        // A site is chosen for good growing weather and river water first, then
        // food/production/resources, border integration and spreading. There is
        // no random bonus: the AI evaluates candidates and takes the best.
        let score = food * 6.0 + prod * 1.8 + resource * 2.2
            + weatherCenter * 10.0 + weatherAvg * 8.0
            + riverPull * 14.0 + fresh * 2.0
            + coastal * 0.9 + hill * 0.35
            + borderSupport + outward - ownPenalty - crowdPenalty - foreignPenalty
            - anglePenalty - radialPenalty
        return score
    }

    private func attemptCityFounding(index: Int, dtDays: Double) {
        var n = nations[index]
        n.cityFoundBudget += dtDays
        if n.ordered(.noTowns) || aiPausedCityFounding.contains(n.id) && !n.ordered(.newTown) {
            // God, or the AI ruler has chosen to hold off founding towns for now.
            let interval = cityFoundingInterval(n) * 365.2425
            n.cityFoundBudget = min(n.cityFoundBudget, interval)
            nations[index] = n
            return
        }
        let ownedCities = cities.filter { $0.ownerIndex == index }.count
        // City capacity now follows population: every 500 people support another
        // city (plus a small government bonus), so as the people grow more towns
        // may be founded.
        let capacity = 2 + Int(n.population / 500.0) + n.government.cityCapacityBonus
        guard ownedCities < capacity, ownedCities > 0 else {
            n.cityFoundBudget = min(n.cityFoundBudget, 2.0)
            nations[index] = n
            return
        }
        // Settlers leave once the short founding interval has passed; the budget
        // stops growing while the nation waits for a full mother city or the gold
        // to pay for the expedition.
        let interval = cityFoundingInterval(n) * 365.2425
        guard n.cityFoundBudget >= interval else {
            nations[index] = n
            return
        }
        n.cityFoundBudget = interval
        // Settlers are not conjured out of nothing: a mother city must have people
        // to spare, and the founding group moves from her to the new town.
        let settlers = 85.0 + n.attributes.fertility * 65.0 + n.attributes.hardWork * 35.0
        var motherIndex = -1
        var motherPop = 0.0
        for (ci, c) in cities.enumerated() where c.ownerIndex == index {
            if c.population > motherPop { motherPop = c.population; motherIndex = ci }
        }
        guard motherIndex >= 0, motherPop >= settlers + 260.0 else {
            nations[index] = n
            return
        }
        // The second city is settled by the people's own effort, for a people of one
        // city has no treasury. More than two take a state that can pay for them.
        let cost = n.hasTreasury ? cityFoundingCost(n, existingCities: ownedCities, expectedPopulation: settlers) : 0
        guard n.hasTreasury ? n.treasury >= cost : ownedCities < 2 else {
            nations[index] = n
            return
        }
        // Land border settlement: an unowned frontier cell touching territory
        // the nation already holds, so the new city's border immediately touches
        // the old one. Sites spread around the whole border in a rounded bubble.
        //
        // Seafaring settlement: a nation with water transport/shipping may also
        // sail from any of its coastal cities or its port to found a new coastal
        // city up to its colony range away — including on another continent and
        // far from the main border, with no land-border requirement. It still
        // claims its own coastal cell and grows its own bubble from there.
        guard let w = weather else { nations[index] = n; return }
        let mother = cities[motherIndex]
        let capital = n.capitalCityID.flatMap { city(id: $0) } ?? mother
        let me = Int16(index)
        var frontierSet = Set<Int>()
        for i in 0..<N where owners[i] == me {
            let r = i / W, c = i % W
            for dr in -1...1 {
                let rr = r + dr
                if rr < 0 || rr >= H { continue }
                for dc in -1...1 {
                    if dr == 0 && dc == 0 { continue }
                    let cc = ((c + dc) % W + W) % W
                    let j = rr * W + cc
                    if owners[j] < 0 && habitable[j] && landFood[j] >= 0.05 {
                        frontierSet.insert(j)
                    }
                }
            }
        }
        var cityCoords: [(r: Int, c: Int, own: Bool)] = []
        cityCoords.reserveCapacity(cities.count)
        for c in cities { cityCoords.append((c.cellIndex / W, c.cellIndex % W, c.ownerIndex == index)) }
        func spacingOK(_ j: Int) -> Bool {
            let rr = j / W, col = j % W
            for cp in cityCoords {
                let dRow = abs(cp.r - rr)
                var dCol = abs(cp.c - col)
                if dCol > W / 2 { dCol = W - dCol }
                let minSep = cp.own ? Self.minOwnCitySeparationCells : Self.minForeignCitySeparationCells
                if max(dRow, dCol) < minSep { return false }
            }
            return true
        }
        var landCandidates: [Int] = []
        landCandidates.reserveCapacity(frontierSet.count)
        for j in frontierSet where spacingOK(j) {
            landCandidates.append(j)
        }
        landCandidates.sort()

        let shippingLvl = shippingLevel(ofNation: index)
        let colonyRange = Self.cityColonyRange(forLevel: shippingLvl)
        var seaCandidates: [Int] = []
        let comps = landComponents(weather: w)
        var ownLandComps = Set<Int>()
        for oc in cities where oc.ownerIndex == index {
            if oc.cellIndex >= 0, oc.cellIndex < N { ownLandComps.insert(comps[oc.cellIndex]) }
        }
        if shippingLvl >= 1, colonyRange > 0 {
            var sourceCenters: [(lat: Double, lon: Double)] = []
            var seenSources = Set<Int>()
            for oc in cities where oc.ownerIndex == index {
                if oc.cellIndex >= 0, oc.cellIndex < N, isCoastalCell(oc.cellIndex, w: w),
                   seenSources.insert(oc.cellIndex).inserted {
                    let sc = cellCenter(oc.cellIndex)
                    sourceCenters.append((sc.lat, sc.lon))
                }
            }
            var alive = [Bool](repeating: false, count: nations.count)
            for i in 0..<nations.count { alive[i] = nations[i].isFounded && nations[i].isAlive }
            let ports = computePortCellsIfNeeded(alive: alive, weather: w)
            if index < ports.count, ports[index] >= 0, seenSources.insert(ports[index]).inserted {
                let sc = cellCenter(ports[index])
                sourceCenters.append((sc.lat, sc.lon))
            }
            if !sourceCenters.isEmpty {
                for j in 0..<N {
                    if owners[j] >= 0 || !habitable[j] || landFood[j] < 0.05 { continue }
                    if frontierSet.contains(j) { continue }
                    if !isCoastalCell(j, w: w) { continue }
                    if !spacingOK(j) { continue }
                    let tc = cellCenter(j)
                    var reachable = false
                    for sc in sourceCenters {
                        if Self.distanceDegrees(lat1: tc.lat, lon1: tc.lon, lat2: sc.lat, lon2: sc.lon) <= colonyRange {
                            reachable = true
                            break
                        }
                    }
                    if reachable { seaCandidates.append(j) }
                }
            }
        }
        guard !landCandidates.isEmpty || !seaCandidates.isEmpty else {
            // No legal border or sea site right now: wait a month before retrying.
            n.cityFoundBudget = max(0, interval - 30.0)
            nations[index] = n
            return
        }
        let deposits = depositPoints()
        func bestSite(_ list: [Int], sea: Bool) -> (cell: Int, score: Double) {
            var topCell = -1
            var topScore = -Double.greatestFiniteMagnitude
            for cand in list {
                var s = citySiteScore(cell: cand, nationIndex: index, weather: w, deposits: deposits, capital: capital, bubbleSpread: !sea)
                if sea {
                    s += 1.5
                    if !ownLandComps.contains(comps[cand]) { s += 3.0 }
                }
                if s > topScore {
                    topScore = s
                    topCell = cand
                }
            }
            return (topCell, topScore)
        }
        let landBest = bestSite(landCandidates, sea: false)
        let seaBest = bestSite(seaCandidates, sea: true)
        var bestCell = -1
        if landBest.cell >= 0 && seaBest.cell >= 0 {
            // Seafaring peoples may sail to a coastal/overseas colony, but only
            // when that site is genuinely better (good weather/river/coast);
            // never a blind random pick.
            bestCell = seaBest.score > landBest.score ? seaBest.cell : landBest.cell
        } else if seaBest.cell >= 0 {
            bestCell = seaBest.cell
        } else if landBest.cell >= 0 {
            bestCell = landBest.cell
        }
        guard bestCell >= 0 else {
            n.cityFoundBudget = max(0, interval - 30.0)
            nations[index] = n
            return
        }
        let center = cellCenter(bestCell)
        n.treasury -= cost
        let pop = settlers
        // The founding group leaves the mother city.
        cities[motherIndex].population = max(25.0, cities[motherIndex].population - pop)
        let name = uniqueCityName()
        var city = City(name: name, cellIndex: bestCell, lat: center.lat, lon: center.lon, ownerIndex: index, founderIndex: index, isCapital: false, population: pop, foundedDay: civDay())
        city.happiness = clampd(n.happiness + 2, 5, 98)
        // The settlement itself claims its own cell; the land around it is filled
        // in later only as the people living there grow (see expansion above).
        if owners[bestCell] < 0 {
            owners[bestCell] = Int16(index)
            n.territoryCount += 1
        }
        city.buildings = buildingsFor(city: &city, nation: n)
        city.gdp = cityGDP(pop: pop, nation: n)
        city.crimeRate = cityCrimeRate(city, n)
        cities.append(city)
        n.citiesFounded += 1
        n.cityFoundBudget = 0
        nations[index] = n
        revision += 1
    }

    /// How far (in degrees) a city's urban reach extends over neighbouring towns
    /// as technology develops: about 1.2° (130 km) in the Stone Age, ~1.9° in the
    /// Classical Age, ~3.3° in the Electric Age and ~3.9° in the Information Age.
    static func urbanReach(for n: Nation) -> Double {
        let era = min(max(n.era, 0), TechTree.eras.count - 1)
        let admin = min(n.bonuses.administration + n.bonuses.expansion, 10.0)
        return min(4.2, 1.15 + 0.20 * Double(era) + 0.10 * admin)
    }

    /// Later, as technology develops, towns close to a much larger city may be
    /// absorbed by it: the town's people and name become part of the main city,
    /// which grows larger while the town disappears as a separate settlement.
    /// Merging is deliberately hard: a town must have existed for at least **200
    /// years**, and the absorbing city must be at least **100× more populous**.
    /// Most towns therefore remain separate settlements and grow their own borders.
    private func absorbTowns() {
        guard !cities.isEmpty else { return }
        let now = civDay()
        let minAge = 200.0 * 365.2425
        for index in nations.indices where nations[index].isFounded && nations[index].isAlive {
            let reach = Self.urbanReach(for: nations[index])
            var guardCount = 0
            while guardCount < 16 {
                guardCount += 1
                let ownedIndices = cities.indices.filter { cities[$0].ownerIndex == index }
                var bestTown = -1
                var bestMain = -1
                var bestDist = Double.greatestFiniteMagnitude
                for ti in ownedIndices where !cities[ti].isCapital {
                    let town = cities[ti]
                    if now - town.foundedDay < minAge { continue }
                    for mi in ownedIndices where mi != ti {
                        let main = cities[mi]
                        guard main.population >= town.population * 100.0 else { continue }
                        let dx = wrapLonDeg(main.lon - town.lon) * cos((main.lat + town.lat) * 0.5 * .pi / 180)
                        let dy = main.lat - town.lat
                        let d = sqrt(dx * dx + dy * dy)
                        if d <= reach && d < bestDist {
                            bestDist = d
                            bestTown = ti
                            bestMain = mi
                        }
                    }
                }
                guard bestTown >= 0, bestMain >= 0 else { break }
                let town = cities[bestTown]
                // The absorbed town's built-up district keeps its people and adds
                // housing for some further growth — not a whole new city's worth.
                let townPop = town.population
                let absorbed = min(420.0, max(60.0, townPop * 0.9))
                cities[bestMain].absorbedCapacity = (cities[bestMain].absorbedCapacity ?? 0.0) + absorbed
                cities[bestMain].population += town.population
                cities[bestMain].absorbedTowns = (cities[bestMain].absorbedTowns ?? 0) + 1
                var names = cities[bestMain].absorbedNames ?? []
                if names.count < 24 { names.append(town.name) }
                cities[bestMain].absorbedNames = names
                if nations[index].capitalCityID == town.id {
                    nations[index].capitalCityID = cities[bestMain].id
                }
                cities.remove(at: bestTown)
                revision += 1
            }
        }
    }

    // MARK: Food and weather

    /// What a piece of land grows: temperature and water pick the harvest, and later crops wait for
    /// farming knowledge. The food basket and the fields drawn around a settlement both use this rule.
    @inline(__always)
    private static func cropMix(_ bio: Biome, temp: Float, water effWet: Float, agri a: Int, thin: Bool, _ add: (Int, Float) -> Void) {
        if bio == .desert {
            // River valleys in the desert: barley, wheat, dates and figs.
            add(1, 0.85); add(0, 0.75); add(13, 0.80); add(14, 0.60)
            add(9, 0.40); add(5, 0.35); add(10, 0.30)
            if a >= 4 { add(12, 0.35); add(11, 0.30) }
        } else if temp < 2.5 {
            // Frost lands can still farm hardy crops.
            add(3, 0.60); add(15, 0.50)
            if a >= 6 { add(16, 0.40); add(2, 0.30) }
        } else if temp < 9.0 {
            add(1, 0.60); add(2, 0.50); add(3, 0.40)
            if a >= 6 { add(15, 0.40) }
            if a >= 10 { add(16, 0.45) }
            if thin { add(3, 0.25) }
        } else if temp < 15.0 {
            add(0, 0.70); add(1, 0.50); add(2, 0.30); add(8, 0.35); add(7, 0.30); add(10, 0.25)
            if effWet > 0.55 { add(3, 0.30) }
            if effWet < 0.40 { add(9, 0.30); add(11, 0.25) }
        } else if temp < 22.0 {
            add(0, 0.70); add(1, 0.45); add(11, 0.35); add(12, 0.35); add(7, 0.30); add(9, 0.30); add(14, 0.20)
            if effWet > 0.58 { add(23, 0.35); add(10, 0.20) }
            if effWet < 0.35 { add(11, 0.25); add(9, 0.20) }
        } else {
            if effWet > 0.48 {
                if a >= 8 { add(6, 0.70) } else { add(4, 0.50) }
                add(4, 0.40); add(19, 0.30)
                add(18, 0.30)
                if a >= 12 { add(20, 0.25) }
                if a >= 14 { add(22, 0.30) }
                if a >= 10 { add(17, 0.30) }
            } else {
                add(5, 0.60); add(4, 0.50); add(13, 0.40); add(9, 0.30)
                if a >= 10 { add(17, 0.25) }
            }
        }
    }

    /// Farming is discovered with the first Agriculture technology beyond the Foraging every nation starts with.
    static func knowsFarming(_ n: Nation) -> Bool { n.agriTech >= 2 }

    /// The crops of one spot, most important first, from its lasting climate rather than today's weather.
    static func localCrops(biome: Biome, temp: Float, moisture: Float, rain: Float, river: Float, irrigation: Float, agri: Int) -> [CityCrop] {
        if [.ocean, .seaIce, .iceCap].contains(biome) || (biome == .desert && river <= 0.25) { return [] }
        var wet = max(moisture, min(1, 0.25 + rain * 1.15 + irrigation * 0.38))
        if river > 0.25 { wet = max(wet, min(1, 0.30 + 0.45 * river)) }
        var w = [Float](repeating: 0, count: cropNames.count)
        cropMix(biome, temp: temp, water: wet, agri: agri, thin: false) { w[$0] += $1 }
        let ranked = w.indices.filter { w[$0] > 0 }.sorted { w[$0] != w[$1] ? w[$0] > w[$1] : $0 < $1 }.prefix(6)
        return ranked.map { CityCrop(name: cropNames[$0], share: w[$0]) }
    }

    /// Markets open with the Market Squares technology.
    static func knowsMarkets(_ n: Nation) -> Bool { n.researched.indices.contains(TechTree.marketSquares) && n.researched[TechTree.marketSquares] }
    func cityHasMarket(id: UUID) -> Bool {
        guard let ci = cityIndex(id: id), nations.indices.contains(cities[ci].ownerIndex) else { return false }
        return Self.knowsMarkets(nations[cities[ci].ownerIndex])
    }

    /// The fields of a city: nothing until its nation has discovered farming, then what grows right there.
    func cityFarming(id: UUID) -> (known: Bool, crops: [CityCrop]) {
        guard let ci = cityIndex(id: id), let w = weather else { return (false, []) }
        let c = cities[ci], i = c.cellIndex
        guard c.ownerIndex >= 0, c.ownerIndex < nations.count, i >= 0, i < N else { return (false, []) }
        let n = nations[c.ownerIndex]; guard Self.knowsFarming(n) else { return (false, []) }
        return (true, Self.localCrops(biome: Biome(rawValue: w.biome[i]) ?? .grassland, temp: w.terrainTemp[i], moisture: w.moisture[i], rain: w.terrainRain[i],
                                      river: w.river[i], irrigation: Float(min(n.bonuses.irrigation, 1.8)), agri: n.agriTech))
    }

    /// Food is produced from the land where the people actually live:
    ///  - crops on farmland, which needs rain or a river — a desert can only be
    ///    farmed along a river, while frost lands can still grow hardy crops;
    ///  - animal husbandry (herding), the mainstay of deserts and steppe, modest
    ///    in forests and much limited in frost and at high altitude;
    ///  - fishing on coasts near the sea, plus a little along rivers.
    /// Temperature and moisture decide which crops thrive, altitude limits what
    /// the land yields, and the nation's farming knowledge scales the total.
    private func computeFoodSummaries(weather w: WeatherSimulation, onlyNation: Int?) {
        let count = nations.count
        if count == 0 { return }
        let nCrops = CivilizationSimulation.cropNames.count
        var yields = [Float](repeating: 0, count: count)
        var cropSum = [Float](repeating: 0, count: count)
        var herdingSum = [Float](repeating: 0, count: count)
        var fishingSum = [Float](repeating: 0, count: count)
        var weights = [Float](repeating: 0, count: count * nCrops)
        var farmMult = [Float](repeating: 1, count: count)
        var irr = [Float](repeating: 0, count: count)
        var agri = [Int](repeating: 0, count: count)
        var active = [Bool](repeating: false, count: count)
        var ownedCells = [Int](repeating: 0, count: count)
        for i in 0..<count {
            let n = nations[i]
            let on = n.isFounded && n.isAlive && (onlyNation == nil || onlyNation == i)
            active[i] = on
            // Farming research raises the land's yield: farm bonuses (up to a much
            // higher ceiling than before) plus a direct lift from every Agriculture
            // technology known, so research keeps paying off in later eras.
            farmMult[i] = Float(1.0 + min(max(n.bonuses.farm, 0.0), 12.0) * 0.55
                + 0.03 * Double(min(n.agriTech, 60)))
            irr[i] = Float(min(n.bonuses.irrigation, 1.8))
            agri[i] = n.agriTech
        }

        for idx in 0..<N {
            let owner = Int(owners[idx])
            if owner < 0 || owner >= count || !active[owner] { continue }
            ownedCells[owner] += 1
            let bio = Biome(rawValue: w.biome[idx]) ?? .ocean
            let temp = w.temp[idx]
            let rain = w.rain[idx] + w.stormRain[idx] * 1.1
            let moist = w.moisture[idx]
            let river = w.river[idx]
            let irrV = irr[owner]
            // Water available to plants: soil moisture, rain and irrigation; a
            // river waters its banks even without irrigation works.
            var effWet = max(moist, min(1.0, 0.25 + rain * 1.15 + irrV * 0.38))
            if river > 0.25 { effWet = max(effWet, min(1.0, 0.30 + 0.45 * river)) }
            let fm = farmMult[owner]

            // ---- Crops: temperature and water pick the harvest. ----
            let tempF: Float
            if temp < -5 { tempF = 0.03 }
            else if temp < 3 { tempF = 0.25 + (temp + 5) * 0.05 }
            else if temp < 12 { tempF = 0.62 + (temp - 3) * 0.03 }
            else if temp <= 28 { tempF = 1.0 }
            else if temp <= 38 { tempF = 1.0 - (temp - 28) * 0.025 }
            else { tempF = 0.72 }
            let waterF: Float
            if effWet < 0.25 { waterF = 0.12 + irrV * 0.50 }
            else if effWet < 0.45 { waterF = 0.55 + (effWet - 0.25) * 1.8 }
            else if effWet > 0.92 { waterF = 0.90 }
            else { waterF = 1.0 }
            let cropYield = cropBase[idx] * tempF * waterF * fm * (1.0 + irrV * 0.25)

            // ---- Animal husbandry: hardy livestock; frost and great heat limit it. ----
            let pTempF: Float
            if temp < -8 { pTempF = 0.10 }
            else if temp < 4 { pTempF = 0.10 + (temp + 8) / 12.0 * 0.62 }
            else if temp < 14 { pTempF = 0.72 + (temp - 4) / 10.0 * 0.28 }
            else if temp <= 28 { pTempF = 1.0 }
            else { pTempF = 1.0 - (temp - 28) * 0.02 }
            let pWaterF: Float
            if effWet < 0.22 { pWaterF = 0.42 }
            else if effWet < 0.45 { pWaterF = 0.42 + (effWet - 0.22) / 0.23 * 0.50 }
            else { pWaterF = 1.0 }
            let pastureYield = pastureBase[idx] * pTempF * pWaterF * fm

            // ---- Fishing: sea coasts (frozen seas give little) and rivers. ----
            let fTempF: Float
            if temp < -2 { fTempF = 0.15 }
            else if temp < 6 { fTempF = 0.15 + (temp + 2) / 8.0 * 0.70 }
            else { fTempF = 1.0 }
            let fishYield = fishBase[idx] * fTempF * (1.0 + (fm - 1.0) * 0.35)

            let cellYield = cropYield + pastureYield + fishYield
            yields[owner] += cellYield
            cropSum[owner] += cropYield
            herdingSum[owner] += pastureYield
            fishingSum[owner] += fishYield

            let a = agri[owner]
            let off = owner * nCrops
            if cropYield > 0.015 {
                let wgt = cropYield + 0.008
                func add(_ crop: Int, _ f: Float) { weights[off + crop] += wgt * f }
                Self.cropMix(bio, temp: temp, water: effWet, agri: a, thin: cropYield < 0.10, add)
            }
            if pastureYield > 0.008 { weights[off + 21] += pastureYield * 1.15 }
            if fishYield > 0.008 { weights[off + 24] += fishYield * 1.15 }
        }

        for i in 0..<count where active[i] {
            var n = nations[i]
            // A settled region, farmed with the era's tools, feeds roughly
            // `peoplePerRegion` people at full food security, so land, food and
            // population stay in step while territory follows the people.
            let farmBuilt = Double(max(0, n.farms ?? 0))
            // More people can work the land more intensively: labour scales with
            // how densely the owned land is settled (people per region relative
            // to the 42-person reference), so a growing population raises farming
            // output instead of hitting a fixed ceiling. More land adds more
            // regions (and farm plots) on top; farms and research multiply it.
            let land = Double(max(ownedCells[i], 1))
            let density = Double(max(n.population, 1.0)) / (land * Self.peoplePerRegion)
            let laborFactor = max(0.85, pow(max(density, 0.2), 0.62))
            let prod = Double(yields[i]) * (2.0 * Self.peoplePerRegion / 20.0)
                * laborFactor * (1.0 + Self.farmYieldPerFarm * farmBuilt)
            let need = max(n.population * 0.022, 0.15)
            n.foodProduction = prod
            n.foodSecurity = clampd(prod / need, 0.10, 1.40)
            // Fishing is an inexhaustible activity: the catch per day is a
            // renewable resource output that never depletes any deposit.
            n.fishingOutput = Double(fishingSum[i])
            let total = cropSum[i] + herdingSum[i] + fishingSum[i]
            if total > 0.0001 {
                n.foodMix = String(format: "Farming %.0f%% · Herding %.0f%% · Fishing %.0f%%",
                                   Double(cropSum[i] / total) * 100,
                                   Double(herdingSum[i] / total) * 100,
                                   Double(fishingSum[i] / total) * 100)
            } else {
                n.foodMix = nil
            }
            var ranked: [(String, Float)] = []
            let off = i * nCrops
            for c in 0..<nCrops {
                let v = weights[off + c]
                if v > 0.0001 { ranked.append((CivilizationSimulation.cropNames[c], v)) }
            }
            ranked.sort { $0.1 > $1.1 }
            n.crops = ranked.prefix(6).map { $0.0 }
            nations[i] = n
        }
    }

    private func recomputeDerived(weather w: WeatherSimulation) {
        // Placeholder for derived-state refreshes after founding; continuous
        // updates keep population, happiness and GDP current.
        _ = w
    }

    // MARK: War and diplomacy

    /// People under arms in a war: a share of the population set by its size
    /// and strength attribute, with a small standing levy for tiny peoples.
    static func mobilizedTroops(for n: Nation) -> Double {
        // Scale down for tiny peoples: a 25-person settlement fields only a couple
        // of defenders, not a 30-strong army whose battle deaths would wipe it out.
        max(2.0, n.population * (0.04 + 0.03 * n.attributes.strength))
    }

    /// The front-line cell where two warring nations meet: the middle of their
    /// shared border (falling back to the midpoint of their capitals).
    private func frontCellBetween(_ a: Int, _ b: Int) -> Int? {
        var border: [Int] = []
        border.reserveCapacity(32)
        for i in 0..<N {
            let o = Int(owners[i])
            if o != a && o != b { continue }
            let other = o == a ? b : a
            let r = i / W, c = i % W
            if owners[r * W + (c == 0 ? W - 1 : c - 1)] == Int16(other)
                || owners[r * W + (c == W - 1 ? 0 : c + 1)] == Int16(other)
                || (r > 0 && owners[(r - 1) * W + c] == Int16(other))
                || (r < H - 1 && owners[(r + 1) * W + c] == Int16(other)) {
                border.append(i)
            }
        }
        if !border.isEmpty {
            var sumLat = 0.0, sumLon = 0.0
            for i in border {
                let c = cellCenter(i)
                sumLat += c.lat; sumLon += c.lon
            }
            let mLat = sumLat / Double(border.count), mLon = sumLon / Double(border.count)
            let cx = cos(mLat * .pi / 180.0)
            var best = border[0]
            var bestD = Double.greatestFiniteMagnitude
            for i in border {
                let c = cellCenter(i)
                let dLat = c.lat - mLat
                var dLon = c.lon - mLon
                if dLon > 180 { dLon -= 360 } else if dLon < -180 { dLon += 360 }
                let d = dLat * dLat + dLon * dLon * cx * cx
                if d < bestD { bestD = d; best = i }
            }
            return best
        }
        // No land border: use the midpoint between the two capitals.
        func capitalPoint(_ idx: Int) -> SIMD3<Double>? {
            guard idx >= 0, idx < nations.count, let cid = nations[idx].capitalCityID, let c = city(id: cid) else { return nil }
            let lat = c.lat * .pi / 180.0, lon = c.lon * .pi / 180.0
            return SIMD3<Double>(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))
        }
        if let pa = capitalPoint(a), let pb = capitalPoint(b) {
            let m = pa + pb
            let len = simd_length(m)
            if len > 0.001 {
                let lat = asin(m.y / len) * 180.0 / .pi
                let lon = atan2(m.x, m.z) * 180.0 / .pi
                return indexFor(lat: lat, lon: lon)
            }
        }
        return nil
    }

    /// Latitude/longitude where the crossed-swords marker for a war is shown.
    func warFrontLocation(_ war: CivWar) -> (lat: Double, lon: Double)? {
        if let cell = war.frontCell, cell >= 0, cell < N {
            let c = cellCenter(cell)
            return (c.lat, c.lon)
        }
        if let cell = frontCellBetween(war.attacker, war.defender) {
            let c = cellCenter(cell)
            return (c.lat, c.lon)
        }
        return nil
    }

    /// Military-category technology of a nation: how many military advances it
    /// knows, its cumulative military bonus and the era of its latest one.
    static func militaryTechInfo(_ n: Nation) -> (count: Int, bonus: Double, era: Int) {
        var count = 0
        var era = 0
        for t in TechTree.technologies where t.index < n.researched.count && n.researched[t.index] && t.category == .military {
            count += 1
            era = max(era, t.era)
        }
        return (count, n.bonuses.military, era)
    }

    /// People still fighting on a given side of a war.
    static func warTroops(_ war: CivWar, nation idx: Int) -> Double {
        if idx == war.attacker { return war.troopsAttacker ?? 0 }
        if idx == war.defender { return war.troopsDefender ?? 0 }
        return 0
    }

    /// Advantage a side gets when fighting on the same kind of land its capital
    /// city area lies on (e.g. a forest capital fighting in forest).
    static let familiarTerrainBonus: Double = 0.22

    /// Who is winning a war: current military power adjusted for the regions and
    /// cities each side has taken, and for home-terrain familiarity on the current
    /// battlefield (pass each side's bonus, e.g. `familiarTerrainBonus` or 0).
    /// `leader` is nil when neither side leads by more than 6 %; `margin` is the
    /// leader's share of the combined score.
    static func warAssessment(for war: CivWar, nations: [Nation], wars: [CivWar],
                              attackerTerrainBonus: Double = 0, defenderTerrainBonus: Double = 0) -> (leader: Int?, margin: Double, attackerScore: Double, defenderScore: Double) {
        let atk = war.attacker, def = war.defender
        guard atk >= 0, atk < nations.count, def >= 0, def < nations.count else { return (nil, 0, 0, 0) }
        let pA = militaryPowerPreview(nations[atk], index: atk, wars: wars) * (1.0 + max(0, attackerTerrainBonus))
        let pD = militaryPowerPreview(nations[def], index: def, wars: wars) * (1.0 + max(0, defenderTerrainBonus))
        let gainA = Double(war.cellsTakenByAttacker) + 3.0 * Double(war.citiesTakenByAttacker)
        let gainD = Double(war.cellsTakenByDefender) + 3.0 * Double(war.citiesTakenByDefender)
        let sA = pA * (1.0 + 0.04 * gainA)
        let sD = pD * (1.0 + 0.04 * gainD)
        let total = sA + sD
        guard total > 0 else { return (nil, 0, sA, sD) }
        let margin = abs(sA - sD) / total
        if margin < 0.06 { return (nil, margin, sA, sD) }
        return (sA > sD ? atk : def, margin, sA, sD)
    }

    /// Biome of a nation's capital city area (nil if it has no capital).
    private func capitalBiome(forNation idx: Int, weather w: WeatherSimulation) -> Biome? {
        guard idx >= 0, idx < nations.count, let cid = nations[idx].capitalCityID, let c = city(id: cid) else { return nil }
        let cell = c.cellIndex
        guard cell >= 0, cell < N else { return nil }
        return Biome(rawValue: w.biome[cell])
    }

    /// Terrain familiarity for a war: the battlefield is the war's front cell (the
    /// place the fighting is happening) and each side's home ground is the land
    /// type of its capital city area. A side whose capital sits on the same kind
    /// of land as the battlefield gets the familiar-terrain battle bonus.
    func warTerrainInfo(for war: CivWar) -> WarTerrainInfo {
        guard let w = weather else { return WarTerrainInfo() }
        var info = WarTerrainInfo()
        var battleCell = war.frontCell
        if battleCell == nil || battleCell! < 0 || battleCell! >= N {
            battleCell = frontCellBetween(war.attacker, war.defender)
        }
        if let cell = battleCell, cell >= 0, cell < N {
            info.battleCell = cell
            let bio = Biome(rawValue: w.biome[cell])
            info.battleBiome = bio
            info.battleTerrain = bio?.combatTerrainName ?? "Unknown"
        }
        if let ab = capitalBiome(forNation: war.attacker, weather: w) {
            info.attackerCapitalBiome = ab
            info.attackerHomeTerrain = ab.combatTerrainName
        }
        if let db = capitalBiome(forNation: war.defender, weather: w) {
            info.defenderCapitalBiome = db
            info.defenderHomeTerrain = db.combatTerrainName
        }
        if let bb = info.battleBiome {
            info.attackerFamiliar = info.attackerCapitalBiome?.combatTerrainGroup == bb.combatTerrainGroup
            info.defenderFamiliar = info.defenderCapitalBiome?.combatTerrainGroup == bb.combatTerrainGroup
            info.attackerBonus = info.attackerFamiliar ? Self.familiarTerrainBonus : 0
            info.defenderBonus = info.defenderFamiliar ? Self.familiarTerrainBonus : 0
        }
        return info
    }

    /// War assessment including home-terrain familiarity on the current battlefield.
    func warAssessment(for war: CivWar) -> (leader: Int?, margin: Double, attackerScore: Double, defenderScore: Double) {
        let t = warTerrainInfo(for: war), s = warSeaAirInfo(for: war)
        return Self.warAssessment(for: war, nations: nations, wars: wars,
                                  attackerTerrainBonus: t.attackerBonus + s.attackerBonus,
                                  defenderTerrainBonus: t.defenderBonus + s.defenderBonus)
    }

    /// Who rules the sea and the sky over a war's front.
    func warSeaAirInfo(for war: CivWar) -> WarSeaAirInfo {
        guard war.attacker >= 0, war.attacker < nations.count, war.defender >= 0, war.defender < nations.count else { return WarSeaAirInfo() }
        let coastal = weather.flatMap { w in (war.frontCell ?? frontCellBetween(war.attacker, war.defender)).map { nearCoast($0, w: w) } } ?? false
        return Self.seaAirInfo(attacker: nations[war.attacker], defender: nations[war.defender], coastal: coastal)
    }

    /// Ships can reach a front that lies on the coast or one region inland of it.
    func nearCoast(_ cell: Int, w: WeatherSimulation) -> Bool {
        let r = cell / W, c = cell % W
        for dr in -2...2 { for dc in -2...2 where r + dr >= 0 && r + dr < H { if w.ocean[(r + dr) * W + ((c + dc) % W + W) % W] > 0.5 { return true } } }
        return false
    }

    /// Trade partners of a nation with the strength (0…1) of each link.
    func tradePartners(ofNationIndex idx: Int) -> [(nationIndex: Int, strength: Double)] {
        var out: [(Int, Double)] = []
        for link in tradeLinks {
            if link.a == idx, link.b >= 0, link.b < nations.count { out.append((link.b, link.strength)) }
            else if link.b == idx, link.a >= 0, link.a < nations.count { out.append((link.a, link.strength)) }
        }
        return out.sorted { $0.1 > $1.1 }
    }

    /// Battle deaths come out of the nation's population: the fallen are removed
    /// from its cities in proportion to where people live (no city is emptied below
    /// a handful of survivors in one step). The dead are gone for good — they are
    /// not replaced by the recruits who refill the ranks.
    private func applyWarCasualties(nation idx: Int, deaths: Double) {
        guard idx >= 0, idx < nations.count, deaths > 0 else { return }
        var totalPop = 0.0
        for c in cities where c.ownerIndex == idx { totalPop += c.population }
        guard totalPop > 1 else { return }
        let share = min(deaths, totalPop * 0.35) / totalPop
        var removed = 0.0
        for ci in cities.indices where cities[ci].ownerIndex == idx {
            let before = cities[ci].population
            let after = max(25.0, before * (1.0 - share))
            cities[ci].population = after
            removed += before - after
        }
        nations[idx].population = max(0.0, nations[idx].population - removed)
        revision += 1
    }

    // MARK: Shipping and sea routes

    static let shippingLevelNames: [String] = [
        "No shipping", "River Barges", "Maritime Trade", "Compass Routing",
        "Dry Docks", "Sextants", "Steam Engines"
    ]
    static let shippingRouteKinds: [String] = [
        "no sea routes", "coastal sea routes", "regional sea routes", "open-sea routes",
        "oceanic sea routes", "long ocean routes", "global sea routes"
    ]
    /// Maximum great-circle length (degrees of arc) of a sea route at each level.
    static let seaRouteRangeDegrees: [Double] = [0, 24, 48, 80, 115, 150, 180]

    static func shippingLevelName(_ level: Int) -> String {
        shippingLevelNames[min(max(level, 0), shippingLevelNames.count - 1)]
    }

    static func seaRouteRange(forLevel level: Int) -> Double {
        seaRouteRangeDegrees[min(max(level, 0), seaRouteRangeDegrees.count - 1)]
    }

    /// Maximum great-circle distance (degrees of arc) from one of a nation's
    /// coastal cities or port within which it can found a new seafaring colony.
    /// Water transport reaches nearby coasts first (River Barges 12°, Maritime
    /// Trade 24°); open-sea seafaring (Compass Routing and later) reaches other
    /// continents up to 48°, 80°, 115° and finally the whole globe at 180°.
    static let cityColonyRangeDegrees: [Double] = [0, 12, 24, 48, 80, 115, 180]

    static func cityColonyRange(forLevel level: Int) -> Double {
        cityColonyRangeDegrees[min(max(level, 0), cityColonyRangeDegrees.count - 1)]
    }

    /// Highest shipping level reached from a nation's researched technologies.
    static func shippingLevel(forResearched researched: [Bool]) -> Int {
        var level = 0
        for t in TechTree.technologies where t.index < researched.count && researched[t.index] {
            for m in TechTree.shippingMilestones where t.name.hasSuffix(m.name) && m.level > level {
                level = m.level
            }
        }
        return level
    }

    /// Great-circle distance in degrees between two points.
    static func distanceDegrees(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let p1 = lat1 * .pi / 180.0, p2 = lat2 * .pi / 180.0
        let dl = (lon2 - lon1) * .pi / 180.0
        let c = sin(p1) * sin(p2) + cos(p1) * cos(p2) * cos(dl)
        return acos(clampd(c, -1.0, 1.0)) * 180.0 / .pi
    }

    /// Connected landmasses: every non-ocean cell gets the id of the landmass it
    /// belongs to (4-neighbour connectivity, wrapping in longitude). Computed once
    /// per world; ocean separates landmasses.
    private func landComponents(weather w: WeatherSimulation) -> [Int] {
        if landComponentCache.count == N { return landComponentCache }
        var comp = [Int](repeating: -1, count: N)
        var queue: [Int] = []
        queue.reserveCapacity(1024)
        var next = 0
        for start in 0..<N {
            if w.ocean[start] > 0.5 || comp[start] >= 0 { continue }
            let id = next
            next += 1
            comp[start] = id
            queue.removeAll(keepingCapacity: true)
            queue.append(start)
            var head = 0
            while head < queue.count {
                let cur = queue[head]
                head += 1
                let r = cur / W, c = cur % W
                let rr1 = r - 1, rr2 = r + 1
                if rr1 >= 0 {
                    let ni = rr1 * W + c
                    if w.ocean[ni] <= 0.5 && comp[ni] < 0 { comp[ni] = id; queue.append(ni) }
                }
                if rr2 < H {
                    let ni = rr2 * W + c
                    if w.ocean[ni] <= 0.5 && comp[ni] < 0 { comp[ni] = id; queue.append(ni) }
                }
                let ccW = c == 0 ? W - 1 : c - 1
                let niW = r * W + ccW
                if w.ocean[niW] <= 0.5 && comp[niW] < 0 { comp[niW] = id; queue.append(niW) }
                let ccE = c == W - 1 ? 0 : c + 1
                let niE = r * W + ccE
                if w.ocean[niE] <= 0.5 && comp[niE] < 0 { comp[niE] = id; queue.append(niE) }
            }
        }
        landComponentCache = comp
        return comp
    }

    private func isCoastalCell(_ cell: Int, w: WeatherSimulation) -> Bool {
        let r = cell / W, c = cell % W
        for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)] {
            let rr = r + dr
            if rr < 0 || rr >= H { continue }
            let cc = ((c + dc) % W + W) % W
            if w.ocean[rr * W + cc] > 0.5 { return true }
        }
        return false
    }

    /// Each living nation's port: the owned coastal cell nearest its capital
    /// (nil if landlocked). Cached until borders or cities change.
    private func computePortCellsIfNeeded(alive: [Bool], weather w: WeatherSimulation) -> [Int] {
        let count = nations.count
        if !portCacheDirty && portCellCache.count == count { return portCellCache }
        var ports = [Int](repeating: -1, count: count)
        var anchorLat = [Double](repeating: 0, count: count)
        var anchorLon = [Double](repeating: 0, count: count)
        var hasAnchor = [Bool](repeating: false, count: count)
        var bestDist = [Double](repeating: Double.greatestFiniteMagnitude, count: count)
        for i in 0..<count where alive[i] {
            if let cid = nations[i].capitalCityID, let c = city(id: cid) {
                anchorLat[i] = c.lat; anchorLon[i] = c.lon; hasAnchor[i] = true
            }
        }
        for cell in 0..<N {
            let o = Int(owners[cell])
            guard o >= 0, o < count, alive[o] else { continue }
            if w.ocean[cell] > 0.5 { continue }
            guard isCoastalCell(cell, w: w) else { continue }
            if !hasAnchor[o] {
                let c = cellCenter(cell)
                anchorLat[o] = c.lat; anchorLon[o] = c.lon; hasAnchor[o] = true
            }
            let c = cellCenter(cell)
            let d = Self.distanceDegrees(lat1: anchorLat[o], lon1: anchorLon[o], lat2: c.lat, lon2: c.lon)
            if d < bestDist[o] { bestDist[o] = d; ports[o] = cell }
        }
        portCellCache = ports
        portCacheDirty = false
        return ports
    }

    private func shippingLevel(ofNation idx: Int) -> Int {
        nations[idx].shippingLevel ?? Self.shippingLevel(forResearched: nations[idx].researched)
    }

    private func seaRouteDistance(_ a: Int, _ b: Int, ports: [Int]) -> Double? {
        guard a >= 0, a < ports.count, b >= 0, b < ports.count, ports[a] >= 0, ports[b] >= 0 else { return nil }
        let ca = cellCenter(ports[a]), cb = cellCenter(ports[b])
        return Self.distanceDegrees(lat1: ca.lat, lon1: ca.lon, lat2: cb.lat, lon2: cb.lon)
    }

    /// Whether a sea route between two nations is currently possible: both have
    /// shipping, both have a coastal port and the route fits the lower of their
    /// two sea-route ranges.
    private func seaRouteAllowed(_ a: Int, _ b: Int, alive: [Bool], ports: [Int]) -> Bool {
        guard a >= 0, a < nations.count, b >= 0, b < nations.count, a != b, alive[a], alive[b] else { return false }
        let level = min(shippingLevel(ofNation: a), shippingLevel(ofNation: b))
        guard level >= 1 else { return false }
        guard let dist = seaRouteDistance(a, b, ports: ports) else { return false }
        return dist <= Self.seaRouteRange(forLevel: level)
    }

    /// Nation that currently controls (works) a deposit, if any.
    func depositOwnerIndex(id: UUID) -> Int? {
        guard let di = resourceDeposits.firstIndex(where: { $0.id == id }) else { return nil }
        var alive = [Bool](repeating: false, count: nations.count)
        for i in 0..<nations.count { alive[i] = nations[i].isFounded && nations[i].isAlive }
        let owners = resolveDepositOwners(alive: alive)
        guard di < owners.count, owners[di] >= 0, owners[di] < nations.count else { return nil }
        return owners[di]
    }

    /// Changes a deposit's resource level (concentration 1 %…100 %). The deposit
    /// is re-registered at the new level: 8,000,000 × level units, full.
    @discardableResult
    func setDepositLevel(id: UUID, concentration: Double) -> Bool {
        guard let i = resourceDeposits.firstIndex(where: { $0.id == id }) else { return false }
        let c = clampd(concentration, 0.01, 1.0)
        var d = resourceDeposits[i]
        d.concentration = c
        d.remaining = ResourceDeposit.baseUnits * c
        resourceDeposits[i] = d
        depositOwnersDirty = true
        depositPointsDirty = true
        refreshResourceBonuses()
        revision += 1
        return true
    }

    /// Shipping capability and port of a nation, for the nation sheet.
    func shippingInfo(forNationIndex idx: Int) -> NationShippingInfo {
        guard idx >= 0, idx < nations.count else { return NationShippingInfo() }
        let n = nations[idx]
        let level = n.shippingLevel ?? Self.shippingLevel(forResearched: n.researched)
        var info = NationShippingInfo()
        info.level = level
        info.levelName = Self.shippingLevelName(level)
        info.routeKind = Self.shippingRouteKinds[min(max(level, 0), Self.shippingRouteKinds.count - 1)]
        info.maxRouteDegrees = Self.seaRouteRange(forLevel: level)
        info.seaRoutes = tradeLinks.filter { $0.sea == true && ($0.a == idx || $0.b == idx) }.count
        if let w = weather, n.isAlive, n.isFounded {
            var alive = [Bool](repeating: false, count: nations.count)
            for i in 0..<nations.count { alive[i] = nations[i].isFounded && nations[i].isAlive }
            let ports = computePortCellsIfNeeded(alive: alive, weather: w)
            if idx < ports.count, ports[idx] >= 0 {
                info.hasPort = true
                let c = cellCenter(ports[idx])
                info.portLat = c.lat
                info.portLon = c.lon
            }
        }
        return info
    }

    /// Diplomacy, trade and warfare.
    ///
    /// Neighbours prefer to trade rather than fight: a peaceful land border grows
    /// a trade link that enriches and comforts both peoples (higher GDP and
    /// happiness) and makes war between them very unlikely. Wars still happen —
    /// mostly early, on a fresh border before trade has taken root, or between
    /// aggressive, confident rulers — but they are rare. Each active war has a
    /// front, standing armies (people still fighting) and military losses.
    private func updateWars(dtDays: Double, weather w: WeatherSimulation) {
        let count = nations.count
        if count < 2 { return }
        let day = civDay()

        var alive = [Bool](repeating: false, count: count)
        for i in 0..<count { alive[i] = nations[i].isFounded && nations[i].isAlive }

        // Current military power.
        var powers = [Double](repeating: 0, count: count)
        for i in 0..<count where alive[i] {
            powers[i] = militaryPower(nations[i], index: i)
        }

        // Find land borders between nations.
        var borders: [Int: Int] = [:]
        for i in 0..<N {
            let a = Int(owners[i])
            if a < 0 || a >= count { continue }
            let r = i / W, c = i % W
            // East neighbour.
            let e = r * W + (c == W - 1 ? 0 : c + 1)
            let bE = Int(owners[e])
            if bE >= 0 && bE < count && bE != a {
                let lo = min(a, bE), hi = max(a, bE)
                borders[lo * 1000 + hi, default: 0] += 1
            }
            // South neighbour.
            if r < H - 1 {
                let s = (r + 1) * W + c
                let bS = Int(owners[s])
                if bS >= 0 && bS < count && bS != a {
                    let lo = min(a, bS), hi = max(a, bS)
                    borders[lo * 1000 + hi, default: 0] += 1
                }
            }
        }

        // Each living nation's port (nearest owned coastal cell to its capital).
        let ports = computePortCellsIfNeeded(alive: alive, weather: w)
        // Landmass of each living nation (from its capital city area): two nations
        // on the same landmass can trade overland even without a shared border;
        // water between them requires shipping (a sea route).
        let components = landComponents(weather: w)
        var homeland = [Int](repeating: -1, count: count)
        for i in 0..<count where alive[i] {
            if let cid = nations[i].capitalCityID, let c = city(id: cid), c.cellIndex >= 0, c.cellIndex < N {
                homeland[i] = components[c.cellIndex]
            }
        }

        // Prune trade links that no longer make sense: a nation has fallen, the
        // two are at war, a border/overland land link when they no longer share a
        // landmass and no border, or a sea route when the nations are no longer
        // within shipping range.
        tradeLinks.removeAll { link in
            let lo = min(link.a, link.b), hi = max(link.a, link.b)
            guard lo >= 0, hi < count, alive[lo], alive[hi] else { return true }
            if hasWar(lo, hi) { return true }
            if borders[lo * 1000 + hi, default: 0] > 0 { return false }
            let sameLand = homeland[lo] >= 0 && homeland[lo] == homeland[hi]
            if sameLand { return false }   // overland link (or sea link that can revert to land)
            guard link.sea == true else { return true }
            return !seaRouteAllowed(lo, hi, alive: alive, ports: ports)
        }
        for i in tradeLinks.indices {
            let lo = min(tradeLinks[i].a, tradeLinks[i].b), hi = max(tradeLinks[i].a, tradeLinks[i].b)
            tradeLinks[i].a = lo
            tradeLinks[i].b = hi
            let hasBorder = borders[lo * 1000 + hi, default: 0] > 0
            let sameLand = homeland[lo] >= 0 && homeland[lo] == homeland[hi]
            if hasBorder {
                tradeLinks[i].sea = false
                tradeLinks[i].overland = false
            } else if sameLand {
                tradeLinks[i].sea = false
                tradeLinks[i].overland = true
            } else {
                tradeLinks[i].sea = true
                tradeLinks[i].overland = false
            }
        }

        // Trade between peaceful neighbours grows over the years: the more
        // cooperative the peoples and the longer the shared border, the faster.
        for (key, borderCells) in borders {
            let a = key / 1000, b = key % 1000
            guard a < count, b < count, nations[a].isAlive, nations[b].isAlive else { continue }
            if hasWar(a, b) { continue }
            let lo = min(a, b), hi = max(a, b)
            let coop = (nations[a].attributes.cooperation + nations[b].attributes.cooperation) * 0.5
            let ratePerYear = (0.35 + 0.9 * coop) * min(1.6, 0.7 + Double(borderCells) * 0.02)
            if let ti = tradeLinks.firstIndex(where: { $0.a == lo && $0.b == hi }) {
                tradeLinks[ti].strength = min(1.0, tradeLinks[ti].strength + ratePerYear * dtDays / 365.2425)
            } else {
                tradeLinks.append(CivTradeLink(a: lo, b: hi, strength: 0.02, sinceDay: day))
            }
        }

        // Overland trade between nations on the same landmass: no shared border is
        // needed — people travel overland to trade, most of the time. The link
        // grows each year (faster for cooperative peoples and closer neighbours).
        for a in 0..<count where alive[a] {
            guard homeland[a] >= 0 else { continue }
            for b in (a + 1)..<count where alive[b] {
                guard homeland[b] == homeland[a] else { continue }
                let lo = min(a, b), hi = max(a, b)
                if borders[lo * 1000 + hi, default: 0] > 0 { continue }   // border link handles it
                if hasWar(a, b) { continue }
                let coop = (nations[a].attributes.cooperation + nations[b].attributes.cooperation) * 0.5
                var dist = 45.0
                if let ca = nations[a].capitalCityID.flatMap({ city(id: $0) }),
                   let cb = nations[b].capitalCityID.flatMap({ city(id: $0) }) {
                    dist = Self.distanceDegrees(lat1: ca.lat, lon1: ca.lon, lat2: cb.lat, lon2: cb.lon)
                }
                let distanceFactor = 1.0 / (1.0 + dist / 90.0)
                let ratePerYear = (0.32 + 0.85 * coop) * distanceFactor
                if let ti = tradeLinks.firstIndex(where: { $0.a == lo && $0.b == hi }) {
                    tradeLinks[ti].sea = false
                    tradeLinks[ti].overland = true
                    tradeLinks[ti].strength = min(1.0, tradeLinks[ti].strength + ratePerYear * dtDays / 365.2425)
                } else {
                    tradeLinks.append(CivTradeLink(a: lo, b: hi, strength: 0.08, sinceDay: day, sea: false, overland: true))
                    revision += 1
                }
            }
        }

        // Sea routes: a coastal nation with shipping trades across the water with
        // other coastal nations that have shipping, as far as the lower of their
        // two shipping levels can reach (coastal → regional → open-sea → oceanic →
        // long ocean → global). Routes grow stronger over the years, faster for
        // cooperative peoples, higher shipping levels and shorter crossings.
        // Nations on the same landmass trade overland above, so sea routes are for
        // nations separated by water.
        for a in 0..<count where alive[a] {
            let levelA = shippingLevel(ofNation: a)
            guard levelA >= 1, a < ports.count, ports[a] >= 0 else { continue }
            for b in (a + 1)..<count where alive[b] {
                let levelB = shippingLevel(ofNation: b)
                guard levelB >= 1, b < ports.count, ports[b] >= 0 else { continue }
                if homeland[a] >= 0 && homeland[a] == homeland[b] { continue }   // same landmass: land trade
                let lo = min(a, b), hi = max(a, b)
                if borders[lo * 1000 + hi, default: 0] > 0 { continue }   // land link handles it
                if hasWar(lo, hi) { continue }
                let level = min(levelA, levelB)
                let range = Self.seaRouteRange(forLevel: level)
                guard let dist = seaRouteDistance(a, b, ports: ports), dist <= range else { continue }
                let coop = (nations[a].attributes.cooperation + nations[b].attributes.cooperation) * 0.5
                let ratio = clampd(dist / max(range, 1), 0, 1)
                let distanceFactor = 1.25 - 0.75 * ratio
                let ratePerYear = (0.30 + 0.85 * coop) * min(1.6, 0.75 + 0.10 * Double(level)) * distanceFactor
                if let ti = tradeLinks.firstIndex(where: { $0.a == lo && $0.b == hi }) {
                    tradeLinks[ti].sea = true
                    tradeLinks[ti].strength = min(1.0, tradeLinks[ti].strength + ratePerYear * dtDays / 365.2425)
                } else {
                    tradeLinks.append(CivTradeLink(a: lo, b: hi, strength: 0.02, sinceDay: day, sea: true))
                    revision += 1
                }
            }
        }
        // Combined trade strength per nation (feeds GDP and happiness).
        var tradeSum = [Double](repeating: 0, count: count)
        for link in tradeLinks {
            if link.a >= 0, link.a < count { tradeSum[link.a] += link.strength }
            if link.b >= 0, link.b < count { tradeSum[link.b] += link.strength }
        }
        for i in 0..<count where nations[i].isFounded {
            nations[i].tradeStrength = tradeSum[i]
        }

        keepTrade()

        // Declare new wars: war is the last resort, but it does happen — from
        // failed or weak trade, disputes over shared borders or land, competition
        // over resource deposits near frontiers, aggression and confidence.
        // Automatic background wars also break out in AI-controlled nations.
        var disputedResources: [Int: Int] = [:]
        for p in depositPoints() {
            if p.index >= 0, p.index < resourceDeposits.count, resourceDeposits[p.index].isDepleted { continue }
            let o = Int(owners[p.cell])
            guard o >= 0, o < count, alive[o] else { continue }
            for dr in -1...1 {
                let rr = p.r + dr
                if rr < 0 || rr >= H { continue }
                for dc in -1...1 {
                    let cc = ((p.c + dc) % W + W) % W
                    let no = Int(owners[rr * W + cc])
                    if no >= 0, no < count, no != o, alive[no] {
                        let k = min(o, no) * 1000 + max(o, no)
                        disputedResources[k, default: 0] += 1
                    }
                }
            }
        }
        for a in 0..<count where alive[a] {
            for b in (a + 1)..<count where alive[b] {
                let lo = a, hi = b
                let key = lo * 1000 + hi
                let borderCells = borders[key, default: 0]
                let sameLand = homeland[lo] >= 0 && homeland[lo] == homeland[hi]
                var capDist = 180.0
                if let ca = nations[lo].capitalCityID.flatMap({ city(id: $0) }),
                   let cb = nations[hi].capitalCityID.flatMap({ city(id: $0) }) {
                    capDist = Self.distanceDegrees(lat1: ca.lat, lon1: ca.lon, lat2: cb.lat, lon2: cb.lon)
                }
                let linkStrength = tradeLinks.first { $0.a == lo && $0.b == hi }?.strength ?? 0
                let hasContact = borderCells > 0
                    || (sameLand && (linkStrength > 0 || capDist <= 25.0))
                    || (linkStrength > 0 && capDist <= 60.0)
                guard hasContact else { continue }
                if hasWar(a, b) { continue }
                // AI-led nations decide war and peace themselves in their AI
                // decision; automatic background wars only run for non-AI nations.
                if aiControlled.contains(nations[a].id) || aiControlled.contains(nations[b].id) { continue }
                if forbidden(attacker: a, defender: b), forbidden(attacker: b, defender: a) { continue }
                let warsA = wars.filter { $0.attacker == a || $0.defender == a }.count
                let warsB = wars.filter { $0.attacker == b || $0.defender == b }.count
                if warsA >= 1 || warsB >= 1 { continue }
                // Long peace after a previous war: trade needs time to heal.
                if let la = nations[a].lastWarDay, day - la < 730.5 { continue }
                if let lb = nations[b].lastWarDay, day - lb < 730.5 { continue }
                let aggr = (nations[a].attributes.aggression + nations[b].attributes.aggression) * 0.5
                let totalP = powers[a] + powers[b] + 1
                let confidence = abs(powers[a] - powers[b]) / totalP
                let contactFactor: Double
                if borderCells > 0 {
                    contactFactor = min(1.8, 1.0 + Double(borderCells) * 0.02)
                } else if sameLand {
                    contactFactor = max(0.20, 1.0 - capDist / 60.0)
                } else {
                    contactFactor = 0.25
                }
                let resourceDispute = 1.0 + min(0.8, 0.12 * Double(disputedResources[key, default: 0]))
                // Trade is the default: strong trade makes war unlikely but not
                // impossible; weak or failed trade raises the chance of conflict.
                let tradeFactor = (1.0 - 0.70 * linkStrength) * (linkStrength < 0.25 ? 1.25 : 1.0)
                // Wars are the last resort: rarer overall, and much rarer against
                // tiny peoples that have little to gain from attacking.
                let sizeFactor = min(1.0, 0.20 + min(nations[a].population, nations[b].population) / 1200.0)
                // Aggression now drives war much more strongly: peaceful rulers
                // rarely fight, while aggressive ones are far more likely to.
                let aggrFactor = 0.08 + 4.2 * aggr * aggr
                let ratePerDay = 0.00050 * aggrFactor * (0.60 + confidence * 1.3)
                    * contactFactor * resourceDispute * tradeFactor * sizeFactor
                let prob = 1.0 - exp(-ratePerDay * dtDays)
                if rng.nextDouble() < prob {
                    // The more aggressive / stronger side attacks.
                    let scoreA = powers[a] * (0.55 + nations[a].attributes.aggression) * nations[a].government.militaryMult
                    let scoreB = powers[b] * (0.55 + nations[b].attributes.aggression) * nations[b].government.militaryMult
                    let attacker = scoreA >= scoreB ? a : b
                    let defender = attacker == a ? b : a
                    if forbidden(attacker: attacker, defender: defender) { continue }
                    var reasons: [String] = []
                    let resCount = disputedResources[key, default: 0]
                    if resCount > 0 {
                        reasons.append(resCount == 1 ? "a dispute over a resource deposit on the frontier" : "a dispute over resource deposits along the frontier")
                    }
                    if borderCells >= 2 {
                        reasons.append("a crowded shared border and competing claims to the land")
                    } else if sameLand && borderCells == 0 {
                        reasons.append("a struggle for influence over the same landmass")
                    }
                    if linkStrength < 0.25 {
                        reasons.append(linkStrength > 0.01 ? String(format: "failing trade (only %.0f%% of a trade link)", linkStrength * 100) : "the absence of trade between the two peoples")
                    }
                    if reasons.isEmpty {
                        reasons.append("ambition and old rivalries")
                    }
                    let basis = reasons.prefix(2).joined(separator: " and ")
                    let capital = basis.prefix(1).uppercased() + basis.dropFirst()
                    let mood = confidence > 0.22
                        ? "Confident of victory, \(nations[attacker].name) attacked \(nations[defender].name)."
                        : "\(nations[attacker].name) attacked \(nations[defender].name) to settle the dispute by force."
                    beginWar(attacker: attacker, defender: defender, day: day, cause: capital + ". " + mood)
                }
            }
        }

        if wars.isEmpty { return }

        // Fight active wars. Iterate over a snapshot of IDs since nations can collapse.
        let warIDs = wars.map { $0.id }
        for warID in warIDs {
            guard let wi = wars.firstIndex(where: { $0.id == warID }) else { continue }
            let atk = wars[wi].attacker
            let def = wars[wi].defender
            guard atk < count, def < count, nations[atk].isAlive, nations[def].isAlive else {
                let war = wars[wi]
                let winner: Int? = nations[atk].isAlive ? atk : (nations[def].isAlive ? def : nil)
                let collapsed = !nations[atk].isAlive ? atk : (!nations[def].isAlive ? def : nil)
                recordWarEnd(war, winner: winner, endDay: day, reason: "One side fell in the war", collapsedIndex: collapsed)
                wars.remove(at: wi)
                continue
            }
            powers[atk] = militaryPower(nations[atk], index: atk)
            powers[def] = militaryPower(nations[def], index: def)
            // The battle is fought at the current front line. Each side's capital
            // area is its home ground: a side whose capital sits on the same kind
            // of land as the battlefield (e.g. forest capital, forest battle) is
            // used to that terrain and fights there with an advantage; on other
            // ground (e.g. open plains) it gets none.
            wars[wi].frontCell = frontCellBetween(atk, def)
            let terrain = warTerrainInfo(for: wars[wi])
            // Command of the sea and the sky weighs in as well.
            let coastal = wars[wi].frontCell.map { nearCoast($0, w: w) } ?? false
            let seaAir = Self.seaAirInfo(attacker: nations[atk], defender: nations[def], coastal: coastal)
            fightAtSeaAndInTheAir(warIndex: wi, coastal: coastal, dtDays: dtDays)
            let effA = powers[atk] * (1.0 + terrain.attackerBonus + seaAir.attackerBonus)
            let effD = powers[def] * (1.0 + terrain.defenderBonus + seaAir.defenderBonus)
            let total = effA + effD + 1
            let adv = (effA - effD) / total

            // People still fighting on each side: losses mount (faster for the
            // side that is losing ground) and new recruits trickle in.
            let targetA = Self.mobilizedTroops(for: nations[atk])
            let targetD = Self.mobilizedTroops(for: nations[def])
            var tA = wars[wi].troopsAttacker ?? targetA
            var tD = wars[wi].troopsDefender ?? targetD
            let intensity = 0.0010 + 0.0026 * abs(adv)
            let lossA = adv >= 0 ? 0.55 : 1.35
            let lossD = adv >= 0 ? 1.35 : 0.55
            let deadA = tA * intensity * lossA * dtDays
            let deadD = tD * intensity * lossD * dtDays
            tA = max(targetA * 0.10, tA - deadA)
            tD = max(targetD * 0.10, tD - deadD)
            // The fallen are subtracted from the population of the realm they died for.
            if deadA > 0 {
                applyWarCasualties(nation: atk, deaths: deadA)
                Self.removeFallen(deadA, from: &nations[atk], troops: tA + deadA)
                wars[wi].deathsAttacker = (wars[wi].deathsAttacker ?? 0) + deadA
            }
            if deadD > 0 {
                applyWarCasualties(nation: def, deaths: deadD)
                Self.removeFallen(deadD, from: &nations[def], troops: tD + deadD)
                wars[wi].deathsDefender = (wars[wi].deathsDefender ?? 0) + deadD
            }
            let recruit = min(1.0, dtDays / 240.0)
            tA += (targetA - tA) * recruit
            tD += (targetD - tD) * recruit
            wars[wi].troopsAttacker = tA
            wars[wi].troopsDefender = tD

            // Front-line pace: an army in the field moves slowly. A region changes
            // hands roughly every few weeks of campaigning (faster for a clearly
            // stronger attacker or with better military organisation).
            if adv >= 0 {
                let rate = 0.018 + 0.040 * adv + 0.005 * min(nations[atk].bonuses.military, 6.0)
                wars[wi].pressureAttacker += rate * dtDays
                var guardCount = 0
                while guardCount < 4,
                      let cur = wars.firstIndex(where: { $0.id == warID }),
                      wars[cur].pressureAttacker >= 1.0 {
                    wars[cur].pressureAttacker -= 1.0
                    guardCount += 1
                    let step = captureBorderCell(from: def, to: atk, warIndex: cur, weather: w)
                    if step == .none { break }
                    // A collapsing defender removes the war from the list.
                    if step == .cell, let again = wars.firstIndex(where: { $0.id == warID }) {
                        wars[again].cellsTakenByAttacker += 1
                    }
                    if !nations[def].isAlive { break }
                }
            } else {
                let rate = 0.018 + 0.040 * (-adv) + 0.005 * min(nations[def].bonuses.military, 6.0)
                wars[wi].pressureDefender += rate * dtDays
                var guardCount = 0
                while guardCount < 4,
                      let cur = wars.firstIndex(where: { $0.id == warID }),
                      wars[cur].pressureDefender >= 1.0 {
                    wars[cur].pressureDefender -= 1.0
                    guardCount += 1
                    let step = captureBorderCell(from: atk, to: def, warIndex: cur, weather: w)
                    if step == .none { break }
                    if step == .cell, let again = wars.firstIndex(where: { $0.id == warID }) {
                        wars[again].cellsTakenByDefender += 1
                    }
                    if !nations[atk].isAlive { break }
                }
            }
        }

        // Peace treaties: wars wind down after at least a month. Most end within
        // a season or two; a stubborn war can drag on for many months.
        let remainingIDs = wars.map { $0.id }
        for warID in remainingIDs {
            guard let wi = wars.firstIndex(where: { $0.id == warID }) else { continue }
            let war = wars[wi]
            let atk = war.attacker, def = war.defender
            if !nations[atk].isAlive || !nations[def].isAlive {
                wars.remove(at: wi)
                continue
            }
            let age = day - war.startDay
            // A war that God ordered goes on until God ends it or one side falls, unless the armies cannot reach each other.
            if commanded(war), borders[min(atk, def) * 1000 + max(atk, def), default: 0] > 0 || age < 400 { continue }
            if age > 30 {
                let peaceRate = age > 300 ? 0.30 : (age > 180 ? 0.05 : 0.009)
                if rng.nextDouble() < 1.0 - exp(-peaceRate * dtDays) {
                    let war = wars[wi]
                    nations[atk].lastWarDay = day
                    nations[def].lastWarDay = day
                    recordWarEnd(war, winner: nil, endDay: day, reason: "Peace treaty after \(Int(max(1, age))) days of fighting")
                    wars.remove(at: wi)
                    revision += 1
                }
            }
        }
    }

    // MARK: Navy and Air Force

    /// Founds the branches when the technology arrives and keeps their hulls and
    /// airframes, which the military budget buys one by one. New designs replace the old fleet class by class, so a leap in technology
    /// leaves a nation with a smaller modern force until its yards catch up.
    private func updateNavyAndAirForce(dtDays: Double, ports: [Int]) {
        let day = civDay()
        for i in nations.indices where nations[i].isFounded && nations[i].isAlive {
            var n = nations[i]
            let coast = i < ports.count && ports[i] >= 0
            if n.hasCoast != coast { n.hasCoast = coast }
            func age(_ have: Double?, _ level: Int, _ old: Int?, _ target: Double, _ founded: inout Double?) -> Double? {
                guard level > 0 else { return nil }
                if founded == nil { founded = day }
                var x = have ?? 0
                if let o = old, o > 0, level > o { x = min(x, target) * 0.35 }
                // New ones are bought from the military budget (see Army.swift). Hulls and
                // airframes wear out in about thirty years; surplus is paid off.
                x *= 1 - min(0.5, dtDays / (30 * 365.2425))
                return x <= target ? x : max(target, x - (x - target) * min(1, dtDays / 730))
            }
            let nl = Self.navyLevel(of: n), al = Self.airForceLevel(of: n)
            let nb = n.navyFoundedDay, ab = n.airForceFoundedDay
            n.navyShips = age(n.navyShips, nl, n.navyLevelBuilt, Self.navyTarget(of: n), &n.navyFoundedDay)
            n.warplanes = age(n.warplanes, al, n.airLevelBuilt, Self.airTarget(of: n), &n.airForceFoundedDay)
            n.navyLevelBuilt = nl; n.airLevelBuilt = al
            if n.navyFoundedDay != nb || n.airForceFoundedDay != ab { revision += 1 }
            nations[i] = n
        }
    }

    /// Ships and aircraft lost while two nations fight; each side loses more the
    /// stronger the enemy is in that element.
    private func fightAtSeaAndInTheAir(warIndex wi: Int, coastal: Bool, dtDays: Double) {
        let a = wars[wi].attacker, d = wars[wi].defender
        func clash(_ x: Double, _ y: Double) -> (Double, Double) {
            guard x > 0, y > 0 else { return (0, 0) }
            let s = x + y; return (0.0022 * y / s, 0.0022 * x / s)
        }
        if coastal {
            let (ra, rd) = clash(Self.seaStrength(of: nations[a]), Self.seaStrength(of: nations[d]))
            let la = (nations[a].navyShips ?? 0) * min(0.5, ra * dtDays), ld = (nations[d].navyShips ?? 0) * min(0.5, rd * dtDays)
            if la > 0 { nations[a].navyShips! -= la; wars[wi].shipsLostAttacker = (wars[wi].shipsLostAttacker ?? 0) + la }
            if ld > 0 { nations[d].navyShips! -= ld; wars[wi].shipsLostDefender = (wars[wi].shipsLostDefender ?? 0) + ld }
        }
        let (ra, rd) = clash(Self.airStrength(of: nations[a]), Self.airStrength(of: nations[d]))
        let la = (nations[a].warplanes ?? 0) * min(0.5, ra * 1.6 * dtDays), ld = (nations[d].warplanes ?? 0) * min(0.5, rd * 1.6 * dtDays)
        if la > 0 { nations[a].warplanes! -= la; wars[wi].planesLostAttacker = (wars[wi].planesLostAttacker ?? 0) + la }
        if ld > 0 { nations[d].warplanes! -= ld; wars[wi].planesLostDefender = (wars[wi].planesLostDefender ?? 0) + ld }
    }

    private func hasWar(_ a: Int, _ b: Int) -> Bool {
        wars.contains { ($0.attacker == a && $0.defender == b) || ($0.attacker == b && $0.defender == a) }
    }

    /// Whether two nations are currently at war.
    func atWar(_ a: Int, _ b: Int) -> Bool { hasWar(a, b) }

    /// Builds a display/history record from a war (used for active wars too).
    func warRecord(for war: CivWar) -> CivWarRecord {
        let a = war.attacker >= 0 && war.attacker < nations.count ? nations[war.attacker] : nil
        let d = war.defender >= 0 && war.defender < nations.count ? nations[war.defender] : nil
        let aColor = a?.color ?? NationColor(r: 0.9, g: 0.4, b: 0.4)
        let dColor = d?.color ?? NationColor(r: 0.4, g: 0.6, b: 0.9)
        return CivWarRecord(
            attackerIndex: war.attacker, defenderIndex: war.defender,
            attackerName: a?.name ?? "Unknown", defenderName: d?.name ?? "Unknown",
            attackerColor: aColor, defenderColor: dColor,
            cause: war.cause ?? "Long-standing rivalry and ambition led the two peoples to war.",
            startDay: war.startDay, endDay: nil, winnerIndex: nil,
            attackerCellsTaken: war.cellsTakenByAttacker, defenderCellsTaken: war.cellsTakenByDefender,
            attackerCitiesTaken: war.citiesTakenByAttacker, defenderCitiesTaken: war.citiesTakenByDefender,
            deathsAttacker: war.deathsAttacker ?? 0, deathsDefender: war.deathsDefender ?? 0,
            attackerCollapsed: a.map { !$0.isAlive } ?? false,
            defenderCollapsed: d.map { !$0.isAlive } ?? false,
            endReason: nil, isActive: true
        )
    }

    /// Records the end of a war into `warHistory` (with the winner and what each
    /// side gained or lost).
    private func recordWarEnd(_ war: CivWar, winner: Int?, endDay: Double, reason: String, collapsedIndex: Int? = nil) {
        var rec = warRecord(for: war)
        rec.endDay = endDay
        rec.winnerIndex = winner
        rec.endReason = reason
        rec.isActive = false
        if let c = collapsedIndex {
            if c == war.attacker { rec.attackerCollapsed = true }
            if c == war.defender { rec.defenderCollapsed = true }
        }
        // If no explicit winner was given, judge on regions + cities taken.
        if rec.winnerIndex == nil {
            let atkScore = rec.attackerCellsTaken + 3 * rec.attackerCitiesTaken
            let defScore = rec.defenderCellsTaken + 3 * rec.defenderCitiesTaken
            if atkScore > defScore { rec.winnerIndex = war.attacker }
            else if defScore > atkScore { rec.winnerIndex = war.defender }
        }
        warHistory.append(rec)
        if warHistory.count > 200 { warHistory.removeFirst(warHistory.count - 200) }
        revision += 1
    }

    /// Starts a war with the same setup as an automatic border war: standing
    /// armies, front-line marker, broken trade link.
    private func beginWar(attacker: Int, defender: Int, day: Double, cause: String? = nil) {
        var war = CivWar(attacker: attacker, defender: defender, startDay: day)
        war.cause = cause
        war.troopsAttacker = Self.mobilizedTroops(for: nations[attacker])
        war.troopsDefender = Self.mobilizedTroops(for: nations[defender])
        war.frontCell = frontCellBetween(attacker, defender)
        wars.append(war)
        let lo = min(attacker, defender), hi = max(attacker, defender)
        tradeLinks.removeAll { $0.a == lo && $0.b == hi }
        revision += 1
        onWarStarted?()
    }

    /// Living, founded nations that share a land border with a nation.
    func landNeighbours(ofNationIndex idx: Int) -> [Int] {
        guard idx >= 0, idx < nations.count, nations[idx].isAlive else { return [] }
        var found = Set<Int>()
        let me = Int16(idx)
        for i in 0..<N where owners[i] == me {
            let r = i / W, c = i % W
            let nb = [r * W + (c == 0 ? W - 1 : c - 1), r * W + (c == W - 1 ? 0 : c + 1),
                      r > 0 ? (r - 1) * W + c : -1, r < H - 1 ? (r + 1) * W + c : -1]
            for j in nb where j >= 0 {
                let o = Int(owners[j])
                if o != idx, o >= 0, o < nations.count, nations[o].isAlive, nations[o].isFounded {
                    found.insert(o)
                }
            }
        }
        return found.sorted()
    }

    /// True when two nations share a land border.
    func sharesBorder(_ a: Int, _ b: Int) -> Bool {
        guard a >= 0, a < nations.count, b >= 0, b < nations.count, a != b else { return false }
        let aa = Int16(a), bb = Int16(b)
        for i in 0..<N where owners[i] == aa {
            let r = i / W, c = i % W
            if owners[r * W + (c == 0 ? W - 1 : c - 1)] == bb { return true }
            if owners[r * W + (c == W - 1 ? 0 : c + 1)] == bb { return true }
            if r > 0 && owners[(r - 1) * W + c] == bb { return true }
            if r < H - 1 && owners[(r + 1) * W + c] == bb { return true }
        }
        return false
    }

    /// Sets (or clears, with an empty string) the model that decides for a
    /// nation. When clearing, the provider is cleared too; otherwise `provider`
    /// records which engine (Ollama Cloud, Ollama Local or oMLX) serves it.
    func setAIModel(forNationID id: UUID, model: String, provider: AIProvider? = nil) {
        guard let idx = nations.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        nations[idx].aiModel = trimmed.isEmpty ? nil : trimmed
        if trimmed.isEmpty {
            nations[idx].aiModelProvider = nil
        } else if let p = provider {
            nations[idx].aiModelProvider = p.rawValue
        }
        revision += 1
    }

    /// An AI ruler orders its nation to attack a bordering neighbour.
    @discardableResult
    func declareWar(byNationID attackerID: UUID, onNationID defenderID: UUID, cause customCause: String? = nil) -> Bool {
        guard let a = nations.firstIndex(where: { $0.id == attackerID }),
              let b = nations.firstIndex(where: { $0.id == defenderID }), a != b else { return false }
        guard nations[a].isAlive, nations[a].isFounded, nations[b].isAlive, nations[b].isFounded else { return false }
        guard !hasWar(a, b), sharesBorder(a, b), !forbidden(attacker: a, defender: b) else { return false }
        let day = civDay()
        let warsA = wars.filter { $0.attacker == a || $0.defender == a }.count
        let warsB = wars.filter { $0.attacker == b || $0.defender == b }.count
        guard warsA < 1, warsB < 1 else { return false }
        if let la = nations[a].lastWarDay, day - la < 730.5 { return false }
        if let lb = nations[b].lastWarDay, day - lb < 730.5 { return false }
        let cause = customCause ?? "\(nations[a].name) attacked \(nations[b].name): its rulers chose war to settle old rivalries and expand their realm by force."
        beginWar(attacker: a, defender: b, day: day, cause: cause)
        return true
    }

    /// An AI ruler ends all of its nation's wars at once (a white peace).
    @discardableResult
    func makePeace(nationID: UUID) -> Bool {
        guard let idx = nations.firstIndex(where: { $0.id == nationID }) else { return false }
        let involved = wars.filter { ($0.attacker == idx || $0.defender == idx) && !commanded($0) }
        guard !involved.isEmpty else { return false }
        let day = civDay()
        for w in involved {
            nations[w.attacker].lastWarDay = day
            nations[w.defender].lastWarDay = day
            recordWarEnd(w, winner: nil, endDay: day, reason: "White peace")
        }
        wars.removeAll { w in involved.contains { $0.id == w.id } }
        revision += 1
        return true
    }

    /// Outcome of one pressure step at the front.
    private enum FrontStep { case none, cell, siege }

    /// Advances the front by one step against `defender` on behalf of `attacker`.
    /// A regular border cell is taken outright. A city on the front is not stormed
    /// at once: the attackers must first wear down its garrison over several
    /// pressure steps (a siege) before the city and its cell fall.
    private func captureBorderCell(from defender: Int, to attacker: Int, warIndex: Int, weather w: WeatherSimulation) -> FrontStep {
        guard defender >= 0, defender < nations.count, attacker >= 0, attacker < nations.count else { return .none }
        guard nations[defender].isAlive, nations[attacker].isAlive else { return .none }
        var cityByCell: [Int: Int] = [:]
        for (ci, c) in cities.enumerated() where c.ownerIndex == defender {
            cityByCell[c.cellIndex] = ci
        }
        var candidates: [Int] = []
        var cityCandidates: [Int] = []
        // Scan in a rotating-ish order to avoid always taking the same side.
        let offset = rng.int(N)
        for k in 0..<N {
            let i = (k + offset) % N
            if owners[i] != Int16(defender) { continue }
            let r = i / W, c = i % W
            let wI = r * W + (c == 0 ? W - 1 : c - 1)
            let eI = r * W + (c == W - 1 ? 0 : c + 1)
            var touches = owners[wI] == Int16(attacker) || owners[eI] == Int16(attacker)
            if !touches && r > 0 { touches = owners[(r - 1) * W + c] == Int16(attacker) }
            if !touches && r < H - 1 { touches = owners[(r + 1) * W + c] == Int16(attacker) }
            if touches {
                if cityByCell[i] != nil { cityCandidates.append(i) } else { candidates.append(i) }
                if candidates.count > 48 && cityCandidates.isEmpty { break }
            }
        }
        let cell: Int
        var besiegingCity: Int? = nil
        if let cityCell = cityCandidates.first {
            cell = cityCell
            if let ci = cityByCell[cityCell] { besiegingCity = ci }
        } else if candidates.isEmpty {
            return .none
        } else {
            cell = candidates[rng.int(candidates.count)]
        }
        // Siege: a city holds out until its garrison has been worn down. Larger
        // and better-developed cities take longer to reduce.
        if let ci = besiegingCity {
            var c = cities[ci]
            let steps = 1.6 + Double(min(max(c.level - 1, 0), 6)) * 0.45
                + Double(min(max(c.wallsLevel ?? 0, 0), 5)) * 0.85
            let progress = (c.siegeProgress ?? 0) + 1.0
            if progress + 1e-9 < steps {
                c.siegeProgress = progress
                cities[ci] = c
                return .siege
            }
            cities[ci].siegeProgress = nil
        }
        // Flip ownership of the border cell.
        let prevOwner = owners[cell]
        owners[cell] = Int16(attacker)
        if prevOwner >= 0, Int(prevOwner) == defender {
            nations[defender].territoryCount = max(0, nations[defender].territoryCount - 1)
            nations[attacker].territoryCount += 1
        }
        revision += 1
        if let ci = cityByCell[cell] {
            captureCity(cityIndex: ci, newOwner: attacker, oldOwner: defender, day: civDay(), warIndex: warIndex)
        }
        return .cell
    }

    /// Inherits one technology from the defeated nation when a city is
    /// captured: the capturing nation gains one technology the defeated nation
    /// knows and it lacks (the defeated nation never loses research). Prefers a
    /// technology whose prerequisites the capturer already knows so it takes
    /// effect immediately; otherwise it is granted pending until its
    /// prerequisites are known. Returns the inherited technology index.
    private func inheritResearchFromCapturedCity(capturing newOwner: Int, from oldOwner: Int) -> Int? {
        guard newOwner != oldOwner,
              newOwner >= 0, newOwner < nations.count, oldOwner >= 0, oldOwner < nations.count,
              nations[newOwner].isFounded, nations[newOwner].isAlive,
              nations[oldOwner].isFounded else { return nil }
        let mine = nations[newOwner].researched
        let theirs = nations[oldOwner].researched
        let pending = Set(nations[newOwner].gifted ?? [])
        let missing = TechTree.technologies.filter { t in
            t.index < theirs.count && theirs[t.index]
                && !(t.index < mine.count && mine[t.index])
                && !pending.contains(t.index)
        }
        guard !missing.isEmpty else { return nil }
        let ready = missing.filter { t in
            t.prereqs.allSatisfy { p in p < mine.count && mine[p] }
        }
        let pool = ready.isEmpty ? missing : ready
        guard let tech = pool.sorted(by: { $0.cost == $1.cost ? $0.index < $1.index : $0.cost < $1.cost }).first else { return nil }
        _ = grantTechnology(nationID: nations[newOwner].id, techIndex: tech.index)
        return tech.index
    }

    private func captureCity(cityIndex ci: Int, newOwner: Int, oldOwner: Int, day: Double, warIndex: Int?) {
        guard ci >= 0, ci < cities.count else { return }
        var c = cities[ci]
        let oldCapitalID = nations[oldOwner].capitalCityID
        c.ownerIndex = newOwner
        c.siegeProgress = nil
        if c.isCapital {
            c.wasCapital = true
            c.isCapital = false
        }
        c.population = max(30.0, c.population * 0.82)
        c.founderShare = max(0.0, c.founderShare * 0.72 - 0.03)
        c.captureCount += 1
        c.lastCapturedDay = day
        c.lastCapturedFromIndex = oldOwner
        // Each captured city transfers one of the defeated nation's
        // technologies that the capturer still lacks; the defeated nation
        // keeps all of its own research.
        let inheritedTech = inheritResearchFromCapturedCity(capturing: newOwner, from: oldOwner)
        c.lastCapturedTech = inheritedTech.flatMap { TechTree.tech($0)?.name }
        c.happiness = max(22.0, c.happiness - 16.0)
        c.gdp = cityGDP(pop: c.population, nation: nations[newOwner])
        cities[ci] = c
        nations[newOwner].citiesCaptured += 1
        if let wi = warIndex, wi >= 0, wi < wars.count {
            if wars[wi].attacker == newOwner { wars[wi].citiesTakenByAttacker += 1 }
            else if wars[wi].defender == newOwner { wars[wi].citiesTakenByDefender += 1 }
        }
        // Reassign the old owner's capital if it was lost.
        if oldCapitalID == c.id {
            nations[oldOwner].capitalCityID = nil
            var bestPop = -1.0
            var bestID: UUID? = nil
            for (i, oc) in cities.enumerated() where oc.ownerIndex == oldOwner {
                if oc.population > bestPop {
                    bestPop = oc.population
                    bestID = oc.id
                    cities[i].isCapital = true
                }
            }
            if let bid = bestID {
                nations[oldOwner].capitalCityID = bid
            } else {
                collapseNation(oldOwner, conqueror: newOwner)
            }
        }
        revision += 1
    }

    /// The old nation a foreign-origin city may return to: its original founder
    /// if different from the owner, otherwise the last nation that held it.
    private func oldNationIndex(for c: City, owner: Int, count: Int) -> Int? {
        if c.founderIndex >= 0, c.founderIndex < count, c.founderIndex != owner,
           nations[c.founderIndex].isFounded {
            return c.founderIndex
        }
        if let li = c.lastCapturedFromIndex, li >= 0, li < count, li != owner,
           nations[li].isFounded {
            return li
        }
        return nil
    }

    /// Flips a restless foreign-origin city back to its old nation. If that
    /// nation had collapsed, it is revived around this city as its new capital;
    /// a small ring of neighbouring land is transferred so the restored nation
    /// has a territory to stand on. The old owner keeps the rest of its realm,
    /// and if this was its last city it collapses.
    private func revoltCity(cityIndex ci: Int, oldNation target: Int, from oldOwner: Int) {
        guard ci >= 0, ci < cities.count, target >= 0, target < nations.count, oldOwner >= 0, oldOwner < nations.count,
              target != oldOwner, nations[target].isFounded, nations[oldOwner].isAlive else { return }
        var c = cities[ci]
        let day = civDay()
        let wasOldCapital = c.isCapital || nations[oldOwner].capitalCityID == c.id
        let oldCapitalID = nations[oldOwner].capitalCityID
        let revived = !nations[target].isAlive
        let targetCapitalBefore = nations[target].capitalCityID

        c.ownerIndex = target
        c.isCapital = false
        c.wasCapital = c.wasCapital || wasOldCapital
        c.unrest = 0
        c.lastRevoltDay = day
        c.lastRevoltNationIndex = target
        c.happiness = min(98.0, c.happiness + 12.0)
        if target == c.founderIndex { c.founderShare = max(c.founderShare, 0.82) }
        c.gdp = cityGDP(pop: c.population, nation: nations[target])
        cities[ci] = c

        if revived {
            nations[target].isAlive = true
            nations[target].isFounded = true
            nations[target].capitalCityID = c.id
            nations[target].stability = max(nations[target].stability, 50.0)
            nations[target].happiness = max(nations[target].happiness, 50.0)
            nations[target].treasury = max(nations[target].treasury, 40.0)
            nations[target].territoryCount = 0
            cities[ci].isCapital = true
        } else if targetCapitalBefore == nil || nations[target].capitalCityID == nil {
            nations[target].capitalCityID = c.id
            cities[ci].isCapital = true
        }

        // Transfer the city cell and its immediate ring of land (not other cities)
        // from the old owner to the old/revived nation.
        let W = self.W, H = self.H
        let cell = cities[ci].cellIndex
        if cell >= 0, cell < N {
            var otherCityCells = Set<Int>()
            for (oi, oc) in cities.enumerated() where oi != ci { otherCityCells.insert(oc.cellIndex) }
            let r0 = cell / W, c0 = cell % W
            for dr in -1...1 {
                let rr = r0 + dr
                if rr < 0 || rr >= H { continue }
                for dc in -1...1 {
                    let cc = ((c0 + dc) % W + W) % W
                    let idx = rr * W + cc
                    if idx != cell && otherCityCells.contains(idx) { continue }
                    if Int(owners[idx]) == oldOwner {
                        owners[idx] = Int16(target)
                        nations[oldOwner].territoryCount = max(0, nations[oldOwner].territoryCount - 1)
                        nations[target].territoryCount += 1
                    }
                }
            }
            if Int(owners[cell]) != target {
                // Ensure the city cell itself belongs to the restored nation.
                owners[cell] = Int16(target)
                nations[target].territoryCount += 1
                nations[oldOwner].territoryCount = max(0, nations[oldOwner].territoryCount - 1)
            }
        }

        // If the old owner lost its capital and has other cities, move the capital
        // to its largest remaining city; if it has none left, it collapses.
        if wasOldCapital || oldCapitalID == c.id {
            nations[oldOwner].capitalCityID = nil
            var bestPop = -1.0
            var bestID: UUID? = nil
            for (i, oc) in cities.enumerated() where oc.ownerIndex == oldOwner {
                cities[i].isCapital = false
                if oc.population > bestPop {
                    bestPop = oc.population
                    bestID = oc.id
                }
            }
            if let bid = bestID {
                nations[oldOwner].capitalCityID = bid
                if let bi = cities.firstIndex(where: { $0.id == bid }) { cities[bi].isCapital = true }
            } else {
                collapseNation(oldOwner, conqueror: target)
            }
        }
        revision += 1
    }

    private func collapseNation(_ index: Int, conqueror: Int?) {
        guard index >= 0, index < nations.count, nations[index].isAlive else { return }
        nations[index].isAlive = false
        nations[index].capitalCityID = nil
        nations[index].population = 0
        nations[index].gdp = 0
        for i in 0..<N where owners[i] == Int16(index) {
            if let conq = conqueror, conq >= 0, conq < nations.count, nations[conq].isAlive {
                owners[i] = Int16(conq)
                nations[conq].territoryCount += 1
            } else {
                owners[i] = -1
            }
        }
        nations[index].territoryCount = 0
        let day = civDay()
        for w in wars where w.attacker == index || w.defender == index {
            let winner = w.attacker == index ? w.defender : w.attacker
            recordWarEnd(w, winner: winner, endDay: day, reason: "\(nations[index].name) collapsed — its lands passed to the conqueror", collapsedIndex: index)
        }
        wars.removeAll { $0.attacker == index || $0.defender == index }
        tradeLinks.removeAll { $0.a == index || $0.b == index }
        revision += 1
    }

    // MARK: UI helpers

    func ownerColor(atCell idx: Int) -> SIMD3<Float>? {
        let o = Int(owners[idx])
        guard o >= 0, o < nations.count, nations[o].isAlive else { return nil }
        return nations[o].color.simd
    }

    func buildPoliticalTexture(_ bytes: inout [UInt8]) {
        if bytes.count != N * 4 { bytes = [UInt8](repeating: 0, count: N * 4) }
        var colors: [SIMD3<Float>] = []
        colors.reserveCapacity(nations.count)
        for n in nations { colors.append(n.isAlive ? n.color.simd : SIMD3<Float>(0, 0, 0)) }
        for i in 0..<N {
            let o = Int(owners[i])
            let off = i * 4
            if o >= 0 && o < nations.count && nations[o].isAlive {
                let c = colors[o]
                bytes[off + 0] = UInt8(clampf(c.x, 0, 1) * 255 + 0.5)
                bytes[off + 1] = UInt8(clampf(c.y, 0, 1) * 255 + 0.5)
                bytes[off + 2] = UInt8(clampf(c.z, 0, 1) * 255 + 0.5)
                bytes[off + 3] = 255
            } else {
                bytes[off + 0] = 0
                bytes[off + 1] = 0
                bytes[off + 2] = 0
                bytes[off + 3] = 0
            }
        }
    }

    func nationIndex(id: UUID) -> Int? { nations.firstIndex { $0.id == id } }
    func city(id: UUID) -> City? { cities.first { $0.id == id } }
    func cityIndex(id: UUID) -> Int? { cities.firstIndex { $0.id == id } }

    func activeWars(forNationIndex idx: Int) -> [CivWar] {
        wars.filter { $0.attacker == idx || $0.defender == idx }
    }

    func citiesOwned(by idx: Int) -> [City] {
        cities.filter { $0.ownerIndex == idx }
    }

    func militaryPower(forNationIndex idx: Int) -> Double {
        guard idx >= 0, idx < nations.count else { return 0 }
        return militaryPower(nations[idx], index: idx)
    }

    func averageHappiness(for nation: Nation) -> Double { nation.happiness }

    /// Stateless military strength preview used by the nation sheet.
    static func militaryPowerPreview(_ n: Nation, index: Int, wars: [CivWar]) -> Double {
        guard n.isAlive else { return 0 }
        let a = n.attributes
        let attr = 0.55 + 1.35 * a.strength + 0.75 * a.discipline + 0.55 * a.aggression + 0.25 * a.hardWork
        let tech = 1.0 + min(n.bonuses.military, 6.0) * 0.55
        let gov = n.government.militaryMult
        let econ = 0.55 + 0.45 * clampd(n.gold / max(180 + (n.gdp / 365.2425) * 0.6, 1), 0, 1)
        let morale = 0.6 + 0.4 * clampd(n.happiness / 75.0, 0, 1.2)
        let warCount = wars.filter { $0.attacker == index || $0.defender == index }.count
        let wear = 1.0 / (1.0 + 0.10 * Double(max(0, warCount - 1)))
        return pow(max(n.population, 40), 0.62) * attr * tech * gov * econ * morale * wear * seaAirPowerFactor(n) * armyPowerFactor(n)
    }
}
