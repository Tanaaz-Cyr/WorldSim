import SwiftUI

// MARK: - Who follows what, since the city was founded

/// One colour for each religion of a city, given in the order in which they came and kept for good.
enum FaithPalette {
    static let tints = [(51, 140, 237), (231, 102, 36), (0, 168, 136), (210, 142, 5), (226, 77, 139), (10, 172, 35), (152, 135, 239)].map { Color(red: Double($0.0) / 255, green: Double($0.1) / 255, blue: Double($0.2) / 255) }, other = Color(red: 0.45, green: 0.50, blue: 0.58), surface = Color(red: 0.06, green: 0.075, blue: 0.115)
    /// Religions in the order of their arrival; the largest come first among those who were there from the start.
    static func order(_ c: City) -> [UUID] {
        var out: [UUID] = []; for r in c.census ?? [] { for (f, _) in r.shares.sorted(by: { ($0.value, $1.key.uuidString) > ($1.value, $0.key.uuidString) }) where !out.contains(f) { out.append(f) } }; for s in c.faiths ?? [] where !out.contains(s.faith) { out.append(s.faith) }; return out
    }
    static func tint(_ f: UUID, _ order: [UUID]) -> Color { order.firstIndex(of: f).map { $0 < tints.count ? tints[$0] : other } ?? other }
}
func faithPercent(_ s: Double) -> String { s <= 0 ? "0%" : s < 0.001 ? "<0.1%" : s < 0.0995 ? String(format: "%.1f%%", s * 100) : "\(Int((s * 100).rounded()))%" }

/// The record of a city's people: how many there were, and the part that followed each religion.
struct FaithRecord: View {
    let city: City, cities: [City], faiths: [Faith], day: Double, canonize: (Faith) -> Void, close: () -> Void
    final class Pointer: ObservableObject { @Published var at: Int?; @Published var table = false }
    @StateObject private var hand: Pointer
    init(city c: City, cities l: [City], faiths f: [Faith], day d: Double, canonize k: @escaping (Faith) -> Void, close x: @escaping () -> Void, hover: Int? = nil, table: Bool = false) { city = c; cities = l; faiths = f; day = d; canonize = k; close = x; let p = Pointer(); p.at = hover; p.table = table; _hand = StateObject(wrappedValue: p) }
    private var counts: [FaithCount] { let l = city.census ?? [], now = FaithCount(day: day, people: city.population.rounded(), shares: Dictionary((city.faiths ?? []).map { ($0.faith, $0.share) }, uniquingKeysWith: +)); return (l.last.map { day - $0.day < 5 } ?? false ? Array(l.dropLast()) : l) + [now] }
    private func name(_ id: UUID) -> String { faiths.first { $0.id == id }?.name ?? "A forgotten faith" }
    private func label(_ s: String, _ size: CGFloat = 8.6) -> some View { Text(s).font(.system(size: size, weight: .bold, design: .rounded)).tracking(1.2).foregroundColor(Theme.faint) }

    var body: some View {
        let list = counts, order = FaithPalette.order(city), first = list[0]
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea().contentShape(Rectangle()).onTapGesture(perform: close)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("The people of \(city.name) and what they believe").font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundColor(Theme.text)
                        Text("Counted since \(civilYearLabel(elapsedDays: first.day))\(first.day - city.foundedDay > 400 ? "; the city was founded in \(civilYearLabel(elapsedDays: city.foundedDay))" : ", when the city was founded")").font(.system(size: 10.5, weight: .medium, design: .rounded)).foregroundColor(Theme.dim)
                    }
                    Spacer(); Button { hand.table.toggle() } label: { Label(hand.table ? "Charts" : "Table", systemImage: hand.table ? "chart.xyaxis.line" : "tablecells").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(Theme.cyan).padding(.horizontal, 11).padding(.vertical, 7).background(Capsule().fill(Theme.cyan.opacity(0.12))).contentShape(Capsule()) }.buttonStyle(.plain); ModalCloseButton(action: close).keyboardShortcut(.cancelAction)
                }
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 14) {
                        facts(list, order)
                        if hand.table { table(list, order) } else if list.count < 2 || day - first.day < 300 { Text("The first count was made just now. The charts begin with the next one, a year later.").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(Theme.dim) }
                        else { FaithCharts(list: list, order: order, name: name, hand: hand) }
                        religions(list, order); saints
                    }.padding(.trailing, 10)
                }
            }
            .padding(16).frame(maxWidth: 800, maxHeight: 690)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(FaithPalette.surface)).overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1)).padding(24)
        }
    }
    /// Those who follow something that nobody here followed at the first count.
    private func turned(_ c: FaithCount, _ first: FaithCount) -> Double { c.shares.reduce(0) { $0 + (first.shares[$1.key] == nil ? $1.value : max(0, $1.value - first.shares[$1.key]!)) } }
    private func facts(_ l: [FaithCount], _ o: [UUID]) -> some View {
        let a = l[0], b = l[l.count - 1], t = turned(b, a)
        return HStack(spacing: 8) {
            fact("People now", formatCompactNumber(b.people), "\(formatCompactNumber(a.people)) at the first count"); fact("Believe otherwise than then", faithPercent(t), "\(formatCompactNumber(t * b.people)) people"); fact("Religions", "\((city.faiths ?? []).count)", "\(o.count) in all that time")
        }
    }
    private func fact(_ k: String, _ v: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(k).font(.system(size: 9.4, weight: .semibold, design: .rounded)).foregroundColor(Theme.dim); Text(v).font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundColor(Theme.text); Text(s).font(.system(size: 9.4, weight: .medium, design: .rounded)).foregroundColor(Theme.faint) }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.045)))
    }
    private func religions(_ l: [FaithCount], _ o: [UUID]) -> some View {
        let now = l[l.count - 1]; func cell(_ s: String, _ w: CGFloat, _ c: Color = Theme.dim) -> some View { Text(s).monospacedDigit().foregroundColor(c).frame(width: w, alignment: .trailing).lineLimit(1).minimumScaleFactor(0.7) }
        func world(_ id: UUID) -> (Double, Int) { cities.reduce((0, 0)) { r, c in let s = c.faiths?.first { $0.faith == id }?.share ?? 0; return (r.0 + s * c.population, r.1 + (s * c.population >= 0.5 ? 1 : 0)) } }
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) { label("RELIGIONS HERE"); Spacer(); ForEach([("SHARE", 52), ("FOLLOWERS", 72), ("AT FIRST", 60), ("EVERYWHERE", 150)], id: \.0) { t, w in label(t, 7.8).frame(width: CGFloat(w), alignment: .trailing) } }
            ForEach(city.faiths ?? [], id: \.faith) { s in let f = faiths.first { $0.id == s.faith }, w = world(s.faith)
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 2).fill(FaithPalette.tint(s.faith, o)).frame(width: 10, height: 10); Image(systemName: f?.form.symbol ?? "questionmark").font(.system(size: 10)).foregroundColor(Theme.dim).frame(width: 14)
                    Text(name(s.faith)).foregroundColor(Theme.text).lineLimit(1); Text(f?.form.short ?? "").font(.system(size: 9.4, weight: .medium, design: .rounded)).foregroundColor(Theme.faint).lineLimit(1); Spacer(minLength: 4)
                    cell(faithPercent(s.share), 52, Theme.text); cell(formatCompactNumber(s.share * now.people), 72); cell(faithPercent(l[0].shares[s.faith] ?? 0), 60); cell("\(formatCompactNumber(w.0)) in \(w.1) \(w.1 == 1 ? "city" : "cities")", 150)
                }.font(.system(size: 11, weight: .semibold, design: .rounded)).padding(.vertical, 2)
            }
        }
    }
    /// The same counts as numbers.
    private func table(_ l: [FaithCount], _ o: [UUID]) -> some View {
        let step = max(1, l.count / 24), rows = l.enumerated().filter { $0.offset % step == 0 || $0.offset == l.count - 1 }.map(\.element), shown = Array(o.prefix(6))
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) { label("YEAR").frame(width: 62, alignment: .leading); label("PEOPLE").frame(width: 62, alignment: .trailing); ForEach(shown, id: \.self) { f in HStack(spacing: 3) { RoundedRectangle(cornerRadius: 1.5).fill(FaithPalette.tint(f, o)).frame(width: 7, height: 7); Text(name(f)).font(.system(size: 8.8, weight: .bold, design: .rounded)).foregroundColor(Theme.dim).lineLimit(1) }.frame(maxWidth: .infinity, alignment: .trailing) } }
            ForEach(rows.indices, id: \.self) { i in let c = rows[i]
                HStack(spacing: 6) { Text(civilYearLabel(elapsedDays: c.day)).foregroundColor(Theme.dim).frame(width: 62, alignment: .leading); Text(formatCompactNumber(c.people)).foregroundColor(Theme.text).frame(width: 62, alignment: .trailing); ForEach(shown, id: \.self) { f in Text(c.shares[f].map(faithPercent) ?? "–").foregroundColor(c.shares[f] == nil ? Theme.faint : Theme.text).frame(maxWidth: .infinity, alignment: .trailing) } }.font(.system(size: 10.2, weight: .medium, design: .rounded)).monospacedDigit().padding(.vertical, 1.5).background(i % 2 == 0 ? Color.white.opacity(0.03) : .clear)
            }
        }
    }
    @ViewBuilder private var saints: some View {
        let mine = faiths.filter { f in (city.faiths ?? []).contains { $0.faith == f.id } && f.byPlayer == true }; if !mine.isEmpty {
            label("SAINTS"); ForEach(mine) { f in
                if let all = f.saints { ForEach(all.reversed(), id: \.person.id) { s in
                    HStack(spacing: 10) {
                        LeaderPortrait(leader: s.person, size: 46).opacity(s.died == nil ? 1 : 0.65)
                        VStack(alignment: .leading, spacing: 2) { Text(s.name).font(.system(size: 12.5, weight: .heavy, design: .rounded)).foregroundColor(Theme.text); Text(FaithRecord.story(s, f, day)).font(.system(size: 10, weight: .medium, design: .rounded)).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true) }; Spacer(minLength: 0)
                    } } }
                if f.saint == nil { Button { canonize(f) } label: { Label("Choose a saint for \(f.name)", systemImage: "person.fill.badge.plus").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(Theme.cyan).padding(.horizontal, 12).padding(.vertical, 7).background(Capsule().fill(Theme.cyan.opacity(0.12))).contentShape(Capsule()) }.buttonStyle(.plain) }
            }
        }
    }
    static func story(_ s: Saint, _ f: Faith, _ day: Double) -> String {
        let won = s.won >= 1 ? " \(formatCompactNumber(s.won)) \(s.won < 1.5 ? "person" : "people") came to believe through \(s.person.female ? "her" : "him")." : "", places = s.visited.count
        if let d = s.died { return "Spread \(f.name) from \(civilYearLabel(elapsedDays: s.since)) and died in \(civilYearLabel(elapsedDays: d)), aged \(s.person.age(on: d)).\(won)" }
        return "Spreads \(f.name). \(s.person.female ? "Woman" : "Man"), age \(s.person.age(on: day)), in \(s.place) since \(civilYearLabel(elapsedDays: s.arrived))\(places > 1 ? ", after \(places - 1) other \(places == 2 ? "city" : "cities")" : "").\(won)"
    }
}

/// Shares as bands on top of each other, and below, on the same years, the number of people.
struct FaithCharts: View {
    let list: [FaithCount], order: [UUID], name: (UUID) -> String
    @ObservedObject var hand: FaithRecord.Pointer
    private let left: CGFloat = 40, right: CGFloat = 128
    private var span: Double { max(1, list[list.count - 1].day - list[0].day) }
    private func x(_ d: Double, _ w: CGFloat) -> CGFloat { left + CGFloat((d - list[0].day) / span) * (w - left - right) }
    /// Bands from the bottom up; what has no colour of its own is put together at the top.
    private var bands: [(name: String, tint: Color, of: (FaithCount) -> Double)] {
        let own = Array(order.prefix(FaithPalette.tints.count)), rest = Array(order.dropFirst(own.count)); var out = own.map { f in (name(f), FaithPalette.tint(f, order), { (c: FaithCount) in c.shares[f] ?? 0 }) }; if !rest.isEmpty { out.append(("Others", FaithPalette.other, { c in rest.reduce(0) { $0 + (c.shares[$1] ?? 0) } })) }; return out
    }
    private var ticks: [Double] { (0...4).map { list[0].day + span * Double($0) / 4 } }
    private func write(_ g: GraphicsContext, _ s: String, _ p: CGPoint, _ a: UnitPoint, _ c: Color = Theme.faint, _ z: CGFloat = 9) { g.draw(Text(s).font(.system(size: z, weight: .semibold, design: .rounded)).foregroundColor(c), at: p, anchor: a) }
    private func title(_ s: String) -> some View { Text(s).font(.system(size: 11.5, weight: .bold, design: .rounded)).foregroundColor(Theme.text) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            title("Followers of each religion, percent of the people")
            Canvas { g, z in shares(g, z) }.frame(height: 220).overlay(pointer).overlay(alignment: .topLeading) { card }
            title("Number of people")
            Canvas { g, z in people(g, z) }.frame(height: 104).overlay(pointer)
        }
    }
    private var pointer: some View {
        GeometryReader { q in Color.clear.contentShape(Rectangle()).onContinuousHover { p in
            guard case .active(let at) = p, at.x >= left - 6, at.x <= q.size.width - right + 6 else { hand.at = nil; return }; let d = list[0].day + Double((at.x - left) / (q.size.width - left - right)) * span; hand.at = list.indices.min { abs(list[$0].day - d) < abs(list[$1].day - d) }
        } }
    }
    @ViewBuilder private var card: some View {
        if let i = hand.at, list.indices.contains(i) { GeometryReader { q in let c = list[i], at = x(c.day, q.size.width), flip = at > q.size.width * 0.5
            VStack(alignment: .leading, spacing: 3) {
                Text("\(civilYearLabel(elapsedDays: c.day)) · \(formatCompactNumber(c.people)) people").font(.system(size: 10.5, weight: .heavy, design: .rounded)).foregroundColor(Theme.text)
                ForEach(Array(bands.enumerated().reversed()).filter { $0.element.of(c) > 0 }, id: \.offset) { _, b in HStack(spacing: 5) { RoundedRectangle(cornerRadius: 1.5).fill(b.tint).frame(width: 8, height: 8); Text(b.name).foregroundColor(Theme.dim).lineLimit(1); Spacer(minLength: 8); Text(faithPercent(b.of(c))).foregroundColor(Theme.text).monospacedDigit(); Text(formatCompactNumber(b.of(c) * c.people)).foregroundColor(Theme.faint).monospacedDigit().frame(width: 46, alignment: .trailing) }.font(.system(size: 10, weight: .semibold, design: .rounded)) }
            }.padding(8).frame(width: 232).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(red: 0.10, green: 0.12, blue: 0.17))).overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)).offset(x: flip ? at - 244 : at + 12, y: 8).allowsHitTesting(false)
        } }
    }
    private func shares(_ g: GraphicsContext, _ z: CGSize) {
        let top: CGFloat = 8, low = z.height - 20; func y(_ v: Double) -> CGFloat { low - CGFloat(v) * (low - top) }
        for v in [0, 0.25, 0.5, 0.75, 1.0] { var p = Path(); p.move(to: CGPoint(x: left, y: y(v))); p.addLine(to: CGPoint(x: z.width - right, y: y(v))); g.stroke(p, with: .color(.white.opacity(v == 0 ? 0.22 : 0.08)), lineWidth: 1); write(g, "\(Int(v * 100))%", CGPoint(x: left - 6, y: y(v)), .trailing) }
        for (k, d) in ticks.enumerated() { write(g, civilYearLabel(elapsedDays: d), CGPoint(x: x(d, z.width), y: low + 11), k == 0 ? .leading : .center) }
        var base = [Double](repeating: 0, count: list.count), edges: [Path] = [], tags: [(CGFloat, String, Double, Color)] = []
        for b in bands {
            let v = list.map(b.of), total = zip(base, v).map(+); var p = Path(), e = Path(); for i in list.indices { let q = CGPoint(x: x(list[i].day, z.width), y: y(min(1, total[i]))); if i == 0 { p.move(to: q); e.move(to: q) } else { p.addLine(to: q); e.addLine(to: q) } }; for i in list.indices.reversed() { p.addLine(to: CGPoint(x: x(list[i].day, z.width), y: y(min(1, base[i])))) }; p.closeSubpath()
            g.fill(p, with: .color(b.tint.opacity(0.88))); edges.append(e); let n = list.count - 1; if v[n] > 0.0005 { tags.append((y(min(1, base[n] + v[n] / 2)), b.name, v[n], b.tint)) }; base = total
        }
        for e in edges.dropLast() { g.stroke(e, with: .color(FaithPalette.surface), lineWidth: 2) }
        // Names at the right end, moved apart where they would touch.
        tags.sort { $0.0 < $1.0 }; for i in tags.indices.dropFirst() where tags[i].0 < tags[i - 1].0 + 13 { tags[i].0 = tags[i - 1].0 + 13 }; if let over = tags.last.map({ $0.0 - (low - 4) }), over > 0 { for i in tags.indices.reversed() { let most = i == tags.count - 1 ? low - 4 : tags[i + 1].0 - 13; tags[i].0 = min(tags[i].0, most) } }
        for t in tags { g.fill(Path(roundedRect: CGRect(x: z.width - right + 8, y: t.0 - 4, width: 8, height: 8), cornerRadius: 2), with: .color(t.3)); let s = t.1.count > 13 ? t.1.prefix(12) + "…" : Substring(t.1); write(g, "\(s) \(faithPercent(t.2))", CGPoint(x: z.width - right + 20, y: t.0), .leading, Theme.dim, 9.4) }
        mark(g, z, top, low)
    }
    private func people(_ g: GraphicsContext, _ z: CGSize) {
        let top: CGFloat = 8, low = z.height - 20, most = max(1, list.map(\.people).max() ?? 1), unit = pow(10, floor(log10(most))), cap = [1, 1.5, 2, 3, 4, 5, 8, 10].map { $0 * unit }.first { $0 >= most } ?? most; func y(_ v: Double) -> CGFloat { low - CGFloat(v / cap) * (low - top) }
        for v in [0, 0.5, 1.0] { var p = Path(); p.move(to: CGPoint(x: left, y: y(v * cap))); p.addLine(to: CGPoint(x: z.width - right, y: y(v * cap))); g.stroke(p, with: .color(.white.opacity(v == 0 ? 0.22 : 0.08)), lineWidth: 1); write(g, formatCompactNumber(v * cap), CGPoint(x: left - 6, y: y(v * cap)), .trailing) }
        for (k, d) in ticks.enumerated() { write(g, civilYearLabel(elapsedDays: d), CGPoint(x: x(d, z.width), y: low + 11), k == 0 ? .leading : .center) }
        var p = Path(); for i in list.indices { let q = CGPoint(x: x(list[i].day, z.width), y: y(list[i].people)); i == 0 ? p.move(to: q) : p.addLine(to: q) }; g.stroke(p, with: .color(Theme.text.opacity(0.85)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        let n = list[list.count - 1]; write(g, "\(formatCompactNumber(n.people)) people", CGPoint(x: z.width - right + 8, y: y(n.people)), .leading, Theme.dim, 9.4); mark(g, z, top, low); if let i = hand.at, list.indices.contains(i) { let q = CGPoint(x: x(list[i].day, z.width), y: y(list[i].people)); g.fill(Path(ellipseIn: CGRect(x: q.x - 6, y: q.y - 6, width: 12, height: 12)), with: .color(FaithPalette.surface)); g.fill(Path(ellipseIn: CGRect(x: q.x - 4, y: q.y - 4, width: 8, height: 8)), with: .color(Theme.text)) }
    }
    private func mark(_ g: GraphicsContext, _ z: CGSize, _ top: CGFloat, _ low: CGFloat) { if let i = hand.at, list.indices.contains(i) { var p = Path(); let q = x(list[i].day, z.width); p.move(to: CGPoint(x: q, y: top)); p.addLine(to: CGPoint(x: q, y: low)); g.stroke(p, with: .color(.white.opacity(0.55)), lineWidth: 1) } }
}

/// People of the city, of whom the player makes one a saint.
struct SaintPicker: View {
    let people: [CityLeader], day: Double, pick: (CityLeader) -> Void
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 8)], spacing: 8) {
            ForEach(people) { p in
                HStack(alignment: .top, spacing: 10) {
                    LeaderPortrait(leader: p, size: 96)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 1) { Text(p.name).font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundColor(Theme.text).lineLimit(1).minimumScaleFactor(0.7); LeaderLine(leader: p, day: day).fixedSize() }
                            Spacer(minLength: 2)
                            VStack(spacing: 0) { Text("\(Int((Saint.persuasion(p.traits) * 100).rounded()))").font(.system(size: 17, weight: .heavy, design: .rounded)).monospacedDigit().foregroundColor(Theme.amber); Text("MOVES PEOPLE").font(.system(size: 6.2, weight: .bold, design: .rounded)).tracking(0.1).foregroundColor(Theme.faint) }.help("From honesty, cooperation, courage, intelligence and creativity: how well people listen")
                            Button { pick(p) } label: { Text("Make saint").font(.system(size: 10.5, weight: .bold, design: .rounded)).foregroundColor(.black).padding(.horizontal, 10).padding(.vertical, 5).background(Capsule().fill(Theme.cyan)) }.buttonStyle(.plain)
                        }
                        TraitBars(traits: p.traits)
                    }
                }.padding(8).background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.05))).overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.09), lineWidth: 0.8))
            }
        }
    }
}

/// The same people, for a religion that has nobody to carry it on.
struct SaintChooser: View {
    let faith: String, city: String, people: [CityLeader], day: Double, pick: (CityLeader) -> Void, close: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea().contentShape(Rectangle()).onTapGesture(perform: close)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) { Text("Who will be the saint of \(faith)?").font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundColor(Theme.text); Text("The saint preaches in \(city) first, then goes from city to city for life. Some people will listen; others never will.").font(.system(size: 10.5, weight: .medium, design: .rounded)).foregroundColor(Theme.dim) }
                    Spacer(); ModalCloseButton(action: close).keyboardShortcut(.cancelAction)
                }
                ScrollView(.vertical) { SaintPicker(people: people, day: day, pick: pick).padding(.trailing, 8) }
            }
            .padding(16).frame(maxWidth: 860, maxHeight: 690)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(FaithPalette.surface)).overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1)).padding(24)
        }
    }
}
