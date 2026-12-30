import SwiftUI

/// The AI tab of the lower-right panel: combined model dropdown at the top,
/// engine toggles (AI Ollama / Ollama Local / MLX), server + API key,
/// decision cadence, status and the living log of decisions the model has made
/// for each nation.
struct AIContent: View {
    @EnvironmentObject var app: AppState

    private var providerOn: Bool { app.aiProvider.isOn }

    /// Clips the long prompt/reply previews rendered in the panel so the AI tab
    /// stays responsive even with a full log of batched decisions.
    private func clipped(_ text: String, limit: Int = 700) -> String {
        text.count > limit ? String(text.prefix(limit)) + " …" : text
    }
    private var livingNations: [Nation] { app.nations.filter { $0.isFounded && $0.isAlive } }
    private var pickableModels: [String] { app.availableAIModels }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Combined model dropdown: every chat model from Ollama Cloud,
            // Ollama Local and oMLX, grouped under its engine.
            HStack(spacing: 6) {
                Text("MODEL — ALL ENGINES")
                    .font(.system(size: 8.2, weight: .bold, design: .rounded))
                    .tracking(1.25)
                    .foregroundColor(Theme.faint)
                Spacer(minLength: 0)
                if app.aiModelsBusy {
                    ProgressView().controlSize(.mini)
                } else {
                    Button(action: { app.refreshAIModels() }) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(Theme.cyan)
                    }
                    .buttonStyle(.plain)
                    .help("Refresh models from Ollama Cloud, Ollama Local and oMLX")
                }
            }
            Menu {
                let options = app.availableModelOptions
                if options.isEmpty {
                    Text("No models loaded — press refresh")
                } else {
                    ForEach(AIProvider.engineCases) { provider in
                        let list = options.filter { $0.provider == provider }
                        if !list.isEmpty {
                            Section(provider.groupTitle) {
                                ForEach(list) { opt in
                                    Button(action: { app.selectAIModel(provider: opt.provider, model: opt.model) }) {
                                        if opt.provider == app.aiProvider && opt.model == app.aiModel {
                                            Label(opt.model, systemImage: "checkmark")
                                        } else {
                                            Text(opt.model)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "cpu")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Theme.cyan)
                    Text(app.selectedModelLabel)
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(Theme.faint)
                }
                .padding(.horizontal, 8)
                .frame(height: 27)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.8))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 3)

            // Engine toggles: exactly one of AI Ollama / Ollama Local / MLX can
            // be on at a time. Turning one on switches the other two off.
            HStack(spacing: 4) {
                ForEach(AIProvider.engineCases) { p in
                    let on = app.aiProvider == p
                    Button(action: { app.toggleAIProvider(p) }) {
                        HStack(spacing: 3) {
                            Text(p.title)
                                .font(.system(size: 8.3, weight: .bold, design: .rounded))
                                .foregroundColor(on ? Theme.text : Theme.dim)
                                .lineLimit(1)
                                .minimumScaleFactor(0.68)
                            Spacer(minLength: 0)
                            Capsule()
                                .fill(on ? Theme.green : Color.white.opacity(0.14))
                                .frame(width: 18, height: 10)
                                .overlay(alignment: on ? .trailing : .leading) {
                                    Circle()
                                        .fill(on ? Color.black.opacity(0.55) : Theme.faint)
                                        .frame(width: 6, height: 6)
                                        .padding(.horizontal, 2)
                                }
                        }
                        .padding(.horizontal, 5)
                        .frame(maxWidth: .infinity)
                        .frame(height: 26)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? Theme.cyan.opacity(0.18) : Color.white.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(on ? Theme.cyan.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 0.8))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(p.helpText + " — click to turn on; click again to turn off. Only one engine can be on.")
                }
            }
            .padding(.top, 7)

            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 6) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.aiProvider == .ollama ? "OLLAMA CLOUD SERVER"
                             : (app.aiProvider == .ollamaLocal ? "OLLAMA LOCAL SERVER"
                                : (app.aiProvider == .mlx ? "oMLX / MLX SERVER" : "AI SERVER")))
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .tracking(1.2)
                            .foregroundColor(Theme.faint)
                        TextField(app.aiProvider.defaultBaseURL, text: Binding(get: { app.aiBaseURL }, set: { app.setAIBaseURL($0) }))
                            .civField()
                            .onSubmit { app.refreshAIModels() }
                        if app.aiProvider == .ollama || app.aiProvider == .mlx {
                            Text(app.aiProvider == .mlx ? "oMLX / MLX API KEY (if required)" : "OLLAMA CLOUD API KEY")
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .tracking(1.2)
                                .foregroundColor(Theme.faint)
                                .padding(.top, 2)
                            SecureField(app.aiProvider == .mlx ? "Leave blank if the MLX server needs no key" : "Cloud API key", text: Binding(get: { app.aiAPIKey }, set: { app.setAIAPIKey($0) }))
                                .civField()
                                .onSubmit { app.refreshAIModels() }
                        }
                        Text("MANUAL MODEL NAME / ID (optional)")
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .tracking(1.2)
                            .foregroundColor(Theme.faint)
                            .padding(.top, 2)
                        TextField("Type a model name if it is not listed", text: Binding(get: { app.aiModel }, set: { app.setAIModelName($0) }))
                            .civField()
                            .onSubmit { app.refreshAIModels() }
                        Text(app.aiProvider == .mlx
                             ? "oMLX default: http://127.0.0.1:19500 (/v1/models, /v1/chat/completions); use http://127.0.0.1:8080 for mlx_lm.server. Enter the oMLX API key above if required. Chat models (llm/vlm) appear under oMLX in the MODEL dropdown."
                             : (app.aiProvider == .ollamaLocal
                                ? "Ollama Local default: http://localhost:11434 (/api/tags, /api/chat), no API key needed. Only on-device models appear under Ollama Local in the MODEL dropdown; Ollama Cloud models are under Ollama Cloud."
                                : "Ollama Cloud default: https://ollama.com with your own API key. The key is stored in the macOS Keychain (or supplied through WORLDSIM_OLLAMA_API_KEY) — never in the project, settings file or logs. The MODEL dropdown also lists Ollama Local and oMLX models."))
                            .font(.system(size: 8.4, weight: .medium))
                            .foregroundColor(Theme.faint)
                            .lineSpacing(1.1)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.035)))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.7))

                    HStack(spacing: 5) {
                        Text("Decide every")
                            .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                            .foregroundColor(Theme.dim)
                        Menu {
                            ForEach([2.0, 4.0, 8.0, 15.0], id: \.self) { yrs in
                                Button(String(format: "%.0f years", yrs)) { app.setAIDecisionInterval(yrs) }
                            }
                        } label: {
                            Text(String(format: "%.0f yr", app.aiDecisionIntervalYears))
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundColor(Theme.text)
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        Spacer(minLength: 0)
                        Button("Ask AI now") { app.askAINow() }
                            .buttonStyle(GhostButtonStyle(height: 24))
                            .disabled(!providerOn)
                            .help("Ask each model for a fresh batched decision for all its nations right away (one request per model)")
                        if app.aiActiveRequests > 0 {
                            Button(action: { app.cancelAIRequests() }) {
                                HStack(spacing: 4) {
                                    Image(systemName: "stop.fill")
                                        .font(.system(size: 8, weight: .bold))
                                    Text("Cancel")
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                }
                                .foregroundColor(Theme.coral)
                                .padding(.horizontal, 9)
                                .frame(height: 24)
                                .background(Capsule().fill(Theme.coral.opacity(0.14)))
                                .overlay(Capsule().strokeBorder(Theme.coral.opacity(0.38), lineWidth: 0.8))
                            }
                            .buttonStyle(.plain)
                            .help("Cancel all waiting AI requests so you can change engine/model or settings without waiting")
                        }
                    }

                    HStack(alignment: .top, spacing: 5) {
                        Circle()
                            .fill(providerOn ? (app.aiInFlight > 0 ? Theme.amber : Theme.green) : Theme.faint)
                            .frame(width: 6, height: 6)
                            .padding(.top, 3)
                        Text(app.aiStatus)
                            .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                            .foregroundColor(providerOn ? ((app.aiStatus.hasPrefix("Error") || app.aiStatus.hasPrefix("Models unavailable")) ? Theme.coral : Theme.text) : Theme.faint)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.arrow.down.circle.fill")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(app.aiActiveRequests > 0 ? Theme.amber : Theme.cyan)
                        Text("Requests sent to models: \(app.aiRequestCount)")
                            .font(.system(size: 8.9, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(Theme.cyan)
                        Spacer(minLength: 0)
                        if app.aiActiveRequests > 0 {
                            Text("\(app.aiActiveRequests) waiting for reply · simulation paused")
                                .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.amber)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        } else {
                            Text(app.paused ? "idle · paused" : "idle · running")
                                .font(.system(size: 8.5, weight: .medium, design: .rounded))
                                .foregroundColor(Theme.faint)
                        }
                    }
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.035)))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.7))

                    if !livingNations.isEmpty {
                        HStack(spacing: 5) {
                            Text("NATION MODELS")
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .tracking(1.2)
                                .foregroundColor(Theme.faint)
                            Spacer(minLength: 0)
                            Button("Spread models") { app.spreadModelsAcrossNations() }
                                .buttonStyle(GhostButtonStyle(height: 22))
                                .disabled(app.availableModelOptions.isEmpty)
                                .help("Give each living nation a different model from the combined Ollama Cloud / Ollama Local / oMLX list")
                        }
                        .padding(.top, 2)
                        ForEach(livingNations) { n in
                            HStack(spacing: 6) {
                                Circle().fill(n.color.uiColor).frame(width: 8, height: 8)
                                Text(n.name)
                                    .font(.system(size: 9.4, weight: .bold, design: .rounded))
                                    .foregroundColor(Theme.text)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Menu {
                                    Button("Default — \(app.selectedModelLabel)") { app.setNationModel(n.id, "", provider: nil) }
                                    Divider()
                                    ForEach(app.availableModelOptions) { opt in
                                        Button(opt.label) { app.setNationModel(n.id, opt.model, provider: opt.provider) }
                                    }
                                } label: {
                                    HStack(spacing: 3) {
                                        Text(n.aiModel ?? app.aiModel)
                                            .font(.system(size: 9.1, weight: .bold, design: .rounded))
                                            .foregroundColor(n.aiModel == nil ? Theme.dim : Theme.cyan)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.65)
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 7, weight: .bold))
                                            .foregroundColor(Theme.faint)
                                    }
                                }
                                .menuStyle(.borderlessButton)
                                .menuIndicator(.hidden)
                                .fixedSize()
                                .help("Model that decides for \(n.name) while AI is on (from Ollama Cloud, Ollama Local or oMLX)")
                            }
                            .padding(.horizontal, 7)
                            .frame(height: 24)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.055), lineWidth: 0.7))
                        }
                    }

                    if !providerOn && app.aiLog.isEmpty {
                        Text("Select AI to let the chosen model rule each nation like a player: research, declaring war or making peace, founding towns, building farms and setting taxes. The log below shows every request sent to the model and its reply. Off keeps WorldSim's own automatic rules.")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundColor(Theme.faint)
                            .lineSpacing(1.2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !app.aiLog.isEmpty {
                        Text("REQUESTS & REPLIES")
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .tracking(1.2)
                            .foregroundColor(Theme.faint)
                            .padding(.top, 2)
                        ForEach(app.aiLog) { rec in
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 4) {
                                    Text(rec.nationName)
                                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                        .foregroundColor(rec.isError ? Theme.coral : Theme.cyan)
                                        .lineLimit(1)
                                    Text(rec.year)
                                        .font(.system(size: 8.4, weight: .semibold, design: .rounded))
                                        .foregroundColor(Theme.faint)
                                    Spacer(minLength: 0)
                                    Text(rec.model)
                                        .font(.system(size: 7.8, weight: .semibold, design: .rounded))
                                        .foregroundColor(Theme.faint.opacity(0.85))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.6)
                                }
                                Text(rec.summary)
                                    .font(.system(size: 8.8, weight: .semibold, design: .rounded))
                                    .foregroundColor(rec.isError ? Theme.coral : Theme.text)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let reason = rec.reason, !reason.isEmpty {
                                    Text("“\(reason)”")
                                        .font(.system(size: 8.4, weight: .medium))
                                        .italic()
                                        .foregroundColor(Theme.faint)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if !rec.request.isEmpty {
                                    Text("REQUEST SENT")
                                        .font(.system(size: 7.2, weight: .heavy, design: .rounded))
                                        .tracking(0.8)
                                        .foregroundColor(Theme.faint)
                                        .padding(.top, 3)
                                    Text(clipped(rec.request))
                                        .font(.system(size: 7.5, weight: .medium, design: .monospaced))
                                        .foregroundColor(Theme.dim)
                                        .lineSpacing(1.1)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(5)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.22)))
                                }
                                if !rec.reply.isEmpty {
                                    Text("AI REPLY")
                                        .font(.system(size: 7.2, weight: .heavy, design: .rounded))
                                        .tracking(0.8)
                                        .foregroundColor(Theme.faint)
                                        .padding(.top, 2)
                                    Text(clipped(rec.reply))
                                        .font(.system(size: 7.5, weight: .medium, design: .monospaced))
                                        .foregroundColor(rec.isError ? Theme.coral.opacity(0.9) : Theme.cyan.opacity(0.9))
                                        .lineSpacing(1.1)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(5)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.22)))
                                }
                            }
                            .padding(7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(rec.isError ? 0.02 : 0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.05), lineWidth: 0.7))
                        }
                    }
                }
                .padding(.top, 7)
                .padding(.bottom, 4)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            if app.aiModelOptions.isEmpty && !app.aiModelsBusy { app.refreshAIModels() }
        }
    }
}


// MARK: - AI waiting dialog (tokens sent, output tokens, TPS)

/// Modal waiting dialog shown while any AI request is in flight. For oMLX it
/// polls the server's live activity endpoint and updates the number of prompt
/// tokens sent, output tokens generated so far and the prefill/generation TPS
/// every 0.8 s, so waiting for a long reply is easier to follow.
struct AIProgressDialog: View {
    @EnvironmentObject var app: AppState

    private static let countFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.usesGroupingSeparator = true
        return f
    }()

    private func countText(_ v: Int?) -> String {
        guard let v = v else { return "—" }
        return Self.countFormatter.string(from: NSNumber(value: v)) ?? "\(v)"
    }

    private func tpsText(_ v: Double?) -> String {
        guard let v = v, v.isFinite else { return "—" }
        return String(format: "%.1f", v)
    }

    private func elapsedText(_ seconds: Double) -> String {
        let t = Int(max(0, seconds.rounded(.down)))
        if t >= 3600 { return String(format: "%d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60) }
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    private func tokensSentText(_ e: AIRequestProgress) -> String {
        guard let v = e.tokensSent else { return "…" }
        return (e.tokensSentIsEstimate ? "≈ " : "") + countText(v)
    }

    private func phaseColor(_ phase: String) -> Color {
        if phase.hasPrefix("Prefilling") { return Theme.amber }
        if phase.hasPrefix("Generating") { return Theme.green }
        return Theme.cyan
    }

    private var cardHeight: CGFloat { app.aiProgress.count <= 1 ? 382 : 570 }

    var body: some View {
        ModalCard(width: 660, height: cardHeight) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle().fill(Theme.cyan.opacity(0.14)).frame(width: 34, height: 34)
                        Image(systemName: "hourglass")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(Theme.cyan)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("WAITING FOR AI REPLY")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .tracking(1.6)
                            .foregroundColor(Theme.cyan)
                        Text(app.aiProgress.count == 1
                             ? "Live request counters"
                             : "\(app.aiProgress.count) requests in flight")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundColor(Theme.text)
                    }
                    Spacer(minLength: 0)
                    ProgressView().controlSize(.small)
                    TinyChip(text: app.aiActiveRequests <= 1 ? "1 WAITING" : "\(app.aiActiveRequests) WAITING", color: Theme.amber)
                    ModalCloseButton { app.hideAIProgressDialog() }
                }

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 10) {
                        ForEach(app.aiProgress) { entry in
                            progressCard(entry)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: .infinity)

                HStack(spacing: 10) {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "pause.circle")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Theme.faint)
                            .padding(.top, 1)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Cancel stops all waiting requests and leaves the game unchanged; you can then change settings.")
                                .font(.system(size: 9.2, weight: .medium, design: .rounded))
                                .foregroundColor(Theme.dim)
                            Text("Hide (Esc) keeps them running in the background; this dialog closes itself when replies arrive.")
                                .font(.system(size: 9.0, weight: .medium, design: .rounded))
                                .foregroundColor(Theme.faint)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Button("Hide") { app.hideAIProgressDialog() }
                        .buttonStyle(GhostButtonStyle(height: 28))
                        .help("Hide this dialog while the AI keeps working")
                    Button(action: { app.cancelAIRequests() }) {
                        HStack(spacing: 5) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 9, weight: .bold))
                            Text("Cancel AI")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        }
                        .foregroundColor(Theme.coral)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(Capsule().fill(Theme.coral.opacity(0.14)))
                        .overlay(Capsule().strokeBorder(Theme.coral.opacity(0.42), lineWidth: 0.9))
                    }
                    .buttonStyle(.plain)
                    .help("Cancel every waiting AI request and return to the previous pause state so you can change engine, model or settings")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    @ViewBuilder
    private func progressCard(_ e: AIRequestProgress) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: e.provider == .mlx ? "cpu" : "cloud")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.cyan)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.title)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("\(e.provider.groupTitle) · \(e.model)")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundColor(Theme.dim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
                TinyChip(text: e.phase, color: phaseColor(e.phase))
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                CivStatTile(
                    label: "Tokens sent",
                    value: tokensSentText(e),
                    sub: e.tokensSent == nil ? "waiting for server…" : (e.tokensSentIsEstimate ? "prompt tokens (estimate)" : "prompt tokens"),
                    tint: Theme.cyan
                )
                CivStatTile(
                    label: "Output tokens",
                    value: countText(e.outputTokens),
                    sub: e.maxTokens.map { "cap \(countText($0))" } ?? (e.provider == .mlx ? "live from oMLX" : "not reported live"),
                    tint: Theme.green
                )
                CivStatTile(
                    label: "Prefill TPS",
                    value: tpsText(e.prefillTPS),
                    sub: "tokens / second",
                    tint: Theme.amber
                )
                CivStatTile(
                    label: "Generation TPS",
                    value: tpsText(e.generationTPS),
                    sub: "tokens / second",
                    tint: Theme.amber
                )
            }

            HStack(spacing: 8) {
                Image(systemName: "clock")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Theme.faint)
                Text("Elapsed \(elapsedText(e.elapsedSeconds))")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.dim)
                Spacer(minLength: 0)
                if let note = e.note {
                    Text(note)
                        .font(.system(size: 9.3, weight: .semibold, design: .rounded))
                        .foregroundColor(Theme.faint)
                        .lineLimit(1)
                } else if e.provider == .mlx && !e.liveStats {
                    Text("Asking oMLX for live counters…")
                        .font(.system(size: 9.3, weight: .semibold, design: .rounded))
                        .foregroundColor(Theme.faint)
                }
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.white.opacity(0.075), lineWidth: 0.8))
    }
}
