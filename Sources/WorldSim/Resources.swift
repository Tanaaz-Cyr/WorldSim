import Foundation
import simd

enum ResourceCategory: String, CaseIterable, Codable {
    case metal
    case energy
    case mineral
    case bio

    var title: String {
        switch self {
        case .metal: return "Metals"
        case .energy: return "Energy & Fuels"
        case .mineral: return "Industrial Minerals"
        case .bio: return "Biological"
        }
    }
}

/// Placeable map resources. Raw values are persisted in place names/session data,
/// so they must remain stable. The declaration order is also the icon-atlas order.
enum ResourceType: String, CaseIterable, Codable, Identifiable {
    case iron
    case copper
    case tin
    case gold
    case silver
    case platinum
    case aluminum
    case lead
    case nickel
    case coal
    case oil
    case naturalGas
    case uranium
    case quarry
    case salt
    case sulfur
    case gems
    case wood
    // Expanded 48-resource catalogue. Appended after the original 18 so every
    // persisted raw value (and icon-atlas slot) of the earlier types is unchanged.
    case zinc
    case cobalt
    case tungsten
    case titanium
    case chromium
    case manganese
    case rareEarths
    case peat
    case oilShale
    case tarSands
    case thorium
    case limestone
    case gypsum
    case clay
    case phosphate
    case potash
    case marble
    case granite
    case slate
    case graphite
    case wheat
    case rice
    case cotton
    case wool
    case rubber
    case spices
    case silk
    case fish
    case coffee
    case sugar

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .iron: return "Iron"
        case .copper: return "Copper"
        case .tin: return "Tin"
        case .gold: return "Gold"
        case .silver: return "Silver"
        case .platinum: return "Platinum"
        case .aluminum: return "Aluminum"
        case .lead: return "Lead"
        case .nickel: return "Nickel"
        case .coal: return "Coal"
        case .oil: return "Oil"
        case .naturalGas: return "Natural Gas"
        case .uranium: return "Uranium"
        case .quarry: return "Quarry Stone"
        case .salt: return "Salt"
        case .sulfur: return "Sulfur"
        case .gems: return "Gems"
        case .wood: return "Wood (Forest)"
        case .zinc: return "Zinc"
        case .cobalt: return "Cobalt"
        case .tungsten: return "Tungsten"
        case .titanium: return "Titanium"
        case .chromium: return "Chromium"
        case .manganese: return "Manganese"
        case .rareEarths: return "Rare Earths"
        case .peat: return "Peat"
        case .oilShale: return "Oil Shale"
        case .tarSands: return "Tar Sands"
        case .thorium: return "Thorium"
        case .limestone: return "Limestone"
        case .gypsum: return "Gypsum"
        case .clay: return "Clay"
        case .phosphate: return "Phosphate"
        case .potash: return "Potash"
        case .marble: return "Marble"
        case .granite: return "Granite"
        case .slate: return "Slate"
        case .graphite: return "Graphite"
        case .wheat: return "Wheat"
        case .rice: return "Rice"
        case .cotton: return "Cotton"
        case .wool: return "Wool"
        case .rubber: return "Rubber"
        case .spices: return "Spices"
        case .silk: return "Silk"
        case .fish: return "Fish"
        case .coffee: return "Coffee"
        case .sugar: return "Sugar"
        }
    }

    var category: ResourceCategory {
        switch self {
        case .iron, .copper, .tin, .gold, .silver, .platinum, .aluminum, .lead, .nickel,
             .zinc, .cobalt, .tungsten, .titanium, .chromium, .manganese, .rareEarths:
            return .metal
        case .coal, .oil, .naturalGas, .uranium, .peat, .oilShale, .tarSands, .thorium:
            return .energy
        case .quarry, .salt, .sulfur, .gems,
             .limestone, .gypsum, .clay, .phosphate, .potash, .marble, .granite, .slate, .graphite:
            return .mineral
        case .wood, .wheat, .rice, .cotton, .wool, .rubber, .spices, .silk, .fish, .coffee, .sugar:
            return .bio
        }
    }

    /// SF Symbol shown beside the resource in the HUD list.
    var symbolName: String {
        switch self {
        case .iron, .copper, .tin, .gold, .silver, .platinum, .aluminum, .lead, .nickel,
             .zinc, .cobalt, .tungsten, .titanium, .chromium, .manganese, .rareEarths:
            return "hexagon.fill"
        case .coal, .oilShale:
            return "cube.fill"
        case .oil, .tarSands:
            return "drop.fill"
        case .naturalGas:
            return "flame.fill"
        case .uranium, .thorium:
            return "atom"
        case .quarry, .limestone, .gypsum, .clay, .phosphate, .potash, .marble, .granite, .slate:
            return "square.stack.3d.up.fill"
        case .salt, .sulfur, .graphite:
            return "diamond.fill"
        case .gems:
            return "sparkles"
        case .wood:
            return "tree.fill"
        case .peat:
            return "leaf.fill"
        case .wheat, .rice, .cotton, .wool, .rubber, .spices, .silk, .coffee, .sugar:
            return "leaf.fill"
        case .fish:
            return "fish.fill"
        }
    }

    /// RGB accent used in the UI for this resource (0...1 sRGB).
    var uiRGB: SIMD3<Float> {
        switch self {
        case .iron: return SIMD3(0.82, 0.44, 0.30)
        case .copper: return SIMD3(0.95, 0.55, 0.28)
        case .tin: return SIMD3(0.75, 0.82, 0.89)
        case .gold: return SIMD3(1.00, 0.79, 0.26)
        case .silver: return SIMD3(0.88, 0.91, 0.95)
        case .platinum: return SIMD3(0.76, 0.90, 1.00)
        case .aluminum: return SIMD3(0.82, 0.85, 0.88)
        case .lead: return SIMD3(0.58, 0.64, 0.80)
        case .nickel: return SIMD3(0.74, 0.80, 0.66)
        case .coal: return SIMD3(0.45, 0.48, 0.55)
        case .oil: return SIMD3(0.58, 0.38, 0.78)
        case .naturalGas: return SIMD3(0.36, 0.74, 1.00)
        case .uranium: return SIMD3(0.62, 0.95, 0.30)
        case .quarry: return SIMD3(0.68, 0.68, 0.66)
        case .salt: return SIMD3(0.96, 0.92, 0.93)
        case .sulfur: return SIMD3(1.00, 0.86, 0.25)
        case .gems: return SIMD3(0.45, 0.90, 1.00)
        case .wood: return SIMD3(0.40, 0.78, 0.40)
        case .zinc: return SIMD3(0.72, 0.78, 0.82)
        case .cobalt: return SIMD3(0.32, 0.48, 0.92)
        case .tungsten: return SIMD3(0.50, 0.50, 0.58)
        case .titanium: return SIMD3(0.78, 0.80, 0.88)
        case .chromium: return SIMD3(0.62, 0.80, 0.78)
        case .manganese: return SIMD3(0.62, 0.42, 0.72)
        case .rareEarths: return SIMD3(0.90, 0.52, 0.86)
        case .peat: return SIMD3(0.48, 0.36, 0.24)
        case .oilShale: return SIMD3(0.46, 0.40, 0.34)
        case .tarSands: return SIMD3(0.24, 0.18, 0.14)
        case .thorium: return SIMD3(0.86, 0.62, 0.96)
        case .limestone: return SIMD3(0.86, 0.84, 0.76)
        case .gypsum: return SIMD3(0.93, 0.91, 0.86)
        case .clay: return SIMD3(0.72, 0.46, 0.34)
        case .phosphate: return SIMD3(0.82, 0.76, 0.58)
        case .potash: return SIMD3(0.86, 0.62, 0.70)
        case .marble: return SIMD3(0.95, 0.94, 0.96)
        case .granite: return SIMD3(0.66, 0.60, 0.62)
        case .slate: return SIMD3(0.38, 0.44, 0.52)
        case .graphite: return SIMD3(0.30, 0.32, 0.36)
        case .wheat: return SIMD3(0.94, 0.78, 0.36)
        case .rice: return SIMD3(0.90, 0.92, 0.82)
        case .cotton: return SIMD3(0.95, 0.95, 0.93)
        case .wool: return SIMD3(0.90, 0.86, 0.78)
        case .rubber: return SIMD3(0.34, 0.32, 0.30)
        case .spices: return SIMD3(0.88, 0.42, 0.22)
        case .silk: return SIMD3(0.84, 0.62, 0.90)
        case .fish: return SIMD3(0.42, 0.72, 0.90)
        case .coffee: return SIMD3(0.56, 0.36, 0.22)
        case .sugar: return SIMD3(0.96, 0.90, 0.94)
        }
    }

    /// Colour of the soft halo rendered around map deposits.
    var glowRGB: SIMD3<Float> {
        switch self {
        case .iron: return SIMD3(1.00, 0.48, 0.28)
        case .copper: return SIMD3(1.00, 0.52, 0.24)
        case .tin: return SIMD3(0.70, 0.82, 0.96)
        case .gold: return SIMD3(1.00, 0.80, 0.22)
        case .silver: return SIMD3(0.86, 0.92, 1.00)
        case .platinum: return SIMD3(0.70, 0.90, 1.00)
        case .aluminum: return SIMD3(0.84, 0.90, 0.96)
        case .lead: return SIMD3(0.55, 0.64, 0.90)
        case .nickel: return SIMD3(0.72, 0.82, 0.62)
        case .coal: return SIMD3(0.42, 0.48, 0.62)
        case .oil: return SIMD3(0.62, 0.36, 0.92)
        case .naturalGas: return SIMD3(0.30, 0.72, 1.00)
        case .uranium: return SIMD3(0.52, 1.00, 0.22)
        case .quarry: return SIMD3(0.76, 0.76, 0.72)
        case .salt: return SIMD3(1.00, 0.92, 0.95)
        case .sulfur: return SIMD3(1.00, 0.86, 0.20)
        case .gems: return SIMD3(0.40, 0.90, 1.00)
        case .wood: return SIMD3(0.36, 0.90, 0.42)
        case .zinc: return SIMD3(0.72, 0.84, 0.96)
        case .cobalt: return SIMD3(0.30, 0.52, 1.00)
        case .tungsten: return SIMD3(0.72, 0.72, 0.90)
        case .titanium: return SIMD3(0.80, 0.86, 1.00)
        case .chromium: return SIMD3(0.55, 0.92, 0.88)
        case .manganese: return SIMD3(0.78, 0.48, 0.95)
        case .rareEarths: return SIMD3(1.00, 0.45, 0.92)
        case .peat: return SIMD3(0.62, 0.48, 0.30)
        case .oilShale: return SIMD3(0.80, 0.55, 0.30)
        case .tarSands: return SIMD3(0.55, 0.35, 0.25)
        case .thorium: return SIMD3(0.82, 0.42, 1.00)
        case .limestone: return SIMD3(0.92, 0.90, 0.80)
        case .gypsum: return SIMD3(1.00, 0.96, 0.88)
        case .clay: return SIMD3(0.86, 0.52, 0.36)
        case .phosphate: return SIMD3(0.95, 0.86, 0.62)
        case .potash: return SIMD3(1.00, 0.66, 0.82)
        case .marble: return SIMD3(1.00, 0.98, 1.00)
        case .granite: return SIMD3(0.82, 0.74, 0.76)
        case .slate: return SIMD3(0.48, 0.58, 0.74)
        case .graphite: return SIMD3(0.45, 0.50, 0.60)
        case .wheat: return SIMD3(1.00, 0.84, 0.36)
        case .rice: return SIMD3(0.86, 1.00, 0.74)
        case .cotton: return SIMD3(1.00, 1.00, 0.96)
        case .wool: return SIMD3(1.00, 0.94, 0.82)
        case .rubber: return SIMD3(0.52, 0.50, 0.44)
        case .spices: return SIMD3(1.00, 0.48, 0.20)
        case .silk: return SIMD3(0.92, 0.64, 1.00)
        case .fish: return SIMD3(0.40, 0.82, 1.00)
        case .coffee: return SIMD3(0.76, 0.46, 0.24)
        case .sugar: return SIMD3(1.00, 0.88, 0.96)
        }
    }

    var glowStrength: Float {
        switch self {
        case .gold, .silver, .platinum: return 0.85
        case .iron, .copper, .tin, .aluminum, .lead, .nickel: return 0.72
        case .uranium: return 1.35
        case .gems: return 1.10
        case .oil: return 0.55
        case .coal: return 0.40
        case .naturalGas: return 1.00
        case .quarry: return 0.50
        case .salt, .sulfur: return 0.60
        case .wood: return 0.78
        case .zinc: return 0.68
        case .cobalt: return 0.90
        case .tungsten: return 0.80
        case .titanium: return 0.80
        case .chromium: return 0.78
        case .manganese: return 0.66
        case .rareEarths: return 1.00
        case .peat: return 0.35
        case .oilShale: return 0.45
        case .tarSands: return 0.42
        case .thorium: return 1.15
        case .limestone: return 0.42
        case .gypsum: return 0.44
        case .clay: return 0.40
        case .phosphate: return 0.45
        case .potash: return 0.48
        case .marble: return 0.50
        case .granite: return 0.40
        case .slate: return 0.38
        case .graphite: return 0.42
        case .wheat: return 0.66
        case .rice: return 0.62
        case .cotton: return 0.60
        case .wool: return 0.58
        case .rubber: return 0.52
        case .spices: return 0.74
        case .silk: return 0.78
        case .fish: return 0.62
        case .coffee: return 0.62
        case .sugar: return 0.60
        }
    }

    // MARK: - Resource economy

    /// Gold value of one unit of the resource on the world market.
    var baseValue: Double {
        switch self {
        case .iron: return 0.9
        case .copper: return 1.6
        case .tin: return 2.2
        case .gold: return 8.0
        case .silver: return 5.0
        case .platinum: return 9.0
        case .aluminum: return 1.8
        case .lead: return 1.0
        case .nickel: return 1.4
        case .coal: return 0.7
        case .oil: return 3.0
        case .naturalGas: return 2.6
        case .uranium: return 6.0
        case .quarry: return 0.6
        case .salt: return 1.2
        case .sulfur: return 1.0
        case .gems: return 7.0
        case .wood: return 0.9
        case .zinc: return 1.2
        case .cobalt: return 4.0
        case .tungsten: return 4.5
        case .titanium: return 3.6
        case .chromium: return 2.2
        case .manganese: return 1.4
        case .rareEarths: return 5.5
        case .peat: return 0.5
        case .oilShale: return 1.8
        case .tarSands: return 1.6
        case .thorium: return 5.5
        case .limestone: return 0.6
        case .gypsum: return 0.7
        case .clay: return 0.5
        case .phosphate: return 1.1
        case .potash: return 1.2
        case .marble: return 2.4
        case .granite: return 1.0
        case .slate: return 0.8
        case .graphite: return 1.8
        case .wheat: return 0.8
        case .rice: return 0.9
        case .cotton: return 1.4
        case .wool: return 1.6
        case .rubber: return 2.6
        case .spices: return 4.2
        case .silk: return 5.0
        case .fish: return 1.2
        case .coffee: return 3.0
        case .sugar: return 1.4
        }
    }

    /// Fixed part of a nation's daily requirement for the resource (units/day).
    var baseDemand: Double {
        switch self {
        case .iron: return 2.0
        case .copper: return 1.0
        case .tin: return 0.7
        case .gold: return 0.8
        case .silver: return 0.8
        case .platinum: return 0.4
        case .aluminum: return 1.0
        case .lead: return 0.8
        case .nickel: return 0.9
        case .coal: return 2.2
        case .oil: return 1.4
        case .naturalGas: return 1.2
        case .uranium: return 0.3
        case .quarry: return 2.0
        case .salt: return 1.2
        case .sulfur: return 0.7
        case .gems: return 0.4
        case .wood: return 2.4
        case .zinc: return 1.0
        case .cobalt: return 0.5
        case .tungsten: return 0.4
        case .titanium: return 0.5
        case .chromium: return 0.7
        case .manganese: return 0.8
        case .rareEarths: return 0.4
        case .peat: return 0.9
        case .oilShale: return 0.8
        case .tarSands: return 0.9
        case .thorium: return 0.25
        case .limestone: return 1.4
        case .gypsum: return 0.9
        case .clay: return 1.2
        case .phosphate: return 0.9
        case .potash: return 0.9
        case .marble: return 0.5
        case .granite: return 0.8
        case .slate: return 0.8
        case .graphite: return 0.6
        case .wheat: return 3.0
        case .rice: return 2.6
        case .cotton: return 1.2
        case .wool: return 1.0
        case .rubber: return 0.8
        case .spices: return 0.6
        case .silk: return 0.5
        case .fish: return 2.0
        case .coffee: return 0.7
        case .sugar: return 1.2
        }
    }

    /// Additional daily requirement per person (units per person per day).
    var demandPerCapita: Double {
        switch self {
        case .iron: return 0.0020
        case .copper: return 0.0008
        case .tin: return 0.0004
        case .gold: return 0.0005
        case .silver: return 0.0005
        case .platinum: return 0.0002
        case .aluminum: return 0.0008
        case .lead: return 0.0004
        case .nickel: return 0.0005
        case .coal: return 0.0020
        case .oil: return 0.0012
        case .naturalGas: return 0.0010
        case .uranium: return 0.00015
        case .quarry: return 0.0016
        case .salt: return 0.0008
        case .sulfur: return 0.0004
        case .gems: return 0.0002
        case .wood: return 0.0022
        case .zinc: return 0.0006
        case .cobalt: return 0.0003
        case .tungsten: return 0.00025
        case .titanium: return 0.0003
        case .chromium: return 0.0004
        case .manganese: return 0.0004
        case .rareEarths: return 0.00025
        case .peat: return 0.0008
        case .oilShale: return 0.0006
        case .tarSands: return 0.0007
        case .thorium: return 0.00012
        case .limestone: return 0.0010
        case .gypsum: return 0.0005
        case .clay: return 0.0008
        case .phosphate: return 0.0005
        case .potash: return 0.0005
        case .marble: return 0.00025
        case .granite: return 0.0004
        case .slate: return 0.0004
        case .graphite: return 0.0004
        case .wheat: return 0.0030
        case .rice: return 0.0026
        case .cotton: return 0.0009
        case .wool: return 0.0007
        case .rubber: return 0.0005
        case .spices: return 0.0004
        case .silk: return 0.0003
        case .fish: return 0.0018
        case .coffee: return 0.0005
        case .sugar: return 0.0009
        }
    }

    /// Earliest era (index into `TechTree.eras`) in which a nation's people can
    /// use this resource: Stone Age 0, Bronze Age 1, Iron Age 2, Classical 3,
    /// Early Medieval 4, High Medieval 5, Renaissance 6, Age of Sail 7,
    /// Enlightenment 8, Industrial 9, Electric 10, Atomic 11, Information 12,
    /// Orbital 13. A nation never mines a resource it cannot yet use.
    var minimumEra: Int {
        switch self {
        // Metals
        case .copper, .tin, .gold, .silver, .lead: return 1
        case .iron: return 2
        case .zinc: return 3
        case .platinum, .aluminum, .nickel, .cobalt, .chromium, .manganese: return 9
        case .tungsten, .titanium, .rareEarths: return 10
        // Energy & fuels
        case .peat: return 0
        case .coal: return 5
        case .oil, .naturalGas, .oilShale, .tarSands: return 9
        case .uranium, .thorium: return 11
        // Industrial minerals
        case .quarry, .clay: return 0
        case .salt: return 0
        case .sulfur, .gems, .limestone, .gypsum: return 1
        case .slate: return 2
        case .marble, .granite: return 3
        case .phosphate, .potash, .graphite: return 9
        // Biological
        case .wood, .wheat, .rice, .wool, .fish: return 0
        case .cotton, .spices, .silk, .sugar: return 1
        case .coffee: return 5
        case .rubber: return 9
        }
    }

    /// True for crops, livestock and fibres produced by farming rather than
    /// mined from a finite deposit. They are not part of the general map-resource
    /// pool: they are daily farming outputs that grow with farming research.
    var isFarmOutput: Bool {
        switch self {
        case .wheat, .rice, .cotton, .wool, .rubber, .spices, .silk, .coffee, .sugar:
            return true
        default:
            return false
        }
    }

    /// True for the fishing output: produced by fishing activity and inexhaustible
    /// (never runs out, not a deposit).
    var isFishingOutput: Bool { self == .fish }

    /// True when deposits of this type can exist in the world's resource pool.
    /// Farmed outputs and fishing are produced by the people, not dug from the map.
    var isDepositable: Bool { !isFarmOutput && !isFishingOutput }

    /// All resource types that may be seeded or placed as map deposits (the general
    /// pool: metals, fuels, minerals and timber).
    static var depositableTypes: [ResourceType] { allCases.filter { $0.isDepositable } }

    /// Base daily farm output (units/day) of a farming resource before agriculture
    /// research and built farms scale it. Zero for non-farmed resources.
    var farmOutputBase: Double {
        switch self {
        case .wheat: return 3.0
        case .rice: return 2.6
        case .cotton: return 1.3
        case .wool: return 1.2
        case .rubber: return 0.8
        case .spices: return 0.6
        case .silk: return 0.6
        case .coffee: return 0.8
        case .sugar: return 1.1
        default: return 0
        }
    }

    var atlasIndex: Int { ResourceType.allCases.firstIndex(of: self) ?? 0 }
}

/// A placed resource on the current world. Concentration is 0.2...1.0 and grows
/// the longer the mouse is held while placing.
///
/// Every deposit holds a finite registered amount of resource: 8,000,000 units
/// at 100 % concentration, scaled by the concentration percentage (1 % = 80,000
/// units). Mining removes units from the deposit until it is exhausted.
struct ResourceDeposit: Codable, Identifiable, Equatable {
    /// Units in a full (100 % concentration) deposit.
    static let baseUnits: Double = 8_000_000

    var id: UUID = UUID()
    var type: ResourceType
    var lat: Double
    var lon: Double
    var concentration: Double
    /// True for deposits distributed automatically from the world seed when the
    /// map was created (they are drawn smaller than hand-placed deposits).
    var auto: Bool? = nil
    /// Units still in the ground. `nil` on an untouched deposit (or one saved
    /// before depletion existed), meaning it holds its full registered amount.
    var remaining: Double? = nil

    /// Amount registered when the deposit is placed: 8,000,000 × concentration
    /// (100 % → 8,000,000; 1 % → 80,000).
    var initialUnits: Double {
        Self.baseUnits * clampd(concentration, 0, 1)
    }

    /// Units currently left to mine (clamped to 0…initialUnits).
    var remainingUnits: Double {
        min(max(remaining ?? initialUnits, 0), initialUnits)
    }

    /// Fraction of the registered amount still in the ground (0…1).
    var depletionFraction: Double {
        let initial = initialUnits
        return initial > 0 ? clampd(remainingUnits / initial, 0, 1) : 0
    }

    /// True when nothing is left to mine.
    var isDepleted: Bool {
        remainingUnits <= 0.0001
    }
}

/// Deterministic world-seed resource distribution.
///
/// When a map is created, its resources are spread across the land from the world
/// seed alone: the same seed (or seed name) always yields the same deposits in
/// the same places. The mix of resource types is modelled on Earth's relative
/// abundance — common industrial staples dominate (iron ore, coal, building
/// stone, wood, aluminium), base metals are moderate, and precious metals, gems
/// and uranium are rare — while each type's positions follow the land: forests
/// carry wood, lowlands and warm drylands carry coal, oil and gas, mountains and
/// uplands carry ores, gems and precious metals, deserts carry salt and sulfur,
/// wet tropics carry bauxite (aluminium), and so on.
enum ResourceGenerator {
    /// Relative share of all general-pool deposits per resource, resembling
    /// Earth's relative mineral and timber abundance. Farmed crops and fishing are
    /// not deposits and are not seeded (they are daily outputs of the people, see
    /// `ResourceType.isFarmOutput` / `isFishingOutput`). Shares are relative
    /// weights; `totalShare` is their sum.
    static let earthShares: [(type: ResourceType, share: Double)] = [
        (.iron, 8.0), (.copper, 4.2), (.tin, 2.0), (.gold, 1.1), (.silver, 1.4),
        (.platinum, 0.5), (.aluminum, 6.5), (.lead, 2.4), (.nickel, 2.6),
        (.coal, 8.0), (.oil, 3.8), (.naturalGas, 3.6), (.uranium, 0.9),
        (.quarry, 5.0), (.salt, 2.6), (.sulfur, 1.4), (.gems, 1.0), (.wood, 7.0),
        (.zinc, 3.0), (.cobalt, 1.0), (.tungsten, 0.9), (.titanium, 1.4),
        (.chromium, 1.4), (.manganese, 1.6), (.rareEarths, 1.0),
        (.peat, 1.4), (.oilShale, 1.2), (.tarSands, 1.0), (.thorium, 0.5),
        (.limestone, 3.0), (.gypsum, 1.6), (.clay, 2.2), (.phosphate, 1.4),
        (.potash, 1.2), (.marble, 0.9), (.granite, 1.8), (.slate, 1.3), (.graphite, 1.0)
    ]
    static let totalShare: Double = earthShares.reduce(0.0) { $0 + $1.share }

    /// How many deposits a seed puts on a world: about one per 8 land cells
    /// (≈ 2,000 on a typical 38 %-land world), clamped to 400…3,200 so a nation's
    /// own territory holds a working set of resources while the full 48-type
    /// catalogue is always represented.
    static func depositCount(terrain: TerrainData) -> Int {
        var land = 0
        for i in 0..<SimConst.N where terrain.gridOcean[i] < 0.5 { land += 1 }
        let base = Double(land) / 8.0
        return max(400, min(3200, Int(base.rounded())))
    }

    /// Deposit counts per type for a given total: every type gets one, and the
    /// remainder is split by the Earth shares using the largest-remainder method
    /// so the final percentages sit as close to the targets as whole deposits allow.
    static func counts(total: Int) -> [ResourceType: Int] {
        var out: [ResourceType: Int] = [:]
        for (t, _) in earthShares { out[t] = 1 }
        let remaining = max(0, total - earthShares.count)
        guard remaining > 0 else { return out }
        var fractions: [(ResourceType, Double)] = []
        var given = 0
        for (t, share) in earthShares {
            let exact = share / totalShare * Double(remaining)
            let base = Int(floor(exact))
            out[t, default: 0] += base
            given += base
            fractions.append((t, exact - Double(base)))
        }
        var left = remaining - given
        for (t, _) in fractions.sorted(by: { $0.1 > $1.1 }) where left > 0 {
            out[t, default: 0] += 1
            left -= 1
        }
        return out
    }

    /// Compact per-biome profile for ore- and rock-like resources.
    private static func mineralBio(_ bio: Biome, _ overrides: (Biome, Double)...) -> Double {
        var alpine = 2.4, boreal = 1.4, temperate = 1.2, desert = 1.3, savanna = 1.1
        var grassland = 1.0, rainforest = 0.8, tundra = 0.9, ice = 0.2
        for (k, v) in overrides {
            switch k {
            case .alpine: alpine = v
            case .borealForest: boreal = v
            case .temperateForest: temperate = v
            case .desert: desert = v
            case .savanna: savanna = v
            case .grassland: grassland = v
            case .rainforest: rainforest = v
            case .tundra: tundra = v
            case .iceCap: ice = v
            default: break
            }
        }
        switch bio {
        case .alpine: return alpine
        case .borealForest: return boreal
        case .temperateForest: return temperate
        case .desert: return desert
        case .savanna: return savanna
        case .grassland: return grassland
        case .rainforest: return rainforest
        case .tundra: return tundra
        case .iceCap: return ice
        default: return 0.6
        }
    }

    /// Compact per-biome profile for cultivated / gathered biological resources.
    private static func bioProfile(_ bio: Biome, _ overrides: (Biome, Double)...) -> Double {
        var rainforest = 0.5, savanna = 1.2, grassland = 1.0, temperate = 1.0, boreal = 0.7
        var tundra = 0.3, desert = 0.3, alpine = 0.4, ice = 0.05
        for (k, v) in overrides {
            switch k {
            case .rainforest: rainforest = v
            case .savanna: savanna = v
            case .grassland: grassland = v
            case .temperateForest: temperate = v
            case .borealForest: boreal = v
            case .tundra: tundra = v
            case .desert: desert = v
            case .alpine: alpine = v
            case .iceCap: ice = v
            default: break
            }
        }
        switch bio {
        case .rainforest: return rainforest
        case .savanna: return savanna
        case .grassland: return grassland
        case .temperateForest: return temperate
        case .borealForest: return boreal
        case .tundra: return tundra
        case .desert: return desert
        case .alpine: return alpine
        case .iceCap: return ice
        default: return 0.3
        }
    }

    /// Relative likelihood of each resource in a biome. Higher means the type is
    /// more typical of that terrain (e.g. wood in forests, oil and gas in warm
    /// lowlands, ores and precious metals in mountains).
    private static func biomeWeight(_ type: ResourceType, _ bio: Biome) -> Double {
        switch type {
        case .wood:
            switch bio {
            case .temperateForest: return 3.2
            case .borealForest: return 3.6
            case .rainforest: return 3.4
            case .savanna: return 1.2
            case .grassland: return 0.6
            case .tundra: return 0.28
            case .alpine: return 0.12
            case .desert: return 0.05
            default: return 0.05
            }
        case .quarry:
            switch bio {
            case .alpine: return 1.3
            case .desert: return 0.9
            case .tundra: return 0.55
            case .borealForest: return 0.85
            default: return 1.0
            }
        case .coal:
            switch bio {
            case .grassland: return 2.2
            case .temperateForest: return 2.0
            case .savanna: return 1.5
            case .borealForest: return 1.8
            case .desert: return 0.5
            case .rainforest: return 0.9
            case .tundra: return 0.4
            case .alpine: return 0.5
            default: return 0.8
            }
        case .oil, .naturalGas:
            switch bio {
            case .savanna: return 2.0
            case .desert: return 1.9
            case .grassland: return 1.6
            case .rainforest: return 1.4
            case .temperateForest: return 1.2
            case .borealForest: return 0.9
            case .tundra: return 0.5
            case .alpine: return 0.2
            case .iceCap: return 0.05
            default: return 0.7
            }
        case .iron:
            switch bio {
            case .alpine: return 2.6
            case .borealForest: return 1.5
            case .tundra: return 0.8
            case .temperateForest: return 1.2
            case .desert: return 1.1
            case .grassland: return 1.0
            case .savanna: return 0.9
            case .rainforest: return 0.7
            default: return 0.7
            }
        case .copper:
            switch bio {
            case .alpine: return 2.4
            case .desert: return 1.6
            case .savanna: return 1.4
            case .grassland: return 1.2
            case .borealForest: return 1.2
            case .temperateForest: return 1.1
            case .rainforest: return 0.8
            case .tundra: return 0.7
            case .iceCap: return 0.25
            default: return 0.7
            }
        case .tin:
            switch bio {
            case .alpine: return 2.2
            case .borealForest: return 1.6
            case .temperateForest: return 1.4
            case .rainforest: return 1.0
            case .grassland: return 1.0
            case .savanna: return 0.9
            case .desert: return 0.8
            case .tundra: return 0.7
            case .iceCap: return 0.2
            default: return 0.6
            }
        case .gold, .silver, .platinum:
            switch bio {
            case .alpine: return 3.2
            case .desert: return 1.6
            case .borealForest: return 1.4
            case .savanna: return 1.3
            case .temperateForest: return 1.2
            case .grassland: return 0.9
            case .tundra: return 0.9
            case .rainforest: return 0.8
            case .iceCap: return 0.25
            default: return 0.6
            }
        case .aluminum:
            switch bio {
            case .rainforest: return 3.2
            case .savanna: return 2.4
            case .temperateForest: return 1.4
            case .grassland: return 1.0
            case .desert: return 0.8
            case .borealForest: return 0.6
            case .tundra: return 0.4
            case .alpine: return 0.4
            case .iceCap: return 0.1
            default: return 0.6
            }
        case .lead:
            switch bio {
            case .alpine: return 2.2
            case .borealForest: return 1.4
            case .temperateForest: return 1.4
            case .grassland: return 1.2
            case .desert: return 1.2
            case .savanna: return 1.0
            case .rainforest: return 0.8
            case .tundra: return 0.7
            case .iceCap: return 0.2
            default: return 0.6
            }
        case .nickel:
            switch bio {
            case .alpine: return 2.2
            case .borealForest: return 1.8
            case .tundra: return 1.2
            case .temperateForest: return 1.2
            case .grassland: return 1.0
            case .desert: return 1.0
            case .savanna: return 0.8
            case .rainforest: return 0.9
            default: return 0.6
            }
        case .uranium:
            switch bio {
            case .alpine: return 2.0
            case .desert: return 2.0
            case .savanna: return 1.5
            case .borealForest: return 1.4
            case .grassland: return 1.4
            case .temperateForest: return 1.0
            case .tundra: return 1.0
            case .rainforest: return 0.6
            case .iceCap: return 0.2
            default: return 0.6
            }
        case .salt:
            switch bio {
            case .desert: return 3.2
            case .savanna: return 1.8
            case .grassland: return 1.2
            case .alpine: return 1.2
            case .temperateForest: return 0.8
            case .tundra: return 0.8
            case .borealForest: return 0.7
            case .rainforest: return 0.3
            case .iceCap: return 0.2
            default: return 0.6
            }
        case .sulfur:
            switch bio {
            case .alpine: return 2.4
            case .desert: return 2.2
            case .savanna: return 1.6
            case .grassland: return 1.2
            case .temperateForest: return 1.0
            case .borealForest: return 0.9
            case .tundra: return 0.8
            case .rainforest: return 0.8
            case .iceCap: return 0.15
            default: return 0.6
            }
        case .gems:
            switch bio {
            case .alpine: return 2.8
            case .desert: return 1.5
            case .savanna: return 1.2
            case .borealForest: return 1.2
            case .rainforest: return 1.2
            case .temperateForest: return 1.0
            case .grassland: return 0.9
            case .tundra: return 0.8
            case .iceCap: return 0.15
            default: return 0.6
            }
        // ── Expanded catalogue ──
        case .zinc: return mineralBio(bio, (.alpine, 2.2), (.desert, 1.5))
        case .cobalt: return mineralBio(bio, (.alpine, 2.6), (.desert, 1.7))
        case .tungsten: return mineralBio(bio, (.alpine, 2.8), (.borealForest, 1.5))
        case .titanium: return mineralBio(bio, (.alpine, 2.0), (.savanna, 1.8), (.desert, 1.8), (.rainforest, 0.8))
        case .chromium: return mineralBio(bio, (.alpine, 2.6), (.desert, 1.4))
        case .manganese: return mineralBio(bio, (.alpine, 2.0), (.grassland, 1.4))
        case .rareEarths: return mineralBio(bio, (.alpine, 1.8), (.desert, 2.2), (.savanna, 1.5))
        case .peat, .oilShale, .tarSands:
            switch bio {
            case .savanna: return 2.0
            case .grassland: return 1.8
            case .temperateForest: return 1.6
            case .borealForest: return 1.6
            case .tundra: return 1.6
            case .desert: return 1.2
            case .rainforest: return 1.2
            case .alpine: return 0.3
            case .iceCap: return 0.1
            default: return 0.6
            }
        case .thorium:
            switch bio {
            case .alpine: return 2.0
            case .desert: return 2.0
            case .savanna: return 1.6
            case .grassland: return 1.4
            case .borealForest: return 1.3
            case .tundra: return 1.0
            case .temperateForest: return 1.0
            case .rainforest: return 0.6
            case .iceCap: return 0.2
            default: return 0.6
            }
        case .limestone: return mineralBio(bio, (.alpine, 1.4), (.desert, 1.6), (.grassland, 1.3), (.savanna, 1.2))
        case .gypsum: return mineralBio(bio, (.alpine, 1.2), (.desert, 2.6), (.grassland, 1.1), (.savanna, 1.4))
        case .clay: return mineralBio(bio, (.alpine, 0.9), (.desert, 0.8), (.grassland, 1.8), (.temperateForest, 1.5), (.rainforest, 1.4), (.savanna, 1.4))
        case .phosphate: return mineralBio(bio, (.alpine, 1.2), (.desert, 1.6), (.savanna, 1.5), (.temperateForest, 1.1))
        case .potash: return mineralBio(bio, (.alpine, 0.8), (.desert, 2.2), (.savanna, 1.6), (.grassland, 1.3), (.borealForest, 1.2))
        case .marble: return mineralBio(bio, (.alpine, 2.4), (.desert, 1.2), (.temperateForest, 1.2))
        case .granite: return mineralBio(bio, (.alpine, 2.2), (.borealForest, 1.5), (.temperateForest, 1.2))
        case .slate: return mineralBio(bio, (.alpine, 2.2), (.borealForest, 1.5), (.temperateForest, 1.3), (.desert, 0.9))
        case .graphite: return mineralBio(bio, (.alpine, 2.0), (.borealForest, 1.4), (.temperateForest, 1.3), (.tundra, 1.2))
        case .wheat: return bioProfile(bio, (.savanna, 1.4), (.grassland, 2.8), (.temperateForest, 1.6), (.borealForest, 0.8), (.tundra, 0.5), (.desert, 0.3), (.alpine, 0.3), (.rainforest, 0.5))
        case .rice: return bioProfile(bio, (.rainforest, 2.4), (.savanna, 2.0), (.grassland, 1.6), (.temperateForest, 1.6), (.borealForest, 0.4), (.tundra, 0.2), (.desert, 0.2), (.alpine, 0.3), (.iceCap, 0.02))
        case .cotton: return bioProfile(bio, (.rainforest, 1.0), (.savanna, 2.4), (.grassland, 1.8), (.temperateForest, 1.4), (.borealForest, 0.6), (.tundra, 0.2), (.desert, 1.4), (.alpine, 0.2), (.iceCap, 0.02))
        case .wool: return bioProfile(bio, (.rainforest, 0.4), (.savanna, 1.6), (.grassland, 2.4), (.temperateForest, 1.2), (.borealForest, 1.0), (.tundra, 1.4), (.desert, 1.0), (.alpine, 1.5))
        case .rubber: return bioProfile(bio, (.rainforest, 3.4), (.savanna, 2.0), (.grassland, 0.6), (.temperateForest, 0.8), (.borealForest, 0.2), (.tundra, 0.1), (.desert, 0.1), (.alpine, 0.1), (.iceCap, 0.0))
        case .spices: return bioProfile(bio, (.rainforest, 2.6), (.savanna, 2.0), (.grassland, 0.9), (.temperateForest, 1.0), (.borealForest, 0.4), (.tundra, 0.2), (.desert, 0.5), (.alpine, 0.5), (.iceCap, 0.02))
        case .silk: return bioProfile(bio, (.rainforest, 1.4), (.savanna, 1.5), (.grassland, 1.4), (.temperateForest, 2.0), (.borealForest, 0.8), (.tundra, 0.3), (.desert, 0.6), (.alpine, 0.5), (.iceCap, 0.02))
        case .fish: return 1.0
        case .coffee: return bioProfile(bio, (.rainforest, 2.6), (.savanna, 2.0), (.grassland, 0.8), (.temperateForest, 1.0), (.borealForest, 0.3), (.tundra, 0.1), (.desert, 0.3), (.alpine, 0.8), (.iceCap, 0.0))
        case .sugar: return bioProfile(bio, (.rainforest, 2.6), (.savanna, 2.2), (.grassland, 1.4), (.temperateForest, 1.0), (.borealForest, 0.3), (.tundra, 0.1), (.desert, 0.4), (.alpine, 0.2), (.iceCap, 0.0))
        }
    }

    /// Overall suitability of a land cell for a resource, combining biome,
    /// elevation (uplands favour ores and precious stones; lowlands favour coal,
    /// oil and gas) and latitude (boreal forests favour wood and nickel).
    private static func weight(_ type: ResourceType, terrain: TerrainData, cell: Int) -> Double {
        let bio = Biome(rawValue: terrain.gridBiome[cell]) ?? .ocean
        // No deposits on open ocean, sea ice or the polar ice sheets (as on Earth,
        // where the ice covers any bedrock wealth).
        if bio == .ocean || bio == .seaIce || bio == .iceCap { return 0 }
        let elev = Double(max(0, terrain.gridElevation[cell]))
        let b = biomeWeight(type, bio)
        switch type {
        case .iron, .copper, .tin, .lead, .gold, .silver, .platinum, .gems,
             .zinc, .cobalt, .tungsten, .titanium, .chromium, .manganese, .rareEarths:
            return b * (0.55 + 1.5 * elev)          // upland ores
        case .nickel, .sulfur, .uranium, .thorium:
            return b * (0.7 + 1.0 * elev)
        case .coal, .oil, .naturalGas, .peat, .oilShale, .tarSands:
            return b * (1.35 - 0.8 * min(elev, 0.8)) // sedimentary lowlands
        case .fish:
            // Fish concentrate along coasts and around inland seas.
            let r = cell / SimConst.W, c = cell % SimConst.W
            var sea = 0
            for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)] {
                let rr = r + dr
                if rr < 0 || rr >= SimConst.H { continue }
                let cc = ((c + dc) % SimConst.W + SimConst.W) % SimConst.W
                if terrain.gridOcean[rr * SimConst.W + cc] > 0.5 { sea += 1 }
            }
            return b * (0.20 + 0.45 * Double(sea))
        default:
            return b
        }
    }

    /// Generates the seed's resource deposits. Deterministic: identical seed and
    /// terrain always give the identical list (same types, cells, concentrations).
    static func generate(seed: UInt64, terrain: TerrainData) -> [ResourceDeposit] {
        var rng = SplitMix64(seed: seed ^ 0x5245_534F_5552_4345)   // "RESOURC" salt
        let total = depositCount(terrain: terrain)
        let countByType = counts(total: total)

        // All land cells with at least one suitable resource weight.
        var landCells: [Int32] = []
        landCells.reserveCapacity(8192)
        for i in 0..<SimConst.N {
            if terrain.gridOcean[i] < 0.5 { landCells.append(Int32(i)) }
        }

        // Mixed placement order (seeded shuffle) so no type is grouped by time.
        var order: [ResourceType] = []
        order.reserveCapacity(total)
        for (t, _) in earthShares {
            order.append(contentsOf: Array(repeating: t, count: countByType[t] ?? 0))
        }
        if order.count > 1 {
            for i in stride(from: order.count - 1, through: 1, by: -1) {
                let j = Int(rng.next() % UInt64(i + 1))
                order.swapAt(i, j)
            }
        }

        let H = SimConst.H, W = SimConst.W
        var used = Set<Int>()
        var deposits: [ResourceDeposit] = []
        deposits.reserveCapacity(order.count)
        // Terrain suitability of every land cell per resource type, computed once
        // (48 types × land cells) instead of once per deposit.
        var weightCache: [ResourceType: [Double]] = [:]
        for type in order where weightCache[type] == nil {
            var weights = [Double](repeating: 0, count: landCells.count)
            for (k, c) in landCells.enumerated() {
                weights[k] = weight(type, terrain: terrain, cell: Int(c))
            }
            weightCache[type] = weights
        }
        for type in order {
            // Weighted pick among unused land cells suited to this resource.
            guard let weights = weightCache[type] else { continue }
            var totalW = 0.0
            for k in 0..<landCells.count {
                let w = weights[k]
                if w > 0 && !used.contains(Int(landCells[k])) { totalW += w }
            }
            guard totalW > 0 else { continue }
            // Draw until a cell is chosen (skipping already-used cells is already
            // handled through zero weight, so a single draw works).
            var r = rng.nextDouble() * totalW
            var chosenK = 0
            for k in 0..<landCells.count {
                let w = weights[k]
                if w <= 0 || used.contains(Int(landCells[k])) { continue }
                r -= w
                if r <= 0 { chosenK = k; break }
                chosenK = k
            }
            let cell = Int(landCells[chosenK])
            used.insert(cell)
            let r0 = cell / W, c0 = cell % W
            let lat = 90.0 - (Double(r0) + 0.5) * 180.0 / Double(H)
            let lon = -180.0 + (Double(c0) + 0.5) * 360.0 / Double(W)
            let conc = (0.30 + 0.65 * pow(rng.nextDouble(), 0.85) * 100).rounded() / 100
            let registered = min(1.0, max(0.2, conc))
            deposits.append(ResourceDeposit(
                type: type, lat: lat, lon: lon, concentration: registered, auto: true,
                remaining: ResourceDeposit.baseUnits * registered
            ))
        }
        // Stable order for saves and UI: by resource type, then latitude/longitude.
        let rank: [ResourceType: Int] = Dictionary(uniqueKeysWithValues: ResourceType.allCases.enumerated().map { ($1, $0) })
        deposits.sort {
            let ra = rank[$0.type] ?? 0, rb = rank[$1.type] ?? 0
            if ra != rb { return ra < rb }
            if $0.lat != $1.lat { return $0.lat < $1.lat }
            return $0.lon < $1.lon
        }
        return deposits
    }
}
