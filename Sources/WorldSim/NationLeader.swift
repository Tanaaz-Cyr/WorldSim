import SwiftUI

// MARK: - The one who leads a nation

/// Every living nation has a leader, found the way cities find theirs (see CityLeader.swift): the best of those put forward leads for
/// life, unless the player picks someone else. In war the leader's intelligence decides how the army is drawn up (see BattlePlan.swift).
enum NationLeadership {
    static func needsAttention(_ n: Nation, day: Double) -> Bool {
        guard n.isFounded, n.isAlive else { return n.leader != nil || n.leaderCandidates != nil }
        return CityLeadership.needsAttention(n.leader, n.leaderCandidates, day: day, era: n.era)
    }
    /// The nation puts people forward like a city of its own, peopled like its capital.
    private static func court(_ n: Nation, _ capital: City) -> City { var c = capital; c.id = n.id; c.leader = n.leader; c.leaderCandidates = n.leaderCandidates; c.leaderSerial = n.leaderSerial; c.leadersByAge = true; return c }
    static func attend(_ n: inout Nation, capital: City?, day: Double, biome: Biome, pictured: [String: Int]) {
        guard n.isFounded, n.isAlive else { n.leader = nil; n.leaderCandidates = nil; return }; guard let capital else { return }
        var c = court(n, capital); CityLeadership.attend(&c, day: day, era: n.era, biome: biome, pictured: pictured); n.leader = c.leader; n.leaderCandidates = c.leaderCandidates; n.leaderSerial = c.leaderSerial
    }
    static func appoint(_ id: UUID, in n: inout Nation, capital: City, day: Double) -> Bool {
        var c = court(n, capital); guard CityLeadership.appoint(id, in: &c, day: day) else { return false }; n.leader = c.leader; n.leaderCandidates = c.leaderCandidates; return true
    }
    /// What the people call whoever leads them.
    static func title(_ g: GovernmentType, era: Int, female f: Bool) -> String {
        switch g {
        case .tribalCouncil: return era >= 9 ? "Council Head" : "Elder"
        case .chiefdom: return "Chief"
        case .monarchy: return f ? "Queen" : "King"
        case .theocracy: return f ? "High Priestess" : "High Priest"
        case .merchantRepublic: return era >= 9 ? "President" : f ? "Dogaressa" : "Doge"
        case .oligarchy: return era <= 3 ? "Archon" : "First Magnate"
        case .feudalRealm: return f ? "High Lady" : "High Lord"
        case .bureaucracy: return era >= 9 ? "Premier" : "Chancellor"
        case .republic: return era >= 7 ? "President" : "Consul"
        case .technocracy: return "Director"
        }
    }
}

extension Nation {
    var leaderTitle: String { NationLeadership.title(government, era: era, female: leader?.female ?? false) }
}

/// The leader in the nation window.
struct NationLeaderCard: View {
    let nation: Nation, leader: CityLeader, day: Double, choose: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            LeaderPortrait(leader: leader, size: 112)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("LEADER OF THE NATION").font(.system(size: 8.2, weight: .bold, design: .rounded)).tracking(1.25).foregroundColor(Theme.faint)
                        Text("\(nation.leaderTitle) \(leader.name)").font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                        HStack(spacing: 6) { LeaderLine(leader: leader, day: day); Text("· \(leader.chosenByPlayer == true ? "chosen by you" : "best of the candidates"), since \(civilYearLabel(elapsedDays: leader.tookOfficeDay ?? day))").font(.system(size: 9.5, weight: .medium, design: .rounded)).foregroundColor(Theme.faint).lineLimit(1) }
                    }
                    Spacer(minLength: 4); ScoreBadge(traits: leader.traits)
                    Button(action: choose) { HStack(spacing: 5) { Image(systemName: "person.3.fill").font(.system(size: 9.5)); Text("Choose another leader") } }.buttonStyle(GhostButtonStyle(height: 26))
                }
                TraitBars(traits: leader.traits, columns: 4)
                HStack(alignment: .top, spacing: 5) { Image(systemName: "flag.2.crossed.fill").font(.system(size: 9, weight: .semibold)).foregroundColor(Theme.coral); Text(BattlePlan.skillText(leader.traits.intelligence)).font(.system(size: 9.6, weight: .semibold, design: .rounded)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true) }.padding(.top, 2)
            }
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.amber.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.amber.opacity(0.20), lineWidth: 0.8))
    }
}
