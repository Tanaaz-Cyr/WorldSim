import SwiftUI

extension NationColor {
    var uiColor: Color { Color(red: Double(r), green: Double(g), blue: Double(b)) }
}

/// Compact display for research output (RP per day) across several orders of magnitude.
func formatResearchRate(_ v: Double) -> String {
    if v >= 100 { return String(format: "%.0f", v) }
    if v >= 10 { return String(format: "%.1f", v) }
    if v >= 1 { return String(format: "%.2f", v) }
    if v >= 0.1 { return String(format: "%.3f", v) }
    return String(format: "%.4f", v)
}

/// Signed annual population change, e.g. "+0.60 %/yr".
func formatAnnualGrowth(_ g: Double) -> String {
    String(format: "%+.2f %%/yr", g * 100.0)
}

/// Suffix showing an AI-chosen policy share of GDP, e.g. " · 2.0% GDP".
func spendingShareSuffix(_ share: Double?) -> String {
    guard let share = share else { return "" }
    return String(format: " · %.1f%% GDP", share * 100.0)
}

/// Compact military count, keeping one decimal for small squad/vehicle counts.
func formatMilitaryCount(_ v: Double) -> String {
    if v >= 100 { return formatCompactNumber(v) }
    if v >= 10 { return String(format: "%.0f", v) }
    return String(format: "%.1f", v)
}

/// Signed gold flow per day, e.g. "+54.2", "−12.0", "+1.25k".
func formatGoldPerDay(_ v: Double) -> String {
    let a = abs(v)
    let body: String
    if a >= 1000 { body = formatCompactNumber(a) }
    else if a >= 100 { body = String(format: "%.0f", a) }
    else { body = String(format: "%.1f", a) }
    return (v < 0 ? "−" : "+") + body
}

/// One line of a government or city budget: income is signed, expenses are
/// shown as a deduction.
func budgetLine(_ label: String, value: Double, expense: Bool) -> some View {
    let v = expense ? -abs(value) : value
    let col: Color = expense ? Theme.coral : (value >= 0 ? Theme.green : Theme.coral)
    return HStack(spacing: 6) {
        Text(label)
            .font(.system(size: 10.2, weight: .semibold, design: .rounded))
            .foregroundColor(Theme.dim)
        Spacer(minLength: 0)
        Text("\(formatGoldPerDay(v))/day")
            .font(.system(size: 10.4, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundColor(col)
    }
}

// MARK: - Shared small views

struct CivFieldModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundColor(Theme.text)
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.8))
    }
}

extension View {
    func civField() -> some View { modifier(CivFieldModifier()) }
}

struct ModalCloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Theme.dim)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.white.opacity(0.07)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.11), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .help("Close (Esc)")
    }
}

struct CivStatTile: View {
    let label: String
    let value: String
    var sub: String? = nil
    var tint: Color = Theme.text

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 8, weight: .bold, design: .rounded))
                .tracking(1.1)
                .foregroundColor(Theme.faint)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 15.5, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundColor(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let sub = sub {
                Text(sub)
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundColor(Theme.faint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
    }
}

struct CivProgressBar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 5
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(LinearGradient(colors: [color.opacity(0.65), color], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, geo.size.width * CGFloat(clampd(fraction, 0, 1))))
            }
        }
        .frame(height: height)
    }
}

struct ModalCard<Content: View>: View {
    let width: CGFloat
    let height: CGFloat
    @ViewBuilder var content: () -> Content
    var body: some View {
        content()
            .padding(20)
            .frame(width: width, height: height, alignment: .topLeading)
            .background(
                ZStack {
                    VisualEffectBackground(material: .hudWindow)
                    Theme.panelTint.opacity(0.86)
                    LinearGradient(colors: [Color.white.opacity(0.07), Color.white.opacity(0.01)], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.24), Color.white.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            )
    }
}

// MARK: - Modal host

struct ModalOverlayView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        ZStack {
            Color.black.opacity(0.56)
            if app.showAIProgressDialog && !app.aiProgress.isEmpty {
                AIProgressDialog()
            } else if app.draftNationID != nil, app.nationDraft != nil {
                NationDraftDialog()
            } else if app.grantNationID != nil {
                GrantTechnologyDialog()
            } else if app.researchNationID != nil {
                ResearchTreeDialog()
            } else if app.warDetailsID != nil {
                WarDetailsDialog()
            } else if let rec = app.warRecordDetail {
                WarRecordDetailDialog(record: rec)
            } else if let nid = app.nearWarDetailID, let rec = app.nearWarRecords.first(where: { $0.id == nid }) {
                NearWarDetailDialog(record: rec)
            } else if let rid = app.resourceDetailsID {
                ResourceDetailsDialog(depositID: rid)
            } else if let did = app.dialogDetailID {
                AIDialogDetailDialog(dialogID: did)
            } else if let did = app.decisionDetailID {
                AIDecisionDetailDialog(decisionID: did)
            } else if let mid = app.manufacturingNationID {
                ManufacturingDialog(nationID: mid)
            } else if app.showNationComparison {
                NationComparisonDialog()
            } else if app.showRegionYearSummary, let summary = app.regionYearSummary {
                RegionYearDialog(summary: summary)
            } else if app.detailsNationID != nil {
                NationDetailsDialog()
                if app.choosingNationLeader, let n = app.nations.first(where: { $0.id == app.detailsNationID }) {
                    LeaderChooser(place: n.name, leader: n.leader, candidates: n.leaderCandidates ?? [], day: app.civilDays, pick: { app.selectNationLeader(nationID: n.id, candidateID: $0.id); app.choosingNationLeader = false }, close: { app.choosingNationLeader = false })
                }
            } else if let cid = app.cityDetailsID {
                CityDetailsDialog(cityID: cid)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Nations tab content

/// Compact quantity formatter for resource amounts (units/day or gold/day).
func formatResourceQty(_ value: Double) -> String {
    let v = abs(value)
    if v >= 1_000_000 { return String(format: "%.2fM", value / 1_000_000) }
    if v >= 10_000 { return String(format: "%.1fk", value / 1_000) }
    if v >= 100 { return String(format: "%.0f", value) }
    if v >= 10 { return String(format: "%.1f", value) }
    if v >= 1 { return String(format: "%.2f", value) }
    if v < 0.005 { return "0" }
    return String(format: "%.3f", value)
}

struct NationsContent: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if app.nations.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "flag.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Theme.amber.opacity(0.8))
                    Text("No nations yet. Create a random nation, select it, then click the globe to found it at 3000 BC.")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(Theme.faint)
                        .multilineTextAlignment(.center)
                        .lineSpacing(1)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                HStack(spacing: 6) {
                    Text("\(app.nations.filter { $0.isFounded }.count) nations on the map")
                        .font(.system(size: 9.0, weight: .semibold, design: .rounded))
                        .foregroundColor(Theme.faint)
                    Spacer(minLength: 0)
                    Button(action: { app.openNationComparison() }) {
                        HStack(spacing: 4) {
                            Image(systemName: "chart.bar.xaxis")
                                .font(.system(size: 9, weight: .bold))
                            Text("Compare")
                        }
                    }
                    .buttonStyle(GhostButtonStyle(height: 24))
                    .help("Compare every nation across all metrics, sorted best to worst")
                }
                .padding(.bottom, 4)

                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(app.nations.enumerated()), id: \.element.id) { idx, nation in
                            NationRow(index: idx, nation: nation, selected: app.selectedNationID == nation.id)
                        }
                    }
                    .padding(.vertical, 1)
                }
                .frame(maxHeight: .infinity)
            }

            if let draft = app.selectedDraftNation {
                Text("Homeland: click anywhere on the globe to open the nation setup dialog for \(draft.name).")
                    .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                    .foregroundColor(Theme.cyan)
                    .lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 5)
                    .padding(.bottom, 5)
            } else if let sel = app.selectedNation, sel.isFounded && !sel.isAlive {
                Text("\(sel.name) has fallen. Its lands and cities were absorbed by its conquerors.")
                    .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                    .foregroundColor(Theme.coral)
                    .lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 5)
                    .padding(.bottom, 5)
            }

            HStack(spacing: 5) {
                Button(action: { app.createRandomNation() }) {
                    HStack(spacing: 4) {
                        Image(systemName: "dice.fill").font(.system(size: 10, weight: .bold))
                        Text("Random Nation")
                    }
                }
                .buttonStyle(ProminentButtonStyle(
                    colors: [Color(red: 0.40, green: 0.78, blue: 1.0), Color(red: 0.38, green: 0.48, blue: 0.95)],
                    height: 28, radius: 8, disabled: app.isGenerating, fontSize: 10.5
                ))
                .disabled(app.isGenerating)
                .frame(maxWidth: .infinity)
                .help("Add a new unplaced nation with a random name, colour, government and people")

                if let sel = app.selectedNation, sel.isFounded {
                    Button(action: { app.openNationDetails(sel.id) }) {
                        Text("Details").lineLimit(1).fixedSize()
                    }
                    .buttonStyle(GhostButtonStyle(height: 28))
                    .frame(width: 66)
                    .help("Open the full nation sheet")
                    Button("Research") { app.openResearch(sel.id) }
                        .buttonStyle(ProminentButtonStyle(
                            colors: [Color(red: 1.0, green: 0.78, blue: 0.40), Color(red: 1.0, green: 0.52, blue: 0.32)],
                            height: 28, radius: 8, disabled: !sel.isAlive, fontSize: 10.5
                        ))
                        .disabled(!sel.isAlive)
                        .frame(width: 72)
                        .help("Open the 561-technology research tree")
                }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct NationRow: View {
    @EnvironmentObject var app: AppState
    let index: Int
    let nation: Nation
    let selected: Bool

    private var atWar: Bool {
        app.civWars.contains { ($0.attacker == index || $0.defender == index) }
    }

    private var subtitle: String {
        if !nation.isFounded {
            return "Unplaced — select, then click the globe"
        }
        if !nation.isAlive {
            return "Fallen · \(nation.government.displayName)"
        }
        return "\(formatCompactNumber(nation.population)) people · \(nation.government.displayName) · GDP \(formatCompactNumber(nation.gdp))"
    }

    var body: some View {
        let color = nation.color.uiColor
        Button(action: { app.selectNation(nation.id) }) {
            HStack(spacing: 7) {
                Circle()
                    .fill(color)
                    .frame(width: 10, height: 10)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: 0.8))
                    .shadow(color: color.opacity(0.7), radius: 3)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(nation.name)
                            .font(.system(size: 11.5, weight: selected ? .bold : .semibold, design: .rounded))
                            .foregroundColor(nation.isAlive || nation.isDraft ? Theme.text : Theme.dim)
                            .lineLimit(1)
                        if atWar && nation.isAlive {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(Theme.coral)
                        }
                        if !nation.isFounded {
                            Text("DRAFT")
                                .font(.system(size: 7, weight: .heavy, design: .rounded))
                                .tracking(0.8)
                                .foregroundColor(Theme.amber)
                        }
                    }
                    Text(subtitle)
                        .font(.system(size: 8.4, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Theme.faint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                    if selected, nation.isAlive, let rep = app.nationResourceReport(index) {
                        let top = rep.lines
                            .filter { $0.mined + $0.farmed > 0.005 }
                            .sorted { ($0.mined + $0.farmed) * $0.type.baseValue > ($1.mined + $1.farmed) * $1.type.baseValue }
                            .prefix(3)
                        let outputText = top.isEmpty
                            ? "nothing produced yet"
                            : top.map { "\($0.type.displayName) \(formatResourceQty($0.mined + $0.farmed))/day" }.joined(separator: " · ")
                        Text("Produces \(outputText) · uses \(formatResourceQty(rep.totalUsed)) · trade \(formatResourceQty(rep.totalExported)) out / \(formatResourceQty(rep.totalImported)) in · GDP +\(Int((rep.gdpBonus * 100).rounded()))%")
                            .font(.system(size: 8.0, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(Theme.cyan.opacity(0.9))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 1)
                    }
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Theme.cyan)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? color.opacity(0.18) : Color.white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(selected ? color.opacity(0.7) : Color.white.opacity(0.055), lineWidth: 0.8)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Nation founding dialog

/// Palette indices already claimed by another nation (founded, fallen or draft),
/// mapped to that nation's name so the colour picker can disable them.
func paletteColorOwners(nations: [Nation], excluding id: UUID?) -> [Int: String] {
    var owners: [Int: String] = [:]
    for n in nations where n.id != id {
        if let i = nationPalette.firstIndex(of: n.color), owners[i] == nil {
            owners[i] = n.name
        }
    }
    return owners
}

struct NationDraftDialog: View {
    @EnvironmentObject var app: AppState

    private func attributeCell(_ title: String, value: Binding<Double>, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 9.3, weight: .semibold, design: .rounded))
                    .foregroundColor(Theme.dim)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text("\(Int((value.wrappedValue * 100).rounded()))")
                    .font(.system(size: 9.3, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(color)
            }
            NeonSlider(value: value.wrappedValue, color: color) { v in value.wrappedValue = v }
        }
    }

    var body: some View {
        if let draft = app.nationDraft {
            let colorOwners = paletteColorOwners(nations: app.nations, excluding: app.draftNationID)
            ModalCard(width: 600, height: 740) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        SectionTitle(text: "FOUND A NATION")
                        Spacer()
                        TinyChip(text: app.civilYearText, color: Theme.amber)
                        ModalCloseButton { app.cancelNationDraft() }
                    }

                    HStack(spacing: 8) {
                        Circle()
                            .fill(nationPalette[min(max(app.draftColorIndex, 0), nationPalette.count - 1)].uiColor)
                            .frame(width: 14, height: 14)
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                            .shadow(color: nationPalette[min(max(app.draftColorIndex, 0), nationPalette.count - 1)].uiColor.opacity(0.6), radius: 5)
                        TextField("Nation name…", text: $app.draftName)
                            .civField()
                    }
                    .padding(.top, 11)

                    HStack(spacing: 8) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Theme.cyan)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Homeland at \(formatCoordinate(draft.lat, positive: "N", negative: "S"))  \(formatCoordinate(draft.lon, positive: "E", negative: "W"))")
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.text)
                            Text("\(draft.landSummary) · \(draft.farmRating) · your people begin here with a capital city")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundColor(Theme.faint)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.045)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
                    .padding(.top, 9)

                    Text("NATION COLOUR")
                        .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        .tracking(1.3)
                        .foregroundColor(Theme.faint)
                        .padding(.top, 12)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 7) {
                        ForEach(0..<nationPalette.count, id: \.self) { i in
                            let selected = app.draftColorIndex == i
                            let usedBy = colorOwners[i]
                            let disabled = usedBy != nil
                            Button(action: { app.draftColorIndex = i }) {
                                ZStack {
                                    Circle()
                                        .fill(nationPalette[i].uiColor.opacity(disabled ? 0.20 : 1.0))
                                        .frame(width: 22, height: 22)
                                    if disabled {
                                        Image(systemName: "lock.fill")
                                            .font(.system(size: 8, weight: .bold))
                                            .foregroundColor(Theme.faint)
                                    } else if selected {
                                        Circle().strokeBorder(Color.white, lineWidth: 2).frame(width: 28, height: 28)
                                        Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy)).foregroundColor(Color.black.opacity(0.75))
                                    }
                                }
                                .frame(width: 30, height: 30)
                            }
                            .buttonStyle(.plain)
                            .disabled(disabled)
                            .help(disabled ? "Colour already used by \(usedBy ?? "another nation") — unavailable" : "Choose this colour for \(app.draftName.isEmpty ? "the nation" : app.draftName)")
                        }
                    }
                    .padding(.top, 7)

                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("GOVERNMENT")
                                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                .tracking(1.3)
                                .foregroundColor(Theme.faint)
                            Picker("", selection: $app.draftGovernment) {
                                ForEach(GovernmentType.allCases) { g in
                                    Text(g.displayName).tag(g)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(width: 220, alignment: .leading)
                        }
                        Spacer(minLength: 0)
                        Text(app.draftGovernment.blurb)
                            .font(.system(size: 9.2, weight: .medium))
                            .foregroundColor(Theme.faint)
                            .multilineTextAlignment(.trailing)
                            .lineSpacing(1)
                            .frame(maxWidth: 260, alignment: .trailing)
                    }
                    .padding(.top, 8)

                    Text("PEOPLE & CULTURE")
                        .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        .tracking(1.3)
                        .foregroundColor(Theme.faint)
                        .padding(.top, 12)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 8) {
                        attributeCell("Hard-workingness", value: $app.draftHardWork, color: Theme.cyan)
                        attributeCell("Intelligence", value: $app.draftIntelligence, color: Theme.teal)
                        attributeCell("Strength (body size)", value: $app.draftStrength, color: Theme.coral)
                        attributeCell("Creativity", value: $app.draftCreativity, color: Theme.amber)
                        attributeCell("Discipline", value: $app.draftDiscipline, color: Color(red: 0.68, green: 0.62, blue: 1.0))
                        attributeCell("Cooperation", value: $app.draftCooperation, color: Theme.green)
                        attributeCell("Aggression", value: $app.draftAggression, color: Color(red: 1.0, green: 0.45, blue: 0.36))
                        attributeCell("Fertility", value: $app.draftFertility, color: Color(red: 1.0, green: 0.68, blue: 0.80))
                    }
                    .padding(.top, 6)

                    Text("Starts in 3000 BC with Stone Age knowledge, ten starting technologies, a capital city and a small homeland. Their farms, growth and research depend on the land and weather where they settle.")
                        .font(.system(size: 9.2, weight: .medium))
                        .foregroundColor(Theme.faint)
                        .lineSpacing(1.4)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)

                    Spacer(minLength: 0)

                    HStack(spacing: 8) {
                        Button("Cancel") { app.cancelNationDraft() }
                            .buttonStyle(GhostButtonStyle(height: 34))
                        Spacer(minLength: 0)
                        Button(action: { app.confirmNationDraft() }) {
                            HStack(spacing: 6) {
                                Image(systemName: "flag.fill").font(.system(size: 11, weight: .bold))
                                Text("Found Nation")
                            }
                        }
                        .buttonStyle(ProminentButtonStyle(
                            colors: [Color(red: 0.38, green: 0.88, blue: 1.0), Color(red: 0.22, green: 0.55, blue: 1.0)],
                            height: 36, radius: 10, fontSize: 12.5
                        ))
                        .frame(width: 180)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }
}

/// What stands in the place of the accounts while a nation has no treasury.
func noTreasuryText(_ n: Nation) -> String {
    let why = !n.knowsTaxation
        ? ((n.cityTally ?? 0) < 2 ? "With a single city \(n.name) is not yet managed as a state. Once it has a second city its scholars can research Taxation, the first technology of Trade & Economy."
            : "\(n.name) has the cities to be managed as a state, but has not yet researched Taxation, the first technology of Trade & Economy.")
        : "\(n.name) knows Taxation but holds a single city, so there are no taxes, upkeep or treasury until it holds two."
    return why + " Until then nobody pays taxes, nothing is owed for cities or soldiers, and no public buildings are put up. Warriors arm themselves, villagers clear their own farmland, and settlers found the second city without gold."
}

// MARK: - Research tree dialog

func researchDisplayRows(nation: Nation, search: String, eraFilter: Int) -> [ResearchDisplayRow] {
    let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let perEra = TechCategory.allCases.count * TechTree.tiersPerCategory
    var rows: [ResearchDisplayRow] = []
    for era in 0..<TechTree.eras.count {
        if eraFilter >= 0 && era != eraFilter { continue }
        var indices: [Int] = []
        let start = era * perEra
        // Taxation leads the Trade & Economy technologies.
        let trade = start + TechCategory.trade.rawValue * TechTree.tiersPerCategory
        for i in Array(start..<trade) + (era == 0 ? [TechTree.taxation] : []) + Array(trade..<(start + perEra)) {
            let t = TechTree.technologies[i]
            if !q.isEmpty {
                let hay = (t.name + " " + t.category.title + " " + TechTree.eraName(era)).lowercased()
                if !hay.contains(q) { continue }
            }
            indices.append(i)
        }
        if indices.isEmpty { continue }
        let shown = indices.count
        rows.append(.header(era: era, shown: shown, total: perEra + (era == 0 ? 1 : 0)))
        var k = 0
        while k < indices.count {
            let a = indices[k]
            let b = (k + 1 < indices.count) ? indices[k + 1] : nil
            rows.append(.pair(a, b))
            k += 2
        }
    }
    return rows
}

// MARK: - Nation details dialog

struct NationDetailsDialog: View {
    @EnvironmentObject var app: AppState

    private var nationIndex: Int? {
        guard let id = app.detailsNationID else { return nil }
        return app.nations.firstIndex { $0.id == id }
    }

    var body: some View {
        if let idx = nationIndex {
            let n = app.nations[idx]
            let ownedCities = app.cities.filter { $0.ownerIndex == idx }
            let wars = app.civWars.filter { $0.attacker == idx || $0.defender == idx }
            let capital = ownedCities.first { $0.isCapital }
            let currentTech = n.currentTech.flatMap { TechTree.tech($0) }
            let invested = n.currentTech.map { Double(n.invested[$0]) } ?? 0
            let frac = currentTech.map { min(1, invested / max($0.cost, 0.01)) } ?? 0
            let pendingGifts: [Technology] = (n.gifted ?? []).sorted().compactMap { idx in
                guard idx >= 0, idx < TechTree.count, !n.researched[idx] else { return nil }
                return TechTree.technologies[idx]
            }
            let tradePartners: [(idx: Int, strength: Double, sea: Bool, overland: Bool)] = app.civTradeLinks.compactMap { link in
                if link.a == idx, link.b >= 0, link.b < app.nations.count { return (link.b, link.strength, link.sea == true, link.overland == true) }
                if link.b == idx, link.a >= 0, link.a < app.nations.count { return (link.a, link.strength, link.sea == true, link.overland == true) }
                return nil
            }.sorted { $0.strength > $1.strength }
            let shipping = app.shippingInfo(idx)
            let resourceReport: NationResourceReport? = app.nationResourceReport(idx)
            let farmsBuilt = max(0, n.farms ?? 0)
            let farmedOutputLines: [NationResourceLine] = (resourceReport?.lines ?? []).filter {
                ($0.type.isFarmOutput || $0.type.isFishingOutput) && $0.farmed > 0.005
            }
            let flowByPartner: [Int: NationTradeFlow] = Dictionary(
                (resourceReport?.tradeFlows ?? []).map { ($0.partnerIndex, $0) },
                uniquingKeysWith: { a, _ in a }
            )

            ModalCard(width: 900, height: 700) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(n.color.uiColor)
                            .frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                            .shadow(color: n.color.uiColor.opacity(0.6), radius: 5)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(n.name)
                                .font(.system(size: 21, weight: .heavy, design: .rounded))
                                .foregroundColor(Theme.text)
                                .lineLimit(1)
                            Text("\(n.government.displayName) · founded \(n.foundedDay.map { civilYearLabel(elapsedDays: $0) } ?? "—") · capital \(capital?.name ?? "—")")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.dim)
                        }
                        Spacer(minLength: 4)
                        TinyChip(text: TechTree.eraName(min(max(n.era, 0), TechTree.eras.count - 1)), color: Theme.cyan)
                        if n.isAlive, app.aiProvider.isOn {
                            Menu {
                                Button("Default — \(app.selectedModelLabel)") { app.setNationModel(n.id, "", provider: nil) }
                                Divider()
                                ForEach(app.availableModelOptions) { opt in
                                    Button(opt.label) { app.setNationModel(n.id, opt.model, provider: opt.provider) }
                                }
                            } label: {
                                TinyChip(text: "AI · \(n.aiModel ?? app.aiModel)", color: Theme.ar)
                            }
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .help("Model that decides for this nation while AI is on (from Ollama Cloud, Ollama Local or oMLX)")
                        }
                        if !n.isAlive {
                            TinyChip(text: "FALLEN", color: Theme.coral)
                        }
                        ModalCloseButton { app.choosingNationLeader = false; app.closeModal() }
                    }

                    HStack(alignment: .top, spacing: 10) {
                        nationSectionList
                        ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 10) {
                            if app.nationDetailSectionIsVisible(.summary) {
                            if let l = n.leader, n.isAlive { NationLeaderCard(nation: n, leader: l, day: app.civilDays) { app.choosingNationLeader = true } }
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                                CivStatTile(label: "Population", value: formatCompactNumber(n.population), sub: "\(ownedCities.count) \(ownedCities.count == 1 ? "city" : "cities") · \(formatAnnualGrowth(n.annualGrowth ?? 0))")
                                CivStatTile(label: "GDP", value: formatCompactNumber(n.gdp), sub: "gold per year · gross domestic production", tint: Theme.amber)
                                CivStatTile(label: "Treasury", value: n.hasTreasury ? formatCompactNumber(n.treasury) : "None", sub: !n.hasTreasury ? (n.knowsTaxation ? "needs a second city" : "Taxation not known") : "tax \(Int((n.effectiveTaxRate * 100).rounded()))% · upkeep \(formatCompactNumber(n.cityMaintenance ?? 0))/day")
                                CivStatTile(label: "Happiness", value: "\(Int(n.happiness.rounded()))%", sub: n.happiness > 70 ? "content" : (n.happiness > 45 ? "restless" : "unhappy"), tint: n.happiness > 70 ? Theme.green : (n.happiness > 45 ? Theme.text : Theme.coral))
                                CivStatTile(label: "Food security", value: "\(Int((n.foodSecurity * 100).rounded()))%", sub: String(format: "%.1f food/day", n.foodProduction), tint: n.foodSecurity >= 0.9 ? Theme.green : Theme.coral)
                                CivStatTile(label: "Stability", value: "\(Int(n.stability.rounded()))%", sub: wars.isEmpty ? "at peace" : "\(wars.count) active \(wars.count == 1 ? "war" : "wars")")
                                CivStatTile(label: "Territory", value: "\(n.territoryCount)", sub: "regions")
                                CivStatTile(label: "Military", value: formatCompactNumber(CivilizationSimulation.militaryPowerPreview(n, index: idx, wars: app.civWars)), sub: "\(formatCompactNumber(n.standingArmy ?? 0)) standing army")
                                CivStatTile(label: "Technology", value: "\(n.researchedCount)/\(TechTree.count)", sub: "\(n.agriTech) farming advances")
                                CivStatTile(label: "Literacy", value: "\(Int(((n.literacyRate ?? 0) * 100).rounded()))%", sub: "reading & learning", tint: Theme.cyan)
                                CivStatTile(label: "Schools", value: "\(n.schools ?? 0)", sub: "established across the realm")
                                CivStatTile(label: "Universities", value: "\(n.universities ?? 0)", sub: "higher learning", tint: Theme.ar)
                                CivStatTile(label: "Life expectancy", value: "\(Int((n.lifeExpectancy ?? 0).rounded())) yrs", sub: "health, medicine & lifestyle", tint: Theme.green)
                            }
                            }

                            if app.nationDetailSectionIsVisible(.budget), !n.hasTreasury {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("NO TREASURY YET")
                                        .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                        .tracking(1.2)
                                        .foregroundColor(Theme.amber)
                                    Text(noTreasuryText(n))
                                        .font(.system(size: 8.8, weight: .medium))
                                        .foregroundColor(Theme.dim)
                                        .lineSpacing(1.2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.amber.opacity(0.05)))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.amber.opacity(0.18), lineWidth: 0.8))
                            }
                            if app.nationDetailSectionIsVisible(.budget), n.hasTreasury {
                            // Treasury editor.
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Image(systemName: "dollarsign.circle.fill")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(Theme.amber)
                                    Text("TREASURY (GOLD)")
                                        .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                        .tracking(1.2)
                                        .foregroundColor(Theme.faint)
                                    TextField("Any amount…", text: $app.treasuryInput)
                                        .civField()
                                        .frame(width: 140)
                                        .onSubmit { app.setNationTreasury(n.id, input: app.treasuryInput) }
                                    Button("Set") { app.setNationTreasury(n.id, input: app.treasuryInput) }
                                        .buttonStyle(GhostButtonStyle(height: 24))
                                    Button("+1,000") { app.adjustNationTreasury(n.id, by: 1000) }
                                        .buttonStyle(GhostButtonStyle(height: 24))
                                    Button("−1,000") { app.adjustNationTreasury(n.id, by: -1000) }
                                        .buttonStyle(GhostButtonStyle(height: 24))
                                    Spacer(minLength: 0)
                                    Text("now \(formatCompactNumber(n.treasury))")
                                        .font(.system(size: 9.2, weight: .bold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundColor(Theme.amber)
                                }
                                Text("The treasury is gold. Set it to any amount; taxes, trade balances, farm building, city founding and spending move it up or down. Every city also pays daily maintenance out of the treasury — more cities and later eras cost more, and a new town runs at a loss until its people and production grow enough to cover their upkeep. Every unit of gold mined in the nation's territory is credited to the treasury, and exported gold earns its value through trade.")
                                    .font(.system(size: 8.8, weight: .medium))
                                    .foregroundColor(Theme.faint)
                                    .lineSpacing(1.2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.amber.opacity(0.05)))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.amber.opacity(0.18), lineWidth: 0.8))

                            // Government budget: income, expenses and net balance.
                            if let b = n.budget {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("GOVERNMENT BUDGET · GOLD PER DAY")
                                        .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                        .tracking(1.3)
                                        .foregroundColor(Theme.faint)
                                    Text("INCOME")
                                        .font(.system(size: 7.4, weight: .heavy, design: .rounded))
                                        .tracking(1.0)
                                        .foregroundColor(Theme.green)
                                        .padding(.top, 1)
                                    budgetLine("Taxes (cities & GDP)", value: b.taxIncome, expense: false)
                                    budgetLine("Gold mining", value: b.goldMining, expense: false)
                                    budgetLine("Resource trade (net)", value: b.resourceTrade, expense: false)
                                    budgetLine("Manufactured goods trade (net)", value: b.manufacturingTrade, expense: false)
                                    Divider().overlay(Color.white.opacity(0.08))
                                    Text("EXPENSES")
                                        .font(.system(size: 7.4, weight: .heavy, design: .rounded))
                                        .tracking(1.0)
                                        .foregroundColor(Theme.coral)
                                    budgetLine("City maintenance", value: b.cityMaintenance, expense: true)
                                    if b.infrastructure.footpaths > 0 {
                                        budgetLine("Footpaths (Trails)", value: b.infrastructure.footpaths, expense: true)
                                    }
                                    if b.infrastructure.roads > 0 {
                                        budgetLine("Roads & transport", value: b.infrastructure.roads, expense: true)
                                    }
                                    if b.infrastructure.waterSupply > 0 {
                                        budgetLine("Water supply", value: b.infrastructure.waterSupply, expense: true)
                                    }
                                    if b.infrastructure.powerPlants > 0 {
                                        budgetLine("Power plants & grid", value: b.infrastructure.powerPlants, expense: true)
                                    }
                                    if b.infrastructure.walls > 0 {
                                        budgetLine("City walls & defences", value: b.infrastructure.walls, expense: true)
                                    }
                                    let schoolUpkeep = b.infrastructure.schools + b.infrastructure.colleges + b.infrastructure.universities
                                    if schoolUpkeep > 0 {
                                        budgetLine("Schools, colleges & universities upkeep", value: schoolUpkeep, expense: true)
                                    }
                                    if b.infrastructure.hospitals > 0 {
                                        budgetLine("Hospitals upkeep", value: b.infrastructure.hospitals, expense: true)
                                    }
                                    if b.infrastructure.parks > 0 {
                                        budgetLine("Parks upkeep", value: b.infrastructure.parks, expense: true)
                                    }
                                    if b.infrastructure.banks > 0 {
                                        budgetLine("Banks upkeep", value: b.infrastructure.banks, expense: true)
                                    }
                                    if b.infrastructure.civic > 0 {
                                        budgetLine("Town halls & civic buildings upkeep", value: b.infrastructure.civic, expense: true)
                                    }
                                    if b.infrastructure.docks > 0 {
                                        budgetLine("Docks & harbour upkeep", value: b.infrastructure.docks, expense: true)
                                    }
                                    if b.infrastructure.venues > 0 {
                                        budgetLine("Graveyards, halls, arenas & sights upkeep", value: b.infrastructure.venues, expense: true)
                                    }
                                    budgetLine("Army pay & upkeep (\(formatCompactNumber(n.standingArmy ?? 0)) standing)\(spendingShareSuffix(n.spendingPolicy?.military))", value: b.militaryMaintenance, expense: true)
                                    if b.militaryPurchases > 0.0005 { budgetLine("New weapons, armour & recruits", value: b.militaryPurchases, expense: true) }
                                    budgetLine("Administration & courts\(spendingShareSuffix(n.spendingPolicy?.administration))", value: b.administration, expense: true)
                                    budgetLine("Education & schools\(spendingShareSuffix(n.spendingPolicy?.education))", value: b.education, expense: true)
                                    budgetLine("Health & sanitation\(spendingShareSuffix(n.spendingPolicy?.health))", value: b.healthCare, expense: true)
                                    budgetLine("Religion, culture & arts\(spendingShareSuffix(n.spendingPolicy?.culture))", value: b.religionCulture, expense: true)
                                    budgetLine("Law & order\(spendingShareSuffix(n.spendingPolicy?.lawOrder))", value: b.lawOrder, expense: true)
                                    if b.welfare > 0 {
                                        budgetLine("Poor relief & welfare\(spendingShareSuffix(n.spendingPolicy?.welfare))", value: b.welfare, expense: true)
                                    }
                                    budgetLine("Science & research\(spendingShareSuffix(n.spendingPolicy?.science))", value: b.scienceResearch, expense: true)
                                    if b.facilityConstruction > 0 {
                                        budgetLine("Public works & facility construction", value: b.facilityConstruction, expense: true)
                                    }
                                    Divider().overlay(Color.white.opacity(0.08))
                                    HStack(spacing: 6) {
                                        Text("NET BALANCE → TREASURY")
                                            .font(.system(size: 8.4, weight: .heavy, design: .rounded))
                                            .tracking(0.8)
                                            .foregroundColor(Theme.text)
                                        Spacer(minLength: 0)
                                        Text("\(formatGoldPerDay(b.netBalance))/day")
                                            .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundColor(b.netBalance >= 0 ? Theme.green : Theme.coral)
                                    }
                                    Text("The AI ruler chooses the spending share of GDP for military, administration, education, health, culture, law & order, welfare and science each decision — the percentage is shown beside each line. Every payment must actually come from the treasury: city maintenance is paid first, then the upkeep of built facilities, then the soldiers' pay, then policy spending and new weapons, and only what remains can fund new construction. If the treasury runs short, policies are underfunded and unpaid upkeep closes facilities; deficits are not free. Cities and towns build and maintain their own facilities from treasury money: footpaths, roads, water supply, electrical grid, defences and docks depend on researched technologies and settlement size; schools are built for population, while colleges, universities and hospitals depend on city population and the education/health spending shares (and on the treasury actually paying for them). Low education/health funding — hoarding gold instead of investing — leaves the realm with fewer schools, colleges, universities and hospitals, slower research, lower quality of life and shorter life expectancy. Banks, parks, civic buildings, town halls and docks also cost capital and daily upkeep; built facilities provide water/power/hospital/education/park/civic/bank coverage that raises life expectancy, happiness, literacy and productivity. Income minus paid expenses is added to the treasury (cannot fall below zero); farm building, facility construction and new city expeditions are one-off costs.")
                                        .font(.system(size: 8.7, weight: .medium))
                                        .foregroundColor(Theme.faint)
                                        .lineSpacing(1.2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.green.opacity(0.04)))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.green.opacity(0.14), lineWidth: 0.8))
                            }
                            }

                            if app.nationDetailSectionIsVisible(.research) {
                            // Research.
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text("RESEARCH")
                                        .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                        .tracking(1.3)
                                        .foregroundColor(Theme.faint)
                                    Spacer()
                                    if n.isAlive {
                                        Button("Grant Technology…") { app.openGrantPicker(n.id) }
                                            .buttonStyle(GhostButtonStyle(height: 24))
                                            .help("Give this nation a free technology — it unlocks immediately, or the instant its prerequisites are known")
                                        Button("Open Research Tree") { app.openResearch(n.id) }
                                            .buttonStyle(GhostButtonStyle(height: 24))
                                        Button("Manufacturing List") { app.openManufacturing(n.id) }
                                            .buttonStyle(GhostButtonStyle(height: 24))
                                            .help("Browse all manufacturable items: research time, experience level, surplus, production cost and export price.")
                                    }
                                }
                                HStack(spacing: 6) {
                                    Text(currentTech?.name ?? "No active research")
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundColor(currentTech != nil ? Theme.amber : Theme.dim)
                                    if let t = currentTech {
                                        Text("\(String(format: "%.1f", invested)) / \(Int(t.cost)) RP")
                                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundColor(Theme.faint)
                                    }
                                    Spacer()
                                }
                                CivProgressBar(fraction: frac, color: Theme.amber, height: 4)
                                HStack(spacing: 5) {
                                    Text("Output +\(formatResearchRate(n.researchPerDay ?? 0)) RP/day")
                                        .font(.system(size: 9.3, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundColor(Theme.cyan)
                                    Text("·")
                                        .foregroundColor(Theme.faint)
                                    Text("literacy \(Int(((n.literacyRate ?? 0) * 100).rounded()))% · \(n.schools ?? 0) schools · \(n.colleges ?? 0) colleges · \(n.universities ?? 0) universities · \(n.publicFacilities?.hospitals ?? 0) hospitals · quality \(Int(((n.facilityQuality ?? 0) * 100).rounded()))% · communication ×\(String(format: "%.1f", 1.0 + n.bonuses.communication))")
                                        .font(.system(size: 9.3, weight: .medium, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundColor(Theme.faint)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.72)
                                    Spacer(minLength: 0)
                                }
                                HStack(spacing: 5) {
                                    Text("Creativity \(Int((n.attributes.creativity * 100).rounded())) fuels research even where few can read · intelligence \(Int((n.attributes.intelligence * 100).rounded())) strengthens education · population \(formatCompactNumber(n.population)) · growth \(formatAnnualGrowth(n.annualGrowth ?? 0))")
                                        .font(.system(size: 8.9, weight: .medium, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundColor(Theme.faint.opacity(0.9))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                    Spacer(minLength: 0)
                                }
                                if !pendingGifts.isEmpty {
                                    HStack(spacing: 5) {
                                        Image(systemName: "gift.fill")
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundColor(Theme.ar)
                                        Text("Granted, waiting for prerequisites: " + pendingGifts.map { $0.name }.joined(separator: " · "))
                                            .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                                            .foregroundColor(Theme.ar)
                                            .lineLimit(2)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
                            }

                            if app.nationDetailSectionIsVisible(.food) {
                            // Food.
                            VStack(alignment: .leading, spacing: 4) {
                                Text("FOOD FROM LAND & WEATHER")
                                    .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                    .tracking(1.3)
                                    .foregroundColor(Theme.faint)
                                if n.crops.isEmpty {
                                    Text(n.isAlive ? "No harvests are being gathered yet." : "No fields remain.")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundColor(Theme.faint)
                                } else {
                                    Text(n.crops.joined(separator: "  ·  "))
                                        .font(.system(size: 12, weight: .bold, design: .rounded))
                                        .foregroundColor(Theme.green)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if let mix = n.foodMix {
                                        Text(mix)
                                            .font(.system(size: 9.8, weight: .bold, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundColor(Theme.cyan)
                                    }
                                    Text("Where the people live decides what feeds them: crops need rain or a river (deserts only farm along rivers; frost lands grow hardy crops), herders keep livestock in dry steppe and on mountains but little in frost, and coastal peoples fish. Temperature, rainfall and altitude pick the harvest; better land and friendly weather raise yields.")
                                        .font(.system(size: 9.2, weight: .medium))
                                        .foregroundColor(Theme.faint)
                                        .lineSpacing(1.2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if n.isAlive {
                                    HStack(spacing: 6) {
                                        Image(systemName: "leaf.circle.fill")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(Theme.green)
                                        Text("Farms built \(farmsBuilt) — managed automatically by the nation's rulers")
                                            .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundColor(Theme.dim)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                        Spacer(minLength: 0)
                                    }
                                    if !farmedOutputLines.isEmpty {
                                        Text("Farming & fishing outputs: " + farmedOutputLines.map { "\($0.type.displayName) \(formatResourceQty($0.farmed)) u/day" }.joined(separator: " · "))
                                            .font(.system(size: 9.2, weight: .bold, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundColor(Theme.green)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
                            }

                            if app.nationDetailSectionIsVisible(.migration) {
                            // Migration.
                            VStack(alignment: .leading, spacing: 3) {
                                Text("MIGRATION")
                                    .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                    .tracking(1.3)
                                    .foregroundColor(Theme.faint)
                                let immRate = n.immigrationRate ?? 0
                                let emiRate = n.emigrationRate ?? 0
                                let immTotal = n.immigrationTotal ?? 0
                                let emiTotal = n.emigrationTotal ?? 0
                                if immRate < 0.001 && emiRate < 0.001 {
                                    Text("No significant migration — food conditions are balanced with neighbouring nations.")
                                        .font(.system(size: 9.4, weight: .medium))
                                        .foregroundColor(Theme.faint)
                                } else {
                                    HStack(spacing: 14) {
                                        if immRate > 0.001 {
                                            Text(String(format: "Immigration  +%.2f people/day", immRate))
                                                .foregroundColor(Theme.green)
                                            Text("total \(formatCompactNumber(immTotal)) moved in")
                                                .foregroundColor(Theme.faint)
                                        }
                                        if emiRate > 0.001 {
                                            Text(String(format: "Emigration  −%.2f people/day", emiRate))
                                                .foregroundColor(Theme.coral)
                                            Text("total \(formatCompactNumber(emiTotal)) moved out")
                                                .foregroundColor(Theme.faint)
                                        }
                                    }
                                    .font(.system(size: 9.4, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                }
                                Text("People move to neighbouring nations whose food conditions are better; a migration step never moves in or out more than 30 % of a nation's original population.")
                                    .font(.system(size: 8.7, weight: .medium))
                                    .foregroundColor(Theme.faint)
                                    .lineSpacing(1.15)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
                            }

                            if app.nationDetailSectionIsVisible(.resources) {
                            // Resources & mining.
                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    Text("RESOURCES, FARMING & MINING")
                                        .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                        .tracking(1.3)
                                        .foregroundColor(Theme.faint)
                                    Spacer()
                                    if let rep = resourceReport {
                                        Text("GDP bonus from resources +\(Int((rep.gdpBonus * 100).rounded()))%")
                                            .font(.system(size: 9.2, weight: .bold, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundColor(Theme.amber)
                                    }
                                }
                                if let rep = resourceReport {
                                    if rep.lines.isEmpty {
                                        Text(n.isAlive ? "No usable deposits lie inside this nation's borders yet — its people must import what they need, or wait for the era that can use the minerals they hold." : "No territory or deposits remain.")
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundColor(Theme.faint)
                                    } else {
                                        HStack(spacing: 10) {
                                            Text("Deposits worked \(rep.depositCount)")
                                                .foregroundColor(Theme.text)
                                            Text("Mined \(formatResourceQty(rep.totalMined)) u/day (\(formatResourceQty(rep.valueMined)) gold/day)")
                                                .foregroundColor(Theme.cyan)
                                            Text("Used \(formatResourceQty(rep.totalUsed)) u/day (\(formatResourceQty(rep.valueUsed)) gold/day)")
                                                .foregroundColor(Theme.green)
                                        }
                                        .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.72)
                                        HStack(spacing: 10) {
                                            Text("Farmed & fished \(formatResourceQty(rep.totalFarmed)) u/day (\(formatResourceQty(rep.valueFarmed)) gold/day)")
                                                .foregroundColor(Theme.green.opacity(0.92))
                                            Text("inexhaustible — produced daily, never depletes")
                                                .foregroundColor(Theme.faint)
                                            Spacer(minLength: 0)
                                        }
                                        .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.72)
                                        HStack(spacing: 10) {
                                            Text("Exported \(formatResourceQty(rep.totalExported)) u/day (\(formatResourceQty(rep.valueExported)) gold/day)")
                                                .foregroundColor(Theme.green.opacity(0.9))
                                            Text("Imported \(formatResourceQty(rep.totalImported)) u/day (\(formatResourceQty(rep.valueImported)) gold/day)")
                                                .foregroundColor(Theme.amber)
                                            if rep.totalExported < 0.005 && rep.totalImported < 0.005 {
                                                Text("no resource trade — every need is met at home")
                                                    .foregroundColor(Theme.faint)
                                            }
                                        }
                                        .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.72)
                                        Text("Remaining in deposits \(formatResourceQty(rep.totalRemaining)) units (\(formatResourceQty(rep.valueRemaining)) gold) — each deposit registers 8,000,000 units × concentration and shrinks as it is mined")
                                            .font(.system(size: 9.0, weight: .semibold, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundColor(Theme.cyan.opacity(0.9))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.68)
                                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8, alignment: .topLeading), GridItem(.flexible(), spacing: 8, alignment: .topLeading)], alignment: .leading, spacing: 4) {
                                            ForEach(rep.lines) { line in
                                                VStack(alignment: .leading, spacing: 1) {
                                                    HStack(spacing: 4) {
                                                        Circle()
                                                            .fill(line.type.uiColor)
                                                            .frame(width: 6, height: 6)
                                                        Text(line.type.displayName)
                                                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                                            .foregroundColor(Theme.text)
                                                            .lineLimit(1)
                                                        Text("\(formatResourceQty(line.type.baseValue))g/u")
                                                            .font(.system(size: 7.8, weight: .medium, design: .rounded))
                                                            .foregroundColor(Theme.faint.opacity(0.8))
                                                        Spacer(minLength: 0)
                                                        if line.exported > 0.005 {
                                                            Text("↑\(formatResourceQty(line.exported))")
                                                                .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                                                .monospacedDigit()
                                                                .foregroundColor(Theme.green)
                                                        }
                                                        if line.imported > 0.005 {
                                                            Text("↓\(formatResourceQty(line.imported))")
                                                                .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                                                .monospacedDigit()
                                                                .foregroundColor(Theme.amber)
                                                        }
                                                    }
                                                    HStack(spacing: 8) {
                                                        if line.type.isFarmOutput || line.type.isFishingOutput {
                                                            Text("\(line.type.isFishingOutput ? "Fished" : "Farmed") \(formatResourceQty(line.farmed))")
                                                                .foregroundColor(line.farmed > 0.005 ? Theme.green : Theme.faint.opacity(0.65))
                                                        } else {
                                                            Text("Mined \(formatResourceQty(line.mined))")
                                                                .foregroundColor(line.mined > 0.005 ? Theme.cyan : Theme.faint.opacity(0.65))
                                                        }
                                                        Text("Used \(formatResourceQty(line.used))")
                                                            .foregroundColor(line.used > 0.005 ? Theme.text.opacity(0.9) : Theme.faint.opacity(0.65))
                                                    }
                                                    .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                                                    .monospacedDigit()
                                                    .lineLimit(1)
                                                    .minimumScaleFactor(0.8)
                                                    if line.type.isFishingOutput {
                                                        Text("Inexhaustible fishing catch — never runs out")
                                                            .font(.system(size: 8.1, weight: .semibold, design: .rounded))
                                                            .foregroundColor(Theme.green.opacity(0.9))
                                                    } else if line.type.isFarmOutput {
                                                        Text("Farmed daily — rises with farming research & farms")
                                                            .font(.system(size: 8.1, weight: .semibold, design: .rounded))
                                                            .foregroundColor(Theme.faint.opacity(0.95))
                                                    } else if line.initial > 0.005 {
                                                        if line.remaining <= 0.005 {
                                                            Text("Exhausted — 0 of \(formatResourceQty(line.initial)) units left")
                                                                .font(.system(size: 8.1, weight: .bold, design: .rounded))
                                                                .monospacedDigit()
                                                                .foregroundColor(Theme.coral)
                                                        } else {
                                                            Text("Left \(formatResourceQty(line.remaining)) of \(formatResourceQty(line.initial)) units")
                                                                .font(.system(size: 8.1, weight: .semibold, design: .rounded))
                                                                .monospacedDigit()
                                                                .foregroundColor(Theme.faint.opacity(0.95))
                                                        }
                                                    }
                                                }
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 4)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(line.type.uiColor.opacity(0.08)))
                                                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(line.type.uiColor.opacity(0.22), lineWidth: 0.7))
                                                .help(line.type.isFarmOutput || line.type.isFishingOutput ? "\(line.type.displayName) — \(line.type.isFishingOutput ? "fished" : "farmed") \(formatResourceQty(line.farmed)) units/day (inexhaustible, rises with farming research and farms), used \(formatResourceQty(line.used)) units/day, exported \(formatResourceQty(line.exported)), imported \(formatResourceQty(line.imported)). Worth \(formatResourceQty(line.type.baseValue)) gold per unit." : "\(line.type.displayName) — mined \(formatResourceQty(line.mined)) units/day, used \(formatResourceQty(line.used)) units/day, exported \(formatResourceQty(line.exported)), imported \(formatResourceQty(line.imported)). \(formatResourceQty(line.remaining)) of \(formatResourceQty(line.initial)) units remain in the ground. Worth \(formatResourceQty(line.type.baseValue)) gold per unit.")
                                            }
                                        }
                                        Text("Units per day. Only deposits inside this nation's borders are mined, and only resources its era can use (iron waits for the Iron Age, oil for the Industrial Age, and so on) — \(rep.depositCount) deposits worked. Farmed crops and fibres and the fishing catch are not deposits: they are produced fresh each day from farming research, farms and fisheries — inexhaustible, never running out — and their output grows as agriculture research advances. Whatever they need they use at home; surpluses are sold to trade partners (↑ exported) and shortages are bought from partners with a surplus (↓ imported). Mining depletes each deposit by the amount taken out — 8,000,000 units × concentration when placed (100 % = 8,000,000; 1 % = 80,000), and an exhausted deposit stops producing. Resources used raise city GDP (currently +\(Int((rep.gdpBonus * 100).rounded()))%) and tax income.")
                                            .font(.system(size: 8.8, weight: .medium))
                                            .foregroundColor(Theme.faint)
                                            .lineSpacing(1.2)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
                            }

                            if app.nationDetailSectionIsVisible(.people) {
                            // People attributes.
                            VStack(alignment: .leading, spacing: 6) {
                                Text("PEOPLE")
                                    .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                    .tracking(1.3)
                                    .foregroundColor(Theme.faint)
                                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 5) {
                                    attrRow("Hard-workingness", n.attributes.hardWork, Theme.cyan)
                                    attrRow("Intelligence", n.attributes.intelligence, Theme.teal)
                                    attrRow("Strength (body size)", n.attributes.strength, Theme.coral)
                                    attrRow("Creativity", n.attributes.creativity, Theme.amber)
                                    attrRow("Discipline", n.attributes.discipline, Color(red: 0.68, green: 0.62, blue: 1.0))
                                    attrRow("Cooperation", n.attributes.cooperation, Theme.green)
                                    attrRow("Aggression", n.attributes.aggression, Color(red: 1.0, green: 0.45, blue: 0.36))
                                    attrRow("Fertility", n.attributes.fertility, Color(red: 1.0, green: 0.68, blue: 0.80))
                                }
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
                            }

                            if app.nationDetailSectionIsVisible(.wars) {
                            if !wars.isEmpty {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text("ACTIVE WARS — CLICK TO OPEN THE WAR")
                                        .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                        .tracking(1.3)
                                        .foregroundColor(Theme.coral)
                                    ForEach(wars) { war in
                                        let enemyIdx = war.attacker == idx ? war.defender : war.attacker
                                        let enemy = (enemyIdx >= 0 && enemyIdx < app.nations.count) ? app.nations[enemyIdx] : nil
                                        let weAttack = war.attacker == idx
                                        let assess = app.warAssessment(war)
                                        let troops = CivilizationSimulation.warTroops(war, nation: idx)
                                        let leadText: String = {
                                            if let l = assess.leader, l >= 0, l < app.nations.count {
                                                return "\(app.nations[l].name) is winning · \(Int((assess.margin * 100).rounded()))% edge"
                                            }
                                            return "stalemate"
                                        }()
                                        HStack(spacing: 6) {
                                        Button(action: { app.openWarDetails(war.id) }) {
                                            HStack(spacing: 6) {
                                                Text("⚔")
                                                    .font(.system(size: 12, weight: .bold))
                                                    .foregroundColor(Theme.coral)
                                                VStack(alignment: .leading, spacing: 1) {
                                                    Text("\(weAttack ? "Attacking" : "Defending against") \(enemy?.name ?? "an unknown realm")")
                                                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                                        .foregroundColor(Theme.text)
                                                    Text(String(format: "%@ · %.0f people still fighting", leadText, troops))
                                                        .font(.system(size: 8.8, weight: .medium, design: .rounded))
                                                        .monospacedDigit()
                                                        .foregroundColor(Theme.faint)
                                                    if let cause = war.cause {
                                                        Text(cause)
                                                            .font(.system(size: 8.2, weight: .medium, design: .rounded))
                                                            .foregroundColor(Theme.faint.opacity(0.95))
                                                            .lineLimit(2)
                                                            .fixedSize(horizontal: false, vertical: true)
                                                    }
                                                }
                                                Spacer()
                                                Text(weAttack ? "\(war.citiesTakenByAttacker) cities · \(war.cellsTakenByAttacker) regions taken" : "\(war.citiesTakenByDefender) cities · \(war.cellsTakenByDefender) regions taken")
                                                    .font(.system(size: 9, weight: .medium, design: .rounded))
                                                    .monospacedDigit()
                                                    .foregroundColor(Theme.faint)
                                                Image(systemName: "chevron.right").font(.system(size: 7.5, weight: .bold)).foregroundColor(Theme.faint.opacity(0.6))
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                            WatchBattleButton(war: war.id)
                                        }
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.coral.opacity(0.06)))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.coral.opacity(0.25), lineWidth: 0.8))
                            }
                            }

                            if app.nationDetailSectionIsVisible(.trade) {
                            if !tradePartners.isEmpty || n.isAlive {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text("TRADE & SHIPPING")
                                        .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                        .tracking(1.3)
                                        .foregroundColor(Theme.green)
                                    if n.isAlive {
                                        HStack(spacing: 6) {
                                            Image(systemName: shipping.level > 0 ? "ferry.fill" : "ferry")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundColor(shipping.level > 0 ? Theme.cyan : Theme.faint)
                                            if shipping.level > 0 {
                                                Text("Shipping level \(shipping.level) — \(shipping.levelName) · \(shipping.routeKind) up to \(Int(shipping.maxRouteDegrees.rounded()))°")
                                                    .foregroundColor(Theme.cyan)
                                                if shipping.hasPort, let plat = shipping.portLat, let plon = shipping.portLon {
                                                    Text(String(format: "· port %.1f°%@ %.1f°%@", abs(plat), plat >= 0 ? "N" : "S", abs(plon), plon >= 0 ? "E" : "W"))
                                                        .foregroundColor(Theme.faint)
                                                } else {
                                                    Text("· landlocked — no port")
                                                        .foregroundColor(Theme.coral.opacity(0.85))
                                                }
                                                if shipping.seaRoutes > 0 {
                                                    Text("· \(shipping.seaRoutes) sea \(shipping.seaRoutes == 1 ? "route" : "routes")")
                                                        .foregroundColor(Theme.green)
                                                }
                                            } else {
                                                Text("No shipping yet — research River Barges (Bronze Age) to open coastal sea routes")
                                                    .foregroundColor(Theme.faint)
                                            }
                                            Spacer(minLength: 0)
                                        }
                                        .font(.system(size: 9.0, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.68)
                                    }
                                    if tradePartners.isEmpty {
                                        Text("No trade partners yet — nations on the same landmass trade overland (even without a shared border); across water they need shipping and sea routes within range.")
                                            .font(.system(size: 8.8, weight: .medium))
                                            .foregroundColor(Theme.faint)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    ForEach(tradePartners, id: \.idx) { partner in
                                        let other = app.nations[partner.idx]
                                        let flow = flowByPartner[partner.idx]
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 6) {
                                                Circle().fill(other.color.uiColor).frame(width: 8, height: 8)
                                                Text(other.name)
                                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                                    .foregroundColor(Theme.text)
                                                if partner.sea {
                                                    TinyChip(text: "SEA ROUTE", color: Theme.cyan)
                                                } else if partner.overland {
                                                    TinyChip(text: "LAND ROUTE", color: Theme.amber)
                                                }
                                                CivProgressBar(fraction: partner.strength, color: Theme.green, height: 4)
                                                    .frame(width: 90)
                                                Text("\(Int((partner.strength * 100).rounded()))% link")
                                                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                                                    .monospacedDigit()
                                                    .foregroundColor(Theme.faint)
                                                Spacer()
                                                if let flow = flow {
                                                    Text("Exports \(formatResourceQty(flow.exportValue)) · Imports \(formatResourceQty(flow.importValue)) gold/day")
                                                        .font(.system(size: 8.6, weight: .semibold, design: .rounded))
                                                        .monospacedDigit()
                                                        .foregroundColor(Theme.faint)
                                                } else {
                                                    Text("trade lifts GDP and contentment")
                                                        .font(.system(size: 8.6, weight: .medium, design: .rounded))
                                                        .foregroundColor(Theme.faint.opacity(0.85))
                                                }
                                            }
                                            if let flow = flow {
                                                if !flow.exports.isEmpty {
                                                    Text("Exports → " + flow.exports.map { "\($0.type.displayName) \(formatResourceQty($0.amount)) u/day" }.joined(separator: " · "))
                                                        .font(.system(size: 8.8, weight: .semibold, design: .rounded))
                                                        .monospacedDigit()
                                                        .foregroundColor(Theme.green.opacity(0.92))
                                                        .fixedSize(horizontal: false, vertical: true)
                                                        .padding(.leading, 14)
                                                }
                                                if !flow.imports.isEmpty {
                                                    Text("Imports ← " + flow.imports.map { "\($0.type.displayName) \(formatResourceQty($0.amount)) u/day" }.joined(separator: " · "))
                                                        .font(.system(size: 8.8, weight: .semibold, design: .rounded))
                                                        .monospacedDigit()
                                                        .foregroundColor(Theme.amber)
                                                        .fixedSize(horizontal: false, vertical: true)
                                                        .padding(.leading, 14)
                                                }
                                                if flow.exports.isEmpty && flow.imports.isEmpty {
                                                    Text("no resource surpluses or shortages exchanged — link is diplomatic only")
                                                        .font(.system(size: 8.4, weight: .medium, design: .rounded))
                                                        .foregroundColor(Theme.faint.opacity(0.85))
                                                        .padding(.leading, 14)
                                                }
                                            }
                                        }
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.green.opacity(0.05)))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.green.opacity(0.2), lineWidth: 0.8))
                            }
                            }

                            if app.nationDetailSectionIsVisible(.military) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("MILITARY FORCES & WEAPONS")
                                        .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                        .tracking(1.3)
                                        .foregroundColor(Theme.faint)
                                    if let m = n.military {
                                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                                            CivStatTile(label: "Standing personnel", value: formatMilitaryCount(m.personnel), sub: m.eraName + " army", tint: Theme.text)
                                            CivStatTile(label: "Armed personnel", value: formatMilitaryCount(m.armedPersonnel), sub: String(format: "%.0f%% of the army", m.personnel > 0 ? m.armedPersonnel / m.personnel * 100 : 0), tint: Theme.green)
                                            CivStatTile(label: "Unarmed / support", value: formatMilitaryCount(m.unarmedPersonnel), sub: "logistics & auxiliaries", tint: Theme.dim)
                                            CivStatTile(label: "On horseback", value: formatMilitaryCount(m.onHorseback), sub: "cavalry & mounted troops", tint: Theme.amber)
                                            CivStatTile(label: "In tanks", value: formatMilitaryCount(m.inTanks), sub: "\(formatMilitaryCount(m.tanks)) tanks / armour", tint: Theme.amber)
                                            CivStatTile(label: "In aircraft", value: formatMilitaryCount(m.inAircraft), sub: "\(formatMilitaryCount(m.aircraft)) aircraft", tint: Theme.cyan)
                                            CivStatTile(label: "At sea", value: formatMilitaryCount(m.inShips), sub: "\(formatMilitaryCount(m.ships)) ships", tint: Theme.cyan)
                                            CivStatTile(label: "Artillery pieces", value: formatMilitaryCount(m.artilleryPieces), sub: "guns, howitzers & siege", tint: Theme.coral)
                                            CivStatTile(label: "Weapons in service", value: "\(m.weapons.count)", sub: "types across the army", tint: Theme.ar)
                                        }

                                        if n.hasTreasury, let l = n.armyLedger {
                                            Text("PAY, UPKEEP & PURCHASES")
                                                .font(.system(size: 7.6, weight: .heavy, design: .rounded))
                                                .tracking(1.0)
                                                .foregroundColor(Theme.faint)
                                                .padding(.top, 2)
                                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                                                CivStatTile(label: "Pay & upkeep", value: "\(goldText(l.upkeep))/day", sub: l.paid < 0.985 ? "only \(Int(l.paid * 100))% paid — soldiers leave" : "gold, paid in full", tint: l.paid < 0.985 ? Theme.coral : Theme.amber)
                                                CivStatTile(label: "Weapons & armour bought", value: "\(goldText(l.recruits + l.refits))/day", sub: l.refits > l.recruits ? "mostly re-equipping" : "kits for new soldiers", tint: Theme.amber)
                                                CivStatTile(label: "Ships & aircraft bought", value: "\(goldText(l.craft))/day", sub: l.craft > 0 ? "on the slips and in the works" : "nothing on order", tint: Theme.cyan)
                                                CivStatTile(label: "New soldiers", value: "\(formatMilitaryCount(l.hiredPerYear))/yr", sub: "equipped and taken on", tint: Theme.green)
                                                CivStatTile(label: "Leaving", value: "\(formatMilitaryCount(l.leftPerYear))/yr", sub: "retired, discharged or unpaid", tint: Theme.dim)
                                                CivStatTile(label: "Modern equipment", value: "\(Int((l.modern * 100).rounded()))%", sub: "budget keeps \(formatMilitaryCount(l.target))", tint: l.modern > 0.9 ? Theme.green : Theme.amber)
                                            }
                                        }

                                        let branches = CivilizationSimulation.branchStatus(n)
                                        Text("NAVY & AIR FORCE")
                                            .font(.system(size: 7.6, weight: .heavy, design: .rounded))
                                            .tracking(1.0)
                                            .foregroundColor(Theme.faint)
                                            .padding(.top, 2)
                                        ForEach([("ferry.fill", "Navy", n.navyShips, "ships", branches.navy), ("airplane", "Air Force", n.warplanes, "aircraft", branches.air)], id: \.1) { b in
                                            HStack(spacing: 7) {
                                                Image(systemName: b.0).font(.system(size: 11, weight: .semibold)).foregroundColor((b.2 ?? 0) >= 0.5 ? Theme.cyan : Theme.faint).frame(width: 18)
                                                VStack(alignment: .leading, spacing: 1) {
                                                    Text((b.2 ?? 0) >= 0.5 ? "\(b.1) · \(formatMilitaryCount((b.2 ?? 0).rounded())) \(b.3)" : b.1)
                                                        .font(.system(size: 10.2, weight: .bold, design: .rounded)).monospacedDigit().foregroundColor(Theme.text)
                                                    Text(b.4).font(.system(size: 8.6, weight: .medium, design: .rounded)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
                                                }
                                                Spacer(minLength: 0)
                                            }
                                            .padding(6)
                                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.cyan.opacity(0.05)))
                                        }

                                        Text("UNITS")
                                            .font(.system(size: 7.6, weight: .heavy, design: .rounded))
                                            .tracking(1.0)
                                            .foregroundColor(Theme.faint)
                                            .padding(.top, 2)
                                        ForEach(m.units) { u in
                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 5) {
                                                    Text(u.name)
                                                        .font(.system(size: 10.2, weight: .bold, design: .rounded))
                                                        .foregroundColor(Theme.text)
                                                    TinyChip(text: u.role.uppercased(), color: Theme.amber)
                                                    if u.outdated == true { TinyChip(text: "OLD WEAPONS", color: Theme.coral) }
                                                    if let eq = u.equipment, eq > 0 {
                                                        TinyChip(text: "\(formatMilitaryCount(eq)) \(u.movement == "Tank" ? "tanks" : (u.movement == "Aircraft" ? "aircraft" : (u.movement == "Ship" ? "ships" : "guns")))", color: Theme.cyan)
                                                    }
                                                    Spacer(minLength: 0)
                                                    Text("\(formatMilitaryCount(u.personnel)) personnel · \(formatMilitaryCount(u.armed)) armed")
                                                        .font(.system(size: 9.2, weight: .bold, design: .rounded))
                                                        .monospacedDigit()
                                                        .foregroundColor(Theme.green)
                                                }
                                                HStack(spacing: 5) {
                                                    Text("Movement: \(u.movement)")
                                                        .font(.system(size: 8.4, weight: .semibold, design: .rounded))
                                                        .foregroundColor(Theme.cyan)
                                                    Text("· Weapons: \(u.weapons)")
                                                        .font(.system(size: 8.4, weight: .medium, design: .rounded))
                                                        .foregroundColor(Theme.dim)
                                                        .lineLimit(2)
                                                        .fixedSize(horizontal: false, vertical: true)
                                                }
                                                if let up = u.upkeepEach, let price = u.kitCost {
                                                    Text("Upkeep \(goldText(up)) gold/day each, \(goldText(up * u.personnel)) in all · \(u.outdated == true ? "new weapons \(goldText(price)) gold each" : "a new soldier costs \(goldText(price)) gold to equip")")
                                                        .font(.system(size: 8.6, weight: .semibold, design: .rounded)).monospacedDigit().foregroundColor(Theme.amber)
                                                    if let kit = u.kit, !kit.isEmpty { Text(kit).font(.system(size: 8.2, weight: .medium, design: .rounded)).foregroundColor(Theme.faint).fixedSize(horizontal: false, vertical: true) }
                                                }
                                            }
                                            .padding(6)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.035)))
                                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.7))
                                        }

                                        Text("WEAPONS & EQUIPMENT IN SERVICE")
                                            .font(.system(size: 7.6, weight: .heavy, design: .rounded))
                                            .tracking(1.0)
                                            .foregroundColor(Theme.faint)
                                            .padding(.top, 2)
                                        Text(m.weapons.joined(separator: "  ·  "))
                                            .font(.system(size: 9.0, weight: .semibold, design: .rounded))
                                            .foregroundColor(Theme.amber)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Text("Every nation keeps a standing army of the unit types of its era. Soldiers are paid and maintained every day in peace (half as much again in war). A new soldier is taken on only when the treasury has bought the weapons, armour, horse or tank that go with the unit; the fallen and the retired have to be replaced the same way, units re-equip when a new era brings new arms, and unpaid soldiers leave. Armed personnel carry the listed weapons; unarmed personnel are support, logistics and auxiliaries. Mounted, tank, aircraft and ship crews are counted separately above.")
                                            .font(.system(size: 8.6, weight: .medium))
                                            .foregroundColor(Theme.faint)
                                            .lineSpacing(1.2)
                                            .fixedSize(horizontal: false, vertical: true)
                                    } else {
                                        Text("No military details recorded yet.")
                                            .font(.system(size: 9.2, weight: .medium))
                                            .foregroundColor(Theme.faint)
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.coral.opacity(0.04)))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.coral.opacity(0.18), lineWidth: 0.8))
                            }

                            if app.nationDetailSectionIsVisible(.cities) {
                            if !ownedCities.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("CITIES")
                                        .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                        .tracking(1.3)
                                        .foregroundColor(Theme.faint)
                                    ForEach(ownedCities) { c in
                                        Button(action: { app.openCityDetails(c.id) }) {
                                            HStack(spacing: 6) {
                                                Image(systemName: c.isCapital ? "star.fill" : "building.2.fill")
                                                    .font(.system(size: 9.5, weight: .semibold))
                                                    .foregroundColor(c.isCapital ? Theme.amber : Theme.cyan)
                                                    .frame(width: 14)
                                                if let l = c.leader { LeaderPortraitButton(leader: l, size: 26) { app.meetLeader(of: c.id) } }
                                                Text(c.name)
                                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                                    .foregroundColor(Theme.text)
                                                if c.founderIndex != c.ownerIndex {
                                                    Text("occupied")
                                                        .font(.system(size: 8, weight: .bold, design: .rounded))
                                                        .foregroundColor(Theme.coral.opacity(0.9))
                                                }
                                                Spacer()
                                                Text("\(formatCompactNumber(c.population)) people · GDP \(formatCompactNumber(c.gdp))")
                                                    .font(.system(size: 9, weight: .medium, design: .rounded))
                                                    .monospacedDigit()
                                                    .foregroundColor(Theme.faint)
                                                Image(systemName: "chevron.right").font(.system(size: 7.5, weight: .bold)).foregroundColor(Theme.faint.opacity(0.6))
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.04)))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
                            }
                            }
                        }
                        .padding(.top, 10)
                        .padding(.trailing, 4)
                    }
                    .frame(maxHeight: .infinity)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    /// List box of nation-detail information sections: check an item to show
    /// it, uncheck to hide it, and use ↑/↓ to sort the selected items.
    private var nationSectionList: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("INFORMATION LIST")
                .font(.system(size: 8.4, weight: .heavy, design: .rounded))
                .tracking(1.3)
                .foregroundColor(Theme.cyan)
            Text("Select what to show. Use ↑ ↓ to sort.")
                .font(.system(size: 8.2, weight: .medium))
                .foregroundColor(Theme.faint)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(NationDetailSection.allCases) { section in
                        let selected = app.nationDetailSectionIsVisible(section)
                        let order = app.nationDetailSections.firstIndex(of: section)
                        HStack(spacing: 3) {
                            Button(action: { app.toggleNationDetailSection(section) }) {
                                HStack(spacing: 5) {
                                    Image(systemName: selected ? "checkmark.square.fill" : "square")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundColor(selected ? Theme.cyan : Theme.faint)
                                    Image(systemName: section.icon)
                                        .font(.system(size: 8.5, weight: .semibold))
                                        .foregroundColor(selected ? Theme.amber : Theme.faint.opacity(0.7))
                                        .frame(width: 12)
                                    Text(section.title)
                                        .font(.system(size: 9.0, weight: selected ? .bold : .medium, design: .rounded))
                                        .foregroundColor(selected ? Theme.text : Theme.dim)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                    if let o = order {
                                        Text("#\(o + 1)")
                                            .font(.system(size: 8.0, weight: .heavy, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundColor(Theme.cyan)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if selected {
                                VStack(spacing: 1) {
                                    Button(action: { app.moveNationDetailSection(section, earlier: true) }) {
                                        Image(systemName: "chevron.up")
                                            .font(.system(size: 7.5, weight: .heavy))
                                            .foregroundColor(order == 0 ? Theme.faint.opacity(0.3) : Theme.dim)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(order == 0)
                                    Button(action: { app.moveNationDetailSection(section, earlier: false) }) {
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 7.5, weight: .heavy))
                                            .foregroundColor(order == app.nationDetailSections.count - 1 ? Theme.faint.opacity(0.3) : Theme.dim)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(order == app.nationDetailSections.count - 1)
                                }
                                .frame(width: 12)
                            }
                        }
                        .padding(.horizontal, 5)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(selected ? Theme.cyan.opacity(0.10) : Color.white.opacity(0.025)))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(selected ? Theme.cyan.opacity(0.28) : Color.white.opacity(0.05), lineWidth: 0.7))
                    }
                }
                .padding(.vertical, 1)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(9)
        .frame(width: 198)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
    }

    private func attrRow(_ name: String, _ value: Double, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Text(name)
                .font(.system(size: 8.8, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.dim)
                .lineLimit(1)
                .frame(width: 112, alignment: .leading)
            CivProgressBar(fraction: value, color: color, height: 3)
            Text("\(Int((value * 100).rounded()))")
                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(color)
                .frame(width: 20, alignment: .trailing)
        }
    }
}

// MARK: - City details dialog

struct CityDetailsDialog: View {
    @EnvironmentObject var app: AppState
    let cityID: UUID

    var body: some View {
        if let c = app.cities.first(where: { $0.id == cityID }) {
            let owner = (c.ownerIndex >= 0 && c.ownerIndex < app.nations.count) ? app.nations[c.ownerIndex] : nil
            let founder = (c.founderIndex >= 0 && c.founderIndex < app.nations.count) ? app.nations[c.founderIndex] : nil
            let ownerColor = owner?.color.uiColor ?? Theme.cyan
            let founderColor = founder?.color.uiColor ?? Theme.dim
            let occupied = c.founderIndex != c.ownerIndex
            let cityTaxRate = owner?.taxRate(in: c) ?? 0, taxed = owner?.hasTreasury ?? false
            let foodBasket = owner?.crops ?? []
            let defense = c.defense ?? (80.0 + c.population * 0.16 + (owner.map { min($0.bonuses.military, 6.0) * 45.0 + $0.attributes.strength * 80.0 } ?? 0))
            let prevNation: Nation? = {
                guard let idx = c.lastCapturedFromIndex, idx >= 0, idx < app.nations.count else { return nil }
                return app.nations[idx]
            }()

            ModalCard(width: 600, height: 700) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(ownerColor.opacity(0.24))
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(ownerColor.opacity(0.55), lineWidth: 1)
                            Image(systemName: c.isCapital ? "building.columns.fill" : "building.2.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(ownerColor)
                        }
                        .frame(width: 42, height: 42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.name)
                                .font(.system(size: 21, weight: .heavy, design: .rounded))
                                .foregroundColor(Theme.text)
                                .lineLimit(1)
                            HStack(spacing: 5) {
                                Circle().fill(ownerColor).frame(width: 8, height: 8)
                                Text(owner.map { "\($0.name) · \($0.government.displayName)" } ?? "Unclaimed")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundColor(Theme.dim)
                            }
                        }
                        Spacer(minLength: 4)
                        if c.isCapital { TinyChip(text: "CAPITAL", color: Theme.amber) }
                        if c.wasCapital && !c.isCapital { TinyChip(text: "FORMER CAPITAL", color: Theme.dim) }
                        if occupied { TinyChip(text: "OCCUPIED", color: Theme.coral) }
                        if (c.siegeProgress ?? 0) > 0 { TinyChip(text: "UNDER SIEGE", color: Theme.coral) }
                        ModalCloseButton { app.closeModal() }
                    }

                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 10) {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                                CivStatTile(label: "Population", value: formatCompactNumber(c.population), sub: "\(SettlementClass.classify(c.population).title.lowercased()) · level \(c.level)\(c.birthRate != nil ? " · \(formatAnnualGrowth((c.birthRate ?? 0) - (c.deathRate ?? 0)))" : "")")
                                CivStatTile(label: "City GDP", value: formatCompactNumber(c.gdp), sub: "gold per year", tint: Theme.amber)
                                CivStatTile(label: "City tax", value: taxed ? "\(Int((cityTaxRate * 100).rounded()))%" : "None", sub: !taxed ? "no taxation yet" : c.taxRate != nil ? "own rate set by AI" : "national rate", tint: Theme.amber)
                                CivStatTile(label: "Happiness", value: "\(Int(c.happiness.rounded()))%", sub: occupied ? "under occupation" : "content", tint: c.happiness > 68 ? Theme.green : (c.happiness > 42 ? Theme.text : Theme.coral))
                                CivStatTile(label: "Founded", value: civilYearLabel(elapsedDays: c.foundedDay), sub: "by \(founder?.name ?? "unknown founders")")
                                CivStatTile(label: "Food supply", value: String(format: "%.1f", c.foodShare), sub: "food per day")
                                CivStatTile(label: "Defense", value: formatCompactNumber(defense), sub: (c.siegeProgress ?? 0) > 0 ? "under siege" : (c.wallsName ?? "garrison · no walls"))
                            }

                            // City taxes and infrastructure expenses.
                            VStack(alignment: .leading, spacing: 4) {
                                Text("CITY FINANCES · GOLD PER DAY")
                                    .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                    .tracking(1.3)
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
                                let citySchoolUpkeep = infra.schools + infra.colleges + infra.universities
                                if citySchoolUpkeep > 0 { budgetLine("Schools, colleges & universities", value: citySchoolUpkeep, expense: true) }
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
                                Text(taxed ? "This city's taxes go into the national treasury, and its maintenance and built facilities (footpaths, roads, water, power, defences, schools, colleges, universities, hospitals, parks, banks, civic buildings and docks) are paid from the national treasury through daily upkeep and one-off construction costs. New facilities are built only when the treasury can pay; unpaid upkeep closes them. Higher city taxes push residents out (emigration) and lower births; lower taxes attract immigrants and raise births — the AI sets each city's rate to balance population between crowded and roomy cities. Other government expenses — military, administration, education, health care, religion/culture, law and order, welfare and science — are paid nationally and listed in the nation's Government Budget." : owner.map(noTreasuryText) ?? "")
                                    .font(.system(size: 8.7, weight: .medium))
                                    .foregroundColor(Theme.faint)
                                    .lineSpacing(1.2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.amber.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.amber.opacity(0.14), lineWidth: 0.8))

                            // Population & replacement.
                            VStack(alignment: .leading, spacing: 6) {
                                Text("POPULATION & ORIGINS")
                                    .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                    .tracking(1.3)
                                    .foregroundColor(Theme.faint)
                                if let br = c.birthRate, let dr = c.deathRate {
                                    HStack(spacing: 5) {
                                        Image(systemName: "figure.and.child.holdinghands")
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundColor(Theme.faint)
                                        Text(String(format: "Born %.1f%% a year · dying %.1f%% a year · net %+.2f%%/yr", br * 100, dr * 100, (br - dr) * 100))
                                            .font(.system(size: 9.4, weight: .semibold, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundColor((br - dr) >= 0 ? Theme.green : Theme.coral)
                                    }
                                }
                                if occupied {
                                    let ownerShare = clampd(1.0 - c.founderShare, 0, 1)
                                    HStack {
                                        Text("\(owner?.name ?? "Conquerors") \(Int((ownerShare * 100).rounded()))%")
                                            .font(.system(size: 10.2, weight: .bold, design: .rounded))
                                            .foregroundColor(ownerColor)
                                        Spacer()
                                        Text("Original \(founder?.name ?? "founders") \(Int((c.founderShare * 100).rounded()))%")
                                            .font(.system(size: 10.2, weight: .bold, design: .rounded))
                                            .foregroundColor(founderColor)
                                    }
                                    GeometryReader { geo in
                                        HStack(spacing: 1) {
                                            Rectangle().fill(ownerColor).frame(width: max(0, geo.size.width * CGFloat(ownerShare)))
                                            Rectangle().fill(founderColor.opacity(0.75))
                                        }
                                        .clipShape(Capsule())
                                    }
                                    .frame(height: 9)
                                    Text("Population replacement: \(Int((ownerShare * 100).rounded()))%. This city was founded by the \(founder?.name ?? "original") people, but under \(owner?.name ?? "new") rule settlers and assimilation gradually replace the original inhabitants.")
                                        .font(.system(size: 9.3, weight: .medium))
                                        .foregroundColor(Theme.faint)
                                        .lineSpacing(1.3)
                                        .fixedSize(horizontal: false, vertical: true)
                                } else {
                                    HStack {
                                        Text("Original population: \(Int((c.founderShare * 100).rounded()))% \(founder?.name ?? "founders")")
                                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                            .foregroundColor(founderColor)
                                        Spacer()
                                        if c.captureCount > 0 {
                                            Text("Recovered after occupation")
                                                .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                                                .foregroundColor(Theme.faint)
                                        }
                                    }
                                    CivProgressBar(fraction: c.founderShare, color: founderColor, height: 8)
                                    Text("The city still belongs to the people who founded it. Capture by another nation would begin replacing this population; recapture by the founders restores it.")
                                        .font(.system(size: 9.3, weight: .medium))
                                        .foregroundColor(Theme.faint)
                                        .lineSpacing(1.3)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if let absorbed = c.absorbedTowns, absorbed > 0 {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Absorbed \(absorbed) neighbouring \(absorbed == 1 ? "town" : "towns") as the city grew")
                                            .font(.system(size: 9.6, weight: .bold, design: .rounded))
                                            .foregroundColor(Theme.cyan)
                                        if let names = c.absorbedNames, !names.isEmpty {
                                            Text(names.joined(separator: " · "))
                                                .font(.system(size: 9.2, weight: .medium, design: .rounded))
                                                .foregroundColor(Theme.faint)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))

                            // Food and buildings.
                            VStack(alignment: .leading, spacing: 5) {
                                Text("FOOD, TRADE & BUILDINGS")
                                    .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                    .tracking(1.3)
                                    .foregroundColor(Theme.faint)
                                Text(foodBasket.isEmpty ? "Food basket: no harvests recorded" : "Food basket: " + foodBasket.joined(separator: ", "))
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundColor(Theme.green)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let mix = owner?.foodMix {
                                    Text(mix)
                                        .font(.system(size: 9.4, weight: .bold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundColor(Theme.cyan)
                                }
                                Text("The \(owner?.name ?? "owner") realm feeds this city from its farms, herds and fisheries according to the land, rivers, sea, altitude and daily weather; the city contributes GDP and taxes to the national treasury.")
                                    .font(.system(size: 9.2, weight: .medium))
                                    .foregroundColor(Theme.faint)
                                    .lineSpacing(1.2)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(c.buildings.joined(separator: "  ·  "))
                                    .font(.system(size: 10.2, weight: .semibold, design: .rounded))
                                    .foregroundColor(Theme.cyan)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))

                            // Capture history.
                            VStack(alignment: .leading, spacing: 4) {
                                Text("CONQUEST HISTORY")
                                    .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                    .tracking(1.3)
                                    .foregroundColor(Theme.faint)
                                if c.captureCount == 0 {
                                    Text("Never captured. It has been held by the \(founder?.name ?? "founders") since its founding.")
                                        .font(.system(size: 9.8, weight: .medium))
                                        .foregroundColor(Theme.faint)
                                } else {
                                    Text("Captured \(c.captureCount) \(c.captureCount == 1 ? "time" : "times"). Last captured\(prevNation.map { " from \($0.name)" } ?? "")\(c.lastCapturedDay.map { " in \(civilYearLabel(elapsedDays: $0))" } ?? "").")
                                        .font(.system(size: 10.2, weight: .semibold, design: .rounded))
                                        .foregroundColor(Theme.text)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text("Original founder: \(founder?.name ?? "unknown") · current owner: \(owner?.name ?? "none")")
                                        .font(.system(size: 9.3, weight: .medium))
                                        .foregroundColor(Theme.faint)
                                    if let tech = c.lastCapturedTech, !tech.isEmpty {
                                        Text("Research inherited by \(owner?.name ?? "the capturer") on capture: \(tech)")
                                            .font(.system(size: 9.6, weight: .bold, design: .rounded))
                                            .foregroundColor(Theme.cyan)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    if c.founderIndex != c.ownerIndex, let u = c.unrest, u > 0.06 {
                                        let oldN = (c.founderIndex >= 0 && c.founderIndex < app.nations.count) ? app.nations[c.founderIndex].name : (prevNation?.name ?? "the old nation")
                                        Text("Unrest in the \(oldN) quarters: \(Int((u * 100).rounded()))% — a large overextended empire may lose this city back to \(oldN).")
                                            .font(.system(size: 9.4, weight: .semibold, design: .rounded))
                                            .foregroundColor(Theme.amber)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    if let rd = c.lastRevoltDay, let ri = c.lastRevoltNationIndex, ri >= 0, ri < app.nations.count {
                                        Text("Revolted and returned to \(app.nations[ri].name) in \(civilYearLabel(elapsedDays: rd)).")
                                            .font(.system(size: 9.4, weight: .bold, design: .rounded))
                                            .foregroundColor(Theme.green)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
                        }
                        .padding(.top, 10)
                        .padding(.trailing, 4)
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }
}

// MARK: - Grant a free technology

struct GrantCard: View {
    @EnvironmentObject var app: AppState
    let nation: Nation
    let techIndex: Int

    var body: some View {
        let tech = TechTree.technologies[techIndex]
        let known = techIndex < nation.researched.count && nation.researched[techIndex]
        let pending = !known && (nation.gifted?.contains(techIndex) ?? false)
        let missing = TechTree.missing(for: tech, nation)
        let willActivate = missing.isEmpty
        let border: Color = known ? Theme.green.opacity(0.45) : (pending ? Theme.ar.opacity(0.7) : (willActivate ? Theme.cyan.opacity(0.35) : Color.white.opacity(0.07)))
        let bg: Color = known ? Theme.green.opacity(0.08) : (pending ? Theme.ar.opacity(0.13) : (willActivate ? Theme.cyan.opacity(0.07) : Color.white.opacity(0.032)))

        Button(action: { app.grantTechnology(techIndex) }) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tech.name)
                        .font(.system(size: 10.8, weight: .bold, design: .rounded))
                        .foregroundColor(known ? Theme.green.opacity(0.95) : Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("\(TechTree.eraName(tech.era)) · \(tech.category.title) · \(Int(tech.cost)) RP")
                        .font(.system(size: 8.4, weight: .medium, design: .rounded))
                        .foregroundColor(Theme.faint)
                        .lineLimit(1)
                    if !known && !pending {
                        Text(willActivate ? "Prerequisites met — active immediately" : "Needs: " + missing.prefix(3).joined(separator: ", ") + (missing.count > 3 ? "…" : ""))
                            .font(.system(size: 8.3, weight: .semibold, design: .rounded))
                            .foregroundColor(willActivate ? Theme.cyan : Theme.dim)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    } else if pending {
                        Text("Granted — waiting for its prerequisite chain")
                            .font(.system(size: 8.3, weight: .semibold, design: .rounded))
                            .foregroundColor(Theme.ar)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Text(known ? "KNOWN" : (pending ? "GRANTED" : "GIVE"))
                    .font(.system(size: 8.2, weight: .heavy, design: .rounded))
                    .tracking(0.6)
                    .foregroundColor(known ? Theme.green : (pending ? Theme.ar : Theme.cyan))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.07)))
                    .overlay(Capsule().strokeBorder((known ? Theme.green : (pending ? Theme.ar : Theme.cyan)).opacity(0.4), lineWidth: 0.7))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(bg))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(border, lineWidth: 0.8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Give \(tech.name) to \(nation.name) for free. If its prerequisites are missing it waits and activates the instant the chain is complete.")
    }
}

struct GrantTechnologyDialog: View {
    @EnvironmentObject var app: AppState

    private var nationIndex: Int? {
        guard let id = app.grantNationID else { return nil }
        return app.nations.firstIndex { $0.id == id }
    }

    var body: some View {
        if let idx = nationIndex {
            let nation = app.nations[idx]
            let rows = researchDisplayRows(nation: nation, search: app.grantSearch, eraFilter: app.grantEraFilter)
            let pending = (nation.gifted ?? []).sorted().filter { $0 >= 0 && $0 < TechTree.count && !nation.researched[$0] }

            ModalCard(width: 980, height: 720) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Image(systemName: "gift.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(Theme.ar)
                        Text("GRANT A TECHNOLOGY")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .tracking(1.6)
                            .foregroundColor(Theme.cyan)
                        Circle().fill(nation.color.uiColor).frame(width: 9, height: 9)
                        Text(nation.name)
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundColor(Theme.text)
                        if !nation.isAlive {
                            TinyChip(text: "FALLEN", color: Theme.coral)
                        }
                        Spacer(minLength: 0)
                        Button("Back to Nation") { app.closeGrantPicker() }
                            .buttonStyle(GhostButtonStyle(height: 26))
                        ModalCloseButton { app.closeModal() }
                    }

                    Text("Click any technology to give it to this nation for free. If the prerequisites are already known it works at once. If they are missing, the nation receives it but cannot use it — it activates the instant the prerequisite chain is complete.")
                        .font(.system(size: 9.6, weight: .medium))
                        .foregroundColor(Theme.dim)
                        .lineSpacing(1.25)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)

                    if !pending.isEmpty {
                        Text("Waiting for prerequisites: " + pending.map { TechTree.technologies[$0].name }.joined(separator: " · "))
                            .font(.system(size: 9.4, weight: .semibold, design: .rounded))
                            .foregroundColor(Theme.ar)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 5)
                    }

                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Theme.faint)
                            TextField("Search 561 technologies…", text: $app.grantSearch)
                                .civField()
                        }
                        .frame(width: 230)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 4) {
                                grantEraChip(title: "ALL ERAS", era: -1)
                                ForEach(0..<TechTree.eras.count, id: \.self) { era in
                                    grantEraChip(title: TechTree.eras[era], era: era)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .padding(.top, 9)

                    ScrollView(.vertical, showsIndicators: true) {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            if rows.isEmpty {
                                Text("No technologies match this search.")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(Theme.faint)
                                    .padding(.top, 24)
                                    .frame(maxWidth: .infinity)
                            }
                            ForEach(rows) { row in
                                switch row {
                                case .header(let era, let shown, let total):
                                    HStack(spacing: 6) {
                                        Text(TechTree.eras[era].uppercased())
                                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                            .tracking(1.6)
                                            .foregroundColor(Theme.cyan.opacity(0.9))
                                        Text("\(shown) of \(total) shown")
                                            .font(.system(size: 8.4, weight: .medium, design: .rounded))
                                            .foregroundColor(Theme.faint)
                                        Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                                    }
                                    .padding(.top, 6)
                                case .pair(let a, let b):
                                    HStack(spacing: 6) {
                                        GrantCard(nation: nation, techIndex: a)
                                        if let b = b {
                                            GrantCard(nation: nation, techIndex: b)
                                        } else {
                                            Color.clear.frame(maxWidth: .infinity)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .frame(maxHeight: .infinity)
                    .padding(.top, 6)

                    HStack(spacing: 8) {
                        Image(systemName: "gift.fill").font(.system(size: 9, weight: .bold)).foregroundColor(Theme.ar)
                        Text(app.grantNotice ?? "Known technologies are marked KNOWN; a granted technology that is still locked is marked GRANTED.")
                            .foregroundColor(app.grantNotice?.contains("granted") == true ? Theme.ar : (app.grantNotice != nil ? Theme.dim : Theme.faint))
                            .lineLimit(2)
                            .minimumScaleFactor(0.72)
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 9.4, weight: .semibold, design: .rounded))
                    .padding(.top, 7)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    private func grantEraChip(title: String, era: Int) -> some View {
        let selected = app.grantEraFilter == era
        return Button(action: { app.setGrantEraFilter(era) }) {
            Text(title)
                .font(.system(size: 9.3, weight: .bold, design: .rounded))
                .foregroundColor(selected ? Color(red: 0.03, green: 0.09, blue: 0.14) : Theme.dim)
                .padding(.horizontal, 8)
                .frame(height: 23)
                .background(Capsule().fill(selected ? AnyShapeStyle(LinearGradient(colors: [Theme.cyan, Theme.blue], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.white.opacity(0.06))))
                .overlay(Capsule().strokeBorder(Color.white.opacity(selected ? 0.25 : 0.06), lineWidth: 0.7))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - War details dialog

struct WarSideCard: View {
    let role: String
    let nation: Nation
    let troops: Double
    let deaths: Double
    let militaryTech: (count: Int, bonus: Double, era: Int)
    let power: Double
    let regionsTaken: Int
    let citiesTaken: Int
    let isLeader: Bool
    let homeTerrain: String
    let battleTerrain: String
    let familiarTerrain: Bool
    let terrainBonus: Double
    var shipsLost: Double = 0
    var planesLost: Double = 0

    var body: some View {
        let col = nation.color.uiColor
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Circle().fill(col).frame(width: 14, height: 14).overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                Text(nation.name)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 2)
                TinyChip(text: role, color: role == "ATTACKER" ? Theme.coral : Theme.cyan)
            }
            if isLeader {
                TinyChip(text: "WINNING", color: Theme.green)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("HOME TERRAIN (CAPITAL AREA)")
                    .font(.system(size: 8.2, weight: .bold, design: .rounded))
                    .tracking(1.1)
                    .foregroundColor(Theme.faint)
                Text(homeTerrain)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.text)
                if familiarTerrain {
                    Text(String(format: "Familiar ground — battle is on %@: +%.0f%% advantage", battleTerrain, terrainBonus * 100))
                        .font(.system(size: 8.8, weight: .bold, design: .rounded))
                        .foregroundColor(Theme.green)
                } else {
                    Text("Battle is on \(battleTerrain) — not the home ground, no advantage")
                        .font(.system(size: 8.8, weight: .semibold, design: .rounded))
                        .foregroundColor(Theme.faint)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill((familiarTerrain ? Theme.green : Color.white).opacity(familiarTerrain ? 0.08 : 0.04)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder((familiarTerrain ? Theme.green : Color.clear).opacity(0.3), lineWidth: 0.8))
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 2) {
                Text("PEOPLE STILL FIGHTING")
                    .font(.system(size: 8.2, weight: .bold, design: .rounded))
                    .tracking(1.1)
                    .foregroundColor(Theme.faint)
                Text(formatCompactNumber(troops))
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.coral)
                Text("Fallen in battle: \(formatCompactNumber(deaths)) — subtracted from the population")
                    .font(.system(size: 8.8, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.faint)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.04)))

            VStack(alignment: .leading, spacing: 2) {
                Text("MILITARY TECHNOLOGY")
                    .font(.system(size: 8.2, weight: .bold, design: .rounded))
                    .tracking(1.1)
                    .foregroundColor(Theme.faint)
                Text(TechTree.eraName(min(max(militaryTech.era, 0), TechTree.eras.count - 1)))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.text)
                Text("\(militaryTech.count) military advances · \(String(format: "%+.0f", militaryTech.bonus * 100))% military bonus")
                    .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.dim)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.04)))

            VStack(alignment: .leading, spacing: 2) {
                Text("NAVY & AIR FORCE")
                    .font(.system(size: 8.2, weight: .bold, design: .rounded))
                    .tracking(1.1)
                    .foregroundColor(Theme.faint)
                let ships = (nation.navyShips ?? 0).rounded(), planes = (nation.warplanes ?? 0).rounded()
                Text(ships + planes > 0 ? "\(formatCompactNumber(ships)) \(ships.rounded() == 1 ? "ship" : "ships") · \(formatCompactNumber(planes)) aircraft" : "None yet")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(ships + planes > 0 ? Theme.cyan : Theme.dim)
                Text("Lost: \(formatCompactNumber(shipsLost.rounded())) \(shipsLost.rounded() == 1 ? "ship" : "ships") · \(formatCompactNumber(planesLost.rounded())) aircraft")
                    .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.dim)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.04)))

            VStack(alignment: .leading, spacing: 2) {
                Text("MILITARY STRENGTH")
                    .font(.system(size: 8.2, weight: .bold, design: .rounded))
                    .tracking(1.1)
                    .foregroundColor(Theme.faint)
                Text(formatCompactNumber(power))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.amber)
                Text("\(regionsTaken) regions · \(citiesTaken) cities taken")
                    .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.dim)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.04)))
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(col.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(col.opacity(isLeader ? 0.65 : 0.3), lineWidth: isLeader ? 1.3 : 0.8))
    }
}

struct WarDetailsDialog: View {
    @EnvironmentObject var app: AppState

    private var warIndex: Int? {
        guard let id = app.warDetailsID else { return nil }
        return app.civWars.firstIndex { $0.id == id }
    }

    var body: some View {
        if let wi = warIndex {
            let war = app.civWars[wi]
            let atkOK = war.attacker >= 0 && war.attacker < app.nations.count
            let defOK = war.defender >= 0 && war.defender < app.nations.count
            let atk = atkOK ? app.nations[war.attacker] : nil
            let def = defOK ? app.nations[war.defender] : nil
            let terrain = app.warTerrainInfo(war)
            let assess = app.warAssessment(war)
            let pAtk = atkOK ? CivilizationSimulation.militaryPowerPreview(app.nations[war.attacker], index: war.attacker, wars: app.civWars) : 0
            let pDef = defOK ? CivilizationSimulation.militaryPowerPreview(app.nations[war.defender], index: war.defender, wars: app.civWars) : 0
            let techAtk = atkOK ? CivilizationSimulation.militaryTechInfo(app.nations[war.attacker]) : (0, 0, 0)
            let techDef = defOK ? CivilizationSimulation.militaryTechInfo(app.nations[war.defender]) : (0, 0, 0)
            let troopsAtk = CivilizationSimulation.warTroops(war, nation: war.attacker)
            let troopsDef = CivilizationSimulation.warTroops(war, nation: war.defender)
            let elapsedDays = max(0, app.civilDays - war.startDay)
            let years = elapsedDays / 365.2425
            let totalScore = assess.attackerScore + assess.defenderScore
            let atkShare = totalScore > 0 ? assess.attackerScore / totalScore : 0.5
            let leaderName: String? = assess.leader.flatMap { l in (l >= 0 && l < app.nations.count) ? app.nations[l].name : nil }

            let sky = app.warSeaAirInfo(war)
            ModalCard(width: 640, height: 745) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 9) {
                        Text("⚔")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(Theme.coral)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("WAR IN PROGRESS")
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .tracking(1.6)
                                .foregroundColor(Theme.cyan)
                            Text("\(atk?.name ?? "?") vs \(def?.name ?? "?") · started \(civilYearLabel(elapsedDays: war.startDay))" + (years >= 1 ? String(format: " · %.1f years of fighting", years) : String(format: " · %.0f days of fighting", elapsedDays)))
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.dim)
                        }
                        Spacer(minLength: 0)
                        WatchBattleButton(war: war.id, large: true).frame(width: 168)
                        ModalCloseButton { app.closeModal() }
                    }

                    // Why the war happened / why the people fight.
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: "scroll.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Theme.coral)
                            .padding(.top, 1)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("WHY THEY FOUGHT")
                                .font(.system(size: 8.2, weight: .bold, design: .rounded))
                                .tracking(1.3)
                                .foregroundColor(Theme.coral)
                            Text(war.cause ?? "Long-standing rivalry and ambition led the two peoples to war.")
                                .font(.system(size: 10.0, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.text.opacity(0.92))
                                .lineSpacing(1.2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.coral.opacity(0.07)))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.coral.opacity(0.25), lineWidth: 0.8))
                    .padding(.top, 10)

                    // Who is winning.
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            Text("WHO IS WINNING")
                                .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                .tracking(1.3)
                                .foregroundColor(Theme.faint)
                            Spacer()
                            if let leaderName {
                                Text("\(leaderName) is winning · \(Int((assess.margin * 100).rounded()))% edge")
                                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                                    .foregroundColor(Theme.green)
                            } else {
                                Text("Evenly matched — stalemate")
                                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                                    .foregroundColor(Theme.amber)
                            }
                        }
                        GeometryReader { geo in
                            HStack(spacing: 2) {
                                RoundedRectangle(cornerRadius: 2).fill((atk?.color.uiColor ?? Theme.cyan).opacity(0.9))
                                    .frame(width: max(0, geo.size.width * CGFloat(atkShare) - 1))
                                RoundedRectangle(cornerRadius: 2).fill((def?.color.uiColor ?? Theme.coral).opacity(0.9))
                            }
                            .clipShape(Capsule())
                        }
                        .frame(height: 10)
                        HStack(spacing: 6) {
                            Text(String(format: "%@ %.0f%%", atk?.name ?? "Attacker", atkShare * 100))
                                .font(.system(size: 9.6, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(atk?.color.uiColor ?? Theme.cyan)
                            Spacer()
                            Text(String(format: "%.0f%% %@", (1 - atkShare) * 100, def?.name ?? "Defender"))
                                .font(.system(size: 9.6, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(def?.color.uiColor ?? Theme.coral)
                        }
                        Text("Winning is judged from current military strength, home-terrain familiarity on the battlefield (\(terrain.battleTerrain)), command of the sea and sky, and the regions and cities each side has taken." + (sky.coastal && abs(sky.sea) > 0.05 ? " \((sky.sea > 0 ? atk : def)?.name ?? "") rules the sea." : "") + (abs(sky.air) > 0.05 ? " \((sky.air > 0 ? atk : def)?.name ?? "") rules the sky." : ""))
                            .font(.system(size: 8.8, weight: .medium))
                            .foregroundColor(Theme.faint)
                    }
                    .padding(11)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.045)))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.065), lineWidth: 0.8))
                    .padding(.top, 10)

                    HStack(alignment: .top, spacing: 8) {
                        if let atk {
                            WarSideCard(role: "ATTACKER", nation: atk, troops: troopsAtk, deaths: war.deathsAttacker ?? 0, militaryTech: techAtk, power: pAtk, regionsTaken: war.cellsTakenByAttacker, citiesTaken: war.citiesTakenByAttacker, isLeader: assess.leader == war.attacker, homeTerrain: terrain.attackerHomeTerrain, battleTerrain: terrain.battleTerrain, familiarTerrain: terrain.attackerFamiliar, terrainBonus: terrain.attackerBonus, shipsLost: war.shipsLostAttacker ?? 0, planesLost: war.planesLostAttacker ?? 0)
                        }
                        if let def {
                            WarSideCard(role: "DEFENDER", nation: def, troops: troopsDef, deaths: war.deathsDefender ?? 0, militaryTech: techDef, power: pDef, regionsTaken: war.cellsTakenByDefender, citiesTaken: war.citiesTakenByDefender, isLeader: assess.leader == war.defender, homeTerrain: terrain.defenderHomeTerrain, battleTerrain: terrain.battleTerrain, familiarTerrain: terrain.defenderFamiliar, terrainBonus: terrain.defenderBonus, shipsLost: war.shipsLostDefender ?? 0, planesLost: war.planesLostDefender ?? 0)
                        }
                    }
                    .padding(.top, 10)

                    Text("The crossed swords on the globe mark this war's front line. Click them again at any time to see how the fighting is going.")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(Theme.faint)
                        .lineSpacing(1.2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 9)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }
}

// MARK: - Resource deposit details dialog

struct ResourceDetailsDialog: View {
    @EnvironmentObject var app: AppState
    let depositID: UUID

    private func coord(_ v: Double, pos: String, neg: String) -> String {
        String(format: "%.1f°%@", abs(v), v >= 0 ? pos : neg)
    }

    var body: some View {
        if let deposit = app.resources.first(where: { $0.id == depositID }) {
            let ownerIdx = app.depositOwnerIndex(depositID)
            let owner: Nation? = ownerIdx.flatMap { ($0 >= 0 && $0 < app.nations.count) ? app.nations[$0] : nil }
            let pct = Int((deposit.concentration * 100).rounded())
            let initial = deposit.initialUnits
            let remaining = deposit.remainingUnits
            let mined = max(0, initial - remaining)
            let norm = clampd((deposit.concentration - 0.01) / 0.99, 0, 1)
            let col = deposit.type.uiColor
            let minEra = min(max(deposit.type.minimumEra, 0), TechTree.eras.count - 1)

            ModalCard(width: 560, height: 520) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(col.opacity(0.22))
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(col.opacity(0.6), lineWidth: 1)
                            Image(systemName: deposit.type.symbolName)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(col)
                        }
                        .frame(width: 38, height: 38)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("RESOURCE DEPOSIT")
                                .font(.system(size: 8.6, weight: .bold, design: .rounded))
                                .tracking(1.3)
                                .foregroundColor(Theme.faint)
                            Text(deposit.type.displayName)
                                .font(.system(size: 20, weight: .heavy, design: .rounded))
                                .foregroundColor(Theme.text)
                            Text("\(deposit.type.category.title) · \(coord(deposit.lat, pos: "N", neg: "S")) \(coord(deposit.lon, pos: "E", neg: "W"))")
                                .font(.system(size: 9.8, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.dim)
                        }
                        Spacer(minLength: 0)
                        TinyChip(text: deposit.isDepleted ? "EXHAUSTED" : "ACTIVE", color: deposit.isDepleted ? Theme.coral : Theme.green)
                        ModalCloseButton { app.closeModal() }
                    }

                    // Resource level editor.
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("RESOURCE LEVEL")
                                .font(.system(size: 8.4, weight: .bold, design: .rounded))
                                .tracking(1.3)
                                .foregroundColor(Theme.faint)
                            Spacer()
                            Text("\(pct)%")
                                .font(.system(size: 16, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(col)
                        }
                        NeonSlider(value: norm, color: col) { t in
                            let raw = 0.01 + 0.99 * t
                            let rounded = (raw * 100).rounded() / 100
                            app.setResourceDepositLevel(deposit.id, concentration: clampd(rounded, 0.01, 1.0))
                        }
                        HStack(spacing: 6) {
                            Text("1% = 80,000 units · 100% = 8,000,000 units")
                                .font(.system(size: 9.0, weight: .medium, design: .rounded))
                                .foregroundColor(Theme.faint)
                            Spacer()
                            Button("−5%") { app.setResourceDepositLevel(deposit.id, concentration: max(0.01, Double(pct - 5) / 100)) }
                                .buttonStyle(GhostButtonStyle(height: 22))
                            Button("+5%") { app.setResourceDepositLevel(deposit.id, concentration: min(1.0, Double(pct + 5) / 100)) }
                                .buttonStyle(GhostButtonStyle(height: 22))
                            Button("100%") { app.setResourceDepositLevel(deposit.id, concentration: 1.0) }
                                .buttonStyle(GhostButtonStyle(height: 22))
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(col.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(col.opacity(0.28), lineWidth: 0.8))

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                        CivStatTile(label: "Registered amount", value: formatResourceQty(initial), sub: "8,000,000 × \(pct)% units", tint: col)
                        CivStatTile(label: "Remaining", value: formatResourceQty(remaining), sub: "units left in the ground", tint: remaining > 0.5 ? Theme.cyan : Theme.coral)
                        CivStatTile(label: "Mined so far", value: formatResourceQty(mined), sub: "units taken out", tint: Theme.amber)
                        CivStatTile(label: "Value", value: formatResourceQty(deposit.type.baseValue), sub: "gold per unit · \(formatResourceQty(remaining * deposit.type.baseValue)) gold left")
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text("CONTROLLED BY")
                                .font(.system(size: 8.2, weight: .bold, design: .rounded))
                                .tracking(1.1)
                                .foregroundColor(Theme.faint)
                            Spacer()
                            if let owner {
                                Circle().fill(owner.color.uiColor).frame(width: 8, height: 8)
                                Text("\(owner.name) — \(owner.government.displayName)")
                                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                    .foregroundColor(Theme.text)
                            } else {
                                Text("Unclaimed wilderness — no nation works this deposit")
                                    .font(.system(size: 10.2, weight: .semibold, design: .rounded))
                                    .foregroundColor(Theme.faint)
                            }
                        }
                        Text("A nation mines this deposit only while the cell lies inside its borders and its era can use \(deposit.type.displayName) (from \(TechTree.eraName(minEra))). Right-click the resource node on the globe for Details or to gift a technology to the controlling nation; changing the level re-registers the amount as 8,000,000 units × level (full).")
                            .font(.system(size: 9.2, weight: .medium))
                            .foregroundColor(Theme.faint)
                            .lineSpacing(1.25)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.04)))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }
}

// MARK: - Manufacturing list dialog

struct ManufacturingDialog: View {
    @EnvironmentObject var app: AppState
    let nationID: UUID

    private func eraOf(_ item: ManufacturedItem) -> String {
        TechTree.eraName(min(max(item.era, 0), TechTree.eras.count - 1))
    }

    var body: some View {
        if let nation = app.nations.first(where: { $0.id == nationID }) {
            let states = nation.manufactured ?? [:]
            let imports = nation.manufacturedImports ?? [:]
            let listedIds = Set(states.keys)
            let active = states.values.filter { $0.researchLeft <= 0 }
            let researchingCount = states.values.filter { $0.researchLeft > 0 }.count
            let avgLevel = active.isEmpty ? 0 : active.reduce(0.0) { $0 + Double($1.level) } / Double(active.count)
            let exportUnits = states.values.reduce(0.0) { $0 + $1.exported }
            let exportValue = states.reduce(0.0) { $0 + $1.value.exported * $1.value.exportPrice }
            let importUnits = imports.values.reduce(0.0) { $0 + $1 }
            let importValue = imports.reduce(0.0) { sum, pair in
                let item = ManufacturingCatalog.items[min(max(pair.key, 0), ManufacturingCatalog.count - 1)]
                let price = states[pair.key]?.exportPrice ?? item.baseCost * 1.12
                return sum + pair.value * price
            }
            let q = app.manufacturingSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let filtered: [ManufacturedItem] = ManufacturingCatalog.items.filter { item in
                if app.manufacturingOnlyUnlocked && !listedIds.contains(item.index) { return false }
                if !q.isEmpty && !(item.name + " " + item.category + " " + eraOf(item)).lowercased().contains(q) { return false }
                return true
            }
            let shown = Array(filtered.prefix(180))

            ModalCard(width: 1280, height: 760) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "gearshape.2.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(Theme.cyan)
                        Text("MANUFACTURING LIST")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .tracking(1.6)
                            .foregroundColor(Theme.cyan)
                        Circle().fill(nation.color.uiColor).frame(width: 9, height: 9)
                        Text(nation.name)
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundColor(Theme.text)
                        TinyChip(text: "2,500 ITEMS", color: Theme.ar)
                        Spacer(minLength: 0)
                        Button("Back to Nation") { app.openNationDetails(nation.id) }
                            .buttonStyle(GhostButtonStyle(height: 24))
                        ModalCloseButton { app.closeModal() }
                    }

                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass").font(.system(size: 10, weight: .semibold)).foregroundColor(Theme.faint)
                            TextField("Search items, categories, eras…", text: $app.manufacturingSearch).civField()
                        }
                        .frame(width: 280)
                        Button(app.manufacturingOnlyUnlocked ? "Showing unlocked" : "Showing all 2,500") {
                            app.manufacturingOnlyUnlocked.toggle()
                        }
                        .buttonStyle(GhostButtonStyle(height: 24))
                        Text("\(listedIds.count) current items · \(active.count) in production · \(researchingCount) researching")
                            .font(.system(size: 9.4, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(Theme.dim)
                        Spacer(minLength: 0)
                    }

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                        CivStatTile(label: "Current items", value: "\(listedIds.count)", sub: "newer items replace older lines", tint: Theme.cyan)
                        CivStatTile(label: "Average experience", value: String(format: "%.1f", avgLevel), sub: "level across active goods", tint: Theme.amber)
                        CivStatTile(label: "Manufactured exports", value: formatResourceQty(exportUnits) + " u/day", sub: "\(formatResourceQty(exportValue)) gold/day", tint: Theme.green)
                        CivStatTile(label: "Manufactured imports", value: formatResourceQty(importUnits) + " u/day", sub: "\(formatResourceQty(importValue)) gold/day", tint: Theme.ar)
                    }

                    Text("Each item unlocks from a technology, takes a small research time to learn, then is produced daily. When a newer item in the same product line finishes its research and enters production, the older superseded item is dropped from the list. Longer production and larger populations build its experience level; experience and local input resources lower its production cost and export price, so other nations prefer a country's goods when it is more experienced and cheaper. Local goods are cheaper than imports unless another country produces them more affordably; deficits are bought along trade links, paid for with exports or the treasury.")
                        .font(.system(size: 8.9, weight: .medium))
                        .foregroundColor(Theme.faint)
                        .lineSpacing(1.2)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Text("ITEM").frame(width: 300, alignment: .leading)
                        Text("ERA / CATEGORY").frame(width: 170, alignment: .leading)
                        Text("INPUTS").frame(width: 190, alignment: .leading)
                        Text("EXPERIENCE").frame(width: 132, alignment: .leading)
                        Text("OUTPUT").frame(width: 72, alignment: .trailing)
                        Text("SURPLUS").frame(width: 72, alignment: .trailing)
                        Text("COST").frame(width: 60, alignment: .trailing)
                        Text("PRICE").frame(width: 60, alignment: .trailing)
                        Text("IMPORT").frame(width: 68, alignment: .trailing)
                    }
                    .font(.system(size: 7.8, weight: .heavy, design: .rounded))
                    .tracking(0.8)
                    .foregroundColor(Theme.faint)
                    .padding(.horizontal, 7)
                    .padding(.top, 2)

                    ScrollView(.vertical, showsIndicators: true) {
                        LazyVStack(spacing: 2) {
                            ForEach(shown, id: \.index) { item in
                                let unlocked = item.techIndex < nation.researched.count && nation.researched[item.techIndex]
                                let st = states[item.index]
                                let imported = imports[item.index] ?? 0
                                let superseded = unlocked && st == nil
                                HStack(spacing: 8) {
                                    HStack(spacing: 5) {
                                        Image(systemName: !unlocked ? "lock.fill" : (superseded ? "archivebox" : ((st?.researchLeft ?? 0) > 0 ? "hourglass" : "cube.fill")))
                                            .font(.system(size: 8.5, weight: .semibold))
                                            .foregroundColor(!unlocked ? Theme.faint : (superseded ? Theme.faint.opacity(0.7) : ((st?.researchLeft ?? 0) > 0 ? Theme.amber : Theme.green)))
                                            .frame(width: 12)
                                        VStack(alignment: .leading, spacing: 0) {
                                            Text(item.name)
                                                .font(.system(size: 9.4, weight: .semibold, design: .rounded))
                                                .foregroundColor(unlocked && !superseded ? Theme.text : Theme.faint)
                                                .lineLimit(1)
                                            Text(superseded ? "superseded by a newer item — no longer needed" : (item.researchDays > 0 ? String(format: "item research %.1f d", item.researchDays) : ""))
                                                .font(.system(size: 7.4, weight: .medium, design: .rounded))
                                                .foregroundColor(Theme.faint.opacity(0.8))
                                        }
                                    }
                                    .frame(width: 300, alignment: .leading)
                                    Text(eraOf(item) + " · " + item.category)
                                        .font(.system(size: 8.2, weight: .medium, design: .rounded))
                                        .foregroundColor(Theme.dim)
                                        .lineLimit(1)
                                        .frame(width: 170, alignment: .leading)
                                    Text(item.inputSummary)
                                        .font(.system(size: 8.0, weight: .medium, design: .rounded))
                                        .foregroundColor(Theme.faint)
                                        .lineLimit(1)
                                        .frame(width: 190, alignment: .leading)
                                    if let s = st, s.researchLeft <= 0 {
                                        HStack(spacing: 4) {
                                            Text("Lv \(s.level)")
                                                .font(.system(size: 8.6, weight: .bold, design: .rounded))
                                                .foregroundColor(Theme.amber)
                                                .frame(width: 34, alignment: .leading)
                                            CivProgressBar(fraction: min(1, s.experience / max(5.0 * pow(Double(s.level + 1), 2), 1)), color: Theme.amber, height: 3)
                                        }
                                        .frame(width: 132, alignment: .leading)
                                    } else if let s = st {
                                        Text(String(format: "research %.1f d", s.researchLeft))
                                            .font(.system(size: 8.2, weight: .semibold, design: .rounded))
                                            .foregroundColor(Theme.amber)
                                            .frame(width: 132, alignment: .leading)
                                    } else {
                                        Text(superseded ? "superseded" : (unlocked ? "—" : "locked"))
                                            .font(.system(size: 8.2, weight: .medium, design: .rounded))
                                            .foregroundColor(Theme.faint)
                                            .frame(width: 132, alignment: .leading)
                                    }
                                    Text(st.map { formatResourceQty($0.produced) } ?? "—")
                                        .font(.system(size: 8.4, weight: .semibold, design: .rounded)).monospacedDigit()
                                        .foregroundColor(Theme.text.opacity(0.9))
                                        .frame(width: 72, alignment: .trailing)
                                    Text(st.map { formatResourceQty($0.surplus + $0.exported) } ?? "—")
                                        .font(.system(size: 8.4, weight: .semibold, design: .rounded)).monospacedDigit()
                                        .foregroundColor(((st?.surplus ?? 0) + (st?.exported ?? 0)) > 0.005 ? Theme.green : Theme.faint)
                                        .frame(width: 72, alignment: .trailing)
                                    Text(st.map { String(format: "%.2f", $0.cost) } ?? "—")
                                        .font(.system(size: 8.4, weight: .semibold, design: .rounded)).monospacedDigit()
                                        .foregroundColor(Theme.cyan)
                                        .frame(width: 60, alignment: .trailing)
                                    Text(st.map { String(format: "%.2f", $0.exportPrice) } ?? "—")
                                        .font(.system(size: 8.4, weight: .semibold, design: .rounded)).monospacedDigit()
                                        .foregroundColor(Theme.green.opacity(0.9))
                                        .frame(width: 60, alignment: .trailing)
                                    Text(imported > 0.005 ? formatResourceQty(imported) : "—")
                                        .font(.system(size: 8.4, weight: .semibold, design: .rounded)).monospacedDigit()
                                        .foregroundColor(imported > 0.005 ? Theme.ar : Theme.faint)
                                        .frame(width: 68, alignment: .trailing)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(item.era % 2 == 0 ? Color.white.opacity(0.035) : Color.clear))
                            }
                        }
                        .padding(.bottom, 4)
                    }
                    .frame(maxHeight: .infinity)

                    if filtered.count > shown.count {
                        Text("Showing the first \(shown.count) of \(filtered.count) matching items — use search or the unlocked/all toggle to narrow the list.")
                            .font(.system(size: 8.4, weight: .medium, design: .rounded))
                            .foregroundColor(Theme.faint)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }
}

// MARK: - All-nations comparison dialog

struct NationComparisonDialog: View {
    @EnvironmentObject var app: AppState

    private func clickSortColumn(_ column: NationCompareSortColumn, metric: NationCompareMetric) {
        switch column {
        case .nation:
            if app.compareSortColumn == .nation {
                app.compareSortAscending.toggle()
            } else {
                app.compareSortColumn = .nation
                app.compareSortAscending = true
            }
        case .metric:
            if app.compareSortColumn == .metric {
                app.compareSortAscending.toggle()
            } else {
                app.compareSortColumn = .metric
                app.compareSortAscending = !metric.higherIsBetter
            }
        case .rank:
            // Rank is derived from the metric; clicking # restores best → worst.
            app.compareSortColumn = .metric
            app.compareSortAscending = !metric.higherIsBetter
        }
    }

    private func sortArrow(_ column: NationCompareSortColumn) -> String {
        guard app.compareSortColumn == column else { return "↕" }
        return app.compareSortAscending ? "▲" : "▼"
    }

    var body: some View {
        let metric = app.compareMetric
        let founded: [(idx: Int, nation: Nation)] = app.nations.enumerated().compactMap { (idx, n) in
            n.isFounded ? (idx, n) : nil
        }
        let rawRows: [(idx: Int, nation: Nation, value: Double)] = founded.map { item in
            (item.idx, item.nation, metric.value(nation: item.nation, index: item.idx, app: app))
        }
        let rows: [(idx: Int, nation: Nation, value: Double)] = rawRows.sorted { a, b in
            switch app.compareSortColumn {
            case .nation:
                let cmp = a.nation.name.localizedCaseInsensitiveCompare(b.nation.name)
                if cmp != .orderedSame {
                    return app.compareSortAscending ? cmp == .orderedAscending : cmp == .orderedDescending
                }
                return a.value > b.value
            case .metric, .rank:
                if abs(a.value - b.value) > 1e-9 {
                    return app.compareSortAscending ? a.value < b.value : a.value > b.value
                }
                return a.nation.name.localizedCaseInsensitiveCompare(b.nation.name) == .orderedAscending
            }
        }

        ModalCard(width: 760, height: 780) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Theme.cyan)
                    Text("COMPARE NATIONS")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(1.6)
                        .foregroundColor(Theme.cyan)
                    TinyChip(text: "\(rows.count) NATIONS · \(metric.title.uppercased()) ONLY", color: Theme.ar)
                    Spacer(minLength: 0)
                    ModalCloseButton { app.closeModal() }
                }

                HStack(spacing: 8) {
                    Text("SHOW METRIC")
                        .font(.system(size: 8.4, weight: .bold, design: .rounded))
                        .tracking(1.2)
                        .foregroundColor(Theme.faint)
                    Menu {
                        ForEach(NationCompareMetric.allCases) { m in
                            Button((m == metric ? "✓ " : "") + m.title) {
                                app.compareMetric = m
                                app.compareSortColumn = .metric
                                app.compareSortAscending = !m.higherIsBetter
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(metric.title)
                                .font(.system(size: 10.2, weight: .bold, design: .rounded))
                                .foregroundColor(Theme.cyan)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(Theme.faint)
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 25)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.cyan.opacity(0.10)))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.cyan.opacity(0.30), lineWidth: 0.8))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    Text("Only \(metric.title) is shown. Click a column title to sort; click it again to reverse.")
                        .font(.system(size: 8.6, weight: .medium, design: .rounded))
                        .foregroundColor(Theme.faint)
                    Spacer(minLength: 0)
                }

                // Table: only the chosen metric column, with sortable headers.
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 0) {
                            Button(action: { clickSortColumn(.rank, metric: metric) }) {
                                HStack(spacing: 3) {
                                    Text("#")
                                    Text(sortArrow(.rank)).font(.system(size: 7.0, weight: .heavy))
                                }
                                .frame(width: 46, alignment: .center)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Sort best → worst by \(metric.title)")
                            Button(action: { clickSortColumn(.nation, metric: metric) }) {
                                HStack(spacing: 4) {
                                    Text("NATION")
                                    Text(sortArrow(.nation)).font(.system(size: 7.0, weight: .heavy))
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8)
                                .frame(width: 260, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Click to sort by nation name; click again to reverse")
                            Button(action: { clickSortColumn(.metric, metric: metric) }) {
                                HStack(spacing: 4) {
                                    Spacer(minLength: 0)
                                    Text(metric.title.uppercased())
                                    Text(sortArrow(.metric)).font(.system(size: 7.0, weight: .heavy))
                                }
                                .padding(.horizontal, 8)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Click to sort by \(metric.title); click again to reverse")
                            Color.clear.frame(width: 20, height: 1)
                        }
                        .font(.system(size: 7.8, weight: .heavy, design: .rounded))
                        .tracking(0.6)
                        .foregroundColor(Theme.faint)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28, alignment: .leading)
                        .background(Color.white.opacity(0.05))
                        Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)

                        ForEach(Array(rows.enumerated()), id: \.offset) { rank, row in
                            Button(action: { app.openNationDetails(row.nation.id) }) {
                                HStack(spacing: 0) {
                                    Text("\(rank + 1)")
                                        .font(.system(size: 9.6, weight: .heavy, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundColor(rank == 0 ? Theme.amber : (rank == 1 ? Theme.cyan : Theme.dim))
                                        .frame(width: 46, alignment: .center)
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(row.nation.color.uiColor)
                                            .frame(width: 9, height: 9)
                                            .overlay(Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 0.6))
                                        Text(row.nation.name + (row.nation.isAlive ? "" : " (fallen)"))
                                            .font(.system(size: 10.5, weight: rank == 0 ? .heavy : .semibold, design: .rounded))
                                            .foregroundColor(row.nation.isAlive ? Theme.text : Theme.faint)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.7)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 8)
                                    .frame(width: 260, alignment: .leading)
                                    Text(metric.formatted(nation: row.nation, index: row.idx, app: app))
                                        .font(.system(size: 11.2, weight: .bold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundColor(Theme.cyan)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.72)
                                        .padding(.horizontal, 8)
                                        .frame(maxWidth: .infinity, alignment: .trailing)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 8.0, weight: .bold))
                                        .foregroundColor(Theme.faint.opacity(0.7))
                                        .frame(width: 20)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 29, alignment: .leading)
                                .background(rank % 2 == 0 ? Color.white.opacity(0.028) : Color.clear)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Click to open \(row.nation.name)'s detail view")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Text("Only the selected metric is listed — choose another metric from the menu to view it instead. Click the NATION or \(metric.title.uppercased()) column title to sort (click again to reverse); click # to restore best → worst. Click any nation row to open its detail view.")
                    .font(.system(size: 8.6, weight: .medium))
                    .foregroundColor(Theme.faint)
                    .lineSpacing(1.15)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: - AI conversation detail popup

struct AIDialogDetailDialog: View {
    @EnvironmentObject var app: AppState
    let dialogID: UUID

    var body: some View {
        if let d = app.aiDialogs.first(where: { $0.id == dialogID }) {
            ModalCard(width: 760, height: 540) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "bubble.left.and.bubble.right.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(Theme.cyan)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("CONVERSATION")
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .tracking(1.6)
                                .foregroundColor(Theme.cyan)
                            Text("\(d.aName) ↔ \(d.bName)")
                                .font(.system(size: 20, weight: .heavy, design: .rounded))
                                .foregroundColor(Theme.text)
                        }
                        Spacer(minLength: 0)
                        TinyChip(text: d.topic.uppercased(), color: Theme.amber)
                        TinyChip(text: d.year, color: Theme.faint)
                        ModalCloseButton { app.closeModal() }
                    }

                    HStack(spacing: 14) {
                        if let na = app.nations.first(where: { $0.id == d.aID }) {
                            HStack(spacing: 5) {
                                Circle().fill(na.color.uiColor).frame(width: 12, height: 12)
                                Text(na.name).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(Theme.text)
                                Text("· \(d.lines.first(where: { $0.nationID == d.aID })?.model ?? "")")
                                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                    .foregroundColor(Theme.faint)
                            }
                        }
                        if let nb = app.nations.first(where: { $0.id == d.bID }) {
                            HStack(spacing: 5) {
                                Circle().fill(nb.color.uiColor).frame(width: 12, height: 12)
                                Text(nb.name).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(Theme.text)
                                Text("· \(d.lines.first(where: { $0.nationID == d.bID })?.model ?? "")")
                                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                    .foregroundColor(Theme.faint)
                            }
                        }
                        Spacer(minLength: 0)
                    }

                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(d.lines) { line in
                                let col = app.nations.first(where: { $0.id == line.nationID })?.color.uiColor ?? Theme.cyan
                                HStack(alignment: .top, spacing: 10) {
                                    Circle()
                                        .fill(col)
                                        .frame(width: 11, height: 11)
                                        .overlay(Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: 0.8))
                                        .padding(.top, 4)
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(line.nationName)
                                                .font(.system(size: 15, weight: .heavy, design: .rounded))
                                                .foregroundColor(col)
                                            Text(line.model)
                                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                                .foregroundColor(Theme.faint)
                                        }
                                        Text(line.text)
                                            .font(.system(size: 16, weight: .medium, design: .rounded))
                                            .foregroundColor(Theme.text)
                                            .lineSpacing(3)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(col.opacity(0.10)))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(col.opacity(0.28), lineWidth: 0.8))
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .frame(maxHeight: .infinity)

                    if let outcome = d.outcome {
                        HStack(spacing: 7) {
                            Image(systemName: outcome.lowercased().contains("agreed") ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(outcome.lowercased().contains("agreed") ? Theme.green : Theme.coral)
                            Text(outcome)
                                .font(.system(size: 14.5, weight: .bold, design: .rounded))
                                .foregroundColor(outcome.lowercased().contains("agreed") ? Theme.green : Theme.coral)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill((outcome.lowercased().contains("agreed") ? Theme.green : Theme.coral).opacity(0.08)))
                    }

                    Text("Conversations between AI rulers are limited to at most four lines.")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundColor(Theme.faint)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }
}

// MARK: - Internal AI decision detail popup

struct AIDecisionDetailDialog: View {
    @EnvironmentObject var app: AppState
    let decisionID: UUID

    var body: some View {
        if let rec = app.aiLog.first(where: { $0.id == decisionID }) {
            ModalCard(width: 780, height: 580) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "brain.head.profile")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundColor(Theme.amber)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("INTERNAL AI DECISION")
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .tracking(1.6)
                                .foregroundColor(Theme.amber)
                            Text(rec.nationName)
                                .font(.system(size: 21, weight: .heavy, design: .rounded))
                                .foregroundColor(Theme.text)
                        }
                        Spacer(minLength: 0)
                        TinyChip(text: rec.year, color: Theme.faint)
                        TinyChip(text: rec.model, color: Theme.cyan)
                        ModalCloseButton { app.closeModal() }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("WHAT THE AI DECIDED")
                            .font(.system(size: 9.0, weight: .heavy, design: .rounded))
                            .tracking(1.0)
                            .foregroundColor(Theme.faint)
                        Text(rec.summary)
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundColor(rec.isError ? Theme.coral : Theme.text)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                        if let reason = rec.reason, !reason.isEmpty {
                            Text("“\(reason)”")
                                .font(.system(size: 15.5, weight: .medium, design: .rounded))
                                .italic()
                                .foregroundColor(Theme.dim)
                                .lineSpacing(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.04)))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.8))

                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 10) {
                            if !rec.request.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("REQUEST SENT TO THE AI")
                                        .font(.system(size: 9.0, weight: .heavy, design: .rounded))
                                        .tracking(1.0)
                                        .foregroundColor(Theme.faint)
                                    Text(rec.request)
                                        .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                                        .foregroundColor(Theme.dim)
                                        .lineSpacing(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.22)))
                            }
                            if !rec.reply.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("AI REPLY")
                                        .font(.system(size: 9.0, weight: .heavy, design: .rounded))
                                        .tracking(1.0)
                                        .foregroundColor(Theme.faint)
                                    Text(rec.reply)
                                        .font(.system(size: 13.5, weight: .semibold, design: .monospaced))
                                        .foregroundColor(rec.isError ? Theme.coral : Theme.cyan)
                                        .lineSpacing(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.cyan.opacity(0.05)))
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }
}

// MARK: - War report detail popup

struct WarRecordDetailDialog: View {
    @EnvironmentObject var app: AppState
    let record: CivWarRecord

    var body: some View {
        let aCol = record.attackerColor.uiColor
        let dCol = record.defenderColor.uiColor
        let winnerText: String = {
            if record.isActive { return "ONGOING — fighting continues" }
            if let w = record.winnerIndex, w == record.attackerIndex { return "\(record.attackerName) won" }
            if let w = record.winnerIndex, w == record.defenderIndex { return "\(record.defenderName) won" }
            return "Stalemate — no clear winner"
        }()
        let winnerCol: Color = record.isActive ? Theme.amber : (record.winnerIndex == nil ? Theme.dim : Theme.green)
        let startTxt = civilYearLabel(elapsedDays: record.startDay)
        let endTxt = record.endDay.map { civilYearLabel(elapsedDays: $0) } ?? "now"
        let months = Int(max(1, ((record.endDay ?? record.startDay) - record.startDay) / 365.2425 * 12).rounded())

        ModalCard(width: 860, height: 660) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "flag.2.crossed.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Theme.coral)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("WAR REPORT")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .tracking(1.6)
                            .foregroundColor(Theme.amber)
                        Text("\(record.attackerName) vs \(record.defenderName)")
                            .font(.system(size: 21, weight: .heavy, design: .rounded))
                            .foregroundColor(Theme.text)
                    }
                    Spacer(minLength: 0)
                    TinyChip(text: record.isActive ? "ONGOING" : "FINISHED", color: record.isActive ? Theme.amber : Theme.faint)
                    ModalCloseButton { app.closeModal() }
                }

                HStack(spacing: 12) {
                    warSideCard(label: "ATTACKER", name: record.attackerName, color: aCol)
                    Image(systemName: "flag.2.crossed.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Theme.coral)
                    warSideCard(label: "DEFENDER", name: record.defenderName, color: dCol)
                }

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 13) {
                        warSection(title: "WHAT THE FIGHT WAS ABOUT") {
                            Text(record.cause)
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(Theme.text)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        warSection(title: "OUTCOME") {
                            Text(winnerText)
                                .font(.system(size: 19, weight: .heavy, design: .rounded))
                                .foregroundColor(winnerCol)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("\(startTxt) → \(endTxt) · \(months) month\(months == 1 ? "" : "s")")
                                .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.dim)
                            if let reason = record.endReason, !reason.isEmpty, !record.isActive {
                                Text(reason)
                                    .font(.system(size: 14.5, weight: .medium, design: .rounded))
                                    .foregroundColor(Theme.dim)
                                    .lineSpacing(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        warSection(title: "WHAT EACH PARTY GAINED OR LOST") {
                            warSideResult(name: record.attackerName, color: aCol,
                                          gainedRegions: record.attackerCellsTaken,
                                          gainedCities: record.attackerCitiesTaken,
                                          lostRegions: record.defenderCellsTaken,
                                          lostCities: record.defenderCitiesTaken,
                                          deaths: record.deathsAttacker,
                                          collapsed: record.attackerCollapsed)
                            Divider().overlay(Color.white.opacity(0.08))
                            warSideResult(name: record.defenderName, color: dCol,
                                          gainedRegions: record.defenderCellsTaken,
                                          gainedCities: record.defenderCitiesTaken,
                                          lostRegions: record.attackerCellsTaken,
                                          lostCities: record.attackerCitiesTaken,
                                          deaths: record.deathsDefender,
                                          collapsed: record.defenderCollapsed)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func warSideCard(label: String, name: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                .tracking(1.0)
                .foregroundColor(Theme.faint)
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 12, height: 12)
                Text(name)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(color.opacity(0.35), lineWidth: 0.9))
    }

    @ViewBuilder
    private func warSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                .tracking(1.0)
                .foregroundColor(Theme.faint)
            content()
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.8))
    }

    private func warSideResult(name: String, color: Color, gainedRegions: Int, gainedCities: Int,
                               lostRegions: Int, lostCities: Int, deaths: Double, collapsed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 11, height: 11)
                Text(name)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundColor(color)
            }
            Text("Gained: +\(gainedRegions) regions, +\(gainedCities) cities")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.green)
            Text("Lost: −\(lostRegions) regions, −\(lostCities) cities")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.coral)
            Text("Battle deaths: \(formatCompactNumber(deaths))")
                .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.dim)
                .monospacedDigit()
            if collapsed {
                Text("\(name) collapsed — all remaining lands passed to the victor")
                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.coral)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Near-war crisis detail popup

struct NearWarDetailDialog: View {
    @EnvironmentObject var app: AppState
    let record: NearWarRecord

    var body: some View {
        let aCol = record.aggressorColor.uiColor
        let tCol = record.targetColor.uiColor
        let badgeCol = record.defused ? Theme.green : Theme.coral

        ModalCard(width: 820, height: 600) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Theme.amber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("NEAR-WAR CRISIS")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .tracking(1.6)
                            .foregroundColor(Theme.amber)
                        Text("\(record.aggressorName) → \(record.targetName)")
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .foregroundColor(Theme.text)
                    }
                    Spacer(minLength: 0)
                    TinyChip(text: record.year, color: Theme.faint)
                    TinyChip(text: record.defused ? "DEFUSED" : "WAR", color: badgeCol)
                    ModalCloseButton { app.closeModal() }
                }

                HStack(spacing: 12) {
                    crisisSideCard(label: "AGGRESSOR", name: record.aggressorName, color: aCol)
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Theme.amber)
                    crisisSideCard(label: "TARGET", name: record.targetName, color: tCol)
                }

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 12) {
                        crisisSection(title: "CAUSE") {
                            Text(record.cause)
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(Theme.text)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        crisisSection(title: "THE THREAT") {
                            HStack(spacing: 6) {
                                Circle().fill(aCol).frame(width: 11, height: 11)
                                Text(record.aggressorName)
                                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                                    .foregroundColor(aCol)
                            }
                            Text(record.aggressorLine)
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.text)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        crisisSection(title: "THE REPLY") {
                            HStack(spacing: 6) {
                                Circle().fill(tCol).frame(width: 11, height: 11)
                                Text(record.targetName)
                                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                                    .foregroundColor(tCol)
                                Text("· \(record.targetModel)")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundColor(Theme.faint)
                            }
                            Text(record.targetReply)
                                .font(.system(size: 17, weight: .medium, design: .rounded))
                                .foregroundColor(Theme.text)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        crisisSection(title: "OUTCOME") {
                            Text(record.outcome)
                                .font(.system(size: 18, weight: .heavy, design: .rounded))
                                .foregroundColor(badgeCol)
                                .lineSpacing(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func crisisSideCard(label: String, name: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                .tracking(1.0)
                .foregroundColor(Theme.faint)
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 12, height: 12)
                Text(name)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(color.opacity(0.35), lineWidth: 0.9))
    }

    @ViewBuilder
    private func crisisSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                .tracking(1.0)
                .foregroundColor(Theme.faint)
            content()
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.8))
    }
}
