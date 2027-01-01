import Foundation

// MARK: - Pinned places

struct SavedPlace: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var lat: Double
    var lon: Double
}

/// Deterministic 64-bit seed derived from a user-supplied seed name.
/// Matching is case-insensitive and ignores surrounding whitespace.
func seedFromName(_ raw: String) -> UInt64 {
    let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    var hash: UInt64 = 0xCBF2_9CE4_8422_2325
    for byte in normalized.utf8 {
        hash ^= UInt64(byte)
        hash = hash &* 0x0000_0100_0000_01B3
    }
    // SplitMix64 finaliser for strong avalanche between similar names.
    hash ^= hash >> 30
    hash = hash &* 0xBF58_476D_1CE4_E5B9
    hash ^= hash >> 27
    hash = hash &* 0x94D0_49BB_1331_11EB
    hash ^= hash >> 31
    return hash == 0 ? 0x9E37_79B9_7F4A_7C15 : hash
}

// MARK: - Session snapshots

struct CameraSnapshot: Codable {
    var yaw: Float
    var pitch: Float
    var distance: Float
    var targetYaw: Float
    var targetPitch: Float
    var targetDistance: Float
}

struct StormSnapshot: Codable {
    var lat: Float
    var lon: Float
    var radius: Float
    var intensity: Float
    var age: Float
    var maxAge: Float
    var phase: Float
}

struct SimSnapshot: Codable {
    var simSeconds: Double
    var rngState: UInt64
    var storms: [StormSnapshot]
    var temp: Data
    var q: Data
    var cloud: Data
    var cloudWater: Data?
    var rain: Data
    var soil: Data
    var instab: Data
    var wetness: Data?
    var greenness: Data?
    var droughtYears: Data?
    var aridity: Data?
    var ecoRainAvg: Data?
    var biomes: Data?
    /// Snow on the ground and meltwater in the rivers.
    var snow: Data?
}

struct PersistedSession: Codable {
    var version: Int
    var worldSeed: UInt64
    var worldName: String
    var seedInput: String
    var co2: Double
    var ch4: Double
    var h2o: Double
    var speedIndex: Int
    var dayPerSecond: Bool?
    var weekPerSecond: Bool?
    var monthPerSecond: Bool?
    var yearPerSecond: Bool?
    var overlayModeRaw: Int
    var rightPanelTabRaw: Int?
    var selectedNationID: UUID?
    var paused: Bool
    var places: [SavedPlace]
    var resourcesByWorld: [String: [ResourceDeposit]]?
    var showResourcesOnMap: Bool?
    var selectionLat: Double?
    var selectionLon: Double?
    var camera: CameraSnapshot
    var sim: SimSnapshot?
    var civilization: CivSnapshot?
    /// Dialog and near-war records shown in the Dialogs and War Like tabs;
    /// optional so older session files still load.
    var aiDialogs: [AIDialog]? = nil
    var aiLog: [AIDecisionRecord]? = nil
    var nearWarRecords: [NearWarRecord]? = nil
}

/// Stores the last session (world, camera, clock, live weather fields, settings and
/// pinned places) in Application Support so restarting resumes exactly where the
/// user left off.
enum SessionStore {
    static let currentVersion = 1

    static var directoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("WorldSim", isDirectory: true)
    }

    static var fileURL: URL { directoryURL.appendingPathComponent("session.plist") }

    static func save(_ session: PersistedSession) {
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            let data = try encoder.encode(session)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            NSLog("WorldSim: failed to save session: \(error)")
        }
    }

    static func load() -> PersistedSession? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        guard let session = try? PropertyListDecoder().decode(PersistedSession.self, from: data),
              session.version == currentVersion else { return nil }
        return session
    }

    static func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
