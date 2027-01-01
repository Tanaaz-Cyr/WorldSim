import Foundation

// MARK: - Technology tree (561 technologies)

enum TechCategory: Int, CaseIterable {
    case agriculture = 0
    case construction
    case metallurgy
    case military
    case science
    case trade
    case medicine
    case transport
    case industry
    case governance

    var title: String {
        switch self {
        case .agriculture: return "Agriculture"
        case .construction: return "Construction"
        case .metallurgy: return "Metallurgy"
        case .military: return "Military"
        case .science: return "Writing & Science"
        case .trade: return "Trade & Economy"
        case .medicine: return "Medicine"
        case .transport: return "Transport"
        case .industry: return "Energy & Industry"
        case .governance: return "Culture & Governance"
        }
    }
}

struct TechEffects: Codable, Equatable {
    var farm: Double = 0
    var expansion: Double = 0
    var military: Double = 0
    var economy: Double = 0
    var research: Double = 0
    var happiness: Double = 0
    var health: Double = 0
    var stability: Double = 0
    var administration: Double = 0
    var irrigation: Double = 0
    var assimilation: Double = 0
    /// How far and how fast knowledge travels: writing, trade, roads, libraries,
    /// printing, schools, electronic media, the internet. Research only takes off
    /// once communication improves, so this is the main gate on scientific speed.
    var communication: Double = 0

    enum CodingKeys: String, CodingKey {
        case farm, expansion, military, economy, research, happiness, health
        case stability, administration, irrigation, assimilation, communication
    }

    mutating func add(_ o: TechEffects) {
        farm += o.farm
        expansion += o.expansion
        military += o.military
        economy += o.economy
        research += o.research
        happiness += o.happiness
        health += o.health
        stability += o.stability
        administration += o.administration
        irrigation += o.irrigation
        assimilation += o.assimilation
        communication += o.communication
    }

    /// Short human-readable summary of a technology's bonuses.
    func summary() -> String {
        var parts: [String] = []
        func add(_ label: String, _ v: Double, _ suffix: String = "%") {
            if abs(v) > 0.0001 {
                parts.append(String(format: "%@ +%.0f%@", label, v * 100, suffix))
            }
        }
        add("Farm", farm)
        add("Expansion", expansion)
        add("Military", military)
        add("Economy", economy)
        add("Research", research)
        add("Happiness", happiness)
        add("Health", health)
        add("Stability", stability)
        add("Administration", administration)
        add("Irrigation", irrigation)
        add("Assimilation", assimilation)
        add("Communication", communication)
        return parts.prefix(3).joined(separator: " · ")
    }
}

extension TechEffects {
    /// Older save files predate the communication effect, so missing keys fall
    /// back to zero instead of failing to decode.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        farm = try c.decodeIfPresent(Double.self, forKey: .farm) ?? 0
        expansion = try c.decodeIfPresent(Double.self, forKey: .expansion) ?? 0
        military = try c.decodeIfPresent(Double.self, forKey: .military) ?? 0
        economy = try c.decodeIfPresent(Double.self, forKey: .economy) ?? 0
        research = try c.decodeIfPresent(Double.self, forKey: .research) ?? 0
        happiness = try c.decodeIfPresent(Double.self, forKey: .happiness) ?? 0
        health = try c.decodeIfPresent(Double.self, forKey: .health) ?? 0
        stability = try c.decodeIfPresent(Double.self, forKey: .stability) ?? 0
        administration = try c.decodeIfPresent(Double.self, forKey: .administration) ?? 0
        irrigation = try c.decodeIfPresent(Double.self, forKey: .irrigation) ?? 0
        assimilation = try c.decodeIfPresent(Double.self, forKey: .assimilation) ?? 0
        communication = try c.decodeIfPresent(Double.self, forKey: .communication) ?? 0
    }
}

struct Technology {
    let index: Int
    let name: String
    let era: Int
    let category: TechCategory
    let tier: Int
    let cost: Double
    let prereqs: [Int]
    let effects: TechEffects

    /// What the technology makes possible besides its bonuses.
    var opens: String? {
        if index == TechTree.taxation { return "Opens taxes, a treasury and paid upkeep, for a nation of two cities or more" }
        return index == TechTree.marketSquares ? "Opens markets in villages, towns and cities" : nil
    }

    /// Cities a nation must hold before its scholars can take this up. A people of
    /// one city has nothing to administer yet, so it cannot work out taxation.
    var needsCities: Int { index == TechTree.taxation ? 2 : 0 }
}

enum TechTree {
    static let eras: [String] = [
        "Stone Age",
        "Bronze Age",
        "Iron Age",
        "Classical Age",
        "Early Medieval",
        "High Medieval",
        "Renaissance",
        "Age of Sail",
        "Enlightenment",
        "Industrial Age",
        "Electric Age",
        "Atomic Age",
        "Information Age",
        "Orbital Age"
    ]
    static let tiersPerCategory = 4

    /// Calendar year (negative = BC) in which each era opened on Earth, plus the
    /// end of the last one. Research is paced against these dates. The Stone Age
    /// is half over when the calendar begins in 3000 BC.
    static let eraStartYears: [Double] = [
        -3400, -2600, -1200, -500, 500, 1000, 1400, 1550, 1700, 1800, 1880, 1940, 1980, 2020, 2100
    ]

    /// How sharply research slows per era of lead over the calendar, and the
    /// most it can ever slow down.
    static let leadSteepness = 20.0
    static let maxLeadSlowdown = 300.0

    /// Position of a calendar year on the era scale: 3.0 is the opening of the
    /// Classical Age, 3.5 half-way through it.
    static func eraPosition(ofYear year: Double) -> Double {
        guard year > eraStartYears[0] else { return 0 }
        for era in 0..<eras.count where year < eraStartYears[era + 1] {
            return Double(era) + (year - eraStartYears[era]) / (eraStartYears[era + 1] - eraStartYears[era])
        }
        return Double(eras.count)
    }

    /// Position of a technology on the same scale: its four tiers are spread
    /// evenly through its era.
    static func eraPosition(of tech: Technology) -> Double {
        Double(tech.era) + Double(tech.tier) / Double(tiersPerCategory)
    }

    /// How many times slower a technology is to research because the world is not
    /// ready for it: 1 from its historical date onward, rising exponentially the
    /// further ahead of that date a people reaches for it.
    static func leadSlowdown(for tech: Technology, year: Double) -> Double {
        let lead = eraPosition(of: tech) - eraPosition(ofYear: year)
        return lead <= 0 ? 1 : min(maxLeadSlowdown, exp(leadSteepness * lead))
    }

    /// Base technology names indexed by [era][category], each expanded into four
    /// progressively advanced tiers, giving 14 × 10 × 4 = 560 technologies. Taxation is one more,
    /// ahead of them all in Trade & Economy.
    private static let baseNames: [[String]] = [
        ["Foraging", "Shelter Building", "Stone Tools", "Hunting Parties", "Oral Tradition", "Barter", "Herbal Medicine", "Trails", "Fire Keeping", "Tribal Council"],
        ["Irrigation Ditches", "Mudbrick Walls", "Bronze Smelting", "Spear Formations", "Early Writing", "Market Squares", "Wound Care", "River Barges", "Charcoal Kilns", "Temple Rule"],
        ["Ploughs", "Stone Masonry", "Iron Forging", "Chariot Raids", "Alphabetic Script", "Minted Coins", "Surgery", "Road Networks", "Bloomery Furnaces", "Provincial Law"],
        ["Crop Rotation", "Aqueducts", "Crucible Steel", "Legion Tactics", "Libraries", "Maritime Trade", "Anatomy", "Paved Highways", "Water Mills", "Citizenship"],
        ["Three-Field Farming", "Castles", "Blast Furnaces", "Armored Cavalry", "Monastic Schools", "Caravanserais", "Hospitals", "Canal Locks", "Tidal Mills", "Feudal Charters"],
        ["Heavy Ploughs", "Gothic Arches", "Plate Armor", "Crossbow Volleys", "Universities", "Banking Houses", "Quarantine", "Compass Routing", "Windmills", "Guild Charters"],
        ["Selective Breeding", "Domes", "Precision Locks", "Pike Squares", "Printing", "Joint Ventures", "Vaccination", "Dry Docks", "Clockwork Springs", "Diplomatic Corps"],
        ["Plantation Crops", "Star Forts", "Flintlocks", "Ship of the Line", "Scientific Journals", "Stock Markets", "Field Hospitals", "Sextants", "Coke Smelters", "Parliamentary Rule"],
        ["New Crops", "Suspension Bridges", "Rifled Barrels", "Standing Armies", "Encyclopedias", "Insurance", "Public Health", "Turnpikes", "Steam Engines", "Separation of Powers"],
        ["Enclosure Farming", "Steel Frameworks", "Bessemer Converters", "Rifled Muskets", "Public Schools", "Railway Finance", "Anesthesia", "Steam Railways", "Coal Power", "Constitutions"],
        ["Chemical Fertilizers", "Reinforced Concrete", "Alloy Steels", "Bolt-Action Rifles", "Electric Media", "Department Stores", "Antiseptic Surgery", "Automobiles", "Power Grids", "Mass Suffrage"],
        ["Green Revolution", "Skyscrapers", "Titanium Alloys", "Mechanized Divisions", "Computer Science", "Consumer Credit", "Antibiotics", "Jet Aviation", "Nuclear Fission", "Welfare States"],
        ["Precision Agriculture", "Smart Cities", "Nanomaterials", "Precision Strikes", "Internet", "Global Finance", "Genomic Medicine", "High-Speed Rail", "Solar Power", "Digital Governance"],
        ["Hydroponic Farms", "Arcologies", "Graphene Composites", "Orbital Defense", "Artificial Intelligence", "Automated Trade", "Regenerative Medicine", "Maglev Networks", "Fusion Power", "World Assemblies"]
    ]

    private static let tierPrefixes = ["", "Improved ", "Advanced ", "Mastery of "]
    /// The art itself, without how far it has been taken: "Advanced Ploughs" is "Ploughs".
    static func baseName(_ name: String) -> String {
        for p in tierPrefixes.dropFirst() where name.hasPrefix(p) { return String(name.dropFirst(p.count)) }
        return name
    }

    /// Step changes in how well a people can communicate and store knowledge,
    /// keyed by base technology name. The value is spread over the four tiers of
    /// that technology (45 %, 25 %, 20 %, 15 %). Writing, printing, schools, mass
    /// media and the internet are what let science stop creeping and start to
    /// accelerate; until writing arrives, research stays near its tribal pace.
    static let communicationMilestones: [String: Double] = [
        "Oral Tradition": 0.20, "Barter": 0.10, "Trails": 0.10, "Tribal Council": 0.10,
        "Early Writing": 1.20, "Market Squares": 0.30, "Minted Coins": 0.50,
        "Alphabetic Script": 1.20, "Libraries": 1.50, "Road Networks": 0.80,
        "Monastic Schools": 1.50, "Caravanserais": 0.60,
        "Universities": 2.50, "Banking Houses": 0.80,
        "Printing": 4.00, "Diplomatic Corps": 0.60,
        "Scientific Journals": 3.00, "Stock Markets": 0.80,
        "Encyclopedias": 2.50, "Public Health": 0.50,
        "Public Schools": 4.00, "Constitutions": 1.00,
        "Electric Media": 7.00, "Department Stores": 0.80,
        "Computer Science": 7.00, "Mass Suffrage": 1.00,
        "Internet": 12.00, "Global Finance": 1.00,
        "Digital Governance": 6.00, "Artificial Intelligence": 10.00
    ]

    /// Shipping milestones: base technology name → shipping level (1…6). A nation
    /// that knows any tier of a milestone's base technology has that shipping level
    /// (the highest reached applies). Each level lets its ships trade over longer
    /// sea routes: coastal, regional, open-sea, oceanic, long ocean and global.
    static let shippingMilestones: [(name: String, level: Int)] = [
        ("River Barges", 1),
        ("Maritime Trade", 2),
        ("Compass Routing", 3),
        ("Dry Docks", 4),
        ("Sextants", 5),
        ("Steam Engines", 6)
    ]

    /// Small everyday communication gain of each discipline, per unit of k.
    private static let communicationPerCategory: [Double] = [0.004, 0.006, 0.003, 0.003, 0.022, 0.020, 0.004, 0.018, 0.006, 0.012]

    static let technologies: [Technology] = buildTree()

    /// What every people knows from the start: the first step of each discipline,
    /// except Trade & Economy, which begins with Taxation and has to be earned.
    static let startingTechIndices: [Int] = (0..<TechCategory.allCases.count).filter { $0 != TechCategory.trade.rawValue }.map { category in
        (0 * TechCategory.allCases.count + category) * tiersPerCategory
    }

    static var count: Int { technologies.count }

    /// The technology that opens markets: no settlement holds one before its nation knows it.
    static let marketSquares = technologies.first { $0.name == "Market Squares" }!.index

    /// The first technology of Trade & Economy. It stands after the regular 560 in
    /// the list, so the numbering used by older saves still holds.
    static let taxation = eras.count * TechCategory.allCases.count * tiersPerCategory

    /// What still keeps a nation from researching a technology, in words.
    static func missing(for tech: Technology, _ n: Nation) -> [String] {
        (tech.needsCities > (n.cityTally ?? 0) ? ["a second city"] : [])
            + tech.prereqs.filter { !(n.researched.indices.contains($0) && n.researched[$0]) }.map { technologies[$0].name }
    }
    static func isReady(_ tech: Technology, for n: Nation) -> Bool {
        tech.needsCities <= (n.cityTally ?? 0) && tech.prereqs.allSatisfy { n.researched.indices.contains($0) && n.researched[$0] }
    }

    /// A technology with everything it rests on, right back to the roots of the tree, earliest first.
    static func chain(to index: Int) -> [Int] {
        guard technologies.indices.contains(index) else { return [] }
        var seen: Set<Int> = [index], open = [index]
        while let i = open.popLast() { for p in technologies[i].prereqs where seen.insert(p).inserted { open.append(p) } }
        return seen.sorted { (technologies[$0].era, technologies[$0].tier, $0) < (technologies[$1].era, technologies[$1].tier, $1) }
    }

    private static func buildTree() -> [Technology] {
        var out: [Technology] = []
        let perEra = TechCategory.allCases.count * tiersPerCategory
        out.reserveCapacity(eras.count * perEra)

        for era in 0..<eras.count {
            for category in TechCategory.allCases {
                let group = era * TechCategory.allCases.count + category.rawValue
                for tier in 0..<tiersPerCategory {
                    let index = group * tiersPerCategory + tier
                    let base = baseNames[era][category.rawValue]
                    let name = tierPrefixes[tier] + base
                    let eraMult = pow(1.48, Double(era))
                    let tierMult = 1.0 + 0.45 * Double(tier)
                    let categoryMult = [1.00, 1.05, 1.10, 1.05, 1.16, 1.00, 1.06, 1.02, 1.08, 1.05][category.rawValue]
                    let cost = (8.0 * eraMult * tierMult * categoryMult).rounded()

                    var prereqs: [Int] = []
                    if tier > 0 {
                        prereqs.append(index - 1)
                    } else if era == 0, category == .trade {
                        prereqs.append(taxation)
                    } else if era > 0 {
                        let prevGroup = (era - 1) * TechCategory.allCases.count + category.rawValue
                        prereqs.append(prevGroup * tiersPerCategory + (tiersPerCategory - 1))
                        // One cross-discipline prerequisite from the previous era.
                        let related = (category.rawValue + 3) % TechCategory.allCases.count
                        let relatedGroup = (era - 1) * TechCategory.allCases.count + related
                        prereqs.append(relatedGroup * tiersPerCategory + 1)
                    }

                    let k = (0.55 + 0.28 * Double(era)) * (0.75 + 0.45 * Double(tier))
                    var e = TechEffects()
                    switch category {
                    case .agriculture:
                        e.farm = 0.060 * k; e.health = 0.020 * k; e.irrigation = 0.070 * k; e.economy = 0.012 * k; e.happiness = 0.010 * k
                    case .construction:
                        e.administration = 0.045 * k; e.expansion = 0.025 * k; e.economy = 0.022 * k; e.stability = 0.030 * k; e.military = 0.012 * k
                    case .metallurgy:
                        e.military = 0.030 * k; e.economy = 0.032 * k; e.farm = 0.015 * k
                    case .military:
                        e.military = 0.070 * k; e.expansion = 0.028 * k; e.stability = 0.012 * k; e.administration = 0.012 * k
                    case .science:
                        e.research = 0.105 * k; e.administration = 0.030 * k; e.happiness = 0.015 * k; e.stability = 0.012 * k
                    case .trade:
                        e.economy = 0.080 * k; e.research = 0.015 * k; e.happiness = 0.020 * k; e.expansion = 0.015 * k
                    case .medicine:
                        e.health = 0.075 * k; e.happiness = 0.035 * k; e.research = 0.012 * k; e.stability = 0.010 * k
                    case .transport:
                        e.expansion = 0.065 * k; e.economy = 0.035 * k; e.military = 0.018 * k; e.administration = 0.020 * k
                    case .industry:
                        e.economy = 0.080 * k; e.military = 0.028 * k; e.expansion = 0.030 * k; e.farm = 0.018 * k; e.happiness = 0.008 * k
                    case .governance:
                        e.happiness = 0.042 * k; e.stability = 0.045 * k; e.administration = 0.050 * k; e.research = 0.028 * k; e.expansion = 0.018 * k; e.assimilation = 0.018 * k
                    }
                    // Communication: a slow per-discipline trickle plus the step
                    // change of key milestones (writing, printing, the internet...).
                    e.communication = communicationPerCategory[category.rawValue] * k
                    if let milestone = communicationMilestones[base] {
                        let tierShare: [Double] = [0.45, 0.25, 0.20, 0.15]
                        e.communication += milestone * tierShare[tier]
                    }
                    out.append(Technology(index: index, name: name, era: era, category: category, tier: tier, cost: cost, prereqs: prereqs, effects: e))
                }
            }
        }
        var e = TechEffects(); e.administration = 0.02; e.stability = 0.01
        out.append(Technology(index: taxation, name: "Taxation", era: 0, category: .trade, tier: 0, cost: 8, prereqs: [], effects: e))
        return out
    }

    static func tech(_ index: Int) -> Technology? {
        guard index >= 0, index < technologies.count else { return nil }
        return technologies[index]
    }

    static func eraName(_ era: Int) -> String {
        guard era >= 0, era < eras.count else { return "" }
        return eras[era]
    }
}

/// A flattened row used by the research tree UI (era heading or a pair of cards).
enum ResearchDisplayRow: Identifiable {
    case header(era: Int, shown: Int, total: Int)
    case pair(Int, Int?)

    var id: String {
        switch self {
        case .header(let era, _, _): return "h\(era)"
        case .pair(let a, let b): return "p\(a)_\(b ?? -1)"
        }
    }
}
