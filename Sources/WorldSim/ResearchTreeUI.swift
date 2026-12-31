import SwiftUI

// MARK: - Research tree metrics

/// Geometry of the horizontal technology tree: Taxation, the first step of Trade
/// & Economy, stands in a column of its own; after it 14 eras × 4 tiers form 56
/// columns running left (Stone Age) to right (Orbital Age), and the 10
/// disciplines form 10 rows. Every technology is a node at its era/tier column
/// and its discipline's row; prerequisite edges run left → right between nodes.
enum RTMetrics {
    static let nodeW: CGFloat = 118
    static let nodeH: CGFloat = 40
    static let pitchX: CGFloat = 140
    static let pitchY: CGFloat = 56
    static let headerH: CGFloat = 26
    static let padLeft: CGFloat = 14
    static let padTop: CGFloat = 4
    static let columns = 1 + TechTree.eras.count * TechTree.tiersPerCategory   // 57
    static let rows = TechCategory.allCases.count                          // 10
    /// Width of the fixed discipline-label column and of the visible tree viewport.
    static let labelColumnW: CGFloat = 104
    static let viewportW: CGFloat = 1220 - 40 - labelColumnW

    static var contentW: CGFloat { padLeft * 2 + CGFloat(columns) * pitchX - (pitchX - nodeW) }
    static var contentH: CGFloat { padTop + headerH + CGFloat(rows) * pitchY + 2 }
    static var maxScroll: CGFloat { max(0, contentW - viewportW) }

    static func col(of tech: Technology) -> Int { tech.index == TechTree.taxation ? 0 : 1 + tech.era * TechTree.tiersPerCategory + tech.tier }
    static func firstCol(era: Int) -> Int { era == 0 ? 0 : 1 + era * TechTree.tiersPerCategory }
    static func lastCol(era: Int) -> Int { (era + 1) * TechTree.tiersPerCategory }
    static func nodeX(col: Int) -> CGFloat { padLeft + CGFloat(col) * pitchX }
    static func nodeY(row: Int) -> CGFloat { padTop + headerH + CGFloat(row) * pitchY }
    static func rect(of tech: Technology) -> CGRect {
        CGRect(x: nodeX(col: col(of: tech)), y: nodeY(row: tech.category.rawValue), width: nodeW, height: nodeH)
    }
    static func eraCenterX(_ era: Int) -> CGFloat {
        let first = nodeX(col: firstCol(era: era))
        let last = nodeX(col: lastCol(era: era)) + nodeW
        return (first + last) / 2
    }
    /// Horizontal scroll offset that centres a column in the viewport.
    static func scrollX(toCentreColumn col: Int) -> CGFloat {
        let centre = nodeX(col: col) + nodeW / 2
        return min(max(0, centre - viewportW / 2), maxScroll)
    }
}

enum ResearchNodeState {
    case known, current, available, granted, locked
}

enum ResearchPalette {
    /// One accent colour per discipline (rows of the tree).
    static let category: [Color] = [
        Color(red: 0.45, green: 0.92, blue: 0.68),   // Agriculture
        Color(red: 1.00, green: 0.72, blue: 0.38),   // Construction
        Color(red: 0.72, green: 0.77, blue: 0.87),   // Metallurgy
        Color(red: 1.00, green: 0.48, blue: 0.48),   // Military
        Color(red: 0.39, green: 0.86, blue: 1.00),   // Writing & Science
        Color(red: 0.98, green: 0.84, blue: 0.40),   // Trade & Economy
        Color(red: 0.76, green: 0.62, blue: 1.00),   // Medicine
        Color(red: 0.36, green: 0.72, blue: 1.00),   // Transport
        Color(red: 1.00, green: 0.60, blue: 0.30),   // Energy & Industry
        Color(red: 0.66, green: 0.56, blue: 0.96)    // Culture & Governance
    ]

    static func state(_ tech: Technology, nation: Nation) -> ResearchNodeState {
        if tech.index < nation.researched.count && nation.researched[tech.index] { return .known }
        if nation.gifted?.contains(tech.index) ?? false { return .granted }
        if nation.currentTech == tech.index { return .current }
        if TechTree.isReady(tech, for: nation) { return .available }
        return .locked
    }

    static func accent(_ state: ResearchNodeState) -> Color {
        switch state {
        case .known: return Theme.green
        case .current: return Theme.amber
        case .available: return Theme.cyan
        case .granted: return Theme.ar
        case .locked: return Theme.faint
        }
    }

    static func fill(_ state: ResearchNodeState) -> Color {
        switch state {
        case .known: return Theme.green.opacity(0.13)
        case .current: return Theme.amber.opacity(0.18)
        case .available: return Theme.cyan.opacity(0.085)
        case .granted: return Theme.ar.opacity(0.14)
        case .locked: return Color.white.opacity(0.032)
        }
    }

    static func border(_ state: ResearchNodeState) -> Color {
        switch state {
        case .known: return Theme.green.opacity(0.50)
        case .current: return Theme.amber.opacity(0.85)
        case .available: return Theme.cyan.opacity(0.36)
        case .granted: return Theme.ar.opacity(0.75)
        case .locked: return Color.white.opacity(0.065)
        }
    }

    static func title(_ state: ResearchNodeState) -> Color {
        switch state {
        case .known: return Theme.green.opacity(0.95)
        case .current, .available, .granted: return Theme.text
        case .locked: return Theme.dim.opacity(0.72)
        }
    }

    static func icon(_ state: ResearchNodeState) -> String {
        switch state {
        case .known: return "checkmark.circle.fill"
        case .current: return "hourglass"
        case .available: return "circle"
        case .granted: return "gift.fill"
        case .locked: return "lock.fill"
        }
    }
}

// MARK: - One technology node

struct ResearchTreeNodeView: View {
    let nation: Nation
    let tech: Technology
    let state: ResearchNodeState
    let focused: Bool
    let dimmed: Bool
    let action: () -> Void
    let doubleAction: () -> Void
    let onHover: (Bool) -> Void

    var body: some View {
        let accent = ResearchPalette.accent(state)
        let catColor = ResearchPalette.category[tech.category.rawValue]
        VStack(alignment: .leading, spacing: 1) {
                Text(tech.name)
                    .font(.system(size: 8.4, weight: state == .known || state == .current ? .bold : .semibold, design: .rounded))
                    .foregroundColor(ResearchPalette.title(state))
                    .lineLimit(2)
                    .minimumScaleFactor(0.68)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                HStack(spacing: 3) {
                    Image(systemName: ResearchPalette.icon(state))
                        .font(.system(size: 7, weight: .bold))
                        .foregroundColor(accent)
                    Text("\(Int(tech.cost)) RP")
                        .font(.system(size: 7.3, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Theme.faint)
                    Spacer(minLength: 0)
                    if state == .current {
                        let inv = nation.currentTech.map { Double(nation.invested[$0]) } ?? 0
                        Text("\(Int(min(1, inv / max(tech.cost, 0.01)) * 100))%")
                            .font(.system(size: 7.3, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(Theme.amber)
                    } else if state == .known {
                        Text("KNOWN")
                            .font(.system(size: 6.6, weight: .heavy, design: .rounded))
                            .tracking(0.4)
                            .foregroundColor(Theme.green)
                    } else if state == .granted {
                        Text("GRANTED")
                            .font(.system(size: 6.6, weight: .heavy, design: .rounded))
                            .tracking(0.4)
                            .foregroundColor(Theme.ar)
                    }
                }
            }
            .padding(.leading, 8)
            .padding(.trailing, 5)
            .padding(.vertical, 3)
            .frame(width: RTMetrics.nodeW, height: RTMetrics.nodeH, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(ResearchPalette.fill(state)))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(focused ? Theme.cyan.opacity(0.95) : ResearchPalette.border(state), lineWidth: focused ? 1.6 : 0.8))
            .overlay(alignment: .leading) {
                UnevenRoundedRectangle(topLeadingRadius: 7, bottomLeadingRadius: 7, bottomTrailingRadius: 0, topTrailingRadius: 0)
                    .fill(catColor.opacity(state == .locked ? 0.30 : 0.85))
                    .frame(width: 3.2)
            }
            .opacity(dimmed ? 0.24 : 1.0)
            .contentShape(Rectangle())
            .gesture(
                TapGesture(count: 2).onEnded { doubleAction() }
                    .exclusively(before: TapGesture(count: 1).onEnded { action() })
            )
        .onHover(perform: onHover)
        .help(tooltip)
    }

    private var tooltip: String {
        var parts: [String] = ["\(tech.name) — \(TechTree.eraName(tech.era)) · \(tech.category.title) · cost \(Int(tech.cost)) RP"]
        switch state {
        case .known: parts.append("Known")
        case .current: parts.append("Currently being researched")
        case .available: parts.append("Available — click to direct scholars here")
        case .granted: parts.append("Granted for free — unlocks once its prerequisites are known")
        case .locked: parts.append(tech.needsCities > (nation.cityTally ?? 0) ? "Locked — a nation of one city is not managed as a state yet; it needs a second city first" : "Locked — research its prerequisites first")
        }
        if !tech.prereqs.isEmpty {
            let names = tech.prereqs.compactMap { TechTree.tech($0)?.name }
            parts.append("Requires: " + names.joined(separator: ", "))
        }
        if let o = tech.opens { parts.append(o) }
        let eff = tech.effects.summary()
        if !eff.isEmpty { parts.append(eff) }
        if state != .known { parts.append("Double-click to gift it to the nation with every technology it rests on") }
        parts.append("Right-click for more actions")
        return parts.joined(separator: "\n")
    }
}

// MARK: - The tree dialog (Civ-style horizontal tree)

struct ResearchTreeDialog: View {
    @EnvironmentObject var app: AppState

    private var nationIndex: Int? {
        guard let id = app.researchNationID else { return nil }
        return app.nations.firstIndex { $0.id == id }
    }

    private func firstSearchMatch(_ query: String) -> Int? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return nil }
        for t in TechTree.technologies {
            let hay = (t.name + " " + t.category.title + " " + TechTree.eraName(t.era)).lowercased()
            if hay.contains(q) { return t.index }
        }
        return nil
    }

    /// Smoothly slides the tree horizontally so a column sits in the middle.
    private func slide(toColumn col: Int, animated: Bool = true) {
        let target = Double(RTMetrics.scrollX(toCentreColumn: col))
        if animated {
            withAnimation(.easeInOut(duration: 0.38)) { app.researchScrollX = target }
        } else {
            app.researchScrollX = target
        }
    }

    private func slide(toTech index: Int, animated: Bool = true) {
        guard index >= 0, index < TechTree.count else { return }
        slide(toColumn: RTMetrics.col(of: TechTree.technologies[index]), animated: animated)
    }

    /// A good technology to focus when jumping to an era: the cheapest available
    /// one there, otherwise the current project or the latest known technology.
    private func eraJumpIndex(_ era: Int, nation: Nation) -> Int {
        let inEra = TechTree.technologies.filter { $0.era == era }
        let available = inEra.filter { ResearchPalette.state($0, nation: nation) == .available }.sorted { $0.cost < $1.cost }
        if let a = available.first { return a.index }
        if let cur = nation.currentTech, cur >= 0, cur < TechTree.count, TechTree.technologies[cur].era == era { return cur }
        if let known = inEra.last(where: { $0.index != TechTree.taxation && $0.index < nation.researched.count && nation.researched[$0.index] }) { return known.index }
        return inEra.first?.index ?? 0
    }

    var body: some View {
        if let idx = nationIndex {
            let nation = app.nations[idx]
            let currentTech: Technology? = nation.currentTech.flatMap { TechTree.tech($0) }
            let currentInvested = nation.currentTech.map { Double(nation.invested[$0]) } ?? 0
            let currentFrac = currentTech.map { min(1, currentInvested / max($0.cost, 0.01)) } ?? 0
            let q = app.researchSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let matchedIndices: Set<Int>? = q.isEmpty ? nil : Set(TechTree.technologies.filter {
                ($0.name + " " + $0.category.title + " " + TechTree.eraName($0.era)).lowercased().contains(q)
            }.map { $0.index })
            let focusIndex = app.researchFocusIndex
            let hoverIndex = app.researchHoverIndex
            let shownIndex = hoverIndex ?? focusIndex ?? nation.currentTech
            let shownTech = shownIndex.flatMap { TechTree.tech($0) }
            let focusEra = (hoverIndex ?? focusIndex).map { TechTree.technologies[$0].era }
            let scrollX = CGFloat(min(max(0, app.researchScrollX), Double(RTMetrics.maxScroll)))
            // Only the nodes visible in the viewport are rendered/hit-tested.
            let firstVisibleCol = max(0, Int(floor((scrollX - RTMetrics.nodeW - RTMetrics.pitchX) / RTMetrics.pitchX)))
            let lastVisibleCol = min(RTMetrics.columns - 1, Int(ceil((scrollX + RTMetrics.viewportW) / RTMetrics.pitchX)) + 1)
            let visibleTechs = TechTree.technologies.filter {
                let c = RTMetrics.col(of: $0)
                return c >= firstVisibleCol && c <= lastVisibleCol
            }

            ModalCard(width: 1220, height: 808) {
                VStack(alignment: .leading, spacing: 0) {
                    // Header.
                    HStack(spacing: 8) {
                        SectionTitle(text: "RESEARCH TREE")
                        Circle().fill(nation.color.uiColor).frame(width: 9, height: 9)
                        Text(nation.name)
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundColor(Theme.text)
                        TinyChip(text: TechTree.eraName(min(max(nation.era, 0), TechTree.eras.count - 1)), color: Theme.cyan)
                        Spacer(minLength: 0)
                        Text("\(nation.researchedCount) / \(TechTree.count) technologies")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(Theme.dim)
                        ModalCloseButton { app.closeModal() }
                    }

                    // Current research strip.
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("CURRENT RESEARCH")
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .tracking(1.2)
                                .foregroundColor(Theme.faint)
                            HStack(spacing: 6) {
                                Text(currentTech?.name ?? "None — pick an available technology in the tree below")
                                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                    .foregroundColor(currentTech != nil ? Theme.amber : Theme.dim)
                                    .lineLimit(1)
                                if let t = currentTech {
                                    Text("\(String(format: "%.1f", currentInvested)) / \(Int(t.cost)) RP · +\(formatResearchRate(nation.researchPerDay ?? 0)) RP/day" + leadNote(t))
                                        .font(.system(size: 9.6, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundColor(Theme.dim)
                                }
                            }
                            CivProgressBar(fraction: currentFrac, color: Theme.amber, height: 4)
                                .frame(maxWidth: 420)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("HOW IT WORKS")
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .tracking(1.2)
                                .foregroundColor(Theme.faint)
                            Text("Time runs left to right through 14 eras; each row is one discipline. Lines join every technology to the prerequisites it needs. Click any node once to select it to research first and slide along the tree to it; double-click any node to give it to this nation for free together with every technology it rests on; right-click for more actions. Known technologies are green, your current project amber, available ones cyan, granted ones violet.")
                                .font(.system(size: 8.6, weight: .medium))
                                .foregroundColor(Theme.faint)
                                .lineSpacing(1.1)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(width: 430, alignment: .leading)
                    }
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.045)))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.065), lineWidth: 0.8))
                    .padding(.top, 8)

                    // Search + era jump chips.
                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Theme.faint)
                            TextField("Search 561 technologies…", text: $app.researchSearch)
                                .civField()
                        }
                        .frame(width: 215)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 4) {
                                ForEach(0..<TechTree.eras.count, id: \.self) { era in
                                    eraChip(title: TechTree.eras[era], era: era, active: focusEra == era) {
                                        let target = eraJumpIndex(era, nation: nation)
                                        app.researchFocusIndex = target
                                        slide(toTech: target)
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .padding(.top, 7)

                    // The horizontal tree.
                    HStack(alignment: .top, spacing: 0) {
                        // Fixed discipline labels on the left.
                        ZStack(alignment: .topLeading) {
                            ForEach(TechCategory.allCases, id: \.self) { cat in
                                HStack(spacing: 4) {
                                    Circle().fill(ResearchPalette.category[cat.rawValue]).frame(width: 6, height: 6)
                                    Text(cat.title.uppercased())
                                        .font(.system(size: 7.8, weight: .heavy, design: .rounded))
                                        .tracking(0.5)
                                        .foregroundColor(Theme.dim)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.58)
                                }
                                .frame(width: RTMetrics.labelColumnW - 2, alignment: .leading)
                                .position(x: (RTMetrics.labelColumnW - 2) / 2, y: RTMetrics.nodeY(row: cat.rawValue) + RTMetrics.nodeH / 2)
                            }
                        }
                        .frame(width: RTMetrics.labelColumnW, height: RTMetrics.contentH)

                        // Clipped horizontal viewport: the canvas (era bands, labels
                        // and dependency edges) and the visible nodes slide left as
                        // the scroll offset grows.
                        ZStack(alignment: .topLeading) {
                            Canvas { context, size in
                                drawTreeBackground(&context, size: size)
                                drawEdges(&context, nation: nation, focus: focusIndex, hover: hoverIndex)
                            }
                            .frame(width: RTMetrics.contentW, height: RTMetrics.contentH)
                            .offset(x: -scrollX)
                            .allowsHitTesting(false)

                            ForEach(visibleTechs, id: \.index) { tech in
                                let state = ResearchPalette.state(tech, nation: nation)
                                let isFocused = focusIndex == tech.index
                                let isMatch = matchedIndices?.contains(tech.index) ?? false
                                let dim = (matchedIndices != nil && !isMatch)
                                let r = RTMetrics.rect(of: tech)
                                ResearchTreeNodeView(
                                    nation: nation,
                                    tech: tech,
                                    state: state,
                                    focused: isFocused,
                                    dimmed: dim,
                                    action: {
                                        app.researchFocusIndex = tech.index
                                        app.selectResearch(tech.index)
                                        slide(toColumn: RTMetrics.col(of: tech))
                                    },
                                    doubleAction: {
                                        guard state != .known else { return }
                                        app.giftTechnologyChain(to: nation.id, techIndex: tech.index)
                                        app.researchFocusIndex = tech.index
                                    },
                                    onHover: { inside in
                                        if inside { app.researchHoverIndex = tech.index }
                                        else if app.researchHoverIndex == tech.index { app.researchHoverIndex = nil }
                                    }
                                )
                                .frame(width: RTMetrics.nodeW, height: RTMetrics.nodeH)
                                .position(x: r.midX - scrollX, y: r.midY)
                                .contextMenu {
                                    Button("Set as Current Research") {
                                        app.researchFocusIndex = tech.index
                                        app.selectResearch(tech.index)
                                        slide(toColumn: RTMetrics.col(of: tech))
                                    }
                                    .disabled(state == .known || state == .current)
                                    Button(state == .known ? "Already Known" : (state == .granted ? "Already Granted" : "Gift Research to \(nation.name)")) {
                                        app.giftTechnology(to: nation.id, techIndex: tech.index)
                                        app.researchFocusIndex = tech.index
                                    }
                                    .disabled(state == .known || state == .granted)
                                }
                            }
                        }
                        .frame(width: RTMetrics.viewportW, height: RTMetrics.contentH, alignment: .topLeading)
                        .clipped()
                    }
                    .frame(height: RTMetrics.contentH)
                    .padding(.top, 7)

                    // Draggable horizontal scrollbar for the tree.
                    GeometryReader { geo in
                        let track = max(geo.size.width, 1)
                        let thumbW = max(36, track * RTMetrics.viewportW / RTMetrics.contentW)
                        let frac = RTMetrics.maxScroll > 0 ? scrollX / RTMetrics.maxScroll : 0
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.07)).frame(height: 5)
                            Capsule().fill(Color.white.opacity(0.30)).frame(width: thumbW, height: 5)
                                .offset(x: frac * (track - thumbW))
                        }
                        .frame(width: track, height: 10)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                            let usable = max(track - thumbW, 1)
                            let p = min(max(0, (value.location.x - thumbW / 2) / usable), 1)
                            app.researchScrollX = Double(p * RTMetrics.maxScroll)
                        })
                    }
                    .frame(width: RTMetrics.viewportW, height: 10)
                    .padding(.leading, RTMetrics.labelColumnW)
                    .padding(.top, 4)

                    // Legend + focused technology summary / notice.
                    HStack(spacing: 10) {
                        legendDot(Theme.cyan, "Available")
                        legendDot(Theme.amber, "Researching")
                        legendDot(Theme.green, "Known")
                        legendDot(Theme.ar, "Granted")
                        legendDot(Theme.faint, "Locked")
                        Spacer(minLength: 8)
                        if let notice = app.researchNotice {
                            Text(notice)
                                .font(.system(size: 8.8, weight: .semibold, design: .rounded))
                                .foregroundColor(notice.hasPrefix("Requires") ? Theme.coral : Theme.dim)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        } else if let t = shownTech {
                            Text("\(t.name) — \(TechTree.eraName(t.era)) · \(t.category.title) · \(Int(t.cost)) RP" + focusDetail(t))
                                .font(.system(size: 8.8, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.dim)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    .padding(.top, 7)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .onAppear {
                    let start = nation.currentTech
                        ?? TechTree.technologies.last(where: { $0.index != TechTree.taxation && $0.index < nation.researched.count && nation.researched[$0.index] })?.index
                        ?? TechTree.startingTechIndices.first
                    app.researchFocusIndex = start
                    if let s = start { slide(toTech: s, animated: false) }
                }
                .onChange(of: app.researchSearch) { _, newValue in
                    guard let m = firstSearchMatch(newValue) else { return }
                    app.researchFocusIndex = m
                    slide(toTech: m)
                }
                .onChange(of: nation.currentTech) { _, newTech in
                    guard let nt = newTech else { return }
                    app.researchFocusIndex = nt
                    slide(toTech: nt)
                }
            }
        }
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label).font(.system(size: 8.4, weight: .semibold, design: .rounded)).foregroundColor(Theme.faint)
        }
    }

    /// Says how much a project is held back for being ahead of its time.
    private func leadNote(_ t: Technology) -> String {
        let slowdown = TechTree.leadSlowdown(for: t, year: app.civilDays / 365.2425 - 3000.0)
        return slowdown < 1.5 ? "" : " · ahead of its time, \(Int(slowdown.rounded()))× slower"
    }

    private func focusDetail(_ t: Technology) -> String {
        var parts: [String] = []
        if let o = t.opens { parts.append(o.lowercased()) }
        let eff = t.effects.summary()
        if !eff.isEmpty { parts.append(eff) }
        if t.needsCities > 0 { parts.append("needs \(t.needsCities) cities") }
        if !t.prereqs.isEmpty {
            let names = t.prereqs.compactMap { TechTree.tech($0)?.name }
            parts.append("needs " + names.joined(separator: " + "))
        }
        return parts.isEmpty ? "" : " · " + parts.joined(separator: " · ")
    }

    private func eraChip(title: String, era: Int, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(active ? Color(red: 0.03, green: 0.09, blue: 0.14) : Theme.dim)
                .padding(.horizontal, 8)
                .frame(height: 23)
                .background(Capsule().fill(active ? AnyShapeStyle(LinearGradient(colors: [Theme.cyan, Theme.blue], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.white.opacity(0.06))))
                .overlay(Capsule().strokeBorder(Color.white.opacity(active ? 0.25 : 0.06), lineWidth: 0.7))
        }
        .buttonStyle(.plain)
    }

    // MARK: Canvas drawing

    /// Alternating era bands, era names above the four tier columns and light
    /// column separators.
    private func drawTreeBackground(_ ctx: inout GraphicsContext, size: CGSize) {
        for era in 0..<TechTree.eras.count {
            let x0 = RTMetrics.nodeX(col: RTMetrics.firstCol(era: era)) - 7
            let x1 = RTMetrics.nodeX(col: RTMetrics.lastCol(era: era)) + RTMetrics.nodeW + 7
            let rect = CGRect(x: x0, y: RTMetrics.padTop - 2, width: x1 - x0, height: size.height - RTMetrics.padTop - 2)
            let band = RoundedRectangle(cornerRadius: 10, style: .continuous).path(in: rect)
            ctx.fill(band, with: .color(Color.white.opacity(era % 2 == 0 ? 0.028 : 0.012)))
            let label = Text(TechTree.eras[era].uppercased())
                .font(.system(size: 9.4, weight: .heavy, design: .rounded))
                .foregroundColor(Theme.cyan.opacity(0.88))
            ctx.draw(label, at: CGPoint(x: RTMetrics.eraCenterX(era), y: RTMetrics.padTop + RTMetrics.headerH / 2), anchor: .center)
            if era > 0 {
                var line = Path()
                line.move(to: CGPoint(x: x0, y: RTMetrics.padTop + 2))
                line.addLine(to: CGPoint(x: x0, y: size.height - 6))
                ctx.stroke(line, with: .color(Color.white.opacity(0.06)), lineWidth: 1)
            }
        }
    }

    /// All prerequisite edges, drawn as smooth left-to-right curves. The edges
    /// touching the focused (or hovered) technology are highlighted so its path
    /// through the tree is easy to follow.
    private func drawEdges(_ ctx: inout GraphicsContext, nation: Nation, focus: Int?, hover: Int?) {
        let hot = hover ?? focus
        var edges: [(from: Technology, to: Technology, state: ResearchNodeState, hot: Bool)] = []
        for tech in TechTree.technologies {
            let state = ResearchPalette.state(tech, nation: nation)
            for p in tech.prereqs {
                guard let pt = TechTree.tech(p) else { continue }
                edges.append((pt, tech, state, hot == tech.index || hot == p))
            }
        }
        for e in edges where !e.hot {
            strokeEdge(&ctx, e.from, e.to, color: edgeColor(e.state), width: 1.1)
        }
        for e in edges where e.hot {
            strokeEdge(&ctx, e.from, e.to, color: Theme.cyan.opacity(0.85), width: 1.9)
        }
    }

    private func edgeColor(_ state: ResearchNodeState) -> Color {
        switch state {
        case .known: return Theme.green.opacity(0.42)
        case .current: return Theme.amber.opacity(0.62)
        case .available: return Theme.cyan.opacity(0.34)
        case .granted: return Theme.ar.opacity(0.42)
        case .locked: return Color.white.opacity(0.095)
        }
    }

    private func strokeEdge(_ ctx: inout GraphicsContext, _ from: Technology, _ to: Technology, color: Color, width: CGFloat) {
        let a = RTMetrics.rect(of: from)
        let b = RTMetrics.rect(of: to)
        let start = CGPoint(x: a.maxX, y: a.midY)
        let end = CGPoint(x: b.minX, y: b.midY)
        var path = Path()
        path.move(to: start)
        if abs(start.y - end.y) < 0.5 {
            let midX = (start.x + end.x) / 2
            path.addLine(to: CGPoint(x: midX, y: start.y))
            path.addLine(to: CGPoint(x: midX, y: end.y))
            path.addLine(to: end)
        } else {
            let dx = end.x - start.x
            let c1 = CGPoint(x: start.x + dx * 0.45, y: start.y)
            let c2 = CGPoint(x: end.x - dx * 0.45, y: end.y)
            path.addCurve(to: end, control1: c1, control2: c2)
        }
        ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        let dotRect = CGRect(x: end.x - 1.6, y: end.y - 1.6, width: 3.2, height: 3.2)
        ctx.fill(Path(ellipseIn: dotRect), with: .color(color))
    }
}
