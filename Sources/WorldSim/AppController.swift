import AppKit
import MetalKit
import SwiftUI
import UniformTypeIdentifiers

let defaultWorldSeed: UInt64 = 0x0A1B_2C3D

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

    /// Overlay panels and dialogs sit above the planet view. Any click inside a
    /// visible panel box must go to that panel (or be swallowed there) and must
    /// never reach the globe/view underneath — otherwise clicking a box would
    /// start dragging the world behind it and steal the click from its controls.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        let overlays: [NSView?] = [modalContainer, loadingContainer, dockContainer, rightContainer, leftContainer]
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
        let modal = PanelContainer()
        rootView.addSubview(left); rootView.addSubview(right); rootView.addSubview(dock); rootView.addSubview(hint); rootView.addSubview(loading); rootView.addSubview(modal)
        leftContainer = left; rightContainer = right; dockContainer = dock; hintContainer = hint; loadingContainer = loading; modalContainer = modal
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
        civilization = civ
        r.civilization = civ
        r.sim.civilization = civ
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
        r.simSpeed = state.speed
        r.yearMode = state.timeLapseMode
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
        renderer.simSpeed = state.speed
        renderer.yearMode = state.timeLapseMode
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
        state.selectedNationID = nil
        state.selectedCityID = nil
        state.draftNationID = nil
        state.nationDraft = nil
        state.researchNationID = nil
        state.detailsNationID = nil
        state.cityDetailsID = nil
        closeCityMapWindow()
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
        renderer.simSpeed = state.speed
        renderer.yearMode = state.timeLapseMode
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
        state.aiLog = session.aiLog ?? []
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
        if state.aiProvider.isOn, state.aiModels.isEmpty { refreshAIModels() }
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
    /// auto-deposits are from an older, sparser generator, the seed's deposits are
    /// regenerated and merged with any hand-placed deposits the player added.
    private func ensureResourceCatalog(_ deposits: [ResourceDeposit], seed: UInt64, terrain: TerrainData) -> [ResourceDeposit] {
        let general = ResourceType.depositableTypes
        let present = Set(deposits.filter { $0.type.isDepositable }.map { $0.type })
        let autoCount = deposits.filter { $0.auto ?? false }.count
        let expected = ResourceGenerator.depositCount(terrain: terrain)
        let onlyDepositable = deposits.allSatisfy { $0.type.isDepositable }
        if !deposits.isEmpty && onlyDepositable && general.allSatisfy({ present.contains($0) }) && autoCount >= max(1, expected - 2) {
            return deposits
        }
        let generated = ResourceGenerator.generate(seed: seed, terrain: terrain)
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
            state.cityMapCityID = id
            state.cityMapRegion = renderer.sim.regionInfo(latDeg: c.lat, lonDeg: c.lon)
            state.cityMapLayout = CityMapLayout.make(seed: info.seed, sizeClass: info.size, foundingEra: info.foundingEra,
                                                     waterKind: info.waterKind, waterSide: info.waterSide, biome: info.biome)

            let w = cityMapWindowIfNeeded()
            w.title = "City Map — \(c.name)"
            w.makeKeyAndOrderFront(nil)
            // While the city window is up the globe behind it only needs a light
            // background refresh, leaving GPU headroom for the city scene.
            planetView?.preferredFramesPerSecond = 20
            saveSession()
        }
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
        planetView?.preferredFramesPerSecond = 60
    }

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
    /// research tree's right-click menu or a resource node's Gift menu).
    @discardableResult
    func giftTechnology(to nationID: UUID, techIndex: Int) -> Bool {
        guard let civ = civilization else { return false }
        let result = civ.grantTechnology(nationID: nationID, techIndex: techIndex)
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

    func closeModal() {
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
            state.civWars = civ.wars
            state.civTradeLinks = civ.tradeLinks
            state.civWarHistory = civ.warHistory
        }
        state.civilDays = civ.elapsedDayCount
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
        }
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
        aiCrisisInFlight.removeAll()
        aiCrisisLastPairDay.removeAll()
        aiCrisisLastAggressorDay.removeAll()
        aiNextCrisisCheckDay = -Double.greatestFiniteMagnitude
        state.aiInFlight = 0
        if clearLog {
            state.aiLog = []
            state.aiDialogs = []
            state.nearWarRecords = []
            state.nearWarDetailID = nil
            state.warRecordDetail = nil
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

    func refreshAIModels() {
        guard !aiModelsLoadInFlight else { return }
        aiModelsLoadInFlight = true
        state.aiModelsBusy = true
        state.aiStatus = "Fetching models…"
        let settings = state.aiSettings
        OllamaClient.fetchModels(settings: settings) { [weak self] result in
            guard let self = self else { return }
            self.aiModelsLoadInFlight = false
            self.state.aiModelsBusy = false
            switch result {
            case .success(let names):
                self.state.aiModels = names
                // Nations assigned a model this server cannot chat with fall back
                // to the default model.
                if let civ = self.civilization {
                    for n in civ.nations where n.isFounded {
                        if let m = n.aiModel, !m.isEmpty, !names.contains(m) {
                            civ.setAIModel(forNationID: n.id, model: "")
                        }
                    }
                }
                if names.isEmpty {
                    self.state.aiStatus = "No models found on this server"
                } else if !names.contains(self.state.aiModel) {
                    let preferred = names.first(where: { $0 == "gpt-oss:20b" })
                        ?? names.first(where: { $0 == "deepseek-v4.1-flash:1214" })
                        ?? names.first(where: { !$0.lowercased().contains("embed") })
                        ?? names[0]
                    self.state.aiModel = preferred
                    self.state.saveAISettings()
                    self.state.aiStatus = self.state.aiProvider.isOn ? "Ready · \(preferred)" : "Off · \(names.count) models"
                } else {
                    self.state.aiStatus = self.state.aiProvider.isOn ? "Ready · \(self.state.aiModel)" : "Off · \(names.count) models"
                }
            case .failure(let err):
                self.state.aiStatus = "Models unavailable — \(err.localizedDescription)"
            }
        }
    }

    /// Asks the AI for a fresh decision for every living nation as soon as possible.
    func askAINow() {
        guard state.aiProvider.isOn else {
            state.aiStatus = "Select AI first"
            return
        }
        aiLastRequestDay.removeAll()
        aiLastTechCount.removeAll()
        aiTick()
    }

    /// The model that decides for a nation: its own assigned model if it has one,
    /// otherwise the default model chosen at the top of the AI panel.
    private func aiModel(for n: Nation) -> String {
        if let m = n.aiModel, !m.isEmpty { return m }
        return state.aiModel
    }

    /// Assigns (or clears, with "") the Ollama model that decides for one nation.
    /// The nation is asked again straight away so the new model can be compared.
    func setNationModel(nationID: UUID, model: String) {
        guard let civ = civilization else { return }
        civ.setAIModel(forNationID: nationID, model: model)
        aiLastRequestDay.removeValue(forKey: nationID)
        aiLastTechCount.removeValue(forKey: nationID)
        syncCivilizationUI(force: true)
        saveSession()
        if state.aiProvider.isOn { aiTick() }
    }

    /// Gives every living nation a different model from the server's list
    /// (cycling through the non-embedding models in the order shown).
    func spreadModelsAcrossNations() {
        guard let civ = civilization else { return }
        let names = state.aiModels.filter { !$0.lowercased().contains("embed") }
        guard !names.isEmpty else {
            state.aiStatus = "Refresh the model list first"
            return
        }
        let living = civ.nations.indices.filter { civ.nations[$0].isFounded && civ.nations[$0].isAlive }
        for (k, i) in living.enumerated() {
            let id = civ.nations[i].id
            civ.setAIModel(forNationID: id, model: names[k % names.count])
            aiLastRequestDay.removeValue(forKey: id)
            aiLastTechCount.removeValue(forKey: id)
        }
        syncCivilizationUI(force: true)
        saveSession()
        if state.aiProvider.isOn { aiTick() }
    }

    /// Schedules AI decisions in batches. Nations due for a decision are
    /// grouped by their assigned model; every nation using the same model is
    /// packaged into ONE request and sent to that model together, instead of
    /// sending one request per nation. A nation becomes due when its research
    /// project changes, when it has no project, or once per decision interval.
    private func aiTick() {
        guard state.aiProvider.isOn, let civ = civilization, let renderer = renderer, renderer.hasWorld else { return }
        let day = civ.elapsedDayCount
        let intervalDays = max(1.0, state.aiDecisionIntervalYears) * 365.2425
        let baseSettings = state.aiSettings
        var groups: [String: [Int]] = [:]
        for (idx, n) in civ.nations.enumerated() where n.isFounded && n.isAlive {
            let last = aiLastRequestDay[n.id] ?? -Double.greatestFiniteMagnitude
            let lastTech = aiLastTechCount[n.id] ?? n.researchedCount
            let due = (day - last >= intervalDays) || (n.researchedCount != lastTech) || (n.currentTech == nil)
            if !due { continue }
            let model = aiModel(for: n)
            guard !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            groups[model, default: []].append(idx)
        }
        for (model, indices) in groups where !indices.isEmpty {
            if aiInFlight.contains(model) { continue }
            var settings = baseSettings
            settings.model = model
            let req = buildAIBatchRequest(civ: civ, indices: indices)
            aiInFlight.insert(model)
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
            OllamaClient.chat(settings: settings, system: req.system, user: req.user) { [weak self] result in
                self?.finishAIBatchRequest(nationIDs: ids, model: model, request: req.user, result: result)
            }
        }
        aiCrisisTick(civ: civ, day: day)
    }

    /// Builds one packaged prompt for all nations in `indices` sharing a model.
    /// The rules are included once and each nation's brief follows in a clearly
    /// delimited block; the model returns one JSON object with a decision per
    /// nation, so request count drops from one-per-nation to one-per-model.
    private func buildAIBatchRequest(civ: CivilizationSimulation, indices: [Int]) -> (system: String, user: String) {
        guard let firstIdx = indices.first else { return ("", "") }
        let base = buildAIRequest(civ: civ, index: firstIdx)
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
            let req = buildAIRequest(civ: civ, index: idx)
            let marker = "\nDECISION: you are the ruler"
            var context = req.user
            if let r = context.range(of: marker) { context = String(context[..<r.lowerBound]) }
            blocks.append("=== NATION \(k + 1) OF \(indices.count): \(civ.nations[idx].name) ===\n" + context)
        }
        let user = blocks.joined(separator: "\n\n")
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
                guard nb.isFounded, nb.isAlive, !civ.atWar(a, b) else { continue }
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

    private func startNearWarCrisis(civ: CivilizationSimulation, aggressor ai: Int, target bi: Int, cause: String, demand: String, day: Double) {
        guard ai != bi, ai >= 0, ai < civ.nations.count, bi >= 0, bi < civ.nations.count else { return }
        let A = civ.nations[ai], B = civ.nations[bi]
        guard A.isFounded, A.isAlive, B.isFounded, B.isAlive, !civ.atWar(ai, bi) else { return }
        let key = pairKey(ai, bi)
        guard !aiCrisisInFlight.contains(key) else { return }
        let modelB = aiModel(for: B)
        guard !modelB.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let year = civilYearLabel(elapsedDays: civ.elapsedDayCount)
        let aggressorLine = "\(A.name) to \(B.name): \(demand), or we will settle this by force."
        aiCrisisInFlight.insert(key)
        aiCrisisLastPairDay[key] = day
        aiCrisisLastAggressorDay[A.id] = day
        var settings = state.aiSettings
        settings.model = modelB
        let linkStrength = civ.tradePartners(ofNationIndex: ai).first { $0.nationIndex == bi }?.strength ?? 0
        let relation = linkStrength > 0.01
            ? String(format: "peaceful neighbours with a trade link of %.0f%%", linkStrength * 100)
            : "peaceful neighbours with little or no trade"
        let systemB = """
        You are the ruler of \(B.name) in WorldSim, a historical world simulation. An aggressive neighbour is threatening war over a dispute. Your goal is to protect your people. Reply with ONE short line (under 30 words) starting with exactly one of:
        ARGUE — make a reasoned case why the aggressor should not attack (diplomacy, law, the cost of war, shared interests).
        DEAL — offer a concrete concession to buy peace (a trade agreement, tribute gold, or a border compromise).
        DEFY — reject the threat and call their bluff, accepting that it may mean war.
        Give a brief reason. Nothing else.
        """
        let userB = [
            "It is \(year). \(A.name) threatens you with war over: \(cause.lowercased()).",
            "Their demand: \(demand).",
            "YOUR NATION \(B.name): population \(Int(B.population.rounded())), food security \(Int((B.foodSecurity * 100).rounded()))%, treasury \(Int(B.treasury.rounded())) gold, GDP \(Int(B.gdp.rounded())) gold/year, military \(Int(civ.militaryPower(forNationIndex: bi).rounded())), ruler aggression \(Int(B.attributes.aggression * 100)), cooperation \(Int(B.attributes.cooperation * 100)).",
            "THEIR NATION \(A.name): population \(Int(A.population.rounded())), food security \(Int((A.foodSecurity * 100).rounded()))%, military \(Int(civ.militaryPower(forNationIndex: ai).rounded())), ruler aggression \(Int(A.attributes.aggression * 100)), cooperation \(Int(A.attributes.cooperation * 100)). Their ruler's aggression is \(A.attributes.aggression >= 0.60 ? "high — they are more likely to attack if you defy them" : "firm but they may still listen to reason").",
            "Relation: \(relation).",
            "Reply with one line: ARGUE <reason>, DEAL <reason>, or DEFY <reason>."
        ].joined(separator: "\n")
        state.aiStatus = "Near-war crisis · \(A.name) → \(B.name) · \(modelB)…"
        OllamaClient.chat(settings: settings, system: systemB, user: userB) { [weak self] result in
            guard let self = self else { return }
            self.aiCrisisInFlight.remove(key)
            self.finishNearWarCrisis(civ: civ, aggressorID: A.id, targetID: B.id,
                                     aggressorName: A.name, targetName: B.name,
                                     aggressorColor: A.color, targetColor: B.color,
                                     year: year, cause: cause, aggressorLine: aggressorLine,
                                     targetModel: modelB, result: result)
        }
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
                    let tribute = floor(civ.nations[bi].treasury * 0.15)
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

    /// Applies a batched reply to every nation that shared the model request.
    private func finishAIBatchRequest(nationIDs: [UUID], model: String, request: String, result: Result<String, Error>) {
        aiInFlight.remove(model)
        state.aiInFlight = aiInFlight.count
        guard let civ = civilization else { return }
        let year = civilYearLabel(elapsedDays: civ.elapsedDayCount)
        let names = nationIDs.compactMap { id in civ.nations.first(where: { $0.id == id })?.name }
        switch result {
        case .failure(let err):
            for id in nationIDs {
                guard let n = civ.nations.first(where: { $0.id == id }) else { continue }
                var rec = AIDecisionRecord(nationID: id, nationName: n.name, year: year,
                                           summary: "Request failed: \(err.localizedDescription)", reason: nil, isError: true, model: model)
                rec.request = request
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
                if let decision = parsed[nation.name.lowercased()] {
                    let outcome = applyAIDecision(decision, nationID: id, civ: civ)
                    var rec = AIDecisionRecord(nationID: id, nationName: nation.name, year: year,
                                               summary: outcome.summary, reason: decision.reason, isError: false, model: model)
                    rec.request = request
                    rec.reply = raw
                    pushAIRecord(rec)
                    if let target = outcome.tradeTarget { tradeTargets.append((id, target)) }
                } else {
                    var rec = AIDecisionRecord(nationID: id, nationName: nation.name, year: year,
                                               summary: "No decision returned for this nation in the batched reply", reason: String(raw.prefix(140)), isError: true, model: model)
                    rec.request = request
                    rec.reply = raw
                    pushAIRecord(rec)
                }
            }
            if aiInFlight.isEmpty { state.aiStatus = "Ready · \(state.aiModel)" }
            syncCivilizationUI(force: true)
            saveSession()
            for (from, to) in tradeTargets {
                startAITradeDialog(from: from, to: to, civ: civ)
            }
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
    private func startAITradeDialog(from aID: UUID, to bID: UUID, civ: CivilizationSimulation) {
        guard let ai = civ.nationIndex(id: aID), let bi = civ.nationIndex(id: bID), ai != bi else { return }
        let A = civ.nations[ai], B = civ.nations[bi]
        guard A.isFounded, A.isAlive, B.isFounded, B.isAlive else { return }
        let year = civilYearLabel(elapsedDays: civ.elapsedDayCount)
        let reason = state.aiLog.first(where: { $0.nationID == aID })?.reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let proposal = dialogLine("\(A.name) to \(B.name): let us make a trade agreement — open our markets so both our peoples prosper." + (reason.isEmpty ? "" : " (\(reason))"), maxLength: 170)
        let lineA = AIDialogLine(nationID: A.id, nationName: A.name, model: aiModel(for: A), text: proposal)
        let modelB = aiModel(for: B)
        var settings = state.aiSettings
        settings.model = modelB
        let relation: String
        if civ.atWar(ai, bi) {
            relation = "at war"
        } else if let link = civ.tradePartners(ofNationIndex: ai).first(where: { $0.nationIndex == bi }) {
            relation = String(format: "peaceful, existing trade link %.0f%%", link.strength * 100)
        } else {
            relation = "peaceful, no trade link yet"
        }
        let systemB = "You are the ruler of \(B.name) in WorldSim, a historical world simulation. Another nation's AI ruler is opening trade talks with you. Decide based on your nation's interests. Reply with ONE short line (under 25 words) that starts with AGREE or DECLINE and gives a brief reason. Nothing else."
        let userB = [
            "It is \(year). \(A.name) proposes a trade agreement to you.",
            "YOUR NATION \(B.name): population \(Int(B.population.rounded())), food security \(Int((B.foodSecurity * 100).rounded()))%, treasury \(Int(B.treasury.rounded())) gold, GDP \(Int(B.gdp.rounded())) gold/year, tax \(Int((B.effectiveTaxRate * 100).rounded()))%, military \(Int(civ.militaryPower(forNationIndex: bi).rounded())), ruler aggression \(Int(B.attributes.aggression * 100)), cooperation \(Int(B.attributes.cooperation * 100)).",
            "THEIR NATION \(A.name): population \(Int(A.population.rounded())), food security \(Int((A.foodSecurity * 100).rounded()))%, military \(Int(civ.militaryPower(forNationIndex: ai).rounded())), ruler aggression \(Int(A.attributes.aggression * 100)), cooperation \(Int(A.attributes.cooperation * 100)).",
            "Relation: \(relation).",
            "Proposal: \(proposal)",
            "Reply with one line: AGREE <reason> or DECLINE <reason>."
        ].joined(separator: "\n")
        state.aiStatus = "Talking · \(A.name) → \(B.name) · \(modelB)…"
        OllamaClient.chat(settings: settings, system: systemB, user: userB) { [weak self] result in
            guard let self = self else { return }
            var lines: [AIDialogLine] = [lineA]
            var outcome = "No reply"
            switch result {
            case .failure(let err):
                lines.append(AIDialogLine(nationID: B.id, nationName: B.name, model: modelB, text: dialogLine("No answer — \(err.localizedDescription)")))
                outcome = "No answer from \(B.name)"
            case .success(let raw):
                lines.append(AIDialogLine(nationID: B.id, nationName: B.name, model: modelB, text: dialogLine(raw, maxLength: 170)))
                let lower = raw.lowercased()
                let agrees = (lower.contains("agree") || lower.contains("accept") || lower.contains("yes") || lower.contains("deal"))
                    && !(lower.contains("decline") || lower.contains("refuse") || lower.contains("reject"))
                if agrees {
                    outcome = civ.makeTradeDeal(a: ai, b: bi)
                } else {
                    outcome = "\(B.name) declined the trade deal"
                }
            }
            // Never longer than four lines.
            let dialog = AIDialog(aID: A.id, aName: A.name, bID: B.id, bName: B.name, year: year, topic: "Trade agreement", lines: Array(lines.prefix(4)), outcome: outcome)
            self.state.aiDialogs.insert(dialog, at: 0)
            if self.state.aiDialogs.count > 60 { self.state.aiDialogs.removeLast(self.state.aiDialogs.count - 60) }
            if self.aiInFlight.isEmpty { self.state.aiStatus = self.state.aiProvider.isOn ? "Ready · \(self.state.aiModel)" : "Off" }
            self.syncCivilizationUI(force: false)
            self.saveSession()
        }
    }

    private func pushAIRecord(_ r: AIDecisionRecord) {
        state.aiLog.insert(r, at: 0)
        if state.aiLog.count > 24 { state.aiLog.removeLast(state.aiLog.count - 24) }
    }

    /// Builds the system + user prompt describing one nation and asking for its
    /// next decision (research, war attack, peace, town founding).
    private func buildAIRequest(civ: CivilizationSimulation, index idx: Int) -> (system: String, user: String) {
        let n = civ.nations[idx]
        let era = TechTree.eraName(min(max(n.era, 0), TechTree.eras.count - 1))
        func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
        let wars: [String] = civ.activeWars(forNationIndex: idx).compactMap { w in
            let otherIdx = w.attacker == idx ? w.defender : w.attacker
            guard otherIdx >= 0, otherIdx < civ.nations.count else { return nil }
            let assess = civ.warAssessment(for: w)
            let standing = assess.leader.flatMap { $0 >= 0 && $0 < civ.nations.count ? "\(civ.nations[$0].name) leading" : nil } ?? "stalemate"
            return "at war with \(civ.nations[otherIdx].name) (\(standing))"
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
            else { rel = "peace, little trade yet" }
            let mPower = civ.militaryPower(forNationIndex: j)
            neighbourLines.append("- \(m.name): \(rel); military strength \(Int(mPower.rounded())) vs ours \(Int(myPower.rounded())); population \(Int(m.population.rounded())); era \(TechTree.eraName(min(max(m.era, 0), TechTree.eras.count - 1)))")
        }
        if neighbourLines.isEmpty { neighbourLines.append("- (no land neighbours)") }
        let otherNationsList = civ.nations.enumerated().filter { $0.offset != idx && $0.element.isFounded && $0.element.isAlive }.map { $0.element.name }
            .sorted().joined(separator: ", ")
        let currentTech = n.currentTech.flatMap { TechTree.tech($0)?.name } ?? "none"
        let available = TechTree.technologies.filter { civ.techIsAvailable(n, index: $0.index) }.sorted { $0.cost < $1.cost }
        var techLines: [String] = []
        for t in available.prefix(12) {
            let eff = t.effects.summary()
            techLines.append("- \(t.name) (\(TechTree.eraName(t.era)), \(t.category.title), \(Int(t.cost)) RP" + (eff.isEmpty ? ")" : "; \(eff))"))
        }
        if techLines.isEmpty { techLines.append("- (no new technologies available right now)") }
        let a = n.attributes
        let growth = (n.annualGrowth ?? 0)
        let cityLines: [String] = civ.cities.enumerated().compactMap { ci, c in
            guard c.ownerIndex == idx else { return nil }
            let cap = civ.cityCapacity(cityID: c.id)
            let taxPct = Int(((c.taxRate ?? n.effectiveTaxRate) * 100).rounded())
            return "- \(c.name): population \(Int(c.population.rounded())), capacity \(Int(cap.rounded())), crowding \(String(format: "%.2f", c.population / max(cap, 40.0))), happiness \(Int(c.happiness.rounded()))%, crime \(Int(((c.crimeRate ?? 0) * 100).rounded()))%, tax \(taxPct)%"
        }
        let cityText = cityLines.isEmpty ? "- (no cities yet)" : cityLines.joined(separator: "\n")
        let user = """
        It is \(civilYearLabel(elapsedDays: civ.elapsedDayCount)) in the simulation.
        NATION: \(n.name) — \(n.government.displayName), \(era)
        People: population \(Int(n.population.rounded())), growth \(growth >= 0 ? "+" : "")\(String(format: "%.2f", growth * 100))% a year, happiness \(Int(n.happiness.rounded()))%, stability \(Int(n.stability.rounded()))%, food security \(pct(n.foodSecurity)), treasury \(Int(n.treasury.rounded())) gold, GDP \(Int(n.gdp.rounded())) gold/year, tax rate \(Int((n.effectiveTaxRate * 100).rounded()))%
        Ruler attributes (0-100): hard-working \(Int(a.hardWork * 100)), intelligence \(Int(a.intelligence * 100)), strength \(Int(a.strength * 100)), creativity \(Int(a.creativity * 100)), discipline \(Int(a.discipline * 100)), cooperation \(Int(a.cooperation * 100)), aggression \(Int(a.aggression * 100)), fertility \(Int(a.fertility * 100))
        Realm: \(n.territoryCount) regions, \(civ.citiesOwned(by: idx).count) cities, military strength \(Int(myPower.rounded())), standing army \(Int((n.standingArmy ?? 0).rounded())) soldiers (upkeep \(Int((n.standingArmyCost ?? 0).rounded())) gold/day), \(n.researchedCount)/\(TechTree.count) technologies known
        Cities (name, population, allowed capacity, crowding, happiness, crime, current city tax):
        \(cityText)
        Life expectancy now: \(Int((n.lifeExpectancy ?? 0).rounded())) years; health knowledge \(Int(n.bonuses.health.rounded())) (medical research lowers deaths; health spending raises life expectancy and happiness)
        Current policy spending (percent of GDP): military \(String(format: "%.2f", (n.spendingPolicy?.military ?? 0) * 100)), administration \(String(format: "%.2f", (n.spendingPolicy?.administration ?? 0) * 100)), education \(String(format: "%.2f", (n.spendingPolicy?.education ?? 0) * 100)), health \(String(format: "%.2f", (n.spendingPolicy?.health ?? 0) * 100)), culture \(String(format: "%.2f", (n.spendingPolicy?.culture ?? 0) * 100)), law_order \(String(format: "%.2f", (n.spendingPolicy?.lawOrder ?? 0) * 100)), welfare \(String(format: "%.2f", (n.spendingPolicy?.welfare ?? 0) * 100)), science \(String(format: "%.2f", (n.spendingPolicy?.science ?? 0) * 100))
        Government budget (gold/day): income taxes \(Int((n.budget?.taxIncome ?? 0).rounded())) + gold mining \(Int((n.budget?.goldMining ?? 0).rounded())) + resource trade \(Int((n.budget?.resourceTrade ?? 0).rounded())) + manufactured trade \(Int((n.budget?.manufacturingTrade ?? 0).rounded())); expenses city maintenance \(Int((n.budget?.cityMaintenance ?? 0).rounded())) + infrastructure \(Int((n.budget?.infrastructure.total ?? 0).rounded())) (footpaths \(Int((n.budget?.infrastructure.footpaths ?? 0).rounded())), roads \(Int((n.budget?.infrastructure.roads ?? 0).rounded())), water \(Int((n.budget?.infrastructure.waterSupply ?? 0).rounded())), power \(Int((n.budget?.infrastructure.powerPlants ?? 0).rounded()))) + military \(Int((n.budget?.militaryMaintenance ?? 0).rounded())) + administration \(Int((n.budget?.administration ?? 0).rounded())) + education \(Int((n.budget?.education ?? 0).rounded())) + health \(Int((n.budget?.healthCare ?? 0).rounded())) + religion/culture \(Int((n.budget?.religionCulture ?? 0).rounded())) + law/order \(Int((n.budget?.lawOrder ?? 0).rounded())) + welfare \(Int((n.budget?.welfare ?? 0).rounded())) + science \(Int((n.budget?.scienceResearch ?? 0).rounded())); net balance \(Int((n.budget?.netBalance ?? 0).rounded()))/day goes to the treasury
        Farms: \(n.farms ?? 0) built, \(max(0, CivilizationSimulation.farmIdeas(for: n) - (n.farms ?? 0))) farm ideas/plots available; next farm costs \(Int(CivilizationSimulation.farmCost(for: n).rounded())) gold; each farm +8% food and city population capacity (famine risk when food security is low)
        Education: literacy \(Int(((n.literacyRate ?? 0) * 100).rounded()))%, \(n.schools ?? 0) schools, \(n.universities ?? 0) universities; creativity \(Int(a.creativity * 100)), intelligence \(Int(a.intelligence * 100))
        Wars: \(wars.isEmpty ? "at peace" : wars.joined(separator: "; "))
        Land neighbours:
        \(neighbourLines.joined(separator: "\n"))
        Other living nations you may open trade talks with: \(otherNationsList.isEmpty ? "(none)" : otherNationsList)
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
        - "spending": an object choosing how much your government spends on each policy, as a percent of GDP per day (numbers from 0 to 25): {"military": 2.0, "administration": 1.0, "education": 2.0, "health": 1.5, "culture": 0.5, "law_order": 0.8, "welfare": 0.5, "science": 1.0}. You control these freely even if the treasury is not full — running a deficit is allowed (the treasury cannot go below zero). Spending more changes real outcomes: education funds more schools and higher literacy; health/medication raises life expectancy, lowers deaths and raises happiness; law_order reduces crime and raises stability; culture, welfare and health raise happiness; science speeds research; administration improves tax collection and stability; military funds the standing army, its equipment and city defense. Choose what the nation most needs now.
        - "city_taxes": optional object mapping exact city names to that city's own tax rate in percent (3 to 45), e.g. {"Ur":20,"Uruk":8}. Set the proper tax for each city to balance its population: crowded cities can bear higher taxes (which makes people leave and lowers births), while cities with room, low happiness or high crime need lower taxes to attract immigrants and raise births. Omitted cities follow your tax_rate and the realm's balancing policy.
        - "trade": the exact name of one other living nation to open trade talks with, or "none". Your message is sent to that nation's AI ruler, who answers AGREE or DECLINE in one short line; an accepted deal creates or strengthens a trade link (overland on the same landmass, or a sea route when both have shipping range).
        - "reason": one short sentence explaining the decision.
        Reply with a single JSON object and nothing else: {"research":"...","attack":"none","peace":false,"found_city":true,"build_farm":false,"tax_rate":15,"city_taxes":{},"spending":{"military":2.0,"administration":1.0,"education":2.0,"health":1.5,"culture":0.5,"law_order":0.8,"welfare":0.5,"science":1.0},"trade":"none","reason":"..."}
        """
        let system = """
        You are the ruler of one nation in WorldSim, a historical world simulation. Each nation is led independently by its own ruler (other nations may be led by other models), and you pursue the interests of the nation described. You make one decision at a time and reply with a single JSON object and nothing else.

        RULES OF THE WORLD
        - Time passes in years. You are asked for a decision every few years, and your choices take effect immediately.
        - People: a nation's population is the sum of its cities. Births rise with fertility, food security, happiness and room in the cities, but high literacy lowers the birth rate strongly (up to 65 % fewer births at full literacy). Medical research lowers the death rate strongly, while famine, crowding and war raise it. Each city has a population limit raised by its level, health knowledge and administration.
        - Food: every region feeds people according to its location, climate and altitude. Well-watered farmland and river valleys grow crops; deserts farm only along rivers and otherwise rely on herding and fishing; frost lands can farm hardy crops but keep few animals; coastal regions fish. Food security is production divided by need (0.022 food per person per day): above 100% is surplus, below 100% slows births, below 30% causes famine deaths.
        - Education and research: every nation establishes schools and universities according to its population, knowledge and administration. Literacy rises with writing, printing, communication, school and university coverage, and the people's intelligence. Research points come from population size and growth, literacy, the number of universities, creativity (which fuels research even where few can read), intelligence (which strengthens education and scholarship), communication (writing, trade, libraries, printing, schools, media), government, contentment and research technologies. 560 technologies span 14 eras and 10 disciplines (Agriculture, Construction, Metallurgy, Military, Writing & Science, Trade & Economy, Medicine, Transport, Energy & Industry, Culture & Governance), each unlocking bonuses such as farm output, expansion, military power, economy, research, happiness, health, stability, administration, irrigation and communication. A technology needs its prerequisites (the previous tier, and across eras the top tier of the previous era plus one related discipline). Your "research" choice redirects your scholars to any currently available technology; otherwise the cheapest available one is studied automatically.
        - Towns: a nation may found a new town when about a year has passed since the last founding, it has fewer cities than its population supports (capacity 2 + population/500 + government bonus, so each extra 500 people allow another city), the treasury can pay the expedition (the cost depends on the expected population of the new city, how many people it is allowed to hold, the research the nation has conducted and the age — cheap in the Stone Age, very expensive in modern ages), and its mother city (the largest city) holds enough people to spare — settlers are deducted from her. Every city also pays daily maintenance from the treasury; more cities raise maintenance for all of them, and a new small city costs more to maintain than it earns in taxes until its population and production grow enough to cover its upkeep. City site selection follows Civ V-style rules with border-touching placement: a new city must be founded on the nation's border — an unowned frontier cell touching territory the nation already holds — so its border immediately touches the existing realm; it must be at least 2 grid cells from existing cities of its own nation and at least 3 from foreign cities. Cities spread around the whole border in a rounded bubble: compact/concave border sites and less crowded sectors are preferred, and a candidate lying in the same direction from the realm's centroid as existing cities (or far beyond the average city radius) is strongly penalised, so new cities do not stack into a line or stretch into an arm; within that border the best site is chosen by scoring food and production in its workable rings, nearby resources, fresh water, coast and hills. A nation with water transport or seafaring (any shipping level) may also sail from its coastal cities or port to found a new coastal colony city up to its colony range away (12° at River Barges, 24° at Maritime Trade, 48° Compass Routing, 80° Dry Docks, 115° Sextants, 180° Steam Engines); such a colony may be on another continent, far from the capital and not touching the main border at all, and grows its own bubble from its coastal cell. A town is only absorbed into a much larger city (100× its people) after existing for at least 200 years. "found_city" true lets your people found towns when ready; false pauses founding.
        - Farms and taxes: your nation's rulers do not build farms or change taxes on their own while you decide — you must choose "build_farm": true (using a farming idea/plot and `40 + 25 × farms` gold from the treasury; each farm raises food yield and city population capacity by 8 %) and set "tax_rate" (percent of GDP collected into the treasury, 3–45 %). Each city can also have its own tax rate in "city_taxes": taxation has a strong effect on population — a city with higher taxes than its neighbours loses people (emigration) and has fewer births, while a lower-tax city attracts immigrants and grows; use city taxes to balance population between crowded and roomy cities. Cities you omit are assigned the AI's balancing rate based on crowding and happiness.
        - City upkeep, walls, government spending and infrastructure: every city pays daily maintenance from the treasury; more cities raise the upkeep of all cities, and a new small city runs at a loss until its population and production grow. Researched technologies also add daily mandatory infrastructure upkeep for all cities: Trails (footpaths), Road Networks, Paved Highways, Automobiles, High-Speed Rail and Maglev Networks (roads/transport), Aqueducts, Public Health and Reinforced Concrete (water supply), Mudbrick Walls, Stone Masonry, Castles, Star Forts and Reinforced Concrete (city walls that strengthen defense and slow sieges), and Coal Power, Power Grids, Nuclear Fission, Solar Power and Fusion Power (power plants and grid). Every nation also maintains its own standing army (professional soldiers); you decide military spending, and the daily cost per soldier rises with era and research level (spending 50% more while at war). YOU also choose the daily discretionary spending of the government in "spending" (percent of GDP): military (army size, equipment and defense), administration (tax collection and stability), education (number of schools and literacy), health/medication (life expectancy, death rate and happiness), culture/religion (happiness and stability), law_order (crime and stability), welfare (happiness and stability, especially in later eras) and science (research speed). Spending is paid from the treasury and may run a deficit, so choose what the nation most needs; if you omit a category, the AI balancing policy decides it for you. Income comes from taxes on GDP, mined gold, and net resource and manufactured-goods trade; income minus all expenses is the net daily balance added to the treasury.
        - Diplomacy and trade talks: you may name another living nation in "trade" to open talks. Your message is delivered to that nation's own AI ruler, who answers AGREE or DECLINE in one line based on its nation's interests. If it agrees, a trade deal creates or strengthens a trade link (raising GDP and happiness and enabling resource and manufactured-goods trade); if it declines, no deal is made. Conversations are visible to the observer and never exceed four lines.
        - Territory: land is settled slowly by a growing population; a frontier region needs about 42 people living nearby for every region already held there, and only land with food potential is settled. Territory follows population growth.
        - Trade: peaceful neighbouring nations build trade links that raise GDP (up to +7% per full link) and happiness; trade links grow over the years and make war between neighbours very unlikely. War breaks a trade link.
        - War: you alone decide whether to declare war on a land neighbour — no automatic war starts while you rule. You may declare war if you are not already at war with anyone else, the target is a listed land neighbour and neither of you is within a two-year (730-day) peace cooldown after a previous war. Wars can arise from failed trade, disputed borders and resource deposits; weigh your military strength, treasury, food and the target's strength before attacking. Aggression is the main driver of war: a high-aggression ruler (60+) is quick to threaten or attack weaker neighbours and is hard to talk out of war; a low-aggression ruler (below 40) prefers negotiation and trade. Aggressive neighbours may also threaten you with war — your reply (argument, deal or defiance) decides whether it is defused or becomes war. Wars have a front line and standing armies (people still fighting); strength depends on population, ruler strength and discipline, military technology, government, treasury and morale. The stronger side slowly takes frontier regions; a city on the front must be besieged before it falls. Every day of fighting kills soldiers on both sides (faster for the side losing ground) and the fallen are subtracted from the population. Wars end in automatic peace treaties after at least a month (more likely as they drag on), or when one side collapses after losing its last city. "peace": true ends all your current wars at once in a white peace.
        - Collapse: a nation that loses its last city is destroyed and its remaining land passes to the conqueror.

        YOUR OBJECTIVES
        Your overriding goal is the long-term survival, strength and prosperity of your nation:
        1. Keep your people fed, growing and content: protect and raise food security, happiness and stability, and avoid famine, crowding and ruinous war.
        2. Advance knowledge: research the technologies that unlock your era — writing and communication above all, then farming, construction, the military and medicine. Better technology lifts every other limit.
        3. Grow your realm: allow towns to be founded and let your territory expand as your population grows.
        4. Prefer trade and peace when it serves your people. Fight only when you judge war winnable, affordable and advantageous (for example a weaker neighbour, valuable land, or removing a threat), and seek peace when a war turns against you.
        Let your ruler attributes and your people's character (intelligence, fertility, hard work, cooperation, aggression, strength, discipline, creativity) guide your choices. Only choose technologies and nations from the lists given.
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
        if !wanted.isEmpty {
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
        if let found = d.foundCity {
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
        if let tr = d.taxRate {
            let rate = clampd(tr / 100.0, 0.02, 0.45)
            civ.setTaxRate(nationID: nationID, rate: rate)
            parts.append("Tax: set to \(Int((rate * 100).rounded()))%")
        }
        // Per-city taxes: apply model-chosen city rates and the AI balancing
        // policy; higher city taxes push people out, lower taxes pull them in.
        let cityTaxChanges = civ.applyAICityTaxRates(nationID: nationID, overrides: d.cityTaxes ?? [:])
        let citiesOwnedCount = civ.cities.filter { $0.ownerIndex == idx }.count
        if citiesOwnedCount > 0 {
            if let explicit = d.cityTaxes, !explicit.isEmpty {
                parts.append("City taxes: \(explicit.count) chosen, \(citiesOwnedCount) cities balanced")
            } else {
                parts.append("City taxes: set AI balancing rates for \(cityTaxChanges) cities")
            }
        }
        // Policy spending: explicit model rates (percent → share of GDP) merged
        // with the AI need-based proposal for any omitted category.
        let spendOverrides: [String: Double] = (d.spending ?? [:]).mapValues { clampd($0 / 100.0, 0.0, 0.25) }
        if let policy = civ.applyAISpendingPolicy(nationID: nationID, overrides: spendOverrides) {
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

    func speedChanged() {
        renderer.simSpeed = state.speed
        renderer.yearMode = state.timeLapseMode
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
                let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                    guard let self = self, let r = self.renderer else { return }
                    r.stepSimulation(realDt: 0.1)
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
            if w === cityMapWindow {
                // Closing the city map popup must not quit the app.
                cityMapWindow = nil
                state.cityMapCityID = nil
                state.cityMapLayout = nil
                state.cityMapRegion = nil
                planetView?.preferredFramesPerSecond = 60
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
