import SwiftUI
import simd

// MARK: - How people answer one another

/// What someone is like inside: how clever they are and how much they think of themselves, each from 1 to 99. Nobody has to come when somebody calls; this decides.
struct CityMind: Equatable {
    var intelligence: Int, ego: Int

    init(intelligence i: Int, ego e: Int) { intelligence = min(99, max(1, i)); ego = min(99, max(1, e)) }
    init(key: UInt64, traits: [String]) {
        var r = SplitMix64(seed: key ^ 0x4D49_4E44); func bell() -> Float { (r.nextFloat() + r.nextFloat() + r.nextFloat()) / 3 }; var i = 50 + (bell() - 0.5) * 110, e = 50 + (bell() - 0.5) * 110
        for t in traits { if let (a, b) = Self.weight[t] { i += a; e += b } }; self.init(intelligence: Int(i.rounded()), ego: Int(e.rounded()))
    }
    private static let weight: [String: (Float, Float)] = ["curious": (12, -4), "witty": (11, 4), "careful": (7, 0), "superstitious": (-12, 0), "dreamy": (-3, -5), "ambitious": (6, 14), "proud": (0, 24), "stubborn": (-5, 15), "quick-tempered": (-5, 9), "shy": (0, -14), "kind": (0, -14), "generous": (0, -12), "loyal": (0, -9), "patient": (4, -7), "cheerful": (0, -4), "talkative": (-2, 3), "brave": (0, 5)]

    var words: String {
        let a = intelligence >= 80 ? "very clever" : intelligence >= 62 ? "clever" : intelligence >= 38 ? "of ordinary wits" : intelligence >= 20 ? "slow to understand" : "very simple", b = ego >= 80 ? "full of themselves" : ego >= 62 ? "proud" : ego >= 38 ? "sure enough of themselves" : ego >= 20 ? "modest" : "very humble"
        return "\(a), \(b)"
    }

    /// What they are asked to come to.
    enum Kind { case talk, wedding }
    struct Answer: Equatable { var yes: Bool, why: String }
    /// Whether they come. `persuasion` is how well the one who asks can talk (0…1), `shared` whether they believe the same, `coming` how many have said yes before them, `luck` their mood today (0…1).
    func invited(to k: Kind, persuasion q: Double, shared: Bool, coming: Int, luck: Double) -> Answer {
        let i = Double(intelligence) / 100, e = Double(ego) / 100
        // The proud do not let themselves be called; the clever want a good reason, the simple go where the others go.
        let pride = max(-0.22, 0.95 * (e - 0.5)), reason = (q - 0.44) * (0.3 + 1.5 * i) - max(0, i - 0.6) * 0.35, herd = (1 - i) * 0.30 * min(1, Double(coming) / 10)
        let p = (k == .wedding ? 0.72 : 0.52) - pride * (k == .wedding ? 0.8 : 1) + (k == .wedding ? 0 : reason) + herd + (shared ? 0.16 : 0)
        if luck < p { return Answer(yes: true, why: herd > 0.13 ? "goes where the others go" : i > 0.62 ? "wants to hear it and judge" : e < 0.38 ? "glad to be asked" : shared && k == .talk ? "believes the same" : k == .wedding ? "likes a wedding" : "curious") }
        return Answer(yes: false, why: pride > 0.1 && pride >= -reason ? e > 0.78 ? "takes orders from nobody" : "too proud to be called" : reason < -0.06 && k == .talk ? i > 0.6 ? "sees no good reason to come" : "not taken with the way it was said" : i < 0.3 ? "does not understand what it is about" : "has other things to do")
    }
    enum Heart: Equatable { case believes, won, wonders, unmoved }
    /// What a speech does to someone who came to hear it.
    func moved(persuasion q: Double, shared: Bool, luck: Double) -> Heart {
        if shared { return .believes }; let i = Double(intelligence) / 100, e = Double(ego) / 100, p = 0.10 + 0.75 * q - 0.45 * max(0, e - 0.35) - 0.30 * max(0, i - 0.55) + 0.15 * (0.5 - i)
        return luck < p ? .won : luck < p + 0.40 ? .wonders : .unmoved
    }
}

// MARK: - What goes on at God's word

/// Calls people together in the middle of the place. Without invitations, someone just goes there.
struct SoulGathering: Equatable { var name: String, topic: String, worship: CityWorship?, persuasion: Double, invites = true, pause: Float = 0 }
/// Marries two people of the town before everyone.
struct SoulWedding: Equatable { var name: String, mate: String, mateKey: UInt64, worship: CityWorship?, persuasion: Double, pause: Float = 0 }

/// What the city window tells of a gathering or a wedding while it lasts.
struct CityHappening: Equatable {
    struct Said: Equatable { var key: UInt64, name: String, yes: Bool, why: String }
    var wedding: Bool, host: UInt64, mate: UInt64?, name: String, other = "", topic = "", place: String
    var stage = "", asked = 0, coming = 0, there = 0, latest: [Said] = [], begun = false, over = false
    var title: String { wedding ? "Wedding of \(CityHappening.first(name)) and \(CityHappening.first(other))" : topic.isEmpty ? "\(CityHappening.first(name)) goes to \(place)" : "\(CityHappening.first(name)) calls people together" }
    static func first(_ s: String) -> String { s.split(separator: " ").first.map(String.init) ?? s }
}
/// What came of it, for the history of the city.
struct SoulReport: Equatable { var wedding: Bool, host: UInt64, mate: UInt64?, topic: String, faith: UUID?, place: String, asked: Int, came: Int, won: Int }
/// Something that someone who was there will remember.
struct SoulMemory: Equatable { var key: UInt64, text: String, mark: String }

struct HappeningPanel: View {
    @ObservedObject var talk = SoulTalk.shared
    private func button(_ t: String, _ mark: String, strong: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Label(t, systemImage: mark).font(.system(size: 10.8, weight: .bold, design: .rounded)).foregroundColor(strong ? .black : Theme.text).padding(.horizontal, 10).frame(height: 26).background(Capsule().fill(strong ? Theme.amber : Color.white.opacity(0.13))).contentShape(Capsule()) }.buttonStyle(.plain)
    }
    var body: some View {
        if let h = talk.happening {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) { Image(systemName: h.wedding ? "heart.fill" : "person.3.fill").font(.system(size: 11)).foregroundColor(Theme.amber); Text(h.title).font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundColor(Theme.text); Spacer(minLength: 0) }
                Text(h.stage).font(.system(size: 10.8, weight: .semibold, design: .rounded)).foregroundColor(Theme.cyan).fixedSize(horizontal: false, vertical: true)
                if h.asked > 0 { Text("\(h.asked) asked · \(h.coming) said yes · \(h.asked - h.coming) said no · \(h.there) there").font(.system(size: 10, weight: .semibold, design: .rounded)).monospacedDigit().foregroundColor(Theme.dim) }
                ForEach(Array(h.latest.suffix(3).enumerated()), id: \.offset) { _, a in
                    HStack(spacing: 5) { Image(systemName: a.yes ? "checkmark" : "xmark").font(.system(size: 8, weight: .heavy)).foregroundColor(a.yes ? Theme.green : Theme.coral).frame(width: 10)
                        Button { talk.wanted = (a.key, CACurrentMediaTime() + 2) } label: { Text("\(CityHappening.first(a.name)): \(a.why)").font(.system(size: 10, weight: .medium, design: .rounded)).foregroundColor(Theme.dim).lineLimit(1) }.buttonStyle(.plain).help("Follow them") }
                }
                if !h.over {
                    HStack(spacing: 6) {
                        if h.wedding || !h.topic.isEmpty { button(h.wedding ? "Watch the wedding" : "Go to the gathering", "eye.fill", strong: true) { talk.attend = true } }
                        button(CityHappening.first(h.name), "figure.walk") { talk.wanted = (h.host, CACurrentMediaTime() + 2) }.help("Follow \(h.name)")
                        if let m = h.mate { button(CityHappening.first(h.other), "figure.walk") { talk.wanted = (m, CACurrentMediaTime() + 2) }.help("Follow \(h.other)") }
                    }.padding(.top, 2)
                }
            }
            .padding(11).frame(width: 340, alignment: .leading).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(red: 0.03, green: 0.045, blue: 0.08).opacity(0.86))).overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
        }
    }
}
