import SwiftUI

/// The AI tab of the lower-right panel: model picker at the top, engine
/// selector (Off / AI · Ollama), server + API key, decision cadence, status and
/// the living log of decisions the model has made for each nation.
struct AIContent: View {
    @EnvironmentObject var app: AppState

    private var providerOn: Bool { app.aiProvider.isOn }
    private var livingNations: [Nation] { app.nations.filter { $0.isFounded && $0.isAlive } }
    private var pickableModels: [String] { app.aiModels.filter { !$0.lowercased().contains("embed") } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Model picker at the top.
            HStack(spacing: 6) {
                Text("MODEL")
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
                    .help("Refresh the list of models from the Ollama server")
                }
            }
            Menu {
                if app.aiModels.isEmpty {
                    Text("No models loaded — press refresh")
                } else {
                    ForEach(app.aiModels, id: \.self) { m in
                        Button(action: { app.setAIModel(m) }) {
                            if m == app.aiModel {
                                Label(m, systemImage: "checkmark")
                            } else {
                                Text(m)
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "cpu")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Theme.cyan)
                    Text(app.aiModel.isEmpty ? "Choose a model…" : app.aiModel)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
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

            // Engine selector: Off / AI · Ollama (more engines can be added later).
            HStack(spacing: 5) {
                ForEach(AIProvider.allCases) { p in
                    Button(action: { app.setAIProvider(p) }) {
                        Text(p.title)
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundColor(app.aiProvider == p ? Color(red: 0.03, green: 0.09, blue: 0.14) : Theme.dim)
                            .padding(.horizontal, 10)
                            .frame(height: 24)
                            .background(Capsule().fill(app.aiProvider == p ? AnyShapeStyle(LinearGradient(colors: [Theme.cyan, Theme.blue], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.white.opacity(0.06))))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(app.aiProvider == p ? 0.25 : 0.07), lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                    .help(p == .off ? "Let WorldSim's own rules decide for each nation" : "Let the Ollama model rule each nation: research, war and peace, town founding, farms and tax rate")
                }
            }
            .padding(.top, 7)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 6) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("OLLAMA SERVER")
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .tracking(1.2)
                            .foregroundColor(Theme.faint)
                        TextField("https://ollama.com", text: Binding(get: { app.aiBaseURL }, set: { app.setAIBaseURL($0) }))
                            .civField()
                            .onSubmit { app.refreshAIModels() }
                        Text("API KEY")
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .tracking(1.2)
                            .foregroundColor(Theme.faint)
                            .padding(.top, 2)
                        SecureField("API key", text: Binding(get: { app.aiAPIKey }, set: { app.setAIAPIKey($0) }))
                            .civField()
                            .onSubmit { app.refreshAIModels() }
                        Text("Cloud default: https://ollama.com with your own API key. The key is stored in the macOS Keychain (or supplied through WORLDSIM_OLLAMA_API_KEY) — never in the project, settings file or logs. A local Ollama (http://localhost:11434) needs no key.")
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

                    if !livingNations.isEmpty {
                        HStack(spacing: 5) {
                            Text("NATION MODELS")
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .tracking(1.2)
                                .foregroundColor(Theme.faint)
                            Spacer(minLength: 0)
                            Button("Spread models") { app.spreadModelsAcrossNations() }
                                .buttonStyle(GhostButtonStyle(height: 22))
                                .disabled(pickableModels.isEmpty)
                                .help("Give each living nation a different model from the server's list")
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
                                    Button("Default (\(app.aiModel))") { app.setNationModel(n.id, "") }
                                    Divider()
                                    ForEach(pickableModels.isEmpty ? [app.aiModel] : pickableModels, id: \.self) { m in
                                        Button(m) { app.setNationModel(n.id, m) }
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
                                .help("Ollama model that decides for \(n.name) while AI is on")
                            }
                            .padding(.horizontal, 7)
                            .frame(height: 24)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.055), lineWidth: 0.7))
                        }
                    }

                    if !providerOn && app.aiLog.isEmpty {
                        Text("Select AI to let the Ollama model rule each nation like a player: research, declaring war or making peace, founding towns, building farms and setting taxes. The log below shows every request sent to the model and its reply. Off keeps WorldSim's own automatic rules.")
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
                                    Text(rec.request)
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
                                    Text(rec.reply)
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
    }
}
