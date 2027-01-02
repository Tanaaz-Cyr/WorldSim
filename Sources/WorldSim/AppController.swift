import AppKit
import QuartzCore
import MetalKit
import SwiftUI
import UniformTypeIdentifiers

let defaultWorldSeed: UInt64 = 0x0A1B_2C3D

/// One nation's pending single-nation request in the local-model queue.
private struct AILocalJob {
    let settings: AISettings
    let nationIndex: Int
}

/// Polling state for one in-flight AI request shown in the waiting dialog.
private final class AIProgressTracker {
    let id: UUID
    let settings: AISettings
    let title: String
    let promptChars: Int
    let startedAt = Date()
    var timer: Timer?
    var pollInFlight = false
    init(id: UUID, settings: AISettings, title: String, promptChars: Int) {
        self.id = id
        self.settings = settings
        self.title = title
        self.promptChars = promptChars
    }
}

/// Root view: lays out the Metal view and the floating SwiftUI panels.
final class RootContainerView: NSView {
    override var isFlipped: Bool { true }

    var planetView: NSView?
    var leftContainer: NSView?
    var rightContainer: NSView?
    var dockContainer: NSView?
    var hintContainer: NSView?
    var loadingContainer: NSView?
    var modalContainer: NSView?
    var leaderContainer: NSView?

    /// Overlay panels and dialogs sit above the planet view. Any click inside a
    /// visible panel box must go to that panel (or be swallowed there) and must
    /// never reach the globe/view underneath — otherwise clicking a box would
    /// start dragging the world behind it and steal the click from its controls.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        let overlays: [NSView?] = [modalContainer, loadingContainer, dockContainer, leaderContainer, rightContainer, leftContainer]
        for case let v? in overlays where !v.isHidden && v.alphaValue > 0.01 {
            if v.frame.contains(p) {
                if let hit = v.hitTest(p) { return hit }
                return v
            }
        }
        if let planet = planetView, planet.frame.contains(p) {
            return planet.hitTest(p) ?? planet
        }
        return super.hitTest(point)
    }

    override func layout() {
        super.layout()
        let b = bounds
        planetView?.frame = b
        modalContainer?.frame = b
        let leftW: CGFloat = 322
        let rightW: CGFloat = 322
        let leftTop: CGFloat = 42
        let sideMargin: CGFloat = 22
        let bottomSafe: CGFloat = 20
        leftContainer?.frame = CGRect(x: sideMargin, y: leftTop, width: leftW, height: max(0, b.height - leftTop - bottomSafe))
        rightContainer?.frame = CGRect(x: b.width - sideMargin - rightW, y: 20, width: rightW, height: max(0, b.height - 40))
        // Left of the right column, so that the land that was clicked, in the middle of the view, stays in sight.
        let leaderW: CGFloat = 340
        leaderContainer?.frame = CGRect(x: b.width - sideMargin - rightW - 12 - leaderW, y: 20, width: leaderW, height: max(0, min(620, b.height - 20 - 110)))
        let dockW: CGFloat = 900
        let dockH: CGFloat = 58
        let dockBottom: CGFloat = 18
        dockContainer?.frame = CGRect(x: (b.width - dockW) * 0.5, y: max(0, b.height - dockBottom - dockH), width: dockW, height: dockH)
        let hintW: CGFloat = 450
        hintContainer?.frame = CGRect(x: (b.width - hintW) * 0.5, y: max(0, b.height - dockBottom - dockH - 21), width: hintW, height: 16)
        let loadW: CGFloat = 310
        let loadH: CGFloat = 92
        loadingContainer?.frame = CGRect(x: (b.width - loadW) * 0.5, y: (b.height - loadH) * 0.5 - 10, width: loadW, height: loadH)
    }
}

final class AppController: NSObject, NSWindowDelegate {
    let state = AppState()
    var window: NSWindow!
    var rootView: RootContainerView!
    var planetView: PlanetMTKView!
    var renderer: Renderer!
    var civilization: CivilizationSimulation!

    private var leftContainer: PanelContainer?
    private var rightContainer: PanelContainer?
    private var dockContainer: PanelContainer?
    private var hintContainer: PanelContainer?
    private var loadingContainer: PanelContainer?
    private var modalContainer: PanelContainer?
    private var leaderContainer: PanelContainer?

    private var keyMonitor: Any?
    private var mouseMoveMonitor: Any?
    private var pressedKeys = Set<UInt16>()
    // AI (Ollama) decision scheduling.
    /// Models with a batched decision request currently in flight. All nations
    /// using the same model are packaged into one request per tick.
    private var aiInFlight = Set<String>()
    private var aiLastRequestDay: [UUID: Double] = [:]
    private var aiLastTechCount: [UUID: Int] = [:]
    /// Near-war crisis tracking: one target reply in flight at a time, with
    /// cooldowns per pair and per aggressor so crises stay occasional.
    /// Last elapsed-year index at which the synchronized AI decision cycle ran.
    private var aiLastScheduledYear: Int = Int.min
    /// Auto-pause bookkeeping: the simulation pauses while any AI request is
    /// in flight and resumes when the last answer arrives (unless the user had
    /// already paused it manually).
    private var aiActiveRequests = 0
    private var aiProgressTrackers: [UUID: AIProgressTracker] = [:]
    /// Cancellable URLSession tasks of in-flight chat requests, keyed by request ID.
    private var aiRequestTasks: [UUID: URLSessionDataTask] = [:]
    /// Local models (Ollama Local / oMLX) are sent one nation at a time to keep
    /// each prompt small and RAM use low; cloud models stay batched in a single
    /// request. `aiLocalQueueKey` marks a running local queue in `aiInFlight`.
    private var aiLocalQueue: [AILocalJob] = []
    private let aiLocalQueueKey = "local-queue"
    private var aiAutoPausedSimulation = false
    private var aiWasPausedBeforeRequest = false
    private var aiCrisisInFlight = Set<String>()
    private var aiCrisisLastPairDay: [String: Double] = [:]
    private var aiCrisisLastAggressorDay: [UUID: Double] = [:]
    private var aiNextCrisisCheckDay: Double = -Double.greatestFiniteMagnitude
    private var aiModelsLoadInFlight = false
    private var isGeneratingWorld = false
    private var worldGenerationCounter = 0
    private var selection: (lat: Double, lon: Double)?
    private var pendingSession: PersistedSession?
    private var autosaveTimer: Timer?
    private var hiddenSimTimer: Timer?
    private var resourcesByWorld: [String: [ResourceDeposit]] = [:]
    /// Throttles publishing changing deposit amounts to the SwiftUI state.
    private var lastDepositPublish: CFTimeInterval = 0
    /// Debounced session save after editing a deposit's resource level.
    private var depositSaveWorkItem: DispatchWorkItem?
    // Movable city-map popup window (one reusable window, swapped to whichever
    // city was clicked).
    private var cityMapWindow: NSWindow?
    /// The clock was stopped by a conversation with a leader and goes on after it.
    private var leaderPausedClock = false
    private var battleWindow: NSWindow?
    /// The battle that was last watched, and the day it was left: whoever fell in it stays fallen when the window is opened again.
    private var leftBattle: (battle: LiveBattle, day: Double)?
    private func leaveBattle() { if let b = state.battle, let c = civilization { leftBattle = (b, c.elapsedDayCount) }; state.battle = nil }

    // Key codes.
    private let kA: UInt16 = 0, kS: UInt16 = 1, kD: UInt16 = 2, kQ: UInt16 = 12, kW: UInt16 = 13
    private let kE: UInt16 = 14, kR: UInt16 = 15, k1: UInt16 = 18, k2: UInt16 = 19, k3: UInt16 = 20, k4: UInt16 = 21, k5: UInt16 = 23
    private let kMinus: UInt16 = 27, kEqual: UInt16 = 24, kN: UInt16 = 45, kSpace: UInt16 = 49, kEscape: UInt16 = 53
    private let kKeypadPlus: UInt16 = 69, kKeypadMinus: UInt16 = 78
    private let kLeft: UInt16 = 123, kRight: UInt16 = 124, kDown: UInt16 = 125, kUp: UInt16 = 126

    func start() {
        state.controller = self

        // If a previous session exists, prime the UI state before building the
        // window so the restored settings appear immediately.
        pendingSession = SessionStore.load()
        if let s = pendingSession {
            state.worldSeed = s.worldSeed
            state.worldName = s.worldName
            state.seedNameInput = s.seedInput
            state.co2 = s.co2
            state.ch4 = s.ch4
            state.h2o = s.h2o
            state.speedIndex = min(max(s.speedIndex, 0), state.speedOptions.count - 1)
            state.dayPerSecond = s.dayPerSecond ?? false
            state.weekPerSecond = s.weekPerSecond ?? false
            state.monthPerSecond = s.monthPerSecond ?? false
            state.yearPerSecond = s.yearPerSecond ?? false
            state.overlayMode = OverlayMode(rawValue: s.overlayModeRaw) ?? .weather
            state.rightPanelTab = RightPanelTab(rawValue: s.rightPanelTabRaw ?? 0) ?? .resources
            state.paused = s.paused
            state.places = s.places
            state.newPlaceName = ""
            state.isGenerating = true
            resourcesByWorld = s.resourcesByWorld ?? [:]
            state.resources = resourcesByWorld[String(s.worldSeed)] ?? []
        }

        buildWindow()
        setupRenderer()
        installKeyboardMonitor()
        NotificationCenter.default.addObserver(self, selector: #selector(applicationResignedActive), name: NSApplication.didResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(mainWindowOcclusionChanged(_:)), name: NSWindow.didChangeOcclusionStateNotification, object: window)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        planetView.window?.makeFirstResponder(planetView)
        DispatchQueue.main.async { [weak self] in self?.syncMainWindowVisibility() }

        let timer = Timer(timeInterval: 15.0, repeats: true) { [weak self] _ in
            self?.saveSession()
        }
        RunLoop.main.add(timer, forMode: .common)
        autosaveTimer = timer

        if let s = pendingSession {
            generateWorld(seed: s.worldSeed, displayName: s.worldName, initial: true)
        } else {
            // First launch: generate the fixed home world on a background queue.
            generateWorld(seed: defaultWorldSeed, displayName: nil, initial: true)
        }
    }

    // MARK: Window + view hierarchy

    private func buildWindow() {
        let contentRect = NSRect(x: 0, y: 0, width: 1440, height: 900)
        window = NSWindow(
            contentRect: contentRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "WorldSim"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = false
        window.backgroundColor = .black
        window.appearance = NSAppearance(named: .darkAqua)
        window.minSize = NSSize(width: 1120, height: 820)
        window.collectionBehavior = [.fullScreenPrimary]
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("WorldSimMainWindow")

        rootView = RootContainerView(frame: contentRect)
        rootView.wantsLayer = true
        rootView.layer?.backgroundColor = NSColor.black.cgColor
        window.contentView = rootView

        planetView = PlanetMTKView(frame: contentRect, device: MTLCreateSystemDefaultDevice())
        planetView.autoresizingMask = [.width, .height]
        planetView.preferredFramesPerSecond = 60
        // Two drawables are plenty for 60 Hz presentation with ~2 ms frames and
        // keep one full-resolution framebuffer in memory instead of two
        // (~20 MB at window size, 33 MB at 4K).
        if let metalLayer = planetView.layer as? CAMetalLayer {
            metalLayer.maximumDrawableCount = 2
        }
        rootView.addSubview(planetView)
        rootView.planetView = planetView
        window.acceptsMouseMovedEvents = true
        mouseMoveMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            self?.planetView?.refreshCursor()
            return event
        }

        let left = PanelContainer()
        let right = PanelContainer()
        let dock = PanelContainer()
        let hint = PanelContainer()
        let loading = PanelContainer()
        let modal = PanelContainer(), leader = PanelContainer()
        rootView.addSubview(left); rootView.addSubview(right); rootView.addSubview(dock); rootView.addSubview(hint); rootView.addSubview(leader); rootView.addSubview(loading); rootView.addSubview(modal)
        leftContainer = left; rightContainer = right; dockContainer = dock; hintContainer = hint; loadingContainer = loading; modalContainer = modal; leaderContainer = leader
        rootView.leaderContainer = leader; leader.isHidden = true; leader.setContent(NationLeaderPanel().environmentObject(state))
        rootView.leftContainer = left
        rootView.rightContainer = right
        rootView.dockContainer = dock
        rootView.hintContainer = hint
        rootView.loadingContainer = loading
        rootView.modalContainer = modal
        modal.isHidden = true
        left.setContent(LeftColumnView().environmentObject(state))
        right.setContent(RightColumnView().environmentObject(state))
        dock.setContent(DockView().environmentObject(state))
        hint.setContent(HintView())
        loading.setContent(LoadingView())
        modal.setContent(ModalOverlayView().environmentObject(state))
        layoutPanels()
    }

    private func layoutPanels() {
        rootView.needsLayout = true
        rootView.layoutSubtreeIfNeeded()
    }

    private func setupRenderer() {
        guard let device = planetView.device else {
            fatalError("WorldSim requires a Metal-capable Mac")
        }
        let r = Renderer(device: device, view: planetView)
        renderer = r
        planetView.renderer = r
        planetView.delegate = r
        planetView.onGlobeClick = { [weak self] point, size, lat, lon in
            self?.handleGlobeClick(point: point, viewSize: size, lat: lat, lon: lon)
        }
        planetView.onGlobeRightClick = { [weak self] point, size in
            self?.handleGlobeRightClick(point: point, viewSize: size)
        }
        planetView.placementCursorProvider = { [weak self] in
            guard let self = self else { return false }
            return (self.renderer?.isPlacingResource ?? false) || (self.state.selectedDraftNation != nil)
        }
        let civ = CivilizationSimulation(weather: r.sim)
        civilization = civ; leftBattle = nil
        r.civilization = civ
        r.sim.civilization = civ
        civ.onWarStarted = { [weak self] in self?.warStarted() }
        r.selectedCityID = state.selectedCityID
        r.onStats = { [weak self] stats in
            self?.handleStats(stats)
        }
        r.onResourcePlaced = { [weak self] type, lat, lon, concentration in
            self?.commitResource(type: type, lat: lat, lon: lon, concentration: concentration)
        }
        r.onResourceHoldUpdate = { [weak self] holding, concentration in
            self?.state.resourceHolding = holding
            self?.state.resourceHoldConcentration = concentration
        }
        r.placementType = state.resourceSelection
        r.setGases(state.gasState)
        r.simSpeed = pace
        r.paused = state.paused
        r.overlayMode = Float(state.overlayMode.rawValue)
    }

    // MARK: World generation

    private func generateWorld(seed: UInt64, displayName: String?, initial: Bool) {
        if isGeneratingWorld { return }
        isGeneratingWorld = true
        state.isGenerating = true
        if !initial { pendingSession = nil }
        worldGenerationCounter += 1
        let generation = worldGenerationCounter

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let terrain = TerrainGenerator(seed: seed, displayName: displayName).generate()
            DispatchQueue.main.async {
                guard let self = self, generation == self.worldGenerationCounter else { return }
                self.installWorld(terrain)
            }
        }
    }

    /// Builds a deterministic world from a user-entered seed name.
    func generateMap(named rawName: String) {
        guard !isGeneratingWorld else { return }
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let seed = seedFromName(name)
        generateWorld(seed: seed, displayName: name, initial: false)
        // Leave the seed text field so + / − and camera keys act on the globe.
        DispatchQueue.main.async { [weak self] in
            self?.window?.makeFirstResponder(nil)
            self?.focusGlobe()
        }
    }

    private func installWorld(_ terrain: TerrainData) {
        isGeneratingWorld = false

        if let session = pendingSession, session.worldSeed == terrain.seed {
            pendingSession = nil
            restoreSession(session, terrain: terrain)
            return
        }
        pendingSession = nil

        renderer.setGases(state.gasState)
        renderer.simSpeed = pace
        renderer.paused = state.paused
        renderer.overlayMode = Float(state.overlayMode.rawValue)
        renderer.installWorld(terrain)

        state.worldName = terrain.name
        state.worldSeed = terrain.seed
        state.landPct = Double(terrain.landFraction) * 100.0
        state.isGenerating = false
        state.tempHistory.removeAll()
        loadingContainer?.isHidden = true
        // Hand keyboard focus back to the globe once the new world is on screen,
        // so zoom (+ / −) and camera keys work straight after generating a world
        // from the seed field without an extra click.
        DispatchQueue.main.async { [weak self] in
            self?.focusGlobe()
        }

        let resourceKey = worldKey(terrain.seed)
        // Newly created map (or a cached world from before the expanded catalogue):
        // distribute resources deterministically from the world seed, with an
        // Earth-like mix of resource types.
        let ensuredResources = ensureResourceCatalog(resourcesByWorld[resourceKey] ?? [], seed: terrain.seed, terrain: terrain)
        resourcesByWorld[resourceKey] = ensuredResources
        state.resources = ensuredResources
        renderer.resourceDeposits = state.resources
        renderer.showResourceDeposits = state.showResourcesOnMap
        state.resourceHolding = false
        state.resourceHoldConcentration = 0
        renderer.cancelResourceHold()

        civilization.reset(terrain: terrain)
        civilization.setResourceDeposits(state.resources)
        resetCivilizationUIForNewWorld()
        renderer.selectedCityID = nil

        let sel = renderer.sim.defaultSelection()
        selectRegion(lat: sel.lat, lon: sel.lon)
        handleStats(renderer.sim.stats())
    }

    private func resetCivilizationUIForNewWorld() {
        state.nations = []
        state.cities = []
        state.civWars = []
        state.leaderNationID = nil
        state.selectedNationID = nil
        state.selectedCityID = nil
        state.draftNationID = nil
        state.nationDraft = nil
        state.researchNationID = nil
        state.detailsNationID = nil
        state.cityDetailsID = nil
        closeCityMapWindow()
        closeBattleWindow()
        state.researchNotice = nil
        state.researchSearch = ""
        state.researchEraFilter = -1
        state.warDetailsID = nil
        state.grantNationID = nil
        state.grantSearch = ""
        state.grantEraFilter = -1
        state.grantNotice = nil
        state.civTradeLinks = []
        state.civWarHistory = []
        state.civilDays = 0
        resetAITracking(clearLog: true)
        modalContainer?.isHidden = true
    }

    private func restoreSession(_ session: PersistedSession, terrain: TerrainData) {
        resetAITracking(clearLog: true)
        state.co2 = session.co2
        state.ch4 = session.ch4
        state.h2o = session.h2o
        state.speedIndex = min(max(session.speedIndex, 0), state.speedOptions.count - 1)
        state.dayPerSecond = session.dayPerSecond ?? false
        state.weekPerSecond = session.weekPerSecond ?? false
        state.monthPerSecond = session.monthPerSecond ?? false
        state.yearPerSecond = session.yearPerSecond ?? false
        state.overlayMode = OverlayMode(rawValue: session.overlayModeRaw) ?? .weather
        state.rightPanelTab = RightPanelTab(rawValue: session.rightPanelTabRaw ?? 0) ?? .resources
        state.resourceSelection = nil
        resourceSelectionChanged()
        state.paused = session.paused
        state.places = session.places
        state.seedNameInput = session.seedInput
        state.newPlaceName = ""
        state.worldName = terrain.name
        state.worldSeed = terrain.seed
        state.landPct = Double(terrain.landFraction) * 100.0
        state.tempHistory.removeAll()

        renderer.setGases(state.gasState)
        renderer.simSpeed = pace
        renderer.paused = state.paused
        renderer.overlayMode = Float(state.overlayMode.rawValue)
        renderer.installWorld(terrain)
        if let simSnapshot = session.sim {
            renderer.restoreSimulation(snapshot: simSnapshot)
        }
        renderer.restoreCamera(session.camera)

        resourcesByWorld = session.resourcesByWorld ?? [:]
        state.showResourcesOnMap = session.showResourcesOnMap ?? true
        let resourceKey = worldKey(terrain.seed)
        // Saves from before seeded resources (or before the expanded 48-resource
        // catalogue) still get the seed-generated distribution; hand-placed
        // deposits are kept alongside it.
        let ensuredResources = ensureResourceCatalog(resourcesByWorld[resourceKey] ?? [], seed: terrain.seed, terrain: terrain)
        resourcesByWorld[resourceKey] = ensuredResources
        state.resources = ensuredResources
        renderer.resourceDeposits = state.resources
        renderer.showResourceDeposits = state.showResourcesOnMap
        state.resourceHolding = false
        state.resourceHoldConcentration = 0
        renderer.cancelResourceHold()

        resetCivilizationUIForNewWorld()
        // Restore the AI Dialogs tab history and the War Like crisis log from the
        // temporary session save (war history lives in the civilisation snapshot).
        state.aiDialogs = session.aiDialogs ?? []
        // Older sessions may contain huge repeated multi-nation batch prompts;
        // cap restored preview text so the AI tab stays responsive.
        state.aiLog = (session.aiLog ?? []).map { rec in
            var r = rec
            if r.request.count > 6000 { r.request = String(r.request.prefix(6000)) + "\n…" }
            if r.reply.count > 6000 { r.reply = String(r.reply.prefix(6000)) + "\n…" }
            return r
        }
        state.nearWarRecords = session.nearWarRecords ?? []
        if let civSnapshot = session.civilization, civilization.restore(snapshot: civSnapshot, terrain: terrain) {
            // restored
        } else {
            civilization.reset(terrain: terrain)
        }
        civilization.setResourceDeposits(state.resources)
        if let sel = session.selectedNationID, let civ = civilization, civ.nationIndex(id: sel) != nil {
            state.selectedNationID = sel
        }
        syncCivilizationUI(force: true)

        if let lat = session.selectionLat, let lon = session.selectionLon {
            selectRegion(lat: lat, lon: lon)
        } else {
            let sel = renderer.sim.defaultSelection()
            selectRegion(lat: sel.lat, lon: sel.lon)
        }
        state.isGenerating = false
        loadingContainer?.isHidden = true
        handleStats(renderer.sim.stats())
        if state.aiProvider.isOn, state.aiModelOptions.isEmpty { refreshAIModels() }
        DispatchQueue.main.async { [weak self] in
            self?.window?.makeFirstResponder(nil)
            self?.focusGlobe()
        }
    }

    func generateNewMap() {
        guard !isGeneratingWorld, !state.hasModal else { return }
        state.seedNameInput = ""
        var seed: UInt64
        repeat {
            let t = UInt64(Date().timeIntervalSinceReferenceDate * 1000.0)
            seed = t ^ (UInt64.random(in: 0...UInt64.max) & 0xFFFF_FFFF_0000_0000)
            seed = (seed &* 0x9E37_79B9_7F4A_7C15) ^ 0xD1B5_4A32_D192_ED03
        } while seed == state.worldSeed
        generateWorld(seed: seed, displayName: nil, initial: false)
        DispatchQueue.main.async { [weak self] in
            self?.window?.makeFirstResponder(nil)
            self?.focusGlobe()
        }
    }

    // MARK: Resources

    func resourceSelectionChanged() {
        renderer?.placementType = state.resourceSelection
        planetView?.refreshCursor()
    }

    /// Shows or hides the resource deposits drawn on the globe.
    func resourcesVisibilityChanged() {
        renderer?.showResourceDeposits = state.showResourcesOnMap
        saveSession()
    }

    private func worldKey(_ seed: UInt64) -> String { String(seed) }

    /// Makes sure a world's deposit list covers the full resource catalogue and
    /// the current seed-generated density. If any resource type is missing or the
    /// auto-deposits are from an older generator, the seed's deposits are
    /// regenerated and merged with any hand-placed deposits the player added.
    private func ensureResourceCatalog(_ deposits: [ResourceDeposit], seed: UInt64, terrain: TerrainData) -> [ResourceDeposit] {
        let general = ResourceType.depositableTypes
        let present = Set(deposits.filter { $0.type.isDepositable }.map { $0.type })
        let autoCount = deposits.filter { $0.auto ?? false }.count
        let expected = ResourceGenerator.depositCount(terrain: terrain)
        let onlyDepositable = deposits.allSatisfy { $0.type.isDepositable }
        if !deposits.isEmpty && onlyDepositable && general.allSatisfy({ present.contains($0) }) && autoCount >= max(1, expected - 2),
           deposits.allSatisfy({ !($0.auto ?? false) || $0.survey == ResourceGenerator.survey }) {
            return deposits
        }
        var generated = ResourceGenerator.generate(seed: seed, terrain: terrain)
        // What a world has already mined stays mined: each type keeps the share it had left.
        var held: [ResourceType: (left: Double, full: Double)] = [:]
        for d in deposits where d.auto ?? false { let h = held[d.type] ?? (0, 0); held[d.type] = (h.left + d.remainingUnits, h.full + d.initialUnits) }
        for i in generated.indices { if let h = held[generated[i].type], h.full > 0 { generated[i].remaining = generated[i].initialUnits * h.left / h.full } }
        let manual = deposits.filter { !($0.auto ?? false) && $0.type.isDepositable }
        var seen = Set<String>()
        var merged: [ResourceDeposit] = []
        for d in generated + manual {
            let key = "\(d.type.rawValue)|\(d.lat)|\(d.lon)|\(d.concentration)"
            if seen.insert(key).inserted { merged.append(d) }
        }
        return merged
    }

    /// Resource report for a nation (mining, use, trade and GDP bonus).
    func nationResourceReport(_ idx: Int) -> NationResourceReport? {
        civilization?.resourceReport(forNationIndex: idx)
    }

    /// Builds one farm for the nation (using a new idea unlocked by farming
    /// research) when treasury and available ideas allow.
    func buildFarm(nationID: UUID) {
        guard let civ = civilization, civ.buildFarm(nationID: nationID) else { return }
        syncCivilizationUI(force: true)
        saveSession()
    }

    /// Shipping capability and port of a nation.
    func shippingInfo(_ idx: Int) -> NationShippingInfo {
        civilization?.shippingInfo(forNationIndex: idx) ?? NationShippingInfo()
    }

    /// Battlefield and home-terrain familiarity for a war.
    func warTerrainInfo(_ war: CivWar) -> WarTerrainInfo {
        civilization?.warTerrainInfo(for: war) ?? WarTerrainInfo()
    }

    /// War assessment including home-terrain familiarity on the current battlefield.
    func warAssessment(_ war: CivWar) -> (leader: Int?, margin: Double, attackerScore: Double, defenderScore: Double) {
        if let civ = civilization { return civ.warAssessment(for: war) }
        return CivilizationSimulation.warAssessment(for: war, nations: state.nations, wars: state.civWars)
    }

    private func wrapDegrees(_ d: Double) -> Double {
        var x = d.truncatingRemainder(dividingBy: 360.0)
        if x > 180 { x -= 360 }
        if x < -180 { x += 360 }
        return x
    }

    private func commitResource(type: ResourceType, lat: Double, lon: Double, concentration: Double) {
        let c = clampd(concentration, 0.2, 1.0)
        // Start from the live deposits (including any depletion the simulation has
        // applied) rather than a possibly throttled UI copy.
        if let live = civilization?.resourceDeposits {
            state.resources = live
        }
        var merged = false
        for i in state.resources.indices where state.resources[i].type == type {
            let dx = wrapDegrees(Double(state.resources[i].lon) - lon) * cos(lat * .pi / 180.0)
            let dy = Double(state.resources[i].lat) - lat
            if sqrt(dx * dx + dy * dy) < 1.2 {
                if c > state.resources[i].concentration {
                    // Raising the concentration registers the extra units the
                    // richer deposit holds on top of what is still in the ground.
                    let oldInitial = state.resources[i].initialUnits
                    let oldRemaining = state.resources[i].remainingUnits
                    state.resources[i].concentration = c
                    let added = state.resources[i].initialUnits - oldInitial
                    state.resources[i].remaining = min(state.resources[i].initialUnits, oldRemaining + max(0, added))
                }
                merged = true
                break
            }
        }
        if !merged {
            state.resources.append(ResourceDeposit(
                type: type, lat: lat, lon: lon, concentration: c,
                remaining: ResourceDeposit.baseUnits * c
            ))
        }
        resourcesByWorld[worldKey(state.worldSeed)] = state.resources
        renderer.resourceDeposits = state.resources
        civilization?.setResourceDeposits(state.resources)
        saveSession()
    }

    // MARK: Civilisation / nations

    private func handleGlobeClick(point: CGPoint, viewSize: CGSize, lat: Double, lon: Double) {
        guard !state.hasModal else { return }
        if state.selectedDraftNation != nil {
            openNationDraft(at: lat, lon: lon)
            return
        }
        if let warID = renderer.warAt(point: point, viewSize: viewSize) {
            openWarDetails(id: warID)
            return
        }
        if let cityID = renderer.cityAt(point: point, viewSize: viewSize) {
            openCityDetails(id: cityID)
            return
        }
        if let depositID = renderer.resourceAt(point: point, viewSize: viewSize) {
            openResourceDetails(id: depositID)
            return
        }
        // Clicking a nation's territory selects that nation in the Nations tab.
        if let civ = civilization, let owner = civ.nationOwner(atLat: lat, lon: lon) {
            let nation = civ.nations[owner]
            state.selectedNationID = nation.id
            state.selectedCityID = nil
            renderer.selectedCityID = nil
            state.rightPanelTab = .nations
            state.leaderNationID = nation.leader == nil ? nil : nation.id
            selectRegion(lat: lat, lon: lon)
            // Centre the view on the selected spot so zooming (+ / −, scroll, pinch)
            // goes straight into that area.
            renderer.goTo(lat: lat, lon: lon)
            syncCivilizationUI(force: true)
            planetView?.refreshCursor()
            saveSession()
            return
        }
        // Unowned land/ocean: keep the previously selected nation untouched and
        // just inspect/centre the clicked region as before.
        selectRegion(lat: lat, lon: lon)
        renderer.goTo(lat: lat, lon: lon)
    }

    func createRandomNation() {
        guard let civ = civilization, renderer.hasWorld else { return }
        if state.resourceSelection != nil {
            state.resourceSelection = nil
            resourceSelectionChanged()
        }
        let n = civ.createRandomNation()
        state.selectedNationID = n.id
        state.selectedCityID = nil
        renderer.selectedCityID = nil
        state.rightPanelTab = .nations
        syncCivilizationUI(force: true)
        planetView?.refreshCursor()
        saveSession()
    }

    func toggleNationSelection(_ id: UUID) {
        guard let civ = civilization, let n = civ.nations.first(where: { $0.id == id }) else { return }
        if state.selectedNationID == id {
            state.selectedNationID = nil
        } else {
            state.selectedNationID = id
        }
        state.selectedCityID = nil
        renderer.selectedCityID = nil
        if state.selectedNationID != nil, !n.isFounded, state.resourceSelection != nil {
            state.resourceSelection = nil
            resourceSelectionChanged()
        }
        syncCivilizationUI(force: true)
        planetView?.refreshCursor()
    }

    private func paletteIndexUsedByOther(_ index: Int, excluding id: UUID?, civ: CivilizationSimulation) -> Bool {
        guard index >= 0, index < nationPalette.count else { return false }
        let color = nationPalette[index]
        return civ.nations.contains { $0.id != id && $0.color == color }
    }

    private func firstUnusedPaletteIndex(excluding id: UUID?, civ: CivilizationSimulation) -> Int {
        for i in 0..<nationPalette.count where !paletteIndexUsedByOther(i, excluding: id, civ: civ) {
            return i
        }
        return 0
    }

    private func openNationDraft(at lat: Double, lon: Double) {
        guard let civ = civilization, let draft = state.selectedDraftNation,
              let loc = civ.snapToUnownedLand(lat: lat, lon: lon) else { return }
        state.draftNationID = draft.id
        state.nationDraft = loc
        state.draftName = draft.name
        var colorIndex = nearestPaletteIndex(draft.color)
        if paletteIndexUsedByOther(colorIndex, excluding: draft.id, civ: civ) {
            colorIndex = firstUnusedPaletteIndex(excluding: draft.id, civ: civ)
        }
        state.draftColorIndex = colorIndex
        state.draftGovernment = draft.government
        let a = draft.attributes
        state.draftHardWork = a.hardWork
        state.draftIntelligence = a.intelligence
        state.draftStrength = a.strength
        state.draftCreativity = a.creativity
        state.draftDiscipline = a.discipline
        state.draftCooperation = a.cooperation
        state.draftAggression = a.aggression
        state.draftFertility = a.fertility
        state.researchNationID = nil
        state.detailsNationID = nil
        state.cityDetailsID = nil
        state.warDetailsID = nil
        state.grantNationID = nil
        state.selectedCityID = nil
        renderer.selectedCityID = nil
        modalChanged()
    }

    func confirmNationDraft() {
        guard let civ = civilization, let draftID = state.draftNationID, let loc = state.nationDraft,
              let idx = civ.nationIndex(id: draftID) else {
            modalChanged()
            return
        }
        let trimmed = state.draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? civ.nations[idx].name : trimmed
        var colorIndex = min(max(state.draftColorIndex, 0), nationPalette.count - 1)
        // A colour already taken by another nation cannot be chosen again.
        if paletteIndexUsedByOther(colorIndex, excluding: draftID, civ: civ) {
            colorIndex = firstUnusedPaletteIndex(excluding: draftID, civ: civ)
            state.draftColorIndex = colorIndex
        }
        let color = nationPalette[colorIndex]
        let attrs = NationAttributes(
            hardWork: clampd(state.draftHardWork, 0, 1),
            intelligence: clampd(state.draftIntelligence, 0, 1),
            strength: clampd(state.draftStrength, 0, 1),
            creativity: clampd(state.draftCreativity, 0, 1),
            discipline: clampd(state.draftDiscipline, 0, 1),
            cooperation: clampd(state.draftCooperation, 0, 1),
            aggression: clampd(state.draftAggression, 0, 1),
            fertility: clampd(state.draftFertility, 0, 1)
        )
        let ok = civ.foundNation(nationID: draftID, name: name, color: color, government: state.draftGovernment, attributes: attrs, location: loc)
        state.draftNationID = nil
        state.nationDraft = nil
        if ok {
            state.selectedNationID = draftID
            state.selectedCityID = nil
            renderer.selectedCityID = nil
            state.rightPanelTab = .nations
            state.overlayMode = .political
            renderer.overlayMode = Float(OverlayMode.political.rawValue)
            syncCivilizationUI(force: true)
            saveSession()
        }
        modalChanged()
        planetView?.refreshCursor()
    }

    func cancelNationDraft() {
        state.draftNationID = nil
        state.nationDraft = nil
        modalChanged()
    }

    /// Sets a nation's treasury to an arbitrary non-negative gold amount.
    func setNationTreasury(id: UUID, amount: Double) {
        guard let civ = civilization, let idx = civ.nationIndex(id: id) else { return }
        civ.setTreasury(nationID: id, amount: amount)
        state.treasuryInput = String(format: "%.0f", civ.nations[idx].treasury)
        syncCivilizationUI(force: true)
        saveSession()
    }

    func adjustNationTreasury(id: UUID, by delta: Double) {
        guard let civ = civilization, let idx = civ.nationIndex(id: id) else { return }
        setNationTreasury(id: id, amount: civ.nations[idx].treasury + delta)
    }

    func openNationDetails(id: UUID) {
        guard let civ = civilization, let nidx = civ.nationIndex(id: id) else { return }
        state.treasuryInput = String(format: "%.0f", civ.nations[nidx].treasury)
        state.draftNationID = nil
        state.nationDraft = nil
        state.researchNationID = nil
        state.cityDetailsID = nil
        state.warDetailsID = nil
        state.grantNationID = nil
        state.resourceDetailsID = nil
        state.manufacturingNationID = nil
        state.showNationComparison = false
        state.selectedCityID = nil
        renderer.selectedCityID = nil
        state.selectedNationID = id
        state.detailsNationID = id
        modalChanged()
    }

    func openResearch(id: UUID) {
        guard let civ = civilization, civ.nationIndex(id: id) != nil else { return }
        state.draftNationID = nil
        state.nationDraft = nil
        state.detailsNationID = nil
        state.cityDetailsID = nil
        state.warDetailsID = nil
        state.grantNationID = nil
        state.selectedCityID = nil
        renderer.selectedCityID = nil
        state.selectedNationID = id
        state.researchSearch = ""
        state.researchEraFilter = -1
        state.researchNotice = nil
        state.researchFocusIndex = nil
        state.researchHoverIndex = nil
        state.researchScrollX = 0
        state.researchNationID = id
        modalChanged()
    }

    func openCityDetails(id: UUID) {
        guard let civ = civilization, let ci = civ.cityIndex(id: id) else { return }
        state.draftNationID = nil
        state.nationDraft = nil
        state.researchNationID = nil
        state.detailsNationID = nil
        state.cityDetailsID = nil
        state.warDetailsID = nil
        state.grantNationID = nil
        let c = civ.cities[ci]
        if c.ownerIndex >= 0, c.ownerIndex < civ.nations.count {
            state.selectedNationID = civ.nations[c.ownerIndex].id
        }
        // Move the region selector (pin and Selected Region panel) to the city so
        // its local conditions, biome, temperature and wind are shown, and centre
        // the view on it.
        selectRegion(lat: c.lat, lon: c.lon)
        renderer.goTo(lat: c.lat, lon: c.lon)
        state.selectedCityID = id
        renderer.selectedCityID = id
        modalChanged()
        // The map is saved per city on first visit: the layout comes from the
        // city's own seed + founding size + founding era and never changes
        // afterwards; only the era-dependent building styles drift over time.
        if let info = civ.ensureCityMap(id: id) {
            let fields = civ.cityFarming(id: id)
            state.cityMapCityID = id
            state.cityMapRegion = renderer.sim.regionInfo(latDeg: c.lat, lonDeg: c.lon)
            let mountains = renderer.sim.nearbyMountains(forCellIndex: c.cellIndex)
            let tprof = renderer.sim.cityTerrainProfile(forCellIndex: c.cellIndex)
            state.cityMapLayout = CityMapLayout.make(seed: info.seed, sizeClass: info.size, foundingEra: info.foundingEra,
                                                     waterKind: info.waterKind, waterSide: info.waterSide, biome: info.biome,
                                                     population: c.population, mountains: mountains,
                                                     terrainElevation: tprof.elevation, terrainRuggedness: tprof.ruggedness, farming: fields.known, crops: fields.crops, markets: civ.cityHasMarket(id: id),
                                                     course: renderer.sim.shoreCourse(forCellIndex: c.cellIndex, kind: info.waterKind, side: info.waterSide),
                                                     modern: c.ownerIndex >= 0 && c.ownerIndex < civ.nations.count && civ.nations[c.ownerIndex].era >= 10)
            state.cityMapLayout?.worship = civ.cityWorship(id: id); state.cityMapLayout?.venues = civ.cityVenues(id: id); soulsToCity(civ, id)

            let w = cityMapWindowIfNeeded()
            w.title = "City Map — \(c.name)"
            w.makeKeyAndOrderFront(nil)
            // While the city window is up the globe behind it only needs a light
            // background refresh, leaving GPU headroom for the city scene.
            planetView?.preferredFramesPerSecond = 20
            saveSession()
        }
    }

    // MARK: Talking with leaders

    /// Time stands still while the player is with a leader.
    func leaderPageChanged() {
        if state.talkingToLeader || state.speakingToNation {
            guard !state.paused else { return }
            state.paused = true; leaderPausedClock = true; pauseChanged()
        } else if leaderPausedClock {
            leaderPausedClock = false
            if aiActiveRequests > 0 { aiAutoPausedSimulation = true; aiWasPausedBeforeRequest = false } else if state.paused { state.paused = false; pauseChanged() }
        }
    }
    func clockSetByHand() { leaderPausedClock = false }
    private var naturalPace = false

    func speakToLeader(cityID: UUID, leaderID: UUID, text: String?) {
        let talk = LeaderTalk.shared
        guard let civ = civilization, state.aiProvider.isOn, !talk.waiting.contains(leaderID) else { return }
        if let text { guard civ.addLeaderWord(cityID: cityID, leaderID: leaderID, visitor: true, text: String(text.prefix(2000))) else { return }; syncCivilizationUI(force: true) }
        guard let city = civ.cities.first(where: { $0.id == cityID }), let leader = city.leader, leader.id == leaderID, leader.talk?.last?.visitor == true, let brief = leaderBrief(city, leader, civ) else { return }
        let settings = civ.nations.indices.contains(city.ownerIndex) ? aiSettings(for: civ.nations[city.ownerIndex]) : state.aiSettings
        guard !settings.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { talk.trouble[leaderID] = "No AI model is selected in the AI tab."; return }
        talk.trouble[leaderID] = nil; talk.waiting.insert(leaderID); state.aiRequestCount += 1
        OllamaClient.chat(settings: settings, messages: LeaderMind.messages(leader.talk ?? [], system: LeaderMind.prompt(brief)), temperature: 0.8) { [weak self] result in
            talk.waiting.remove(leaderID)
            guard let self, let civ = self.civilization else { return }
            switch result {
            case .success(let raw):
                let said = LeaderMind.spoken(raw, name: leader.name)
                if said.isEmpty { talk.trouble[leaderID] = "The model sent no words."; return }
                guard civ.addLeaderWord(cityID: cityID, leaderID: leaderID, visitor: false, text: said) else { return }
                self.syncCivilizationUI(force: true); self.saveSession()
            case .failure(let error):
                talk.trouble[leaderID] = "No answer came: \(error.localizedDescription)"
            }
        }
    }

    // MARK: Talking, as God, with the leader of a nation

    func leaderPanelChanged() {
        leaderContainer?.isHidden = state.leaderNationID == nil
        if state.leaderNationID == nil { focusGlobe() }
    }
    func liftDecree(_ d: UUID, of id: UUID) { civilization?.liftDecree(nationID: id, d); syncCivilizationUI(force: true); saveSession() }

    func speakToNation(_ id: UUID, leaderID: UUID, text: String?) {
        let talk = NationTalk.shared
        guard let civ = civilization, state.aiProvider.isOn, !talk.waiting.contains(leaderID) else { return }
        if let text { guard civ.addNationWord(nationID: id, leaderID: leaderID, byGod: true, text: String(text.prefix(2000))) else { return }; syncCivilizationUI(force: true) }
        guard let i = civ.nationIndex(id: id), let leader = civ.nations[i].leader, leader.id == leaderID, let said = leader.talk?.last, said.visitor, let brief = nationBrief(i, civ) else { return }
        let settings = aiSettings(for: civ.nations[i])
        guard !settings.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { talk.trouble[leaderID] = "No AI model is selected in the AI tab."; return }
        talk.trouble[leaderID] = nil; talk.waiting.insert(leaderID); state.aiRequestCount += 1
        OllamaClient.chat(settings: settings, messages: LeaderMind.messages(leader.talk ?? [], system: NationMind.prompt(brief)), temperature: 0.7) { [weak self] result in
            talk.waiting.remove(leaderID); guard let self, let civ = self.civilization else { return }
            switch result {
            case .success(let raw): if !civ.answer(nationID: id, leaderID: leaderID, asked: said.text, raw: raw) { talk.trouble[leaderID] = "The model sent no words." }; self.syncCivilizationUI(force: true); self.saveSession()
            case .failure(let error): talk.trouble[leaderID] = "No answer came: \(error.localizedDescription)"
            }
        }
    }

    /// What the leader of a nation knows of their people, their neighbours and God's orders.
    func nationBrief(_ i: Int, _ civ: CivilizationSimulation) -> NationBrief? {
        let n = civ.nations[i]; guard let l = n.leader, let home = n.capitalCityID.flatMap({ civ.city(id: $0) }) ?? civ.citiesOwned(by: i).first, let town = leaderBrief(home, l, civ) else { return nil }
        return civ.brief(i, town: town)
    }

    // MARK: Talking, as God, with anyone in the street

    private var pace: Double { naturalPace ? min(1, state.speed) : state.speed }
    func personTalkChanged(_ open: Bool) {
        if SoulTalk.shared.tell == nil { SoulTalk.shared.tell = { [weak self] reports, memories in
            guard let self, let civ = self.civilization else { return }; for r in reports { civ.gathered(r) }; for m in memories where !civ.remember(m) { CityFollowed.shared.remember(m, day: civ.elapsedDayCount) }; if !reports.isEmpty { self.syncCivilizationUI(force: true); self.saveSession() } } }
        guard naturalPace != open else { return }; naturalPace = open; renderer?.simSpeed = pace }

    /// Tells the city view who was sent to preach, who came from elsewhere, and who went away.
    private func soulsToCity(_ civ: CivilizationSimulation, _ id: UUID) {
        let h = civ.herald(cityID: id); if state.cityMapLayout?.herald != h { state.cityMapLayout?.herald = h }
        let day = civ.elapsedDayCount, c = civ.city(id: id), g = (c?.souls ?? []).filter { $0.moved && $0.journey == nil && day < $0.life.dies }.map { s in CityGuest(key: s.key, born: s.life.born, dies: s.life.dies, female: s.life.who.female, child: s.life.who.child, scan: s.life.who.scan, skin: s.life.who.skin, hair: s.life.who.hair, build: s.life.who.build) }
        if state.cityMapLayout?.guests != g { state.cityMapLayout?.guests = g }
        CityClosets.set(Dictionary(civ.cities.flatMap { ($0.souls ?? []).compactMap { s in s.life.who.closet.map { (s.key, $0) } } }, uniquingKeysWith: { $1 }))
        CityBorn.set(away: Dictionary(civ.cities.flatMap { ($0.gone ?? []).map { ($0.key, $0.day) } }, uniquingKeysWith: max))
    }

    func speakToPerson(cityID: UUID, life: CityLife, text: String?) {
        let talk = SoulTalk.shared, seen = CityFollowed.shared, key = seen.who?.key ?? life.who.key
        guard let civ = civilization, state.aiProvider.isOn, !talk.waiting.contains(key) else { return }
        if let text { guard civ.addSoulWord(cityID: cityID, key: key, life: life, byGod: true, text: String(text.prefix(2000))) else { return }; syncCivilizationUI(force: true) }
        guard let soul = civ.soul(key), let city = civ.soulCity(key), let said = soul.talk.last, said.visitor, civ.elapsedDayCount < soul.life.dies, let place = leaderBrief(city, city.leader ?? CityLeader(name: "nobody", female: false, portrait: "", era: 0, bornDay: 0, diesDay: 0, traits: LeaderTraits()), civ) else { return }
        let settings = civ.nations.indices.contains(city.ownerIndex) ? aiSettings(for: civ.nations[city.ownerIndex]) : state.aiSettings
        guard !settings.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { talk.trouble[key] = "No AI model is selected in the AI tab."; return }
        let here = seen.who?.key == key && !seen.left, near = civ.peoples(near: city).map { (people: civ.nations[$0.ownerIndex].name, place: $0.name) }, faiths = Array(Set((city.faiths ?? []).compactMap { civ.faith($0.faith)?.name } + civ.peoples(near: city, most: 4).compactMap { $0.faiths?.first.flatMap { civ.faith($0.faith)?.name } })).sorted()
        let single = soul.life.who.child ? [] : suitors(for: soul, in: city, civ).prefix(5).map { "\(CityHappening.first($0.name)) (\($0.age(civ.elapsedDayCount)), \($0.who.title.lowercased()))" }
        let brief = SoulBrief(soul: soul, place: place, faith: soul.faith.flatMap { civ.faith($0) }, faiths: faiths, peoples: near, singles: Array(single), doing: here && !talk.open ? seen.now.doing : "", at: here ? seen.now.place : "")
        talk.trouble[key] = nil; talk.waiting.insert(key); state.aiRequestCount += 1
        OllamaClient.chat(settings: settings, messages: LeaderMind.messages(soul.talk, system: SoulMind.prompt(brief)), temperature: 0.8) { [weak self] result in
            talk.waiting.remove(key); guard let self, let civ = self.civilization else { return }
            switch result {
            case .success(let raw): self.personAnswered(civ, cityID: city.id, key: key, asked: said.text, raw: raw, name: soul.life.name, faiths: faiths, places: near.flatMap { [$0.people, $0.place] })
            case .failure(let error): talk.trouble[key] = "No answer came: \(error.localizedDescription)"
            }
        }
    }
    /// Writes down what was said and has the deeds done.
    private func personAnswered(_ civ: CivilizationSimulation, cityID: UUID, key: UInt64, asked: String, raw: String, name: String, faiths: [String], places: [String]) {
        let (read, words) = SoulOrder.read(raw), said = LeaderMind.spoken(words, name: name), orders = SoulOrder.complete(read, with: SoulOrder.guess(asked, reply: said, faiths: faiths, places: places)), talk = SoulTalk.shared
        if said.isEmpty, orders.isEmpty { talk.trouble[key] = "The model sent no words."; return }
        guard civ.addSoulWord(cityID: cityID, key: key, life: nil, byGod: false, text: said.isEmpty ? "…" : said) else { return }
        var mate: CityLife?; for o in orders { if case .marry(let n) = o, let s = civ.soul(key), let c = civ.soulCity(key) { mate = match(n, for: s, in: c, civ); if mate == nil, let n { talk.trouble[key] = "\(n) cannot be married." } } }
        let all = civ.obey(key, orders.filter { if case .marry(let n) = $0 { return mate != nil || n == nil }; return true }, spouse: mate), pause = Float(min(9, 1.5 + Double(said.count) / 16)); var tasks: [SoulTask] = []
        // Gatherings and weddings go on in the streets whether or not anyone is watched there.
        for t in all { switch t {
            case .gather(var g): g.pause = pause; if talk.near?(key).isEmpty == false { talk.calls.append((key, .gather(g))) } else if g.invites { let n = Int(min(40, (civ.soulCity(key)?.population ?? 0) * 0.3)); civ.gathered(SoulReport(wedding: false, host: key, mate: nil, topic: g.topic, faith: g.worship?.faith, place: "the middle of the place", asked: n, came: Int(Double(n) * (0.3 + 0.6 * g.persuasion)), won: Int(Double(n) * 0.25 * g.persuasion))) }
            case .wed(var w): w.pause = pause; if talk.near?(key).isEmpty == false { talk.calls.append((key, .wed(w))) }
            default: tasks.append(t) } }
        if CityFollowed.shared.who?.key == key, !CityFollowed.shared.left { talk.tasks += [(key, .speak(Float(min(14, 2 + said.count / 14))))] + tasks.map { (key, $0) } }
        for t in tasks { if case .lacks(let w) = t { talk.trouble[key] = "\(name.split(separator: " ").first ?? "") does not own: \(w)." } }
        syncCivilizationUI(force: true); saveSession()
    }

    private func lifeInTown(_ w: CitySomeone, _ place: CityPlace, _ civ: CivilizationSimulation) -> CityLife { civ.soul(w.key)?.life ?? { let l = CityFollowed.shared.resident(w, place, day: civ.elapsedDayCount) { civ.soul($0) }; return l.who.key == w.key ? l : CityLife(w, place, day: civ.elapsedDayCount) }() }
    private func townOf(_ c: City, _ civ: CivilizationSimulation) -> CityPlace? { guard let l = state.cityMapLayout, civ.nations.indices.contains(c.ownerIndex) else { return nil }; let n = civ.nations[c.ownerIndex]; return CityPlace(city: c, nation: n, layout: l, wars: state.civWarHistory, era: n.era, wealth: 2) }
    /// Those near someone who are not married and of an age with them, the likeliest first.
    private func suitors(for s: CitySoul, in c: City, _ civ: CivilizationSimulation, married: Bool = false) -> [CityLife] {
        guard let place = townOf(c, civ), let all = SoulTalk.shared.near?(s.key) else { return [] }; let day = civ.elapsedDayCount, y = CityLife.year; var out: [(CityLife, Double)] = []
        for (i, w) in all.enumerated() where !w.child && w.female != s.life.who.female && (day - w.born) / y >= 18 && abs(w.born - s.life.born) < 16 * y { let l = lifeInTown(w, place, civ), taken = l.partner.map { $0.dies > day } == true && l.married.map { $0 <= day } == true; if taken && !married || civ.soul(w.key)?.journey != nil { continue }; out.append((l, Double(i) * 0.25 + abs(w.born - s.life.born) / y + (taken ? 40 : 0))); if out.count > 24 { break } }
        return out.sorted { $0.1 < $1.1 }.map(\.0)
    }
    /// Whom God means: someone of that name or that work, or else whoever suits best, who is then known by that name. Nobody under age is ever married.
    private func match(_ n: String?, for s: CitySoul, in c: City, _ civ: CivilizationSimulation) -> CityLife? {
        let day = civ.elapsedDayCount; guard let place = townOf(c, civ), let all = SoulTalk.shared.near?(s.key), !all.isEmpty, s.life.age(day) >= 18 else { return nil }
        if let n { let low = n.lowercased(), one = CityHappening.first(low)
            func called(_ w: CitySomeone) -> String { civ.soul(w.key)?.life.name ?? CityFollowed.shared.life(of: w.key)?.name ?? CityLife.name(of: w) }
            let hits = all.filter { let q = called($0).lowercased(); return q == low || CityHappening.first(q) == one }; if let w = hits.first(where: { !$0.child && (day - $0.born) / CityLife.year >= 18 }) { return lifeInTown(w, place, civ) }; if !hits.isEmpty { return nil }
            if let w = all.first(where: { !$0.child && (day - $0.born) / CityLife.year >= 18 && $0.title.lowercased() == low.replacingOccurrences(of: "the ", with: "") }) { return lifeInTown(w, place, civ) } }
        guard var l = suitors(for: s, in: c, civ).first ?? suitors(for: s, in: c, civ, married: true).first else { return nil }; if let n, civ.soul(l.who.key) == nil { l.rename(CityHappening.first(n)) }; return l
    }

    /// What this leader knows of their own life, people and surroundings today.
    func leaderBrief(_ c: City, _ l: CityLeader, _ civ: CivilizationSimulation) -> LeaderBrief? {
        guard civ.nations.indices.contains(c.ownerIndex) else { return nil }
        let i = c.ownerIndex, n = civ.nations[i], day = civ.elapsedDayCount, here = renderer.sim.regionInfo(latDeg: c.lat, lonDeg: c.lon)
        func name(_ k: Int) -> String { civ.nations.indices.contains(k) ? civ.nations[k].name : "a forgotten people" }
        func ago(_ d: Double) -> String { let y = Int((day - d) / 365.2425); return y < 1 ? "within the year" : y == 1 ? "a year ago" : "\(y) years ago" }
        var b = LeaderBrief(leader: l, era: n.era, day: day)
        b.city = c.name; b.isCapital = c.isCapital; b.population = c.population; b.happiness = c.happiness; b.crime = c.crimeRate ?? 0.05; b.walls = (c.wallsLevel ?? 0) > 0 ? c.wallsName : nil
        let old = Int((day - c.foundedDay) / 365.2425); b.founded = old < 1 ? "The place was founded this year." : old < 60 ? "The place was founded \(old) years ago, within living memory." : "The place is \(n.era < 3 ? "older than anyone's grandparents" : "about \(old < 200 ? old / 10 * 10 : old / 50 * 50) years old")."
        b.occupiedFrom = c.founderIndex != c.ownerIndex ? name(c.founderIndex) : nil
        b.nation = n.name; b.government = n.government.displayName; b.hasTreasury = n.hasTreasury; b.taxRate = n.taxRate(in: c); b.treasury = n.treasury; b.cities = max(1, civ.citiesOwned(by: i).count)
        b.landscape = here.biomeType.displayName.lowercased() + (here.altitudeM > 900 ? " high in the hills" : ""); b.season = CitySeason.on(dayOfYear: Double(CityMapSnapshot.calendarDay(here)), latitude: c.lat).name
        b.weather = here.condition.displayName; b.hour = here.localSeconds / 3600; b.temperature = here.tempC; b.latitude = c.lat; b.coastal = (civ.ensureCityMap(id: c.id)?.waterKind ?? 0) > 0
        b.foodSecurity = n.foodSecurity; b.crops = n.crops; b.literacy = n.literacyRate ?? 0
        b.wars = civ.activeWars(forNationIndex: i).map { w in let foe = w.attacker == i ? w.defender : w.attacker; return "\(w.attacker == i ? "your people attacked" : "your people were attacked by") \(name(foe)), begun \(ago(w.startDay))" }
        b.neighbours = civ.landNeighbours(ofNationIndex: i).map(name)
        b.recentWars = civ.warHistory.filter { ($0.attackerIndex == i || $0.defenderIndex == i) && $0.endDay != nil && day - $0.endDay! < 60 * 365.2425 }.suffix(4).map { w in let won = w.winnerIndex; return "against \(w.attackerIndex == i ? w.defenderName : w.attackerName), ended \(ago(w.endDay!)), \(won == nil ? "with no clear winner" : won == i ? "won" : "lost")" }
        // The arts of this age and the last one by name; older ones go without saying. The unknown ones mark where knowledge ends.
        let all = TechTree.technologies, has = { (t: Technology) in n.researched.indices.contains(t.index) && n.researched[t.index] }
        func arts(_ t: [Technology]) -> [String] { var seen = Set<String>(); return t.map { TechTree.baseName($0.name) }.filter { seen.insert($0).inserted } }
        let practised = Set(arts(all.filter(has)))
        b.known = arts(all.filter { has($0) && $0.era >= n.era - 1 }) + (n.era > 1 ? ["and everything the ages before them knew"] : [])
        b.unknown = Array(arts(all.filter { $0.era >= n.era && $0.era <= n.era + 2 }).filter { !practised.contains($0) }.prefix(30))
        b.studying = n.currentTech.flatMap { TechTree.tech($0) }.map { let a = TechTree.baseName($0.name); return practised.contains(a) ? "how to do better at \(a)" : a }
        b.carries = LeaderProp.carried(portrait: l.portrait)
        b.beliefs = (c.faiths ?? []).filter { $0.share > 0.02 }.compactMap { s in civ.faith(s.faith).map { f in
            let many = s.share > 0.9 ? "Nearly everyone follows" : s.share > 0.5 ? "Most follow" : s.share > 0.2 ? "Many follow" : "A few follow", t = f.teachings.map { $0.about } + (f.sayings ?? []).map { "\"\($0)\"" }
            return "\(many) \(f.name) (\(f.form.about))\(s.housed != nil ? " They meet at \(CityFaithCard.a(f.place(era: n.era)))." : "")\(t.isEmpty ? "" : " It teaches: " + t.joined(separator: " "))\(f.byPlayer == true ? " The king themself taught it." : "")\(f.saint.map { $0.city == c.id ? " \($0.name) is in the city now and preaches it in the square." : " \($0.name) carries it from city to city and is in \($0.place) now." } ?? "")" } }
        return b
    }

    func selectNationLeader(nationID: UUID, candidateID: UUID) {
        guard civilization?.selectNationLeader(nationID: nationID, candidateID: candidateID) == true else { return }
        syncCivilizationUI(force: true)
        saveSession()
    }

    func selectCityLeader(cityID: UUID, candidateID: UUID) {
        guard civilization?.selectLeader(cityID: cityID, candidateID: candidateID) == true else { return }
        syncCivilizationUI(force: true)
        saveSession()
    }

    func bringFaith(_ f: Faith, to cityID: UUID, saint: CityLeader?) {
        guard let civ = civilization, civ.faith(f.id) != nil ? civ.teach(f.id, teachings: f.teachings, sayings: f.sayings ?? []) : civ.introduceFaith(f, cityID: cityID, saint: saint) else { return }
        syncCivilizationUI(force: true)
        saveSession()
    }
    func saintCandidates(_ cityID: UUID) -> [CityLeader] { civilization?.saintCandidates(cityID: cityID) ?? [] }
    func canonize(_ p: CityLeader, faith: UUID, cityID: UUID) {
        guard civilization?.canonize(p, faith: faith, cityID: cityID) == true else { return }
        syncCivilizationUI(force: true)
        saveSession()
    }

    // MARK: City map popup window

    private func cityMapWindowIfNeeded() -> NSWindow {
        if let w = cityMapWindow { return w }
        let contentRect = NSRect(x: 0, y: 0, width: 1060, height: 700)
        let w = NSWindow(
            contentRect: contentRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        w.title = "City Map"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isMovableByWindowBackground = true
        w.backgroundColor = NSColor(red: 0.045, green: 0.055, blue: 0.085, alpha: 1.0)
        w.appearance = NSAppearance(named: .darkAqua)
        w.minSize = NSSize(width: 840, height: 560)
        w.collectionBehavior = [.fullScreenAuxiliary]
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.setFrameAutosaveName("WorldSimCityMapWindow")
        let restored = w.setFrameUsingName("WorldSimCityMapWindow")
        if !restored {
            if let m = window {
                let f = m.frame
                let x = f.midX - contentRect.width / 2
                let y = f.midY - contentRect.height / 2
                w.setFrameOrigin(NSPoint(x: x.rounded(), y: y.rounded()))
            } else {
                w.center()
            }
        }
        let host = NSHostingView(rootView: CityMapWindowView().environmentObject(state))
        w.contentView = host
        cityMapWindow = w
        return w
    }

    private func closeCityMapWindow() {
        state.cityMapCityID = nil
        state.cityMapLayout = nil
        state.cityMapRegion = nil
        cityMapWindow?.orderOut(nil)
        if state.battle == nil { planetView?.preferredFramesPerSecond = 60 }
    }

    // MARK: Battle window

    /// Opens the front of a war as a live battlefield: both nations' real armies,
    /// fleets and air forces, on the land, in the weather and at the time of day of the front.
    func openBattle(id: UUID) {
        guard let civ = civilization, let renderer = renderer, let war = civ.wars.first(where: { $0.id == id }), civ.nations.indices.contains(war.attacker), civ.nations.indices.contains(war.defender) else { return }
        closeModal()
        if state.battle == nil, let l = leftBattle, l.battle.war.id == id, l.battle.ending == nil, civ.elapsedDayCount - l.day < 30 { state.battle = l.battle; refreshBattle() }
        if state.battle?.war.id != id || state.battle?.ending != nil {
            let terrain = civ.warTerrainInfo(for: war), place = civ.warFrontLocation(war), a = civ.nations[war.attacker], d = civ.nations[war.defender]
            let home = civ.cities.first { $0.id == d.capitalCityID }, lat = place?.lat ?? home?.lat ?? 0, lon = place?.lon ?? home?.lon ?? 0, cell = terrain.battleCell ?? home?.cellIndex ?? 0
            let region = renderer.sim.regionInfo(latDeg: lat, lonDeg: lon), prof = renderer.sim.cityTerrainProfile(forCellIndex: cell), assess = civ.warAssessment(for: war)
            let land = terrain.battleBiome ?? region.biomeType, biome: Biome = land == .ocean || land == .seaIce ? .grassland : land, seed = withUnsafeBytes(of: id.uuid) { $0.loadUnaligned(as: UInt64.self) }
            let ratio = Float(clampd(assess.attackerScore / max(1e-9, assess.defenderScore), 0.33, 3)), coastal = civ.warSeaAirInfo(for: war).coastal
            func side(_ n: Nation, _ s: Float) -> BattleSide { let c = civ.cities.first { $0.id == n.capitalCityID }, r = c.map { renderer.sim.regionInfo(latDeg: $0.lat, lonDeg: $0.lon) }; return BattleSide(nation: n, strength: s, capital: c, biome: r?.biomeType ?? biome, temperature: r?.tempC ?? 15) }
            let setup = BattleSetup(seed: seed, sides: [side(a, ratio), side(d, 1 / ratio)], coastal: coastal)
            let layout = BattleScene.layout(.init(seed: seed, biome: biome, elevation: prof.elevation, ruggedness: prof.ruggedness, mountains: renderer.sim.nearbyMountains(forCellIndex: cell), coastal: coastal))
            let scene = BattleScene(setup), begins = BattleHours.begins(era: setup.sides.map(\.era).max()!, latitude: region.lat, day: CityMapSnapshot.calendarDay(region), seconds: region.localSeconds)
            state.battle = LiveBattle(war: war, attacker: a, defender: d, cell: cell, lat: lat, lon: lon, layout: layout, scene: scene, region: daylight(region, from: begins, scene), begins: begins, waited: begins != nil && begins != region.localSeconds, assessment: assess, ending: nil)
        }
        let w = battleWindow ?? popupWindow(title: "Battle", size: NSSize(width: 1240, height: 800), minSize: NSSize(width: 980, height: 620), autosave: "WorldSimBattleWindow", content: BattleWindowView().environmentObject(state)); battleWindow = w
        w.title = "Battle — \(state.battle?.attacker.name ?? "") vs \(state.battle?.defender.name ?? "")"
        w.makeKeyAndOrderFront(nil); planetView?.preferredFramesPerSecond = 20
    }

    /// Armies without electric light fight by day: the field keeps its own hour, which runs on with the fighting.
    private func daylight(_ r: RegionInfo, from start: Double?, _ scene: BattleScene) -> RegionInfo {
        guard let start else { return r }; var r = r; let day = CityMapSnapshot.calendarDay(r)
        r.localSeconds = BattleHours.hour(from: start, after: scene.ready ? Double(scene.sim.time) : 0, latitude: r.lat, day: day); r.solarElevationDeg = BattleHours.elevation(latitude: r.lat, day: day, seconds: r.localSeconds); r.isNight = false; return r
    }
    /// Keeps the open battlefield in step with the war, the sky and the clock.
    private func refreshBattle() {
        guard var b = state.battle, let civ = civilization, let renderer = renderer else { return }
        b.region = daylight(renderer.sim.regionInfo(latDeg: b.lat, lonDeg: b.lon), from: b.begins, b.scene)
        if b.ending == nil {
            if let war = civ.wars.first(where: { $0.id == b.war.id }) {
                b.war = war; b.assessment = civ.warAssessment(for: war); if civ.nations.indices.contains(war.attacker) { b.attacker = civ.nations[war.attacker] }; if civ.nations.indices.contains(war.defender) { b.defender = civ.nations[war.defender] }
            } else {
                let rec = civ.warHistory.last { $0.attackerIndex == b.war.attacker && $0.defenderIndex == b.war.defender && $0.startDay == b.war.startDay }
                b.assessment.leader = rec?.winnerIndex; b.ending = rec?.winnerIndex.map { $0 == b.war.attacker ? "\(b.attacker.name) won the war" : "\(b.defender.name) won the war" } ?? "The war is over — no clear winner"
            }
        }
        state.battle = b
    }

    func closeBattleWindow() {
        guard state.battle != nil else { return }
        leaveBattle(); battleWindow?.orderOut(nil)
        if state.cityMapCityID == nil { planetView?.preferredFramesPerSecond = 60 }
        window?.makeKeyAndOrderFront(nil); focusGlobe()
    }

    /// A separate dark window with a draggable header, remembered where it was left.
    private func popupWindow<V: View>(title: String, size: NSSize, minSize: NSSize, autosave: String, content: V) -> NSWindow {
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = title; w.titleVisibility = .hidden; w.titlebarAppearsTransparent = true
        w.backgroundColor = NSColor(red: 0.045, green: 0.055, blue: 0.085, alpha: 1.0); w.appearance = NSAppearance(named: .darkAqua)
        w.minSize = minSize; w.collectionBehavior = [.fullScreenPrimary]; w.isReleasedWhenClosed = false; w.delegate = self; w.setFrameAutosaveName(autosave)
        if !w.setFrameUsingName(autosave) { if let f = window?.frame { w.setFrameOrigin(NSPoint(x: (f.midX - size.width / 2).rounded(), y: (f.midY - size.height / 2).rounded())) } else { w.center() } }
        w.contentView = NSHostingView(rootView: content); return w
    }

    func warSeaAirInfo(_ war: CivWar) -> WarSeaAirInfo { civilization?.warSeaAirInfo(for: war) ?? WarSeaAirInfo() }

    func openWarDetails(id: UUID) {
        guard let civ = civilization, civ.wars.contains(where: { $0.id == id }) else { return }
        state.draftNationID = nil
        state.nationDraft = nil
        state.researchNationID = nil
        state.detailsNationID = nil
        state.cityDetailsID = nil
        state.grantNationID = nil
        state.selectedCityID = nil
        renderer.selectedCityID = nil
        state.warDetailsID = id
        modalChanged()
    }

    /// Opens one AI conversation in a larger popup box.
    func openDialogDetail(id: UUID) {
        guard state.aiDialogs.contains(where: { $0.id == id }) else { return }
        state.dialogDetailID = id
        modalChanged()
    }

    /// Opens one internal AI decision in a larger popup box.
    func openDecisionDetail(id: UUID) {
        guard state.aiLog.contains(where: { $0.id == id }) else { return }
        state.decisionDetailID = id
        modalChanged()
    }

    /// Opens one war report (ongoing or historical) in a large readable popup.
    func openWarRecordDetail(record: CivWarRecord) {
        state.warDetailsID = nil
        state.dialogDetailID = nil
        state.decisionDetailID = nil
        state.nearWarDetailID = nil
        state.warRecordDetail = record
        modalChanged()
    }

    /// Opens one near-war crisis in a large readable popup.
    func openNearWarDetail(id: UUID) {
        guard state.nearWarRecords.contains(where: { $0.id == id }) else { return }
        state.warDetailsID = nil
        state.dialogDetailID = nil
        state.decisionDetailID = nil
        state.warRecordDetail = nil
        state.nearWarDetailID = id
        modalChanged()
    }

    /// Opens the all-nations comparison table.
    func openRegionYearSummary() {
        guard renderer.hasWorld, state.hasRegion else { return }
        state.regionYearSummary = renderer.sim.regionYearSummary(latDeg: state.region.lat, lonDeg: state.region.lon)
        state.showRegionYearSummary = state.regionYearSummary != nil
        modalChanged()
    }

    func openNationComparison() {
        guard let civ = civilization, !civ.nations.isEmpty else { return }
        state.draftNationID = nil
        state.nationDraft = nil
        state.researchNationID = nil
        state.detailsNationID = nil
        state.cityDetailsID = nil
        state.warDetailsID = nil
        state.grantNationID = nil
        state.resourceDetailsID = nil
        state.manufacturingNationID = nil
        state.showNationComparison = true
        state.compareSortColumn = .metric
        state.compareSortAscending = !state.compareMetric.higherIsBetter
        modalChanged()
    }

    /// Opens the manufacturing list for a nation.
    func openManufacturing(id: UUID) {
        guard let civ = civilization, civ.nationIndex(id: id) != nil else { return }
        state.researchNationID = nil
        state.grantNationID = nil
        state.cityDetailsID = nil
        state.warDetailsID = nil
        state.resourceDetailsID = nil
        state.detailsNationID = id
        state.manufacturingNationID = id
        state.manufacturingSearch = ""
        modalChanged()
    }

    /// Opens the details sheet for a map resource deposit.
    func openResourceDetails(id: UUID) {
        guard let civ = civilization, civ.resourceDeposits.contains(where: { $0.id == id }) else { return }
        state.resourceDetailsID = id
        modalChanged()
    }

    /// Nation currently working a deposit, if any.
    func depositOwnerIndex(id: UUID) -> Int? {
        civilization?.depositOwnerIndex(id: id)
    }

    /// Changes a deposit's resource level (% concentration) and re-registers its
    /// amount as 8,000,000 × level units.
    func setResourceDepositLevel(id: UUID, concentration: Double) {
        guard let civ = civilization, civ.setDepositLevel(id: id, concentration: concentration) else { return }
        let live = civ.resourceDeposits
        state.resources = live
        renderer?.resourceDeposits = live
        resourcesByWorld[worldKey(state.worldSeed)] = live
        depositSaveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.saveSession() }
        depositSaveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    // MARK: Resource node right-click menu

    private func handleGlobeRightClick(point: CGPoint, viewSize: CGSize) {
        guard !state.hasModal else { return }
        guard let depositID = renderer?.resourceAt(point: point, viewSize: viewSize),
              let civ = civilization,
              let deposit = civ.resourceDeposits.first(where: { $0.id == depositID }) else { return }
        let ownerIdx = civ.depositOwnerIndex(id: depositID)
        let menu = NSMenu(title: deposit.type.displayName)
        let header = NSMenuItem(title: "\(deposit.type.displayName) deposit", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        let details = NSMenuItem(title: "Details…", action: #selector(menuResourceDetails(_:)), keyEquivalent: "")
        details.target = self
        details.representedObject = deposit.id
        menu.addItem(details)
        menu.addItem(.separator())
        if let oi = ownerIdx, oi >= 0, oi < civ.nations.count {
            let nation = civ.nations[oi]
            let giftRoot = NSMenuItem(title: "Gift", action: nil, keyEquivalent: "")
            let giftMenu = NSMenu(title: "Gift")
            let pickerItem = NSMenuItem(title: "Gift Technology to \(nation.name)… (picker)", action: #selector(menuOpenGiftPicker(_:)), keyEquivalent: "")
            pickerItem.target = self
            pickerItem.representedObject = nation.id.uuidString
            giftMenu.addItem(pickerItem)
            giftMenu.addItem(.separator())
            let gifted = Set(nation.gifted ?? [])
            var count = 0
            for era in 0..<TechTree.eras.count {
                let techs = TechTree.technologies.filter { $0.era == era && !nation.researched[$0.index] && !gifted.contains($0.index) }
                if techs.isEmpty { continue }
                let eraItem = NSMenuItem(title: TechTree.eras[era], action: nil, keyEquivalent: "")
                let eraMenu = NSMenu(title: TechTree.eras[era])
                for t in techs {
                    let item = NSMenuItem(title: t.name, action: #selector(menuGiftTechnology(_:)), keyEquivalent: "")
                    item.target = self
                    item.representedObject = "\(nation.id.uuidString)|\(t.index)"
                    eraMenu.addItem(item)
                    count += 1
                }
                eraItem.submenu = eraMenu
                giftMenu.addItem(eraItem)
            }
            if count == 0 {
                let none = NSMenuItem(title: "All technologies already known or granted", action: nil, keyEquivalent: "")
                none.isEnabled = false
                giftMenu.addItem(none)
            }
            giftRoot.submenu = giftMenu
            menu.addItem(giftRoot)
        } else {
            let none = NSMenuItem(title: "No nation controls this resource", action: nil, keyEquivalent: "")
            none.isEnabled = false
            menu.addItem(none)
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc private func menuResourceDetails(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? UUID { openResourceDetails(id: id) }
    }

    @objc private func menuOpenGiftPicker(_ sender: NSMenuItem) {
        if let s = sender.representedObject as? String, let id = UUID(uuidString: s) { openGrantPicker(id: id) }
    }

    @objc private func menuGiftTechnology(_ sender: NSMenuItem) {
        guard let s = sender.representedObject as? String else { return }
        let parts = s.split(separator: "|")
        guard parts.count == 2, let id = UUID(uuidString: String(parts[0])),
              let idx = Int(parts[1]), let civ = civilization else { return }
        giftTechnology(to: id, techIndex: idx)
    }

    func openGrantPicker(id: UUID) {
        guard let civ = civilization, civ.nationIndex(id: id) != nil else { return }
        state.researchNationID = nil
        state.cityDetailsID = nil
        state.warDetailsID = nil
        state.grantNationID = id
        state.grantSearch = ""
        state.grantEraFilter = -1
        state.grantNotice = nil
        modalChanged()
    }

    func closeGrantPicker() {
        state.grantNationID = nil
        state.grantNotice = nil
        modalChanged()
    }

    func grantTechnology(techIndex: Int) {
        guard let id = state.grantNationID else { return }
        giftTechnology(to: id, techIndex: techIndex)
    }

    /// Gives a technology to a nation for free (from the grant picker, the
    /// research tree's right-click menu or a resource node's Gift menu). A double-click
    /// in the research tree gives everything it rests on as well.
    @discardableResult
    func giftTechnology(to nationID: UUID, techIndex: Int, withPrerequisites: Bool = false) -> Bool {
        guard let civ = civilization else { return false }
        let result = withPrerequisites ? civ.grantChain(nationID: nationID, techIndex: techIndex)
            : civ.grantTechnology(nationID: nationID, techIndex: techIndex)
        let msg: String
        var ok = true
        switch result {
        case .grantedActive(let m), .grantedPending(let m):
            msg = m
        case .message(let m):
            msg = m
            ok = false
        }
        if state.researchNationID != nil || state.grantNationID == nil {
            state.researchNotice = msg
        }
        if state.grantNationID != nil {
            state.grantNotice = msg
        }
        syncCivilizationUI(force: true)
        saveSession()
        return ok
    }

    /// Hides the waiting dialog without cancelling any in-flight AI request.
    func hideAIProgressDialog() {
        state.showAIProgressDialog = false
        modalChanged()
    }

    /// Cancels every in-flight AI request (decision batches, trade talks and
    /// near-war crises). The cancelled replies are ignored — no decisions are
    /// applied, no error entries or dialogs are logged — and the simulation
    /// returns to its previous pause state so the user can change settings.
    func cancelAIRequests() {
        if aiRequestTasks.isEmpty {
            aiLocalQueue.removeAll()
            aiInFlight.remove(aiLocalQueueKey)
            state.aiInFlight = aiInFlight.count
            for t in aiProgressTrackers.values { t.timer?.invalidate() }
            aiProgressTrackers.removeAll()
            state.aiProgress = []
            state.showAIProgressDialog = false
            modalChanged()
            return
        }
        state.aiStatus = "Cancelling AI requests…"
        for task in Array(aiRequestTasks.values) { task.cancel() }
    }

    /// Called after a cancelled request has been cleaned up; refreshes the AI
    /// status once no request remains.
    private func refreshStatusAfterCancel() {
        if state.aiActiveRequests == 0 {
            state.aiStatus = state.aiProvider.isOn ? "Cancelled · ready" : "Off"
        }
    }

    func closeModal() {
        state.showAIProgressDialog = false
        state.draftNationID = nil
        state.nationDraft = nil
        state.researchNationID = nil
        state.detailsNationID = nil
        state.cityDetailsID = nil
        state.selectedCityID = nil
        state.researchNotice = nil
        state.warDetailsID = nil
        state.resourceDetailsID = nil
        state.manufacturingNationID = nil
        state.showNationComparison = false
        state.showRegionYearSummary = false
        state.regionYearSummary = nil
        state.dialogDetailID = nil
        state.decisionDetailID = nil
        state.warRecordDetail = nil
        state.nearWarDetailID = nil
        state.grantNationID = nil
        state.grantNotice = nil
        renderer?.selectedCityID = nil
        modalChanged()
    }

    func modalChanged() {
        let show = state.hasModal
        modalContainer?.isHidden = !show
        if show {
            rootView?.needsLayout = true
            layoutPanels()
        } else {
            focusGlobe()
        }
    }

    func selectResearch(techIndex: Int) {
        guard let civ = civilization, let nationID = state.researchNationID else { return }
        switch civ.selectResearch(nationID: nationID, techIndex: techIndex) {
        case .started(let msg):
            state.researchNotice = msg
        case .message(let msg):
            state.researchNotice = msg
        }
        syncCivilizationUI(force: true)
        saveSession()
    }

    private func syncCivilizationUI(force: Bool = false) {
        guard let civ = civilization, let renderer = renderer, renderer.hasWorld else { return }
        if force || !civ.nations.isEmpty || !civ.cities.isEmpty || state.hasModal {
            state.nations = civ.nations
            state.cities = civ.cities
            if state.faiths != civ.faiths { state.faiths = civ.faiths }
            state.civWars = civ.wars
            state.civTradeLinks = civ.tradeLinks
            state.civWarHistory = civ.warHistory
        }
        state.civilDays = civ.elapsedDayCount
        if let id = state.leaderNationID, civ.nations.first(where: { $0.id == id })?.leader == nil { state.leaderNationID = nil }
        if let id = state.warDetailsID, !civ.wars.contains(where: { $0.id == id }) {
            state.warDetailsID = nil
            modalContainer?.isHidden = !state.hasModal
        }
        if let id = state.grantNationID, civ.nationIndex(id: id) == nil {
            state.grantNationID = nil
            modalContainer?.isHidden = !state.hasModal
        }
        renderer.selectedCityID = state.selectedCityID
        if let id = state.resourceDetailsID, !civ.resourceDeposits.contains(where: { $0.id == id }) {
            state.resourceDetailsID = nil
            modalContainer?.isHidden = !state.hasModal
        }
        if let id = state.manufacturingNationID, civ.nationIndex(id: id) == nil {
            state.manufacturingNationID = nil
            modalContainer?.isHidden = !state.hasModal
        }
        if let id = state.dialogDetailID, !state.aiDialogs.contains(where: { $0.id == id }) {
            state.dialogDetailID = nil
            modalContainer?.isHidden = !state.hasModal
        }
        if let id = state.decisionDetailID, !state.aiLog.contains(where: { $0.id == id }) {
            state.decisionDetailID = nil
            modalContainer?.isHidden = !state.hasModal
        }
        if let id = state.nearWarDetailID, !state.nearWarRecords.contains(where: { $0.id == id }) {
            state.nearWarDetailID = nil
            modalContainer?.isHidden = !state.hasModal
        }
        if let id = state.detailsNationID, civ.nationIndex(id: id) == nil {
            state.detailsNationID = nil
            modalContainer?.isHidden = !state.hasModal
        }
        if let id = state.researchNationID, civ.nationIndex(id: id) == nil {
            state.researchNationID = nil
            modalContainer?.isHidden = !state.hasModal
        }
        if let id = state.cityDetailsID, civ.cityIndex(id: id) == nil {
            state.cityDetailsID = nil
            state.selectedCityID = nil
            renderer.selectedCityID = nil
            modalContainer?.isHidden = !state.hasModal
        }
        if let id = state.cityMapCityID, civ.cityIndex(id: id) == nil {
            closeCityMapWindow()
        } else if let id = state.cityMapCityID, let ci = civ.cityIndex(id: id) {
            let c = civ.cities[ci]
            state.cityMapRegion = renderer.sim.regionInfo(latDeg: c.lat, lonDeg: c.lon)
            // The number of houses follows the city's current population:
            // regenerate the house parcels only when the requested count
            // changes; the seeded street network and shape stay the same.
            if let info = civ.ensureCityMap(id: id) {
                let nominal = CityMapLayout.nominalRadius(forSizeClass: info.size)
                let desired = CityMapLayout.dwellingTarget(forPopulation: c.population, radius: nominal)
                let desiredFarms = CityMapLayout.farmTarget(forPopulation: c.population, radius: nominal)
                let desiredClass = SettlementClass.classify(c.population), modern = c.ownerIndex >= 0 && c.ownerIndex < civ.nations.count && civ.nations[c.ownerIndex].era >= 10, reach = CityMapLayout.homeReach(forPopulation: c.population, modern: modern)
                let layout = state.cityMapLayout, fields = civ.cityFarming(id: id)
                if layout == nil || layout?.farming != fields.known || layout?.cropMix != fields.crops || layout?.markets != civ.cityHasMarket(id: id) || layout?.dwellingTarget != desired || layout?.farmTarget != desiredFarms || layout?.settlementClass != desiredClass || layout?.homeReach != reach {
                    let mountains = renderer.sim.nearbyMountains(forCellIndex: c.cellIndex)
                    let tprof = renderer.sim.cityTerrainProfile(forCellIndex: c.cellIndex)
                    state.cityMapLayout = CityMapLayout.make(seed: info.seed, sizeClass: info.size, foundingEra: info.foundingEra,
                                                             waterKind: info.waterKind, waterSide: info.waterSide, biome: info.biome,
                                                             population: c.population, mountains: mountains,
                                                             terrainElevation: tprof.elevation, terrainRuggedness: tprof.ruggedness, farming: fields.known, crops: fields.crops, markets: civ.cityHasMarket(id: id),
                                                     course: renderer.sim.shoreCourse(forCellIndex: c.cellIndex, kind: info.waterKind, side: info.waterSide), modern: modern)
                }
                let faiths = civ.cityWorship(id: id); if state.cityMapLayout?.worship != faiths { state.cityMapLayout?.worship = faiths }; let venues = civ.cityVenues(id: id); if state.cityMapLayout?.venues != venues { state.cityMapLayout?.venues = venues }; let saint = civ.preacher(cityID: id); if state.cityMapLayout?.preacher != saint { state.cityMapLayout?.preacher = saint }; soulsToCity(civ, id)
            }
        }
        refreshBattle()
        updateAIControlState()
        if state.aiProvider.isOn { aiTick() }
        syncResourceDepositsFromCiv()
    }

    /// Pushes deposit depletion from the simulation to the renderer (every cycle,
    /// so exhausted markers disappear promptly), the saved world map (every cycle,
    /// so autosave is exact) and the SwiftUI state (throttled to keep the UI smooth).
    private func syncResourceDepositsFromCiv() {
        guard let civ = civilization else { return }
        let current = civ.resourceDeposits
        if renderer?.resourceDeposits != current {
            renderer?.resourceDeposits = current
        }
        guard state.resources != current else { return }
        resourcesByWorld[worldKey(state.worldSeed)] = current
        let now = CACurrentMediaTime()
        if now - lastDepositPublish >= 1.0 || current.count != state.resources.count {
            lastDepositPublish = now
            state.resources = current
        }
    }

    // MARK: AI (Ollama) nation decisions

    func resetAITracking(clearLog: Bool = false) {
        aiInFlight.removeAll()
        aiLastRequestDay.removeAll()
        aiLastTechCount.removeAll()
        aiLastScheduledYear = Int.min
        aiCrisisInFlight.removeAll()
        aiCrisisLastPairDay.removeAll()
        aiCrisisLastAggressorDay.removeAll()
        aiNextCrisisCheckDay = -Double.greatestFiniteMagnitude
        for task in aiRequestTasks.values { task.cancel() }
        aiRequestTasks.removeAll()
        aiLocalQueue.removeAll()
        aiInFlight.remove(aiLocalQueueKey)
        for t in aiProgressTrackers.values { t.timer?.invalidate() }
        aiProgressTrackers.removeAll()
        state.aiProgress = []
        state.showAIProgressDialog = false
        state.aiInFlight = 0
        if clearLog {
            state.aiLog = []
            state.aiDialogs = []
            state.nearWarRecords = []
            state.nearWarDetailID = nil
            state.warRecordDetail = nil
            state.aiRequestCount = 0
        }
    }

    /// Keeps the simulation's AI-controlled set in step with the provider choice:
    /// while AI is on, every living nation is AI-controlled (its wars come from AI
    /// decisions rather than automatic border rolls).
    private func updateAIControlState() {
        guard let civ = civilization else { return }
        if state.aiProvider.isOn {
            let ids = Set(civ.nations.filter { $0.isFounded && $0.isAlive }.map { $0.id })
            if civ.aiControlled != ids { civ.aiControlled = ids }
            let alive = Set(civ.nations.map { $0.id })
            civ.aiPausedCityFounding = civ.aiPausedCityFounding.intersection(alive)
        } else {
            if !civ.aiControlled.isEmpty { civ.aiControlled = [] }
            if !civ.aiPausedCityFounding.isEmpty { civ.aiPausedCityFounding = [] }
        }
    }

    /// Called when the engine, model or server changes in the AI panel.
    func aiSettingsChanged() {
        aiLastRequestDay.removeAll()
        aiLastTechCount.removeAll()
        updateAIControlState()
        if state.aiProvider.isOn {
            state.aiStatus = "Ready · \(state.aiModel)"
            refreshAIModels()
        } else {
            state.aiStatus = "Off"
        }
    }

    /// Fetches the model lists from all three engines at once so the AI tab's
    /// dropdown lists every model grouped as Ollama Cloud, Ollama Local and
    /// oMLX. Each engine has its own URL and (separate Keychain) key.
    func refreshAIModels() {
        guard !aiModelsLoadInFlight else { return }
        aiModelsLoadInFlight = true
        state.aiModelsBusy = true
        state.aiStatus = "Fetching models…"

        func settingsFor(_ p: AIProvider) -> AISettings {
            var s = state.aiSettings
            s.provider = p
            switch p {
            case .ollama:
                let activeURL = state.aiProvider == .ollama ? state.aiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines) : ""
                s.baseURL = activeURL.isEmpty ? AISettings.defaultCloudURL : activeURL
                s.apiKey = state.aiProvider == .ollama ? state.aiAPIKey : AISettingsStore.loadKey(for: .ollama)
            case .ollamaLocal:
                let activeURL = state.aiProvider == .ollamaLocal ? state.aiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines) : ""
                s.baseURL = activeURL.isEmpty ? AISettings.defaultOllamaLocalURL : activeURL
                s.apiKey = ""
            case .mlx:
                let activeURL = state.aiProvider == .mlx ? state.aiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines) : ""
                s.baseURL = activeURL.isEmpty ? AISettings.defaultMLXURL : activeURL
                s.apiKey = state.aiProvider == .mlx ? state.aiAPIKey : AISettingsStore.loadKey(for: .mlx)
            case .off:
                s.baseURL = AISettings.defaultCloudURL
                s.apiKey = ""
            }
            return s
        }

        let providers: [AIProvider] = [.ollama, .ollamaLocal, .mlx]
        let group = DispatchGroup()
        let lock = NSLock()
        var collected: [AIModelOption] = []
        var errors: [String] = []
        for p in providers {
            group.enter()
            OllamaClient.fetchModels(settings: settingsFor(p)) { result in
                lock.lock()
                switch result {
                case .success(let names):
                    collected.append(contentsOf: names.map { AIModelOption(provider: p, model: $0) })
                case .failure(let err):
                    errors.append("\(p.groupTitle): \(err.localizedDescription)")
                }
                lock.unlock()
                group.leave()
            }
        }
        group.notify(queue: .main) { [weak self] in
            guard let self = self else { return }
            self.aiModelsLoadInFlight = false
            self.state.aiModelsBusy = false
            let order: [AIProvider: Int] = [.ollama: 0, .ollamaLocal: 1, .mlx: 2]
            var seen = Set<String>()
            let options = collected.filter { seen.insert($0.id).inserted }.sorted { a, b in
                let oa = order[a.provider] ?? 9, ob = order[b.provider] ?? 9
                if oa != ob { return oa < ob }
                return a.model.localizedCaseInsensitiveCompare(b.model) == .orderedAscending
            }
            self.state.aiModelOptions = options
            self.state.aiModels = Array(Set(options.map { $0.model })).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }

            // Validate/complete per-nation assigned models against the combined list.
            if let civ = self.civilization {
                for nation in civ.nations where nation.isFounded {
                    guard let m = nation.aiModel, !m.isEmpty else { continue }
                    let currentProvider = nation.aiModelProvider.flatMap { AIProvider(rawValue: $0) }
                    if let exact = options.first(where: { $0.model == m && (currentProvider == nil || $0.provider == currentProvider) }) {
                        if nation.aiModelProvider == nil {
                            civ.setAIModel(forNationID: nation.id, model: m, provider: exact.provider)
                        }
                    } else if options.contains(where: { $0.model == m }) {
                        if let alt = options.first(where: { $0.model == m && ($0.provider == self.state.aiProvider || currentProvider == nil) })
                            ?? options.first(where: { $0.model == m }) {
                            civ.setAIModel(forNationID: nation.id, model: m, provider: alt.provider)
                        }
                    } else if !options.isEmpty {
                        civ.setAIModel(forNationID: nation.id, model: "")
                    }
                }
            }

            // If the default model is empty (e.g. just switched engine), choose
            // a model belonging to the active engine.
            if self.state.aiModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let first = options.first(where: { $0.provider == self.state.aiProvider }) {
                self.state.aiModel = first.model
                self.state.saveAISettings()
            }

            if options.isEmpty {
                let detail = errors.first ?? "no models returned"
                self.state.aiStatus = "No models found — \(detail)"
            } else if self.state.aiProvider.isOn {
                self.state.aiStatus = "Ready · \(self.state.aiModel)"
            } else {
                self.state.aiStatus = "Off · \(options.count) models across 3 engines"
            }
        }
    }

    /// Called when the user picks a model from the combined dropdown (or types
    /// a model) without needing to re-fetch all model lists.
    func aiSelectionChanged() {
        aiLastRequestDay.removeAll()
        aiLastTechCount.removeAll()
        updateAIControlState()
        state.aiStatus = state.aiProvider.isOn ? "Ready · \(state.aiModel)" : "Off"
    }

    /// Asks the AI for a fresh decision for every living nation as soon as possible.
    func askAINow() {
        guard state.aiProvider.isOn else {
            state.aiStatus = "Select AI first"
            return
        }
        aiLastRequestDay.removeAll()
        aiLastTechCount.removeAll()
        aiTick(force: true)
    }

    /// The model name that decides for a nation: its own assigned model if it
    /// has one, otherwise the default model chosen in the AI tab.
    private func aiModel(for n: Nation) -> String {
        if let m = n.aiModel, !m.isEmpty { return m }
        return state.aiModel
    }

    /// Full settings (engine, base URL, separate API key and model) for a nation.
    /// A nation's own model can belong to any engine from the combined dropdown;
    /// if no nation model is set it uses the AI tab's active engine + default model.
    private func aiSettings(for n: Nation) -> AISettings {
        var s = state.aiSettings
        if let m = n.aiModel?.trimmingCharacters(in: .whitespacesAndNewlines), !m.isEmpty {
            s.model = m
            if let raw = n.aiModelProvider, let p = AIProvider(rawValue: raw), p.isOn, p != state.aiProvider {
                s.provider = p
                s.baseURL = p.defaultBaseURL
                s.apiKey = AISettingsStore.loadKey(for: p)
            }
        }
        return s
    }

    /// Assigns (or clears, with "") the model (and optional engine) that decides
    /// for one nation. The change joins the next synchronized AI cycle.
    func setNationModel(nationID: UUID, model: String, provider: AIProvider? = nil) {
        guard let civ = civilization else { return }
        civ.setAIModel(forNationID: nationID, model: model, provider: provider)
        aiLastRequestDay.removeValue(forKey: nationID)
        aiLastTechCount.removeValue(forKey: nationID)
        syncCivilizationUI(force: true)
        saveSession()
        if state.aiProvider.isOn { aiTick() }
    }

    /// Gives every living nation a different model from the combined list
    /// (across Ollama Cloud, Ollama Local and oMLX); they still all decide
    /// together on the next synchronized cycle.
    func spreadModelsAcrossNations() {
        guard let civ = civilization else { return }
        let options = state.availableModelOptions
        guard !options.isEmpty else {
            state.aiStatus = "Refresh the model list first"
            return
        }
        let living = civ.nations.indices.filter { civ.nations[$0].isFounded && civ.nations[$0].isAlive }
        for (k, i) in living.enumerated() {
            let id = civ.nations[i].id
            let opt = options[k % options.count]
            civ.setAIModel(forNationID: id, model: opt.model, provider: opt.provider)
            aiLastRequestDay.removeValue(forKey: id)
            aiLastTechCount.removeValue(forKey: id)
        }
        syncCivilizationUI(force: true)
        saveSession()
        if state.aiProvider.isOn { aiTick() }
    }

    /// Schedules AI decisions on ONE synchronized global cycle. Every
    /// `intervalYears` (the AI setting: 2, 4, 8 or 15) when the elapsed sim year
    /// is divisible by the interval (year % interval == 0), all living nations
    /// are packaged together by model and one batched request is sent per
    /// model. Individual nations never get their own staggered schedule:
    /// research changes, founding dates and tech progress do not trigger
    /// extra calls. `force` is only used by the manual "Ask AI now" button.
    private func aiTick(force: Bool = false) {
        guard state.aiProvider.isOn, let civ = civilization, let renderer = renderer, renderer.hasWorld else { return }
        let day = civ.elapsedDayCount
        let intervalYears = max(1, Int(state.aiDecisionIntervalYears.rounded()))
        let yearIndex = Int(floor(max(0.0, day) / 365.2425))
        if !force {
            let onCycle = yearIndex % intervalYears == 0
            guard onCycle, aiLastScheduledYear != yearIndex else {
                aiCrisisTick(civ: civ, day: day)
                return
            }
        }
        // Every living nation is included in this cycle, regardless of when
        // it was founded or when it last researched something.
        // - Outside source (AI Ollama / cloud): all nations sharing the same
        //   engine + server + model are packaged into ONE batched request.
        // - Locally installed models (Ollama Local / oMLX): one separate
        //   single-nation request per nation, processed one at a time in a
        //   queue so each prompt is small and local RAM use stays low.
        var groups: [String: [Int]] = [:]
        var groupSettings: [String: AISettings] = [:]
        var localJobs: [AILocalJob] = []
        for (idx, n) in civ.nations.enumerated() where n.isFounded && n.isAlive {
            let settings = aiSettings(for: n)
            let model = settings.model.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !model.isEmpty else { continue }
            if settings.provider.isLocal {
                localJobs.append(AILocalJob(settings: settings, nationIndex: idx))
            } else {
                let key = "\(settings.provider.rawValue)|\(settings.baseURL)|\(model)"
                if groupSettings[key] == nil { groupSettings[key] = settings }
                groups[key, default: []].append(idx)
            }
        }
        guard !groups.isEmpty || !localJobs.isEmpty else {
            aiCrisisTick(civ: civ, day: day)
            return
        }
        aiLastScheduledYear = yearIndex

        // Outside source: single batched request per model.
        for (key, indices) in groups where !indices.isEmpty {
            guard let settings = groupSettings[key] else { continue }
            let model = settings.model
            // Do not send a second batch to a model whose previous request is
            // still in flight; its nations simply wait for the next cycle.
            if aiInFlight.contains(key) { continue }
            let req = buildAIBatchRequest(civ: civ, indices: indices)
            aiInFlight.insert(key)
            for idx in indices {
                let n = civ.nations[idx]
                aiLastRequestDay[n.id] = day
                aiLastTechCount[n.id] = n.researchedCount
            }
            state.aiInFlight = aiInFlight.count
            if indices.count == 1 {
                state.aiStatus = "Thinking · \(civ.nations[indices[0]].name) · \(model)…"
            } else {
                state.aiStatus = "Thinking · \(indices.count) nations · \(model)…"
            }
            let ids = indices.map { civ.nations[$0].id }
            let requestTitle = indices.count == 1 ? civ.nations[indices[0]].name : "\(indices.count) nations"
            let requestID = aiRequestStarted(settings: settings, title: requestTitle,
                                             promptChars: req.system.count + req.user.count)
            aiRequestTasks[requestID] = OllamaClient.chat(settings: settings, system: req.system, user: req.user) { [weak self] result in
                guard let self = self else { return }
                self.aiRequestFinished(requestID: requestID)
                self.aiInFlight.remove(key)
                self.state.aiInFlight = self.aiInFlight.count
                if OllamaClient.isCancelled(result) {
                    self.refreshStatusAfterCancel()
                    return
                }
                self.finishAIBatchRequest(nationIDs: ids, model: model, request: req.user, result: result)
            }
        }

        // Local models: separate single-nation calls, one after another.
        if !localJobs.isEmpty, !aiInFlight.contains(aiLocalQueueKey) {
            aiLocalQueue = localJobs
            aiInFlight.insert(aiLocalQueueKey)
            state.aiInFlight = aiInFlight.count
            startNextLocalJob()
        }
        aiCrisisTick(civ: civ, day: day)
    }

    /// Starts the next single-nation request for a locally installed model from
    /// the pending queue. Only one local request runs at a time; when the queue
    /// is empty the queue key is removed and the AI status returns to Ready.
    private func startNextLocalJob() {
        guard let civ = civilization else {
            finishLocalQueue()
            return
        }
        while !aiLocalQueue.isEmpty {
            let job = aiLocalQueue.removeFirst()
            let idx = job.nationIndex
            guard idx >= 0, idx < civ.nations.count else { continue }
            let nation = civ.nations[idx]
            guard nation.isFounded, nation.isAlive else { continue }
            // One complete single-nation prompt (rules + that nation's brief +
            // field definitions), not the multi-nation batch format.
            let req = buildAIRequest(civ: civ, index: idx, includeNationList: true)
            aiLastRequestDay[nation.id] = civ.elapsedDayCount
            aiLastTechCount[nation.id] = nation.researchedCount
            state.aiStatus = "Thinking · \(nation.name) · \(job.settings.model)…"
            let requestID = aiRequestStarted(settings: job.settings, title: nation.name,
                                             promptChars: req.system.count + req.user.count)
            let nationID = nation.id
            aiRequestTasks[requestID] = OllamaClient.chat(settings: job.settings, system: req.system, user: req.user) { [weak self] result in
                guard let self = self else { return }
                self.aiRequestFinished(requestID: requestID)
                if OllamaClient.isCancelled(result) {
                    self.finishLocalQueue()
                    self.refreshStatusAfterCancel()
                    return
                }
                self.finishAIBatchRequest(nationIDs: [nationID], model: job.settings.model, request: req.user, result: result)
                self.startNextLocalJob()
            }
            return
        }
        finishLocalQueue()
    }

    /// Clears the local queue (if any) and its in-flight marker once all local
    /// single-nation calls have finished or been cancelled.
    private func finishLocalQueue() {
        aiLocalQueue.removeAll()
        aiInFlight.remove(aiLocalQueueKey)
        state.aiInFlight = aiInFlight.count
        if state.aiActiveRequests == 0 && aiInFlight.isEmpty && aiCrisisInFlight.isEmpty {
            state.aiStatus = state.aiProvider.isOn ? "Ready · \(state.aiModel)" : "Off"
        }
    }

    /// Called just before sending any model chat request. The first in-flight
    /// request auto-pauses the simulation; further concurrent requests keep it
    /// paused. Also increments the visible request counter and shows the live
    /// waiting dialog with tokens sent, output tokens and TPS counters.
    @discardableResult
    private func aiRequestStarted(settings: AISettings, title: String, promptChars: Int) -> UUID {
        if aiActiveRequests == 0 {
            aiWasPausedBeforeRequest = state.paused
            if !state.paused {
                state.paused = true
                pauseChanged()
                aiAutoPausedSimulation = true
            } else {
                aiAutoPausedSimulation = false
            }
        }
        aiActiveRequests += 1
        state.aiActiveRequests = aiActiveRequests
        state.aiRequestCount += 1

        let id = UUID()
        let tracker = AIProgressTracker(id: id, settings: settings, title: title, promptChars: promptChars)
        aiProgressTrackers[id] = tracker
        let estimate = promptChars > 0 ? max(1, promptChars / 3) : nil
        let isMLX = settings.provider == .mlx
        var entry = AIRequestProgress(
            id: id,
            title: title,
            model: settings.model,
            provider: settings.provider,
            tokensSent: estimate,
            tokensSentIsEstimate: true,
            phase: isMLX ? "Waiting for oMLX…" : "Waiting for reply…"
        )
        if !isMLX {
            entry.note = "Live counters are oMLX-only"
        }
        state.aiProgress.append(entry)
        state.showAIProgressDialog = true
        modalChanged()

        let timer = Timer(timeInterval: 0.8, repeats: true) { [weak self] _ in
            self?.pollAIProgress(id)
        }
        RunLoop.main.add(timer, forMode: .common)
        tracker.timer = timer
        pollAIProgress(id)
        return id
    }

    /// Polls live counters for one in-flight request. For oMLX this asks the
    /// server for the active request's prompt tokens, generated tokens, token
    /// rate and phase; other engines keep the elapsed timer and token estimate.
    private func pollAIProgress(_ id: UUID) {
        guard let tracker = aiProgressTrackers[id] else { return }
        let elapsed = Date().timeIntervalSince(tracker.startedAt)
        guard let i = state.aiProgress.firstIndex(where: { $0.id == id }) else { return }
        state.aiProgress[i].elapsedSeconds = elapsed
        guard tracker.settings.provider == .mlx, !tracker.pollInFlight else { return }
        tracker.pollInFlight = true
        OllamaClient.fetchMLXActivity(settings: tracker.settings) { [weak self] result in
            guard let self = self, let tracker = self.aiProgressTrackers[id] else { return }
            tracker.pollInFlight = false
            guard let i = self.state.aiProgress.firstIndex(where: { $0.id == id }) else { return }
            switch result {
            case .success(let activity):
                guard let a = activity else {
                    self.state.aiProgress[i].phase = "Waiting for oMLX reply…"
                    return
                }
                if let p = a.promptTokens, p > 0 {
                    self.state.aiProgress[i].tokensSent = p
                    self.state.aiProgress[i].tokensSentIsEstimate = false
                }
                if let o = a.outputTokens { self.state.aiProgress[i].outputTokens = o }
                // Replace (not keep) the rates on every poll: when the model
                // moves from prefill to generation the prefill rate is no longer
                // reported and must clear instead of showing a stale value.
                self.state.aiProgress[i].prefillTPS = a.prefillTPS
                self.state.aiProgress[i].generationTPS = a.generationTPS
                if let m = a.maxTokens { self.state.aiProgress[i].maxTokens = m }
                self.state.aiProgress[i].phase = a.phase
                self.state.aiProgress[i].liveStats = true
                self.state.aiProgress[i].note = nil
            case .failure:
                self.state.aiProgress[i].phase = "Waiting for reply…"
                self.state.aiProgress[i].liveStats = false
                self.state.aiProgress[i].note = "Live counters unavailable"
            }
        }
    }

    /// Removes one finished request's progress entry and its polling timer.
    private func removeAIProgress(_ id: UUID?) {
        guard let id else { return }
        aiProgressTrackers[id]?.timer?.invalidate()
        aiProgressTrackers.removeValue(forKey: id)
        aiRequestTasks.removeValue(forKey: id)
        state.aiProgress.removeAll { $0.id == id }
        if state.aiProgress.isEmpty {
            state.showAIProgressDialog = false
        }
        modalChanged()
    }

    /// Called when a model reply arrives (success or failure). The simulation
    /// resumes only when the last in-flight AI request finishes, and only if it
    /// was paused automatically for the request.
    private func aiRequestFinished(requestID: UUID? = nil) {
        aiActiveRequests = max(0, aiActiveRequests - 1)
        state.aiActiveRequests = aiActiveRequests
        removeAIProgress(requestID)
        if aiActiveRequests == 0 {
            if aiAutoPausedSimulation && !aiWasPausedBeforeRequest {
                if state.talkingToLeader || state.speakingToNation { leaderPausedClock = true } else {      // time goes on when the conversation is over
                    state.paused = false
                    pauseChanged()
                }
            }
            aiAutoPausedSimulation = false
        }
    }

    /// Builds one packaged prompt for all nations in `indices` sharing a model.
    /// The rules are included once and each nation's brief follows in a clearly
    /// delimited block; the model returns one JSON object with a decision per
    /// nation, so request count drops from one-per-nation to one-per-model.
    private func buildAIBatchRequest(civ: CivilizationSimulation, indices: [Int]) -> (system: String, user: String) {
        guard let firstIdx = indices.first else { return ("", "") }
        let base = buildAIRequest(civ: civ, index: firstIdx, includeNationList: false)
        let oldIntro = "You are the ruler of one nation in WorldSim, a historical world simulation. Each nation is led independently by its own ruler (other nations may be led by other models), and you pursue the interests of the nation described. You make one decision at a time and reply with a single JSON object and nothing else."
        let newIntro = "You are role-playing the separate AI rulers of multiple nations in WorldSim, a historical world simulation. The nations listed in this request share the same AI model, so their briefs are packaged together to save requests. Decide for each nation independently according to that nation's own circumstances, ruler attributes, laws of the world and interests. Reply with a single JSON object and nothing else containing one decision for every nation listed."
        var system = base.system
        if system.contains(oldIntro) {
            system = system.replacingOccurrences(of: oldIntro, with: newIntro)
        } else {
            system = newIntro + "\n\n" + system
        }
        system += """


        MULTI-NATION BATCH OUTPUT
        Return ONE JSON object of this exact shape:
        {"decisions":[{"nation":"<exact nation name>", "...decision fields..."}, ...]}
        - Every decision object MUST include "nation": the exact nation name from its block header.
        - Include exactly one decision object for every nation listed, in the same order; never skip a nation and never invent an extra one.
        - Each decision object uses the fields described in the rules above: research, attack, peace, found_city, build_farm, tax_rate, city_taxes, spending, trade, reason.
        - Each nation decides for itself: its research, wars, taxes, city taxes, spending and trade must serve that nation's own interests.
        """
        var blocks: [String] = []
        blocks.reserveCapacity(indices.count)
        for (k, idx) in indices.enumerated() {
            let req = buildAIRequest(civ: civ, index: idx, includeNationList: false)
            let marker = "\nDECISION: you are the ruler"
            var context = req.user
            if let r = context.range(of: marker) { context = String(context[..<r.lowerBound]) }
            blocks.append("=== NATION \(k + 1) OF \(indices.count): \(civ.nations[idx].name) ===\n" + context)
        }
        // The list of living nations is identical for every nation in the batch;
        // include it once instead of repeating it in all 35 blocks.
        let livingNames = civ.nations.filter { $0.isFounded && $0.isAlive }.map { $0.name }
            .sorted().joined(separator: ", ")
        let user = "Living nations (possible \"trade\" partners — choose any other one, never yourself): \(livingNames)\n\n"
            + blocks.joined(separator: "\n\n")
            + "\n\nDECIDE FOR ALL \(indices.count) NATION\(indices.count == 1 ? "" : "S") listed above. Reply with the single {\"decisions\":[...]} JSON object containing exactly \(indices.count) decision\(indices.count == 1 ? "" : "s"), each tagged with its exact nation name."
        return (system, user)
    }

    // MARK: Aggression-driven near-war crises

    private func pairKey(_ a: Int, _ b: Int) -> String {
        a < b ? "\(a)-\(b)" : "\(b)-\(a)"
    }

    /// A deterministic 0..<1 roll derived from the simulation day and a salt.
    private func crisisRoll(day: Double, salt: Int) -> Double {
        let x = sin(day * 0.731 + Double(salt) * 12.9898) * 43758.5453
        return x - floor(x)
    }

    /// Every so often an aggressive ruler threatens a land neighbour with war.
    /// The target nation's own AI ruler is asked for an argument, a deal or a
    /// defiant answer; the outcome is recorded in the War Like tab.
    private func aiCrisisTick(civ: CivilizationSimulation, day: Double) {
        if aiNextCrisisCheckDay < -1.0 { aiNextCrisisCheckDay = day + 20.0 }
        guard day >= aiNextCrisisCheckDay else { return }
        guard aiCrisisInFlight.isEmpty, aiInFlight.isEmpty else {
            aiNextCrisisCheckDay = day + 10.0
            return
        }
        aiNextCrisisCheckDay = day + 60.0
        let count = civ.nations.count
        guard count >= 2 else { return }
        struct CrisisCandidate {
            let aggressor: Int
            let target: Int
            let weight: Double
            let cause: String
            let demand: String
        }
        let templates: [(cause: String, demand: String)] = [
            ("A border dispute along their shared frontier", "Pull your settlers back from the disputed borderland"),
            ("Competition for a resource deposit on the frontier", "Hand over the contested resource deposit"),
            ("Failed trade talks and old rivalries", "Open your markets and pay us tribute"),
            ("Pressure to expand into a neighbour's land", "Cede the frontier valley to us")
        ]
        var candidates: [CrisisCandidate] = []
        for a in 0..<count {
            let na = civ.nations[a]
            guard na.isFounded, na.isAlive else { continue }
            let aggrA = na.attributes.aggression
            guard aggrA >= 0.34 else { continue }
            if let last = aiCrisisLastAggressorDay[na.id], day - last < 365.0 { continue }
            guard civ.activeWars(forNationIndex: a).isEmpty else { continue }
            if let lw = na.lastWarDay, day - lw < 730.5 { continue }
            let powerA = civ.militaryPower(forNationIndex: a)
            for b in civ.landNeighbours(ofNationIndex: a) {
                let nb = civ.nations[b]
                guard nb.isFounded, nb.isAlive, !civ.atWar(a, b), !civ.forbidden(attacker: a, defender: b) else { continue }
                guard civ.activeWars(forNationIndex: b).isEmpty else { continue }
                if let lw = nb.lastWarDay, day - lw < 730.5 { continue }
                let key = pairKey(a, b)
                if let last = aiCrisisLastPairDay[key], day - last < 1460.0 { continue }
                let modelB = aiModel(for: nb)
                guard !modelB.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                let powerB = civ.militaryPower(forNationIndex: b)
                let linkStrength = civ.tradePartners(ofNationIndex: a).first { $0.nationIndex == b }?.strength ?? 0
                let confidence = abs(powerA - powerB) / (powerA + powerB + 1.0)
                let aggrF = max(0.0, min(1.0, (aggrA - 0.30) / 0.70))
                let weight = (0.15 + aggrF * 1.85) * (0.45 + 1.1 * confidence) * (1.0 - 0.45 * linkStrength)
                let pick = Int(abs(day.rounded())) + a * 7 + b * 13
                let tpl = templates[abs(pick) % templates.count]
                candidates.append(CrisisCandidate(aggressor: a, target: b, weight: max(0.05, weight), cause: tpl.cause, demand: tpl.demand))
            }
        }
        guard !candidates.isEmpty else { return }
        // Not every check produces a crisis; aggressive rulers make them likelier.
        let chance = 0.65
        guard crisisRoll(day: day, salt: 101) < chance else { return }
        let total = candidates.reduce(0.0) { $0 + $1.weight }
        var roll = crisisRoll(day: day, salt: 211) * total
        var chosen = candidates[0]
        for c in candidates {
            roll -= c.weight
            if roll <= 0 { chosen = c; break }
        }
        startNearWarCrisis(civ: civ, aggressor: chosen.aggressor, target: chosen.target, cause: chosen.cause, demand: chosen.demand, day: day)
    }

    /// Resolves a near-war crisis with deterministic local rules instead of a
    /// second AI request. Extra AI calls between the scheduled decision cycles
    /// are avoided so the dialog/pause happens only on the global AI cycle (and
    /// the cloud call stays a single request per cycle).
    private func startNearWarCrisis(civ: CivilizationSimulation, aggressor ai: Int, target bi: Int, cause: String, demand: String, day: Double) {
        guard ai != bi, ai >= 0, ai < civ.nations.count, bi >= 0, bi < civ.nations.count else { return }
        let A = civ.nations[ai], B = civ.nations[bi]
        guard A.isFounded, A.isAlive, B.isFounded, B.isAlive, !civ.atWar(ai, bi) else { return }
        let key = pairKey(ai, bi)
        guard !aiCrisisInFlight.contains(key) else { return }
        guard !aiModel(for: B).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let year = civilYearLabel(elapsedDays: civ.elapsedDayCount)
        let aggressorLine = "\(A.name) to \(B.name): \(demand), or we will settle this by force."
        aiCrisisLastPairDay[key] = day
        aiCrisisLastAggressorDay[A.id] = day
        let linkStrength = civ.tradePartners(ofNationIndex: ai).first { $0.nationIndex == bi }?.strength ?? 0
        let pA = civ.militaryPower(forNationIndex: ai)
        let pB = civ.militaryPower(forNationIndex: bi)
        let roll = crisisRoll(day: day, salt: ai * 19 + bi * 41 + 3)
        let reply: String
        if B.attributes.aggression >= 0.55 || pB >= pA * 1.05 {
            reply = "DEFY — we will not surrender to threats; we are ready to defend ourselves."
        } else if B.attributes.cooperation >= 0.60 || linkStrength > 0.01 {
            if A.attributes.aggression >= 0.60 && roll < 0.55 {
                reply = "DEAL — we offer a trade agreement to settle this dispute peacefully."
            } else {
                reply = "ARGUE — war would cost you more than it gains; let us keep peace and trade."
            }
        } else if roll < 0.5 {
            reply = "ARGUE — our people have done you no wrong; war serves neither of us."
        } else {
            reply = "DEAL — we offer a trade agreement to buy peace between our peoples."
        }
        finishNearWarCrisis(civ: civ, aggressorID: A.id, targetID: B.id,
                            aggressorName: A.name, targetName: B.name,
                            aggressorColor: A.color, targetColor: B.color,
                            year: year, cause: cause, aggressorLine: aggressorLine,
                            targetModel: "Automatic", result: .success(reply))
    }

    private func finishNearWarCrisis(civ: CivilizationSimulation, aggressorID: UUID, targetID: UUID,
                                     aggressorName: String, targetName: String,
                                     aggressorColor: NationColor, targetColor: NationColor,
                                     year: String, cause: String, aggressorLine: String,
                                     targetModel: String, result: Result<String, Error>) {
        var replyText = ""
        var outcome = "The threat passed without war"
        var defused = true
        guard let ai = civ.nationIndex(id: aggressorID), let bi = civ.nationIndex(id: targetID),
              civ.nations[ai].isAlive, civ.nations[bi].isAlive else {
            replyText = "No answer — the nation is no longer present"
            outcome = "The crisis ended as the realm changed"
            appendNearWarRecord(aggressorName: aggressorName, targetName: targetName, aggressorColor: aggressorColor, targetColor: targetColor, year: year, cause: cause, aggressorLine: aggressorLine, targetReply: replyText, targetModel: targetModel, outcome: outcome, defused: true)
            return
        }
        if civ.atWar(ai, bi) {
            replyText = "No reply — war had already broken out"
            outcome = "War broke out before the crisis was settled"
            defused = false
            appendNearWarRecord(aggressorName: aggressorName, targetName: targetName, aggressorColor: aggressorColor, targetColor: targetColor, year: year, cause: cause, aggressorLine: aggressorLine, targetReply: replyText, targetModel: targetModel, outcome: outcome, defused: false)
            return
        }
        switch result {
        case .failure(let err):
            replyText = "No answer from \(targetName)'s ruler — \(err.localizedDescription)"
            outcome = "The threat passed without war after tense talks"
            defused = true
        case .success(let raw):
            replyText = dialogLine(raw, maxLength: 260)
            let lower = raw.lowercased()
            let trimmed = lower.trimmingCharacters(in: .whitespacesAndNewlines)
            let isDefy = trimmed.hasPrefix("defy") || trimmed.hasPrefix("refuse") || trimmed.hasPrefix("reject")
                || trimmed.contains("defy")
                || ((trimmed.contains("refuse") || trimmed.contains("reject")) && !trimmed.contains("deal") && !trimmed.contains("offer") && !trimmed.contains("trade"))
            let isDeal = !isDefy && (trimmed.hasPrefix("deal") || trimmed.hasPrefix("offer") || trimmed.hasPrefix("accept")
                || trimmed.contains("trade deal") || trimmed.contains("tribute") || trimmed.contains("concede") || trimmed.contains("compromise"))
            let A = civ.nations[ai], B = civ.nations[bi]
            let aggr = A.attributes.aggression
            let pA = civ.militaryPower(forNationIndex: ai), pB = civ.militaryPower(forNationIndex: bi)
            let link = civ.tradePartners(ofNationIndex: ai).first { $0.nationIndex == bi }?.strength ?? 0
            let roll = crisisRoll(day: civ.elapsedDayCount, salt: ai * 17 + bi * 31 + 7)
            let warCause = "\(aggressorName) threatened \(targetName) over \(cause.lowercased()); \(targetName) \(isDefy ? "defied the ultimatum" : "argued for peace"), and \(aggressorName) declared war."
            if isDefy {
                let attacks = aggr >= 0.42 || pA > pB * 1.15 || (aggr >= 0.34 && roll < 0.55)
                if attacks, civ.declareWar(byNationID: aggressorID, onNationID: targetID, cause: warCause) {
                    outcome = "\(targetName) defied the threat — war declared"
                    defused = false
                } else {
                    outcome = "Defused — \(aggressorName) backed down from \(targetName)'s defiance"
                    defused = true
                }
            } else if isDeal {
                let tradeResult = civ.makeTradeDeal(a: bi, b: ai)
                if tradeResult.hasPrefix("Trade deal agreed") {
                    outcome = "Defused by a deal — \(tradeResult)"
                } else {
                    let tribute = civ.nations[ai].hasTreasury ? floor(civ.nations[bi].gold * 0.15) : 0
                    if tribute >= 1 {
                        let tA = civ.nations[ai].treasury, tB = civ.nations[bi].treasury
                        civ.setTreasury(nationID: targetID, amount: max(0, tB - tribute))
                        civ.setTreasury(nationID: aggressorID, amount: tA + tribute)
                        outcome = "Defused by a deal — \(targetName) paid \(Int(tribute.rounded())) gold in tribute"
                    } else {
                        outcome = "Defused by a deal — \(targetName) offered concessions and \(aggressorName) accepted"
                    }
                }
                defused = true
            } else {
                // Argument (also the default for an unexpected reply).
                let base = 0.20 + (1.0 - aggr) * 0.85 + (pB > pA * 0.85 ? 0.22 : 0.0) + link * 0.20
                let acceptChance = min(0.94, max(0.06, base))
                if roll < acceptChance {
                    outcome = "Defused by argument — \(aggressorName) accepted \(targetName)'s case"
                    defused = true
                } else if civ.declareWar(byNationID: aggressorID, onNationID: targetID, cause: warCause) {
                    outcome = "Argument rejected — war declared"
                    defused = false
                } else {
                    outcome = "Defused by argument — no war after tense talks"
                    defused = true
                }
            }
        }
        appendNearWarRecord(aggressorName: aggressorName, targetName: targetName, aggressorColor: aggressorColor, targetColor: targetColor, year: year, cause: cause, aggressorLine: aggressorLine, targetReply: replyText, targetModel: targetModel, outcome: outcome, defused: defused)
    }

    private func appendNearWarRecord(aggressorName: String, targetName: String,
                                      aggressorColor: NationColor, targetColor: NationColor,
                                      year: String, cause: String, aggressorLine: String,
                                      targetReply: String, targetModel: String,
                                      outcome: String, defused: Bool) {
        let rec = NearWarRecord(aggressorName: aggressorName, targetName: targetName,
                                aggressorColor: aggressorColor, targetColor: targetColor,
                                year: year, cause: cause, aggressorLine: aggressorLine,
                                targetReply: targetReply, targetModel: targetModel,
                                outcome: outcome, defused: defused)
        state.nearWarRecords.insert(rec, at: 0)
        if state.nearWarRecords.count > 80 {
            state.nearWarRecords.removeLast(state.nearWarRecords.count - 80)
        }
        if aiInFlight.isEmpty && aiCrisisInFlight.isEmpty {
            state.aiStatus = state.aiProvider.isOn ? "Ready · \(state.aiModel)" : "Off"
        }
        syncCivilizationUI(force: true)
        saveSession()
    }

    /// Applies a batched reply (outside source) or a single-nation reply (local
    /// model) to the nation(s) that shared the request.
    private func finishAIBatchRequest(nationIDs: [UUID], model: String, request: String, result: Result<String, Error>) {
        guard let civ = civilization else { return }
        let year = civilYearLabel(elapsedDays: civ.elapsedDayCount)
        let names = nationIDs.compactMap { id in civ.nations.first(where: { $0.id == id })?.name }
        // In a batched prompt every nation only stores its OWN brief and its own
        // decision JSON in the AI panel log — never the whole multi-nation
        // request repeated for every nation (which made the AI tab freeze).
        // A local single-nation request is already that nation's own prompt.
        let requestBlocks = request.components(separatedBy: "=== NATION ")
        let isSingleNationRequest = nationIDs.count == 1 && !request.contains("=== NATION ")
        func perNationRequest(_ name: String) -> String {
            if isSingleNationRequest { return request }
            for block in requestBlocks {
                guard let header = block.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first else { continue }
                if header.contains(": \(name) ===") {
                    return "=== NATION " + block
                }
            }
            return String(request.prefix(3000)) + (request.count > 3000 ? "\n…" : "")
        }
        switch result {
        case .failure(let err):
            for id in nationIDs {
                guard let n = civ.nations.first(where: { $0.id == id }) else { continue }
                var rec = AIDecisionRecord(nationID: id, nationName: n.name, year: year,
                                           summary: "Request failed: \(err.localizedDescription)", reason: nil, isError: true, model: model)
                rec.request = perNationRequest(n.name)
                rec.reply = "Error: \(err.localizedDescription)"
                pushAIRecord(rec)
            }
            if aiInFlight.isEmpty { state.aiStatus = "Error · \(err.localizedDescription)" }
        case .success(let raw):
            guard state.aiProvider.isOn else { return }
            let parsed = AINationDecision.parseBatch(raw, nationNames: names)
            var tradeTargets: [(UUID, UUID)] = []
            for id in nationIDs {
                guard let nidx = civ.nationIndex(id: id) else { continue }
                let nation = civ.nations[nidx]
                let nationReq = perNationRequest(nation.name)
                if let decision = parsed[nation.name.lowercased()] {
                    let outcome = applyAIDecision(decision, nationID: id, civ: civ)
                    var rec = AIDecisionRecord(nationID: id, nationName: nation.name, year: year,
                                               summary: outcome.summary, reason: decision.reason, isError: false, model: model)
                    rec.request = nationReq
                    rec.reply = AINationDecision.nationDecisionJSON(named: nation.name, from: raw) ?? String(raw.prefix(3000))
                    pushAIRecord(rec)
                    if let target = outcome.tradeTarget { tradeTargets.append((id, target)) }
                } else {
                    var rec = AIDecisionRecord(nationID: id, nationName: nation.name, year: year,
                                               summary: "No decision returned for this nation in the batched reply", reason: String(raw.prefix(140)), isError: true, model: model)
                    rec.request = nationReq
                    rec.reply = String(raw.prefix(3000))
                    pushAIRecord(rec)
                }
            }
            if aiInFlight.isEmpty { state.aiStatus = "Ready · \(state.aiModel)" }
            for (from, to) in tradeTargets {
                startAITradeDialog(from: from, to: to, civ: civ)
            }
            syncCivilizationUI(force: true)
            saveSession()
        }
    }

    /// Cleans a model message into one concise conversation line so a whole
    /// dialogue never exceeds four lines.
    private func dialogLine(_ raw: String, maxLength: Int = 150) -> String {
        var text = raw
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while text.contains("  ") { text = text.replacingOccurrences(of: "  ", with: " ") }
        if text.count <= maxLength { return text }
        return String(text.prefix(maxLength - 1)) + "…"
    }

    /// Starts a short AI-to-AI conversation: the initiating ruler's proposal is
    /// sent to the other nation's AI model, whose reply is recorded (at most four
    /// lines total) and, if it agrees, a trade deal is applied.
    /// Resolves an AI-initiated trade talk locally and records the two-line
    /// conversation without making another AI request. This keeps cloud AI to
    /// one batched call per cycle and avoids surprise dialogs/pauses between
    /// cycles.
    private func startAITradeDialog(from aID: UUID, to bID: UUID, civ: CivilizationSimulation) {
        guard let ai = civ.nationIndex(id: aID), let bi = civ.nationIndex(id: bID), ai != bi else { return }
        let A = civ.nations[ai], B = civ.nations[bi]
        guard A.isFounded, A.isAlive, B.isFounded, B.isAlive else { return }
        let year = civilYearLabel(elapsedDays: civ.elapsedDayCount)
        let reason = state.aiLog.first(where: { $0.nationID == aID })?.reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let proposal = dialogLine("\(A.name) to \(B.name): let us make a trade agreement — open our markets so both our peoples prosper." + (reason.isEmpty ? "" : " (\(reason))"), maxLength: 170)
        let lineA = AIDialogLine(nationID: A.id, nationName: A.name, model: aiModel(for: A), text: proposal)
        let atWar = civ.atWar(ai, bi)
        let existingLink = civ.tradePartners(ofNationIndex: ai).first(where: { $0.nationIndex == bi })?.strength
        let roll = crisisRoll(day: civ.elapsedDayCount, salt: ai * 37 + bi * 53 + 11)
        let acceptChance = min(0.94, max(0.08, 0.30 + 0.45 * B.attributes.cooperation
                                          + 0.25 * (existingLink ?? 0) - 0.25 * B.attributes.aggression))
        let agrees = !atWar && roll < acceptChance
        let replyText: String
        let outcome: String
        if agrees {
            let deal = civ.makeTradeDeal(a: ai, b: bi)
            outcome = deal
            replyText = deal.hasPrefix("Trade deal agreed")
                ? "AGREE — a trade link serves both our peoples."
                : "AGREE — we are willing to open trade talks."
        } else {
            outcome = atWar ? "No deal — the two nations are at war" : "\(B.name) declined the trade deal"
            replyText = atWar
                ? "DECLINE — we are at war with you."
                : "DECLINE — the time is not right for this trade agreement."
        }
        let lineB = AIDialogLine(nationID: B.id, nationName: B.name, model: "Automatic", text: dialogLine(replyText, maxLength: 170))
        let dialog = AIDialog(aID: A.id, aName: A.name, bID: B.id, bName: B.name, year: year, topic: "Trade agreement", lines: [lineA, lineB], outcome: outcome)
        state.aiDialogs.insert(dialog, at: 0)
        if state.aiDialogs.count > 60 { state.aiDialogs.removeLast(state.aiDialogs.count - 60) }
    }

    private func pushAIRecord(_ r: AIDecisionRecord) {
        state.aiLog.insert(r, at: 0)
        if state.aiLog.count > 24 { state.aiLog.removeLast(state.aiLog.count - 24) }
    }

    /// Builds the system + user prompt describing one nation and asking for its
    /// next decision (research, war, peace, town founding, farms, taxes, spending
    /// and trade). The prompt is kept compact: only decision-relevant facts are
    /// sent, repeated labels and purely explanatory rules are trimmed, and in a
    /// multi-nation batch the shared living-nations list is included once.
    private func buildAIRequest(civ: CivilizationSimulation, index idx: Int, includeNationList: Bool = true) -> (system: String, user: String) {
        let n = civ.nations[idx]
        let era = TechTree.eraName(min(max(n.era, 0), TechTree.eras.count - 1))
        func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
        func r0(_ v: Double?) -> Int { Int((v ?? 0).rounded()) }
        let wars: [String] = civ.activeWars(forNationIndex: idx).compactMap { w in
            let otherIdx = w.attacker == idx ? w.defender : w.attacker
            guard otherIdx >= 0, otherIdx < civ.nations.count else { return nil }
            let assess = civ.warAssessment(for: w)
            let standing = assess.leader.flatMap { $0 >= 0 && $0 < civ.nations.count ? "\(civ.nations[$0].name) leading" : nil } ?? "stalemate"
            return "war with \(civ.nations[otherIdx].name) (\(standing))"
        }
        let neighbours = civ.landNeighbours(ofNationIndex: idx)
        let myPower = civ.militaryPower(forNationIndex: idx)
        let partners = Dictionary(uniqueKeysWithValues: civ.tradePartners(ofNationIndex: idx).map { ($0.nationIndex, $0.strength) })
        var neighbourLines: [String] = []
        for j in neighbours {
            let m = civ.nations[j]
            let rel: String
            if civ.atWar(idx, j) { rel = "at war" }
            else if let s = partners[j] { rel = "peace, trade link \(Int((s * 100).rounded()))%" }
            else { rel = "peace" }
            let mPower = civ.militaryPower(forNationIndex: j)
            neighbourLines.append("- \(m.name): \(rel); population \(Int(m.population.rounded())); military strength \(Int(mPower.rounded()))\(CivilizationSimulation.branchFacts(m).map { "; " + $0 } ?? "")")
        }
        if neighbourLines.isEmpty { neighbourLines.append("- (no land neighbours)") }
        let otherNationsList = civ.nations.enumerated().filter { $0.offset != idx && $0.element.isFounded && $0.element.isAlive }.map { $0.element.name }
            .sorted().joined(separator: ", ")
        let currentTech = n.currentTech.flatMap { TechTree.tech($0)?.name } ?? "none"
        let available = TechTree.technologies.filter { civ.techIsAvailable(n, index: $0.index) }.sorted { $0.cost < $1.cost }
        var techLines: [String] = []
        for t in available.prefix(12) {
            let eff = t.effects.summary()
            if t.index == TechTree.taxation { techLines.append("- \(t.name) (\(Int(t.cost)) RP): opens taxes, the treasury, public buildings and further towns, and leads to all Trade & Economy technologies"); continue }
            techLines.append(eff.isEmpty ? "- \(t.name) (\(Int(t.cost)) RP)" : "- \(t.name) (\(Int(t.cost)) RP): \(eff)")
        }
        if techLines.isEmpty { techLines.append("- (no new technologies available right now)") }
        let a = n.attributes
        let growth = (n.annualGrowth ?? 0)
        let cityLines: [String] = civ.cities.enumerated().compactMap { ci, c in
            guard c.ownerIndex == idx else { return nil }
            let cap = civ.cityCapacity(cityID: c.id)
            let taxPct = Int((n.taxRate(in: c) * 100).rounded())
            return "- \(c.name): \(Int(c.population.rounded()))/\(Int(cap.rounded())) (crowding \(String(format: "%.2f", c.population / max(cap, 40.0)))), happiness \(Int(c.happiness.rounded()))%, crime \(Int(((c.crimeRate ?? 0) * 100).rounded()))%, tax \(taxPct)%, attraction \(Int((c.venues?.attraction ?? 0).rounded()))/100 (upkeep \(Int((c.infrastructureExpenses?.venues ?? 0).rounded())) gold/day)"
        }
        let cityText = cityLines.isEmpty ? "- (no cities yet)" : cityLines.joined(separator: "\n")
        let b = n.budget
        let income = (b?.taxIncome ?? 0) + (b?.goldMining ?? 0) + (b?.resourceTrade ?? 0) + (b?.manufacturingTrade ?? 0)
        let infra = b?.infrastructure.total ?? 0
        let armyAndPolicy = (b?.militaryMaintenance ?? 0) + (b?.militaryPurchases ?? 0) + (b?.administration ?? 0) + (b?.education ?? 0)
            + (b?.healthCare ?? 0) + (b?.religionCulture ?? 0) + (b?.lawOrder ?? 0)
            + (b?.welfare ?? 0) + (b?.scienceResearch ?? 0)
        let construction = b?.facilityConstruction ?? 0
        let expenses = (b?.cityMaintenance ?? 0) + infra + armyAndPolicy + construction
        let otherNationsBlock = includeNationList
            ? "Other living nations you may open trade talks with: \(otherNationsList.isEmpty ? "(none)" : otherNationsList)\n"
            : ""
        let accounts = n.hasTreasury
            ? "Budget (gold/day): income \(r0(income)) (taxes \(r0(b?.taxIncome)), gold \(r0(b?.goldMining)), resource trade \(r0(b?.resourceTrade)), manufactured trade \(r0(b?.manufacturingTrade))); expenses \(r0(expenses)) (cities \(r0(b?.cityMaintenance)), facility upkeep \(r0(infra)), military/policy \(r0(armyAndPolicy)), construction \(r0(construction))); net \(r0(b?.netBalance))/day; treasury \(r0(n.treasury)) — every payment must come from the treasury and unpaid upkeep closes facilities"
            : "Budget: none. \(n.name) has no taxes, no treasury and no upkeep" + (n.knowsTaxation ? " while it holds a single city" : (n.cityTally ?? 0) < 2 ? "; it needs a second city, and then Taxation" : " until it researches Taxation") + ". tax_rate, city_taxes and spending have no effect now; farms and the second city cost no gold"
        let user = """
        Year: \(civilYearLabel(elapsedDays: civ.elapsedDayCount))
        NATION: \(n.name) — \(n.government.displayName), \(era)
        People: population \(Int(n.population.rounded())), growth \(growth >= 0 ? "+" : "")\(String(format: "%.2f", growth * 100))%/yr, happiness \(Int(n.happiness.rounded()))%, stability \(Int(n.stability.rounded()))%, food security \(pct(n.foodSecurity)), \(n.hasTreasury ? "treasury \(Int(n.treasury.rounded())) gold" : "no treasury"), GDP \(Int(n.gdp.rounded())) gold/yr, tax rate \(Int((n.effectiveTaxRate * 100).rounded()))%
        Ruler (0-100): hard-working \(Int(a.hardWork * 100)), intelligence \(Int(a.intelligence * 100)), strength \(Int(a.strength * 100)), creativity \(Int(a.creativity * 100)), discipline \(Int(a.discipline * 100)), cooperation \(Int(a.cooperation * 100)), aggression \(Int(a.aggression * 100)), fertility \(Int(a.fertility * 100))
        Realm: \(n.territoryCount) regions, \(civ.citiesOwned(by: idx).count) cities, military strength \(Int(myPower.rounded())), standing army \(Int((n.standingArmy ?? 0).rounded()))\(CivilizationSimulation.branchFacts(n).map { ", " + $0 } ?? "") (upkeep \(Int((n.standingArmyCost ?? 0).rounded())) gold/day), \(n.researchedCount)/\(TechTree.count) technologies known\(CivilizationSimulation.armyFacts(n).map { "\n        Army: " + $0 } ?? "")
        Cities (population/capacity, crowding, happiness, crime, city tax):
        \(cityText)
        Life expectancy \(Int((n.lifeExpectancy ?? 0).rounded())) years; health knowledge \(Int(n.bonuses.health.rounded()))
        Spending (% of GDP): military \(String(format: "%.2f", (n.spendingPolicy?.military ?? 0) * 100)), administration \(String(format: "%.2f", (n.spendingPolicy?.administration ?? 0) * 100)), education \(String(format: "%.2f", (n.spendingPolicy?.education ?? 0) * 100)), health \(String(format: "%.2f", (n.spendingPolicy?.health ?? 0) * 100)), culture \(String(format: "%.2f", (n.spendingPolicy?.culture ?? 0) * 100)), law_order \(String(format: "%.2f", (n.spendingPolicy?.lawOrder ?? 0) * 100)), welfare \(String(format: "%.2f", (n.spendingPolicy?.welfare ?? 0) * 100)), science \(String(format: "%.2f", (n.spendingPolicy?.science ?? 0) * 100))
        \(accounts)
        Farms: \(n.farms ?? 0) built, \(max(0, CivilizationSimulation.farmIdeas(for: n) - (n.farms ?? 0))) ideas/plots available; next costs \(Int(CivilizationSimulation.farmCost(for: n).rounded())) gold
        Education: literacy \(Int(((n.literacyRate ?? 0) * 100).rounded()))%, \(n.schools ?? 0) schools, \(n.colleges ?? 0) colleges, \(n.universities ?? 0) universities; hospitals \(n.publicFacilities?.hospitals ?? 0), water level \(n.publicFacilities?.water ?? 0), power level \(n.publicFacilities?.power ?? 0), quality of life \(Int(((n.facilityQuality ?? 0) * 100).rounded()))%, facility upkeep funding \(Int(((n.facilityFunding ?? 1.0) * 100).rounded()))%
        Wars: \(wars.isEmpty ? "at peace" : wars.joined(separator: "; "))
        \((n.decrees ?? []).isEmpty ? "" : "ORDERS FROM GOD, which the ruler must obey above everything else: " + n.decrees!.map { $0.words(civ.nations) }.joined(separator: "; ") + "\n        ")\(otherNationsBlock)Land neighbours (our military strength \(Int(myPower.rounded()))):
        \(neighbourLines.joined(separator: "\n"))
        Current research: \(currentTech)
        Technologies you may research next:
        \(techLines.joined(separator: "\n"))
        DECISION: you are the ruler and decide everything \(n.name) does now.
        - "research": the exact name of one available technology from the list to research next (or "" to keep the current project).
        - "attack": the exact name of one land neighbour to declare war on, or "none". Only the listed neighbours can be attacked, and only if not already at war with them (you may fight at most one war at a time). Your ruler's aggression (0-100 above) strongly shapes this: a ruler with aggression above 60 is warlike and should readily attack a weaker neighbour when a border, resource or trade dispute exists, while a ruler below 40 prefers peace and trade.
        - "peace": true to end all your current wars immediately in a white peace, or false.
        - "found_city": true to let your people found new towns when ready, or false to hold off for now.
        - "build_farm": true to spend treasury gold and a farming idea to build one farm now (only if food is short or cities are crowded and the treasury can pay), or false.
        - "tax_rate": the national tax rate in percent you want to charge (a number from 3 to 45; higher taxes bring gold but can burden the people; choose what your ruler would set).
        - "spending": an object choosing how much your government spends on each policy, as a percent of GDP per day (numbers from 0 to 25): {"military": 2.0, "administration": 1.0, "education": 2.0, "health": 1.5, "culture": 0.5, "law_order": 0.8, "welfare": 0.5, "science": 1.0}. Payments are limited by the treasury: city maintenance is paid first, then upkeep of built facilities, then these policies; deficits are not free and unpaid policies/facility upkeep reduce results and close facilities. Education and health shares set how many schools, colleges, universities and hospitals cities want to build and keep; hoarding gold by keeping these shares low slows research/literacy and leaves people with lower quality of life and shorter life expectancy. Spending more changes real outcomes: education funds schools/colleges/universities and literacy; health funds hospitals, medication and life expectancy; law_order reduces crime and raises stability; culture, welfare and health raise happiness; science speeds research; administration improves tax collection and stability; military funds the standing army, its equipment and city defense. Cities also automatically build and maintain roads, footpaths, water, power, docks, defences, parks, banks and civic buildings when the treasury can pay. Choose what the nation most needs now.
        - "city_taxes": optional object mapping exact city names to that city's own tax rate in percent (3 to 45), e.g. {"Ur":20,"Uruk":8}. Set the proper tax for each city to balance its population: crowded cities can bear higher taxes (which makes people leave and lowers births), while cities with room, low happiness or high crime need lower taxes to attract immigrants and raise births. Omitted cities follow your tax_rate and the realm's balancing policy.
        - "trade": the exact name of one other living nation to open trade talks with, or "none". Your message is sent to that nation's AI ruler, who answers AGREE or DECLINE in one short line; an accepted deal creates or strengthens a trade link (overland on the same landmass, or a sea route when both have shipping range).
        - "reason": one short sentence explaining the decision.
        Reply with a single JSON object and nothing else: {"research":"...","attack":"none","peace":false,"found_city":true,"build_farm":false,"tax_rate":15,"city_taxes":{},"spending":{"military":2.0,"administration":1.0,"education":2.0,"health":1.5,"culture":0.5,"law_order":0.8,"welfare":0.5,"science":1.0},"trade":"none","reason":"..."}
        """
        let system = """
        You are the ruler of one nation in WorldSim, a historical world simulation. Each nation is led independently by its own ruler (other nations may be led by other models), and you pursue the interests of the nation described. You make one decision at a time and reply with a single JSON object and nothing else.

        RULES OF THE WORLD
        - Time: decisions come every few years and take effect immediately.
        - People: population is the sum of cities. Births rise with fertility, food, happiness and room in cities; high literacy lowers births (up to 65% fewer at full literacy). Medical knowledge lowers deaths; hospitals and clean water lower them further; famine, crowding and war raise them. City capacity grows with city level, health knowledge and administration.
        - Food: food security = production / need. Above 100% is a surplus; below 100% slows births; below 30% causes famine deaths. Each farm adds 8% food and city capacity and costs gold plus one farm idea/plot (cost rises with farms built).
        - Research: literacy and research points grow with population, literacy, universities, creativity, intelligence, communication, government, contentment and research technologies. "research" redirects scholars to any currently available technology; otherwise the one that can be finished soonest is studied. A technology far ahead of its real-world historical date is researched many times more slowly, so rushing one line far ahead wastes scholars. Prerequisites are already applied in the available list.
        - Towns: "found_city": true lets your people found towns when ready; false pauses founding. A town is founded only after about a year, if cities are below capacity (about 2 + population/500 + government bonus) and the treasury can pay the expedition cost (cheap in the Stone Age, very expensive in modern ages); settlers come from the largest city. Every city pays daily maintenance; small new cities may run a loss until they grow. City sites are chosen automatically from the best legal land/coastal locations: the AI looks for good growing weather and fertile/moist ground and prefers sites on or moving toward a river with water available, along with food, resources and sensible spacing — never a random location.
        - Farms and taxes: you alone set "build_farm" (true spends gold and one farm idea/plot to build a farm now) and "tax_rate" (percent of GDP collected into the treasury, 3-45%). "city_taxes" sets individual city rates (3-45%): higher-taxed cities lose people and births, lower-tax cities attract immigrants. Omitted cities follow your tax_rate and automatic balancing.
        - The state: a nation of one city has no taxes, treasury, upkeep or public buildings. With a second city it can research Taxation, which opens them all; until then it cannot found a third city. Falling back to one city suspends them.
        - Facilities, upkeep and spending: once there is a treasury, everything costs money from the treasury. Cities and towns build and maintain schools, colleges, universities, hospitals, roads, footpaths, water supply, electrical grids, docks, defences, parks, banks and civic buildings; each has a one-off construction cost and daily upkeep. Only the treasury can pay: city maintenance and facility upkeep are paid first, then policy spending, and only the remaining surplus funds new construction. Cities also build places that attract people (graveyards, halls, fountains, monuments, arenas, inns, baths, libraries, theatres, gardens, museums, zoos, racecourses, fairgrounds): they make a city more attractive, which brings settlers, visitors, trade and happiness, but each must be kept up every day, so a city only builds what about a tenth to a third of its own taxes can carry (more when the culture share is high) and gives the least useful one up when it cannot. If the treasury is short, policies are underfunded and unpaid facility upkeep closes facilities (and missing facilities lower literacy/research, life expectancy, health and happiness). The AI spending shares (% of GDP/day, 0-25 each; payments cannot exceed the treasury) are: military (soldiers' daily pay and upkeep first; what is left equips new soldiers, re-equips units with old weapons and buys ships and aircraft — too little and the army shrinks, ages and loses strength), administration (tax collection, stability), education (schools/colleges/universities wanted, literacy), health (hospitals wanted, life expectancy, deaths, happiness), culture (happiness, stability), law_order (crime, stability), welfare (happiness, stability), science (research speed). Hoarding gold instead of funding education/health/facilities makes progress slower and the population poorer and shorter-lived. Income comes from GDP taxes, mined gold and resource/manufactured trade; income minus paid expenses is added to the treasury.
        - Diplomacy and trade: "trade" names another living nation for talks; its AI ruler answers AGREE or DECLINE in one line for its own interests. Agreement creates or strengthens a trade link (+GDP up to 7% per full link, +happiness, resource/manufactured trade); war breaks links. Links grow over years and make war between neighbours very unlikely.
        - Territory expands automatically with population on land with food potential.
        - War: only you can declare war while you rule. You may attack one listed land neighbour if not already at war, the target is a land neighbour, and neither side is within a 2-year truce after a previous war. Aggression 60+ readily attacks weaker neighbours; below 40 prefers peace and trade. Aggressive neighbours may threaten you; your reply decides whether war follows. Strength depends on population, ruler strength and discipline, military technology, government, treasury and morale. A coastal nation with Maritime Trade keeps a navy and one with Automobiles and Alloy Steels an air force; both grow over years with the army, guard your cities, and rule of the sea (near coasts) and of the sky helps a side in war, the defender most. The stronger side slowly takes frontier regions and must besiege frontier cities; fighting kills soldiers and people daily. Wars end by automatic peace after at least a month (more likely as they drag on), when a side loses its last city, or when you set "peace": true (white peace with all current wars). Losing your last city destroys the nation.

        YOUR OBJECTIVES
        1. Keep people fed, growing and content; avoid famine, crowding and ruinous war.
        2. Advance knowledge: prioritize writing and communication, then farming, construction, military and medicine.
        3. Grow the realm: found towns when affordable and let territory expand.
        4. Prefer trade and peace unless war is winnable, affordable and advantageous; seek peace when a war turns against you.
        Let your ruler attributes guide your choices. Only choose technologies and nations from the lists given.
        """
        return (system, user)
    }

    /// Applies a parsed AI decision to the simulation and returns a one-line
    /// summary of what happened (shown in the AI activity log).
    private func applyAIDecision(_ d: AINationDecision, nationID: UUID, civ: CivilizationSimulation) -> (summary: String, tradeTarget: UUID?) {
        guard let idx = civ.nationIndex(id: nationID), civ.nations[idx].isAlive else { return ("The nation has fallen", nil) }
        var parts: [String] = []
        var tradeTarget: UUID? = nil
        // Research choice.
        let wanted = (d.research ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let nation = civ.nations[idx]
        if nation.ordered(.goal) {
            parts.append("Research: as God ordered")
        } else if !wanted.isEmpty {
            let avail = TechTree.technologies.filter { civ.techIsAvailable(civ.nations[idx], index: $0.index) }
            let tech = avail.first(where: { $0.name.caseInsensitiveCompare(wanted) == .orderedSame })
                ?? avail.first(where: { $0.name.lowercased().contains(wanted.lowercased()) || wanted.lowercased().contains($0.name.lowercased()) })
            if let t = tech {
                switch civ.selectResearch(nationID: nationID, techIndex: t.index) {
                case .started: parts.append("Research → \(t.name)")
                case .message(let m): parts.append("Research: \(m)")
                }
            } else {
                parts.append("Research: “\(wanted)” not available")
            }
        } else if let cur = civ.nations[idx].currentTech, cur >= 0, cur < TechTree.count {
            parts.append("Research: kept \(TechTree.technologies[cur].name)")
        }
        // Peace.
        if d.peace {
            if civ.makePeace(nationID: nationID) { parts.append("Peace: ended all wars") }
        }
        // Attack.
        let target = (d.attack ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !target.isEmpty, !["none", "null", "no", "nobody", "nil", "-"].contains(target.lowercased()) {
            let match = civ.nations.first(where: { $0.id != nationID && $0.isFounded && $0.isAlive && $0.name.caseInsensitiveCompare(target) == .orderedSame })
                ?? civ.nations.first(where: { $0.id != nationID && $0.isFounded && $0.isAlive && (target.lowercased().contains($0.name.lowercased()) || $0.name.lowercased().contains(target.lowercased())) })
            if let t = match {
                if civ.declareWar(byNationID: nationID, onNationID: t.id) {
                    parts.append("War → attacks \(t.name)")
                } else {
                    parts.append("War: cannot attack \(t.name) (not a neighbour, already at war, truce or war limit)")
                }
            } else {
                parts.append("War: unknown target “\(target)”")
            }
        } else {
            parts.append("War: no attack")
        }
        // Town founding.
        if let found = d.foundCity, !nation.ordered(.noTowns), !nation.ordered(.newTown) {
            if found {
                civ.aiPausedCityFounding.remove(nationID)
                parts.append("Towns: allowed")
            } else {
                civ.aiPausedCityFounding.insert(nationID)
                parts.append("Towns: holding off")
            }
        }
        // Farm building.
        if let farm = d.buildFarm {
            if farm {
                if civ.buildFarm(nationID: nationID) {
                    parts.append("Farm: built a new farm")
                } else {
                    parts.append("Farm: cannot build yet (no idea/plot or not enough gold)")
                }
            } else {
                parts.append("Farm: no farm built")
            }
        }
        // Tax rate.
        let managed = civ.nations[idx].hasTreasury
        if managed, !nation.ordered(.tax), let tr = d.taxRate {
            let rate = clampd(tr / 100.0, 0.02, 0.45)
            civ.setTaxRate(nationID: nationID, rate: rate)
            parts.append("Tax: set to \(Int((rate * 100).rounded()))%")
        }
        // Per-city taxes: apply model-chosen city rates and the AI balancing
        // policy; higher city taxes push people out, lower taxes pull them in.
        let cityTaxChanges = nation.ordered(.tax) ? 0 : civ.applyAICityTaxRates(nationID: nationID, overrides: d.cityTaxes ?? [:])
        let citiesOwnedCount = civ.cities.filter { $0.ownerIndex == idx }.count
        if managed, citiesOwnedCount > 0, !nation.ordered(.tax) {
            if let explicit = d.cityTaxes, !explicit.isEmpty {
                parts.append("City taxes: \(explicit.count) chosen, \(citiesOwnedCount) cities balanced")
            } else {
                parts.append("City taxes: set AI balancing rates for \(cityTaxChanges) cities")
            }
        }
        // Policy spending: explicit model rates (percent → share of GDP) merged
        // with the AI need-based proposal for any omitted category.
        var spendOverrides: [String: Double] = (d.spending ?? [:]).mapValues { clampd($0 / 100.0, 0.0, 0.25) }
        for o in nation.decrees ?? [] where o.kind == .spend { if let k = o.key, let v = o.value { for old in spendOverrides.keys where NationOrder.policy(old) == k { spendOverrides[old] = nil }; spendOverrides[k] = v } }
        if managed, let policy = civ.applyAISpendingPolicy(nationID: nationID, overrides: spendOverrides) {
            let pct = { (v: Double) in String(format: "%.1f%%", v * 100) }
            if let raw = d.spending, !raw.isEmpty {
                parts.append("Spending: education \(pct(policy.education)) · health \(pct(policy.health)) · military \(pct(policy.military)) · science \(pct(policy.science)) (GDP shares)")
            } else {
                parts.append("Spending: AI needs policy — education \(pct(policy.education)) · health \(pct(policy.health)) · military \(pct(policy.military)) · science \(pct(policy.science))")
            }
        }
        // Trade talks with another nation's AI ruler.
        let tradeWanted = (d.trade ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !tradeWanted.isEmpty, !["none", "null", "no", "nobody", "nil", "-"].contains(tradeWanted.lowercased()) {
            let match = civ.nations.first(where: { $0.id != nationID && $0.isFounded && $0.isAlive && $0.name.caseInsensitiveCompare(tradeWanted) == .orderedSame })
                ?? civ.nations.first(where: { $0.id != nationID && $0.isFounded && $0.isAlive && (tradeWanted.lowercased().contains($0.name.lowercased()) || $0.name.lowercased().contains(tradeWanted.lowercased())) })
            if let t = match {
                tradeTarget = t.id
                parts.append("Trade talks → \(t.name)")
            } else {
                parts.append("Trade: unknown nation “\(tradeWanted)”")
            }
        }
        return (parts.joined(separator: " · "), tradeTarget)
    }

    // MARK: Pinned places

    func focusGlobe() {
        planetView?.window?.makeFirstResponder(planetView)
    }

    func placesChanged() {
        saveSession()
    }

    func goToPlace(_ place: SavedPlace) {
        guard renderer.hasWorld else { return }
        renderer.goTo(lat: place.lat, lon: place.lon)
        selectRegion(lat: place.lat, lon: place.lon)
        planetView.window?.makeFirstResponder(planetView)
        saveSession()
    }

    // MARK: Session persistence

    /// Builds the complete session snapshot shared by the automatic session save
    /// and by the Markdown save file.
    private func makeSession() -> PersistedSession? {
        guard let renderer = renderer, renderer.hasWorld, !isGeneratingWorld else { return nil }
        // Save the live remaining amounts of every deposit as last mined.
        if let civ = civilization {
            resourcesByWorld[worldKey(state.worldSeed)] = civ.resourceDeposits
        }
        return PersistedSession(
            version: SessionStore.currentVersion,
            worldSeed: state.worldSeed,
            worldName: state.worldName,
            seedInput: state.seedNameInput,
            co2: state.co2,
            ch4: state.ch4,
            h2o: state.h2o,
            speedIndex: state.speedIndex,
            dayPerSecond: state.dayPerSecond,
            weekPerSecond: state.weekPerSecond,
            monthPerSecond: state.monthPerSecond,
            yearPerSecond: state.yearPerSecond,
            overlayModeRaw: state.overlayMode.rawValue,
            rightPanelTabRaw: state.rightPanelTab.rawValue,
            selectedNationID: state.selectedNationID,
            paused: state.paused,
            places: state.places,
            resourcesByWorld: resourcesByWorld,
            showResourcesOnMap: state.showResourcesOnMap,
            selectionLat: selection?.lat,
            selectionLon: selection?.lon,
            camera: renderer.makeCameraSnapshot(),
            sim: renderer.sim.makeSnapshot(),
            civilization: civilization?.makeSnapshot(),
            aiDialogs: state.aiDialogs,
            aiLog: state.aiLog,
            nearWarRecords: state.nearWarRecords
        )
    }

    func saveSession() {
        guard let session = makeSession() else { return }
        SessionStore.save(session)
    }

    // MARK: Markdown save file

    private func setFileNotice(_ text: String?, error: Bool = false) {
        state.fileNoticeIsError = error
        state.fileNotice = text
        let generation = state.fileNoticeGeneration + 1
        state.fileNoticeGeneration = generation
        guard text != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 7.0) { [weak self] in
            guard let self = self, self.state.fileNoticeGeneration == generation else { return }
            self.state.fileNotice = nil
        }
    }

    private func defaultSaveFileName() -> String {
        let year = civilYearLabel(elapsedDays: civilization?.elapsedDayCount ?? 0)
        return "WorldSim - \(state.worldName) - \(year).md"
    }

    /// Asks for a destination and writes the complete game as a Markdown save file.
    func saveGameToFile() {
        guard let session = makeSession(), let sim = renderer?.sim else {
            setFileNotice("Nothing to save yet — the world is still being generated.", error: true)
            return
        }
        let markdown = SaveFile.makeMarkdown(
            session: session,
            stats: state.stats,
            region: state.hasRegion ? state.region : nil,
            storms: sim.storms
        )
        guard let text = markdown else {
            setFileNotice("Could not encode the game state.", error: true)
            return
        }
        let panel = NSSavePanel()
        panel.title = "Save Game"
        panel.prompt = "Save"
        panel.message = "The whole game is written as a single Markdown file that can be loaded again."
        panel.nameFieldStringValue = defaultSaveFileName()
        panel.canCreateDirectories = true
        if let mdType = UTType(filenameExtension: "md") {
            panel.allowedContentTypes = [mdType]
        }
        panel.directoryURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        let finish: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self = self else { return }
            guard response == .OK, let url = panel.url else { return }
            do {
                try text.write(to: url, atomically: true, encoding: .utf8)
                self.setFileNotice("Saved \(url.lastPathComponent)")
                self.saveSession()
            } catch {
                self.setFileNotice("Could not save: \(error.localizedDescription)", error: true)
            }
            self.focusGlobe()
        }
        if let win = window {
            panel.beginSheetModal(for: win, completionHandler: finish)
        } else {
            finish(panel.runModal())
        }
    }

    /// Asks for a Markdown save file and restores the complete game from it.
    func loadGameFromFile() {
        guard !isGeneratingWorld else {
            setFileNotice("Wait for the current world to finish generating.", error: true)
            return
        }
        let panel = NSOpenPanel()
        panel.title = "Load Game"
        panel.prompt = "Load"
        panel.message = "Choose a WorldSim Markdown save file."
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        var types: [UTType] = []
        if let mdType = UTType(filenameExtension: "md") { types.append(mdType) }
        types.append(.plainText)
        panel.allowedContentTypes = types
        panel.directoryURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        let finish: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self = self else { return }
            guard response == .OK, let url = panel.url else { return }
            self.loadSaveFile(at: url)
        }
        if let win = window {
            panel.beginSheetModal(for: win, completionHandler: finish)
        } else {
            finish(panel.runModal())
        }
    }

    /// Parses a Markdown save file and starts restoring its world and state.
    func loadSaveFile(at url: URL) {
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            setFileNotice("Could not read \(url.lastPathComponent)", error: true)
            return
        }
        guard let session = SaveFile.decodeSession(fromMarkdown: text) else {
            setFileNotice("\(url.lastPathComponent) is not a WorldSim save file.", error: true)
            return
        }
        guard session.version == SessionStore.currentVersion else {
            setFileNotice("\(url.lastPathComponent) was made by a different save format.", error: true)
            return
        }
        setFileNotice("Loading \(url.lastPathComponent)…")
        // Close any open dialog and queue the snapshot for the regenerated world.
        closeModal()
        resetCivilizationUIForNewWorld()
        pendingSession = session
        generateWorld(seed: session.worldSeed, displayName: session.worldName, initial: true)
    }

    // MARK: State bridging

    func gasesChanged() {
        renderer.setGases(state.gasState)
    }

    func pauseChanged() {
        renderer.paused = state.paused
    }

    /// A war has just broken out: stop the clock if the player asked for that in the Wars tab.
    private func warStarted() {
        guard state.pauseOnWar else { return }
        // Replies still awaited from AI rulers must not set the clock going again.
        if aiActiveRequests > 0 { aiWasPausedBeforeRequest = true }
        if !state.paused { state.paused = true }
        pauseChanged()
        // List the new war at once, after the step that started it is complete.
        DispatchQueue.main.async { [weak self] in self?.syncCivilizationUI(force: true) }
    }

    func speedChanged() {
        naturalPace = false
        renderer.simSpeed = pace
    }

    func overlayChanged() {
        renderer.overlayMode = Float(state.overlayMode.rawValue)
    }

    func resetView() {
        renderer.resetCamera()
    }

    func jumpOneHour() {
        guard renderer.hasWorld else { return }
        renderer.jumpOneHour()
        handleStats(renderer.sim.stats())
    }

    func jumpOneMonth() {
        guard renderer.hasWorld else { return }
        renderer.jumpCalendar(days: WeatherSimulation.daysPerMonth)
        handleStats(renderer.sim.stats())
    }

    func jumpOneYear() {
        guard renderer.hasWorld else { return }
        renderer.jumpCalendar(days: WeatherSimulation.daysPerYear)
        handleStats(renderer.sim.stats())
    }

    private func selectRegion(lat: Double, lon: Double) {
        selection = (lat, lon)
        renderer.selection = (lat, lon)
        if renderer.hasWorld {
            state.region = renderer.sim.regionInfo(latDeg: lat, lonDeg: lon)
            state.hasRegion = true
        }
    }

    private func handleStats(_ stats: GlobalStats) {
        var region: RegionInfo? = nil
        if let sel = selection, renderer.hasWorld {
            region = renderer.sim.regionInfo(latDeg: sel.lat, lonDeg: sel.lon)
        }
        state.apply(stats: stats, region: region)
        syncCivilizationUI()
    }

    // MARK: Keyboard

    private func installKeyboardMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .scrollWheel]) { [weak self] event in
            guard let self = self else { return event }
            if event.type == .scrollWheel { return self.handleTreeScroll(event) }
            return self.handleKey(event)
        }
    }

    /// While the research tree is open, the mouse wheel / trackpad scrolls the
    /// tree horizontally (vertical scrolling and horizontal swipes both move it
    /// left and right through the eras).
    private func handleTreeScroll(_ event: NSEvent) -> NSEvent? {
        guard state.researchNationID != nil else { return event }
        if let w = event.window, w !== window { return event }
        let dx = event.scrollingDeltaX
        let dy = event.scrollingDeltaY
        let raw = abs(dx) > abs(dy) ? dx : dy
        guard raw != 0 else { return nil }
        let step = event.hasPreciseScrollingDeltas ? raw * 2.4 : raw * 70.0
        let next = state.researchScrollX - Double(step)
        state.researchScrollX = min(max(0, next), Double(RTMetrics.maxScroll))
        return nil
    }

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        // Keys typed into another window of the app (save/open panels and their
        // sheets) belong to that window's text fields, never to the globe.
        if let eventWindow = event.window, eventWindow !== window { return event }
        let code = event.keyCode
        let isDown = event.type == .keyDown
        let mods = event.modifierFlags.intersection([.command, .control, .option])

        // Escape always closes an open dialog, even while a dialog text field
        // (nation name, technology search) is being edited.
        if state.hasModal && isDown && code == kEscape && mods.isEmpty {
            closeModal()
            return nil
        }

        // While the user is typing in a seed or place-name field, let the field
        // editor receive every key (including Space, W/A/S/D, digits and Return).
        if window?.firstResponder is NSTextView {
            return event
        }

        // Modal dialogs capture the remaining keyboard shortcuts.
        if state.hasModal {
            return event
        }

        let movementKeys: Set<UInt16> = [kW, kA, kS, kD, kLeft, kRight, kUp, kDown, kQ, kE, kMinus, kEqual, kKeypadPlus, kKeypadMinus]

        if isDown {
            if mods.contains(.command) {
                if code == kR { // ⌘R = new random world
                    generateNewMap()
                    return nil
                }
                if event.charactersIgnoringModifiers?.lowercased() == "0" {
                    resetView()
                    return nil
                }
                return event
            }
            if mods.contains(.control) || mods.contains(.option) { return event }

            if code == kSpace {
                if !event.isARepeat {
                    state.togglePause()
                }
                return nil
            }
            if code == kEscape {
                state.clearResourceSelection()
                return nil
            }
            if code == kN && !event.isARepeat {
                generateNewMap()
                return nil
            }
            if code == kR && !event.isARepeat {
                resetView()
                return nil
            }
            if code == k1 { state.setOverlay(.weather); return nil }
            if code == k2 { state.setOverlay(.temperature); return nil }
            if code == k3 { state.setOverlay(.rain); return nil }
            if code == k4 { state.setOverlay(.wind); return nil }
            if code == k5 { state.setOverlay(.political); return nil }

            if movementKeys.contains(code) {
                // A tap of + (=) or − gives an immediate, clearly visible zoom step;
                // holding the key keeps zooming smoothly.
                if !event.isARepeat {
                    if code == kEqual || code == kKeypadPlus {
                        renderer?.cameraZoom(factor: 0.86)
                    } else if code == kMinus || code == kKeypadMinus {
                        renderer?.cameraZoom(factor: 1.16)
                    }
                }
                pressedKeys.insert(code)
                updateCameraKeys()
                return nil
            }
            return event
        } else {
            if movementKeys.contains(code) {
                pressedKeys.remove(code)
                updateCameraKeys()
                return nil
            }
            return event
        }
    }

    private func updateCameraKeys() {
        let right: Float = (pressedKeys.contains(kD) || pressedKeys.contains(kRight)) ? 1 : 0
        let left: Float = (pressedKeys.contains(kA) || pressedKeys.contains(kLeft)) ? 1 : 0
        let up: Float = (pressedKeys.contains(kW) || pressedKeys.contains(kUp)) ? 1 : 0
        let down: Float = (pressedKeys.contains(kS) || pressedKeys.contains(kDown)) ? 1 : 0
        let zin: Float = (pressedKeys.contains(kE) || pressedKeys.contains(kEqual) || pressedKeys.contains(kKeypadPlus)) ? 1 : 0
        let zout: Float = (pressedKeys.contains(kQ) || pressedKeys.contains(kMinus) || pressedKeys.contains(kKeypadMinus)) ? 1 : 0
        renderer.keyYaw = right - left
        renderer.keyPitch = up - down
        renderer.keyZoom = zin - zout
    }

    // MARK: NSWindowDelegate / focus

    /// When the WorldSim window is completely hidden (another app in front,
    /// minimised, display asleep) its Metal view is paused so the GPU stays idle;
    /// a light timer keeps the weather and civilisation simulation advancing.
    @objc private func mainWindowOcclusionChanged(_ notification: Notification) {
        syncMainWindowVisibility()
    }

    private func syncMainWindowVisibility() {
        guard let w = window else { return }
        let visible = w.occlusionState.contains(.visible) && !w.isMiniaturized
        if visible {
            hiddenSimTimer?.invalidate()
            hiddenSimTimer = nil
            if planetView.isPaused { planetView.isPaused = false }
        } else {
            if !planetView.isPaused { planetView.isPaused = true }
            if hiddenSimTimer == nil {
                var last = CACurrentMediaTime()
                let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                    guard let self = self, let r = self.renderer else { return }
                    let now = CACurrentMediaTime(); defer { last = now }; r.stepSimulation(realDt: now - last, now: now)
                }
                RunLoop.main.add(t, forMode: .common)
                hiddenSimTimer = t
            }
        }
    }

    @objc private func applicationResignedActive() {
        clearPressedKeys()
        renderer?.cancelResourceHold()
    }

    func windowDidResignKey(_ notification: Notification) {
        clearPressedKeys()
    }

    private func clearPressedKeys() {
        guard !pressedKeys.isEmpty else { return }
        pressedKeys.removeAll()
        updateCameraKeys()
    }

    func windowWillClose(_ notification: Notification) {
        if let w = notification.object as? NSWindow {
            if w === battleWindow {
                battleWindow = nil
                leaveBattle()
                if state.cityMapCityID == nil { planetView?.preferredFramesPerSecond = 60 }
                DispatchQueue.main.async { [weak self] in
                    self?.focusGlobe()
                }
                return
            }
            if w === cityMapWindow {
                // Closing the city map popup must not quit the app.
                cityMapWindow = nil
                state.cityMapCityID = nil
                state.cityMapLayout = nil
                state.cityMapRegion = nil
                if state.battle == nil { planetView?.preferredFramesPerSecond = 60 }
                DispatchQueue.main.async { [weak self] in
                    self?.focusGlobe()
                }
                return
            }
            if w !== window { return }
        }
        saveSession()
        autosaveTimer?.invalidate()
        autosaveTimer = nil
        hiddenSimTimer?.invalidate()
        hiddenSimTimer = nil
        if let m = keyMonitor {
            NSEvent.removeMonitor(m)
            keyMonitor = nil
        }
        if let m = mouseMoveMonitor {
            NSEvent.removeMonitor(m)
            mouseMoveMonitor = nil
        }
        NSApp.terminate(nil)
    }
}

/// A plain, layer-backed container that hosts one SwiftUI view and stays transparent.
/// It behaves as an opaque mouse target over its whole box: clicks, drags and
/// scrolls inside the box stay in the box and are never forwarded to the globe
/// or main window behind it.
final class PanelContainer: NSView {
    override var isFlipped: Bool { true }
    private var hosting: NSView?

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func setContent<V: View>(_ view: V) {
        hosting?.removeFromSuperview()
        let h = NSHostingView(rootView: view)
        h.translatesAutoresizingMaskIntoConstraints = true
        h.frame = bounds
        h.autoresizingMask = [.width, .height]
        h.wantsLayer = true
        h.layer?.backgroundColor = NSColor.clear.cgColor
        addSubview(h)
        hosting = h
    }

    // Swallow mouse events that land on the container itself (transparent gaps
    // between cards, dialog backdrop, etc.) so they never fall through.
    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}
    override func rightMouseDown(with event: NSEvent) {}
    override func rightMouseDragged(with event: NSEvent) {}
    override func rightMouseUp(with event: NSEvent) {}
    override func otherMouseDown(with event: NSEvent) {}
    override func otherMouseUp(with event: NSEvent) {}
    override func scrollWheel(with event: NSEvent) {}
    override func magnify(with event: NSEvent) {}
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: AppController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        let c = AppController()
        controller = c
        c.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.saveSession()
    }

    private func buildMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appItem.submenu = appMenu
        appMenu.addItem(withTitle: "About WorldSim", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Hide WorldSim", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Quit WorldSim", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let viewItem = NSMenuItem()
        main.addItem(viewItem)
        let viewMenu = NSMenu(title: "View")
        viewItem.submenu = viewMenu
        let fs = viewMenu.addItem(withTitle: "Toggle Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fs.keyEquivalentModifierMask = [.command, .control]
        viewMenu.addItem(NSMenuItem.separator())
        let newMap = NSMenuItem(title: "Random Map", action: #selector(menuNewMap(_:)), keyEquivalent: "r")
        newMap.target = self
        viewMenu.addItem(newMap)

        let windowItem = NSMenuItem()
        main.addItem(windowItem)
        let windowMenu = NSMenu(title: "Window")
        windowItem.submenu = windowMenu
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = main
    }

    @objc private func menuNewMap(_ sender: Any?) {
        controller?.generateNewMap()
    }
}
