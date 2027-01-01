import SwiftUI

/// What a city has built to draw people, what each place brings and costs, and how much of that the city can carry.
struct CityVenuesCard: View {
    let city: City, era: Int, day: Double
    private func small(_ s: String) -> some View { Text(s).font(.system(size: 7.6, weight: .bold, design: .rounded)).tracking(1.1).foregroundColor(Theme.faint) }
    private func n(_ x: Double) -> String { x >= 100 ? formatCompactNumber(x) : String(format: x >= 10 ? "%.0f" : "%.1f", x) }
    private func meter(_ f: Double, _ c: Color) -> some View { GeometryReader { g in ZStack(alignment: .leading) { RoundedRectangle(cornerRadius: 2.5).fill(Color.white.opacity(0.08)); RoundedRectangle(cornerRadius: 2.5).fill(c).frame(width: max(0, min(1, f)) * g.size.width) } }.frame(height: 5) }
    private func fact(_ a: String, _ b: String, _ c: Color = Theme.text) -> some View { HStack(spacing: 6) { Text(a).foregroundColor(Theme.dim); Spacer(minLength: 0); Text(b).monospacedDigit().foregroundColor(c) }.font(.system(size: 9.8, weight: .semibold, design: .rounded)) }

    var body: some View {
        let b = city.venues ?? VenueBooks(), unit = VenueBooks.purse(people: city.population, era: era), much = b.limit > 0 ? b.keep / b.limit : 0, heavy = much > 1.001
        VStack(alignment: .leading, spacing: 8) {
            Text("PLACES THAT DRAW PEOPLE").font(.system(size: 8.2, weight: .bold, design: .rounded)).tracking(1.25).foregroundColor(Theme.faint)
            VStack(alignment: .leading, spacing: 4) {
                fact("Attraction", "\(Int(b.attraction.rounded())) of 100", Theme.cyan); meter(b.attraction / 100, Theme.cyan)
                fact(b.hands ? "Work they take" : "What they cost", b.hands ? "\(Int((much * 100).rounded()))% of what the people can spare" : "\(n(b.keep)) of \(n(b.limit)) gold a day", heavy ? Theme.coral : Theme.amber); meter(much, heavy ? Theme.coral : Theme.amber)
            }
            ForEach(b.list, id: \.kind) { v in row(v, b.hands ? nil : v.kind.facts.keep * unit) }
            if b.list.isEmpty { Text("Nothing has been built here yet that people would come for.").font(.system(size: 10, weight: .medium, design: .rounded)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true) }
            if let p = b.planned { Text(b.saving ? "Saving for: \(p.name(era: era)), \(Int(b.laidBy(people: city.population, era: era) * 100))% laid by" : "Next: \(p.name(era: era))").font(.system(size: 9.8, weight: .semibold, design: .rounded)).foregroundColor(Theme.text) }
            if let l = b.lost.last { Text("Given up for want of money: \(l.kind.name(era: era)), \(civilYearLabel(elapsedDays: l.day))").font(.system(size: 9.4, weight: .medium, design: .rounded)).foregroundColor(Theme.coral).fixedSize(horizontal: false, vertical: true) }
            if b.attraction >= 0.5 {
                VStack(alignment: .leading, spacing: 3) {
                    small("WHAT THEY BRING")
                    fact("Visitors", "\(n(b.visitors)) a day"); fact("Trade", String(format: "%+.1f%% of city GDP", (b.trade - 1) * 100), b.trade >= 1 ? Theme.green : Theme.coral); fact("Happiness", String(format: "+%.0f", b.attraction / 10), Theme.green); if b.settlers * 365 >= 0.05 { fact("New settlers", "\(n(b.settlers * 365.2425)) a year", Theme.green) }
                }
            }
            Text(b.hands ? "Nobody is taxed yet: the people build and mend these places with their own hands, so a small place can only keep a few." : heavy ? "These places cost more than the city can carry. If that lasts, it gives up the one that brings least for its keep." : "Each place draws settlers and visitors but costs its keep every day. The city builds the next one only when its taxes can carry it, and gives one up when they no longer do.")
                .font(.system(size: 8.7, weight: .medium)).foregroundColor(Theme.faint).lineSpacing(1.15).fixedSize(horizontal: false, vertical: true)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.8))
    }
    private func row(_ v: CityVenue, _ gold: Double?) -> some View {
        let open = v.open(day), done = Int(clampd((day - v.begun) / v.kind.facts.days, 0, 0.99) * 100)
        return HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: v.kind.icon).font(.system(size: 9.5)).foregroundColor(open ? Theme.cyan : Theme.faint).frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(v.kind.title(era: era)).font(.system(size: 10.4, weight: .bold, design: .rounded)).foregroundColor(open ? Theme.text : Theme.dim)
                Text(!open ? "being built, \(done)% done" : v.condition > 0.9 ? "well kept" : v.condition > 0.6 ? "a little worn" : "run down, draws fewer people").font(.system(size: 8.8, weight: .medium, design: .rounded)).foregroundColor(!open ? Theme.amber : v.condition > 0.6 ? Theme.faint : Theme.coral)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text(open ? String(format: "+%.0f", v.draw(day)) : "–").foregroundColor(Theme.cyan); if let g = gold { Text("−\(n(g))/day").foregroundColor(Theme.amber) }
            }.font(.system(size: 9.4, weight: .bold, design: .rounded)).monospacedDigit()
        }
    }
}
