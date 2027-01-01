import MetalKit
import SwiftUI

// MARK: - A war as it is shown on the battlefield

/// The battle window's subject: which war it is, where it is fought and the running battle.
struct LiveBattle {
    var war: CivWar
    var attacker: Nation, defender: Nation
    var cell: Int, lat: Double, lon: Double
    var layout: CityMapLayout
    var scene: BattleScene
    /// Live weather, time of day and season at the front.
    var region: RegionInfo
    var assessment: (leader: Int?, margin: Double, attackerScore: Double, defenderScore: Double)
    /// Set once the war is over.
    var ending: String?
}

extension BattleSide {
    /// The army, fleet and air force a nation really has, as it takes the field.
    init(nation n: Nation, strength s: Float, capital: City?, biome: Biome, temperature: Double) {
        self.init(); name = n.name; strength = s
        era = min(max(n.era, 0), TechTree.eras.count - 1); let c = n.color.simd; color = SIMD3(powf(c.x, 2.2), powf(c.y, 2.2), powf(c.z, 2.2))
        naval = CivilizationSimulation.navyLevel(of: n); air = CivilizationSimulation.airForceLevel(of: n); ships = Int((n.navyShips ?? 0).rounded()); planes = Int((n.warplanes ?? 0).rounded())
        infantry = 0; missile = 0; cavalry = 0; guns = 0; armour = 0
        for u in CivilizationSimulation.militaryDetails(for: n).units { let p = Float(u.personnel)
            switch u.role { case "Missile": missile += p; case "Cavalry": cavalry += p; case "Artillery": guns += p; case "Armour": armour += p * 1.7; case "Navy", "Air Force", "Support", "Air", "Naval": break; default: infantry += p } }
        let sum = max(1, infantry + missile + cavalry + guns + armour); infantry /= sum; missile /= sum; cavalry /= sum; guns /= sum; armour /= sum
        climate = CityWardrobe.Climate(latitude: Float(capital?.lat ?? 40), longitude: Float(capital?.lon ?? 0), biome: biome, temperature: Float(temperature), era: era)
    }
}

extension CityMapSnapshot {
    /// Sun, season and weather over a battlefield.
    init(front r: RegionInfo, development: Double) {
        self = CityMapSnapshot.sample(population: 0, development: development); latitude = r.lat; longitude = r.lon; localSeconds = r.localSeconds; calendarDay = Self.calendarDay(r)
        season = CitySeason.on(dayOfYear: Double(calendarDay - 1) + r.localSeconds / 86400, latitude: r.lat)
        seasonStrength = Float(clampd((abs(r.lat) - 8) / 55, 0.12, 1)); cloudPct = r.cloudPct; precipMM = r.precipMM; temperatureC = r.tempC; condition = r.condition; solarElevationDeg = r.solarElevationDeg; wind = Self.wind(r)
    }
}

// MARK: - Bridge to the renderer

struct BattleSceneView: NSViewRepresentable {
    var battle: BattleScene, layout: CityMapLayout, snapshot: CityMapSnapshot, wind: SIMD2<Float>, strength: [Float], outcome: Int?, markers: Bool

    func makeNSView(context: Context) -> CityMTKView {
        let v = CityMTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        v.colorPixelFormat = .bgra8Unorm; v.clearColor = MTLClearColorMake(0.02, 0.04, 0.09, 1); v.preferredFramesPerSecond = 60; v.framebufferOnly = true
        v.wantsLayer = true; v.layer?.cornerRadius = 12; v.layer?.masksToBounds = true
        if let d = v.device { let r = CitySceneRenderer(device: d, view: v); r.battle = battle; r.audible = true; r.update(layout: layout, snapshot: snapshot); v.renderer = r; v.delegate = r }
        return v
    }
    func updateNSView(_ v: CityMTKView, context: Context) {
        v.renderer?.update(layout: layout, snapshot: snapshot); battle.showMarkers = markers
        guard battle.ready, let s = battle.sim else { return }; s.strength = strength; if s.outcome == nil { s.outcome = outcome }; BattleTool.weather(s, snapshot, biome: layout.biome, wind: wind)
    }
}

// MARK: - The battle window

struct BattleWindowView: View {
    @EnvironmentObject var app: AppState
    @AppStorage("battleMarkers") private var markers = true

    private func label(_ s: String, _ c: Color = Theme.faint, _ size: CGFloat = 8.2) -> some View { Text(s).font(.system(size: size, weight: .bold, design: .rounded)).tracking(0.9).foregroundColor(c).lineLimit(1) }
    private func figure(_ name: String, _ v: Int, of all: Int? = nil, _ tint: Color) -> some View {
        VStack(spacing: 0) { (Text("\(v)").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundColor(v > 0 ? tint : Theme.faint) + Text(all.map { " / \($0)" } ?? "").font(.system(size: 9.5, weight: .bold, design: .rounded)).foregroundColor(Theme.faint)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6); label(name, Theme.faint, 7.4) }.frame(minWidth: 44)
    }

    var body: some View {
        ZStack {
            Color(red: 0.045, green: 0.055, blue: 0.085).ignoresSafeArea()
            if let b = app.battle {
                let r = b.region, war = b.war, total = b.assessment.attackerScore + b.assessment.defenderScore, share = total > 0 ? b.assessment.attackerScore / total : 0.5, ratio = Float(min(3, max(0.33, share / max(0.001, 1 - share)))), top = max(b.attacker.era, b.defender.era)
                let to = r.windDirDeg * .pi / 180, wind = SIMD2(Float(-sin(to)), Float(cos(to))) * Float(min(9, r.windSpeedMS * 0.5))
                VStack(spacing: 0) {
                    HStack(alignment: .top, spacing: 14) {
                        side(b.attacker, "ATTACKER", 0, b, troops: war.troopsAttacker ?? 0, deaths: war.deathsAttacker ?? 0, ships: war.shipsLostAttacker ?? 0, planes: war.planesLostAttacker ?? 0, trailing: false)
                        VStack(spacing: 5) {
                            label("BATTLEFIELD", Theme.coral, 9.5)
                            GeometryReader { g in HStack(spacing: 2) { RoundedRectangle(cornerRadius: 2).fill(b.attacker.color.uiColor).frame(width: max(0, g.size.width * share - 1)); RoundedRectangle(cornerRadius: 2).fill(b.defender.color.uiColor) }.clipShape(Capsule()) }.frame(height: 9)
                            Text(b.ending ?? (b.assessment.leader.flatMap { l in l == war.attacker ? b.attacker.name : l == war.defender ? b.defender.name : nil }.map { "\($0) is winning · \(Int((b.assessment.margin * 100).rounded()))% edge" } ?? "Evenly matched"))
                                .font(.system(size: 11.5, weight: .heavy, design: .rounded)).foregroundColor(b.ending != nil ? Theme.amber : Theme.green).lineLimit(1).minimumScaleFactor(0.7)
                            TimelineView(.periodic(from: .now, by: 0.5)) { _ in if b.ending == nil, b.scene.ready, let w = b.scene.sim.fought { Text(w == 2 ? "Nobody is left on this battlefield" : "\(w == 0 ? b.attacker.name : b.defender.name) won this battle").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundColor(Theme.amber).lineLimit(1).minimumScaleFactor(0.7) } }
                            label("\(app.paused ? "PAUSED · " : "")\(formatLocalClock(r.localSeconds, withSeconds: false)) LOCAL · \(r.condition.displayName.uppercased()) · \(String(format: "%.0f°C", r.tempC)) · \((r.biomeType == .ocean || r.biomeType == .seaIce ? b.layout.biome.displayName + " coast" : r.biome).uppercased())").minimumScaleFactor(0.6)
                        }.frame(width: 290).padding(.top, 2)
                        side(b.defender, "DEFENDER", 1, b, troops: war.troopsDefender ?? 0, deaths: war.deathsDefender ?? 0, ships: war.shipsLostDefender ?? 0, planes: war.planesLostDefender ?? 0, trailing: true)
                    }
                    .padding(.top, 4).padding(.horizontal, 18).padding(.bottom, 10).background(WindowDragHandle())
                    BattleSceneView(battle: b.scene, layout: b.layout, snapshot: CityMapSnapshot(front: r, development: Double(top)), wind: wind, strength: [ratio, 1 / ratio], outcome: b.ending == nil ? nil : b.assessment.leader == war.attacker ? 0 : b.assessment.leader == war.defender ? 1 : 2, markers: markers)
                        .id(ObjectIdentifier(b.scene))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
                        .overlay(alignment: .topTrailing) {
                            label("DRAG TO PAN · RIGHT-DRAG TO ROTATE · SCROLL TO ZOOM · CLICK A SOLDIER TO FOLLOW · DOUBLE-CLICK TO RESET", Color.white.opacity(0.72)).padding(.horizontal, 8).padding(.vertical, 5).background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.42))).padding(10)
                        }
                        .overlay(alignment: .bottomTrailing) { SoundControl().padding(10) }
                        .overlay(alignment: .bottomLeading) {
                            Button(action: { markers.toggle() }) { HStack(spacing: 5) { Image(systemName: markers ? "circle.circle.fill" : "circle.circle").font(.system(size: 10, weight: .bold)); label("SIDE MARKERS", Color.white.opacity(0.85)) }.foregroundColor(.white.opacity(0.85)).padding(.horizontal, 8).padding(.vertical, 5).background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.42))) }.buttonStyle(.plain).padding(10).help("Coloured rings under every unit")
                        }
                        .padding(.horizontal, 16).padding(.bottom, 14)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    /// One nation: who it is, what it has on the field now, and what the war has cost it.
    private func side(_ n: Nation, _ role: String, _ k: Int, _ b: LiveBattle, troops: Double, deaths: Double, ships: Double, planes: Double, trailing: Bool) -> some View {
        let col = n.color.uiColor
        return VStack(alignment: trailing ? .trailing : .leading, spacing: 4) {
            HStack(spacing: 7) {
                if trailing { TinyChip(text: role, color: Theme.cyan) }
                Circle().fill(col).frame(width: 14, height: 14).overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                Text(n.name).font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                if !trailing { TinyChip(text: role, color: Theme.coral) }
            }
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                let c = b.scene.ready ? b.scene.sim.count[k] : BattleCount(), s = b.scene.ready ? b.scene.sim.start[k] : BattleCount(), a = b.scene.ready ? b.scene.sim.armies[k] : []
                HStack(spacing: 6) {
                    figure("FOOT", c.men, of: s.men, Theme.text)
                    if a.contains(where: { $0.role == .cavalry }) { figure("MOUNTED", c.riders, of: s.riders, Theme.text) }
                    if a.contains(where: { $0.role == .guns || $0.role == .antiAir }) { figure("GUNS", c.guns, of: s.guns, Theme.amber) }
                    if a.contains(where: { $0.role == .armour }) { figure("ARMOUR", c.tanks, of: s.tanks, Theme.amber) }
                    if b.scene.setup.coastal, b.scene.setup.sides[k].ships > 0 { figure("SHIPS", c.ships, of: s.ships, Theme.cyan) }
                    if b.scene.setup.sides[k].air > 0, b.scene.setup.sides[k].planes > 0 { figure("AIRCRAFT", c.planes, of: s.planes, Theme.cyan) }
                    figure("FALLEN", c.fallen, Theme.coral)
                }
            }
            Text("\(TechTree.eraName(min(max(n.era, 0), TechTree.eras.count - 1))) · \(formatCompactNumber(troops)) under arms · \(formatCompactNumber(deaths)) lost in the war" + (ships >= 1 ? " · \(formatCompactNumber(ships)) \(ships.rounded() == 1 ? "ship" : "ships") sunk" : "") + (planes >= 1 ? " · \(formatCompactNumber(planes)) aircraft shot down" : ""))
                .font(.system(size: 9.2, weight: .semibold, design: .rounded)).monospacedDigit().foregroundColor(Theme.dim).lineLimit(1).minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading)
    }
}

/// Opens the battlefield of a war.
struct WatchBattleButton: View {
    @EnvironmentObject var app: AppState
    let war: UUID; var large = false
    var body: some View {
        if large {
            Button(action: { app.openBattle(war) }) { HStack(spacing: 6) { Image(systemName: "binoculars.fill").font(.system(size: 11, weight: .bold)); Text("Watch the battle") } }
                .buttonStyle(ProminentButtonStyle(colors: [Color(red: 1.0, green: 0.52, blue: 0.38), Color(red: 0.86, green: 0.24, blue: 0.24)], height: 30, radius: 9, disabled: false, fontSize: 12))
                .help("See this war's front at the speed of the game (up to 16×), in its own weather and time of day")
        } else {
            Button(action: { app.openBattle(war) }) { Image(systemName: "binoculars.fill").font(.system(size: 10, weight: .bold)).foregroundColor(Theme.coral).frame(width: 26, height: 26).background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.coral.opacity(0.14))) }
                .buttonStyle(.plain).help("Watch the battle in real time")
        }
    }
}
