import SwiftUI

// MARK: - Snapshot of the live city state used to draw the map

struct CityMapSnapshot {
    var leader: CityLeader?
    var population: Double
    var level: Int
    var crime: Double
    var gdp: Double
    var wealthPerCapita: Double
    var happiness: Double
    var stability: Double
    var discipline: Double
    var era: Int
    var progress: Double
    var development: Double
    var foundingEra: Int
    var isCapital: Bool
    var ownerColor: Color
    var carsAllowed: Bool
    var orderliness: Double
    /// Normalised trade activity of this city (0…1): national trade links,
    /// wealth/GDP and city size determine dock and market type/scale.
    var tradeLevel: Double
    /// Current season for this city's latitude/hemisphere and its seasonal
    /// strength (higher at high latitudes, weaker near the equator).
    var season: CitySeason
    var seasonStrength: Float
    // Local weather and sun at the city, driving the 3D scene's lighting.
    var latitude: Double
    var longitude: Double
    var localSeconds: Double
    /// Day of the year, 1 = 1 January. The world itself begins on `WeatherSimulation.startDayOfYear`.
    var calendarDay: Int
    var cloudPct: Double
    var precipMM: Double
    var temperatureC: Double
    var condition: WeatherCondition
    var solarElevationDeg: Double
    /// Where the wind blows to, in metres a second: east and south.
    var wind = SIMD2<Float>(4, 2)

    /// Neutral fair-weather snapshot for the off-screen renderer (`CityShot`).
    static func sample(population: Double, development: Double) -> CityMapSnapshot {
        CityMapSnapshot(population: population, level: 5, crime: 0.05, gdp: population * 900, wealthPerCapita: 2.4,
                        happiness: 70, stability: 70, discipline: 0.7, era: Int(development),
                        progress: development - floor(development), development: development, foundingEra: 0,
                        isCapital: true, ownerColor: Theme.cyan, carsAllowed: development >= 9.45, orderliness: 0.8,
                        tradeLevel: 0.7, season: .summer, seasonStrength: 0.5, latitude: 42, longitude: 0, localSeconds: 54000,
                        calendarDay: 180, cloudPct: 15, precipMM: 0, temperatureC: 18, condition: .clear,
                        solarElevationDeg: 45)
    }
}

extension CityMapSnapshot {
    /// Days of the farming year, counted as in the northern hemisphere.
    var growDay: Double { Double(calendarDay - 1) + localSeconds / 86400 + (latitude >= 0 ? 0 : 182.5) }

    /// The region's day count starts at 1 when the world begins; this turns it into a day of the year.
    static func calendarDay(_ r: RegionInfo?) -> Int { (r?.localDay ?? 1) + Int(WeatherSimulation.startDayOfYear) }

    static func wind(_ r: RegionInfo) -> SIMD2<Float> { let a = r.windDirDeg * .pi / 180; return SIMD2(Float(-sin(a)), Float(cos(a))) * Float(r.windSpeedMS) }
    /// The same place at another moment, given in seconds of its own time since the world began.
    mutating func move(to raw: Double) {
        let d = floor(raw / 86400); localSeconds = raw - d * 86400; calendarDay = Int(d) + 1 + Int(WeatherSimulation.startDayOfYear)
        season = CitySeason.on(dayOfYear: Double(calendarDay - 1) + localSeconds / 86400, latitude: latitude)
    }
    var moment: Double { Double(calendarDay - 1 - Int(WeatherSimulation.startDayOfYear)) * 86400 + localSeconds }

    init(city c: City, nation n: Nation?, region r: RegionInfo?) {
        leader = c.leader
        population = c.population
        level = c.level
        crime = c.crimeRate ?? 0.05
        gdp = c.gdp
        wealthPerCapita = c.population > 1 ? c.gdp / c.population / 365.2425 : 0
        happiness = c.happiness
        stability = n?.stability ?? 55
        discipline = n?.attributes.discipline ?? 0.55
        let dev = n.map { CivilizationSimulation.developmentLevel(for: $0) } ?? (era: 0, progress: 0, level: 0)
        era = dev.era
        progress = dev.progress
        development = dev.level
        foundingEra = c.mapFoundingEra ?? dev.era
        isCapital = c.isCapital
        ownerColor = n?.color.uiColor ?? Theme.cyan
        carsAllowed = dev.level >= 9.45          // late Industrial Age onward
        // Discipline (with a little stability) decides how orderly the streets are.
        orderliness = clampd(0.15 + 0.65 * (n?.attributes.discipline ?? 0.55) + 0.25 * (n?.stability ?? 55) / 100.0, 0.15, 1.0)
        let linkStrength = min(1.0, (n?.tradeStrength ?? 0.0) / 2.0)
        let wealth = clampd(wealthPerCapita / 3.0, 0.0, 1.0)
        let cityScale = clampd(log10(max(c.population, 100.0) / 100.0) / 3.0, 0.0, 1.0)
        tradeLevel = clampd(0.10 + 0.50 * linkStrength + 0.25 * wealth + 0.15 * cityScale + (c.isCapital ? 0.10 : 0.0), 0.04, 1.0)
        latitude = r?.lat ?? c.lat
        longitude = r?.lon ?? c.lon
        localSeconds = r?.localSeconds ?? 43200
        calendarDay = Self.calendarDay(r)
        season = CitySeason.on(dayOfYear: Double(calendarDay - 1) + localSeconds / 86400, latitude: latitude)
        seasonStrength = Float(clampd((abs(latitude) - 8.0) / 55.0, 0.12, 1.0))
        cloudPct = r?.cloudPct ?? 20
        precipMM = r?.precipMM ?? 0
        temperatureC = r?.tempC ?? 15
        condition = r?.condition ?? .clear
        solarElevationDeg = r?.solarElevationDeg ?? 35
        if let r { wind = Self.wind(r) }
    }
}

/// Where the city lies and what it is like there right now: weather, temperature, local time and season.
struct CityConditionsCard: View {
    let lat: Double, lon: Double
    let snapshot: CityMapSnapshot
    let region: RegionInfo?

    private var season: (name: String, symbol: String, tint: Color) {
        switch snapshot.season {
        case .winter: return ("Winter", "snowflake", Theme.cyan)
        case .spring: return ("Spring", "leaf.fill", Theme.green)
        case .summer: return ("Summer", "sun.max.fill", Theme.amber)
        case .autumn: return ("Autumn", "wind", Theme.coral)
        }
    }

    var body: some View {
        let now = region.map(displayCondition) ?? (title: snapshot.condition.displayName, symbol: snapshot.condition.symbolName, tint: Theme.text)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: now.symbol).font(.system(size: 24, weight: .semibold)).foregroundColor(now.tint).frame(width: 34)
                VStack(alignment: .leading, spacing: 1) {
                    caption("CURRENT CONDITIONS")
                    Text(now.title).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 4)
                Text(String(format: "%.1f°C", snapshot.temperatureC)).font(.system(size: 20, weight: .heavy, design: .rounded)).monospacedDigit().foregroundColor(Theme.text)
            }
            Divider().overlay(Color.white.opacity(0.08))
            HStack(alignment: .top, spacing: 8) {
                fact("LOCAL TIME", formatLocalClock(snapshot.localSeconds, withSeconds: false), "clock.fill", Theme.cyan)
                fact("SEASON", season.name, season.symbol, season.tint)
            }
            HStack(alignment: .top, spacing: 8) {
                fact("LATITUDE", formatCoordinate(lat, positive: "N", negative: "S"), "arrow.up.and.down", Theme.dim)
                fact("LONGITUDE", formatCoordinate(lon, positive: "E", negative: "W"), "arrow.left.and.right", Theme.dim)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.cyan.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.cyan.opacity(0.18), lineWidth: 0.8))
    }

    private func caption(_ s: String) -> some View {
        Text(s).font(.system(size: 8.2, weight: .bold, design: .rounded)).tracking(1.25).foregroundColor(Theme.faint)
    }
    private func fact(_ label: String, _ value: String, _ symbol: String, _ tint: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundColor(tint).frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                caption(label)
                Text(value).font(.system(size: 13, weight: .bold, design: .rounded)).monospacedDigit().foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - City map window content (3D city view + live details)

struct CityMapWindowView: View {
    @StateObject private var camera = CitySceneView.Camera()
    /// The column beside the city shows its people instead of its figures.
    @StateObject private var people = Held(CityResidents.first)
    @EnvironmentObject var app: AppState

    private func wealthTier(_ perCapita: Double) -> (String, Color) {
        if perCapita >= 3.2 { return ("Wealthy", Theme.green) }
        if perCapita >= 1.9 { return ("Prosperous", Theme.cyan) }
        if perCapita >= 1.1 { return ("Modest", Theme.amber) }
        return ("Poor", Theme.coral)
    }

    private func crimeTier(_ crime: Double) -> (String, Color) {
        if crime <= 0.06 { return ("Low", Theme.green) }
        if crime <= 0.14 { return ("Moderate", Theme.amber) }
        return ("High", Theme.coral)
    }

    private func orderTier(_ orderliness: Double) -> String {
        if orderliness >= 0.78 { return "High — people walk in tidy lanes and steady streams" }
        if orderliness >= 0.58 { return "Moderate — mostly orderly, with some loitering" }
        return "Low — many people loiter in the streets and squares"
    }

    private func sideName(_ side: Int, for3D: Bool = true) -> String {
        switch side {
        case 0: return "south"
        case 1: return "east"
        case 2: return "north"
        default: return "west"
        }
    }

    var body: some View {
        ZStack {
            Color(red: 0.045, green: 0.055, blue: 0.085).ignoresSafeArea()
            if let id = app.cityMapCityID, let ci = app.cities.firstIndex(where: { $0.id == id }), let layout = app.cityMapLayout {
                let c = app.cities[ci]
                let nation: Nation? = (c.ownerIndex >= 0 && c.ownerIndex < app.nations.count) ? app.nations[c.ownerIndex] : nil
                let founder: Nation? = (c.founderIndex >= 0 && c.founderIndex < app.nations.count) ? app.nations[c.founderIndex] : nil
                let snap = CityMapSnapshot(city: c, nation: nation, region: app.cityMapRegion)
                let ownerColor = nation?.color.uiColor ?? Theme.cyan
                let cityTaxRate = nation?.taxRate(in: c) ?? 0, taxed = nation?.hasTreasury ?? false
                let crime = snap.crime
                let crimeT = crimeTier(crime)
                let wealthT = wealthTier(snap.wealthPerCapita)
                let eraName = TechTree.eraName(min(max(snap.era, 0), TechTree.eras.count - 1))
                let (harbourName, harbourText) = CityHarbour.about(layout: layout, development: snap.development, population: snap.population)
                let foundingEraName = TechTree.eraName(min(max(layout.foundingEra, 0), TechTree.eras.count - 1))
                let styleCounts: (current: Int, older: Int, newer: Int) = {
                    var older = 0, current = 0, newer = 0
                    for b in layout.blocks {
                        let s = CityMapLayout.styleEra(for: b, development: snap.development, foundingEra: layout.foundingEra)
                        if s < snap.era { older += 1 } else if s > snap.era { newer += 1 } else { current += 1 }
                    }
                    return (current, older, newer)
                }()
                let stationEra: Int? = layout.stationBlock.map { idx in
                    CityMapLayout.styleEra(for: layout.blocks[idx], development: snap.development, foundingEra: layout.foundingEra)
                }
                let stationActive = (stationEra ?? 0) >= 9
                let airportEra: Int? = layout.airportBlocks.first.map { idx in
                    layout.airportBlocks.map { CityMapLayout.styleEra(for: layout.blocks[$0], development: snap.development, foundingEra: layout.foundingEra) }.min() ?? 0
                }
                let airportActive = (airportEra ?? 0) >= 10
                let loiterCount = max(0, Int((crime - 0.015) * 95.0))
                let waterKind = layout.waterKind
                let totalBlocks = max(layout.blocks.count, 1)
                let occupied = c.founderIndex != c.ownerIndex
                let settlementColor: Color = layout.settlementClass == .village ? Theme.green
                    : (layout.settlementClass == .town ? Theme.amber : Theme.cyan)
                let placeWord = layout.settlementClass.title.lowercased()

                VStack(alignment: .leading, spacing: 0) {
                    // Header (below the transparent title bar).
                    HStack(alignment: .center, spacing: 10) {
                        Circle().fill(ownerColor).frame(width: 16, height: 16)
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                        if let l = c.leader { LeaderPortraitButton(leader: l, size: 44) { app.meetLeader(of: c.id) } }
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 7) {
                                Text(c.name)
                                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                                    .foregroundColor(Theme.text)
                                    .lineLimit(1)
                                TinyChip(text: layout.settlementClass.title, color: settlementColor)
                                if c.isCapital { TinyChip(text: "CAPITAL", color: Theme.amber) }
                                if c.wasCapital && !c.isCapital { TinyChip(text: "FORMER CAPITAL", color: Theme.dim) }
                                if occupied { TinyChip(text: "OCCUPIED", color: Theme.coral) }
                                if (c.siegeProgress ?? 0) > 0 { TinyChip(text: "UNDER SIEGE", color: Theme.coral) }
                            }
                            Text("\(nation?.name ?? "Unclaimed")\(nation.map { " · \($0.government.displayName)" } ?? "") · level \(c.level) \(placeWord) · founded \(civilYearLabel(elapsedDays: c.foundedDay))")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.dim)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 6)
                        HStack(spacing: 8) {
                            headline("POPULATION", formatCompactNumber(c.population), Theme.text)
                            headline("CRIME", "\(Int((crime * 100).rounded()))%", crimeT.1)
                            headline("WEALTH", String(format: "%.1f", snap.wealthPerCapita), wealthT.1)
                            headline("ERA", eraName, Theme.cyan)
                        }
                    }
                    .padding(.top, 30)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 10)

                    Divider().overlay(Color.white.opacity(0.08))

                    HStack(alignment: .top, spacing: 0) {
                        // Live 3D city.
                        VStack(alignment: .leading, spacing: 6) {
                            ZStack(alignment: .bottomLeading) {
                                CitySceneView(layout: layout, snapshot: snap, camera: camera)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
                                    .overlay(alignment: .topTrailing) {
                                        Text((app.paused ? "PAUSED · " : "") + "CLICK A PERSON TO FOLLOW AND TALK TO THEM · ARROW KEYS OR DRAG TO MOVE · RIGHT-DRAG TO ROTATE · SCROLL TO ZOOM · DOUBLE-CLICK TO RESET")
                                            .font(.system(size: 8.2, weight: .bold, design: .rounded))
                                            .tracking(0.8).lineLimit(1).minimumScaleFactor(0.7)
                                            .foregroundColor(Color.white.opacity(0.72))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 5)
                                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.42)))
                                            .padding(10)
                                    }
                                    .overlay(alignment: .topLeading) {
                                        CityPersonCard(place: CityPlace(city: c, nation: nation, layout: layout, wars: app.civWarHistory, era: snap.era, wealth: snap.wealthPerCapita), day: app.civilDays, clock: formatLocalClock(snap.localSeconds), soul: { app.soul($0) }, voice: app.aiProvider.isOn, say: { app.speakToPerson(cityID: c.id, life: $0, text: $1) },
                                                       leaderTalk: { app.meetLeader(of: c.id) }, visit: { app.visit($0) }, faith: { id in app.faiths.first { $0.id == id }?.name })
                                            .onReceive(SoulTalk.shared.$open.combineLatest(SoulTalk.shared.$watching)) { app.personTalkChanged($0 || $1) }.onDisappear { app.personTalkChanged(false) }
                                            .padding(.horizontal, 10).padding(.top, 34).padding(.bottom, 40)
                                    }
                                    .overlay(alignment: .bottomTrailing) { VStack(alignment: .trailing, spacing: 8) { HappeningPanel(); SoundControl() }.padding(10) }
                                    .overlay(alignment: .bottomLeading) {
                                        HStack(spacing: 10) {
                                            legend(ownerColor, "buildings")
                                            legend(col(0.86, 0.60, 0.42), "people")
                                            if snap.carsAllowed { legend(col(0.80, 0.82, 0.86), "cars") }
                                            if loiterCount > 0 { legend(col(0.42, 0.22, 0.22), "loiterers") }
                                            if !layout.farms.isEmpty { legend(col(0.80, 0.66, 0.30), "farms") }
                                            if waterKind > 0 { legend(col(0.20, 0.52, 0.70), "harbour") }
                                            if stationActive { legend(col(0.86, 0.84, 0.70), "railway") }
                                            if airportActive { legend(col(0.70, 0.78, 0.90), "airport") }
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.42)))
                                        .padding(10)
                                    }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Era transition: \(eraName) · \(Int((snap.progress * 100).rounded()))% through the era · \(styleCounts.current) parcels at \(eraName) style, \(styleCounts.older) older, \(styleCounts.newer) already restyled")
                                    .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                                    .foregroundColor(Theme.dim)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                Text("Sunlight: \(snap.condition.displayName) · cloud \(Int(snap.cloudPct.rounded()))% · sun \(Int(snap.solarElevationDeg.rounded()))° \(snap.solarElevationDeg > 0 ? "above horizon" : "below horizon") · \(formatLocalClock(snap.localSeconds, withSeconds: false)) local · \(String(format: "%.1f°C", snap.temperatureC))")
                                    .font(.system(size: 9.0, weight: .semibold, design: .rounded))
                                    .foregroundColor(Theme.faint)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                CitySettlementLine(layout: layout, snapshot: snap, color: settlementColor)
                            }
                            .padding(.horizontal, 2)
                        }
                        .padding(.leading, 16)
                        .padding(.top, 12)
                        .padding(.bottom, 12)
                        .padding(.trailing, 10)

                        Divider().overlay(Color.white.opacity(0.08))

                        // City details column, or everyone who lives here.
                        VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 5) { side(layout.settlementClass.title.capitalized, "building.2.fill", false); side("People", "person.2.fill", true) }.padding(.horizontal, 12).padding(.top, 12)
                        if people.value {
                            CityPeopleList(place: CityPlace(city: c, nation: nation, layout: layout, wars: app.civWarHistory, era: snap.era, wealth: snap.wealthPerCapita), day: app.civilDays, population: c.population, leader: c.leader, souls: (c.souls ?? []).reduce(0) { $0 &* 31 &+ $1.stamp &+ 1 },
                                           soul: { app.soul($0) }, meetLeader: { if let l = c.leader { camera.followLeader(l.id) }; app.meetLeader(of: c.id) }).equatable().padding(.horizontal, 12).padding(.bottom, 12)
                        } else {
                        ScrollView(.vertical, showsIndicators: true) {
                            VStack(alignment: .leading, spacing: 9) {
                                CityConditionsCard(lat: c.lat, lon: c.lon, snapshot: snap, region: app.cityMapRegion)
                                if let l = c.leader {
                                    CityLeaderCard(leader: l, day: app.civilDays, open: { app.meetLeader(of: c.id) },
                                                   follow: { camera.followLeader(l.id) }, choose: { app.choosingLeader = true })
                                }
                                CityFaithCard(city: c, faiths: app.faiths, layout: app.cityMapLayout, snapshot: snap, day: app.civilDays, introduce: { app.openFaith(.new, in: c.id) }, teach: { app.faithDesk = .teach($0.id) }, record: { app.faithDesk = .record }, canonize: { app.openFaith(.saint($0.id), in: c.id) })
                                CityVenuesCard(city: c, era: nation?.era ?? 0, day: app.civilDays)
                                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                                    CivStatTile(label: "Population", value: formatCompactNumber(c.population), sub: "level \(c.level) · \(formatAnnualGrowth((c.birthRate ?? 0) - (c.deathRate ?? 0)))")
                                    CivStatTile(label: "Crime rate", value: "\(Int((crime * 100).rounded()))%", sub: crimeT.0, tint: crimeT.1)
                                    CivStatTile(label: "Wealth", value: String(format: "%.2f", snap.wealthPerCapita), sub: "gold per person/day · \(wealthT.0)", tint: wealthT.1)
                                    CivStatTile(label: "City GDP", value: formatCompactNumber(c.gdp), sub: "gold per year", tint: Theme.amber)
                                    CivStatTile(label: "City tax", value: taxed ? "\(Int((cityTaxRate * 100).rounded()))%" : "None", sub: !taxed ? "no taxation yet" : c.taxRate != nil ? "own rate set by AI" : "national rate", tint: Theme.amber)
                                    CivStatTile(label: "Happiness", value: "\(Int(c.happiness.rounded()))%", sub: c.happiness > 68 ? "content" : (c.happiness > 42 ? "restless" : "unhappy"), tint: c.happiness > 68 ? Theme.green : (c.happiness > 42 ? Theme.text : Theme.coral))
                                    CivStatTile(label: "Food supply", value: String(format: "%.1f", c.foodShare), sub: "food per day")
                                    CivStatTile(label: "Defense", value: formatCompactNumber(c.defense ?? (80.0 + c.population * 0.16 + (nation.map { min($0.bonuses.military, 6.0) * 45.0 + $0.attributes.strength * 80.0 } ?? 0))), sub: c.wallsName ?? "garrison · no walls")
                                    CivStatTile(label: "Founded", value: civilYearLabel(elapsedDays: c.foundedDay), sub: "by \(founder?.name ?? "unknown founders")")
                                }

                                // Taxes and city expenses: visible as soon as the city is clicked.
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("TAXES & CITY EXPENSES · GOLD PER DAY")
                                        .font(.system(size: 8.2, weight: .bold, design: .rounded))
                                        .tracking(1.25)
                                        .foregroundColor(Theme.faint)
                                    if taxed {
                                    let cityTax = c.taxIncomePerDay ?? 0
                                    let cityMaint = c.maintenancePerDay ?? 0
                                    let infra = c.infrastructureExpenses ?? InfrastructureExpenses()
                                    budgetLine("Taxes from this city (GDP @ \(Int((cityTaxRate * 100).rounded()))%)", value: cityTax, expense: false)
                                    budgetLine("City maintenance", value: cityMaint, expense: true)
                                    budgetLine("Footpaths", value: infra.footpaths, expense: true)
                                    budgetLine("Roads & transport", value: infra.roads, expense: true)
                                    budgetLine("Water supply", value: infra.waterSupply, expense: true)
                                    budgetLine("Power plants & grid", value: infra.powerPlants, expense: true)
                                    budgetLine("City walls & defences", value: infra.walls, expense: true)
                                    let schoolUp = infra.schools + infra.colleges + infra.universities
                                    if schoolUp > 0 { budgetLine("Schools, colleges & universities", value: schoolUp, expense: true) }
                                    if infra.hospitals > 0 { budgetLine("Hospitals", value: infra.hospitals, expense: true) }
                                    if infra.parks > 0 { budgetLine("Parks", value: infra.parks, expense: true) }
                                    if infra.banks > 0 { budgetLine("Banks", value: infra.banks, expense: true) }
                                    if infra.civic > 0 { budgetLine("Civic buildings", value: infra.civic, expense: true) }
                                    if infra.docks > 0 { budgetLine("Docks", value: infra.docks, expense: true) }
                                    if infra.venues > 0 { budgetLine("Places that draw people", value: infra.venues, expense: true) }
                                    Divider().overlay(Color.white.opacity(0.08))
                                    let cityNet = cityTax - cityMaint - infra.total
                                    HStack(spacing: 6) {
                                        Text("CITY BALANCE")
                                            .font(.system(size: 8.4, weight: .heavy, design: .rounded))
                                            .tracking(0.8)
                                            .foregroundColor(Theme.text)
                                        Spacer(minLength: 0)
                                        Text("\(formatGoldPerDay(cityNet))/day")
                                            .font(.system(size: 11.2, weight: .heavy, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundColor(cityNet >= 0 ? Theme.green : Theme.coral)
                                    }
                                    }
                                    if let mig = c.netMigrationPerDay {
                                        HStack(spacing: 6) {
                                            Text("NET MIGRATION FROM TAXES & LIVING CONDITIONS")
                                                .font(.system(size: 7.8, weight: .heavy, design: .rounded))
                                                .tracking(0.6)
                                                .foregroundColor(Theme.faint)
                                            Spacer(minLength: 0)
                                            Text("\(mig >= 0 ? "+" : "−")\(String(format: "%.2f", abs(mig)))/day")
                                                .font(.system(size: 10.2, weight: .bold, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundColor(mig >= 0 ? Theme.green : Theme.coral)
                                        }
                                    }
                                    Text(taxed ? "Taxes from this city go into the national treasury; its maintenance and built facilities (footpaths, roads, water, power, defences, schools, colleges, universities, hospitals, parks, banks, civic buildings and docks) are paid from the national treasury through daily upkeep and one-off construction costs. New facilities are built only when the treasury can pay; unpaid upkeep closes them. Higher city taxes push residents out (emigration) and lower births; lower taxes attract immigrants and raise births — the AI sets each city's rate to balance population between crowded and roomy cities. National expenses — military, administration, education, health care, religion/culture, law and order, welfare and science — are shown in the nation's Government Budget." : nation.map(noTreasuryText) ?? "")
                                        .font(.system(size: 8.7, weight: .medium))
                                        .foregroundColor(Theme.faint)
                                        .lineSpacing(1.15)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.amber.opacity(0.05)))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.amber.opacity(0.16), lineWidth: 0.8))

                                // Era transition.
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("ERA & ARCHITECTURE")
                                        .font(.system(size: 8.2, weight: .bold, design: .rounded)).tracking(1.25).foregroundColor(Theme.faint)
                                    HStack(spacing: 5) {
                                        Text("\(eraName) · \(Int((snap.progress * 100).rounded()))% into the era")
                                            .font(.system(size: 10.2, weight: .bold, design: .rounded))
                                            .foregroundColor(Theme.text)
                                        Spacer(minLength: 0)
                                        Text("next: \(TechTree.eraName(min(snap.era + 1, TechTree.eras.count - 1)))")
                                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                                            .foregroundColor(Theme.faint)
                                    }
                                    CivProgressBar(fraction: snap.progress, color: Theme.cyan, height: 4)
                                    Text("The era change is gradual: \(styleCounts.older) of \(totalBlocks) parcels still show an earlier style, \(styleCounts.current) are of the current era and \(styleCounts.newer) have already adopted the coming era. Each parcel restyles at its own time around the change, and the new buildings rise over a few seconds — never all at once.")
                                        .font(.system(size: 8.9, weight: .medium))
                                        .foregroundColor(Theme.faint)
                                        .lineSpacing(1.15)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text("Housing ranges from mud huts, tents and thatched cottages through timber-framed townhouses, brick terraces and apartment slabs to glass towers — each block in the style of its own era.")
                                        .font(.system(size: 8.6, weight: .medium))
                                        .foregroundColor(Theme.faint.opacity(0.9))
                                        .lineSpacing(1.1)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text("The city is lit by the sun alone: its angle follows latitude, local time and season, casting real shadows. Cloud dims it, rain and snow grey the air and lay haze, snow settles on roofs; after dark or in heavy storm, electric windows, street lamps, neon signs, headlights, the lighthouse and open fires light the scene.")
                                        .font(.system(size: 8.6, weight: .medium))
                                        .foregroundColor(Theme.faint.opacity(0.9))
                                        .lineSpacing(1.1)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.04)))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))

                                // Waterfront, rail and airport.
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("WATERFRONT & TRANSPORT")
                                        .font(.system(size: 8.2, weight: .bold, design: .rounded)).tracking(1.25).foregroundColor(Theme.faint)
                                    if waterKind == 1 {
                                        Text("\(harbourName) — riverside")
                                            .font(.system(size: 10.0, weight: .bold, design: .rounded))
                                            .foregroundColor(Theme.cyan)
                                        Text("The river bends past the \(sideName(layout.waterSide)) side, following its course on the world map. \(harbourText)")
                                            .font(.system(size: 8.9, weight: .medium))
                                            .foregroundColor(Theme.faint)
                                            .lineSpacing(1.15)
                                            .fixedSize(horizontal: false, vertical: true)
                                    } else if waterKind == 2 {
                                        Text("\(harbourName) — sea coast")
                                            .font(.system(size: 10.0, weight: .bold, design: .rounded))
                                            .foregroundColor(Theme.cyan)
                                        Text("The sea lies to the \(sideName(layout.waterSide)), with the bays and headlands of this coast on the world map. \(harbourText)")
                                            .font(.system(size: 8.9, weight: .medium))
                                            .foregroundColor(Theme.faint)
                                            .lineSpacing(1.15)
                                            .fixedSize(horizontal: false, vertical: true)
                                    } else {
                                        Text("Inland city — no waterfront")
                                            .font(.system(size: 10.0, weight: .bold, design: .rounded))
                                            .foregroundColor(Theme.dim)
                                    }
                                    Divider().overlay(Color.white.opacity(0.06)).padding(.vertical, 2)
                                    HStack(spacing: 5) {
                                        Image(systemName: "tram.fill").font(.system(size: 9, weight: .semibold)).foregroundColor(stationActive ? Theme.green : Theme.faint).frame(width: 14)
                                        Text(layout.stationBlock == nil ? "Railway: no site" : (stationActive ? "Railway station — platform, canopy, clock tower and a running train" : "Railway site reserved — the station opens in the Industrial Age"))
                                            .font(.system(size: 9.1, weight: .semibold, design: .rounded))
                                            .foregroundColor(stationActive ? Theme.text : Theme.faint)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    HStack(spacing: 5) {
                                        Image(systemName: "airplane").font(.system(size: 9, weight: .semibold)).foregroundColor(airportActive ? Theme.green : Theme.faint).frame(width: 14)
                                        Text(layout.airportBlocks.isEmpty ? "Airport: town too small for an airfield" : (airportActive ? "Airport — runway, taxiway, terminal, control tower, hangars and aircraft" : "Airport site reserved — the airfield opens in the Electric Age"))
                                            .font(.system(size: 9.1, weight: .semibold, design: .rounded))
                                            .foregroundColor(airportActive ? Theme.text : Theme.faint)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.04)))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))

                                // People & movement.
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("PEOPLE & MOVEMENT")
                                        .font(.system(size: 8.2, weight: .bold, design: .rounded)).tracking(1.25).foregroundColor(Theme.faint)
                                    Text("Discipline \(Int(snap.discipline * 100)) · orderliness \(Int((snap.orderliness * 100).rounded()))%")
                                        .font(.system(size: 10.2, weight: .bold, design: .rounded))
                                        .foregroundColor(Theme.text)
                                    Text(orderTier(snap.orderliness) + ". " + (snap.carsAllowed ? "Motor cars share the streets in this age." : "No cars yet in this age — everyone is on foot."))
                                        .font(.system(size: 8.9, weight: .medium))
                                        .foregroundColor(Theme.faint)
                                        .lineSpacing(1.15)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.04)))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))

                                CityJobsCard(layout: layout, snap: snap)

                                // Population & origins.
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("POPULATION & ORIGINS")
                                        .font(.system(size: 8.2, weight: .bold, design: .rounded)).tracking(1.25).foregroundColor(Theme.faint)
                                    if let br = c.birthRate, let dr = c.deathRate {
                                        Text(String(format: "Born %.1f%% a year · dying %.1f%% a year · net %+.2f%%/yr", br * 100, dr * 100, (br - dr) * 100))
                                            .font(.system(size: 9.3, weight: .semibold, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundColor((br - dr) >= 0 ? Theme.green : Theme.coral)
                                    }
                                    if occupied {
                                        Text("\(nation?.name ?? "Conquerors") \(Int(((1.0 - c.founderShare) * 100).rounded()))% · original \(founder?.name ?? "founders") \(Int((c.founderShare * 100).rounded()))%")
                                            .font(.system(size: 9.4, weight: .bold, design: .rounded))
                                            .foregroundColor(Theme.text)
                                        CivProgressBar(fraction: 1.0 - c.founderShare, color: ownerColor, height: 6)
                                    } else {
                                        Text("Original population: \(Int((c.founderShare * 100).rounded()))% \(founder?.name ?? "founders")")
                                            .font(.system(size: 9.4, weight: .bold, design: .rounded))
                                            .foregroundColor(Theme.text)
                                    }
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.04)))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))

                                // Food, buildings and history.
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("FOOD, BUILDINGS & HISTORY")
                                        .font(.system(size: 8.2, weight: .bold, design: .rounded)).tracking(1.25).foregroundColor(Theme.faint)
                                    Text((nation?.crops ?? []).isEmpty ? "Food basket: no harvests recorded" : "Food basket: " + (nation?.crops ?? []).joined(separator: ", "))
                                        .font(.system(size: 9.6, weight: .bold, design: .rounded))
                                        .foregroundColor(Theme.green)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text(layout.farms.isEmpty
                                         ? (layout.farming ? "This \(placeWord) has no fields of its own." : "No fields around this \(placeWord): farming has not been discovered yet.")
                                         : "Fields around this \(placeWord): \(layout.grown.joined(separator: ", ")) · \(layout.farms.count) farm plot\(layout.farms.count == 1 ? "" : "s") (a village is mostly small houses and farms; a town has fewer farms and more houses; a city has almost none)")
                                        .font(.system(size: 8.9, weight: .bold, design: .rounded))
                                        .foregroundColor(Theme.amber)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if let mix = nation?.foodMix {
                                        Text(mix)
                                            .font(.system(size: 8.8, weight: .bold, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundColor(Theme.cyan)
                                    }
                                    Text(c.buildings.joined(separator: "  ·  "))
                                        .font(.system(size: 9.1, weight: .semibold, design: .rounded))
                                        .foregroundColor(Theme.cyan)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if let f = c.facilities {
                                        Text("Built facilities: \(f.schools) schools · \(f.colleges) colleges · \(f.universities) universities · \(f.hospitals) hospitals · \(f.water) water level · \(f.power) power level · \(f.roads) roads · \(f.paths) paths · \(f.parks) parks · \(f.banks) banks · \(f.civic) civic · \(f.docks) docks · \(f.defenses) defences")
                                            .font(.system(size: 8.6, weight: .semibold, design: .rounded))
                                            .foregroundColor(Theme.dim)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    Text(c.captureCount == 0 ? "Never captured — held by the \(founder?.name ?? "founders") since founding." : "Captured \(c.captureCount) \(c.captureCount == 1 ? "time" : "times")\(c.lastCapturedDay.map { " · last in \(civilYearLabel(elapsedDays: $0))" } ?? "").")
                                        .font(.system(size: 8.9, weight: .medium))
                                        .foregroundColor(Theme.faint)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if let tech = c.lastCapturedTech, !tech.isEmpty {
                                        Text("Research inherited on last capture: \(tech)")
                                            .font(.system(size: 8.9, weight: .bold, design: .rounded))
                                            .foregroundColor(Theme.cyan)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    if c.founderIndex != c.ownerIndex, let u = c.unrest, u > 0.06 {
                                        Text("Unrest in the foreign-origin quarters: \(Int((u * 100).rounded()))%")
                                            .font(.system(size: 8.9, weight: .semibold, design: .rounded))
                                            .foregroundColor(Theme.amber)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    if let rd = c.lastRevoltDay, let ri = c.lastRevoltNationIndex, ri >= 0, ri < app.nations.count {
                                        Text("Revolted back to \(app.nations[ri].name) in \(civilYearLabel(elapsedDays: rd)).")
                                            .font(.system(size: 8.9, weight: .bold, design: .rounded))
                                            .foregroundColor(Theme.green)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    Text("Map saved for this city: seed \(String(format: "%08llX", layout.seed & 0xFFFF_FFFF)), size \(layout.sizeClass), core built in the \(foundingEraName). Its irregular \(layout.blocks.count)-parcel street web has a seeded organic shape and winding lanes. Population decides the settlement class and changes it progressively: under 500 people it is a village of small houses and farms laced with earth pathways (no engineered roads); 500 to 2,999 is a town with more houses and fewer farms and lanes; 3,000+ is a city with almost no farms and full urban infrastructure. Its crops are specific to its biome and saved seed, so they are the same on every visit. Streets begin as muddy tracks, are cobbled in the medieval and early modern ages and paved in the industrial age; each at its own time, like the buildings.")
                                        .font(.system(size: 8.4, weight: .medium))
                                        .foregroundColor(Theme.faint.opacity(0.9))
                                        .lineSpacing(1.1)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.04)))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
                            }
                            .padding(12).padding(.top, -3)
                        }
                        }
                        }
                        .frame(width: 318)
                        .background(Color.black.opacity(0.18))
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "building.2.fill").font(.system(size: 28)).foregroundColor(Theme.faint)
                    Text("Click a city or town on the globe to open its map.")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundColor(Theme.dim)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Draggable strip over the transparent title bar so the popup can be
            // moved anywhere on screen.
            VStack(spacing: 0) {
                WindowDragHandle().frame(height: 34)
                Spacer(minLength: 0)
            }

            if app.talkingToLeader, let id = app.cityMapCityID, let c = app.cities.first(where: { $0.id == id }), let l = c.leader {
                LeaderPage(city: c, leader: l, nation: app.nations.indices.contains(c.ownerIndex) ? app.nations[c.ownerIndex] : nil, close: { app.talkingToLeader = false })
            }
            if app.choosingLeader, let id = app.cityMapCityID, let c = app.cities.first(where: { $0.id == id }) {
                LeaderChooser(place: c.name, leader: c.leader, candidates: c.leaderCandidates ?? [], day: app.civilDays, pick: { app.selectCityLeader(cityID: id, candidateID: $0.id); app.choosingLeader = false }, close: { app.choosingLeader = false })
            }
            if let desk = app.faithDesk, let id = app.cityMapCityID, let c = app.cities.first(where: { $0.id == id }) {
                let old: Faith? = { if case .teach(let f) = desk { return app.faiths.first { $0.id == f } }; return nil }()
                switch desk {
                case .record: FaithRecord(city: c, cities: app.cities, faiths: app.faiths, day: app.civilDays, canonize: { app.openFaith(.saint($0.id), in: id) }, close: { app.faithDesk = nil })
                case .saint(let f): SaintChooser(faith: app.faiths.first { $0.id == f }?.name ?? "", city: c.name, people: app.saintCandidates, day: app.civilDays, pick: { app.canonize($0, faith: f, in: id); app.faithDesk = nil }, close: { app.faithDesk = nil })
                default: FaithDesigner(city: c, existing: old, biome: app.cityMapLayout?.biome ?? .temperateForest, era: app.nations.indices.contains(c.ownerIndex) ? app.nations[c.ownerIndex].era : 0, people: app.saintCandidates, day: app.civilDays, done: { app.bringFaith($0, to: id, saint: $1); app.faithDesk = nil }, close: { app.faithDesk = nil }).id("\(desk)")
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func side(_ t: String, _ symbol: String, _ on: Bool) -> some View {
        Button { people.value = on } label: {
            Label(t, systemImage: symbol).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(people.value == on ? .black : Theme.dim).frame(maxWidth: .infinity).frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(people.value == on ? Theme.cyan : Color.white.opacity(0.07))).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func headline(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(label)
                .font(.system(size: 7.6, weight: .bold, design: .rounded))
                .tracking(1.1)
                .foregroundColor(Theme.faint)
            Text(value)
                .font(.system(size: 14.5, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(minWidth: 62, alignment: .trailing)
    }

    private func legend(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label).font(.system(size: 8.8, weight: .semibold, design: .rounded)).foregroundColor(Theme.faint)
        }
    }

    private func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> Color {
        Color(red: Double(r), green: Double(g), blue: Double(b))
    }
}

/// What the people of a place do for a living.
struct CityJobsCard: View {
    let layout: CityMapLayout, snap: CityMapSnapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            let jobs = CityJobs.summary(layout: layout, era: min(13, max(layout.foundingEra, Int(snap.development))), population: snap.population)
            Text("PROFESSIONS")
                .font(.system(size: 8.2, weight: .bold, design: .rounded)).tracking(1.25).foregroundColor(Theme.faint)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], alignment: .leading, spacing: 2.5) {
                ForEach(jobs, id: \.name) { j in
                    HStack(spacing: 4) {
                        Text(j.name).foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 2)
                        Text(j.count.formatted()).monospacedDigit().foregroundColor(Theme.amber)
                    }
                    .font(.system(size: 9.0, weight: .semibold, design: .rounded))
                }
            }
            Text("Zoom in on a person to see their trade and what they are doing.")
                .font(.system(size: 8.6, weight: .medium)).foregroundColor(Theme.faint).fixedSize(horizontal: false, vertical: true)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
    }
}
