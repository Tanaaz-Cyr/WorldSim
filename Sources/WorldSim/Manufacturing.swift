import Foundation

/// One craftable/manufacturable item in the world catalogue. The catalogue is
/// generated deterministically from the technology tree (about 2,500 items):
/// every technology unlocks 4–5 items whose era/category follow that technology,
/// from Stone Age clothing to Orbital Age AI systems.
struct ManufacturedItem {
    let index: Int
    let name: String
    let category: String
    /// Product line: category × slot. Each newer item in the same line supersedes
    /// the older one once it enters production.
    let line: Int
    let era: Int
    let techIndex: Int
    /// Small research time (simulated days) needed to learn the item once its
    /// technology is known.
    let researchDays: Double
    /// Base production cost (gold per unit) before local resource and experience
    /// effects.
    let baseCost: Double
    /// Base daily output at reference labour (before population/experience scaling).
    let baseOutput: Double
    let input1: ResourceType
    let input1Qty: Double
    let input2: ResourceType?
    let input2Qty: Double
    /// Daily internal demand per person.
    let demandPerCapita: Double

    var inputs: [(ResourceType, Double)] {
        if let second = input2 { return [(input1, input1Qty), (second, input2Qty)] }
        return [(input1, input1Qty)]
    }
    var inputSummary: String {
        inputs.map { "\($0.0.displayName) \(String(format: "%.2f", $0.1))" }.joined(separator: " + ")
    }
}

/// Per-nation state of one manufactured item (persisted with the nation).
struct ManufacturedItemState: Codable {
    /// Days of item research left before production starts (0 = in production).
    var researchLeft: Double = 0
    /// Cumulative manufacturing experience.
    var experience: Double = 0
    /// Manufacturing experience level derived from experience (0…100).
    var level: Int = 0
    /// Units/day produced.
    var produced: Double = 0
    /// Units/day used at home.
    var internalUse: Double = 0
    /// Units/day available for export after home use.
    var surplus: Double = 0
    /// Units/day actually exported.
    var exported: Double = 0
    /// Production cost (gold/unit) last computed.
    var cost: Double = 0
    /// Export asking price (gold/unit).
    var exportPrice: Double = 0
}

/// Per-nation manufacturing trade summary row for the UI.
struct NationManufacturingSummary {
    var unlocked: Int = 0
    var inProduction: Int = 0
    var researching: Int = 0
    var averageLevel: Double = 0
    var totalSurplus: Double = 0
    var exportedUnits: Double = 0
    var importedUnits: Double = 0
    var exportValue: Double = 0
    var importValue: Double = 0
    var topItems: [(name: String, level: Int, surplus: Double, price: Double)] = []
}

enum ManufacturingCatalog {
    static let items: [ManufacturedItem] = buildCatalog()
    static let count = items.count
    /// Item indices unlocked by each technology index.
    static let itemsByTech: [[Int]] = buildByTech()

    private static func buildByTech() -> [[Int]] {
        var out = [[Int]](repeating: [], count: TechTree.count)
        for it in items where it.techIndex >= 0 && it.techIndex < out.count {
            out[it.techIndex].append(it.index)
        }
        return out
    }

    private static let stageQuality = ["Early", "Classical", "Fine", "Industrial", "Advanced"]
    private static let variantMark = ["I", "II", "III", "IV", "V"]

    /// Product nouns per discipline, in five technology stages (Stone, Medieval,
    /// Early Modern, Industrial, Information/Orbital). Stage 0 includes clothing
    /// and basic farm/craft goods; stage 4 includes AI and orbital systems.
    private static let nounPools: [TechCategory: [[String]]] = [
        .agriculture: [
            ["Wool Tunic", "Linen Cloak", "Leather Boots", "Woven Shawl", "Hemp Rope", "Farming Hoe"],
            ["Dyed Robe", "Felt Hat", "Plough Share", "Seed Basket", "Wool Blanket", "Cider Press"],
            ["Cotton Shirt", "Silk Waistcoat", "Irrigation Mill", "Crop Sickle", "Herbal Soap", "Cheese Wheel"],
            ["Denim Jacket", "Tailored Suit", "Seed Drill", "Fertilizer Sack", "Steam Thresher", "Canning Jar"],
            ["Hydroponic Tray", "Gene-Edited Seed", "Robotic Harvester", "Vertical Farm Module", "Precision Drone", "Lab-Grown Fibre"]
        ],
        .construction: [
            ["Mud Brick", "Timber Beam", "Thatch Panel", "Wattle Fence", "Stone Axe", "Clay Tile"],
            ["Keystone Arch", "Fired Brick", "Lime Mortar", "Wooden Scaffold", "Iron Nail", "Glass Pane"],
            ["Limestone Block", "Oak Beam", "Slate Roof", "Brass Hinge", "Mosaic Tile", "Cast Iron Grate"],
            ["Steel Girder", "Concrete Slab", "Prefab Wall", "Reinforced Bar", "Glass Curtain", "Steam Crane"],
            ["Smart Building Panel", "Carbon Fibre Beam", "Modular Habitat", "Skyscraper Core", "Geodesic Dome", "Arcological Frame"]
        ],
        .metallurgy: [
            ["Copper Ingot", "Bronze Tool", "Tin Wire", "Gold Ring", "Silver Pin", "Iron Bloom"],
            ["Bronze Idol", "Forged Sword Blank", "Iron Horseshoe", "Crucible Pot", "Steel Blade", "Charcoal Brick"],
            ["Blast Furnace Lining", "Cast Steel Anvil", "Rifled Tube", "Brass Compass", "Iron Chain", "Silver Vessel"],
            ["Steel Plate", "Alloy Bar", "Bessemer Charge", "Chrome Fitting", "Nickel Spring", "Machine Bearing"],
            ["Titanium Part", "Carbon Nanotube Weave", "Graphene Sheet", "Rare-Earth Magnet", "Tungsten Carbide Bit", "Superalloy Turbine Blade"]
        ],
        .military: [
            ["Stone Spearhead", "Hide Shield", "Flint Dagger", "Sling Stone", "Leather Armour", "War Drum"],
            ["Bronze Spear", "Chariot Wheel", "Scale Cuirass", "Horn Helmet", "Iron Arrowhead", "Siege Ladder"],
            ["Crossbow Bolt", "Plate Greave", "Cannon Ball", "Powder Horn", "Pike Head", "Flintlock Lock"],
            ["Rifled Musket", "Field Gun", "Shrapnel Shell", "Bayonet", "Officer's Sabre", "Armoured Plate"],
            ["Autonomous Drone", "Guided Missile", "Orbital Defense Grid", "Exosuit Frame", "Laser Rifle", "Cyber Shield"]
        ],
        .science: [
            ["Clay Tablet", "Counting Bead", "Star Chart", "Bone Abacus", "Papyrus Scroll", "Ink Cake"],
            ["Papyrus Codex", "Bronze Astrolabe", "Glass Lens", "Water Clock", "Wax Tablet", "Scholar's Pen"],
            ["Printed Book", "Brass Microscope", "Glass Prism", "Mercator Chart", "Vernier Scale", "Ink Press"],
            ["Telegraph Key", "Vacuum Tube", "Slide Rule", "Punch Card", "Film Reel", "X-Ray Tube"],
            ["Microprocessor", "Quantum Computer", "Large Language Model", "Neural Network Chip", "AI Assistant Module", "Machine Vision Unit"]
        ],
        .trade: [
            ["Salt Bar", "Shell Coin", "Market Basket", "Leather Pouch", "Barter Token", "Woven Cloth"],
            ["Minted Coin", "Bronze Scale", "Wax Seal", "Ledger Scroll", "Trade Flag", "Glass Weight"],
            ["Bank Note", "Double-Entry Ledger", "Bill of Exchange", "Insurance Policy", "Stock Share", "Brass Scale"],
            ["Telegraph Order", "Railway Ticket", "Cheque Book", "Cash Register", "Cargo Manifest", "Credit Note"],
            ["Digital Wallet", "Payment Gateway Node", "Automated Trader", "Global Clearing Ledger", "Smart Contract Token", "AI Market Model"]
        ],
        .medicine: [
            ["Herbal Poultice", "Bone Splint", "Clay Cup", "Willow Bark Remedy", "Bandage Roll", "Honey Salve"],
            ["Bronze Scalpel", "Surgical Thread", "Herbal Tincture", "Glass Vial", "Anatomy Chart", "Quarantine Flag"],
            ["Pewter Syringe", "Smallpox Vaccine", "Field Dressing", "Forceps", "Spectacles", "Opium Tincture"],
            ["Antiseptic Bottle", "X-Ray Plate", "Stethoscope", "Surgical Mask", "Streptomycin Vial", "Hospital Bed"],
            ["Genomic Therapy Kit", "MRI Scanner", "Artificial Heart Valve", "mRNA Vaccine", "Surgical Robot", "Nanomedicine Capsule"]
        ],
        .transport: [
            ["Wooden Wheel", "Sledge Runner", "Canoe Paddle", "Pack Saddle", "Hand Cart", "River Raft"],
            ["Spoked Wheel", "Horse Cart", "Lug Sail", "Steering Oar", "Mule Harness", "Stone Bridge"],
            ["Caravel Hull", "Sextant", "Compass Rose", "Stagecoach", "Turnpike Toll Gate", "Dry Dock Slip"],
            ["Steam Locomotive", "Railway Wagon", "Steam Bicycle", "Motor Car", "Aeroplane Wing", "Tram Rail"],
            ["Maglev Pod", "Jet Engine Fan", "Rocket Booster", "Autonomous Vehicle", "Orbital Shuttle", "Hyperloop Capsule"]
        ],
        .industry: [
            ["Charcoal Kiln", "Clay Crucible", "Stone Hand Mill", "Loom Weight", "Bellows", "Potter's Wheel"],
            ["Water Wheel", "Bloomery Tuyere", "Spinning Wheel", "Windmill Sail", "Iron Pump", "Coal Basket"],
            ["Gear Train", "Spinning Jenny", "Steam Boiler", "Blast Bellows", "Safety Valve", "Coke Oven"],
            ["Steam Engine", "Dynamo", "Battery Cell", "Generator Coil", "Assembly Line Belt", "Oil Derrick"],
            ["Fusion Reactor Liner", "Solar Panel", "Solid-State Battery", "Robotic Assembly Arm", "Autonomous Grid Controller", "AI Fabrication Cell"]
        ],
        .governance: [
            ["Tally Stick", "Clay Seal", "Temple Banner", "Crown Circlet", "Stone Law Stela", "Council Drum"],
            ["Brass Sceptre", "Law Scroll", "Royal Signet", "Tax Ledger", "Charter Seal", "Ceremonial Robe"],
            ["Printed Charter", "Court Ledger", "Diplomatic Passport", "State Seal", "Census Register", "Guild Certificate"],
            ["Constitution Print", "Civil Service Badge", "Postage Stamp", "Typewriter", "Public School Slate", "Archival Cabinet"],
            ["Digital ID Token", "AI Governance Suite", "Autonomous Agent Oversight", "Smart Citizenship Card", "Global Assembly Protocol", "Orbital Census Node"]
        ]
    ]

    private static func stage(forEra era: Int) -> Int {
        if era <= 2 { return 0 }
        if era <= 5 { return 1 }
        if era <= 8 { return 2 }
        if era <= 10 { return 3 }
        return 4
    }

    private static func pickInputs(category: TechCategory, era: Int, index: Int) -> (ResourceType, Double, ResourceType?, Double) {
        let st = stage(forEra: era)
        // Candidate input pairs by discipline and stage; resource era compatibility
        // is fixed up below so Stone Age goods never demand iron.
        let pairs: [[(ResourceType, ResourceType?)]] = [
            // stage 0
            [(.wood, .wool), (.clay, .wheat), (.quarry, .wood), (.copper, .wood), (.clay, .quarry)],
            // stage 1
            [(.iron, .coal), (.limestone, .wood), (.iron, .wool), (.coal, .copper), (.iron, .quarry)],
            // stage 2
            [(.iron, .coal), (.limestone, .silver), (.iron, .oil), (.graphite, .copper), (.wool, .iron)],
            // stage 3
            [(.nickel, .coal), (.aluminum, .oil), (.copper, .naturalGas), (.iron, .graphite), (.chromium, .coal)],
            // stage 4
            [(.rareEarths, .aluminum), (.titanium, .graphite), (.thorium, .copper), (.uranium, .naturalGas), (.titanium, .rareEarths)]
        ]
        let chosen = pairs[st][(category.rawValue + index) % pairs[st].count]
        var r1 = chosen.0, r2 = chosen.1
        if r1.minimumEra > era { r1 = era <= 1 ? .wood : (era <= 4 ? .iron : .copper) }
        if let s = r2, s.minimumEra > era { r2 = era <= 1 ? .clay : (era <= 4 ? .coal : .iron) }
        // Small input quantities per unit: the whole 2,500-item manufacturing
        // sector competes for the same resource output, so inputs are scaled to
        // sit alongside the resource economy.
        let q1 = 0.010 + 0.004 * Double((index + era) % 4) + 0.002 * Double(st)
        let q2 = 0.005 + 0.002 * Double((index + 1) % 3) + 0.0015 * Double(st)
        return (r1, q1, r2, q2)
    }

    private static func buildCatalog() -> [ManufacturedItem] {
        var out: [ManufacturedItem] = []
        out.reserveCapacity(2500)
        var usedNames = Set<String>()
        for tech in TechTree.technologies {
            let count = tech.index == TechTree.taxation ? 0 : tech.index < 260 ? 5 : 4
            let cat = tech.category
            let st = stage(forEra: tech.era)
            let pool = nounPools[cat]?[st] ?? ["Crafted Good"]
            for ordinal in 0..<count {
                let noun = pool[(ordinal + tech.tier + tech.era) % pool.count]
                let quality = stageQuality[st]
                var name = "\(quality) \(noun) \(variantMark[ordinal % variantMark.count])"
                if usedNames.contains(name) {
                    name = "\(quality) \(noun) \(variantMark[ordinal % variantMark.count]) \(tech.tier + 1)"
                    if usedNames.contains(name) { name += " \(tech.era + 1)" }
                    var k = 2
                    while usedNames.contains(name) { name = "\(quality) \(noun) \(variantMark[ordinal % variantMark.count]) \(k)"; k += 1 }
                }
                usedNames.insert(name)
                let index = out.count
                let inp = pickInputs(category: cat, era: tech.era, index: index)
                let researchDays = 0.35 + Double((index * 7) % 9) * 0.10 + Double(tech.era) * 0.025
                let baseCost = 1.1 + Double(tech.era) * 1.7 + Double(cat.rawValue) * 0.22 + Double(tech.tier) * 0.25
                let baseOutput = 1.3 + 0.40 * Double(st) + 0.22 * Double(ordinal)
                let demandPerCapita = 0.00025 + 0.00010 * Double(st) + 0.00002 * Double(ordinal)
                out.append(ManufacturedItem(
                    index: index, name: name, category: cat.title, line: cat.rawValue * 5 + min(ordinal, 4), era: tech.era,
                    techIndex: tech.index, researchDays: researchDays,
                    baseCost: baseCost, baseOutput: baseOutput,
                    input1: inp.0, input1Qty: inp.1, input2: inp.2, input2Qty: inp.3,
                    demandPerCapita: demandPerCapita
                ))
            }
        }
        return out
    }
}
