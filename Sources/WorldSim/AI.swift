import Foundation
import Security

/// Which AI engine (if any) drives the nations. More providers can be added
/// here later; today the only engine is Ollama (cloud or a local server).
enum AIProvider: String, Codable, CaseIterable, Identifiable {
    case off
    case ollama

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .ollama: return "AI · Ollama"
        }
    }

    var isOn: Bool { self != .off }
}

/// Persisted AI configuration. The provider is Off until the user selects AI in
/// the AI panel. The API key is never stored in source or in the JSON settings
/// file: it is kept in the macOS Keychain (or supplied through the
/// WORLDSIM_OLLAMA_API_KEY environment variable).
struct AISettings: Equatable {
    var provider: AIProvider = .off
    var baseURL: String = AISettings.defaultCloudURL
    var apiKey: String = ""
    var model: String = "gpt-oss:20b"
    /// Civil years between decisions for each nation.
    var decisionIntervalYears: Double = 4.0

    static let defaultCloudURL = "https://ollama.com"
    static let apiKeyEnvironmentVariable = "WORLDSIM_OLLAMA_API_KEY"
}

/// Thin wrapper around the macOS Keychain for generic-password credentials.
/// Secrets live only in the user's login keychain; they are never written to
/// the repository, the session file, the AI settings JSON or logs.
private enum KeychainCredentialStore {
    static let service = "com.tanaazcyr.worldsim"
    static let account = "ollama-api-key"

    static func load(service: String = service, account: String = account) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else { return nil }
        return value
    }

    @discardableResult
    static func save(_ value: String, service: String = service, account: String = account) -> Bool {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attrs: [String: Any] = [kSecValueData as String: data]
        let updateStatus = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        if updateStatus == errSecSuccess { return true }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    static func delete(service: String = service, account: String = account) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// Stores the non-secret AI settings in Application Support (separate from the
/// game session, so they persist across worlds and launches). The API key is
/// stored only in the macOS Keychain, or supplied via the
/// WORLDSIM_OLLAMA_API_KEY environment variable.
enum AISettingsStore {
    static var directoryURL: URL { SessionStore.directoryURL }
    static var fileURL: URL { directoryURL.appendingPathComponent("ai_settings.json") }

    /// The JSON file contains only non-sensitive configuration. The API key is
    /// deliberately absent.
    private struct StoredSettings: Codable {
        var provider: AIProvider = .off
        var baseURL: String = AISettings.defaultCloudURL
        var model: String = "gpt-oss:20b"
        var decisionIntervalYears: Double = 4.0
    }

    /// Older versions wrote the API key in plain text into ai_settings.json.
    /// This shape is used only to migrate that key into the Keychain and remove
    /// it from disk.
    private struct LegacySettings: Codable {
        var provider: AIProvider?
        var baseURL: String?
        var apiKey: String?
        var model: String?
        var decisionIntervalYears: Double?
    }

    private static var environmentKey: String? {
        guard let raw = ProcessInfo.processInfo.environment[AISettings.apiKeyEnvironmentVariable] else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func load() -> AISettings {
        var s = AISettings()
        if let data = try? Data(contentsOf: fileURL) {
            if let stored = try? JSONDecoder().decode(StoredSettings.self, from: data) {
                s.provider = stored.provider
                s.baseURL = stored.baseURL
                s.model = stored.model
                s.decisionIntervalYears = stored.decisionIntervalYears
            } else if let legacy = try? JSONDecoder().decode(LegacySettings.self, from: data) {
                s.provider = legacy.provider ?? .off
                s.baseURL = legacy.baseURL ?? AISettings.defaultCloudURL
                s.model = legacy.model ?? s.model
                s.decisionIntervalYears = legacy.decisionIntervalYears ?? s.decisionIntervalYears
            }
            // Older files carried a plain-text apiKey alongside the fields above.
            // Migrate it into the Keychain and rewrite the file without it.
            if let legacy = try? JSONDecoder().decode(LegacySettings.self, from: data),
               let key = legacy.apiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
                if environmentKey == nil { KeychainCredentialStore.save(key) }
                writeSettingsFile(s)
            }
        }
        if let envKey = environmentKey {
            s.apiKey = envKey
        } else {
            s.apiKey = KeychainCredentialStore.load() ?? ""
        }
        if s.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { s.baseURL = AISettings.defaultCloudURL }
        if s.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { s.model = AISettings().model }
        s.decisionIntervalYears = min(max(s.decisionIntervalYears, 1.0), 50.0)
        return s
    }

    static func save(_ s: AISettings) {
        let key = s.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if environmentKey == nil {
            if key.isEmpty {
                KeychainCredentialStore.delete()
            } else {
                KeychainCredentialStore.save(key)
            }
        }
        writeSettingsFile(s)
    }

    private static func writeSettingsFile(_ s: AISettings) {
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let stored = StoredSettings(provider: s.provider, baseURL: s.baseURL, model: s.model, decisionIntervalYears: s.decisionIntervalYears)
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try enc.encode(stored)
            try data.write(to: fileURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        } catch {
            NSLog("WorldSim: failed to save AI settings: \(error)")
        }
    }
}

/// One decision shown in the AI panel's activity log.
struct AIDecisionRecord: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var nationID: UUID
    var nationName: String
    var year: String
    var summary: String
    var reason: String?
    var isError: Bool
    var model: String
    var date: Date = Date()
    /// Exact prompt sent to the model (nation-specific request).
    var request: String = ""
    /// Raw reply returned by the model.
    var reply: String = ""
}

/// One spoken line in a conversation between two AI rulers.
struct AIDialogLine: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var nationID: UUID
    var nationName: String
    var model: String
    var text: String
}

/// A short conversation between two nations' AI rulers (at most four lines).
struct AIDialog: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var aID: UUID
    var aName: String
    var bID: UUID
    var bName: String
    var year: String
    var topic: String
    var lines: [AIDialogLine]
    var outcome: String?
    var date: Date = Date()
}

/// A near-war crisis: an aggressive ruler threatened war; the other nation's AI
/// argued or offered a deal to defuse it (or war broke out).
struct NearWarRecord: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var aggressorName: String
    var targetName: String
    var aggressorColor: NationColor
    var targetColor: NationColor
    var year: String
    var cause: String
    var aggressorLine: String
    var targetReply: String
    var targetModel: String
    var outcome: String
    var defused: Bool
    var date: Date = Date()
}

/// A parsed decision returned by the model for one nation.
struct AINationDecision {
    var research: String?
    var attack: String?
    var peace: Bool = false
    var foundCity: Bool?
    var buildFarm: Bool?
    /// Desired tax rate in percent (e.g. 15 for 15 %).
    var taxRate: Double?
    /// Optional per-city tax rates in percent (city name → percent).
    var cityTaxes: [String: Double]?
    /// Optional government policy spending amounts in percent of GDP
    /// (category → percent), e.g. ["education": 2.0, "health": 1.5].
    var spending: [String: Double]?
    /// Exact name of another nation to open trade talks with, or "none".
    var trade: String?
    var reason: String?

    /// Extracts the first JSON object from a model reply (which may include code
    /// fences, thinking preamble or extra text) and reads the decision fields,
    /// tolerating booleans written as strings or numbers.
    static func parse(_ raw: String) -> AINationDecision? {
        guard let open = raw.firstIndex(of: "{"), let close = raw.lastIndex(of: "}"), open < close else { return nil }
        let json = String(raw[open...close])
        guard let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var d = AINationDecision()
        if let r = obj["research"] as? String { d.research = r }
        if let a = obj["attack"] as? String { d.attack = a }
        d.peace = boolValue(obj["peace"]) ?? false
        d.foundCity = boolValue(obj["found_city"])
        d.buildFarm = boolValue(obj["build_farm"])
        if let t = obj["trade"] as? String { d.trade = t }
        if let v = obj["tax_rate"] {
            if let n = v as? NSNumber { d.taxRate = n.doubleValue }
            else if let str = v as? String, let n = Double(str.trimmingCharacters(in: .whitespacesAndNewlines)) { d.taxRate = n }
        }
        if let rawCities = obj["city_taxes"] as? [String: Any] {
            var rates: [String: Double] = [:]
            for (city, v) in rawCities {
                if let n = v as? NSNumber { rates[city] = n.doubleValue }
                else if let str = v as? String, let n = Double(str.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    rates[city] = n
                }
            }
            if !rates.isEmpty { d.cityTaxes = rates }
        }
        if let rawSpend = obj["spending"] as? [String: Any] {
            var amounts: [String: Double] = [:]
            for (key, v) in rawSpend {
                if let n = v as? NSNumber { amounts[key] = n.doubleValue }
                else if let str = v as? String, let n = Double(str.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    amounts[key] = n
                }
            }
            if !amounts.isEmpty { d.spending = amounts }
        }
        if let r = obj["reason"] as? String { d.reason = r }
        return d
    }

    /// Parses a batched reply containing decisions for several nations.
    /// Accepts {"decisions":[{...}]} (preferred), a top-level array, an object
    /// keyed by nation name, or (for a single-nation batch) a plain decision
    /// object. Returns decisions keyed by lowercased exact nation name.
    static func parseBatch(_ raw: String, nationNames: [String]) -> [String: AINationDecision] {
        var out: [String: AINationDecision] = [:]
        func matchName(_ rawName: String) -> String? {
            let t = rawName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if t.isEmpty { return nil }
            if let exact = nationNames.first(where: { $0.lowercased() == t }) { return exact }
            return nationNames.first(where: {
                let l = $0.lowercased()
                return l.contains(t) || t.contains(l)
            })
        }
        func decisionFrom(_ dict: [String: Any]) -> AINationDecision? {
            guard let data = try? JSONSerialization.data(withJSONObject: dict),
                  let str = String(data: data, encoding: .utf8) else { return nil }
            return AINationDecision.parse(str)
        }
        // Recover a JSON object or array from prose / code fences / thinking.
        var root: Any? = nil
        if let s = raw.firstIndex(of: "{"), let e = raw.lastIndex(of: "}"), s < e,
           let data = String(raw[s...e]).data(using: .utf8) {
            root = try? JSONSerialization.jsonObject(with: data)
        }
        if root == nil, let s = raw.firstIndex(of: "["), let e = raw.lastIndex(of: "]"), s < e,
           let data = String(raw[s...e]).data(using: .utf8) {
            root = try? JSONSerialization.jsonObject(with: data)
        }
        if let arr = root as? [Any] {
            for item in arr {
                guard let dict = item as? [String: Any],
                      let nameRaw = (dict["nation"] as? String) ?? (dict["name"] as? String),
                      let name = matchName(nameRaw),
                      let d = decisionFrom(dict) else { continue }
                out[name.lowercased()] = d
            }
        } else if let dict = root as? [String: Any] {
            if let arr = dict["decisions"] as? [Any] {
                for item in arr {
                    guard let dct = item as? [String: Any],
                          let nameRaw = (dct["nation"] as? String) ?? (dct["name"] as? String),
                          let name = matchName(nameRaw),
                          let d = decisionFrom(dct) else { continue }
                    out[name.lowercased()] = d
                }
            } else {
                // Object keyed by nation name: {"Ur": {...}, "Uruk": {...}}
                var matchedKeyed = false
                for (key, value) in dict {
                    guard let inner = value as? [String: Any],
                          let name = matchName(key),
                          let d = decisionFrom(inner) else { continue }
                    out[name.lowercased()] = d
                    matchedKeyed = true
                }
                if !matchedKeyed, nationNames.count == 1, let d = parse(raw), let only = nationNames.first {
                    out[only.lowercased()] = d
                }
            }
        } else if nationNames.count == 1, let d = parse(raw), let only = nationNames.first {
            out[only.lowercased()] = d
        }
        return out
    }

    private static func boolValue(_ v: Any?) -> Bool? {
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.boolValue }
        if let s = v as? String {
            switch s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "yes", "y", "1": return true
            case "false", "no", "n", "0": return false
            default: return nil
            }
        }
        return nil
    }
}

/// Minimal Ollama HTTP client. Works with Ollama Cloud (`https://ollama.com`
/// with an API key) and with a local Ollama server (`http://localhost:11434`,
/// no key required).
final class OllamaClient {
    struct APIError: LocalizedError {
        var message: String
        var errorDescription: String? { message }
    }

    static func normalizedBase(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        if s.isEmpty { s = AISettings.defaultCloudURL }
        if !s.lowercased().hasPrefix("http") { s = "https://" + s }
        return s
    }

    static func isLocal(_ base: String) -> Bool {
        let b = base.lowercased()
        return b.contains("localhost") || b.contains("127.0.0.1") || b.contains("0.0.0.0")
    }

    private static func makeRequest(path: String, method: String, settings: AISettings, body: Data?, timeout: TimeInterval) -> URLRequest? {
        let base = normalizedBase(settings.baseURL)
        guard let url = URL(string: base + path) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = timeout
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let key = settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty, !isLocal(base) {
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        return req
    }

    /// Lists the models available on the configured server (`GET /api/tags`).
    static func fetchModels(settings: AISettings, completion: @escaping (Result<[String], Error>) -> Void) {
        guard let req = makeRequest(path: "/api/tags", method: "GET", settings: settings, body: nil, timeout: 20) else {
            completion(.failure(APIError(message: "Invalid server address"))); return
        }
        URLSession.shared.dataTask(with: req) { data, response, error in
            let result: Result<[String], Error>
            if let error {
                result = .failure(error)
            } else if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                result = .failure(APIError(message: "Server returned HTTP \(http.statusCode)\(http.statusCode == 401 ? " — check the API key" : "")"))
            } else if let data,
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let models = obj["models"] as? [[String: Any]] {
                // Keep only chat-capable models: Ollama reports each model's
                // capabilities, and decision-only or embedding-only models cannot
                // answer /api/chat. Models without a capability list (older
                // servers) are kept.
                let chatModels = models.filter { m in
                    guard let caps = m["capabilities"] as? [String], !caps.isEmpty else { return true }
                    return caps.contains("completion")
                }
                var names: [String] = chatModels.compactMap { ($0["name"] as? String) ?? ($0["model"] as? String) }
                names = Array(Set(names)).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
                result = .success(names)
            } else {
                result = .failure(APIError(message: "Unexpected reply while listing models"))
            }
            DispatchQueue.main.async { completion(result) }
        }.resume()
    }

    /// Sends a chat request (`POST /api/chat`, non-streaming) and returns the
    /// assistant message content.
    static func chat(settings: AISettings, system: String, user: String, completion: @escaping (Result<String, Error>) -> Void) {
        let body: [String: Any] = [
            "model": settings.model,
            "stream": false,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ],
            "options": ["temperature": 0.5]
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else {
            completion(.failure(APIError(message: "Could not build request"))); return
        }
        guard let req = makeRequest(path: "/api/chat", method: "POST", settings: settings, body: data, timeout: 180) else {
            completion(.failure(APIError(message: "Invalid server address"))); return
        }
        URLSession.shared.dataTask(with: req) { data, response, error in
            let result: Result<String, Error>
            if let error {
                result = .failure(error)
            } else if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                var detail = ""
                if let data, let text = String(data: data, encoding: .utf8), !text.isEmpty {
                    detail = " — " + String(text.prefix(140))
                }
                result = .failure(APIError(message: "Server returned HTTP \(http.statusCode)\(http.statusCode == 401 ? " — check the API key" : "")\(detail)"))
            } else if let data, let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let msg = obj["message"] as? [String: Any], let content = msg["content"] as? String {
                    result = .success(content)
                } else if let err = obj["error"] as? String {
                    result = .failure(APIError(message: err))
                } else {
                    result = .failure(APIError(message: "The model returned no message"))
                }
            } else {
                result = .failure(APIError(message: "Unexpected reply from the model"))
            }
            DispatchQueue.main.async { completion(result) }
        }.resume()
    }
}
