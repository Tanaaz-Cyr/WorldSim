import AppKit
import SwiftUI

// MARK: - Everyone in the open city

/// The people of the streets of the open city, as the city view knows them, for the list beside it.
final class CityResidents: ObservableObject {
    static let shared = CityResidents()
    /// Dev tool: the city window opens with the list.
    static var first = false
    @Published private(set) var people: [CitySomeone] = []
    /// True while the list is shown: only then does the city view count its people.
    var open = false
    /// Someone of the city by key; set by the city view.
    var find: ((UInt64) -> CitySomeone?)?
    func set(_ l: [CitySomeone]) {
        if l.count == people.count, zip(l, people).allSatisfy({ $0.key == $1.key && $0.title == $1.title && $0.closet == $1.closet && $0.child == $1.child && $0.leaderName == $1.leaderName }) { return }; people = l
    }
    /// Takes the camera to someone and opens the conversation with them.
    static func talk(to key: UInt64) { let t = SoulTalk.shared; t.greet = key; t.wanted = (key, CACurrentMediaTime() + 3) }
}

/// A line of the list: someone with the life that goes with them.
struct CityPersonEntry: Identifiable {
    let who: CitySomeone, life: CityLife, words: String
    var id: UInt64 { who.key }
    init(_ w: CitySomeone, _ l: CityLife) {
        who = w; life = l; words = ([l.name, w.title, l.mother.name, l.father.name, l.partner?.name ?? ""] + l.children.map(\.name)).joined(separator: " ").lowercased()
    }
    /// Everyone with their lives: the leader first, then by name.
    static func all(_ people: [CitySomeone], place: CityPlace, day: Double, soul: (UInt64) -> CitySoul?) -> [CityPersonEntry] {
        people.map { CityPersonEntry($0, CityFollowed.shared.resident($0, place, day: day, soul: soul)) }.sorted { a, b in (a.who.leaderName != nil) != (b.who.leaderName != nil) ? a.who.leaderName != nil : (a.life.name, a.id) < (b.life.name, b.id) }
    }
}

struct CityPeopleList: View, Equatable {
    let place: CityPlace, day: Double, population: Double, leader: CityLeader?
    /// Changes whenever something has happened to someone who has talked with God.
    let souls: Int
    var soul: (UInt64) -> CitySoul? = { _ in nil }, meetLeader: () -> Void = {}
    @ObservedObject private var town = CityResidents.shared
    @StateObject private var entries = Held<[CityPersonEntry]>([])
    @StateObject private var typed = Held("")
    @StateObject private var followed = Held<UInt64?>(nil)
    private var all: [CityPersonEntry] { entries.value }
    private var search: String { typed.value }
    private var chosen: UInt64? { followed.value }
    static func == (a: Self, b: Self) -> Bool { a.place.id == b.place.id && a.place.era == b.place.era && a.souls == b.souls && Int(a.day / 30) == Int(b.day / 30) && Int(a.population) == Int(b.population) && a.leader == b.leader }

    private func count() { entries.value = CityPersonEntry.all(town.people, place: place, day: day, soul: soul) }
    private var shown: [CityPersonEntry] { let w = search.lowercased().split(separator: " "); return w.isEmpty ? all : all.filter { p in w.allSatisfy { p.words.contains($0) } } }

    var body: some View {
        let list = shown
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 10.5, weight: .semibold)).foregroundColor(Theme.faint)
                TextField("Name, work or family", text: $typed.value).textFieldStyle(.plain).font(.system(size: 11.5, weight: .medium)).foregroundColor(Theme.text)
                if !search.isEmpty { Button { typed.value = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundColor(Theme.faint) }.buttonStyle(.plain).help("Clear") }
            }
            .padding(.horizontal, 9).frame(height: 28).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.07)))
            Text(all.isEmpty ? "Looking for the people of \(place.name)…" : search.isEmpty ? "\(all.count) people live in these streets" + (population > Double(all.count) * 1.05 ? ", out of a population of \(formatCompactNumber(population))." : ".") : "\(list.count) of \(all.count) people")
                .font(.system(size: 9.4, weight: .medium, design: .rounded)).foregroundColor(Theme.faint).fixedSize(horizontal: false, vertical: true)
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 5) { ForEach(list) { p in row(p) } }.padding(.trailing, 10)
            }
        }
        .onAppear { town.open = true; count() }.onDisappear { town.open = false }
        .onReceive(town.$people.dropFirst()) { l in entries.value = CityPersonEntry.all(l, place: place, day: day, soul: soul) }
        .onChange(of: souls) { _, _ in count() }.onChange(of: place.id) { _, _ in typed.value = ""; count() }
        .onReceive(CityFollowed.shared.$who.map { $0?.key }.removeDuplicates()) { if followed.value != $0 { followed.value = $0 } }
    }

    func row(_ p: CityPersonEntry) -> some View {
        let w = p.who, head = w.leaderName != nil
        return Button { if head { meetLeader() } else { CityResidents.talk(to: w.key) } } label: {
            HStack(alignment: .top, spacing: 9) {
                if head, let l = leader { LeaderPortrait(leader: l, size: 50) } else { CityFace(who: w, day: day, size: 50) }
                CityPersonLines(p: p, day: day)
                Spacer(minLength: 0)
            }
            .padding(7).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(chosen == w.key ? Theme.cyan.opacity(0.16) : Color.white.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(chosen == w.key ? Theme.cyan.opacity(0.55) : Color.white.opacity(0.06), lineWidth: 0.8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Talk with \(p.life.name)")
    }
}

/// Who someone is, in a few lines: work, marriage, parents and children.
struct CityPersonLines: View {
    let p: CityPersonEntry, day: Double
    private func kin(_ k: CityLife.Kin) -> String { k.name + (k.dies <= day ? " (dead)" : ", \(max(0, Int((day - k.born) / CityLife.year)))") }
    private func line(_ k: String, _ v: String) -> some View {
        (Text(k + "  ").foregroundColor(Theme.faint) + Text(v).foregroundColor(Theme.text)).font(.system(size: 10, weight: .medium, design: .rounded)).fixedSize(horizontal: false, vertical: true)
    }
    var body: some View {
        let l = p.life, w = p.who, kids = l.children.filter { $0.born <= day }, wed = l.married.map { $0 <= day } == true ? l.partner : nil
        VStack(alignment: .leading, spacing: 1.5) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(l.name).font(.system(size: 12.5, weight: .bold, design: .rounded)).foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.8)
                Text("\(l.age(day))").font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit().foregroundColor(Theme.dim)
            }
            Text(w.child ? (w.schooled ? "Pupil" : w.female ? "Girl" : "Boy") : w.title).font(.system(size: 10.6, weight: .semibold, design: .rounded)).foregroundColor(Theme.cyan)
            if !w.child { line(wed.map { $0.dies <= day ? w.female ? "Widow of" : "Widower of" : $0.female ? "Wife" : "Husband" } ?? "Not married", wed.map { $0.dies <= day ? $0.name : kin($0) } ?? "") }
            line("Mother", kin(l.mother)); line("Father", kin(l.father))
            if !w.child { line(kids.isEmpty ? "No children" : kids.count == 1 ? "Child" : "Children", kids.map(kin).joined(separator: " · ")) }
        }
    }
}
