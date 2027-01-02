import AppKit
import SwiftUI

// MARK: - The people who lead cities

/// What someone is like, 0…1 each.
struct LeaderTraits: Codable, Equatable {
    var hardWork = 0.5, intelligence = 0.5, discipline = 0.5, creativity = 0.5, strength = 0.5, cooperation = 0.5, courage = 0.5, honesty = 0.5

    static let all: [(name: String, path: WritableKeyPath<LeaderTraits, Double>, tint: Color)] = [
        ("Hard-working", \.hardWork, Theme.cyan), ("Intelligence", \.intelligence, Theme.cyan), ("Discipline", \.discipline, Theme.green), ("Creativity", \.creativity, Theme.amber),
        ("Strength", \.strength, Theme.coral), ("Cooperation", \.cooperation, Theme.green), ("Courage", \.courage, Theme.coral), ("Honesty", \.honesty, Theme.amber)]
    var overall: Double { Self.all.reduce(0) { $0 + self[keyPath: $1.path] } / Double(Self.all.count) }
    var score: Int { Int((overall * 100).rounded()) }
}

struct CityLeader: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var female: Bool
    /// File name of the portrait, without its extension (see `PortraitLibrary`).
    var portrait: String
    /// The age in which the person was put forward and photographed.
    var era: Int
    var bornDay: Double
    /// Known only to the simulation.
    var diesDay: Double
    var traits: LeaderTraits
    var tookOfficeDay: Double?
    var chosenByPlayer: Bool?
    /// What the player and this person have said to each other (see LeaderTalk.swift).
    var talk: [LeaderWord]?
    /// Husband or wife and children, for the leaders of nations.
    var family: LeaderFamily?

    func age(on day: Double) -> Int { max(0, Int((day - bornDay) / 365.2425)) }
}

/// Who leads a city: the best of ten candidates, or whoever the player picks, for life.
enum CityLeadership {
    static let candidates = 10
    private static let year = 365.2425, retires = 64.0

    /// The part of those put forward who are women, by age: fewer than one in a hundred until votes and schools were open to them,
    /// a few by the middle of the twentieth century, about a quarter of the world's local leaders around 2000.
    static let womenShare: [Double] = [0.008, 0.008, 0.008, 0.008, 0.008, 0.008, 0.008, 0.008, 0.008, 0.008, 0.02, 0.06, 0.25, 0.40]

    private static func available(_ p: CityLeader, _ day: Double, _ era: Int) -> Bool { day < p.diesDay && day - p.bornDay < retires * year && abs(p.era - era) < 2 }

    static func needsAttention(_ c: City, day: Double, era: Int) -> Bool {
        c.leadersByAge != true || needsAttention(c.leader, c.leaderCandidates, day: day, era: era)
    }
    static func needsAttention(_ leader: CityLeader?, _ list: [CityLeader]?, day: Double, era: Int) -> Bool {
        guard let l = leader, day < l.diesDay, let list, list.count == candidates else { return true }
        return !list.allSatisfy { available($0, day, era) }
    }

    /// Fills the empty places on the list and, when the leader has died, hands over to the best person on it.
    static func attend(_ c: inout City, day: Double, era: Int, biome: Biome, pictured: [String: Int]) {
        var list = (c.leaderCandidates ?? []).filter { available($0, day, era) }
        let place = PortraitLibrary.region(latitude: c.lat, longitude: c.lon, biome: biome)
        func fill(_ n: Int = candidates) { while list.count < n { list.append(person(for: &c, among: list, day: day, era: era, region: place, pictured: pictured)) } }
        // Worlds from before the shares had as many women as men: the lists are drawn again, except for anyone the player chose or has talked to.
        if c.leadersByAge != true {
            func stays(_ p: CityLeader) -> Bool { !p.female || p.chosenByPlayer == true || p.talk?.isEmpty == false || womenShare[min(max(p.era, 0), 13)] > 0.2 }
            list.removeAll { !stays($0) }; c.leadersByAge = true
            if let old = c.leader, !stays(old) { c.leader = nil; fill(candidates + 1); let best = list.indices.max { list[$0].traits.overall < list[$1].traits.overall }!; var next = list.remove(at: best); next.tookOfficeDay = min(day, max(old.tookOfficeDay ?? day, next.bornDay + 21 * year)); c.leader = next }
        }
        // A city's first leader is the best of everyone put forward, the ten who remain on the list included.
        fill(c.leader == nil ? candidates + 1 : candidates)
        if c.leader.map({ day >= $0.diesDay }) ?? true, let best = list.indices.max(by: { list[$0].traits.overall < list[$1].traits.overall }) {
            var next = list.remove(at: best); next.tookOfficeDay = day; next.chosenByPlayer = nil; c.leader = next
            fill()
        }
        c.leaderCandidates = list
    }

    static func appoint(_ id: UUID, in c: inout City, day: Double) -> Bool {
        guard var list = c.leaderCandidates, let i = list.firstIndex(where: { $0.id == id }), day < list[i].diesDay else { return false }
        var next = list[i]; next.tookOfficeDay = day; next.chosenByPlayer = true
        if var old = c.leader { old.tookOfficeDay = nil; old.chosenByPlayer = nil; list[i] = old } else { list.remove(at: i) }
        c.leader = next; c.leaderCandidates = list
        return true
    }

    /// Age by which most adults of each era have died.
    static let lifespan: [Double] = [52, 53, 54, 56, 56, 57, 58, 60, 62, 66, 72, 77, 81, 86]

    static func person(for c: inout City, among list: [CityLeader], day: Double, era: Int, region: Int, pictured: [String: Int], women: Double? = nil) -> CityLeader {
        let serial = (c.leaderSerial ?? 0) + 1; c.leaderSerial = serial
        var h: UInt64 = 0xcbf2_9ce4_8422_2325; for b in c.id.uuidString.utf8 { h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01b3 }
        // The seed is scrambled first: SplitMix64 itself counts up in fixed steps, so evenly spaced seeds would give everyone the same numbers.
        var scramble = SplitMix64(seed: h ^ (UInt64(serial) &* 0xD1B5_4A32_D192_ED03)), rng = SplitMix64(seed: scramble.next()); func r() -> Double { Double(rng.nextFloat()) }
        let here = list + (c.leader.map { [$0] } ?? []), female = r() < women ?? womenShare[min(max(era, 0), 13)]
        let taken = Set(here.map(\.portrait)), all = PortraitLibrary.portraits(era: era, region: region, female: female), free = all.filter { !taken.contains($0) }
        // The face least often seen at the head of other cities.
        let picture = (free.isEmpty ? all : free).map { ($0, Double(pictured[$0] ?? 0) + r()) }.min { $0.1 < $1.1 }?.0 ?? ""
        let e = min(max(era, 0), 13), elder = picture.hasSuffix("e"), age = elder ? 46 + 13 * r() : 23 + 22 * r()
        // Mortality rises steeply with age: draw the age at death for someone who has come this far.
        let m = lifespan[e], spread = 9.0, dies = m + spread * log(-log(max(1e-6, 1 - r() * 0.999)) + exp((age - m) / spread))
        var t = LeaderTraits(); let gift = (r() + r() - 1) * 0.12; for x in LeaderTraits.all { t[keyPath: x.path] = min(0.99, max(0.08, 0.55 + gift + (r() + r() + r() - 1.5) * 0.52)) }
        return CityLeader(name: name(female: female, era: e, taken: Set(here.map(\.name)), &rng), female: female, portrait: picture, era: era, bornDay: day - age * year, diesDay: day + max(0.2, dies - age) * year, traits: t)
    }

    static func name(female: Bool, era: Int, taken: Set<String>, _ rng: inout SplitMix64) -> String {
        var out = ""; for _ in 0..<20 {
            out = (female ? women : men)[rng.int((female ? women : men).count)]; if era >= 4 { out += " " + families[rng.int(families.count)] }
            if !taken.contains(out) { break }
        }
        return out
    }
    private static let women = "Adira Aiyana Alba Amara Anahit Anika Asha Astrid Ayla Bahar Beatrix Brenna Calla Chiara Dalia Danae Edda Eira Elena Elif Esme Farah Freya Gaia Halima Hana Helia Ilse Imani Ines Iris Isolde Jaya Kaia Kalila Keiko Kira Lana Leila Lena Liora Livia Lucia Maeve Malika Mara Marisol Mei Mira Nadia Nala Nerys Nia Noor Nyra Odile Oriana Petra Priya Rana Reva Rhea Runa Sabra Safiya Sana Selene Signe Sora Tala Tamsin Tara Thea Uma Vera Xenia Yara Yuki Zahra Zoya".split(separator: " ").map(String.init)
    private static let men = "Adil Aksel Alaric Amir Anselm Aric Arjun Asher Baran Bashir Bram Caius Cassian Cyrus Dario Demir Dorian Edric Eero Elias Emeric Evander Farid Felix Galen Goran Hakim Haru Hugo Idris Ilan Ivar Jabari Jiro Jonas Kael Kamal Karim Kenji Kofi Lars Leif Lior Lucan Magnus Malik Marek Matteo Milo Nasir Niko Oren Orin Oskar Otto Pavel Quill Rafiq Ragnar Ravi Remy Rohan Rurik Samir Silas Soren Stellan Tariq Tarquin Theron Tomas Ulric Viggo Wei Yasin Yusuf Zane Zubin".split(separator: " ").map(String.init)
    private static let families = "Abara Adler Alder Amari Ansari Arden Ashby Barak Bellamy Berg Brandt Caro Castell Corvin Dahl Darwish Devar Dray Eklund Falk Farrow Ferro Galanis Garrick Hale Halden Haddad Hayashi Holm Ito Jansen Kaya Kessler Khoury Kimura Lindqvist Lorne Mansour Marlow Mbeki Merrin Moreau Mori Navarro Nassar Novak Okafor Okoro Orlov Paredes Qadir Quist Rahal Ravel Ren Rossi Sato Sayer Serrano Shah Sorel Stroud Tahir Takeda Thorne Valen Varga Vance Wolde Yildiz Zeller".split(separator: " ").map(String.init)
}

// MARK: - Portraits

/// The portraits in `Resources/Portraits`, sorted by age, region and sex (made by `PortraitStudio`).
enum PortraitLibrary {
    static let regions = ["north", "mid", "desert", "tropic", "east"]
    private static let folder: URL = CityMaterials.root.deletingLastPathComponent().appendingPathComponent("Portraits")
    private static let index: [String: [String]] = {
        var out: [String: [String]] = [:]
        for f in ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() where f.hasSuffix(".jpg") {
            let p = f.dropLast(4).split(separator: "_"); if p.count == 3, let s = p[2].first { out["\(p[0])_\(p[1])_\(s)", default: []].append(String(f.dropLast(4))) }
        }
        return out
    }()
    static var count: Int { index.values.reduce(0) { $0 + $1.count } }
    static func portraits(era: Int, region: Int, female: Bool) -> [String] { index[String(format: "%02d", min(max(era, 0), 13)) + "_\(regions[region])_\(female ? "f" : "m")"] ?? [] }

    /// The same peoples as in the streets of the city.
    static func region(latitude: Double, longitude: Double, biome: Biome) -> Int {
        let c = CityWardrobe.Climate(latitude: Float(latitude), longitude: Float(longitude), biome: biome, temperature: 15, era: 0), m = CityWardrobe.melanin(c)
        return biome == .desert ? 2 : CityWardrobe.east(c) ? 4 : m > 0.60 ? 3 : m < 0.27 ? 0 : 1
    }

    /// A person keeps their number when the pictures are made anew, though not always the mark of an elder.
    private static func file(_ name: String) -> String { let all = known; return all.contains(name) ? name : name.hasSuffix("e") ? String(name.dropLast()) : name + "e" }
    private static let known = Set(index.values.joined())
    /// The person from head to foot, in the clothes of their age and with what they carry.
    static func figure(_ name: String) -> NSImage? { name.isEmpty ? nil : picture("Photos/Full/" + file(name) + ".heic") ?? picture("Full/" + file(name) + ".heic") }

    private static let cache: NSCache<NSString, NSImage> = { let c = NSCache<NSString, NSImage>(); c.countLimit = 160; return c }()
    /// The photograph of a person if there is one, otherwise the picture taken in the studio.
    static func image(_ name: String) -> NSImage? {
        name.isEmpty ? nil : picture("Photos/" + file(name) + ".jpg") ?? picture(file(name) + ".jpg")
    }
    /// Pictures drawn since the app was built show as soon as they are put here.
    private static let added = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("WorldSim")
    private static func picture(_ file: String) -> NSImage? {
        if let i = cache.object(forKey: file as NSString) { return i }
        guard let i = NSImage(contentsOf: folder.appendingPathComponent(file)) ?? NSImage(contentsOf: added.appendingPathComponent(file)) else { return nil }
        cache.setObject(i, forKey: file as NSString); return i
    }
}

struct LeaderPortrait: View {
    let leader: CityLeader, size: CGFloat
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
        Group {
            if let i = PortraitLibrary.image(leader.portrait) { Image(nsImage: i).resizable().interpolation(.high).aspectRatio(contentMode: .fill) }
            else { ZStack { Color.white.opacity(0.08); Image(systemName: "person.fill").font(.system(size: size * 0.5)).foregroundColor(Theme.dim) } }
        }
        .frame(width: size, height: size).clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
        .accessibilityLabel("Portrait of \(leader.name)")
    }
}

/// Woman or man, and age.
struct LeaderLine: View {
    let leader: CityLeader, day: Double
    var body: some View {
        HStack(spacing: 4) {
            Text(leader.female ? "♀ Woman" : "♂ Man").foregroundColor(leader.female ? Theme.coral : Theme.cyan).fixedSize()
            Text("· age \(leader.age(on: day))").foregroundColor(Theme.dim).monospacedDigit()
        }
        .font(.system(size: 10, weight: .bold, design: .rounded)).lineLimit(1)
    }
}

struct TraitBars: View {
    let traits: LeaderTraits; var columns = 2
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), alignment: .leading, spacing: 4) {
            ForEach(LeaderTraits.all, id: \.name) { t in
                let v = traits[keyPath: t.path]
                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 2) { Text(t.name).foregroundColor(Theme.dim).lineLimit(1).minimumScaleFactor(0.75); Spacer(minLength: 1); Text("\(Int((v * 100).rounded()))").foregroundColor(Theme.text).monospacedDigit() }
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                    GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(Color.white.opacity(0.08)); Capsule().fill(t.tint.opacity(0.85)).frame(width: g.size.width * v) } }.frame(height: 3)
                }
            }
        }
    }
}

struct ScoreBadge: View {
    let traits: LeaderTraits
    var body: some View {
        VStack(spacing: 0) {
            Text("\(traits.score)").font(.system(size: 17, weight: .heavy, design: .rounded)).monospacedDigit().foregroundColor(Theme.amber)
            Text("OVERALL").font(.system(size: 6.8, weight: .bold, design: .rounded)).tracking(0.8).foregroundColor(Theme.faint)
        }
    }
}

/// The leader in the side panel of the city window.
struct CityLeaderCard: View {
    let leader: CityLeader, day: Double, open: () -> Void, follow: () -> Void, choose: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                LeaderPortraitButton(leader: leader, size: 92, open: open)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .top) {
                        Text("CITY LEADER").font(.system(size: 8.2, weight: .bold, design: .rounded)).tracking(1.25).foregroundColor(Theme.faint)
                        Spacer(minLength: 2); ScoreBadge(traits: leader.traits)
                    }
                    Button(action: follow) {
                        HStack(spacing: 4) {
                            Text(leader.name).font(.system(size: 15, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.65)
                            Image(systemName: "scope").font(.system(size: 11, weight: .semibold))
                        }.foregroundColor(Theme.cyan).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Follow \(leader.name) on the 3D map")
                    .accessibilityLabel("Follow \(leader.name) on the 3D map")
                    LeaderLine(leader: leader, day: day)
                    Text("\(leader.chosenByPlayer == true ? "Chosen by you" : "Best of the candidates") · since \(civilYearLabel(elapsedDays: leader.tookOfficeDay ?? day))")
                        .font(.system(size: 9, weight: .medium, design: .rounded)).foregroundColor(Theme.faint).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            TraitBars(traits: leader.traits)
            Button(action: choose) {
                HStack(spacing: 5) { Image(systemName: "person.3.fill").font(.system(size: 10)); Text("Choose another leader") }
                    .font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(Theme.cyan).frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.cyan.opacity(0.12)))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.cyan.opacity(0.35), lineWidth: 0.8)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.amber.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.amber.opacity(0.20), lineWidth: 0.8))
    }
}

/// The ten candidates, best first.
struct LeaderChooser: View {
    let place: String, leader: CityLeader?, candidates: [CityLeader], day: Double, pick: (CityLeader) -> Void, close: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea().contentShape(Rectangle()).onTapGesture(perform: close)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Choose the leader of \(place)").font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundColor(Theme.text)
                        Text("The person you choose leads until they die; then the best candidate takes over.\(leader.map { " \($0.name) (overall \($0.traits.score)) leads now." } ?? "")").font(.system(size: 10.5, weight: .medium, design: .rounded)).foregroundColor(Theme.dim)
                    }
                    Spacer(); ModalCloseButton(action: close).keyboardShortcut(.cancelAction)
                }
                ScrollView(.vertical) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 8)], spacing: 8) {
                        ForEach(candidates.sorted { $0.traits.overall > $1.traits.overall }) { p in
                            HStack(alignment: .top, spacing: 10) {
                                LeaderPortrait(leader: p, size: 104)
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(alignment: .top) {
                                        VStack(alignment: .leading, spacing: 1) { Text(p.name).font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.7); LeaderLine(leader: p, day: day) }
                                        Spacer(minLength: 2); ScoreBadge(traits: p.traits)
                                        Button { pick(p) } label: { Text("Select").font(.system(size: 10.5, weight: .bold, design: .rounded)).foregroundColor(.black).padding(.horizontal, 10).padding(.vertical, 5).background(Capsule().fill(Theme.cyan)) }.buttonStyle(.plain)
                                    }
                                    TraitBars(traits: p.traits)
                                }
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.05)))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 0.8))
                        }
                    }
                    .padding(.trailing, 8)
                }
            }
            .padding(16).frame(maxWidth: 860, maxHeight: 690)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(red: 0.06, green: 0.075, blue: 0.115)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            .padding(24)
        }
    }
}
