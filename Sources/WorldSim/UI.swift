import SwiftUI
import AppKit

// MARK: - Theme

enum Theme {
    static let text = Color(red: 0.94, green: 0.965, blue: 1.0)
    static let dim = Color(red: 0.62, green: 0.70, blue: 0.83)
    static let faint = Color(red: 0.43, green: 0.51, blue: 0.65)
    static let cyan = Color(red: 0.39, green: 0.86, blue: 1.0)
    static let blue = Color(red: 0.24, green: 0.55, blue: 1.0)
    static let teal = Color(red: 0.30, green: 0.88, blue: 0.82)
    static let amber = Color(red: 1.0, green: 0.72, blue: 0.38)
    static let coral = Color(red: 1.0, green: 0.48, blue: 0.48)
    static let green = Color(red: 0.45, green: 0.92, blue: 0.68)
    static let co2 = Color(red: 1.0, green: 0.69, blue: 0.34)
    static let ch4 = Color(red: 1.0, green: 0.48, blue: 0.52)
    static let h2o = Color(red: 0.36, green: 0.72, blue: 1.0)
    static let n2 = Color(red: 0.49, green: 0.58, blue: 0.74)
    static let o2 = Color(red: 0.40, green: 0.84, blue: 0.82)
    static let ar = Color(red: 0.66, green: 0.56, blue: 0.96)
    static let panelTint = Color(red: 0.035, green: 0.052, blue: 0.095)
}

// MARK: - Temperature colour scale

/// Temperature colour ramp shared with the globe's thermal shader:
/// blue at -15 °C and below, red at +35 °C and above.
let temperatureScaleStops: [(Double, Double, Double)] = [
    (0.04, 0.14, 0.78),
    (0.05, 0.42, 0.96),
    (0.10, 0.72, 0.95),
    (0.22, 0.86, 0.52),
    (0.96, 0.90, 0.26),
    (1.00, 0.54, 0.12),
    (0.95, 0.18, 0.12),
    (0.86, 0.04, 0.08)
]

func temperatureColor(_ celsius: Double) -> Color {
    let x = clampd((celsius + 15.0) / 50.0, 0, 1) * 7.0
    let i = min(Int(x.rounded(.down)), 6)
    let f = x - Double(i)
    let a = temperatureScaleStops[i]
    let b = temperatureScaleStops[i + 1]
    return Color(red: a.0 + (b.0 - a.0) * f,
                 green: a.1 + (b.1 - a.1) * f,
                 blue: a.2 + (b.2 - a.2) * f)
}

let temperatureScaleColors: [Color] = temperatureScaleStops.map {
    Color(red: $0.0, green: $0.1, blue: $0.2)
}

// MARK: - Reusable surfaces

/// Dark translucent backdrop for floating cards. Earlier this used a live
/// NSVisualEffectView (.hudWindow blur); because the cards float over the
/// continuously updating Metal globe, macOS had to recompute a full backdrop
/// blur for every card on every frame, which saturated the GPU. A static
/// gradient layer looks nearly identical over the dark globe and costs nothing
/// per frame.
struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow

    func makeNSView(context: Context) -> BackdropView {
        BackdropView()
    }

    func updateNSView(_ nsView: BackdropView, context: Context) {}

    final class BackdropView: NSView {
        private let gradient = CAGradientLayer()

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            gradient.colors = [
                NSColor(red: 0.085, green: 0.115, blue: 0.175, alpha: 0.88).cgColor,
                NSColor(red: 0.035, green: 0.050, blue: 0.085, alpha: 0.90).cgColor
            ]
            gradient.startPoint = CGPoint(x: 0.5, y: 1.0)
            gradient.endPoint = CGPoint(x: 0.5, y: 0.0)
            layer = gradient
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            gradient.frame = bounds
            CATransaction.commit()
        }
    }
}

struct GlassCard<Content: View>: View {
    var padding: CGFloat = 20
    var radius: CGFloat = 20
    var expand: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: expand ? .infinity : nil, alignment: .topLeading)
            .background(
                ZStack {
                    VisualEffectBackground(material: .hudWindow)
                    Theme.panelTint.opacity(0.66)
                    LinearGradient(
                        colors: [Color.white.opacity(0.075), Color.white.opacity(0.012), Color.clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.20), Color.white.opacity(0.05), Color.white.opacity(0.025)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .bold, design: .rounded))
            .tracking(1.9)
            .foregroundColor(Theme.dim)
    }
}

struct TinyChip: View {
    let text: String
    var color: Color = Theme.dim
    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.white.opacity(0.065)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
    }
}

// MARK: - Buttons + sliders

struct ProminentButtonStyle: ButtonStyle {
    var colors: [Color]
    var textColor: Color = Color(red: 0.02, green: 0.08, blue: 0.14)
    var height: CGFloat = 42
    var radius: CGFloat = 12
    var disabled: Bool = false
    var fontSize: CGFloat = 13.5

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: fontSize, weight: .bold, design: .rounded))
            .foregroundColor(disabled ? Theme.dim : textColor)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                ZStack {
                    if disabled {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(Color.white.opacity(0.07))
                    } else {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(LinearGradient(colors: [Color.white.opacity(0.30), Color.clear], startPoint: .top, endPoint: .center))
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.white.opacity(disabled ? 0.06 : 0.26), lineWidth: 1)
            )
            .shadow(color: disabled ? .clear : (colors.last ?? Theme.cyan).opacity(0.38), radius: 14, x: 0, y: 6)
            .opacity(configuration.isPressed ? 0.86 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct GhostButtonStyle: ButtonStyle {
    var height: CGFloat = 30
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundColor(Theme.dim)
            .padding(.horizontal, 10)
            .frame(height: height)
            .background(Capsule().fill(Color.white.opacity(configuration.isPressed ? 0.11 : 0.055)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
            .opacity(configuration.isPressed ? 0.8 : 1.0)
    }
}

struct NeonSlider: View {
    var value: Double
    var color: Color
    var onChange: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let knob: CGFloat = 14
            let usable = max(w - knob, 1)
            let x = CGFloat(clampd(value, 0, 1)) * usable
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.10))
                    .frame(height: 5)
                Capsule()
                    .fill(LinearGradient(colors: [color.opacity(0.45), color], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(5, x + knob * 0.5), height: 5)
                Circle()
                    .fill(Color.white)
                    .frame(width: knob, height: knob)
                    .overlay(Circle().stroke(color, lineWidth: 2.4))
                    .shadow(color: color.opacity(0.68), radius: 6)
                    .offset(x: x)
            }
            .frame(height: 24)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { g in
                        let t = clampd(Double((g.location.x - knob * 0.5) / usable), 0, 1)
                        onChange(t)
                    }
            )
        }
        .frame(height: 24)
    }
}

struct GasSliderRow: View {
    let symbol: String
    let name: String
    let value: Double
    let sliderValue: Double
    let color: Color
    let onChange: (Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Circle().fill(color).frame(width: 7, height: 7).shadow(color: color.opacity(0.8), radius: 4)
                Text(symbol)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.text)
                Text(name)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(Theme.faint)
                Spacer(minLength: 4)
                Text(formatPercent(value))
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(color)
            }
            NeonSlider(value: sliderValue, color: color, onChange: onChange)
        }
    }
}

// MARK: - Brand

struct BrandView: View {
    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 0.55, green: 0.90, blue: 1.0), Color(red: 0.10, green: 0.34, blue: 0.86)], center: .topLeading, startRadius: 1, endRadius: 22))
                    .frame(width: 33, height: 33)
                    .shadow(color: Theme.cyan.opacity(0.45), radius: 10)
                Ellipse()
                    .stroke(Color.white.opacity(0.75), lineWidth: 1.2)
                    .frame(width: 46, height: 15)
                    .rotationEffect(.degrees(-24))
                Circle()
                    .fill(Color.white)
                    .frame(width: 4, height: 4)
                    .offset(x: 20, y: -9)
            }
            .frame(width: 48, height: 44)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 0) {
                    Text("WORLD").foregroundColor(Theme.text)
                    Text("SIM").foregroundColor(Theme.cyan)
                }
                .font(.system(size: 25, weight: .heavy, design: .rounded))
                .tracking(2.0)
                Text("PLANETARY WEATHER ENGINE")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.55)
                    .foregroundColor(Theme.dim)
            }
        }
    }
}

// MARK: - Left column

struct LeftColumnView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            BrandView()
                .padding(.leading, 4)
                .padding(.top, 2)
            AtmospherePanel()
            WorldPanel()
            LocationsPanel()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct AtmospherePanel: View {
    @EnvironmentObject var app: AppState

    private var forcingColor: Color {
        if app.forcing > 0.05 { return Theme.amber }
        if app.forcing < -0.05 { return Theme.cyan }
        return Theme.text
    }

    var body: some View {
        GlassCard(padding: 19) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionTitle(text: "ATMOSPHERE")
                    Spacer()
                    TinyChip(text: String(format: "%.0f hPa", app.surfacePressureHPa))
                }

                // Full composition bar.
                GeometryReader { geo in
                    let w = geo.size.width
                    HStack(spacing: 1.5) {
                        segment(width: w, pct: app.n2Pct, color: Theme.n2)
                        segment(width: w, pct: app.o2Pct, color: Theme.o2)
                        segment(width: w, pct: app.arPct, color: Theme.ar)
                        segment(width: w, pct: app.co2, color: Theme.co2)
                        segment(width: w, pct: app.ch4, color: Theme.ch4)
                        segment(width: w, pct: app.h2o, color: Theme.h2o)
                    }
                    .frame(width: w, height: 10, alignment: .leading)
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7))
                }
                .frame(height: 10)
                .padding(.top, 13)

                HStack(spacing: 10) {
                    legendItem("N₂", formatPercent(app.n2Pct), Theme.n2)
                    legendItem("O₂", formatPercent(app.o2Pct), Theme.o2)
                    legendItem("Ar", formatPercent(app.arPct), Theme.ar)
                }
                .padding(.top, 8)

                VStack(alignment: .leading, spacing: 9) {
                    GasSliderRow(
                        symbol: "CO₂",
                        name: "carbon dioxide",
                        value: app.co2,
                        sliderValue: GasKind.co2.slider(value: app.co2),
                        color: Theme.co2,
                        onChange: { app.setCO2Slider($0) }
                    )
                    GasSliderRow(
                        symbol: "CH₄",
                        name: "methane",
                        value: app.ch4,
                        sliderValue: GasKind.ch4.slider(value: app.ch4),
                        color: Theme.ch4,
                        onChange: { app.setCH4Slider($0) }
                    )
                    GasSliderRow(
                        symbol: "H₂O",
                        name: "water vapour",
                        value: app.h2o,
                        sliderValue: GasKind.h2o.slider(value: app.h2o),
                        color: Theme.h2o,
                        onChange: { app.setH2OSlider($0) }
                    )
                }
                .padding(.top, 15)

                Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 1)
                    .padding(.top, 12)

                HStack(alignment: .center, spacing: 0) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("GREENHOUSE FORCING")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            .tracking(1.3)
                            .foregroundColor(Theme.faint)
                        Text(String(format: "%+.1f W/m²", app.forcing))
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(forcingColor)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("EQUILIBRIUM")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            .tracking(1.3)
                            .foregroundColor(Theme.faint)
                        Text(String(format: "%.1f°C", app.equilibriumTempC))
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(Theme.text)
                    }
                    Spacer(minLength: 8)
                    Button(action: { app.resetAtmosphere() }) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .bold))
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(Theme.dim)
                    .background(Circle().fill(Color.white.opacity(0.06)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.09), lineWidth: 0.8))
                    .help("Reset atmosphere to Earth-like composition")
                }
                .padding(.top, 11)
            }
        }
    }

    private func segment(width: CGFloat, pct: Double, color: Color) -> some View {
        let w = max(2.0, width * CGFloat(max(pct, 0) / 100.0) - 1.5)
        return RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(color)
            .frame(width: w, height: 10)
    }

    private func legendItem(_ symbol: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(symbol).font(.system(size: 10.5, weight: .bold, design: .rounded)).foregroundColor(Theme.dim)
            Text(value).font(.system(size: 10.5, weight: .medium, design: .rounded)).monospacedDigit().foregroundColor(Theme.faint)
        }
    }
}

struct WorldPanel: View {
    @EnvironmentObject var app: AppState

    private var canGenerateSeed: Bool {
        !app.isGenerating && !app.seedNameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        GlassCard(padding: 19) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionTitle(text: "WORLD")
                    Spacer()
                    TinyChip(text: String(format: "%.0f%% LAND", app.landPct), color: Theme.green)
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(app.worldName)
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Text(String(format: "SEED %04X", UInt16(truncatingIfNeeded: app.worldSeed)))
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.faint)
                }
                .padding(.top, 10)

                Text("Live oceans, winds and storm systems.")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(Theme.faint)
                    .padding(.top, 4)

                // Named seed: the same name always produces the same world.
                HStack(spacing: 6) {
                    TextField("Seed name…", text: $app.seedNameInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Theme.text)
                        .padding(.horizontal, 8)
                        .frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
                        .onSubmit { app.generateFromSeedName() }
                        .disabled(app.isGenerating)
                        .help("Type any seed name; the world is derived deterministically from it")

                    Button(action: { app.generateFromSeedName() }) {
                        Text("Generate")
                    }
                    .buttonStyle(ProminentButtonStyle(
                        colors: [Color(red: 0.36, green: 0.86, blue: 1.0), Color(red: 0.22, green: 0.55, blue: 1.0)],
                        height: 28,
                        radius: 8,
                        disabled: !canGenerateSeed,
                        fontSize: 11
                    ))
                    .frame(width: 68)
                    .disabled(!canGenerateSeed)
                    .help("Generate the world for this seed name (same name → same world)")
                }
                .padding(.top, 9)

                Button(action: { app.newMap() }) {
                    HStack(spacing: 8) {
                        if app.isGenerating {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.75)
                                .frame(width: 14, height: 14)
                        } else {
                            Image(systemName: "sparkles")
                                .font(.system(size: 13, weight: .bold))
                        }
                        Text(app.isGenerating ? "Shaping a new world…" : "Random Map")
                    }
                }
                .buttonStyle(ProminentButtonStyle(
                    colors: [Color(red: 0.34, green: 0.88, blue: 1.0), Color(red: 0.20, green: 0.52, blue: 1.0)],
                    height: 38,
                    disabled: app.isGenerating
                ))
                .disabled(app.isGenerating)
                .padding(.top, 9)
                .help("Generate a brand-new random world (⌘R or N)")

                HStack(spacing: 6) {
                    Button(action: { app.resetView() }) {
                        HStack(spacing: 5) {
                            Image(systemName: "scope").font(.system(size: 10, weight: .bold))
                            Text("Reset View")
                        }
                    }
                    .buttonStyle(GhostButtonStyle(height: 26))
                    .help("Return the camera to its home position (R)")
                    Spacer(minLength: 0)
                    Button(action: { app.saveGameToFile() }) {
                        HStack(spacing: 5) {
                            Image(systemName: "square.and.arrow.down").font(.system(size: 10, weight: .bold))
                            Text("Save")
                        }
                    }
                    .buttonStyle(GhostButtonStyle(height: 26))
                    .disabled(app.isGenerating)
                    .help("Save the whole game to a Markdown file that can be loaded again")
                    Button(action: { app.loadGameFromFile() }) {
                        HStack(spacing: 5) {
                            Image(systemName: "folder").font(.system(size: 10, weight: .bold))
                            Text("Load")
                        }
                    }
                    .buttonStyle(GhostButtonStyle(height: 26))
                    .disabled(app.isGenerating)
                    .help("Load a game from a WorldSim Markdown save file")
                }
                .padding(.top, 7)

                if let notice = app.fileNotice {
                    Text(notice)
                        .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                        .foregroundColor(app.fileNoticeIsError ? Theme.coral : Theme.green)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                }
            }
        }
    }
}

// MARK: - Pinned places

struct LocationsPanel: View {
    @EnvironmentObject var app: AppState

    private var canAdd: Bool {
        app.hasRegion && !app.newPlaceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var dialogList: [AIDialog] {
        guard let sel = app.selectedNationID else { return app.aiDialogs }
        return app.aiDialogs.filter { $0.aID == sel || $0.bID == sel }
    }

    private var decisionList: [AIDecisionRecord] {
        guard let sel = app.selectedNationID else { return app.aiLog }
        return app.aiLog.filter { $0.nationID == sel }
    }

    var body: some View {
        GlassCard(padding: 15, expand: true) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    tabButton(.places, title: "PINNED PLACES", icon: "mappin.and.ellipse", badge: app.places.isEmpty ? nil : "\(app.places.count)")
                    tabButton(.dialogs, title: "DIALOGS", icon: "bubble.left.and.bubble.right.fill", badge: app.aiDialogs.isEmpty ? nil : "\(app.aiDialogs.count)")
                    tabButton(.wars, title: "WARS", icon: "flag.2.crossed.fill", badge: (app.civWars.count + app.civWarHistory.count) == 0 ? nil : "\(app.civWars.count + app.civWarHistory.count)")
                    tabButton(.warLike, title: "WAR LIKE", icon: "exclamationmark.triangle.fill", badge: app.nearWarRecords.isEmpty ? nil : "\(app.nearWarRecords.count)")
                    Spacer(minLength: 0)
                }
                .padding(.bottom, 6)

                if app.leftBottomTab == .places {
                    placesContent
                } else if app.leftBottomTab == .dialogs {
                    dialogsContent
                } else if app.leftBottomTab == .wars {
                    pauseOnWarToggle
                    warsContent
                } else {
                    warLikeContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func tabButton(_ tab: LeftBottomTab, title: String, icon: String, badge: String?) -> some View {
        let selected = app.leftBottomTab == tab
        return Button(action: { app.leftBottomTab = tab }) {
            HStack(spacing: 2.5) {
                Image(systemName: icon).font(.system(size: 7.2, weight: .bold))
                Text(title)
                    .font(.system(size: 6.9, weight: .heavy, design: .rounded))
                    .tracking(0.1)
                    .lineLimit(1)
                if let badge {
                    Text(badge)
                        .font(.system(size: 6.8, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .padding(.horizontal, 2.5)
                        .frame(height: 11)
                        .background(Capsule().fill(selected ? Color.black.opacity(0.16) : Color.white.opacity(0.10)))
                }
            }
            .foregroundColor(selected ? Color(red: 0.03, green: 0.09, blue: 0.14) : Theme.dim)
            .padding(.horizontal, 4)
            .frame(height: 24)
            .background(Capsule().fill(selected ? AnyShapeStyle(LinearGradient(colors: [Theme.cyan, Theme.blue], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.white.opacity(0.05))))
            .overlay(Capsule().strokeBorder(Color.white.opacity(selected ? 0.25 : 0.06), lineWidth: 0.7))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var placesContent: some View {
        if app.places.isEmpty {
            VStack(spacing: 5) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Theme.cyan.opacity(0.75))
                Text("Click the globe, then name and pin the selected place below.")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(Theme.faint)
                    .multilineTextAlignment(.center)
                    .lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .padding(.top, 4)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(app.places) { place in
                        PlaceRow(
                            place: place,
                            onGo: { app.goToPlace(place) },
                            onDelete: { app.removePlace(place.id) }
                        )
                    }
                }
                .padding(.vertical, 1)
            }
            .frame(maxHeight: .infinity)
            .padding(.top, 7)
        }

        HStack(spacing: 6) {
            TextField("Name this place…", text: $app.newPlaceName)
                .textFieldStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Theme.text)
                .padding(.horizontal, 8)
                .frame(height: 27)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
                .onSubmit { app.addCurrentPlace() }
                .help("Name the selected location, then press Return or click Pin")

            Button(action: { app.addCurrentPlace() }) {
                HStack(spacing: 3) {
                    Image(systemName: "mappin").font(.system(size: 9, weight: .heavy))
                    Text("Pin")
                }
            }
            .buttonStyle(ProminentButtonStyle(
                colors: [Color(red: 0.36, green: 0.86, blue: 1.0), Color(red: 0.22, green: 0.55, blue: 1.0)],
                height: 27,
                radius: 8,
                disabled: !canAdd,
                fontSize: 10.5
            ))
            .frame(width: 54)
            .disabled(!canAdd)
            .help("Pin the currently selected place with this name")
        }
        .padding(.top, 7)
    }

    @ViewBuilder
    private var dialogsContent: some View {
        let dialogs = dialogList
        let decisions = decisionList
        if dialogs.isEmpty && decisions.isEmpty {
            VStack(spacing: 5) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.cyan.opacity(0.7))
                Text("No AI conversations yet. When AI rulers trade, their short exchanges (at most four lines) and each nation's internal decisions appear here. Select a nation to show only its conversations.")
                    .font(.system(size: 9.2, weight: .medium))
                    .foregroundColor(Theme.faint)
                    .multilineTextAlignment(.center)
                    .lineSpacing(1.1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 5) {
                    if let sel = app.selectedNation {
                        Text("CONVERSATIONS FOR \(sel.name.uppercased())")
                            .font(.system(size: 7.6, weight: .heavy, design: .rounded))
                            .tracking(0.8)
                            .foregroundColor(Theme.cyan)
                    } else {
                        Text("SHOWING ALL NATIONS — SELECT A NATION TO FILTER")
                            .font(.system(size: 7.4, weight: .heavy, design: .rounded))
                            .tracking(0.6)
                            .foregroundColor(Theme.faint)
                    }
                    if !dialogs.isEmpty {
                        ForEach(dialogs.prefix(12)) { d in dialogCard(d) }
                    }
                    if !decisions.isEmpty {
                        Text("INTERNAL DECISIONS")
                            .font(.system(size: 7.6, weight: .heavy, design: .rounded))
                            .tracking(0.8)
                            .foregroundColor(Theme.ar)
                            .padding(.top, 3)
                        ForEach(decisions.prefix(8)) { rec in decisionCard(rec) }
                    }
                }
                .padding(.vertical, 1)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func activeWarRecord(_ w: CivWar) -> CivWarRecord {
        let an = (w.attacker >= 0 && w.attacker < app.nations.count) ? app.nations[w.attacker] : nil
        let dn = (w.defender >= 0 && w.defender < app.nations.count) ? app.nations[w.defender] : nil
        return CivWarRecord(
            attackerIndex: w.attacker, defenderIndex: w.defender,
            attackerName: an?.name ?? "Unknown", defenderName: dn?.name ?? "Unknown",
            attackerColor: an?.color ?? NationColor(r: 0.9, g: 0.4, b: 0.4),
            defenderColor: dn?.color ?? NationColor(r: 0.4, g: 0.6, b: 0.9),
            cause: w.cause ?? "Long-standing rivalry and ambition led the two peoples to war.",
            startDay: w.startDay, endDay: nil, winnerIndex: nil,
            attackerCellsTaken: w.cellsTakenByAttacker, defenderCellsTaken: w.cellsTakenByDefender,
            attackerCitiesTaken: w.citiesTakenByAttacker, defenderCitiesTaken: w.citiesTakenByDefender,
            deathsAttacker: w.deathsAttacker ?? 0, deathsDefender: w.deathsDefender ?? 0,
            attackerCollapsed: an.map { !$0.isAlive } ?? false,
            defenderCollapsed: dn.map { !$0.isAlive } ?? false,
            endReason: nil, isActive: true
        )
    }

    private var pauseOnWarToggle: some View {
        Button(action: { app.pauseOnWar.toggle() }) {
            HStack(spacing: 5) {
                Image(systemName: app.pauseOnWar ? "checkmark.square.fill" : "square")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(app.pauseOnWar ? Theme.cyan : Theme.faint)
                Text("Pause the game when a war starts")
                    .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                    .foregroundColor(app.pauseOnWar ? Theme.text : Theme.dim)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Stops the clock as soon as any two nations go to war, so you can watch it from the start")
        .accessibilityAddTraits(app.pauseOnWar ? .isSelected : [])
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var warsContent: some View {
        let active = app.civWars.map { activeWarRecord($0) }
        let history = Array(app.civWarHistory.reversed())
        if active.isEmpty && history.isEmpty {
            VStack(spacing: 5) {
                Image(systemName: "flag.2.crossed.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.coral.opacity(0.75))
                Text("No wars yet. Wars and fights between nations appear here: who fought, who won, what the fight was about, and what each party gained or lost.")
                    .font(.system(size: 9.2, weight: .medium))
                    .foregroundColor(Theme.faint)
                    .multilineTextAlignment(.center)
                    .lineSpacing(1.1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 5) {
                    if !active.isEmpty {
                        Text("ONGOING WARS · \(active.count)")
                            .font(.system(size: 7.6, weight: .heavy, design: .rounded))
                            .tracking(0.8)
                            .foregroundColor(Theme.coral)
                        ForEach(active) { r in warCard(r) }
                    }
                    if !history.isEmpty {
                        Text("WAR HISTORY · \(history.count)")
                            .font(.system(size: 7.6, weight: .heavy, design: .rounded))
                            .tracking(0.8)
                            .foregroundColor(Theme.amber)
                            .padding(.top, active.isEmpty ? 0 : 3)
                        ForEach(Array(history.prefix(30))) { r in warCard(r) }
                    }
                }
                .padding(.vertical, 1)
            }
            .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func warCard(_ r: CivWarRecord) -> some View {
        Button(action: { app.openWarRecordDetail(r) }) {
            warCardBody(r)
        }
        .buttonStyle(.plain)
        .help("Click to open this war report in a larger dialog box")
    }

    private func warCardBody(_ r: CivWarRecord) -> some View {
        let aCol = r.attackerColor.uiColor
        let dCol = r.defenderColor.uiColor
        let winnerText: String = {
            if r.isActive { return "ONGOING — fighting continues" }
            if let w = r.winnerIndex, w == r.attackerIndex { return "\(r.attackerName) won" }
            if let w = r.winnerIndex, w == r.defenderIndex { return "\(r.defenderName) won" }
            return "Stalemate — no clear winner"
        }()
        let winnerColor: Color = r.isActive ? Theme.amber : ((r.winnerIndex == nil) ? Theme.dim : Theme.green)
        let startTxt = civilYearLabel(elapsedDays: r.startDay)
        let endTxt = r.endDay.map { civilYearLabel(elapsedDays: $0) } ?? "now"
        let phase = r.isActive ? "" : " · \(Int(max(1, ((r.endDay ?? r.startDay) - r.startDay) / 365.2425 * 12).rounded())) months"
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Circle().fill(aCol).frame(width: 7, height: 7)
                Text(r.attackerName)
                    .font(.system(size: 8.8, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                Image(systemName: "flag.2.crossed.fill")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundColor(Theme.coral)
                Text(r.defenderName)
                    .font(.system(size: 8.8, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Circle().fill(dCol).frame(width: 7, height: 7)
            }
            .minimumScaleFactor(0.7)
            Text("\(startTxt) → \(endTxt)\(phase)")
                .font(.system(size: 7.6, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.faint)
            Text(winnerText)
                .font(.system(size: 8.8, weight: .bold, design: .rounded))
                .foregroundColor(winnerColor)
                .lineLimit(1)
            Text(r.cause)
                .font(.system(size: 8.1, weight: .medium))
                .italic()
                .foregroundColor(Theme.dim)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(r.attackerName): +\(r.attackerCellsTaken) regions, +\(r.attackerCitiesTaken) cities gained · −\(r.defenderCellsTaken) regions, −\(r.defenderCitiesTaken) cities lost · \(formatCompactNumber(r.deathsAttacker)) dead")
                    .foregroundColor(aCol.opacity(0.95))
                Text("\(r.defenderName): +\(r.defenderCellsTaken) regions, +\(r.defenderCitiesTaken) cities gained · −\(r.attackerCellsTaken) regions, −\(r.attackerCitiesTaken) cities lost · \(formatCompactNumber(r.deathsDefender)) dead")
                    .foregroundColor(dCol.opacity(0.95))
                if r.attackerCollapsed {
                    Text("\(r.attackerName) collapsed — all remaining lands passed to the victor")
                        .foregroundColor(Theme.coral)
                }
                if r.defenderCollapsed {
                    Text("\(r.defenderName) collapsed — all remaining lands passed to the victor")
                        .foregroundColor(Theme.coral)
                }
                if let reason = r.endReason, !reason.isEmpty, !r.isActive {
                    Text(reason)
                        .foregroundColor(Theme.faint)
                }
            }
            .font(.system(size: 8.0, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.7))
    }

    @ViewBuilder
    private var warLikeContent: some View {
        let records = app.nearWarRecords
        if records.isEmpty {
            VStack(spacing: 5) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.amber.opacity(0.8))
                Text("No near-war crises yet. When an aggressive ruler threatens a neighbour, the other nation's ruler answers with an argument, a deal or defiance, and how it was defused (or became war) appears here.")
                    .font(.system(size: 9.2, weight: .medium))
                    .foregroundColor(Theme.faint)
                    .multilineTextAlignment(.center)
                    .lineSpacing(1.1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("NEAR-WAR CRISES · \(records.count)")
                        .font(.system(size: 7.6, weight: .heavy, design: .rounded))
                        .tracking(0.8)
                        .foregroundColor(Theme.amber)
                    ForEach(Array(records.prefix(40))) { r in nearWarCard(r) }
                }
                .padding(.vertical, 1)
            }
            .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func nearWarCard(_ r: NearWarRecord) -> some View {
        Button(action: { app.openNearWarDetail(r.id) }) {
            nearWarCardBody(r)
        }
        .buttonStyle(.plain)
        .help("Click to open this near-war crisis in a larger dialog box")
    }

    private func nearWarCardBody(_ r: NearWarRecord) -> some View {
        let aCol = r.aggressorColor.uiColor
        let tCol = r.targetColor.uiColor
        let badgeCol = r.defused ? Theme.green : Theme.coral
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Circle().fill(aCol).frame(width: 7, height: 7)
                Text(r.aggressorName)
                    .font(.system(size: 8.8, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundColor(Theme.amber)
                Text(r.targetName)
                    .font(.system(size: 8.8, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Circle().fill(tCol).frame(width: 7, height: 7)
            }
            .minimumScaleFactor(0.7)
            HStack(spacing: 4) {
                Text(r.year)
                    .font(.system(size: 7.6, weight: .semibold, design: .rounded))
                    .foregroundColor(Theme.faint)
                Spacer(minLength: 0)
                Text(r.defused ? "DEFUSED" : "WAR")
                    .font(.system(size: 6.9, weight: .heavy, design: .rounded))
                    .tracking(0.5)
                    .foregroundColor(badgeCol)
                    .padding(.horizontal, 4)
                    .frame(height: 12)
                    .background(Capsule().fill(badgeCol.opacity(0.14)))
                    .overlay(Capsule().strokeBorder(badgeCol.opacity(0.35), lineWidth: 0.6))
            }
            Text(r.cause)
                .font(.system(size: 8.1, weight: .medium))
                .italic()
                .foregroundColor(Theme.dim)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 1.5) {
                Text("THREAT")
                    .font(.system(size: 6.7, weight: .heavy, design: .rounded))
                    .tracking(0.7)
                    .foregroundColor(Theme.amber)
                Text(r.aggressorLine)
                    .font(.system(size: 8.3, weight: .semibold, design: .rounded))
                    .foregroundColor(Theme.text)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(r.targetName.uppercased()) · \(r.targetModel)")
                    .font(.system(size: 6.7, weight: .heavy, design: .rounded))
                    .tracking(0.6)
                    .foregroundColor(Theme.cyan)
                    .lineLimit(1)
                    .padding(.top, 1)
                Text(r.targetReply)
                    .font(.system(size: 8.3, weight: .semibold, design: .rounded))
                    .foregroundColor(Theme.cyan.opacity(0.95))
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.18)))
            Text(r.outcome)
                .font(.system(size: 8.4, weight: .bold, design: .rounded))
                .foregroundColor(badgeCol)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.7))
    }

    @ViewBuilder
    private func dialogCard(_ d: AIDialog) -> some View {
        Button(action: { app.openDialogDetail(d.id) }) {
            dialogCardBody(d)
        }
        .buttonStyle(.plain)
        .help("Click to open this conversation in a larger popup box")
    }

    private func dialogCardBody(_ d: AIDialog) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(Theme.cyan)
                Text("\(d.aName) ↔ \(d.bName)")
                    .font(.system(size: 9.0, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Spacer(minLength: 0)
                Text(d.year)
                    .font(.system(size: 7.8, weight: .semibold, design: .rounded))
                    .foregroundColor(Theme.faint)
            }
            Text(d.topic.uppercased())
                .font(.system(size: 7.0, weight: .heavy, design: .rounded))
                .tracking(0.7)
                .foregroundColor(Theme.faint)
            ForEach(d.lines.prefix(4)) { line in
                let col = app.nations.first(where: { $0.id == line.nationID })?.color.uiColor ?? Theme.cyan
                HStack(alignment: .top, spacing: 4) {
                    Circle().fill(col).frame(width: 6, height: 6).padding(.top, 2)
                    Text("\(line.nationName):")
                        .font(.system(size: 8.4, weight: .bold, design: .rounded))
                        .foregroundColor(col)
                        .lineLimit(1)
                    Text(line.text)
                        .font(.system(size: 8.4, weight: .medium, design: .rounded))
                        .foregroundColor(Theme.text.opacity(0.9))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .help("\(line.nationName) (\(line.model)): \(line.text)")
            }
            if let outcome = d.outcome {
                Text(outcome)
                    .font(.system(size: 8.0, weight: .semibold, design: .rounded))
                    .foregroundColor(outcome.lowercased().contains("agreed") ? Theme.green : (outcome.lowercased().contains("declined") || outcome.lowercased().contains("no ") ? Theme.coral.opacity(0.85) : Theme.faint))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.7))
    }

    @ViewBuilder
    private func decisionCard(_ rec: AIDecisionRecord) -> some View {
        Button(action: { app.openDecisionDetail(rec.id) }) {
            decisionCardBody(rec)
        }
        .buttonStyle(.plain)
        .help("Click to open this decision, its request and the AI reply in a larger popup box")
    }

    private func decisionCardBody(_ rec: AIDecisionRecord) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Text(rec.nationName)
                    .font(.system(size: 8.8, weight: .bold, design: .rounded))
                    .foregroundColor(rec.isError ? Theme.coral : Theme.amber)
                    .lineLimit(1)
                Text(rec.year)
                    .font(.system(size: 7.6, weight: .semibold, design: .rounded))
                    .foregroundColor(Theme.faint)
                Spacer(minLength: 0)
                Text(rec.model)
                    .font(.system(size: 7.0, weight: .medium, design: .rounded))
                    .foregroundColor(Theme.faint.opacity(0.8))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Text(rec.summary)
                .font(.system(size: 8.4, weight: .semibold, design: .rounded))
                .foregroundColor(rec.isError ? Theme.coral : Theme.text.opacity(0.9))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            if let reason = rec.reason, !reason.isEmpty {
                Text("“\(reason)”")
                    .font(.system(size: 8.0, weight: .medium))
                    .italic()
                    .foregroundColor(Theme.faint)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.03)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.05), lineWidth: 0.7))
    }
}

struct PlaceRow: View {
    let place: SavedPlace
    let onGo: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onGo) {
                HStack(spacing: 7) {
                    Image(systemName: "mappin.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.cyan)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(place.name)
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundColor(Theme.text)
                            .lineLimit(1)
                        Text("\(formatCoordinate(place.lat, positive: "N", negative: "S"))  \(formatCoordinate(place.lon, positive: "E", negative: "W"))")
                            .font(.system(size: 8.5, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(Theme.faint)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(Theme.faint.opacity(0.7))
                }
                .padding(.leading, 8)
                .padding(.trailing, 4)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Centre the globe on \(place.name)")

            Button(action: onDelete) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(Theme.faint)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.white.opacity(0.05)))
            }
            .buttonStyle(.plain)
            .padding(.trailing, 5)
            .help("Remove \(place.name)")
        }
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.042)))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.055), lineWidth: 0.7))
    }
}

// MARK: - Right column

extension ResourceType {
    var uiColor: Color {
        Color(red: Double(uiRGB.x), green: Double(uiRGB.y), blue: Double(uiRGB.z))
    }
}

struct RightColumnView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LiveConditionsPanel()
            RegionPanel()
            DisplayPanel()
            LowerRightPanel()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Resources / Nations panel

struct LowerRightPanel: View {
    @EnvironmentObject var app: AppState

    private func tabButton(_ tab: RightPanelTab, title: String, icon: String) -> some View {
        let selected = app.rightPanelTab == tab
        return Button(action: { app.setRightTab(tab) }) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 8.5, weight: .bold))
                Text(title)
                    .font(.system(size: 9.2, weight: .bold, design: .rounded))
                    .tracking(0.7)
                    .lineLimit(1)
            }
            .foregroundColor(selected ? Theme.text : Theme.faint)
            .padding(.horizontal, 6)
            .frame(height: 25)
            .background(Capsule().fill(selected ? Color.white.opacity(0.10) : Color.clear))
            .overlay(Capsule().strokeBorder(selected ? Theme.cyan.opacity(0.45) : Color.clear, lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        GlassCard(padding: 15, expand: true) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    tabButton(.resources, title: "RESOURCES", icon: "cube.fill")
                    tabButton(.nations, title: "NATIONS", icon: "flag.fill")
                    tabButton(.ai, title: "AI", icon: "sparkles")
                    Spacer(minLength: 2)
                    if app.rightPanelTab == .resources {
                        HStack(spacing: 4) {
                            TinyChip(
                                text: app.resources.count == 1 ? "1" : "\(app.resources.count)",
                                color: app.resources.isEmpty ? Theme.dim : Theme.cyan
                            )
                            // Show / hide the resource deposits drawn on the globe.
                            Button(action: { app.toggleResourcesOnMap() }) {
                                Image(systemName: app.showResourcesOnMap ? "eye.fill" : "eye.slash.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(app.showResourcesOnMap ? Theme.cyan : Theme.faint)
                                    .frame(width: 26, height: 25)
                                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(app.showResourcesOnMap ? 0.10 : 0.05)))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(app.showResourcesOnMap ? Theme.cyan.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 0.8))
                            }
                            .buttonStyle(.plain)
                            .help(app.showResourcesOnMap ? "Hide resource deposits on the globe" : "Show resource deposits on the globe")
                        }
                    } else if app.rightPanelTab == .ai {
                        TinyChip(
                            text: app.aiProvider.isOn ? (app.aiInFlight > 0 ? "THINKING" : "AI ON") : "AI OFF",
                            color: app.aiProvider.isOn ? (app.aiInFlight > 0 ? Theme.amber : Theme.green) : Theme.dim
                        )
                    }
                }
                .padding(.bottom, 6)

                if app.rightPanelTab == .resources {
                    ResourcesContent()
                } else if app.rightPanelTab == .nations {
                    NationsContent()
                } else {
                    AIContent()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

struct ResourcesContent: View {
    @EnvironmentObject var app: AppState

    private var countsByType: [ResourceType: Int] {
        var out: [ResourceType: Int] = [:]
        for d in app.resources where !d.isDepleted { out[d.type, default: 0] += 1 }
        return out
    }

    private var remainingByType: [ResourceType: Double] {
        var out: [ResourceType: Double] = [:]
        for d in app.resources { out[d.type, default: 0] += d.remainingUnits }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(ResourceCategory.allCases, id: \.self) { category in
                        Text(category.title.uppercased())
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .tracking(1.25)
                            .foregroundColor(Theme.faint)
                            .padding(.leading, 7)
                            .padding(.top, 5)
                            .padding(.bottom, 2)
                        ForEach(ResourceType.allCases.filter { $0.category == category && $0.isDepositable }) { type in
                            ResourceRow(type: type, count: countsByType[type] ?? 0, remaining: remainingByType[type] ?? 0, selected: app.resourceSelection == type) {
                                app.selectResource(type)
                            }
                        }
                    }
                }
                .padding(.bottom, 2)
            }
            .frame(maxHeight: .infinity)
            .padding(.top, 1)

            ResourceStatusView()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct ResourceRow: View {
    let type: ResourceType
    let count: Int
    let remaining: Double
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: type.symbolName)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(type.uiColor)
                    .frame(width: 15)
                Text(type.displayName)
                    .font(.system(size: 11.5, weight: selected ? .bold : .medium, design: .rounded))
                    .foregroundColor(selected ? Theme.text : Theme.text.opacity(0.86))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(selected ? Theme.text : Theme.faint)
                    Text(formatCompactNumber(remaining))
                        .font(.system(size: 7.6, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(selected ? Theme.text.opacity(0.85) : Theme.faint.opacity(0.8))
                }
                if selected {
                    Image(systemName: "hand.tap.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Theme.cyan)
                }
            }
            .padding(.horizontal, 7)
            .frame(height: 24)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(selected
                          ? AnyShapeStyle(LinearGradient(colors: [type.uiColor.opacity(0.34), type.uiColor.opacity(0.10)], startPoint: .leading, endPoint: .trailing))
                          : AnyShapeStyle(Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(selected ? type.uiColor.opacity(0.65) : Color.clear, lineWidth: 0.9)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(type.displayName): \(count) active \(count == 1 ? "deposit" : "deposits") on this world holding \(formatCompactNumber(remaining)) units left. Each deposit registers 8,000,000 units × concentration when placed (1% = 80,000 units) and mining depletes it. Select it, then click and hold on the globe to place more; click it again to stop placing.")
    }
}

struct ResourceStatusView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let type = app.resourceSelection {
                HStack(spacing: 5) {
                    Circle()
                        .fill(type.uiColor)
                        .frame(width: 6, height: 6)
                        .shadow(color: type.uiColor.opacity(0.85), radius: 3)
                    if app.resourceHolding {
                        Text(String(format: "%@ · %d%% — release to place", type.displayName, Int((app.resourceHoldConcentration * 100).rounded())))
                            .foregroundColor(Theme.amber)
                    } else {
                        Text("\(type.displayName) — click & hold on the globe")
                            .foregroundColor(Theme.cyan)
                    }
                    Spacer(minLength: 2)
                    Text("ESC")
                        .font(.system(size: 7.5, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundColor(Theme.faint)
                }
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.72)

                GeometryReader { geo in
                    let fraction = app.resourceHolding ? clampd(app.resourceHoldConcentration, 0, 1) : 0
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        Capsule()
                            .fill(LinearGradient(colors: [type.uiColor, Theme.amber], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(3, geo.size.width * CGFloat(fraction)))
                    }
                }
                .frame(height: 3)
            } else {
                Text("Select a resource, then click and hold on the globe. Hold longer for a richer deposit.")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(Theme.faint)
                    .lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 7)
    }
}

struct Sparkline: View {
    var values: [Double]
    var baseline: Double = 14.5
    var color: Color = Theme.cyan

    var body: some View {
        Canvas { context, size in
            let vals = values.suffix(48)
            guard vals.count > 1 else {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: size.height * 0.55))
                line.addLine(to: CGPoint(x: size.width, y: size.height * 0.55))
                context.stroke(line, with: .color(Color.white.opacity(0.10)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                return
            }
            let all = Array(vals) + [baseline]
            let lo = (all.min() ?? 0) - 0.25
            let hi = (all.max() ?? 1) + 0.25
            let span = max(hi - lo, 0.01)
            func point(_ i: Int, _ v: Double) -> CGPoint {
                let x = CGFloat(i) / CGFloat(max(vals.count - 1, 1)) * size.width
                let y = size.height - CGFloat((v - lo) / span) * size.height
                return CGPoint(x: x, y: y)
            }
            // Baseline.
            let by = size.height - CGFloat((baseline - lo) / span) * size.height
            var base = Path()
            base.move(to: CGPoint(x: 0, y: by))
            base.addLine(to: CGPoint(x: size.width, y: by))
            context.stroke(base, with: .color(Color.white.opacity(0.12)), style: StrokeStyle(lineWidth: 0.8, dash: [2.5, 3]))

            var line = Path()
            var area = Path()
            for (i, v) in vals.enumerated() {
                let p = point(i, v)
                if i == 0 {
                    line.move(to: p)
                    area.move(to: CGPoint(x: p.x, y: size.height))
                    area.addLine(to: p)
                } else {
                    line.addLine(to: p)
                    area.addLine(to: p)
                }
            }
            if let last = vals.last {
                let p = point(vals.count - 1, last)
                area.addLine(to: CGPoint(x: p.x, y: size.height))
                area.closeSubpath()
            }
            context.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.30), color.opacity(0.0)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
            if let last = vals.last {
                let p = point(vals.count - 1, last)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 2.3, y: p.y - 2.3, width: 4.6, height: 4.6)), with: .color(.white))
            }
        }
    }
}

struct MetricTile<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        content()
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.white.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.065), lineWidth: 0.8)
            )
    }
}

struct MetricLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 8.5, weight: .bold, design: .rounded))
            .tracking(1.15)
            .foregroundColor(Theme.faint)
            .lineLimit(1)
    }
}

struct LiveConditionsPanel: View {
    @EnvironmentObject var app: AppState

    private var anomalyColor: Color {
        if app.stats.anomalyC > 0.25 { return Theme.amber }
        if app.stats.anomalyC < -0.25 { return Theme.cyan }
        return Theme.dim
    }

    var body: some View {
        GlassCard(padding: 19) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionTitle(text: "LIVE CONDITIONS")
                    Spacer()
                    HStack(spacing: 5) {
                        Circle()
                            .fill(app.paused ? Theme.amber : Theme.green)
                            .frame(width: 5.5, height: 5.5)
                            .shadow(color: (app.paused ? Theme.amber : Theme.green).opacity(0.9), radius: 4)
                        Text(app.paused ? "PAUSED" : "LIVE")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .tracking(1.2)
                            .foregroundColor(app.paused ? Theme.amber : Theme.green)
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
                    // Temperature.
                    MetricTile {
                        VStack(alignment: .leading, spacing: 3) {
                            MetricLabel(text: "MEAN TEMPERATURE")
                            HStack(alignment: .firstTextBaseline, spacing: 2) {
                                Text(String(format: "%.1f", app.stats.meanTempC))
                                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundColor(Theme.text)
                                Text("°C")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundColor(Theme.dim)
                            }
                            Text(String(format: "%+.1f° vs 14.5° mean", app.stats.anomalyC))
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(anomalyColor)
                            Sparkline(values: app.tempHistory, baseline: 14.5)
                                .frame(height: 18)
                                .padding(.top, 2)
                        }
                    }
                    // Pressure.
                    MetricTile {
                        VStack(alignment: .leading, spacing: 3) {
                            MetricLabel(text: "PRESSURE")
                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                Text(String(format: "%.0f", app.stats.pressureHPa))
                                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundColor(Theme.text)
                                Text("hPa")
                                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                    .foregroundColor(Theme.dim)
                            }
                            Text(String(format: "Air density %.2f×", app.gasState.densityFactor))
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(Theme.faint)
                            Spacer(minLength: 0)
                            HStack(spacing: 4) {
                                Image(systemName: "gauge.with.dots.needle.50percent")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(app.surfacePressureHPa > 1020 ? "High mass air" : (app.surfacePressureHPa < 1005 ? "Thin air column" : "Balanced column"))
                                    .font(.system(size: 9.5, weight: .medium))
                            }
                            .foregroundColor(Theme.faint)
                        }
                    }
                    // Wind.
                    MetricTile {
                        VStack(alignment: .leading, spacing: 3) {
                            MetricLabel(text: "MEAN WIND")
                            HStack(alignment: .firstTextBaseline, spacing: 3) {
                                Text(String(format: "%.1f", app.stats.meanWindMS))
                                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundColor(Theme.text)
                                Text("m/s")
                                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                    .foregroundColor(Theme.dim)
                            }
                            Text(String(format: "%.0f km/h average", app.stats.meanWindMS * 3.6))
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(Theme.faint)
                        }
                    }
                    // Storms.
                    MetricTile {
                        VStack(alignment: .leading, spacing: 3) {
                            MetricLabel(text: "CYCLONES")
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text("\(app.stats.stormCount)")
                                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundColor(app.stats.stormCount > 0 ? Theme.cyan : Theme.text)
                                Text(app.stats.stormCount == 1 ? "storm" : "storms")
                                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                    .foregroundColor(Theme.dim)
                            }
                            Text(app.stats.stormCount == 0 ? "All quiet" : (app.stats.stormCount >= 6 ? "Hyperactive season" : "Active systems"))
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                .foregroundColor(app.stats.stormCount >= 6 ? Theme.coral : Theme.faint)
                        }
                    }
                }
                .padding(.top, 12)

                HStack(spacing: 14) {
                    HStack(spacing: 5) {
                        Image(systemName: "cloud.fill").font(.system(size: 10, weight: .semibold))
                        Text(String(format: "Cloud cover %.0f%%", app.stats.cloudPct))
                    }
                    HStack(spacing: 5) {
                        Image(systemName: "drop.fill").font(.system(size: 10, weight: .semibold))
                        Text(String(format: "Precip %.0f%%", app.stats.rainPct))
                    }
                    Spacer(minLength: 0)
                }
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(Theme.dim)
                .padding(.top, 10)
            }
        }
    }
}

func compassDirection(_ degrees: Double) -> String {
    let dirs = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
    let idx = Int((degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 45.0 + 0.5) % 8
    return dirs[idx]
}

func formatCoordinate(_ value: Double, positive: String, negative: String) -> String {
    String(format: "%.1f°%@", abs(value), value >= 0 ? positive : negative)
}

func conditionTint(_ c: WeatherCondition) -> Color {
    switch c {
    case .clear: return Theme.amber
    case .partlyCloudy: return Color(red: 0.55, green: 0.82, blue: 1.0)
    case .cloudy: return Color(red: 0.68, green: 0.77, blue: 0.90)
    case .lightRain, .rain: return Theme.cyan
    case .heavyRain, .thunderstorm: return Color(red: 0.46, green: 0.62, blue: 1.0)
    case .snow, .blizzard: return Color(red: 0.80, green: 0.93, blue: 1.0)
    case .cyclone: return Theme.coral
    }
}

/// Formats local mean solar time (seconds after local midnight) as HH:MM:SS.
func formatLocalClock(_ seconds: Double, withSeconds: Bool = true) -> String {
    let total = ((Int(seconds.rounded(.down)) % 86400) + 86400) % 86400
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    return withSeconds ? String(format: "%02d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", h, m)
}

/// Day/night-aware condition label, symbol and tint for the selected region.
func displayCondition(_ r: RegionInfo) -> (title: String, symbol: String, tint: Color) {
    if r.isNight {
        switch r.condition {
        case .clear:
            return ("Clear Night", "moon.stars.fill", Color(red: 0.70, green: 0.82, blue: 1.0))
        case .partlyCloudy:
            return ("Partly Cloudy", "cloud.moon.fill", Color(red: 0.62, green: 0.78, blue: 1.0))
        default:
            break
        }
    }
    return (r.condition.displayName, r.condition.symbolName, conditionTint(r.condition))
}

struct RegionPanel: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        GlassCard(padding: 19) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionTitle(text: "SELECTED REGION")
                    Spacer()
                    if app.hasRegion {
                        TinyChip(text: "\(formatCoordinate(app.region.lat, positive: "N", negative: "S"))  \(formatCoordinate(app.region.lon, positive: "E", negative: "W"))")
                    } else {
                        TinyChip(text: "—")
                    }
                }

                if app.hasRegion {
                    let r = app.region
                    let look = displayCondition(r)
                    let tint = look.tint
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(LinearGradient(colors: [tint.opacity(0.30), tint.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(tint.opacity(0.35), lineWidth: 1)
                            Image(systemName: look.symbol)
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundColor(tint)
                                .shadow(color: tint.opacity(0.55), radius: 8)
                        }
                        .frame(width: 52, height: 52)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(look.title)
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(Theme.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Text(r.biome)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(Theme.dim)
                            HStack(spacing: 4) {
                                Image(systemName: r.isNight ? "moon.fill" : "sun.max.fill")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundColor(r.isNight ? Color(red: 0.70, green: 0.82, blue: 1.0) : Theme.amber)
                                Text("\(formatLocalClock(r.localSeconds)) local  ·  \(String(format: "%.0f hPa", r.pressureHPa))  ·  cloud \(String(format: "%.0f%%", r.cloudPct))")
                                    .font(.system(size: 9.2, weight: .medium, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundColor(Theme.faint)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.72)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.top, 12)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 8) {
                        regionStat(icon: "thermometer.medium", label: "TEMP", value: String(format: "%.1f°C", r.tempC), tint: temperatureColor(r.tempC))
                        regionStat(icon: "wind", label: "WIND", value: String(format: "%@ %.0f km/h", compassDirection(r.windDirDeg), r.windSpeedMS * 3.6), tint: Theme.text)
                        regionStat(icon: "humidity.fill", label: "HUMIDITY", value: String(format: "%.0f%%", r.humidityPct), tint: Theme.cyan)
                        regionStat(icon: "cloud.rain.fill", label: "PRECIP", value: String(format: "%.1f mm/h", r.precipMM), tint: r.precipMM > 4 ? Theme.cyan : Theme.text)
                    }
                    .padding(.top, 12)

                    // Altitude of the selected location.
                    regionStat(icon: "mountain.2.fill", label: "ALTITUDE", value: altitudeText(r), tint: r.isWater ? Theme.dim : (r.altitudeM > 1800 ? Theme.coral : (r.altitudeM > 800 ? Theme.amber : Theme.text)))
                        .padding(.top, 8)

                    Button(action: { app.openRegionYearSummary() }) {
                        HStack(spacing: 5) {
                            Image(systemName: "calendar")
                                .font(.system(size: 10.5, weight: .bold))
                            Text("FULL YEAR INFO")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .tracking(0.9)
                        }
                        .foregroundColor(Theme.cyan)
                        .frame(maxWidth: .infinity)
                        .frame(height: 29)
                        .background(Capsule().fill(Theme.cyan.opacity(0.11)))
                        .overlay(Capsule().strokeBorder(Theme.cyan.opacity(0.32), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 10)
                    .help("Show complete full-year weather for this region")
                } else {
                    Text("Click anywhere on the globe to inspect local weather and geography.")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.faint)
                        .padding(.top, 14)
                        .padding(.bottom, 6)
                }
            }
        }
    }

    private func altitudeText(_ r: RegionInfo) -> String {
        if r.isWater { return "Sea level" }
        if r.altitudeM >= 1000 {
            return String(format: "%.2f km · %.0f m", r.altitudeM / 1000.0, r.altitudeM)
        }
        return String(format: "%.0f m", r.altitudeM)
    }

    private func regionStat(icon: String, label: String, value: String, tint: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(Theme.cyan.opacity(0.85))
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .tracking(1.0)
                    .foregroundColor(Theme.faint)
                Text(value)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.042)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.055), lineWidth: 0.8))
    }
}

struct DisplayPanel: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        GlassCard(padding: 19) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionTitle(text: "DISPLAY LAYER")
                    Spacer()
                    Text("KEYS 1–5")
                        .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        .tracking(1.2)
                        .foregroundColor(Theme.faint)
                }
                HStack(spacing: 4) {
                    ForEach(OverlayMode.allCases) { mode in
                        OverlayChip(mode: mode, selected: app.overlayMode == mode) {
                            app.setOverlay(mode)
                        }
                    }
                }
                .padding(.top, 11)
            }
        }
    }
}

struct OverlayChip: View {
    let mode: OverlayMode
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: mode.symbol)
                    .font(.system(size: 13, weight: .semibold))
                Text(mode.title)
                    .font(.system(size: 8.8, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundColor(selected ? Color(red: 0.02, green: 0.09, blue: 0.15) : Theme.dim)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .padding(.horizontal, 2)
            .background(
                ZStack {
                    if selected {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(LinearGradient(colors: [Color(red: 0.42, green: 0.88, blue: 1.0), Color(red: 0.24, green: 0.58, blue: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    } else {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.white.opacity(selected ? 0.28 : 0.07), lineWidth: 0.8)
            )
            .shadow(color: selected ? Theme.cyan.opacity(0.30) : .clear, radius: 10, x: 0, y: 4)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Loading overlay

struct LoadingView: View {
    var body: some View {
        VStack(spacing: 7) {
            ProgressView()
                .controlSize(.small)
                .scaleEffect(0.95)
                .tint(Theme.cyan)
            Text("SHAPING A NEW WORLD")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(2.0)
                .foregroundColor(Theme.text)
            Text("Raising continents, oceans and atmosphere…")
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(Theme.faint)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                VisualEffectBackground(material: .hudWindow)
                Theme.panelTint.opacity(0.72)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
        )
    }
}

// MARK: - Bottom dock + hints

struct DockView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        HStack(spacing: 12) {
            // Play / pause.
            Button(action: { app.togglePause() }) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [Color(red: 0.42, green: 0.88, blue: 1.0), Color(red: 0.22, green: 0.55, blue: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: app.paused ? "play.fill" : "pause.fill")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundColor(Color(red: 0.02, green: 0.08, blue: 0.14))
                        .offset(x: app.paused ? 1 : 0)
                }
                .frame(width: 36, height: 36)
                .shadow(color: Theme.cyan.opacity(0.36), radius: 10, x: 0, y: 4)
            }
            .buttonStyle(.plain)
            .help(app.paused ? "Resume simulation (Space)" : "Pause simulation (Space)")

            // Time of day at the selected location.
            let hasRegion = app.hasRegion
            let localSeconds = hasRegion ? app.region.localSeconds : 0
            let localDay = hasRegion ? app.region.localDay : 1
            let isNight = hasRegion && app.region.isNight
            let clockText = hasRegion ? formatLocalClock(localSeconds) : "--:--:--"
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Image(systemName: isNight ? "moon.stars.fill" : "sun.max.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(isNight ? Color(red: 0.72, green: 0.84, blue: 1.0) : Theme.amber)
                        .frame(width: 15)
                    Text(clockText)
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Theme.text)
                    Text(app.civilYearText)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Theme.amber)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.amber.opacity(0.14)))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.amber.opacity(0.36), lineWidth: 0.8))
                        .help("Civil year")
                }
                Text("LOCAL TIME · DAY \(localDay) · \(app.stats.seasonName.uppercased())")
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .tracking(1.0)
                    .monospacedDigit()
                    .foregroundColor(Theme.dim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(width: 214, alignment: .leading)

            Rectangle().fill(Color.white.opacity(0.09)).frame(width: 1, height: 30)

            VStack(alignment: .leading, spacing: 4) {
                Text(app.yearPerSecond ? "YEAR SPEED · 1 YEAR / SECOND" : (app.monthPerSecond ? "MONTH SPEED · 1 MONTH / SECOND" : (app.weekPerSecond ? "WEEK SPEED · 1 WEEK / SECOND" : (app.dayPerSecond ? "DAY SPEED · 1 DAY / SECOND" : "TIME WARP"))))
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundColor(app.yearPerSecond ? Color(red: 0.90, green: 0.62, blue: 1.0) : (app.monthPerSecond ? Theme.cyan : (app.weekPerSecond ? Color(red: 1.0, green: 0.76, blue: 0.32) : (app.dayPerSecond ? Theme.green : Theme.faint))))
                HStack(spacing: 3) {
                    ForEach(Array(app.speedOptions.enumerated()), id: \.offset) { idx, sp in
                        let selected = !app.dayPerSecond && !app.timeLapseMode && app.speedIndex == idx
                        Button(action: { app.setSpeed(idx) }) {
                            Text("\(Int(sp))×")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(selected ? Color(red: 0.02, green: 0.08, blue: 0.14) : Theme.dim)
                                .frame(width: 30, height: 23)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(selected ? AnyShapeStyle(LinearGradient(colors: [Theme.cyan, Theme.blue], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.white.opacity(0.06)))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(Color.white.opacity(selected ? 0.25 : 0.06), lineWidth: 0.7)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(idx == 0 ? "Real time: 1 simulated second per real second" : "\(Int(sp))× time: \(Int(sp)) simulated seconds per real second")
                    }

                    // Year Speed: one whole simulated year per real second.
                    Button(action: { app.toggleYearPerSecond() }) {
                        HStack(spacing: 4) {
                            Image(systemName: "calendar")
                                .font(.system(size: 9.5, weight: .bold))
                            Text("1 yr/s")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        }
                        .foregroundColor(app.yearPerSecond ? Color(red: 0.12, green: 0.05, blue: 0.16) : Theme.dim)
                        .frame(width: 62, height: 23)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(app.yearPerSecond
                                      ? AnyShapeStyle(LinearGradient(colors: [Color(red: 1.0, green: 0.62, blue: 0.90), Color(red: 0.72, green: 0.46, blue: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                      : AnyShapeStyle(Color.white.opacity(0.06)))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(Color.white.opacity(app.yearPerSecond ? 0.30 : 0.06), lineWidth: 0.7)
                        )
                        .shadow(color: app.yearPerSecond ? Color(red: 0.85, green: 0.45, blue: 1.0).opacity(0.40) : .clear, radius: 9, x: 0, y: 3)
                    }
                    .buttonStyle(.plain)
                    .help("Year Speed: one simulated year per real second (365.2425 days/s)")

                    // Day Speed: one whole simulated day per real second.
                    Button(action: { app.toggleDayPerSecond() }) {
                        HStack(spacing: 3) {
                            Image(systemName: "sun.max.fill")
                                .font(.system(size: 9, weight: .bold))
                            Text("Day/s")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        }
                        .foregroundColor(app.dayPerSecond ? Color(red: 0.02, green: 0.12, blue: 0.10) : Theme.dim)
                        .frame(width: 56, height: 23)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(app.dayPerSecond
                                      ? AnyShapeStyle(LinearGradient(colors: [Color(red: 0.40, green: 0.96, blue: 0.70), Color(red: 0.18, green: 0.74, blue: 0.96)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                      : AnyShapeStyle(Color.white.opacity(0.06)))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(Color.white.opacity(app.dayPerSecond ? 0.30 : 0.06), lineWidth: 0.7)
                        )
                        .shadow(color: app.dayPerSecond ? Theme.green.opacity(0.35) : .clear, radius: 9, x: 0, y: 3)
                    }
                    .buttonStyle(.plain)
                    .help("Day Speed: one simulated day per real second (86,400×)")

                    // Week Speed: one simulated week per real second.
                    Button(action: { app.toggleWeekPerSecond() }) {
                        HStack(spacing: 3) {
                            Image(systemName: "calendar.badge.clock")
                                .font(.system(size: 8.5, weight: .bold))
                            Text("1 week/s")
                                .font(.system(size: 10.2, weight: .bold, design: .rounded))
                        }
                        .foregroundColor(app.weekPerSecond ? Color(red: 0.14, green: 0.08, blue: 0.02) : Theme.dim)
                        .frame(width: 68, height: 23)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(app.weekPerSecond
                                      ? AnyShapeStyle(LinearGradient(colors: [Color(red: 1.0, green: 0.86, blue: 0.45), Color(red: 0.96, green: 0.58, blue: 0.18)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                      : AnyShapeStyle(Color.white.opacity(0.06)))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(Color.white.opacity(app.weekPerSecond ? 0.30 : 0.06), lineWidth: 0.7)
                        )
                        .shadow(color: app.weekPerSecond ? Color(red: 1.0, green: 0.66, blue: 0.24).opacity(0.38) : .clear, radius: 9, x: 0, y: 3)
                    }
                    .buttonStyle(.plain)
                    .help("Week Speed: one simulated week per real second (7 days/s)")

                    // Month Speed: one simulated month per real second.
                    Button(action: { app.toggleMonthPerSecond() }) {
                        HStack(spacing: 3) {
                            Image(systemName: "calendar")
                                .font(.system(size: 8.8, weight: .bold))
                            Text("1 month/s")
                                .font(.system(size: 10.2, weight: .bold, design: .rounded))
                        }
                        .foregroundColor(app.monthPerSecond ? Color(red: 0.02, green: 0.10, blue: 0.16) : Theme.dim)
                        .frame(width: 74, height: 23)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(app.monthPerSecond
                                      ? AnyShapeStyle(LinearGradient(colors: [Color(red: 0.45, green: 0.90, blue: 1.0), Color(red: 0.26, green: 0.64, blue: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                      : AnyShapeStyle(Color.white.opacity(0.06)))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(Color.white.opacity(app.monthPerSecond ? 0.30 : 0.06), lineWidth: 0.7)
                        )
                        .shadow(color: app.monthPerSecond ? Theme.cyan.opacity(0.35) : .clear, radius: 9, x: 0, y: 3)
                    }
                    .buttonStyle(.plain)
                    .help("Month Speed: one simulated month per real second (30.44 days/s)")

                    // Jump the whole simulation forward by one simulated hour.
                    Button(action: { app.jumpOneHour() }) {
                        HStack(spacing: 3) {
                            Image(systemName: "plus")
                                .font(.system(size: 8.5, weight: .heavy))
                            Text("1h")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                .monospacedDigit()
                        }
                        .foregroundColor(Theme.text)
                        .frame(width: 43, height: 23)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.09)))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                    .help("Jump the entire simulation forward by one hour (3600 simulated seconds)")

                    // Jump forward by one calendar month.
                    Button(action: { app.jumpOneMonth() }) {
                        HStack(spacing: 3) {
                            Image(systemName: "plus")
                                .font(.system(size: 8.5, weight: .heavy))
                            Text("1 mo")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                .monospacedDigit()
                        }
                        .foregroundColor(Theme.text)
                        .frame(width: 50, height: 23)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.09)))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                    .help("Jump the whole simulation forward by one month (clock, sun, weather and nations)")

                    // Jump forward by one calendar year.
                    Button(action: { app.jumpOneYear() }) {
                        HStack(spacing: 3) {
                            Image(systemName: "plus")
                                .font(.system(size: 8.5, weight: .heavy))
                            Text("1 yr")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                .monospacedDigit()
                        }
                        .foregroundColor(Theme.text)
                        .frame(width: 50, height: 23)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.09)))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                    .help("Jump the whole simulation forward by one year (365 days of history: population, research, cities, wars)")
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                VisualEffectBackground(material: .hudWindow)
                Theme.panelTint.opacity(0.68)
                LinearGradient(colors: [Color.white.opacity(0.075), Color.white.opacity(0.01)], startPoint: .top, endPoint: .bottom)
            }
            .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 19, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.20), Color.white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        )
    }
}

struct HintView: View {
    var body: some View {
        HStack(spacing: 8) {
            hint(icon: "hand.draw.fill", text: "Drag to orbit")
            dot
            hint(icon: "magnifyingglass", text: "Scroll to zoom")
            dot
            hint(icon: "scope", text: "Click a region")
            dot
            hint(icon: "keyboard", text: "WASD / Arrows")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var dot: some View {
        Circle().fill(Color.white.opacity(0.22)).frame(width: 2.5, height: 2.5)
    }

    private func hint(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 8.5, weight: .semibold))
            Text(text)
        }
        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
        .foregroundColor(Color.white.opacity(0.55))
        .shadow(color: .black.opacity(0.8), radius: 3, x: 0, y: 1)
    }
}

// MARK: - Selected region full-year summary

struct RegionYearDialog: View {
    @EnvironmentObject var app: AppState
    let summary: RegionYearSummary

    private func headerCell(_ title: String, width: CGFloat, align: Alignment = .trailing) -> some View {
        Text(title)
            .font(.system(size: 8.6, weight: .bold, design: .rounded))
            .tracking(0.8)
            .foregroundColor(Theme.faint)
            .frame(width: width, alignment: align)
    }

    private func valueCell(_ text: String, width: CGFloat, tint: Color = Theme.text) -> some View {
        Text(text)
            .font(.system(size: 11.2, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundColor(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(width: width, alignment: .trailing)
    }

    var body: some View {
        ModalCard(width: 740, height: 760) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Theme.cyan)
                    Text("REGION FULL YEAR")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(1.6)
                        .foregroundColor(Theme.cyan)
                    TinyChip(text: "\(formatCoordinate(summary.lat, positive: "N", negative: "S"))  \(formatCoordinate(summary.lon, positive: "E", negative: "W"))")
                    TinyChip(text: summary.biome.uppercased(), color: Theme.green)
                    Spacer(minLength: 0)
                    ModalCloseButton { app.closeModal() }
                }

                VStack(spacing: 8) {
                    HStack(spacing: 8) {
                        CivStatTile(label: "Annual Max Temp", value: String(format: "%.1f°C", summary.annualMaxTempC), tint: temperatureColor(summary.annualMaxTempC))
                        CivStatTile(label: "Annual Min Temp", value: String(format: "%.1f°C", summary.annualMinTempC), tint: temperatureColor(summary.annualMinTempC))
                        CivStatTile(label: "Annual Avg Temp", value: String(format: "%.1f°C", summary.annualAvgTempC), tint: temperatureColor(summary.annualAvgTempC))
                        CivStatTile(label: "Annual Rain", value: String(format: "%.0f mm", summary.totalRainMM), tint: Theme.cyan)
                    }
                    HStack(spacing: 8) {
                        CivStatTile(label: "Rainy Days", value: "\(summary.totalRainyDays)", tint: Theme.blue)
                        CivStatTile(label: "Cloudy Days", value: "\(summary.totalCloudyDays)", tint: Theme.dim)
                        CivStatTile(label: "Clear Days", value: "\(summary.totalClearDays)", tint: Theme.amber)
                    }
                }

                // Visible temperature colour scale (same ramp as the globe overlay).
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text("TEMPERATURE SCALE")
                            .font(.system(size: 8.3, weight: .bold, design: .rounded))
                            .tracking(1.1)
                            .foregroundColor(Theme.faint)
                        Spacer(minLength: 0)
                        Text("−15°C and below = blue  ·  +35°C and above = red")
                            .font(.system(size: 8.3, weight: .semibold, design: .rounded))
                            .foregroundColor(Theme.faint)
                    }
                    LinearGradient(gradient: Gradient(colors: temperatureScaleColors), startPoint: .leading, endPoint: .trailing)
                        .frame(height: 9)
                        .clipShape(Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.7))
                    HStack(spacing: 0) {
                        Text("−15°C").foregroundColor(temperatureColor(-15))
                        Spacer(minLength: 0)
                        Text("0°C").foregroundColor(temperatureColor(0))
                        Spacer(minLength: 0)
                        Text("15°C").foregroundColor(temperatureColor(15))
                        Spacer(minLength: 0)
                        Text("25°C").foregroundColor(temperatureColor(25))
                        Spacer(minLength: 0)
                        Text("+35°C").foregroundColor(temperatureColor(35))
                    }
                    .font(.system(size: 8.2, weight: .bold, design: .rounded))
                    .monospacedDigit()
                }

                HStack(spacing: 10) {
                    Text("MONTHLY CLIMATOLOGY")
                        .font(.system(size: 8.6, weight: .bold, design: .rounded))
                        .tracking(1.3)
                        .foregroundColor(Theme.faint)
                    Spacer(minLength: 0)
                    Text("Monthly climatology · altitude \(String(format: "%.0f", summary.altitudeM)) m")
                        .font(.system(size: 8.8, weight: .medium, design: .rounded))
                        .foregroundColor(Theme.faint)
                }

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            headerCell("MONTH", width: 112, align: .leading)
                            headerCell("MAX TEMP", width: 86)
                            headerCell("MIN TEMP", width: 86)
                            headerCell("RAIN", width: 96)
                            headerCell("RAINY DAYS", width: 78)
                            headerCell("CLOUDY DAYS", width: 78)
                            headerCell("CLEAR DAYS", width: 78)
                        }
                        .padding(.vertical, 7)
                        .padding(.horizontal, 10)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.055)))

                        ForEach(summary.months) { m in
                            HStack(spacing: 0) {
                                Text(m.name)
                                    .font(.system(size: 11.2, weight: .semibold, design: .rounded))
                                    .foregroundColor(Theme.text)
                                    .frame(width: 112, alignment: .leading)
                                valueCell(String(format: "%.1f°C", m.maxTempC), width: 86, tint: temperatureColor(m.maxTempC))
                                valueCell(String(format: "%.1f°C", m.minTempC), width: 86, tint: temperatureColor(m.minTempC))
                                valueCell(String(format: "%.1f mm", m.rainMM), width: 96, tint: m.rainMM > 0.5 ? Theme.cyan : Theme.faint)
                                valueCell("\(m.rainyDays)", width: 78, tint: m.rainyDays > 0 ? Theme.blue : Theme.faint)
                                valueCell("\(m.cloudyDays)", width: 78, tint: Theme.dim)
                                valueCell("\(m.clearDays)", width: 78, tint: m.clearDays > 0 ? Theme.amber : Theme.faint)
                            }
                            .padding(.vertical, 6)
                            .padding(.horizontal, 10)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(m.id % 2 == 0 ? 0.025 : 0.008)))
                        }
                    }
                }
                .frame(maxHeight: .infinity)

                Text("Temperatures are daily max/min for each month; rain is monthly total in millimetres; rainy days are days with measurable rain; cloudy/clear days count dominant sky cover.")
                    .font(.system(size: 8.6, weight: .medium, design: .rounded))
                    .foregroundColor(Theme.faint)
                    .lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

