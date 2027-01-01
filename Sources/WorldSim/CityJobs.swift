import Foundation
import simd

/// What people do for a living. Every grown-up of a settlement has one of these.
enum CityTrade: Int, CaseIterable, Codable {
    case hunter, gatherer, fisher, farmer, herder, woodcutter
    case knapper, tanner, basketMaker, potter, weaver, dyer, miller, baker, cook, washer, waterCarrier
    case smith, carpenter, mason, builder, cobbler, printer
    case trader, porter, scribe, priest, healer, guardian, entertainer, sweeper, boatman
    case factoryHand, mechanic, driver, shopkeeper, teacher, clerk, police, courier, gardener, technician, scientist

    /// The name of the job in an age. `crop` is what the fields mostly grow.
    func title(era e: Int, crop: String? = nil) -> String {
        switch self {
        case .hunter: return e >= 10 ? "Gamekeeper" : "Hunter"
        case .gatherer: return e == 0 ? "Gatherer" : "Forager"
        case .fisher: return "Fisher"
        case .farmer: switch crop ?? "" {
            case "Rice": return "Rice farmer"; case "Grapes": return "Vine grower"; case "Olives": return "Olive grower"; case "Figs", "Dates", "Bananas": return "Orchard keeper"; case "Vegetables", "Peas", "Lentils", "Chickpeas", "Turnips": return e >= 10 ? "Vegetable farmer" : "Gardener of the fields"
            case "Flax": return "Flax farmer"; case "Sugarcane": return "Cane cutter"; default: return e >= 10 ? "Farmer" : "Field farmer" }
        case .herder: return e == 0 ? "Herder" : e >= 10 ? "Livestock farmer" : "Shepherd"
        case .woodcutter: return e >= 10 ? "Forester" : "Woodcutter"
        case .knapper: return "Flint knapper"
        case .tanner: return e == 0 ? "Hide worker" : "Tanner"
        case .basketMaker: return "Basket maker"
        case .potter: return "Potter"
        case .weaver: return e >= 9 ? "Textile worker" : "Weaver"
        case .dyer: return "Dyer"
        case .miller: return e <= 3 ? "Grain grinder" : "Miller"
        case .baker: return "Baker"
        case .cook: return "Cook"
        case .washer: return "Washer"
        case .waterCarrier: return "Water carrier"
        case .smith: return e == 1 ? "Bronze smith" : e >= 10 ? "Metalworker" : "Blacksmith"
        case .carpenter: return e == 0 ? "Wood carver" : "Carpenter"
        case .mason: return e >= 9 ? "Bricklayer" : "Stonemason"
        case .builder: return e == 0 ? "Hut builder" : "Builder"
        case .cobbler: return e <= 2 ? "Leather worker" : "Cobbler"
        case .printer: return "Printer"
        case .trader: return e == 0 ? "Barterer" : e >= 9 ? "Market trader" : "Merchant"
        case .porter: return e >= 10 ? "Warehouse worker" : "Porter"
        case .scribe: return e >= 6 ? "Notary" : "Scribe"
        case .priest: return e == 0 ? "Shaman" : e <= 3 ? "Temple priest" : "Cleric"
        case .healer: return e <= 5 ? "Healer" : e >= 9 ? "Nurse" : "Physician"
        case .guardian: return e == 0 ? "Lookout" : e >= 9 ? "Security guard" : "Watchman"
        case .entertainer: return e >= 9 ? "Musician" : "Storyteller"
        case .sweeper: return "Street sweeper"
        case .boatman: return e >= 9 ? "Docker" : "Boatman"
        case .factoryHand: return "Factory worker"
        case .mechanic: return "Mechanic"
        case .driver: return e >= 9 ? "Driver" : "Carter"
        case .shopkeeper: return "Shopkeeper"
        case .teacher: return "Teacher"
        case .clerk: return e >= 11 ? "Office worker" : "Clerk"
        case .police: return "Police officer"
        case .courier: return e >= 9 ? "Courier" : "Messenger"
        case .gardener: return "Gardener"
        case .technician: return e >= 12 ? "Network technician" : "Electrician"
        case .scientist: return "Scientist"
        }
    }
    /// Who can be out working in the dark.
    var nightly: Bool { [.guardian, .police].contains(self) }
}

/// What someone is doing at one moment: the motion, and what is in the hands.
struct CityAct { var clip: String; var tool: CityTool? = nil; var load: CityTool? = nil; var color = SIMD3<Float>(0.40, 0.34, 0.25); var doing = "" }

enum CityJobs {
    /// How the working people of a settlement are divided, largest trade first. Shares add up to 1.
    static func census(layout l: CityMapLayout, era e: Int, population pop: Double) -> [(trade: CityTrade, share: Float)] {
        var w: [CityTrade: Float] = [:]; func add(_ t: CityTrade, _ x: Float) { if x > 0 { w[t, default: 0] += x } }
        let town = Float(min(1, max(0, (log10(max(pop, 30)) - 2.4) / 1.6))), water = l.waterKind > 0, dry = [Biome.desert, .tundra, .iceCap, .savanna, .alpine].contains(l.biome), woods = [Biome.temperateForest, .borealForest, .rainforest].contains(l.biome), farms = l.farming && !l.farms.isEmpty
        // The land first: the older the age, the more hands it takes to feed everyone.
        let land = [Float(0.62), 0.60, 0.56, 0.52, 0.62, 0.56, 0.50, 0.46, 0.40, 0.28, 0.15, 0.07, 0.035, 0.025][e] * (e == 0 ? 1 : 1.25 - 0.85 * town) * (farms || !l.farming || e == 0 ? 1 : 0.35)      // a town without fields of its own buys its food
        if e == 0 {
            add(.hunter, farms ? 0.16 : 0.27); add(.gatherer, farms ? 0.12 : 0.24); if farms { add(.farmer, 0.24) }; if l.farming || dry { add(.herder, dry ? 0.14 : 0.09) }; if water { add(.fisher, 0.15) }
            add(.tanner, 0.09); add(.knapper, 0.07); add(.basketMaker, 0.06); add(.woodcutter, 0.05); add(.cook, 0.05); add(.carpenter, 0.03); add(.builder, 0.04); add(.waterCarrier, 0.04); add(.guardian, 0.02); add(.healer, 0.015); add(.priest, 0.01); add(.miller, 0.03); if l.farming { add(.potter, 0.04); add(.weaver, 0.03) }
        } else {
            if farms { add(.farmer, land * (dry ? 0.50 : 0.68)) } else if !l.farming { add(.hunter, land * 0.25); add(.gatherer, land * 0.18) } else { add(.gatherer, e < 6 ? land * 0.08 : 0) }
            add(.herder, land * (dry ? 0.34 : 0.17)); if water { add(.fisher, land * 0.16 + 0.01) }; add(.hunter, land * (e < 5 ? 0.06 : e < 9 ? 0.02 : 0)); add(.woodcutter, land * (woods ? 0.10 : 0.03))
            let craft = (1 - land) * [Float(0), 0.62, 0.60, 0.56, 0.66, 0.60, 0.56, 0.50, 0.44, 0.20, 0.10, 0.05, 0.03, 0.02][e], shop: [(CityTrade, Float)] = [(.potter, e < 6 ? 0.13 : 0.06), (.tanner, 0.09), (.weaver, 0.16), (.dyer, 0.04), (.basketMaker, e < 6 ? 0.06 : 0.02), (.miller, 0.07), (.baker, 0.09), (.smith, 0.12), (.carpenter, 0.11), (.mason, 0.08), (.cobbler, 0.07), (.builder, 0.06), (.printer, e >= 6 ? 0.03 : 0)]
            let kept = shop.filter { e < 10 || [.weaver, .baker, .smith, .carpenter, .mason, .builder].contains($0.0) }, k = craft / kept.reduce(0) { $0 + $1.1 }; for (t, x) in kept { add(t, x * k) }
            let rest = (1 - land) - craft
            if e < 9 {
                for (t, x) in [(.trader, l.markets ? 0.24 : 0.08), (.porter, 0.16), (.waterCarrier, 0.10), (.washer, 0.09), (.scribe, e >= 1 ? 0.06 : 0), (.priest, 0.07), (.healer, 0.04), (.guardian, 0.09), (.entertainer, 0.03), (.cook, 0.06), (.driver, 0.06), (.sweeper, 0.02), (.boatman, water ? 0.10 : 0), (.teacher, e >= 3 ? 0.03 : 0), (.gardener, 0.02), (.shopkeeper, e >= 6 ? 0.08 : 0), (.clerk, e >= 7 ? 0.05 : 0)] as [(CityTrade, Float)] { add(t, x * rest / 1.1) }
            } else {
                let factory = [Float(0.36), 0.28, 0.20, 0.09, 0.05][e - 9], office = [Float(0.08), 0.14, 0.20, 0.27, 0.27][e - 9], tech = [Float(0.01), 0.03, 0.05, 0.12, 0.16][e - 9]
                for (t, x) in [(.factoryHand, factory), (.clerk, office), (.technician, tech), (.scientist, tech * 0.35), (.shopkeeper, 0.10), (.trader, l.markets ? 0.05 : 0), (.builder, 0.08), (.driver, 0.07), (.porter, 0.05), (.teacher, 0.06), (.healer, 0.07), (.cook, 0.05), (.police, 0.03), (.courier, 0.04), (.mechanic, 0.05), (.gardener, 0.025), (.sweeper, 0.02), (.guardian, 0.02), (.entertainer, 0.02), (.boatman, water ? 0.03 : 0), (.priest, 0.01)] as [(CityTrade, Float)] { add(t, x * rest) }
            }
        }
        let sum = max(w.values.reduce(0, +), 1e-6); return w.map { ($0.key, $0.value / sum) }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.rawValue < $1.0.rawValue }
    }
    /// Hands for work: children, the very old and the sick are left out.
    static func workers(_ pop: Double, era: Int) -> Double { pop * (era < 9 ? 0.60 : 0.52) }

    /// The trades as the city window lists them.
    static func summary(layout l: CityMapLayout, era: Int, population: Double) -> [(name: String, count: Int)] {
        let n = workers(population, era: era), crop = l.grown.first; return census(layout: l, era: era, population: population).map { ($0.trade.title(era: era, crop: $0.trade == .farmer ? crop : nil), max(1, Int((Double($0.share) * n).rounded()))) }
    }

    /// Clothes that go with the work.
    static func dress(_ t: CityTrade, era e: Int, _ look: inout CityFashion.Look?) {
        guard var l = look, !l.wear.wrapOnly, !l.wear.shells.isEmpty else { return }
        if [.smith, .tanner, .baker, .potter, .dyer, .cobbler, .carpenter, .cook, .miller, .printer, .washer].contains(t), e >= 1, e < 11, l.wear.apron == 0 { l.wear.apron = 0.26 }
        if [.farmer, .smith, .baker, .tanner, .mason, .builder, .porter, .fisher, .herder, .woodcutter, .factoryHand, .miller].contains(t) { l.wear.cloak = 0; l.wear.drape = false; if [.topHat, .bowler, .tricorne, .fedora].contains(l.wear.hat) { l.wear.hat = e >= 9 ? .flatCap : t == .farmer ? .straw : .none } }
        if helmet(t, era: e) != nil { l.wear.hat = .none }; look = l
    }
    static func helmet(_ t: CityTrade, era: Int) -> SIMD3<Float>? { era >= 11 && [.builder, .mason, .technician, .boatman, .factoryHand].contains(t) ? (t == .technician ? rgb(0.60, 0.60, 0.58) : t == .factoryHand ? rgb(0.04, 0.12, 0.34) : rgb(0.68, 0.38, 0.02)) : nil }
}

/// Where the work of a settlement is done: workshops, pens, pastures, hunting grounds and the shore, and the doors people come home to.
struct CityWorkplan {
    /// A place where someone stands or sits at work.
    struct Post { var pos: SIMD2<Float>, yaw: Float, trade: CityTrade, act: CityAct, lift: Float = 0, rank = 0 }
    struct Site { var kind: Kind, pos: SIMD2<Float>, yaw: Float }
    enum Kind: Int { case hides, knapping, baskets, pottery, weaving, bakery, smithy, carpentry, masonry, woodpile, cobbler, pen, cooking, building, garage, kiosk, printing, servers }
    /// Animals that stay about one spot.
    struct Herd { var center: SIMD2<Float>, radius: Float, beasts: [(CityBeast, SIMD2<Float>, Float, SIMD3<Float>)], penned: Bool }
    /// Work done along a line, to and fro: `walk` all the way, or `work` for `dwell` seconds after every `stride` metres.
    struct Row { var a: SIMD2<Float>, b: SIMD2<Float>, trade: CityTrade, walk: CityAct, work: CityAct?, pace: Float, stride: Float = 1, dwell: Float = 5, lift: Float = 0 }
    var hunts: [CityHunt] = []
    var sites: [Site] = [], posts: [Post] = [], rows: [Row] = [], herds: [Herd] = [], pastures: [SIMD2<Float>] = []
    /// Front doors of homes and of public buildings, and the customers' side of market stalls: place and the way they face.
    var doors: [(SIMD2<Float>, Float)] = [], halls: [(SIMD2<Float>, Float)] = [], stalls: [(SIMD2<Float>, Float)] = [], parks: [(SIMD2<Float>, Float, Float)] = [], pupils: [(SIMD2<Float>, Float)] = []
    /// A place of worship: its own frame is in metres, with +z towards the street.
    struct Shrine { var worship: CityWorship, pos: SIMD2<Float>, yaw: Float, shape: CityShrine, name: String, y: Float = 0
        func at(_ x: Float, _ z: Float) -> SIMD2<Float> { let c = cosf(yaw), s = sinf(yaw); return pos + SIMD2(x * c + z * s, -x * s + z * c) * cityMetre } }
    /// A place where children play: swings (and how high they hang, 0 = none), a ring, a ball, and open grass to run on.
    struct Green { var pos: SIMD2<Float>, yaw: Float, size: SIMD2<Float>, swings: [SIMD2<Float>] = [], pivot: Float = 0, ring: SIMD2<Float>?, ball: SIMD2<Float>?, run: (SIMD2<Float>, SIMD2<Float>)?, name: String
        func at(_ p: SIMD2<Float>) -> SIMD2<Float> { let c = cosf(yaw), s = sinf(yaw); return pos + SIMD2(p.x * c + p.y * s, -p.x * s + p.y * c) * cityMetre } }
    /// Small holy places by the road: where, and the way they face.
    var waysides: [(SIMD2<Float>, Float)] = []
    var shrines: [Shrine] = [], greens: [Green] = []
    /// Where the whole place comes together for a feast: middle, radius in metres, way it faces.
    var square: (pos: SIMD2<Float>, radius: Float, yaw: Float)?
    /// Where game is stalked, and where wood is cut.
    var hunting: SIMD2<Float>?, forest: SIMD2<Float>?, water: SIMD2<Float>?

    /// The workshops of an age, the most needed first.
    static func workshops(era e: Int, layout l: CityMapLayout) -> [Kind] {
        let herding = (l.farming || e > 0) && l.biome != .iceCap
        switch e {
        case 0: return [.hides, .cooking, .knapping] + (herding ? [.pen] : []) + [.baskets, .woodpile] + (l.farming ? [.pottery, .weaving] : []) + [.carpentry, .hides]
        case 1, 2: return [.pottery, .smithy, .pen, .weaving, .hides, .cooking, .bakery, .carpentry, .baskets, .cobbler, .masonry, .woodpile, .pottery]
        case 3...5: return [.smithy, .pottery, .weaving, .pen, .bakery, .hides, .cooking, .carpentry, .cobbler, .masonry, .baskets, .woodpile, .smithy, .weaving]
        case 6...8: return [.smithy, .bakery, .carpentry, .weaving, .pen, .cobbler, .pottery, .printing, .masonry, .hides, .woodpile, .carpentry]
        case 9: return [.smithy, .building, .carpentry, .bakery, .pen, .cobbler, .printing, .masonry, .kiosk]
        case 10, 11: return [.building, .garage, .kiosk, .carpentry, .pen, .building, .kiosk]
        default: return [.building, .kiosk, .garage, .servers, .kiosk, .pen, .building]
        }
    }
    /// Half width and half depth in metres.
    static func size(_ k: Kind) -> SIMD2<Float> {
        switch k { case .hides: [4.6, 3.8]; case .pottery: [4.2, 3.4]; case .weaving: [3.8, 2.8]; case .smithy: [3.4, 3.0]; case .carpentry, .masonry: [3.8, 2.8]; case .pen: [6.0, 4.8]; case .bakery: [3.0, 2.6]; case .building: [5.4, 4.4]; case .garage: [4.2, 3.6]; case .kiosk: [3.4, 2.8]; case .printing, .servers: [3.0, 2.4]; default: [2.4, 2.0] }
    }
    static func beasts(_ b: Biome, era: Int, penned: Bool, _ r: () -> Float) -> [CityBeast] {
        switch b {
        case .desert: return r() < 0.45 ? [.camel, .camel, .goat, .goat, .goat] : [.goat, .goat, .sheep]
        case .tundra, .borealForest, .iceCap: return penned ? [.sheep, .sheep, .cattle] : [.deer, .deer, .deer, .stag]
        case .alpine: return [.goat, .goat, .sheep, .cattle]
        case .savanna: return [.cattle, .cattle, .goat]
        case .rainforest: return penned ? [.pig, .pig, .hen, .hen] : [.cattle, .goat]
        default: return penned ? (r() < 0.5 ? [.pig, .pig, .hen, .hen, .hen] : [.cattle, .cattle, .hen, .hen]) : r() < 0.6 ? [.sheep] : [.cattle]
        }
    }
}

/// Builds one workplace, each piece standing on the ground under it.
struct CityWorkshop {
    var a: CityArchitect
    let ground: CityGround, base: SIMD2<Float>, yaw: Float, era: Int
    var posts: [CityWorkplan.Post] = [], herd: CityWorkplan.Herd?, lamps: [SIMD4<Float>] = []
    private typealias V = SIMD3<Float>
    private static let wood = rgb(0.20, 0.14, 0.085), pale = rgb(0.33, 0.24, 0.145), clay = rgb(0.36, 0.175, 0.095), stone = rgb(0.30, 0.285, 0.255)

    init(era e: Int, seed: UInt64, biome: Biome, ground g: CityGround, at p: SIMD2<Float>, yaw y: Float) { a = CityArchitect(); a.trad = .of(biome); a.era = e; a.rng = SplitMix64(seed: seed); ground = g; base = p; yaw = y; era = e }
    func at(_ x: Float, _ z: Float) -> SIMD2<Float> { base + SIMD2(x * cosf(yaw) + z * sinf(yaw), -x * sinf(yaw) + z * cosf(yaw)) * cityMetre }
    private mutating func piece(_ x: Float, _ z: Float, _ turn: Float = 0) { let p = at(x, z); a.f.place(x: p.x, y: ground.height(p), z: p.y, yaw: yaw + turn) }
    private mutating func post(_ x: Float, _ z: Float, _ turn: Float, _ t: CityTrade, _ act: CityAct) { posts.append(.init(pos: at(x, z), yaw: yaw + turn, trade: t, act: act, rank: posts.count)) }

    // MARK: Pieces
    private mutating func stool() { if era == 0 { a.stick([V(0, -0.1, 0), V(0, 0.33, 0)], 0.17, 0.16, Mat.bark, Self.wood, sides: 9) } else { a.f.cylinder(0, 0, 0.27, 0.32, 0.17, 0.17, 12, Mat.planks, Self.pale); for i in 0..<3 { let g = Float(i) * 2.09; a.f.beam(V(cosf(g) * 0.10, 0.28, sinf(g) * 0.10), V(cosf(g) * 0.17, 0, sinf(g) * 0.17), 0.035, Mat.timber, Self.wood) } } }
    private mutating func seat(_ x: Float, _ z: Float, _ turn: Float, _ t: CityTrade, _ act: CityAct) { piece(x, z, turn); stool(); post(x, z, turn, t, act) }
    private mutating func bench(_ w: Float, _ d: Float = 0.7, h: Float = 0.80) { a.f.box(-w / 2, w / 2, h - 0.06, h, -d / 2, d / 2, Mat.planks, Self.pale, bottom: true); for sx in [Float(-1), 1] { for sz in [Float(-1), 1] { a.f.box(sx * (w / 2 - 0.10) - 0.04, sx * (w / 2 - 0.10) + 0.04, -0.2, h - 0.06, sz * (d / 2 - 0.08) - 0.04, sz * (d / 2 - 0.08) + 0.04, Mat.timber, Self.wood) } } }
    /// An open shed: posts and a roof sloping to the back.
    private mutating func shed(_ w: Float, _ d: Float, h: Float = 2.35) {
        let modern = era >= 9, m = modern ? Mat.iron : era >= 4 && a.trad != .tropical ? Mat.planks : Mat.thatch, c = modern ? rgb(0.24, 0.22, 0.20) : era >= 4 && a.trad != .tropical ? rgb(0.17, 0.12, 0.08) : rgb(0.33, 0.255, 0.135)
        for sx in [Float(-1), 1] { for (z, y) in [(d / 2, h + 0.35), (-d / 2, h - 0.25)] { a.f.box(sx * w / 2 - 0.07, sx * w / 2 + 0.07, -0.4, y, z - 0.07, z + 0.07, Mat.timber, Self.wood) } }
        let o: Float = 0.35, t: Float = m == Mat.thatch ? 0.20 : 0.05, y0 = h - 0.25 - o * 0.6 / d, y1 = h + 0.35 + o * 0.6 / d, X = w / 2 + o, Z = d / 2 + o
        a.f.quad(V(-X, y1 + t, Z), V(X, y1 + t, Z), V(X, y0 + t, -Z), V(-X, y0 + t, -Z), m, c, hint: V(0, 1, 0)); a.f.quad(V(-X, y1, Z), V(X, y1, Z), V(X, y0, -Z), V(-X, y0, -Z), Mat.weathered, Self.wood * 0.6, hint: V(0, -1, 0))
        a.f.quad(V(-X, y1, Z), V(X, y1, Z), V(X, y1 + t, Z), V(-X, y1 + t, Z), m, c * 0.8, hint: V(0, 0, 1)); a.f.quad(V(-X, y0, -Z), V(X, y0, -Z), V(X, y0 + t, -Z), V(-X, y0 + t, -Z), m, c * 0.8, hint: V(0, 0, -1)); for s in [Float(-1), 1] { a.f.quad(V(s * X, y1, Z), V(s * X, y1 + t, Z), V(s * X, y0 + t, -Z), V(s * X, y0, -Z), m, c * 0.8, hint: V(s, 0, 0)) }
        for k in 0..<4 { let z = -d / 2 + d * Float(k) / 3; let y = h - 0.25 + 0.6 * Float(k) / 3 - 0.05; a.f.beam(V(-X + 0.05, y, z), V(X - 0.05, y, z), 0.08, Mat.timber, Self.wood) }
    }
    private mutating func pots(_ x: Float, _ z: Float, _ n: Int, _ wide: Float) {
        for i in 0..<n { piece(x + (Float(i % 5) - 2) * wide / 5 + a.r(-0.05, 0.05), z + Float(i / 5) * 0.34 + a.r(-0.05, 0.05)); let k = a.r(0.55, 1.15), c = a.pick([Self.clay, Self.clay * 0.8, rgb(0.30, 0.20, 0.13), rgb(0.16, 0.12, 0.10)])
            let s: [(Float, Float)] = [(0, 0.08), (0.10, 0.15), (0.21, 0.165), (0.31, 0.11), (0.35, 0.065), (0.39, 0.085)]; for j in 0..<5 { a.f.cylinder(0, 0, s[j].0 * k, s[j + 1].0 * k, s[j].1 * k, s[j + 1].1 * k, 11, Mat.clay, c * (j == 2 ? 0.7 : 1), closed: false) }; a.f.cylinder(0, 0, 0.33 * k, 0.335 * k, 0.07 * k, 0.07 * k, 8, Mat.paint, rgb(0.01, 0.01, 0.01)) }
    }
    private mutating func rackOfHides(_ x: Float, _ z: Float, _ turn: Float, _ n: Int) {      // hides laced into frames
        for i in 0..<n { piece(x + Float(i) * 1.45 * cosf(turn), z - Float(i) * 1.45 * sinf(turn), turn); let c = a.pick([rgb(0.36, 0.25, 0.16), rgb(0.26, 0.17, 0.10), rgb(0.43, 0.33, 0.23)]); for s in [Float(-1), 1] { a.stick([V(s * 0.62, -0.2, 0.16), V(s * 0.62, 1.75, -0.10)], 0.030, 0.024, Mat.bark, Self.wood) }; for y in [Float(0.30), 1.62] { a.stick([V(-0.72, y, 0.10 - y * 0.12), V(0.72, y, 0.10 - y * 0.12)], 0.024, 0.022, Mat.bark, Self.wood) }
            let e: [(Float, Float)] = [(-0.42, 0.42), (-0.20, 0.52), (0, 0.44), (0.20, 0.52), (0.42, 0.42), (0.36, 0.75), (0.50, 1.02), (0.36, 1.25), (0.46, 1.50), (0.15, 1.44), (0, 1.54), (-0.15, 1.44), (-0.46, 1.50), (-0.36, 1.25), (-0.50, 1.02), (-0.36, 0.75)]; func p(_ q: (Float, Float), _ o: Float) -> V { V(q.0, q.1, 0.10 - q.1 * 0.12 + o) }
            for j in e.indices { let q = e[j], w = e[(j + 1) % e.count]; for s in [Float(-1), 1] { a.f.tri(p((0, 0.98), s * 0.006), p(q, s * 0.006), p(w, s * 0.006), Mat.clay, c * (s > 0 ? 1 : 1.35), hint: V(0, 0, s)) }; if j % 2 == 0 { let d = simd_normalize(SIMD2(q.0, q.1 - 0.98)); a.f.beam(p(q, 0), p((min(0.62, max(-0.62, q.0 + d.x * 0.25)), min(1.62, max(0.30, q.1 + d.y * 0.25))), 0), 0.008, Mat.linen, rgb(0.3, 0.23, 0.14)) } } }
    }
    private mutating func fire(_ r: Float, y: Float = 0) { for _ in 0..<12 { let g = a.r(0, 6.28), q = a.r(0, r); a.f.dome(cosf(g) * q, y, sinf(g) * q, V(repeating: a.r(0.03, 0.06)), 0, 1.7, 5, 3, Mat.emissive, rgb(1, a.r(0.22, 0.45), 0.05), e: a.r(2, 4.5)) } }
    private mutating func vat(_ r: Float, _ h: Float, _ liquid: SIMD3<Float>) { a.f.cylinder(0, 0, 0, h, r * 0.92, r, 18, Mat.planks, Self.wood, cap: Mat.paint, capCol: liquid); for y in [h * 0.2, h * 0.75] { a.f.cylinder(0, 0, y, y + 0.05, r * 0.98, r * 1.0, 18, era > 1 ? Mat.metal : Mat.thatch, era > 1 ? rgb(0.10, 0.10, 0.10) : rgb(0.26, 0.19, 0.10), closed: false) } ; a.f.cylinder(0, 0, h - 0.02, h + 0.02, r * 1.0, r * 1.02, 18, Mat.planks, Self.pale, closed: false) }
    private mutating func cloths(_ x: Float, _ z: Float, _ turn: Float, _ n: Int, _ dyes: [SIMD3<Float>]) {      // cloth on a line
        piece(x, z, turn); let L = Float(n) * 1.0; for s in [Float(-1), 1] { a.f.beam(V(s * L / 2, -0.2, 0), V(s * L / 2, 2.0, 0), 0.07, Mat.timber, Self.wood) }; a.f.beam(V(-L / 2, 1.93, 0), V(L / 2, 1.93, 0), 0.015, Mat.linen, rgb(0.35, 0.28, 0.18))
        for i in 0..<n { let c = a.pick(dyes), x0 = -L / 2 + Float(i) + 0.10, low = a.r(0.55, 1.0), ph = a.r(0, 6); CityPropBuilder.cloth(&a.f, 6, 5, Mat.linen, c) { u, v in V(x0 + 0.82 * u, 1.93 - v * (1.93 - low), 0.05 * sinf(u * 9 + ph) * v) } }
    }

    // MARK: Workplaces
    mutating func build(_ k: CityWorkplan.Kind) {
        let old = era <= 2, dyes = [rgb(0.40, 0.35, 0.25), rgb(0.30, 0.075, 0.05), rgb(0.06, 0.10, 0.24), rgb(0.42, 0.28, 0.06), rgb(0.10, 0.17, 0.08), rgb(0.48, 0.45, 0.38)]
        switch k {
        case .hides:
            rackOfHides(-3.2, -2.6, 0.1, 3); rackOfHides(2.4, -2.4, -0.4, era == 0 ? 1 : 2)
            // A beam to scrape the skins over.
            for (x, z, t) in era == 0 ? [(Float(1.6), Float(0.7), Float(0.4))] : [(1.6, 0.8, 0.3), (3.3, 0.9, 0.1)] { piece(x, z, t); a.stick([V(0, 0.98, 0.28), V(0, 0.42, 1.30), V(0, 0.02, 1.80)], 0.15, 0.13, Mat.bark, Self.wood * 1.4, sides: 10); for s in [Float(-1), 1] { a.f.beam(V(s * 0.32, -0.1, 0.36), V(0, 0.92, 0.40), 0.06, Mat.timber, Self.wood) }; a.f.dome(0, 0.80, 0.62, V(0.24, 0.10, 0.52), 0, 1.7, 12, 4, Mat.clay, rgb(0.38, 0.27, 0.18)); post(x, z, t, .tanner, CityAct(clip: "Scrape", tool: .scraper, doing: "scraping a hide")) }
            if era == 0 { piece(-1.6, 1.0, 0); let c = rgb(0.40, 0.29, 0.19), n = 14; for i in 0..<n { let g = Float(i) / Float(n) * 6.283, h = Float(i + 1) / Float(n) * 6.283; func p(_ q: Float, _ j: Int) -> V { let w: Float = [1.2, 0.9, 0.82, 0.9, 1.15, 0.9, 0.95][j % 7]; return V(cosf(q) * 0.80 * w, 0.035, sinf(q) * 0.66 * w) }; a.f.tri(V(0, 0.05, 0), p(g, i), p(h, (i + 1) % n), Mat.clay, c, hint: V(0, 1, 0)); if i % 2 == 0 { let q = p(g, i); a.stick([q - V(0, 0.1, 0), q + V(0, 0.12, 0)], 0.015, 0.018, Mat.bark, Self.pale, sides: 4) } }
                post(-1.6, 0.42, 0, .tanner, CityAct(clip: "Grind", tool: .handstone, doing: "rubbing fat into a skin")); seat(-3.4, 0.6, 0.9, .cobbler, CityAct(clip: "Craft", load: .leather, doing: "sewing hides together")) }
            else { for (i, x) in [Float(-3.3), -1.5].enumerated() { piece(x, 1.0); vat(0.72, 0.62, [rgb(0.10, 0.05, 0.025), rgb(0.16, 0.12, 0.07)][i]); post(x + 0.02, 0.12, 0, .tanner, CityAct(clip: "Stir", tool: .paddle, doing: "turning hides in the tan pit")) }; seat(0.1, 2.5, 0.2, .cobbler, CityAct(clip: "Craft", load: .leather, doing: "stitching leather")) }
        case .knapping:
            for (i, (x, z, t)) in [(Float(-0.8), Float(0), Float(0.4)), (1.0, 0.3, -0.6)].enumerated() { seat(x, z, t, .knapper, CityAct(clip: "Tap", tool: .hammerStone, load: .flintCore, doing: i == 0 ? "striking blades from a flint" : "shaping an axe head")); piece(x, z, t); for _ in 0..<34 { let g = a.r(0, 6.28), q = a.r(0.25, 0.85), s = a.r(0.015, 0.05), p = V(cosf(g) * q, 0.012, sinf(g) * q + 0.35), d = V(cosf(g * 3), 0, sinf(g * 3)) * s; a.f.tri(p + d, p - d * 0.6 + V(d.z, 0.012, -d.x), p - d * 0.7 - V(d.z, 0, -d.x), Mat.rock, rgb(0.20, 0.19, 0.18) * a.r(0.6, 1.8), hint: V(0, 1, 0)) }; a.stone(0.12, 0.42, 0.36, 0.075, rgb(0.14, 0.135, 0.13)) }
            piece(0.1, -0.9); for i in 0..<7 { a.stone(a.r(-0.5, 0.5), Float(i / 4) * 0.12, a.r(-0.3, 0.3), a.r(0.10, 0.18), rgb(0.33, 0.32, 0.29)) }
        case .baskets:
            seat(-0.7, 0, 0.3, .basketMaker, CityAct(clip: "Craft", load: .weaving, doing: "weaving a basket")); seat(0.9, 0.2, -0.5, .basketMaker, CityAct(clip: "Craft", load: .weaving, doing: "weaving a basket"))
            for (x, z) in [(Float(-1.6), Float(-0.5)), (0.1, -0.9), (0.8, -1.0), (1.8, -0.3)] { piece(x, z); a.basket(0, 0) }; piece(-0.7, -1.3); for _ in 0..<40 { let y = a.r(0.02, 0.18), z = a.r(-0.13, 0.13); a.f.beam(V(-0.7, y, z), V(0.7, y + a.r(-0.04, 0.04), z + a.r(-0.06, 0.06)), 0.012, Mat.thatch, rgb(0.33, 0.27, 0.13) * a.r(0.6, 1.1)) }
        case .pottery:
            // Kiln: a clay dome with a glowing fire hole.
            piece(-2.6, -1.6, 0.3); let R: Float = old ? 0.95 : 1.15; for i in 0..<7 { let g0 = Float(i) / 7 * 1.45, g1 = Float(i + 1) / 7 * 1.45; a.f.cylinder(0, 0, sinf(g0) * R * 1.35, sinf(g1) * R * 1.35, cosf(g0) * R, cosf(g1) * R, 20, Mat.clay, (i > 4 ? rgb(0.10, 0.08, 0.065) : rgb(0.31, 0.19, 0.12)) * (i % 2 == 0 ? 1 : 0.93), closed: i == 6) }
            a.f.box(-0.40, 0.40, 0, 0.70, R - 0.35, R + 0.28, old ? Mat.clay : Mat.oldBrick, rgb(0.27, 0.155, 0.10)); a.f.box(-0.22, 0.22, 0.02, 0.44, R + 0.20, R + 0.285, Mat.emissive, rgb(1, 0.30, 0.06), e: 2.6); let k = at(-2.6, -1.0); lamps.append(SIMD4(k.x, k.y, 0.35, 0))
            piece(-2.6 + 1.5, -2.2); a.firewood(0, 0); piece(1.6, -1.9); shed(3.6, 1.9); pots(1.6, -2.35, 10, 2.6)
            for (x, z, t) in old ? [(Float(0.7), Float(0.7), Float(0.2))] : [(0.5, 0.7, 0.2), (2.6, 0.9, -0.3)] { seat(x, z, t, .potter, CityAct(clip: "Craft", load: .wetPot, doing: "turning a pot on the wheel")); piece(x + sinf(t) * 0.38, z + cosf(t) * 0.38); a.f.cylinder(0, 0, 0, 0.44, 0.07, 0.07, 9, Mat.timber, Self.wood); a.f.cylinder(0, 0, 0.44, 0.50, 0.24, 0.24, 18, Mat.planks, Self.pale); a.f.cylinder(0, 0, 0.08, 0.15, 0.34, 0.34, 18, Mat.planks, Self.wood) }
            pots(-0.6, 2.3, 8, 2.4); post(-2.3, 0.25, .pi, .potter, CityAct(clip: "Bench", doing: "tending the kiln")); piece(3.3, 1.9); a.f.dome(0, 0, 0, V(0.55, 0.36, 0.45), 0, 1.57, 10, 4, Mat.soil, rgb(0.22, 0.13, 0.085))
        case .weaving:
            // Upright loom with half a cloth on it.
            piece(-1.5, -0.9); shed(4.0, 2.2); for (i, x) in (old ? [Float(-1.5)] : [-2.5, -0.6]).enumerated() { piece(x, -0.7); let c = dyes[(i * 3 + 1) % 6]; for s in [Float(-1), 1] { a.f.beam(V(s * 0.72, -0.1, 0.10), V(s * 0.72, 2.0, -0.10), 0.08, Mat.timber, Self.wood) }; for y in [Float(0.55), 1.92] { a.f.cylinder(0, 0, 0, 0.001, 0.001, 0.001, 3, Mat.timber, Self.wood); a.f.beam(V(-0.85, y, 0.05 - y * 0.10), V(0.85, y, 0.05 - y * 0.10), 0.08, Mat.timber, Self.pale) }
                for j in 0..<44 { let px = -0.62 + Float(j) * 0.0288; a.f.beam(V(px, 0.55, 0.0), V(px, 1.90, -0.135), 0.005, Mat.linen, rgb(0.55, 0.51, 0.42)) }; for s in [Float(-1), 1] { a.f.quad(V(-0.62, 0.58, 0.01 + s * 0.006), V(0.62, 0.58, 0.01 + s * 0.006), V(0.62, 1.30, -0.07 + s * 0.006), V(-0.62, 1.30, -0.07 + s * 0.006), Mat.linen, c, hint: V(0, 0, s)) }; for y in [Float(0.75), 0.95, 1.15] { a.f.box(-0.62, 0.62, y, y + 0.035, 0.0 - y * 0.06, 0.018 - y * 0.06, Mat.linen, dyes[5]) }
                post(x, -0.18, .pi, .weaver, CityAct(clip: "Upright", doing: "weaving at the loom")) }
            seat(0.6, 1.5, 0.3, .weaver, CityAct(clip: "Craft", load: .cloth, color: dyes[5], doing: "spinning and sewing")); cloths(2.6, -1.9, 0.1, 2, dyes); if era >= 1 { piece(2.4, 0.5); vat(0.55, 0.70, a.pick([rgb(0.05, 0.05, 0.16), rgb(0.22, 0.03, 0.03), rgb(0.26, 0.15, 0.02)])); post(2.4, -0.42, 0, .dyer, CityAct(clip: "Stir", tool: .paddle, doing: "dyeing cloth")) }
        case .bakery:
            piece(-1.4, -1.1, 0); a.f.cylinder(0, 0, 0, 0.70, 0.95, 0.95, 18, era >= 4 ? Mat.oldBrick : Mat.clay, Self.stone); a.f.dome(0, 0.70, 0, V(0.90, 0.80, 0.90), 0, 1.57, 18, 6, Mat.clay, rgb(0.33, 0.22, 0.14)); a.f.box(-0.24, 0.24, 0.74, 1.10, 0.78, 0.93, Mat.emissive, rgb(1, 0.34, 0.08), e: 2.4); let k = at(-1.4, -0.1); lamps.append(SIMD4(k.x, k.y, 0.35, 0)); piece(-2.6, 0.2); a.firewood(0, 0)
            piece(1.2, -0.4); shed(2.8, 2.4); piece(1.2, -0.1); bench(2.0, 0.75); for i in 0..<9 { a.f.dome(-0.8 + Float(i % 5) * 0.38, 0.80, -0.2 + Float(i / 5) * 0.18, V(0.12, 0.085, 0.09), 0, 1.57, 9, 4, Mat.paint, rgb(0.46, 0.24, 0.075) * a.r(0.7, 1.15)) }; a.f.dome(0, 0.80, 0.22, V(0.17, 0.05, 0.12), 0, 1.57, 10, 3, Mat.paint, rgb(0.62, 0.54, 0.40))
            post(1.2, 0.72, .pi, .baker, CityAct(clip: "Bench", doing: "kneading dough")); post(-1.4, 0.35, .pi, .baker, CityAct(clip: "Dig", tool: .paddle, doing: "loading the oven")); if era <= 4 { piece(-0.4, 1.7); a.stone(0, 0, 0.55, 0.30, Self.stone); a.stone(0, 0.02, 0.72, 0.26, Self.stone * 0.9); post(-0.4, 1.55, 0, .miller, CityAct(clip: "Grind", tool: .handstone, doing: "grinding grain")) }
        case .smithy:
            piece(0, -0.6); shed(4.6, 3.4, h: 2.6); piece(-1.2, -1.4); a.f.box(-0.75, 0.75, -0.2, 0.80, -0.5, 0.5, era >= 4 ? Mat.oldBrick : Mat.castle, Self.stone * 0.8); a.f.box(-0.55, 0.55, 0.80, 0.90, -0.38, 0.38, Mat.soil, rgb(0.02, 0.018, 0.017)); fire(0.30, y: 0.90); a.f.box(-0.45, 0.45, 1.6, 3.6, -0.52, -0.05, era >= 4 ? Mat.oldBrick : Mat.castle, Self.stone * 0.7, bottom: true); let k = at(-1.2, -0.9); lamps.append(SIMD4(k.x, k.y, 0.55, 0))
            piece(-0.10, 0.62); a.f.cylinder(0, 0, -0.1, 0.52, 0.26, 0.24, 12, Mat.bark, Self.wood); let iron = rgb(0.11, 0.11, 0.115); if era >= 2 { a.f.box(-0.09, 0.09, 0.52, 0.66, -0.13, 0.13, Mat.metal, iron); a.f.box(-0.24, 0.20, 0.66, 0.80, -0.075, 0.075, Mat.metal, iron, bottom: true); a.stick([V(0.18, 0.75, 0), V(0.34, 0.77, 0), V(0.46, 0.78, 0)], 0.055, 0.010, Mat.metal, iron, sides: 8) } else { a.stone(0, 0.48, 0, 0.26, Self.stone) }
            post(0.0, 0.06, 0, .smith, CityAct(clip: "Strike", tool: .hammer, load: .tongs, doing: era == 1 ? "hammering bronze" : "forging at the anvil")); piece(1.6, -1.2); bench(1.5, 0.6); for i in 0..<5 { a.f.box(-0.6 + Float(i) * 0.26, -0.55 + Float(i) * 0.26, 0.80, 0.82, -0.2, 0.2, Mat.metal, iron * 2) }; post(1.6, -0.45, .pi, .smith, CityAct(clip: "Bench", doing: "finishing tools")); piece(1.9, 0.9); vat(0.34, 0.58, rgb(0.03, 0.04, 0.045))
        case .carpentry:
            piece(-1.5, -0.7); for s in [Float(-1), 1] { for q in [Float(-1), 1] { a.f.beam(V(s * 0.8, 0.76, 0), V(s * 0.8, -0.1, q * 0.30), 0.07, Mat.timber, Self.wood) } }; a.f.box(-1.2, 1.2, 0.76, 0.84, -0.16, 0.16, Mat.planks, Self.pale, bottom: true); post(-1.5, -1.22, 0, .carpenter, CityAct(clip: "Plane", tool: era == 0 ? .handstone : .plane, doing: era == 0 ? "smoothing a pole" : "planing a board"))
            piece(1.5, 0.3); a.stick([V(-1.3, 0.24, 0), V(0, 0.25, 0.02), V(1.4, 0.23, 0)], 0.20, 0.17, Mat.bark, Self.wood * 1.2, sides: 10); post(1.5, -0.90, 0, .carpenter, CityAct(clip: "Chop", tool: era == 0 ? .axeStone : .axe, doing: "hewing a log")); if era >= 1 { piece(-1.2, 1.5); bench(1.6, 0.6, h: 0.86); a.f.box(-0.5, 0.3, 0.86, 0.94, -0.10, 0.02, Mat.planks, Self.pale); post(-1.2, 0.95, 0, .carpenter, CityAct(clip: "Strike", tool: .mallet, load: nil, doing: "cutting a joint")) }
            piece(1.9, -1.8); if era == 0 { a.firewood(0, 0) } else { for i in 0..<9 { let y = Float(i / 3) * 0.10, z = Float(i % 3) * 0.26 - 0.26; a.f.box(-1.4, 1.4, y, y + 0.07, z - 0.11, z + 0.11, Mat.planks, Self.pale * a.r(0.8, 1.15), bottom: true) } }; piece(-1.5, -0.7); for _ in 0..<40 { let g = a.r(0, 6.28), q = a.r(0, 0.9); a.f.dome(cosf(g) * q, 0.008, sinf(g) * q, V(0.04, 0.012, 0.03), 0, 1.57, 5, 2, Mat.thatch, rgb(0.50, 0.38, 0.22)) }
        case .masonry:
            for (x, z, s) in [(Float(-1.4), Float(0.55), Float(1)), (1.3, 0.75, 0.9)] { piece(x, z); a.f.box(-0.45 * s, 0.45 * s, 0, 0.80, -0.30, 0.30, era >= 9 ? Mat.clay : Mat.sandstone, Self.stone * 1.3); post(x, z - 0.72, 0, .mason, CityAct(clip: "Strike", tool: .mallet, load: nil, doing: "dressing a block of stone")) }
            piece(0, -1.9); let brick = era >= 9; for r in 0..<3 { for i in 0..<(6 - r) { let x = -1.9 + Float(i) * 0.72 + Float(r % 2) * 0.36; a.f.box(x, x + 0.69, Float(r) * 0.36, Float(r) * 0.36 + 0.34, -0.25, 0.25, brick ? Mat.redBrick : Mat.sandstone, (brick ? rgb(0.36, 0.15, 0.09) : Self.stone * 1.25) * a.r(0.85, 1.12)) } }; post(1.4, -1.15, .pi, .mason, CityAct(clip: "Bench", doing: "laying a course")); for _ in 0..<30 { piece(a.r(-2.2, 2.2), a.r(-0.6, 1.8)); a.stone(0, 0, 0, a.r(0.02, 0.06), Self.stone) }
        case .woodpile:
            piece(-0.2, 0.4); a.f.cylinder(0, 0, -0.1, 0.42, 0.24, 0.22, 12, Mat.bark, Self.wood, cap: Mat.planks, capCol: Self.pale); post(-0.2, -0.80, 0, .woodcutter, CityAct(clip: "Chop", tool: era == 0 ? .axeStone : .axe, doing: "splitting firewood")); for i in 0..<7 { let g = 0.3 + Float(i) * 0.52, q = a.r(0.48, 0.78), t = a.r(0, 3.1), d = V(cosf(t), 0, sinf(t)) * 0.17, m = V(-0.2 + cosf(g) * q, 0.05, 0.4 + sinf(g) * q); piece(0, 0); a.stick([m - d, m + d], 0.065, 0.055, Mat.planks, Self.pale * a.r(0.8, 1.1), sides: 5) }; for (x, z) in [(Float(1.4), Float(-0.6)), (1.4, 0.4), (-1.7, -0.4)] { piece(x, z, a.r(-0.2, 0.2)); a.firewood(0, 0) }
        case .cobbler:
            piece(0, -0.5); shed(3.4, 2.2); for (x, t) in [(Float(-0.7), Float(0.2)), (0.8, -0.2)] { seat(x, 0, t, .cobbler, CityAct(clip: "Tap", tool: .hammer, load: nil, doing: era <= 2 ? "working leather into bags and belts" : "nailing a sole")); piece(x, 0, t); a.f.box(-0.02, 0.14, 0.40, 0.50, 0.28, 0.46, Mat.clay, rgb(0.20, 0.10, 0.05), bottom: true) }
            piece(0, -1.2); bench(2.4, 0.4, h: 0.9); for i in 0..<7 { let x = -1.0 + Float(i) * 0.33; for s in [Float(-0.05), 0.05] { a.f.dome(x + s, 0.90, 0.04, V(0.040, 0.060, 0.12), 0, 1.57, 8, 3, Mat.clay, rgb(0.17, 0.085, 0.04) * a.r(0.6, 1.5)); if i % 2 == 0 { a.f.cylinder(x + s, -0.05, 0.92, 1.16, 0.045, 0.052, 8, Mat.clay, rgb(0.15, 0.075, 0.035)) } } }
        case .pen:
            let W: Float = 5.2, D: Float = 4.0, rail = era >= 10 ? Self.pale : Self.wood, kinds = CityWorkplan.beasts(a.trad == .arid ? .desert : a.trad == .tropical ? .rainforest : .grassland, era: era, penned: true) { [r = a.r()] in r }
            func post0(_ x: Float, _ z: Float) -> V { V(x, 0, z) }; var ring: [SIMD2<Float>] = []; for i in 0...5 { ring.append(SIMD2(-W + Float(i) * W * 0.4, -D)) }; for i in 1...4 { ring.append(SIMD2(W, -D + Float(i) * D * 0.5)) }; for i in 1...5 { ring.append(SIMD2(W - Float(i) * W * 0.4, D)) }; for i in 1...3 { ring.append(SIMD2(-W, D - Float(i) * D * 0.5)) }; ring.append(ring[0])
            let y0 = ground.height(base); a.f.place(x: base.x, y: y0, z: base.y, yaw: yaw); func h(_ q: SIMD2<Float>) -> Float { (ground.height(at(q.x, q.y)) - y0) / cityMetre }
            for (q, w) in zip(ring, ring.dropFirst()) { a.stick([V(q.x, h(q) - 0.3, q.y), V(q.x + a.r(-0.03, 0.03), h(q) + 1.10, q.y)], 0.055, 0.045, Mat.bark, rail); if q.x > 0.5, q.x < 2.2, q.y > 0 { continue }; for y in [Float(0.35), 0.68, 0.98] { a.stick([V(q.x, h(q) + y, q.y), V(w.x, h(w) + y + a.r(-0.03, 0.03), w.y)], 0.032, 0.028, Mat.bark, rail * 1.2) } }
            piece(-W + 1.5, -D + 1.2); shed(2.4, 1.8, h: 1.8); piece(1.4, -D + 0.6); a.f.box(-0.9, 0.9, 0, 0.35, -0.22, 0.22, Mat.planks, Self.wood); a.f.box(-0.84, 0.84, 0.33, 0.36, -0.17, 0.17, Mat.thatch, CityTool.straw)
            var flock: [(CityBeast, SIMD2<Float>, Float, SIMD3<Float>)] = []; for i in 0..<(kinds.first == .cattle || kinds.first == .camel ? 7 : 9) { let b = kinds[i % kinds.count], q = SIMD2(a.r(-W + 1.2, W - 1.2), a.r(-D + 1.2, D - 1.0)); if flock.contains(where: { simd_distance($0.1, at(q.x, q.y)) < (b == .hen ? 0.3 : 1.7) * cityMetre }) { continue }; flock.append((b, at(q.x, q.y), a.r(0, 6.28), a.pick(b.build.coats))) }
            if kinds.contains(where: { $0 == .cattle || $0 == .goat || $0 == .sheep }) { let b: CityBeast = kinds.contains(.cattle) ? .cattle : .goat, wide: Float = b == .cattle ? 0.72 : 0.55, m = SIMD2<Float>(2.6, 1.4); flock.removeAll { simd_distance($0.1, at(m.x, m.y)) < 2.6 * cityMetre }; flock.append((b, at(m.x, m.y), yaw + 1.57 + 100, a.pick(b.build.coats))); seat(m.x - 0.35, m.y + wide + 0.10, .pi, .herder, CityAct(clip: "Craft", doing: "milking")); piece(m.x - 0.35, m.y + wide - 0.30); a.f.cylinder(0, 0, 0, 0.26, 0.12, 0.15, 12, Mat.planks, Self.wood, cap: Mat.paint, capCol: rgb(0.62, 0.60, 0.54)) }
            piece(0, 0); for q in [at(0.6, D + 0.9), at(-1.2, -1.6)] { flock.removeAll { $0.2 < 50 && simd_distance($0.1, q) < 2.3 * cityMetre } }
            herd = .init(center: base, radius: 3 * cityMetre, beasts: flock, penned: true); post(0.6, D + 0.9, .pi, .herder, CityAct(clip: "Staff", tool: .crook, doing: "watching the animals")); post(-1.2, -1.6, 2.6, .herder, CityAct(clip: "Dig", tool: era < 4 ? .paddle : .spade, doing: "forking out fodder"))
        case .cooking:
            a.f.place(x: base.x, y: ground.height(base), z: base.y, yaw: yaw); for i in 0..<9 { let g = Float(i) / 9 * 6.283; a.stone(cosf(g) * 0.42, 0, sinf(g) * 0.42, a.r(0.09, 0.14), rgb(0.20, 0.19, 0.175)) }; for i in 0..<5 { let g = Float(i) * 1.26; a.stick([V(cosf(g) * 0.34, 0.04, sinf(g) * 0.34), V(cosf(g) * 0.04, 0.17, sinf(g) * 0.04)], 0.035, 0.028, Mat.bark, rgb(0.05, 0.04, 0.035)) }; fire(0.20, y: 0.05); lamps.append(SIMD4(base.x, base.y, 0.45, 0))
            for i in 0..<3 { let g = Float(i) * 2.094 + 0.5; a.stick([V(cosf(g) * 0.62, -0.05, sinf(g) * 0.62), V(0, 1.45, 0)], 0.026, 0.022, Mat.bark, Self.wood) }; a.f.beam(V(0, 1.42, 0), V(0, 0.72, 0), 0.012, Mat.linen, rgb(0.2, 0.15, 0.1)); let s: [(Float, Float)] = [(0.30, 0.10), (0.36, 0.20), (0.50, 0.24), (0.62, 0.20), (0.66, 0.22)]; for j in 0..<4 { a.f.cylinder(0, 0, s[j].0, s[j + 1].0, s[j].1, s[j + 1].1, 14, era < 4 ? Mat.clay : Mat.metal, era < 4 ? rgb(0.15, 0.085, 0.055) : rgb(0.05, 0.05, 0.05), closed: false) }; a.f.cylinder(0, 0, 0.59, 0.60, 0.19, 0.19, 12, Mat.paint, rgb(0.20, 0.12, 0.05))
            post(0, -0.75, 0, .cook, CityAct(clip: "Stir", tool: .paddle, doing: "cooking a stew")); seat(-1.25, 0.25, 1.35, .cook, CityAct(clip: "Craft", load: .bucket, color: rgb(0.35, 0.22, 0.09), doing: "peeling roots")); piece(1.3, -0.5); a.basket(0, 0)
        case .building:
            // A wall going up behind scaffolding.
            piece(0, -2.6); let brick = a.pick([rgb(0.36, 0.15, 0.09), rgb(0.42, 0.24, 0.14), rgb(0.38, 0.36, 0.33)]), conc = era >= 11; for i in 0..<8 { let x = -4.4 + Float(i) * 1.1, h = [Float(3.2), 3.2, 2.6, 2.2, 2.2, 1.4, 1.0, 0.7][i]; a.f.box(x, x + 1.1, -0.3, h, -0.18, 0.18, conc && i < 3 ? Mat.concrete : Mat.redBrick, conc && i < 3 ? rgb(0.36, 0.36, 0.35) : brick) }
            let pole = era >= 10 ? rgb(0.36, 0.36, 0.37) : Self.pale, pm = era >= 10 ? Mat.metal : Mat.timber; for i in 0..<5 { let x = -4.4 + Float(i) * 2.0; for z in [Float(0.55), 1.45] { a.f.cylinder(x, z, 0, i < 3 ? 4.0 : 2.8, 0.030, 0.030, 7, pm, pole) } }; for y in [Float(1.75)] { a.f.box(-4.6, 3.8, y, y + 0.05, 0.50, 1.50, Mat.planks, Self.pale, bottom: true); for z in [Float(0.55), 1.45] { a.f.beam(V(-4.6, y - 0.05, z), V(3.8, y - 0.05, z), 0.05, pm, pole); a.f.beam(V(-4.6, y + 1.0, z), V(3.8, y + 1.0, z), 0.04, pm, pole) } }
            let lift = 1.80 * cityMetre; for x in [Float(-2.4), 0.6] { let p = at(x, -1.75); posts.append(.init(pos: p, yaw: yaw + .pi, trade: x < 0 ? .mason : .builder, act: CityAct(clip: "Upright", tool: nil, doing: "working on the scaffold"), lift: ground.height(at(0, -2.6)) + lift - ground.height(p))) }
            post(3.0, -1.55, .pi, .mason, CityAct(clip: "Bench", doing: "laying bricks")); piece(3.4, 0.6); a.f.dome(0, 0, 0, V(1.0, 0.62, 0.85), 0, 1.57, 14, 5, Mat.sand, rgb(0.42, 0.33, 0.20)); post(2.0, 0.2, 1.2, .builder, CityAct(clip: "Dig", tool: .spade, doing: "shovelling sand")); post(-0.8, 1.7, 0.6, .builder, CityAct(clip: "Write", tool: .stylus, load: era >= 12 ? .screen : .clipboard, doing: "checking the plans"))
            for (x, z) in [(Float(-3.4), Float(1.2)), (-2.2, 1.6)] { piece(x, z); a.f.box(-0.5, 0.5, 0, 0.12, -0.4, 0.4, Mat.planks, Self.pale, bottom: true); for r in 0..<5 { for i in 0..<4 { a.f.box(-0.48 + Float(i) * 0.24, -0.25 + Float(i) * 0.24, 0.12 + Float(r) * 0.14, 0.255 + Float(r) * 0.14, -0.38, 0.38, Mat.redBrick, brick * a.r(0.85, 1.1)) } } }; piece(1.0, 2.9); for i in 0..<5 { a.f.box(-1.6, 1.6, Float(i) * 0.06, Float(i) * 0.06 + 0.05, -0.12 + a.r(-0.05, 0.05), 0.12, Mat.planks, Self.pale, bottom: true) }
            if era >= 10 { for x in [Float(-5.0), -2.5, 0, 2.5, 5.0] { piece(x, 4.1); a.f.cylinder(0, 0, 0, 0.05, 0.20, 0.20, 12, Mat.paint, rgb(0.55, 0.12, 0.01)); a.f.cylinder(0, 0, 0.05, 0.70, 0.13, 0.03, 12, Mat.paint, rgb(0.62, 0.14, 0.01)); a.f.cylinder(0, 0, 0.30, 0.44, 0.092, 0.068, 12, Mat.paint, rgb(0.62, 0.61, 0.58), closed: false) } }
        case .garage:
            piece(0, -2.0); shed(7.4, 3.0, h: 3.2); a.f.box(-3.7, 3.7, 0, 2.9, -1.5, -1.38, Mat.redBrick, rgb(0.34, 0.16, 0.10)); piece(1.6, 0.6); for i in 0..<9 { let r = Float(i / 3), x = Float(i % 3) * 0.72; a.f.cylinder(x, 0, r * 0.21, r * 0.21 + 0.20, 0.33, 0.33, 14, Mat.paint, rgb(0.018, 0.018, 0.019)) }; piece(-2.4, -2.6); bench(2.0, 0.7, h: 0.86); a.f.box(-0.5, 0.0, 0.86, 1.12, -0.2, 0.2, Mat.metal, rgb(0.24, 0.24, 0.25)); post(-2.4, -1.9, .pi, .mechanic, CityAct(clip: "Bench", doing: "stripping an engine")); post(0.4, -1.4, 2.2, .mechanic, CityAct(clip: "Strike", tool: .hammer, doing: "straightening a panel")); piece(2.6, -2.5); a.f.box(-0.45, 0.45, 0, 1.05, -0.25, 0.25, Mat.car, rgb(0.42, 0.03, 0.02)); post(2.6, -1.85, .pi, .mechanic, CityAct(clip: "Bench", doing: "looking for a spanner"))
        case .kiosk:
            let c = a.pick([rgb(0.34, 0.045, 0.035), rgb(0.05, 0.16, 0.13), rgb(0.06, 0.10, 0.26), rgb(0.50, 0.30, 0.05)]); piece(0, -1.2); a.f.box(-1.5, 1.5, 0, 0.95, 0.55, 0.75, Mat.planks, c); a.f.box(-1.6, 1.6, 0.95, 1.0, 0.42, 0.95, Mat.planks, Self.pale, bottom: true); a.f.box(-1.5, 1.5, 0, 2.5, -1.1, -1.0, Mat.planks, c * 0.8); for s in [Float(-1), 1] { a.f.box(s * 1.5 - 0.05, s * 1.5 + 0.05, 0, 2.5, -1.1, 0.75, Mat.planks, c * 0.8) }; a.f.box(-1.7, 1.7, 2.5, 2.62, -1.25, 1.3, Mat.paint, rgb(0.48, 0.46, 0.42), bottom: true)
            for i in 0..<10 { let x = -1.35 + Float(i) * 0.3; a.f.box(x, x + 0.22, 1.35, 1.35 + a.r(0.18, 0.32), -0.98, -0.80, Mat.paint, a.pick([rgb(0.5, 0.1, 0.05), rgb(0.1, 0.25, 0.4), rgb(0.55, 0.45, 0.1), rgb(0.15, 0.3, 0.12), rgb(0.55, 0.53, 0.5)])) }; a.f.box(-1.4, 1.4, 1.31, 1.35, -1.0, -0.75, Mat.planks, Self.pale, bottom: true)
            post(-0.3, -1.15, 0, .shopkeeper, CityAct(clip: "Bench", doing: "serving at the counter")); for (x, z) in [(Float(-2.1), Float(1.5)), (1.7, 1.6)] { piece(x, z); a.f.cylinder(0, 0, 0.72, 0.75, 0.42, 0.42, 18, Mat.metal, rgb(0.42, 0.42, 0.43)); a.f.cylinder(0, 0, 0, 0.72, 0.03, 0.03, 8, Mat.metal, rgb(0.2, 0.2, 0.2)); a.f.cylinder(0, 0, 0, 0.03, 0.24, 0.24, 14, Mat.metal, rgb(0.2, 0.2, 0.2)) }; post(0.1, 1.2, 0.4, .cook, CityAct(clip: "WalkCarry", load: .breadTray, doing: "carrying out an order")); posts[posts.count - 1].act.clip = "Bench"; posts[posts.count - 1].act.load = nil; posts[posts.count - 1].pos = at(-2.1, 0.85); posts[posts.count - 1].yaw = yaw; posts[posts.count - 1].act.doing = "clearing a table"
        case .printing:
            piece(0, -0.8); shed(4.8, 2.8); piece(-1.0, -0.9); for s in [Float(-1), 1] { a.f.box(s * 0.55 - 0.08, s * 0.55 + 0.08, 0, 1.95, -0.12, 0.12, Mat.timber, Self.wood) }; a.f.box(-0.65, 0.65, 1.80, 2.0, -0.14, 0.14, Mat.timber, Self.wood, bottom: true); a.f.box(-0.42, 0.42, 0.74, 0.84, -0.6, 0.7, Mat.planks, Self.pale, bottom: true); a.f.cylinder(0, 0, 1.0, 1.8, 0.06, 0.06, 10, Mat.metal, rgb(0.2, 0.2, 0.2)); a.f.box(-0.35, 0.35, 0.92, 1.02, -0.25, 0.25, Mat.planks, Self.wood, bottom: true); a.f.box(-0.30, 0.30, 0.84, 0.85, 0.28, 0.66, Mat.paint, rgb(0.62, 0.59, 0.50)); for z in [Float(-0.5), 0.6] { a.f.box(-0.38, 0.38, 0, 0.74, z - 0.05, z + 0.05, Mat.timber, Self.wood) }
            post(-1.0, 0.36, .pi, .printer, CityAct(clip: "Bench", doing: "inking type at the press")); piece(1.3, -1.0); bench(1.6, 0.7, h: 0.88); for i in 0..<5 { a.f.box(-0.7 + Float(i) * 0.3, -0.48 + Float(i) * 0.3, 0.88, 0.90 + a.r(0.02, 0.16), -0.2, 0.12, Mat.paint, rgb(0.60, 0.57, 0.49)) }; post(1.3, -0.3, .pi, .printer, CityAct(clip: "Bench", doing: "folding pages"))
        case .servers:
            for (i, x) in [Float(-1.6), -0.7, 0.2].enumerated() { piece(x, -1.2); a.f.box(-0.38, 0.38, 0, 1.9, -0.4, 0.4, Mat.car, rgb(0.05, 0.055, 0.06)); for r in 0..<9 { a.f.box(-0.30, 0.10, 0.25 + Float(r) * 0.17, 0.262 + Float(r) * 0.17, 0.40, 0.406, Mat.emissive, (r + i) % 3 == 0 ? rgb(0.1, 0.9, 0.4) : rgb(0.1, 0.5, 1), e: 1.4) } }
            piece(1.8, -0.9); a.f.cylinder(0, 0, 0, 2.0, 0.05, 0.04, 8, Mat.metal, rgb(0.4, 0.4, 0.4)); a.f.quad(V(-0.8, 1.7, 0.45), V(0.8, 1.7, 0.45), V(0.8, 2.4, -0.45), V(-0.8, 2.4, -0.45), Mat.glass, rgb(0.02, 0.03, 0.09), hint: V(0, 1, 0.6)); a.f.quad(V(-0.8, 1.68, 0.45), V(0.8, 1.68, 0.45), V(0.8, 2.38, -0.45), V(-0.8, 2.38, -0.45), Mat.metal, rgb(0.3, 0.3, 0.3), hint: V(0, -1, -0.6))
            post(-0.7, -0.28, .pi, .technician, CityAct(clip: "Upright", doing: "fitting a circuit")); post(0.9, 0.1, 2.7, .technician, CityAct(clip: "Write", tool: .stylus, load: .screen, doing: "testing the network"))
        }
    }
}

extension Array {
    /// The same elements in an order that depends only on `seed`.
    func shuffledStably(_ seed: UInt64) -> [Element] { var a = self, r = SplitMix64(seed: seed); for i in stride(from: a.count - 1, to: 0, by: -1) { a.swapAt(i, Int(r.next() % UInt64(i + 1))) }; return a }
}
