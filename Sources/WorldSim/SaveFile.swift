import Foundation
import simd

/// Reads and writes the Markdown save file.
///
/// A save is a single `.md` document: a human-readable record of the whole game
/// (world, atmosphere, clock, camera, weather, pinned places, resources, nations,
/// cities, wars, research) followed by a fenced `worldsim-state` block holding the
/// complete machine-readable state. Loading the file restores every detail exactly.
enum SaveFile {
    static let payloadFence = "worldsim-state"
    static let formatVersion = 1

    // MARK: - Machine state block

    /// Encodes the full session snapshot as zlib-compressed binary property list,
    /// base64-encoded and wrapped at 76 columns.
    static func encodeState(_ session: PersistedSession) -> String? {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let data = try? encoder.encode(session) else { return nil }
        let payload: Data
        if let z = try? (data as NSData).compressed(using: .zlib) as Data, !z.isEmpty {
            payload = z
        } else {
            payload = data
        }
        return payload.base64EncodedString(options: [.lineLength76Characters, .endLineWithLineFeed])
    }

    /// Decodes a base64 state block back into a session snapshot.
    static func decodeState(_ base64: String) -> PersistedSession? {
        let cleaned = base64.filter { !$0.isWhitespace }
        guard let raw = Data(base64Encoded: cleaned, options: .ignoreUnknownCharacters), !raw.isEmpty else { return nil }
        let data: Data
        if let d = try? (raw as NSData).decompressed(using: .zlib) as Data, !d.isEmpty {
            data = d
        } else {
            data = raw
        }
        return try? PropertyListDecoder().decode(PersistedSession.self, from: data)
    }

    /// Returns the concatenated text of the `worldsim-state` fenced code block.
    static func extractStateBlock(fromMarkdown text: String) -> String? {
        var collecting = false
        var payload: [String] = []
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if !collecting {
                if trimmed.hasPrefix("```" + payloadFence) { collecting = true }
            } else {
                if trimmed.hasPrefix("```") { break }
                payload.append(trimmed)
            }
        }
        let joined = payload.joined()
        return joined.isEmpty ? nil : joined
    }

    /// Decodes the session snapshot embedded in a Markdown save file.
    static func decodeSession(fromMarkdown text: String) -> PersistedSession? {
        guard let block = extractStateBlock(fromMarkdown: text) else { return nil }
        return decodeState(block)
    }

    // MARK: - Formatting helpers

    private static func f(_ v: Double, _ digits: Int = 1) -> String {
        String(format: "%.\(digits)f", v)
    }

    private static func coord(_ lat: Double, _ lon: Double) -> String {
        "\(formatCoordinate(lat, positive: "N", negative: "S")), \(formatCoordinate(lon, positive: "E", negative: "W"))"
    }

    private static func speedDescription(_ s: PersistedSession) -> String {
        if s.yearPerSecond ?? false { return "Year/s (one simulated year per real second, 365.2425 days/s)" }
        if s.dayPerSecond ?? false { return "Day/s (one simulated day per real second, 86,400×)" }
        let options = [1.0, 8.0, 16.0]
        let mult = options[min(max(s.speedIndex, 0), options.count - 1)]
        return "\(Int(mult))× real time"
    }

    private static func layerName(_ raw: Int) -> String {
        OverlayMode(rawValue: raw)?.title ?? "Weather"
    }

    private static func tabName(_ raw: Int) -> String {
        switch RightPanelTab(rawValue: raw) ?? .resources {
        case .resources: return "Resources"
        case .nations: return "Nations"
        case .ai: return "AI"
        }
    }

    private static func effectsLine(_ e: TechEffects) -> String {
        var parts: [String] = []
        func add(_ label: String, _ v: Double) { if abs(v) > 0.0001 { parts.append("\(label) +\(Int((v * 100).rounded()))%") } }
        add("Farm", e.farm); add("Expansion", e.expansion); add("Military", e.military); add("Economy", e.economy)
        add("Research", e.research); add("Happiness", e.happiness); add("Health", e.health)
        add("Stability", e.stability); add("Administration", e.administration); add("Irrigation", e.irrigation)
        add("Assimilation", e.assimilation)
        add("Communication", e.communication)
        return parts.isEmpty ? "none" : parts.joined(separator: ", ")
    }

    // MARK: - Markdown renderer

    static func makeMarkdown(session s: PersistedSession,
                             stats: GlobalStats,
                             region: RegionInfo?,
                             storms: [Cyclone],
                             savedAt: Date = Date()) -> String? {
        guard let payload = encodeState(s) else { return nil }
        let civ = s.civilization
        let nations = civ?.nations ?? []
        let cities = civ?.cities ?? []
        let wars = civ?.wars ?? []
        let tradeLinks = civ?.tradeLinks ?? []
        let elapsedDays = civ?.elapsedDays ?? 0
        let founded = nations.filter { $0.isFounded }
        let drafts = nations.filter { !$0.isFounded }
        let alive = founded.filter { $0.isAlive }

        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let savedText = dateFormatter.string(from: savedAt)

        var out: [String] = []
        func w(_ line: String = "") { out.append(line) }

        w("# WorldSim Save — \(s.worldName)")
        w()
        w("> A complete, self-contained save of a WorldSim game. In WorldSim click **Load** and choose")
        w("> this file to restore the game exactly as it was: the world, atmosphere, weather, camera,")
        w("> pinned places, map resources, every nation, city, war and research project, and both clocks.")
        w(">")
        w("> Saved \(savedText) · save format \(formatVersion) · civilisation calendar starts at 3000 BC")
        w()

        // ------------------------------------------------------------------ Summary
        w("## Summary")
        w()
        w("| Field | Value |")
        w("| --- | --- |")
        w("| World | \(s.worldName) |")
        w("| Seed | `0x\(String(format: "%016llX", s.worldSeed))` (`\(s.worldSeed)`) |")
        w("| Seed name field | \(s.seedInput.isEmpty ? "—" : s.seedInput) |")
        w("| Time controls | \(speedDescription(s)) · \(s.paused ? "paused" : "running") |")
        w("| Weather clock | Day \(Int(floor(stats.simDays)) + 1) · \(String(format: "%.2f", stats.simDays)) simulated days since day 1 00:00 UTC · \(stats.seasonName) |")
        w("| Civilisation date | \(civilYearLabel(elapsedDays: elapsedDays)) · civil day \(f(elapsedDays, 2)) |")
        w("| Display layer | \(layerName(s.overlayModeRaw)) |")
        w("| Right panel tab | \(tabName(s.rightPanelTabRaw ?? 0)) |")
        if let sel = s.selectedNationID, let n = nations.first(where: { $0.id == sel }) {
            w("| Selected nation | \(n.name)\(n.isFounded ? "" : " (draft)") |")
        } else {
            w("| Selected nation | — |")
        }
        if let lat = s.selectionLat, let lon = s.selectionLon {
            w("| Selected region | \(coord(lat, lon)) |")
        } else {
            w("| Selected region | — |")
        }
        w("| Pinned places | \(s.places.count) |")
        let totalDeposits = (s.resourcesByWorld ?? [:]).values.reduce(0) { $0 + $1.count }
        w("| Map resources | \(((s.resourcesByWorld ?? [:])[String(s.worldSeed)] ?? []).count) on this world · \(totalDeposits) across \((s.resourcesByWorld ?? [:]).count) world(s) |")
        w("| Nations | \(founded.count) founded (\(alive.count) alive) · \(drafts.count) draft(s) |")
        w("| Cities | \(cities.count) |")
        w("| Active wars | \(wars.count) |")
        w()

        // ------------------------------------------------------------------ Atmosphere
        w("## Atmosphere and climate settings")
        w()
        let gas = GasState(co2: s.co2, ch4: s.ch4, h2o: s.h2o)
        w("| Gas | Share |")
        w("| --- | --- |")
        w("| CO₂ | \(formatPercent(s.co2)) |")
        w("| CH₄ | \(formatPercent(s.ch4)) |")
        w("| H₂O vapour | \(formatPercent(s.h2o)) |")
        w("| O₂ | \(f(GasState.o2, 2)) % |")
        w("| Ar | \(f(GasState.ar, 2)) % |")
        w("| N₂ (balance) | \(f(gas.n2, 4)) % |")
        w()
        w("- Greenhouse forcing: \(String(format: "%+.2f", gas.forcing)) W/m²")
        w("- Equilibrium mean temperature: \(f(gas.equilibriumMeanC, 2)) °C")
        w("- Surface pressure: \(f(gas.surfacePressureHPa, 1)) hPa")
        w("- Molar mass: \(String(format: "%.4f", gas.molarMass)) g/mol")
        w()

        // ------------------------------------------------------------------ Weather
        w("## Weather at save time")
        w()
        w("- Mean temperature: \(f(stats.meanTempC, 1)) °C (anomaly \(String(format: "%+.1f", stats.anomalyC)) °C against the 14.5 °C baseline; equilibrium \(f(stats.targetTempC, 2)) °C)")
        w("- Mean wind: \(f(stats.meanWindMS, 1)) m/s · pressure \(f(stats.pressureHPa, 0)) hPa")
        w("- Cloud cover: \(f(stats.cloudPct, 0)) % · precipitation \(f(stats.rainPct, 0)) % · active cyclones \(stats.stormCount)")
        if let r = region {
            w("- Selected region conditions: \(r.condition.displayName) · \(r.biome) · \(f(r.tempC, 1)) °C · wind \(f(r.windSpeedMS, 1)) m/s from \(f(r.windDirDeg, 0))° · humidity \(f(r.humidityPct, 0)) % · precipitation \(f(r.precipMM, 1)) mm/h · pressure \(f(r.pressureHPa, 0)) hPa · cloud \(f(r.cloudPct, 0)) % · storm \(f(r.stormIntensity, 2)) · local time \(String(format: "%02d:%02d:%02d", Int(r.localSeconds) / 3600, (Int(r.localSeconds) % 3600) / 60, Int(r.localSeconds) % 60)) (local day \(r.localDay))")
        }
        w()
        if storms.isEmpty {
            w("No active cyclones.")
        } else {
            w("| Cyclone | Latitude | Longitude | Radius (°) | Intensity | Age (days) | Lifetime (days) |")
            w("| --- | --- | --- | --- | --- | --- | --- |")
            for (i, st) in storms.enumerated() {
                w("| \(i + 1) | \(f(Double(st.lat), 2)) | \(f(Double(st.lon), 2)) | \(f(Double(st.radius), 2)) | \(f(Double(st.intensity), 2)) | \(f(Double(st.age), 2)) | \(f(Double(st.maxAge), 2)) |")
            }
        }
        w()

        // ------------------------------------------------------------------ Camera
        w("## Camera")
        w()
        w("- Yaw: \(f(Double(s.camera.yaw), 4)) rad · pitch: \(f(Double(s.camera.pitch), 4)) rad · distance: \(f(Double(s.camera.distance), 3))")
        w("- Target yaw: \(f(Double(s.camera.targetYaw), 4)) · target pitch: \(f(Double(s.camera.targetPitch), 4)) · target distance: \(f(Double(s.camera.targetDistance), 3))")
        w("- Simulation: \(f(Double(s.sim?.simSeconds ?? 0), 1)) simulated seconds since day 1 00:00 UTC · snapshots of every weather grid field are stored in the state block")
        w()

        // ------------------------------------------------------------------ Places / resources
        w("## Pinned places")
        w()
        if s.places.isEmpty {
            w("None.")
        } else {
            w("| Place | Latitude | Longitude |")
            w("| --- | --- | --- |")
            for p in s.places {
                w("| \(p.name) | \(f(p.lat, 4)) | \(f(p.lon, 4)) |")
            }
        }
        w()
        w("## Map resources")
        w()
        let worlds = (s.resourcesByWorld ?? [:]).sorted { $0.key < $1.key }
        if worlds.isEmpty {
            w("None placed.")
        } else {
            for (key, deposits) in worlds {
                w("### World seed `\(key)`\(key == String(s.worldSeed) ? " (this world)" : "") — \(deposits.count) deposit(s)")
                w()
                if deposits.isEmpty { continue }
                w("| Resource | Category | Latitude | Longitude | Concentration |")
                w("| --- | --- | --- | --- | --- |")
                for d in deposits {
                    w("| \(d.type.displayName) | \(d.type.category.title) | \(f(d.lat, 4)) | \(f(d.lon, 4)) | \(Int((d.concentration * 100).rounded())) % |")
                }
                w()
            }
        }
        w()

        // ------------------------------------------------------------------ Nations
        w("## Nations")
        w()
        if nations.isEmpty {
            w("No nations exist yet.")
            w()
        }
        for (idx, n) in nations.enumerated() {
            let status: String
            if !n.isFounded { status = "draft — not yet placed on the globe" }
            else if n.isAlive { status = "alive" }
            else { status = "fallen" }
            w("### \(idx + 1). \(n.name)\(n.isFounded ? "" : " (draft)")")
            w()
            w("- **Status:** \(status)")
            w("- **Government:** \(n.government.displayName) — \(n.government.blurb)")
            w("- **Colour:** rgb(\(f(Double(n.color.r), 3)), \(f(Double(n.color.g), 3)), \(f(Double(n.color.b), 3)))")
            if let fd = n.foundedDay {
                let cap = cities.first { $0.id == n.capitalCityID }?.name ?? "—"
                w("- **Founded:** \(civilYearLabel(elapsedDays: fd)) (civil day \(f(fd, 2))) · **Capital:** \(cap)")
            }
            w("- **Population:** \(formatCompactNumber(n.population)) · **GDP:** \(formatCompactNumber(n.gdp)) gold/year · **Treasury:** \(n.hasTreasury ? "\(formatCompactNumber(n.treasury)) gold" : "none yet") · **Tax rate:** \(n.hasTreasury ? "\(Int((n.effectiveTaxRate * 100).rounded())) %" : "no taxation yet")")
            w("- **Happiness:** \(Int(n.happiness.rounded())) % · **Stability:** \(Int(n.stability.rounded())) % · **Food security:** \(Int((n.foodSecurity * 100).rounded())) % (\(f(n.foodProduction, 1)) food/day) · **Annual growth:** \(String(format: "%+.2f", (n.annualGrowth ?? 0) * 100)) %/yr")
            w("- **Research output:** \(String(format: "%.4f", n.researchPerDay ?? 0)) RP/day · communication ×\(f(1.0 + n.bonuses.communication, 2)) · population \(formatCompactNumber(n.population))")
            w("- **Education:** literacy \(Int(((n.literacyRate ?? 0) * 100).rounded())) % · \(n.schools ?? 0) schools · \(n.universities ?? 0) universities · creativity \(Int((n.attributes.creativity * 100).rounded())) · intelligence \(Int((n.attributes.intelligence * 100).rounded()))")
            w("- **Territory:** \(n.territoryCount) regions · **Expansion budget:** \(f(n.expansionBudget, 3)) · **City-founding budget:** \(f(n.cityFoundBudget, 1)) days")
            w("- **Cities:** \(cities.filter { $0.ownerIndex == idx }.count) held · \(n.citiesFounded) founded · \(n.citiesCaptured) captured")
            w("- **Population dynamics:** births and deaths are modelled separately as crude annual rates; settlers for a new city move out of its mother city")
            if let ai = n.aiModel, !ai.isEmpty {
                w("- **AI ruler model:** \(ai)")
            }
            w("- **Era:** \(TechTree.eraName(min(max(n.era, 0), TechTree.eras.count - 1))) · **Technologies:** \(n.researchedCount) / \(TechTree.count)")
            if let cur = n.currentTech, cur >= 0, cur < TechTree.count {
                let t = TechTree.technologies[cur]
                w("- **Current research:** \(t.name) — \(f(Double(n.invested[cur]), 2)) / \(Int(t.cost)) RP (\(t.category.title), \(TechTree.eraName(t.era)))")
            } else {
                w("- **Current research:** none")
            }
            w("- **Crops:** \(n.crops.isEmpty ? "—" : n.crops.joined(separator: ", "))")
            w("- **Food sources:** \(n.foodMix ?? "—")")
            let pendingGifts = (n.gifted ?? []).sorted().filter { $0 >= 0 && $0 < TechTree.count && $0 < n.researched.count && !n.researched[$0] }
            if !pendingGifts.isEmpty {
                w("- **Granted, awaiting prerequisites:** \(pendingGifts.map { TechTree.technologies[$0].name }.joined(separator: ", "))")
            }
            let partners = tradeLinks.compactMap { link -> String? in
                if link.a == idx, link.b >= 0, link.b < nations.count { return "\(nations[link.b].name) (\(Int((link.strength * 100).rounded()))%)" }
                if link.b == idx, link.a >= 0, link.a < nations.count { return "\(nations[link.a].name) (\(Int((link.strength * 100).rounded()))%)" }
                return nil
            }
            if !partners.isEmpty {
                w("- **Trade partners:** \(partners.joined(separator: ", "))")
            }
            w("- **Attributes:** Hard-workingness \(Int((n.attributes.hardWork * 100).rounded())), Intelligence \(Int((n.attributes.intelligence * 100).rounded())), Strength \(Int((n.attributes.strength * 100).rounded())), Creativity \(Int((n.attributes.creativity * 100).rounded())), Discipline \(Int((n.attributes.discipline * 100).rounded())), Cooperation \(Int((n.attributes.cooperation * 100).rounded())), Aggression \(Int((n.attributes.aggression * 100).rounded())), Fertility \(Int((n.attributes.fertility * 100).rounded()))")
            w("- **Technology bonuses:** \(effectsLine(n.bonuses))")
            let known = TechTree.technologies.filter { $0.index < n.researched.count && n.researched[$0.index] }.map { $0.name }
            w("- **Known technologies (\(known.count)):** \(known.isEmpty ? "none" : known.joined(separator: ", "))")
            let myWars = wars.enumerated().filter { $0.element.attacker == idx || $0.element.defender == idx }
            if myWars.isEmpty {
                w("- **Wars:** none")
            } else {
                for (_, war) in myWars {
                    let attacking = war.attacker == idx
                    let otherIdx = attacking ? war.defender : war.attacker
                    let otherName = otherIdx >= 0 && otherIdx < nations.count ? nations[otherIdx].name : "unknown"
                    if attacking {
                        w("- **War:** attacking \(otherName) since \(civilYearLabel(elapsedDays: war.startDay)) (day \(f(war.startDay, 1))) — took \(war.cellsTakenByAttacker) regions and \(war.citiesTakenByAttacker) cities, lost \(war.cellsTakenByDefender) regions and \(war.citiesTakenByDefender) cities")
                    } else {
                        w("- **War:** defending against \(otherName) since \(civilYearLabel(elapsedDays: war.startDay)) (day \(f(war.startDay, 1))) — lost \(war.cellsTakenByAttacker) regions and \(war.citiesTakenByAttacker) cities, took \(war.cellsTakenByDefender) regions and \(war.citiesTakenByDefender) cities")
                    }
                }
            }
            let myCities = cities.enumerated().filter { $0.element.ownerIndex == idx }
            if !myCities.isEmpty {
                w()
                w("#### Cities of \(n.name)")
                w()
                w("| City | Flag | Population | Level | Annual growth | Births / deaths per year | GDP | Happiness | Founded | Founder | Founder share | Captures | Siege | Buildings | Absorbed towns | Leader |")
                w("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
                for (_, c) in myCities {
                    let flags: String = {
                        var fl: [String] = []
                        if c.isCapital { fl.append("capital") }
                        if c.wasCapital && !c.isCapital { fl.append("former capital") }
                        if c.founderIndex != c.ownerIndex { fl.append("occupied") }
                        if (c.siegeProgress ?? 0) > 0 { fl.append("under siege") }
                        return fl.isEmpty ? "—" : fl.joined(separator: ", ")
                    }()
                    let founderName = c.founderIndex >= 0 && c.founderIndex < nations.count ? nations[c.founderIndex].name : "—"
                    let br = c.birthRate ?? 0, dr = c.deathRate ?? 0
                    w("| \(c.name) | \(flags) | \(formatCompactNumber(c.population)) | \(c.level) | \(String(format: "%+.2f", (br - dr) * 100)) %/yr | \(String(format: "%.1f", br * 100)) % / \(String(format: "%.1f", dr * 100)) % | \(formatCompactNumber(c.gdp)) | \(Int(c.happiness.rounded())) % | \(civilYearLabel(elapsedDays: c.foundedDay)) | \(founderName) | \(Int((c.founderShare * 100).rounded())) % | \(c.captureCount) | \(f(c.siegeProgress ?? 0, 1)) | \(c.buildings.isEmpty ? "—" : c.buildings.joined(separator: ", ")) | \(c.absorbedNames?.joined(separator: ", ") ?? "—") | \(c.leader.map { "\($0.name), overall \($0.traits.score)" } ?? "—") |")
                }
            }
            w()
        }

        // ------------------------------------------------------------------ All cities
        w("## All cities")
        w()
        if cities.isEmpty {
            w("None.")
        } else {
            w("| City | Owner | Founder | Latitude | Longitude | Cell | Population | Level | Founded day | Last captured | Captured from |")
            w("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
            for c in cities {
                let ownerName = c.ownerIndex >= 0 && c.ownerIndex < nations.count ? nations[c.ownerIndex].name : "—"
                let founderName = c.founderIndex >= 0 && c.founderIndex < nations.count ? nations[c.founderIndex].name : "—"
                let lastCap = c.lastCapturedDay.map { f($0, 1) } ?? "—"
                let fromName: String = {
                    guard let fi = c.lastCapturedFromIndex, fi >= 0, fi < nations.count else { return "—" }
                    return nations[fi].name
                }()
                w("| \(c.name) | \(ownerName) | \(founderName) | \(f(c.lat, 3)) | \(f(c.lon, 3)) | \(c.cellIndex) | \(f(c.population, 1)) | \(c.level) | \(f(c.foundedDay, 1)) | \(lastCap) | \(fromName) |")
            }
        }
        w()

        // ------------------------------------------------------------------ Wars
        w("## Wars")
        w()
        if wars.isEmpty {
            w("No active wars.")
        } else {
            w("| Attacker | Defender | Started | Duration (days) | Regions taken (A / D) | Cities taken (A / D) | People fighting (A / D) | Fallen in battle (A / D) | Military tech (A / D) | Pressure (A / D) |")
            w("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
            for war in wars {
                let a = war.attacker >= 0 && war.attacker < nations.count ? nations[war.attacker].name : "?"
                let d = war.defender >= 0 && war.defender < nations.count ? nations[war.defender].name : "?"
                let techA = war.attacker >= 0 && war.attacker < nations.count ? CivilizationSimulation.militaryTechInfo(nations[war.attacker]) : (0, 0, 0)
                let techD = war.defender >= 0 && war.defender < nations.count ? CivilizationSimulation.militaryTechInfo(nations[war.defender]) : (0, 0, 0)
                w("| \(a) | \(d) | \(civilYearLabel(elapsedDays: war.startDay)) (day \(f(war.startDay, 1))) | \(f(max(0, elapsedDays - war.startDay), 1)) | \(war.cellsTakenByAttacker) / \(war.cellsTakenByDefender) | \(war.citiesTakenByAttacker) / \(war.citiesTakenByDefender) | \(f(war.troopsAttacker ?? 0, 0)) / \(f(war.troopsDefender ?? 0, 0)) | \(f(war.deathsAttacker ?? 0, 0)) / \(f(war.deathsDefender ?? 0, 0)) | \(techA.0) military advances / \(techD.0) | \(f(war.pressureAttacker, 2)) / \(f(war.pressureDefender, 2)) |")
            }
        }
        w()

        // ------------------------------------------------------------------ Machine block
        w("## Machine-readable state")
        w()
        w("Everything below is the authoritative, complete game state: every field of the session snapshot")
        w("(world seed and name, atmosphere, time controls, overlay and panel, pinned places, resources for")
        w("every world, camera, the full weather simulation snapshot — clock, RNG, cyclones and all grid")
        w("fields — and the full civilisation snapshot: elapsed days and RNG, every nation with attributes,")
        w("government, researched technologies, invested research points, current project, bonuses, treasury,")
        w("GDP, happiness, stability, food, population, territory, expansion and founding budgets; every")
        w("city; every war with pressure and captures; and the 256×128 territory ownership map). It is a")
        w("zlib-compressed binary property list encoded as base64. WorldSim's **Load** command rebuilds the")
        w("world from its seed and restores every detail from this block.")
        w()
        w("```\(payloadFence)")
        w(payload)
        w("```")
        w()
        return out.joined(separator: "\n")
    }
}
