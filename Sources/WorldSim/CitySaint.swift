import Foundation

// MARK: - The person who carries a new religion, and the count of those who follow

/// Someone the player chose to live a religion and bring it to others, from one city to the next, for as long as they live.
struct Saint: Codable, Equatable {
    var person: CityLeader
    /// Since when, where they are now and since when, and where they have been.
    var since: Double, city: UUID, place: String, arrived: Double
    var visited: [UUID] = []
    /// People who came to believe while the saint was among them.
    var won: Double = 0
    /// Day of death.
    var died: Double?

    var name: String { "Saint " + person.name }
    /// How well people listen: 0…1.
    var persuasion: Double { Self.persuasion(person.traits) }
    /// How much more a faith appeals where its saint lives.
    static func gift(_ persuasion: Double) -> Double { 0.2 + 0.7 * persuasion }
    static func persuasion(_ t: LeaderTraits) -> Double { min(1, max(0, 0.28 * t.honesty + 0.24 * t.cooperation + 0.22 * t.courage + 0.16 * t.intelligence + 0.10 * t.creativity)) }
}

/// The saint as the city map needs it.
struct CityPreacher: Equatable { var name: String, female: Bool, worship: CityWorship, key: UInt64? = nil }

/// One count of a city: everybody, and the part that follows each religion.
struct FaithCount: Codable, Equatable { var day: Double, people: Double, shares: [UUID: Double] }

enum FaithCensus {
    static let most = 150
    private static let year = 365.2425
    /// Counts again when enough time has passed: every year at first, less often the longer the record grows.
    static func add(_ list: inout [FaithCount], day: Double, people: Double, faiths: [FaithShare]) {
        let now = FaithCount(day: day, people: people.rounded(), shares: Dictionary(faiths.map { ($0.faith, ($0.share * 10000).rounded() / 10000) }, uniquingKeysWith: +))
        guard let first = list.first, let last = list.last else { list = [now]; return }
        let changed = Set(last.shares.keys) != Set(now.shares.keys); guard day - last.day >= max(year, (day - first.day) / Double(most) * 1.3) || changed && day - last.day > 20 else { return }; list.append(now)
        // Older counts that stand closest together make room.
        while list.count > most { let i = (1..<(list.count - 1)).min { (list[$0 + 1].day - list[$0 - 1].day) / (day - list[$0].day + 20 * year) < (list[$1 + 1].day - list[$1 - 1].day) / (day - list[$1].day + 20 * year) }!; list.remove(at: i) }
    }
}

extension FaithHistory {
    /// The part of a city that would ever take up a faith brought to it; the others keep to what they know.
    static func reach(_ f: Faith, city: UUID) -> Double {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325; for b in (city.uuidString + f.id.uuidString).utf8 { h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01b3 }; var r = SplitMix64(seed: h); _ = r.next(); return 0.40 + 0.48 * Double(r.nextFloat())
    }
    /// The first who follow someone new: a handful of people, whatever the size of the place.
    static func handful(_ population: Double, _ n: Double = 8) -> Double { min(0.03, max(0.0004, n / max(1, population))) }
}

extension CityLeadership {
    /// People of a city of whom one could become a saint. Nothing about the city changes by asking.
    static func saints(for c: City, day: Double, era: Int, biome: Biome) -> [CityLeader] {
        var c = c; c.leaderSerial = 400_000 + abs(Int(day)) % 500_000; let place = PortraitLibrary.region(latitude: c.lat, longitude: c.lon, biome: biome); var list = c.leaderCandidates ?? [], out: [CityLeader] = []
        for _ in 0..<8 { let p = person(for: &c, among: list, day: day, era: era, region: place, pictured: [:], women: max(0.25, womenShare[min(max(era, 0), 13)])); list.append(p); out.append(p) }
        return out.sorted { Saint.persuasion($0.traits) > Saint.persuasion($1.traits) }
    }
}
