import SwiftUI

// MARK: - The leader of a nation, on the globe

/// What is being typed to the leader of a nation, and whose answer is awaited (by leader).
final class NationTalk: ObservableObject {
    static let shared = NationTalk()
    @Published var draft = ""
    @Published var waiting: Set<UUID> = []
    @Published var trouble: [UUID: String] = [:]
}

/// Opens beside the globe when a nation's land is clicked: who leads it, their family, God's standing orders, and a conversation as God.
struct NationLeaderPanel: View {
    @EnvironmentObject var app: AppState
    @ObservedObject private var talk = NationTalk.shared
    @FocusState private var typing: Bool

    private var ready: Bool { !talk.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        if let n = app.nations.first(where: { $0.id == app.leaderNationID }), let l = n.leader {
            let busy = talk.waiting.contains(l.id)
            VStack(alignment: .leading, spacing: 9) {
                head(n, l); family(l); orders(n)
                Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                chat(n, l, busy)
                if app.aiProvider.isOn {
                    HStack(spacing: 7) {
                        TextField("Speak to \(RoyalHouse.first(l.name)) as God…", text: $talk.draft).textFieldStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundColor(Theme.text).focused($typing).onSubmit { send(n, l) }
                            .padding(.horizontal, 10).frame(height: 32).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.09))).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))
                        Button { send(n, l) } label: { Image(systemName: "arrow.up").font(.system(size: 12, weight: .heavy)).foregroundColor(.black).frame(width: 31, height: 31).background(Circle().fill(Theme.amber.opacity(ready && !busy ? 1 : 0.35))) }.buttonStyle(.plain).disabled(!ready || busy).help("Send")
                    }
                } else { Text("\(RoyalHouse.first(l.name))'s voice comes from an AI model. The AI tab is set to Off.").font(.system(size: 10.5, weight: .medium, design: .rounded)).foregroundColor(Theme.amber) }
            }
            .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(red: 0.06, green: 0.075, blue: 0.115).opacity(0.96)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(n.color.uiColor.opacity(0.55), lineWidth: 1))
            // Time stands still while God is speaking and until the answer has come.
            .onChange(of: ready || busy, initial: true) { _, on in app.speakingToNation = on }
            .id(n.id)
        }
    }

    private func send(_ n: Nation, _ l: CityLeader) {
        let t = talk.draft.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty, !talk.waiting.contains(l.id) else { return }
        app.speakToNation(n.id, leaderID: l.id, text: t); talk.draft = ""; typing = true
    }

    private func head(_ n: Nation, _ l: CityLeader) -> some View {
        HStack(alignment: .top, spacing: 10) {
            LeaderPortrait(leader: l, size: 88)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) { Circle().fill(n.color.uiColor).frame(width: 9, height: 9); Text(n.name.uppercased()).font(.system(size: 9, weight: .bold, design: .rounded)).tracking(1).foregroundColor(Theme.dim).lineLimit(1).minimumScaleFactor(0.7) }
                Text("\(n.leaderTitle) \(l.name)").font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundColor(Theme.text).lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
                LeaderLine(leader: l, day: app.civilDays)
                Text("Leads since \(civilYearLabel(elapsedDays: l.tookOfficeDay ?? app.civilDays)) · intelligence \(Int((l.traits.intelligence * 100).rounded()))").font(.system(size: 9.5, weight: .medium, design: .rounded)).foregroundColor(Theme.faint).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0); ModalCloseButton { app.leaderNationID = nil }
        }
    }

    @ViewBuilder private func family(_ l: CityLeader) -> some View {
        if let f = l.family { let day = app.civilDays, kids = f.living(day)
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "heart.fill").font(.system(size: 9)).foregroundColor(Theme.coral).padding(.top, 2)
                VStack(alignment: .leading, spacing: 1) {
                    Text(f.partner(day).map { "Married to \($0.name), \(Int((day - $0.born) / RoyalHouse.year))\($0.from.map { ", of \($0)" } ?? "")" } ?? (f.spouse.map { "Widowed; was married to \($0.name)" } ?? "Not married")).foregroundColor(Theme.text)
                    Text((kids.isEmpty ? "No children" : kids.suffix(8).map { "\(RoyalHouse.first($0.name)) \(max(0, Int((day - $0.born) / RoyalHouse.year)))" }.joined(separator: ", ") + (kids.count > 8 ? " and \(kids.count - 8) older" : "")) + (f.wish > 0 && f.next != nil ? " · \(f.wish) more to come" : "")).foregroundColor(Theme.dim).lineLimit(2)
                }.font(.system(size: 10.2, weight: .medium, design: .rounded)).fixedSize(horizontal: false, vertical: true)
            } }
    }

    @ViewBuilder private func orders(_ n: Nation) -> some View {
        if let d = n.decrees, !d.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text("GOD'S STANDING ORDERS").font(.system(size: 8, weight: .bold, design: .rounded)).tracking(1.1).foregroundColor(Theme.amber.opacity(0.85))
                ForEach(d.suffix(6)) { x in
                    HStack(spacing: 6) { Text(x.words(app.nations)).font(.system(size: 10.4, weight: .semibold, design: .rounded)).foregroundColor(Theme.text).lineLimit(1).truncationMode(.tail); Spacer(minLength: 2)
                        Button { app.liftDecree(x.id, of: n.id) } label: { Image(systemName: "xmark").font(.system(size: 7.5, weight: .bold)).foregroundColor(Theme.dim).frame(width: 16, height: 16).contentShape(Rectangle()) }.buttonStyle(.plain).help("Lift this order") }
                }
                if d.count > 6 { Text("and \(d.count - 6) earlier").font(.system(size: 9, weight: .medium, design: .rounded)).foregroundColor(Theme.faint) }
            }
            .padding(.horizontal, 9).padding(.vertical, 6).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.amber.opacity(0.07)))
        }
    }

    private func chat(_ n: Nation, _ l: CityLeader, _ busy: Bool) -> some View {
        let words = l.talk ?? [], first = RoyalHouse.first(l.name)
        return ScrollViewReader { scroll in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 7) {
                    if words.isEmpty { Text("You are God to \(first). Ask anything, or say what is to be done, in the nation or in \(l.female ? "her" : "his") own life: it will be done.").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 4) }
                    ForEach(words.indices, id: \.self) { k in let w = words[k]
                        if k == 0 || w.day - words[k - 1].day > 200 { Text(civilYearLabel(elapsedDays: w.day)).font(.system(size: 8.6, weight: .bold, design: .rounded)).foregroundColor(Theme.faint).frame(maxWidth: .infinity) }
                        HStack { if w.visitor { Spacer(minLength: 34) }
                            Text(w.text).font(.system(size: 11.8, weight: .regular, design: .rounded)).foregroundColor(Theme.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 10).padding(.vertical, 6).background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(w.visitor ? Theme.amber.opacity(0.24) : Color.white.opacity(0.10)))
                            if !w.visitor { Spacer(minLength: 22) } }
                        ForEach(Array((w.done ?? []).enumerated()), id: \.offset) { _, d in let bad = d.hasPrefix("Not done:")
                            HStack(alignment: .top, spacing: 5) { Image(systemName: bad ? "exclamationmark.circle" : "checkmark.circle.fill").font(.system(size: 9.5, weight: .bold)).padding(.top, 1); Text(d).font(.system(size: 10.2, weight: .semibold, design: .rounded)).fixedSize(horizontal: false, vertical: true) }.foregroundColor(bad ? Theme.coral : Theme.green).padding(.leading, 6) }
                    }
                    if busy { HStack(spacing: 7) { ProgressView().controlSize(.small); Text("\(first) is finding words…").font(.system(size: 10.5, weight: .medium, design: .rounded)).foregroundColor(Theme.dim) } }
                    if let t = talk.trouble[l.id], !busy { HStack(alignment: .top, spacing: 8) { Text(t).font(.system(size: 10.2, weight: .medium, design: .rounded)).foregroundColor(Theme.coral).fixedSize(horizontal: false, vertical: true); if app.aiProvider.isOn, words.last?.visitor == true { Button("Try again") { app.speakToNation(n.id, leaderID: l.id, text: nil) }.buttonStyle(.plain).font(.system(size: 10.2, weight: .bold, design: .rounded)).foregroundColor(Theme.cyan) } } }
                    Color.clear.frame(height: 1).id("end")
                }.padding(.trailing, 8)
            }
            .onAppear { scroll.scrollTo("end", anchor: .bottom) }
            .onChange(of: words.count) { _, _ in withAnimation { scroll.scrollTo("end", anchor: .bottom) } }
            .onChange(of: words.last?.done?.count) { _, _ in withAnimation { scroll.scrollTo("end", anchor: .bottom) } }
            .onChange(of: busy) { _, _ in withAnimation { scroll.scrollTo("end", anchor: .bottom) } }
        }
    }
}
