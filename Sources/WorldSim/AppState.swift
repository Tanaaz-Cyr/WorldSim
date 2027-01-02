import Foundation
import SwiftUI
import Combine

enum OverlayMode: Int, CaseIterable, Identifiable {
    case weather = 0
    case temperature = 1
    case rain = 2
    case wind = 3
    case political = 4

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .weather: return "Weather"
        case .temperature: return "Temp"
        case .rain: return "Rain"
        case .wind: return "Wind"
        case .political: return "Political"
        }
    }

    var symbol: String {
        switch self {
        case .weather: return "cloud.sun.fill"
        case .temperature: return "thermometer.medium"
        case .rain: return "cloud.rain.fill"
        case .wind: return "wind"
        case .political: return "flag.fill"
        }
    }
}

enum RightPanelTab: Int {
    case resources = 0
    case nations = 1
    case ai = 2
}

/// Tabs of the lower-left panel: pinned places and AI dialogs.
enum LeftBottomTab: Int {
    case places = 0
    case dialogs = 1
    case wars = 2
    case warLike = 3
}

/// Information sections of the nation details dialog. The user chooses which
/// sections are shown and in what order from the dialog's list box.
enum NationDetailSection: String, CaseIterable, Identifiable {
    case summary
    case budget
    case research
    case food
    case migration
    case resources
    case people
    case military
    case wars
    case trade
    case cities

    var id: String { rawValue }

    var title: String {
        switch self {
        case .summary: return "Summary & key stats"
        case .budget: return "Treasury & government budget"
        case .research: return "Research"
        case .food: return "Food from land & weather"
        case .migration: return "Migration"
        case .resources: return "Resources, farming & mining"
        case .people: return "People & ruler attributes"
        case .military: return "Military forces & weapons"
        case .wars: return "Active wars"
        case .trade: return "Trade & shipping"
        case .cities: return "Cities"
        }
    }

    var icon: String {
        switch self {
        case .summary: return "square.grid.2x2.fill"
        case .budget: return "dollarsign.circle.fill"
        case .research: return "lightbulb.fill"
        case .food: return "leaf.fill"
        case .migration: return "figure.walk"
        case .resources: return "cube.fill"
        case .people: return "person.2.fill"
        case .military: return "shield.lefthalf.filled"
        case .wars: return "flag.2.crossed.fill"
        case .trade: return "arrow.left.arrow.right"
        case .cities: return "building.2.fill"
        }
    }
}

/// Everything the nation comparison table can sort by. All metrics are shown
/// as columns; the chosen one sorts all nations from best to worst.
/// Which column of the nation comparison table is currently sorted.
enum NationCompareSortColumn: String {
    case metric
    case nation
    case rank
}

enum NationCompareMetric: String, CaseIterable, Identifiable {
    case population
    case growth
    case gdp
    case gdpPerPerson
    case treasury
    case happiness
    case stability
    case foodSecurity
    case foodProduction
    case literacy
    case schools
    case universities
    case research
    case technologies
    case era
    case farmingAdvances
    case military
    case territory
    case cities
    case trade
    case farms
    case manufacturingItems
    case manufacturingLevel
    case manufacturingExports
    case resourceBonus
    case immigration
    case emigration
    case netMigration
    case troops
    case wars

    var id: String { rawValue }

    var title: String {
        switch self {
        case .population: return "Population"
        case .growth: return "Growth"
        case .gdp: return "GDP"
        case .gdpPerPerson: return "GDP / person"
        case .treasury: return "Treasury"
        case .happiness: return "Happiness"
        case .stability: return "Stability"
        case .foodSecurity: return "Food security"
        case .foodProduction: return "Food production"
        case .literacy: return "Literacy"
        case .schools: return "Schools"
        case .universities: return "Colleges / Universities"
        case .research: return "Research RP/day"
        case .technologies: return "Technologies"
        case .era: return "Era"
        case .farmingAdvances: return "Farming advances"
        case .military: return "Military strength"
        case .territory: return "Territory"
        case .cities: return "Cities"
        case .trade: return "Trade links"
        case .farms: return "Farms"
        case .manufacturingItems: return "Manufactured items"
        case .manufacturingLevel: return "Manufacturing level"
        case .manufacturingExports: return "Manufactured exports"
        case .resourceBonus: return "Resource GDP bonus"
        case .immigration: return "Immigration"
        case .emigration: return "Emigration"
        case .netMigration: return "Net migration"
        case .troops: return "Army troops"
        case .wars: return "Active wars"
        }
    }

    var higherIsBetter: Bool {
        switch self {
        case .emigration, .wars: return false
        default: return true
        }
    }

    func value(nation n: Nation, index idx: Int, app: AppState) -> Double {
        switch self {
        case .population: return n.population
        case .growth: return (n.annualGrowth ?? 0) * 100.0
        case .gdp: return n.gdp
        case .gdpPerPerson: return n.population > 0.01 ? n.gdp / n.population : 0
        case .treasury: return n.gold
        case .happiness: return n.happiness
        case .stability: return n.stability
        case .foodSecurity: return n.foodSecurity * 100.0
        case .foodProduction: return n.foodProduction
        case .literacy: return (n.literacyRate ?? 0) * 100.0
        case .schools: return Double(n.schools ?? 0)
        case .universities: return Double(n.universities ?? 0)
        case .research: return n.researchPerDay ?? 0
        case .technologies: return Double(n.researchedCount)
        case .era: return Double(n.era)
        case .farmingAdvances: return Double(n.agriTech)
        case .military: return CivilizationSimulation.militaryPowerPreview(n, index: idx, wars: app.civWars)
        case .territory: return Double(n.territoryCount)
        case .cities: return Double(app.cities.filter { $0.ownerIndex == idx }.count)
        case .trade: return n.tradeStrength ?? 0
        case .farms: return Double(n.farms ?? 0)
        case .manufacturingItems:
            return Double((n.manufactured ?? [:]).values.filter { $0.researchLeft <= 0 }.count)
        case .manufacturingLevel:
            let active = (n.manufactured ?? [:]).values.filter { $0.researchLeft <= 0 }
            return active.isEmpty ? 0 : active.reduce(0.0) { $0 + Double($1.level) } / Double(active.count)
        case .manufacturingExports:
            return (n.manufactured ?? [:]).values.reduce(0.0) { $0 + $1.exported * $1.exportPrice }
        case .resourceBonus: return (n.resourceBonus ?? 0) * 100.0
        case .immigration: return n.immigrationRate ?? 0
        case .emigration: return n.emigrationRate ?? 0
        case .netMigration: return (n.immigrationRate ?? 0) - (n.emigrationRate ?? 0)
        case .troops: return CivilizationSimulation.mobilizedTroops(for: n)
        case .wars: return Double(app.civWars.filter { $0.attacker == idx || $0.defender == idx }.count)
        }
    }

    func formatted(nation n: Nation, index idx: Int, app: AppState) -> String {
        let v = value(nation: n, index: idx, app: app)
        switch self {
        case .population, .schools, .universities, .technologies, .territory, .cities, .farms, .manufacturingItems, .troops, .farmingAdvances:
            return formatCompactNumber(v)
        case .growth:
            return String(format: "%+.2f%%/yr", v)
        case .happiness, .stability, .foodSecurity, .literacy, .resourceBonus:
            return String(format: "%.0f%%", v)
        case .foodProduction:
            return String(format: "%.1f/day", v)
        case .gdp, .treasury, .manufacturingExports, .military:
            return formatCompactNumber(v)
        case .gdpPerPerson:
            return String(format: "%.2f", v)
        case .research:
            return String(format: "%.4f", v)
        case .era:
            return TechTree.eraName(min(max(Int(v.rounded()), 0), TechTree.eras.count - 1))
        case .trade:
            return String(format: "%.2f", v)
        case .manufacturingLevel:
            return String(format: "%.1f", v)
        case .immigration, .emigration, .netMigration:
            return String(format: "%+.2f/day", v)
        case .wars:
            return String(format: "%.0f", v)
        }
    }
}

/// Formats elapsed days since the 3000 BC start as a BC/AD year label.
func civilYearLabel(elapsedDays: Double) -> String {
    let displayYear = 3000 - Int(floor(max(0, elapsedDays) / 365.2425))
    if displayYear > 0 { return "\(displayYear) BC" }
    return "\(1 - displayYear) AD"
}

func formatCompactNumber(_ value: Double) -> String {
    let v = abs(value)
    if v >= 1_000_000_000 { return String(format: "%.2fB", value / 1_000_000_000) }
    if v >= 1_000_000 { return String(format: "%.2fM", value / 1_000_000) }
    if v >= 100_000 { return String(format: "%.1fk", value / 1_000) }
    if v >= 10_000 { return String(format: "%.1fk", value / 1_000) }
    if v >= 1000 { return String(format: "%.2fk", value / 1_000) }
    return String(format: "%.0f", value)
}

enum GasKind {
    case co2, ch4, h2o

    var range: (lo: Double, hi: Double) {
        switch self {
        case .co2: return (0.001, 8.0)
        case .ch4: return (0.0001, 2.0)
        case .h2o: return (0.01, 8.0)
        }
    }

    func value(slider t: Double) -> Double {
        let lo = log10(range.lo)
        let hi = log10(range.hi)
        return pow(10.0, lo + (hi - lo) * clampd(t, 0, 1))
    }

    func slider(value: Double) -> Double {
        let lo = log10(range.lo)
        let hi = log10(range.hi)
        return clampd((log10(max(value, range.lo)) - lo) / (hi - lo), 0, 1)
    }
}

func formatPercent(_ v: Double) -> String {
    let raw: String
    if v >= 1.0 {
        raw = String(format: "%.2f", v)
    } else if v >= 0.1 {
        raw = String(format: "%.3f", v)
    } else if v >= 0.01 {
        raw = String(format: "%.4f", v)
    } else if v >= 0.001 {
        raw = String(format: "%.5f", v)
    } else {
        raw = String(format: "%.6f", v)
    }
    var s = raw
    if s.contains(".") {
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
    }
    return s + "%"
}

final class AppState: ObservableObject {
    // AI (Ollama) engine, model and decision log. Settings persist in
    // Application Support/WorldSim/ai_settings.json.
    @Published var aiProvider: AIProvider = .off
    @Published var aiBaseURL: String = AISettings.defaultCloudURL
    @Published var aiAPIKey: String = ""
    @Published var aiModel: String = "gpt-oss:20b"
    @Published var aiDecisionIntervalYears: Double = 4.0
    @Published var aiModels: [String] = []
    /// Combined dropdown catalog: every chat model from Ollama Cloud, Ollama
    /// Local and oMLX, each tagged with its engine.
    @Published var aiModelOptions: [AIModelOption] = []
    @Published var aiModelsBusy: Bool = false
    @Published var aiStatus: String = "Off"
    @Published var aiInFlight: Int = 0
    /// Total chat requests sent to models since launch/new world, and requests
    /// currently waiting for a reply (used to show progress and auto-pause).
    @Published var aiRequestCount: Int = 0
    @Published var aiActiveRequests: Int = 0
    /// Live progress of every request currently in flight (tokens sent, output
    /// tokens, TPS) and whether the waiting dialog is shown.
    @Published var aiProgress: [AIRequestProgress] = []
    @Published var showAIProgressDialog: Bool = false
    @Published var aiLog: [AIDecisionRecord] = []
    @Published var aiDialogs: [AIDialog] = []
    @Published var civWarHistory: [CivWarRecord] = []
    @Published var nearWarRecords: [NearWarRecord] = []
    /// Conversation opened in a larger popup box.
    @Published var dialogDetailID: UUID? = nil
    /// Internal decision opened in a larger popup box.
    @Published var decisionDetailID: UUID? = nil
    /// War report opened in a larger readable popup box from the Wars tab.
    @Published var warRecordDetail: CivWarRecord? = nil
    /// Near-war crisis opened in a larger readable popup box from the War Like tab.
    @Published var nearWarDetailID: UUID? = nil

    init() {
        let s = AISettingsStore.load()
        aiProvider = s.provider
        aiBaseURL = s.baseURL
        aiAPIKey = s.apiKey
        aiModel = s.model
        aiDecisionIntervalYears = s.decisionIntervalYears
        aiStatus = s.provider == .off ? "Off" : "Ready · \(s.model)"
    }

    var aiSettings: AISettings {
        AISettings(provider: aiProvider, baseURL: aiBaseURL, apiKey: aiAPIKey, model: aiModel, decisionIntervalYears: aiDecisionIntervalYears)
    }

    func saveAISettings() {
        AISettingsStore.save(aiSettings)
    }

    // Atmosphere.
    @Published var co2: Double = GasState.refCO2
    @Published var ch4: Double = GasState.refCH4
    @Published var h2o: Double = GasState.refH2O

    // Controls.
    @Published var paused: Bool = false
    /// Checkbox in the Wars tab: stop the clock whenever a war breaks out. Remembered between launches.
    @Published var pauseOnWar: Bool = UserDefaults.standard.bool(forKey: "pauseOnWar") {
        didSet { UserDefaults.standard.set(pauseOnWar, forKey: "pauseOnWar") }
    }
    @Published var speedIndex: Int = 0
    @Published var dayPerSecond: Bool = false
    @Published var weekPerSecond: Bool = false
    @Published var monthPerSecond: Bool = false
    @Published var yearPerSecond: Bool = false
    @Published var overlayMode: OverlayMode = .weather
    @Published var showHints: Bool = true
    @Published var rightPanelTab: RightPanelTab = .resources
    @Published var leftBottomTab: LeftBottomTab = .places

    // World + live data.
    @Published var worldName: String = "SCANNING…"
    @Published var worldSeed: UInt64 = 0
    @Published var seedNameInput: String = ""
    @Published var isGenerating: Bool = true
    @Published var landPct: Double = 35
    @Published var stats = GlobalStats()
    @Published var region = RegionInfo()
    @Published var hasRegion: Bool = false
    @Published var showRegionYearSummary: Bool = false
    @Published var regionYearSummary: RegionYearSummary? = nil
    @Published var tempHistory: [Double] = []
    @Published var places: [SavedPlace] = []
    @Published var newPlaceName: String = ""
    @Published var resources: [ResourceDeposit] = []
    @Published var resourceSelection: ResourceType? = nil
    @Published var resourceHolding: Bool = false
    @Published var resourceHoldConcentration: Double = 0
    /// Whether resource deposits are shown on the globe (eye toggle in the Resources panel).
    @Published var showResourcesOnMap: Bool = true
    /// Transient status line under the World panel (save / load feedback).
    @Published var fileNotice: String? = nil
    @Published var fileNoticeIsError: Bool = false
    var fileNoticeGeneration: Int = 0

    // Civilisation / nations.
    @Published var nations: [Nation] = []
    @Published var cities: [City] = []
    @Published var civWars: [CivWar] = []
    @Published var civTradeLinks: [CivTradeLink] = []
    /// Civil days elapsed since the 3000 BC founding epoch (for war durations and dates).
    @Published var civilDays: Double = 0
    @Published var selectedNationID: UUID? = nil
    @Published var selectedCityID: UUID? = nil

    // Modals.
    @Published var draftNationID: UUID? = nil
    @Published var nationDraft: NationDraftLocation? = nil
    @Published var draftName: String = ""
    @Published var draftColorIndex: Int = 0
    @Published var draftGovernment: GovernmentType = .tribalCouncil
    @Published var draftHardWork: Double = 0.55
    @Published var draftIntelligence: Double = 0.55
    @Published var draftStrength: Double = 0.55
    @Published var draftCreativity: Double = 0.55
    @Published var draftDiscipline: Double = 0.55
    @Published var draftCooperation: Double = 0.55
    @Published var draftAggression: Double = 0.45
    @Published var draftFertility: Double = 0.55
    @Published var researchNationID: UUID? = nil
    @Published var researchSearch: String = ""
    @Published var researchEraFilter: Int = -1
    @Published var researchNotice: String? = nil
    /// Transient UI state of the research tree: focused (clicked / selected)
    /// technology and hovered technology.
    @Published var researchFocusIndex: Int? = nil
    @Published var researchHoverIndex: Int? = nil
    /// Horizontal scroll offset (points) of the research tree viewport.
    @Published var researchScrollX: Double = 0
    @Published var detailsNationID: UUID? = nil { didSet { if detailsNationID != oldValue { choosingNationLeader = false } } }
    /// Selected nation-detail sections, in the order the user sorted them.
    @Published var nationDetailSections: [NationDetailSection] = [.summary, .budget, .military, .research, .cities]
    @Published var cityDetailsID: UUID? = nil
    /// The city whose map popup window is open, and its saved (seed-determined)
    /// layout. The layout is generated once per city and stays fixed.
    @Published var cityMapCityID: UUID? = nil { didSet { if cityMapCityID != oldValue { choosingLeader = false; talkingToLeader = false; faithDesk = nil } } }
    /// The list of candidates is open in the city window.
    @Published var choosingLeader = false
    /// The list of candidates is open in the nation window.
    @Published var choosingNationLeader = false
    /// The religion window over the city: founding a religion or teaching one.
    @Published var faithDesk: FaithDesk?
    @Published var faiths: [Faith] = []
    @Published var saintCandidates: [CityLeader] = []
    /// The nation whose leader is shown beside the globe, and whether God is speaking to them just now: time stands still then.
    @Published var leaderNationID: UUID? = nil { didSet { if leaderNationID != oldValue { NationTalk.shared.draft = ""; speakingToNation = false; controller?.leaderPanelChanged() } } }
    @Published var speakingToNation = false { didSet { if speakingToNation != oldValue { controller?.leaderPageChanged() } } }
    /// The leader's page, with the figure and the conversation, is open in the city window. Time stands still meanwhile.
    @Published var talkingToLeader = false { didSet { if talkingToLeader != oldValue { controller?.leaderPageChanged() } } }
    @Published var cityMapLayout: CityMapLayout? = nil
    /// Live weather, local time and sun elevation at the open city, refreshed with
    /// the simulation so the 3D city is lit by its own sky.
    @Published var cityMapRegion: RegionInfo? = nil
    @Published var warDetailsID: UUID? = nil
    /// The war whose battlefield window is open.
    @Published var battle: LiveBattle? = nil
    @Published var resourceDetailsID: UUID? = nil
    @Published var manufacturingNationID: UUID? = nil
    @Published var manufacturingSearch: String = ""
    @Published var manufacturingOnlyUnlocked: Bool = true
    /// Text being edited in the nation sheet's treasury control.
    @Published var treasuryInput: String = ""
    /// Nation comparison dialog state.
    @Published var showNationComparison: Bool = false
    @Published var compareMetric: NationCompareMetric = .population
    /// Column used to sort the comparison table and its direction.
    @Published var compareSortColumn: NationCompareSortColumn = .metric
    @Published var compareSortAscending: Bool = false
    @Published var grantNationID: UUID? = nil
    @Published var grantSearch: String = ""
    @Published var grantEraFilter: Int = -1
    @Published var grantNotice: String? = nil

    /// 1x is literal real time (one simulated second per second); 8x and 16x
    /// multiply the simulated clock. Day/s simulates one whole day per real second;
    /// Year/s simulates one year (365.2425 days) per real second.
    let speedOptions: [Double] = [1.0, 8.0, 16.0]
    /// Speed multipliers for one week, one month and one year per real second.
    static let weekSpeed: Double = 7.0 * 86400.0
    static let monthSpeed: Double = (365.2425 / 12.0) * 86400.0
    static let yearSpeed: Double = 365.2425 * 86400.0
    /// True while running a fast calendar mode (week/month/year per second).
    var timeLapseMode: Bool { weekPerSecond || monthPerSecond || yearPerSecond }
    var speed: Double {
        if yearPerSecond { return AppState.yearSpeed }
        if monthPerSecond { return AppState.monthSpeed }
        if weekPerSecond { return AppState.weekSpeed }
        if dayPerSecond { return 86400.0 }
        return speedOptions[min(max(speedIndex, 0), speedOptions.count - 1)]
    }

    var hasModal: Bool {
        (showAIProgressDialog && !aiProgress.isEmpty)
            || (draftNationID != nil && nationDraft != nil) || researchNationID != nil || detailsNationID != nil || cityDetailsID != nil
            || warDetailsID != nil || grantNationID != nil || resourceDetailsID != nil
            || manufacturingNationID != nil || showNationComparison
            || (showRegionYearSummary && regionYearSummary != nil)
            || dialogDetailID != nil || decisionDetailID != nil
            || warRecordDetail != nil || nearWarDetailID != nil
    }

    var civilYearText: String { civilYearLabel(elapsedDays: stats.simDays) }

    var selectedNation: Nation? {
        guard let id = selectedNationID else { return nil }
        return nations.first { $0.id == id }
    }

    var selectedDraftNation: Nation? {
        guard let n = selectedNation, n.isDraft else { return nil }
        return n
    }

    weak var controller: AppController?

    var gasState: GasState { GasState(co2: co2, ch4: ch4, h2o: h2o) }

    var n2Pct: Double { gasState.n2 }
    var o2Pct: Double { GasState.o2 }
    var arPct: Double { GasState.ar }
    var forcing: Double { gasState.forcing }
    var equilibriumTempC: Double { gasState.equilibriumMeanC }
    var surfacePressureHPa: Double { gasState.surfacePressureHPa }

    // MARK: Actions

    func setCO2(_ v: Double) {
        co2 = clampd(v, GasKind.co2.range.lo, GasKind.co2.range.hi)
        controller?.gasesChanged()
    }

    func setCH4(_ v: Double) {
        ch4 = clampd(v, GasKind.ch4.range.lo, GasKind.ch4.range.hi)
        controller?.gasesChanged()
    }

    func setH2O(_ v: Double) {
        h2o = clampd(v, GasKind.h2o.range.lo, GasKind.h2o.range.hi)
        controller?.gasesChanged()
    }

    func setCO2Slider(_ t: Double) { setCO2(GasKind.co2.value(slider: t)) }
    func setCH4Slider(_ t: Double) { setCH4(GasKind.ch4.value(slider: t)) }
    func setH2OSlider(_ t: Double) { setH2O(GasKind.h2o.value(slider: t)) }

    func resetAtmosphere() {
        co2 = GasState.refCO2
        ch4 = GasState.refCH4
        h2o = GasState.refH2O
        controller?.gasesChanged()
    }

    func togglePause() {
        paused.toggle()
        controller?.clockSetByHand()
        controller?.pauseChanged()
    }

    func setSpeed(_ index: Int) {
        dayPerSecond = false
        weekPerSecond = false
        monthPerSecond = false
        yearPerSecond = false
        speedIndex = min(max(index, 0), speedOptions.count - 1)
        if paused { togglePause() }
        controller?.speedChanged()
    }

    func toggleDayPerSecond() {
        dayPerSecond.toggle()
        if dayPerSecond {
            weekPerSecond = false
            monthPerSecond = false
            yearPerSecond = false
        }
        if dayPerSecond && paused { togglePause() }
        controller?.speedChanged()
    }

    /// One simulated week (7 days) per real second. Mutually exclusive with the
    /// other speed modes.
    func toggleWeekPerSecond() {
        weekPerSecond.toggle()
        if weekPerSecond {
            dayPerSecond = false
            monthPerSecond = false
            yearPerSecond = false
        }
        if weekPerSecond && paused { togglePause() }
        controller?.speedChanged()
    }

    /// One simulated month (365.2425 / 12 days) per real second.
    func toggleMonthPerSecond() {
        monthPerSecond.toggle()
        if monthPerSecond {
            dayPerSecond = false
            weekPerSecond = false
            yearPerSecond = false
        }
        if monthPerSecond && paused { togglePause() }
        controller?.speedChanged()
    }

    /// One simulated year per real second. Mutually exclusive with the other
    /// speed modes.
    func toggleYearPerSecond() {
        yearPerSecond.toggle()
        if yearPerSecond {
            dayPerSecond = false
            weekPerSecond = false
            monthPerSecond = false
        }
        if yearPerSecond && paused { togglePause() }
        controller?.speedChanged()
    }

    func jumpOneHour() {
        controller?.jumpOneHour()
    }

    func jumpOneMonth() {
        controller?.jumpOneMonth()
    }

    func jumpOneYear() {
        controller?.jumpOneYear()
    }

    // MARK: Civilisation UI actions

    func setRightTab(_ tab: RightPanelTab) {
        rightPanelTab = tab
        if tab == .ai, aiModelOptions.isEmpty, !aiModelsBusy {
            refreshAIModels()
        }
    }

    // MARK: AI (Ollama) actions

    func setAIProvider(_ provider: AIProvider) {
        let old = aiProvider
        let changed = old != provider
        if changed {
            // Keep each engine's API key separate: save the old provider's key
            // to its own Keychain account before loading the new provider's key.
            AISettingsStore.saveKey(aiAPIKey, for: old)
            aiProvider = provider
            aiBaseURL = provider.defaultBaseURL
            aiAPIKey = AISettingsStore.loadKey(for: provider)
            if let first = aiModelOptions.first(where: { $0.provider == provider }) {
                aiModel = first.model
            } else if provider.isOn {
                aiModel = ""
            } else {
                aiModel = ""
            }
        }
        saveAISettings()
        controller?.aiSettingsChanged()
    }

    /// Picks a model from the combined dropdown; the model's engine becomes the
    /// active engine (so the toggles follow the selected model).
    func selectAIModel(provider: AIProvider, model: String) {
        let old = aiProvider
        if old != provider {
            AISettingsStore.saveKey(aiAPIKey, for: old)
            aiProvider = provider
            aiBaseURL = provider.defaultBaseURL
            aiAPIKey = AISettingsStore.loadKey(for: provider)
        }
        aiModel = model
        saveAISettings()
        controller?.aiSelectionChanged()
    }

    /// Toggle one engine on/off: turning one on automatically turns the other
    /// two off (single active provider); clicking the active engine turns AI off.
    func toggleAIProvider(_ provider: AIProvider) {
        if aiProvider == provider {
            setAIProvider(.off)
        } else {
            setAIProvider(provider)
        }
    }

    /// All models offered in the combined dropdown and in each nation's model
    /// details box: Ollama Cloud, Ollama Local and oMLX, always including the
    /// currently selected/manual model so it is never missing.
    var availableModelOptions: [AIModelOption] {
        var list = aiModelOptions
        let current = aiModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !current.isEmpty, !list.contains(where: { $0.provider == aiProvider && $0.model == current }) {
            list.append(AIModelOption(provider: aiProvider, model: current))
        }
        let order: [AIProvider: Int] = [.ollama: 0, .ollamaLocal: 1, .mlx: 2, .off: 3]
        return list.sorted { a, b in
            let oa = order[a.provider] ?? 9, ob = order[b.provider] ?? 9
            if oa != ob { return oa < ob }
            return a.model.localizedCaseInsensitiveCompare(b.model) == .orderedAscending
        }
    }

    var availableAIModels: [String] {
        availableModelOptions.map { $0.model }
    }

    var selectedModelLabel: String {
        let current = aiModel.trimmingCharacters(in: .whitespacesAndNewlines)
        return current.isEmpty ? "Choose a model…" : "\(aiProvider.groupTitle) · \(current)"
    }

    func setAIModel(_ model: String) {
        aiModel = model
        saveAISettings()
        controller?.aiSelectionChanged()
    }

    /// Updates the model name from the editable model field without triggering
    /// a model-list network refresh on every keystroke.
    func setAIModelName(_ model: String) {
        aiModel = model
        saveAISettings()
    }

    func setAIAPIKey(_ key: String) {
        aiAPIKey = key
        saveAISettings()
    }

    func setAIBaseURL(_ url: String) {
        aiBaseURL = url
        saveAISettings()
    }

    func setAIDecisionInterval(_ years: Double) {
        aiDecisionIntervalYears = min(max(years, 1.0), 50.0)
        saveAISettings()
    }

    func refreshAIModels() {
        controller?.refreshAIModels()
    }

    func askAINow() {
        controller?.askAINow()
    }

    func setNationModel(_ nationID: UUID, _ model: String, provider: AIProvider? = nil) {
        controller?.setNationModel(nationID: nationID, model: model, provider: provider)
    }

    func hideAIProgressDialog() {
        controller?.hideAIProgressDialog()
    }

    func cancelAIRequests() {
        controller?.cancelAIRequests()
    }

    func spreadModelsAcrossNations() {
        controller?.spreadModelsAcrossNations()
    }

    func createRandomNation() {
        controller?.createRandomNation()
    }

    func selectNation(_ id: UUID) {
        controller?.toggleNationSelection(id)
    }

    func openNationDetails(_ id: UUID) {
        controller?.openNationDetails(id: id)
    }

    func nationDetailSectionIsVisible(_ section: NationDetailSection) -> Bool {
        nationDetailSections.contains(section)
    }

    func toggleNationDetailSection(_ section: NationDetailSection) {
        if let i = nationDetailSections.firstIndex(of: section) {
            nationDetailSections.remove(at: i)
        } else {
            nationDetailSections.append(section)
        }
    }

    func moveNationDetailSection(_ section: NationDetailSection, earlier: Bool) {
        guard let i = nationDetailSections.firstIndex(of: section) else { return }
        let j = earlier ? i - 1 : i + 1
        guard j >= 0, j < nationDetailSections.count else { return }
        nationDetailSections.swapAt(i, j)
    }

    func openResearch(_ id: UUID) {
        controller?.openResearch(id: id)
    }

    func openCityDetails(_ id: UUID) {
        controller?.openCityDetails(id: id)
    }

    func openWarDetails(_ id: UUID) {
        controller?.openWarDetails(id: id)
    }

    /// Opens the live battlefield of a war in its own window.
    func openBattle(_ id: UUID) {
        controller?.openBattle(id: id)
    }

    func warSeaAirInfo(_ war: CivWar) -> WarSeaAirInfo {
        controller?.warSeaAirInfo(war) ?? WarSeaAirInfo()
    }

    func openResourceDetails(_ id: UUID) {
        controller?.openResourceDetails(id: id)
    }

    func openManufacturing(_ id: UUID) {
        controller?.openManufacturing(id: id)
    }

    func openNationComparison() {
        controller?.openNationComparison()
    }

    func openRegionYearSummary() {
        controller?.openRegionYearSummary()
    }

    func openDialogDetail(_ id: UUID) {
        controller?.openDialogDetail(id: id)
    }

    func openDecisionDetail(_ id: UUID) {
        controller?.openDecisionDetail(id: id)
    }

    func openWarRecordDetail(_ record: CivWarRecord) {
        controller?.openWarRecordDetail(record: record)
    }

    func openNearWarDetail(_ id: UUID) {
        controller?.openNearWarDetail(id: id)
    }

    func setNationTreasury(_ id: UUID, input: String) {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let amount = Double(trimmed) else { return }
        controller?.setNationTreasury(id: id, amount: amount)
    }

    func adjustNationTreasury(_ id: UUID, by delta: Double) {
        controller?.adjustNationTreasury(id: id, by: delta)
    }

    func setResourceDepositLevel(_ id: UUID, concentration: Double) {
        controller?.setResourceDepositLevel(id: id, concentration: concentration)
    }

    func depositOwnerIndex(_ id: UUID) -> Int? {
        controller?.depositOwnerIndex(id: id)
    }

    func openGrantPicker(_ id: UUID) {
        controller?.openGrantPicker(id: id)
    }

    func closeGrantPicker() {
        controller?.closeGrantPicker()
    }

    func grantTechnology(_ index: Int) {
        controller?.grantTechnology(techIndex: index)
    }

    /// Gives a technology to a nation for free (research tree right-click "Gift Research").
    func giftTechnology(to nationID: UUID, techIndex: Int) {
        controller?.giftTechnology(to: nationID, techIndex: techIndex)
    }

    /// Opens the page of a city's leader: the figure from head to foot, and a conversation.
    func meetLeader(of cityID: UUID) {
        if cityMapCityID != cityID { controller?.openCityDetails(id: cityID) }
        guard cityMapCityID == cityID else { return }
        choosingLeader = false; LeaderTalk.shared.draft = ""; talkingToLeader = true
    }
    /// Says something to a leader; `nil` asks again for an answer that did not come.
    /// Says something, as God, to someone in the street; `nil` asks again for an answer that did not come.
    func speakToPerson(cityID: UUID, life: CityLife, text: String?) { controller?.speakToPerson(cityID: cityID, life: life, text: text) }
    /// What is remembered of someone, wherever they are.
    func soul(_ key: UInt64) -> CitySoul? { for c in cities { if let s = c.souls?.first(where: { $0.key == key }) { return s } }; return nil }
    /// Opens the city where someone lives now, and finds them there.
    func visit(_ s: CitySoul) {
        guard let c = cities.first(where: { $0.souls?.contains { $0.key == s.key } == true }) else { return }
        controller?.openCityDetails(id: c.id); SoulTalk.shared.wanted = (s.key, CACurrentMediaTime() + 40)
    }
    /// While the player talks with someone in the street, time keeps to its natural pace.
    func personTalkChanged(_ open: Bool) { controller?.personTalkChanged(open) }
    func speakToLeader(cityID: UUID, leaderID: UUID, text: String?) {
        controller?.speakToLeader(cityID: cityID, leaderID: leaderID, text: text)
    }

    /// Says something, as God, to the leader of a nation; `nil` asks again for an answer that did not come.
    func speakToNation(_ id: UUID, leaderID: UUID, text: String?) { controller?.speakToNation(id, leaderID: leaderID, text: text) }
    func liftDecree(_ d: UUID, of id: UUID) { controller?.liftDecree(d, of: id) }

    /// Leaves the battlefield for the globe.
    func leaveBattlefield() { controller?.closeBattleWindow() }
    func selectNationLeader(nationID: UUID, candidateID: UUID) { controller?.selectNationLeader(nationID: nationID, candidateID: candidateID) }
    /// Hands a city to one of its ten candidates.
    func selectCityLeader(cityID: UUID, candidateID: UUID) {
        controller?.selectCityLeader(cityID: cityID, candidateID: candidateID)
    }

    /// Brings a city a new religion, or changes what the followers of an old one are taught.
    func bringFaith(_ f: Faith, to cityID: UUID, saint: CityLeader? = nil) { controller?.bringFaith(f, to: cityID, saint: saint) }
    /// Opens the religion window; for choosing a saint, people of the city are put forward.
    func openFaith(_ d: FaithDesk, in cityID: UUID) { switch d { case .new, .saint: saintCandidates = controller?.saintCandidates(cityID) ?? []; default: break }; faithDesk = d }
    /// Makes someone the saint of a religion that has none.
    func canonize(_ p: CityLeader, faith: UUID, in cityID: UUID) { controller?.canonize(p, faith: faith, cityID: cityID) }

    /// Gives a technology and everything it rests on (double-click in the research tree).
    func giftTechnologyChain(to nationID: UUID, techIndex: Int) {
        controller?.giftTechnology(to: nationID, techIndex: techIndex, withPrerequisites: true)
    }

    func setGrantEraFilter(_ era: Int) {
        grantEraFilter = era
    }

    func cancelNationDraft() {
        controller?.cancelNationDraft()
    }

    func confirmNationDraft() {
        controller?.confirmNationDraft()
    }

    func selectResearch(_ index: Int) {
        controller?.selectResearch(techIndex: index)
    }

    func setResearchEraFilter(_ era: Int) {
        researchEraFilter = era
    }

    func closeModal() {
        controller?.closeModal()
    }

    func setOverlay(_ mode: OverlayMode) {
        overlayMode = mode
        controller?.overlayChanged()
    }

    func newMap() {
        controller?.generateNewMap()
    }

    /// Opens the save dialog and writes the whole game as a Markdown save file.
    func saveGameToFile() {
        controller?.saveGameToFile()
    }

    /// Opens the open dialog and restores the game from a Markdown save file.
    func loadGameFromFile() {
        controller?.loadGameFromFile()
    }

    /// Generates a deterministic world whose seed is derived from the typed name.
    func generateFromSeedName() {
        let raw = seedNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, !isGenerating else { return }
        seedNameInput = raw
        controller?.generateMap(named: raw)
        controller?.focusGlobe()
    }

    func resetView() {
        controller?.resetView()
    }

    // MARK: Pinned places

    func addCurrentPlace() {
        let raw = newPlaceName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, hasRegion else { return }
        places.append(SavedPlace(name: raw, lat: region.lat, lon: region.lon))
        newPlaceName = ""
        controller?.placesChanged()
        controller?.focusGlobe()
    }

    func removePlace(_ id: UUID) {
        places.removeAll { $0.id == id }
        controller?.placesChanged()
    }

    func goToPlace(_ place: SavedPlace) {
        controller?.goToPlace(place)
    }

    // MARK: Map resources

    /// Resource report (mining, use and trade) for the nation at `idx`.
    func nationResourceReport(_ idx: Int) -> NationResourceReport? {
        controller?.nationResourceReport(idx)
    }

    /// Builds one farm for a nation if a farming-research idea and the treasury allow.
    func buildFarm(_ nationID: UUID) {
        controller?.buildFarm(nationID: nationID)
    }

    /// Shipping capability and port of a nation.
    func shippingInfo(_ idx: Int) -> NationShippingInfo {
        controller?.shippingInfo(idx) ?? NationShippingInfo()
    }

    /// Battlefield and home-terrain familiarity for a war.
    func warTerrainInfo(_ war: CivWar) -> WarTerrainInfo {
        controller?.warTerrainInfo(war) ?? WarTerrainInfo()
    }

    /// War assessment including home-terrain familiarity on the current battlefield.
    func warAssessment(_ war: CivWar) -> (leader: Int?, margin: Double, attackerScore: Double, defenderScore: Double) {
        controller?.warAssessment(war) ?? CivilizationSimulation.warAssessment(for: war, nations: nations, wars: civWars)
    }

    /// Selects a resource for placement; clicking the selected resource again
    /// returns the globe to normal navigation/selection mode.
    func selectResource(_ type: ResourceType) {
        resourceSelection = (resourceSelection == type) ? nil : type
        resourceHolding = false
        resourceHoldConcentration = 0
        controller?.resourceSelectionChanged()
    }

    func toggleResourcesOnMap() {
        showResourcesOnMap.toggle()
        controller?.resourcesVisibilityChanged()
    }

    func clearResourceSelection() {
        guard resourceSelection != nil else { return }
        resourceSelection = nil
        resourceHolding = false
        resourceHoldConcentration = 0
        controller?.resourceSelectionChanged()
    }

    func apply(stats s: GlobalStats, region r: RegionInfo?) {
        stats = s
        if let r = r {
            region = r
            hasRegion = true
        }
        tempHistory.append(s.meanTempC)
        if tempHistory.count > 90 {
            tempHistory.removeFirst(tempHistory.count - 90)
        }
    }
}
